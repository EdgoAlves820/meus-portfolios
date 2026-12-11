'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');

const schema = z.object({
  name: z.string().trim().min(2).max(160),
  phone: z.string().trim().max(40).default(''),
  email: z.string().trim().toLowerCase().email().max(254).or(z.literal('')).default(''),
  notes: z.string().max(2000).default('')
}).strict();
const patchSchema = schema.partial().strict();
const querySchema = z.object({ q: z.string().trim().max(160).optional() }).strict();

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));

  router.get('/', requirePerm('patients:read'), asyncHandler(async (req, res) => {
    const { q } = querySchema.parse(req.query);
    const patients = await prisma.patient.findMany({
      where: { clinicId: req.user.clinicId, ...(q ? { OR: [{ name: { contains: q } }, { phone: { contains: q } }] } : {}) },
      orderBy: { name: 'asc' }, take: 200
    });
    res.json(patients);
  }));

  router.post('/', requirePerm('patients:write'), asyncHandler(async (req, res) => {
    const data = schema.parse(req.body);
    const patient = await prisma.patient.create({ data: { ...data, clinicId: req.user.clinicId } });
    await audit(prisma, req, 'create', 'patient', patient.id);
    res.status(201).json(patient);
  }));

  router.patch('/:id', requirePerm('patients:write'), asyncHandler(async (req, res) => {
    const data = patchSchema.parse(req.body);
    const existing = await prisma.patient.findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Paciente não encontrado.' });
    const patient = await prisma.patient.update({ where: { id: existing.id }, data });
    await audit(prisma, req, 'update', 'patient', patient.id);
    res.json(patient);
  }));

  /* Exclusão (patients:delete): remove o paciente e anonimiza os
     agendamentos vinculados (patientName/notes) na mesma transação,
     mantendo o histórico de agenda sem identificar a pessoa.
     Isso é uma medida de minimização — não é promessa de conformidade
     total com a LGPD (backups, logs e outros sistemas ficam de fora). */
  router.delete('/:id', requirePerm('patients:delete'), asyncHandler(async (req, res) => {
    const existing = await prisma.patient.findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Paciente não encontrado.' });
    const anonymize = async tx => {
      await tx.appointment.updateMany({
        where: { clinicId: req.user.clinicId, patientId: existing.id },
        data: { patientName: 'Paciente excluído', notes: '' }
      });
      await tx.patient.delete({ where: { id: existing.id } });
    };
    if (typeof prisma.$transaction === 'function') await prisma.$transaction(anonymize);
    else await anonymize(prisma);
    await audit(prisma, req, 'delete', 'patient', existing.id, { anonymizedAppointments: true });
    res.json({ ok: true, anonymizedAppointments: true });
  }));

  return router;
}
module.exports = { build };
