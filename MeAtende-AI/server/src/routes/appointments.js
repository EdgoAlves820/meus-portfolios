'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');
const { can } = require('../rbac');

const dateRe = /^\d{4}-\d{2}-\d{2}$/;
const timeRe = /^([01]\d|2[0-3]):[0-5]\d$/;
const statusEnum = z.enum(['pending', 'confirmed', 'done', 'cancelled']);
const createSchema = z.object({
  id: z.string().trim().max(64).optional(), // aceito e ignorado na criação
  patientId: z.string().trim().min(1).max(64).nullable().optional(),
  patientName: z.string().trim().min(2).max(160),
  doctorId: z.string().trim().min(1).max(64).nullable().optional(),
  typeId: z.string().trim().min(1).max(64).nullable().optional(),
  date: z.string().regex(dateRe),
  time: z.string().regex(timeRe),
  duration: z.number().int().min(5).max(480).default(45),
  status: statusEnum.default('confirmed'),
  source: z.string().trim().min(1).max(40).default('manual'),
  notes: z.string().max(2000).default('')
}).strict();
const patchSchema = createSchema.omit({ id: true }).partial().strict();
const querySchema = z.object({
  date: z.string().regex(dateRe).optional(),
  status: statusEnum.optional(),
  from: z.string().regex(dateRe).optional(),
  to: z.string().regex(dateRe).optional()
}).strict();

const DEFAULT_WORKING_HOURS = {
  0: null,
  1: { open: '07:00', close: '16:30' },
  2: { open: '07:00', close: '16:30' },
  3: { open: '07:00', close: '16:30' },
  4: { open: '07:00', close: '16:30' },
  5: { open: '07:00', close: '16:30' },
  6: { open: '08:00', close: '13:00' }
};

function fail(message, status = 400) {
  const e = new Error(message);
  e.status = status;
  throw e;
}

function minutes(t) {
  const [h, m] = String(t).split(':').map(Number);
  return h * 60 + m;
}

function parseDateParts(date) {
  const [y, m, d] = String(date).split('-').map(Number);
  return { y, m, d };
}

function isRealDate(date) {
  if (!dateRe.test(String(date))) return false;
  const { y, m, d } = parseDateParts(date);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}

function weekdayOf(date) {
  const { y, m, d } = parseDateParts(date);
  return new Date(Date.UTC(y, m - 1, d, 12)).getUTCDay();
}

function timezoneOffsetMs(instant, timezone) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: timezone,
    year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit',
    hourCycle: 'h23'
  }).formatToParts(instant);
  const v = Object.fromEntries(parts.map(p => [p.type, p.value]));
  const asUtc = Date.UTC(+v.year, +v.month - 1, +v.day, +v.hour, +v.minute, +v.second);
  return asUtc - Math.floor(instant.getTime() / 1000) * 1000;
}

function zonedDateTimeToUtc(date, time, timezone = 'America/Sao_Paulo') {
  if (!isRealDate(date) || !timeRe.test(String(time))) return new Date(NaN);
  const { y, m, d } = parseDateParts(date);
  const [hh, mm] = String(time).split(':').map(Number);
  let utc = Date.UTC(y, m - 1, d, hh, mm, 0);
  // Duas passagens resolvem a transição de horário de verão quando ela existe.
  for (let i = 0; i < 2; i++) {
    utc = Date.UTC(y, m - 1, d, hh, mm, 0) - timezoneOffsetMs(new Date(utc), timezone);
  }
  return new Date(utc);
}

async function assertReferences(db, clinicId, data, { checkDoctorActive = true } = {}) {
  const checks = [
    ['patientId', 'patient', 'Paciente'],
    ['doctorId', 'doctor', 'Profissional'],
    ['typeId', 'appointmentType', 'Tipo de consulta']
  ];
  const found = {};
  for (const [field, model, label] of checks) {
    if (!data[field]) continue;
    const row = await db[model].findFirst({ where: { id: data[field], clinicId } });
    if (!row) fail(`${label} não encontrado nesta clínica.`, 400);
    found[field] = row;
  }
  if (checkDoctorActive && found.doctorId && found.doctorId.active === false) {
    fail('Profissional inativo não pode receber novos agendamentos.', 400);
  }
  return found;
}

