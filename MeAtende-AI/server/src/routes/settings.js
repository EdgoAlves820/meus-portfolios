'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');
const {
  playbookPatchSchema, quickRepliesSchema, aiAgentPatchSchema,
  autopilotModeSchema, autopilotOptionsPatchSchema,
  publicSetting, mergePlaybook, mergeAutopilotOptions, mergeAiAgent
} = require('../settings-json');

const timeRe = /^([01]\d|2[0-3]):[0-5]\d$/;
const daySchema = z.object({ open: z.string().regex(timeRe), close: z.string().regex(timeRe) }).strict()
  .refine(d => d.open < d.close, { message: 'Horário de abertura deve ser antes do fechamento.' });
const workingHoursSchema = z.object({
  '0': daySchema.nullable(), '1': daySchema.nullable(), '2': daySchema.nullable(),
  '3': daySchema.nullable(), '4': daySchema.nullable(), '5': daySchema.nullable(),
  '6': daySchema.nullable()
}).strict();
const dateRe = /^\d{4}-\d{2}-\d{2}$/;

function isRealDate(date) {
  if (!dateRe.test(String(date))) return false;
  const [y, m, d] = String(date).split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}

function isValidTimezone(tz) {
  try { new Intl.DateTimeFormat('en-US', { timeZone: tz }); return true; } catch { return false; }
}

/* PATCH /api/settings (settings:write: GESTOR/DIRETOR).
   Campos JSON novos (v1.2.0):
   - playbook: objeto parcial {pb1..pb6: boolean} (merge)
   - quickReplies: array completo [{id, trigger, text}] (substitui)
   - aiAgent: objeto parcial {prompt, guardrails{g1..g10}, channels,
     knowledge[{id,q,a,cat}], tone, procedures, versions} (merge;
     arrays internos substituem)
   - autopilotMode: 'full' | 'hybrid' | 'manual'
   - autopilotOptions: objeto parcial {confidence, offhours, followup, remind}
   Qualquer chave fora do schema (ex.: token) => 400. */
const patchSchema = z.object({
  name: z.string().trim().min(2).max(160).optional(),
  segment: z.string().trim().max(160).optional(),
  phone: z.string().trim().max(40).optional(),
  address: z.string().trim().max(300).optional(),
  greeting: z.string().trim().max(1000).optional(),
  timezone: z.string().trim().max(80).refine(isValidTimezone, 'Fuso horário inválido.').optional(),
  exchangeUsd: z.number().positive().max(100).optional(),
  exchangeEur: z.number().positive().max(100).optional(),
  autopilot: z.boolean().optional(),
  autopilotMode: autopilotModeSchema.optional(),
  autopilotOptions: autopilotOptionsPatchSchema.optional(),
  playbook: playbookPatchSchema.optional(),
  quickReplies: quickRepliesSchema.optional(),
  aiAgent: aiAgentPatchSchema.optional(),
  workingHours: workingHoursSchema.optional(),
  holidays: z.array(z.string().refine(isRealDate, 'Feriado deve ser data real YYYY-MM-DD.')).max(366).optional(),
  appointmentBufferMinutes: z.number().int().min(0).max(240).optional()
}).strict();

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));

  router.get('/', requirePerm('settings:read'), asyncHandler(async (req, res) => {
    const clinic = await prisma.clinic.findUnique({ where: { id: req.user.clinicId }, include: { setting: true } });
    if (!clinic) return res.status(404).json({ error: 'Clínica não encontrada.' });
    const { setting, ...clinicPublic } = clinic;
    res.json({ clinic: clinicPublic, setting: publicSetting(setting, { full: true }) });
  }));

  router.patch('/', requirePerm('settings:write'), asyncHandler(async (req, res) => {
    const data = patchSchema.parse(req.body);
    const clinicData = {};
    for (const k of ['name', 'segment', 'phone', 'address', 'greeting', 'timezone']) {
      if (data[k] !== undefined) clinicData[k] = data[k];
    }
    const current = await prisma.setting.findUnique({ where: { clinicId: req.user.clinicId } });
    const currentPublic = publicSetting(current || { clinicId: req.user.clinicId }, { full: true });

    const settingData = {};
    for (const k of ['exchangeUsd', 'exchangeEur', 'autopilot', 'autopilotMode', 'appointmentBufferMinutes']) {
      if (data[k] !== undefined) settingData[k] = data[k];
    }
    if (data.workingHours !== undefined) settingData.workingHours = JSON.stringify(data.workingHours);
    if (data.holidays !== undefined) settingData.holidays = JSON.stringify([...new Set(data.holidays)].sort());
    if (data.playbook !== undefined) {
      settingData.playbook = JSON.stringify(mergePlaybook(currentPublic.playbook, data.playbook));
    }
    if (data.quickReplies !== undefined) settingData.quickReplies = JSON.stringify(data.quickReplies);
    if (data.aiAgent !== undefined) {
      settingData.aiAgent = JSON.stringify(mergeAiAgent(currentPublic.aiAgent, data.aiAgent));
    }
    if (data.autopilotOptions !== undefined) {
      settingData.autopilotOptions = JSON.stringify(mergeAutopilotOptions(currentPublic.autopilotOptions, data.autopilotOptions));
    }

    const clinic = Object.keys(clinicData).length
      ? await prisma.clinic.update({ where: { id: req.user.clinicId }, data: clinicData })
      : await prisma.clinic.findUnique({ where: { id: req.user.clinicId } });
    const setting = await prisma.setting.upsert({
      where: { clinicId: req.user.clinicId },
      create: { clinicId: req.user.clinicId, ...settingData },
      update: settingData
    });
    await audit(prisma, req, 'update', 'settings', req.user.clinicId, {
      fields: Object.keys(data)
    });
    res.json({ clinic, setting: publicSetting(setting, { full: true }) });
  }));

  return router;
}
module.exports = { build, patchSchema };