function parseWorkingHours(value) {
  // Malformado NÃO libera tudo: falha fechado.
  if (value == null || value === '') return DEFAULT_WORKING_HOURS;
  let parsed = value;
  if (typeof value === 'string') {
    try { parsed = JSON.parse(value); } catch { fail('Horários de funcionamento malformados nas configurações.', 400); }
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    fail('Horários de funcionamento malformados nas configurações.', 400);
  }
  for (let d = 0; d <= 6; d++) {
    const day = parsed[d] ?? parsed[String(d)];
    if (day === null || day === undefined) continue;
    if (!timeRe.test(String(day.open || '')) || !timeRe.test(String(day.close || '')) || day.open >= day.close) {
      fail('Horários de funcionamento malformados nas configurações.', 400);
    }
  }
  return parsed;
}

function parseHolidays(value) {
  if (value == null || value === '') return [];
  let parsed = value;
  if (typeof value === 'string') {
    try { parsed = JSON.parse(value); } catch { fail('Feriados malformados nas configurações.', 400); }
  }
  if (!Array.isArray(parsed) || parsed.some(d => !isRealDate(d))) {
    fail('Feriados malformados nas configurações.', 400);
  }
  return parsed;
}

async function assertBookable(db, clinicId, data, ignoreId, { actorRole = '', existing = null, requireAdvance = true } = {}) {
  if (!isRealDate(data.date)) fail('Data inválida.');
  if (!timeRe.test(String(data.time))) fail('Horário inválido.');
  const duration = data.duration || 45;
  const start = minutes(data.time);
  const end = start + duration;
  if (end > 24 * 60) fail('O agendamento não pode terminar depois da meia-noite.');

  const doctorChanged = !existing || existing.doctorId !== (data.doctorId || null);
  await assertReferences(db, clinicId, data, { checkDoctorActive: doctorChanged || !existing });

  const clinic = await db.clinic.findUnique({ where: { id: clinicId }, include: { setting: true } });
  if (!clinic) fail('Clínica não encontrada.', 404);
  const timezone = clinic.timezone || 'America/Sao_Paulo';
  const when = zonedDateTimeToUtc(data.date, data.time, timezone);
  if (Number.isNaN(when.getTime())) fail('Data/hora inválida.');

  // done/cancelled retroativo (M2): quem tem appointments:delete
  // (GESTOR/DIRETOR/GERENTE) pode registrar histórico de até 90 dias;
  // os demais só marcam done de horário já iniciado e cancelam futuro.
  const privileged = can(actorRole, 'appointments:delete');
  const now = Date.now();
  if (data.status === 'done') {
    if (when.getTime() > now) fail('Não é possível concluir agendamento futuro.');
    const isNewRecord = !existing || existing.status !== 'done';
    if (isNewRecord && when.getTime() < now - 90 * 86400000 && !privileged) {
      fail('Conclusão retroativa além de 90 dias exige permissão maior.', 403);
    }
    if (!existing && when.getTime() < now - 90 * 86400000) {
      fail('Não é possível criar registro concluído com mais de 90 dias.');
    }
    return;
  }
  if (data.status === 'cancelled') {
    const isNewRecord = !existing || existing.status !== 'cancelled';
    if (isNewRecord && when.getTime() < now && !privileged) {
      fail('Cancelar agendamento passado exige permissão maior.', 403);
    }
    return;
  }
  if (requireAdvance && when.getTime() < now + 30 * 60000) {
    fail('Só é permitido agendar horários futuros com antecedência mínima de 30 minutos.');
  }
  if (!requireAdvance && when.getTime() < now - duration * 60000) {
    fail('Horário já encerrado; reagende para um horário futuro.');
  }

  const setting = clinic.setting || {};
  const holidays = parseHolidays(setting.holidays);
  if (holidays.includes(data.date)) {
    fail('A clínica não atende nesta data (feriado/bloqueio).');
  }
  const workingHours = parseWorkingHours(setting.workingHours);
  const day = workingHours[weekdayOf(data.date)] ?? workingHours[String(weekdayOf(data.date))];
  if (!day) fail('A clínica está fechada neste dia.');
  if (start < minutes(day.open) || end > minutes(day.close)) {
    fail(`Horário fora do funcionamento da clínica (${day.open}–${day.close}).`);
  }

  const buffer = Number(setting.appointmentBufferMinutes || 0);
  const sameDay = await db.appointment.findMany({
    where: {
      clinicId,
      date: data.date,
      status: { not: 'cancelled' },
      ...(ignoreId ? { id: { not: ignoreId } } : {})
    }
  });
  const conflict = sameDay.find(a => {
    if (data.doctorId && a.doctorId && a.doctorId !== data.doctorId) return false;
    const s = minutes(a.time);
    const e = s + (a.duration || 45);
    return start < e + buffer && s < end + buffer;
  });
  if (conflict) fail('Conflito de horário para este profissional/clínica.', 409);
}

async function withTransaction(prisma, fn) {
  if (typeof prisma.$transaction === 'function') return prisma.$transaction(fn);
  return fn(prisma);
}

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));

  router.get('/', requirePerm('appointments:read'), asyncHandler(async (req, res) => {
    const q = querySchema.parse(req.query);
    for (const k of ['date', 'from', 'to']) if (q[k] && !isRealDate(q[k])) fail('Data inválida.');
    const where = { clinicId: req.user.clinicId };
    if (q.date) where.date = q.date;
    if (q.status) where.status = q.status;
    if (q.from || q.to) {
      where.date = {
        ...(q.from ? { gte: q.from } : {}),
        ...(q.to ? { lte: q.to } : {})
      };
    }
    const appointments = await prisma.appointment.findMany({
      where,
      orderBy: [{ date: 'asc' }, { time: 'asc' }],
      take: 1000
    });
    res.json(appointments);
  }));

  router.post('/', requirePerm('appointments:write'), asyncHandler(async (req, res) => {
    const { id: _ignoredClientId, ...data } = createSchema.parse(req.body);
    const appointment = await withTransaction(prisma, async tx => {
      await assertBookable(tx, req.user.clinicId, data, null, { actorRole: req.user.role });
      return tx.appointment.create({ data: { ...data, clinicId: req.user.clinicId } });
    });
    await audit(prisma, req, 'create', 'appointment', appointment.id, { date: appointment.date, time: appointment.time });
    res.status(201).json(appointment);
  }));

  router.patch('/:id', requirePerm('appointments:write'), asyncHandler(async (req, res) => {
    const data = patchSchema.parse(req.body);
    const appointment = await withTransaction(prisma, async tx => {
      const existing = await tx.appointment.findFirst({
        where: { id: req.params.id, clinicId: req.user.clinicId }
      });
      if (!existing) fail('Agendamento não encontrado.', 404);
      const merged = { ...existing, ...data };
      const scheduleChanged = ['date', 'time', 'duration', 'doctorId', 'patientId', 'typeId']
        .some(k => data[k] !== undefined && data[k] !== existing[k]);
      const statusChanged = data.status !== undefined && data.status !== existing.status;
      // Editar agenda de registro já done/cancelled exige permissão maior.
      if (scheduleChanged && (existing.status === 'done' || existing.status === 'cancelled') &&
          !can(req.user.role, 'appointments:delete')) {
        fail('Alterar agendamento concluído/cancelado exige permissão maior.', 403);
      }
      if (scheduleChanged || statusChanged) {
        await assertBookable(tx, req.user.clinicId, merged, existing.id, {
          actorRole: req.user.role, existing,
          requireAdvance: scheduleChanged
        });
      } else if (data.patientId !== undefined || data.doctorId !== undefined || data.typeId !== undefined) {
        await assertReferences(tx, req.user.clinicId, merged, {
          checkDoctorActive: data.doctorId !== undefined && data.doctorId !== existing.doctorId
        });
      }
      if (data.date && !isRealDate(data.date)) fail('Data inválida.');
      // Vincula patientId validado (mesma clínica) e sincroniza o nome
      // exibido quando o frontend não manda patientName.
      const patch = { ...data };
      if (data.patientId && data.patientName === undefined) {
        const patient = await tx.patient.findFirst({
          where: { id: data.patientId, clinicId: req.user.clinicId }
        });
        if (!patient) fail('Paciente não encontrado nesta clínica.', 400);
        patch.patientName = patient.name;
      }
      return tx.appointment.update({ where: { id: existing.id }, data: patch });
    });
    await audit(prisma, req, 'update', 'appointment', appointment.id, { status: appointment.status });
    res.json(appointment);
  }));

  router.delete('/:id', requirePerm('appointments:delete'), asyncHandler(async (req, res) => {
    const existing = await prisma.appointment.findFirst({
      where: { id: req.params.id, clinicId: req.user.clinicId }
    });
    if (!existing) return res.status(404).json({ error: 'Agendamento não encontrado.' });
    await prisma.appointment.delete({ where: { id: existing.id } });
    await audit(prisma, req, 'delete', 'appointment', existing.id);
    res.json({ ok: true });
  }));

  return router;
}

module.exports = {
  build,
  isRealDate,
  weekdayOf,
  zonedDateTimeToUtc,
  DEFAULT_WORKING_HOURS,
  parseWorkingHours,
  parseHolidays
};
