'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');

/* Leads do funil (v1.2.0): CRUD simples persistido.
   GET    /api/leads            (leads:read)
   POST   /api/leads            (leads:write)  {name, desc?, value?, stage?, phone?}
   PATCH  /api/leads/:id        (leads:write)  campos parciais (ex.: {stage})
   DELETE /api/leads/:id        (leads:delete)
   stage: lead|qualified|scheduled|confirmed|done|lost
   value: inteiro em reais (>= 0). chatId não existe no backend (sem
   conversas reais — WhatsApp é sandbox), por isso não é aceito. */
const STAGES = ['lead', 'qualified', 'scheduled', 'confirmed', 'done', 'lost'];
const createSchema = z.object({
  id: z.string().trim().max(64).optional(), // aceito e ignorado (servidor gera)
  name: z.string().trim().min(2).max(160),
  desc: z.string().trim().max(500).default(''),
  value: z.number().int().min(0).max(10000000).default(0),
  stage: z.enum(STAGES).default('lead'),
  phone: z.string().trim().max(40).default('')
}).strict();
const patchSchema = createSchema.omit({ id: true }).partial().strict();

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));

  router.get('/', requirePerm('leads:read'), asyncHandler(async (req, res) => {
    const stage = req.query.stage ? z.enum(STAGES).parse(req.query.stage) : undefined;
    res.json(await prisma.lead.findMany({
      where: { clinicId: req.user.clinicId, ...(stage ? { stage } : {}) },
      orderBy: { createdAt: 'desc' }, take: 500
    }));
  }));

  router.post('/', requirePerm('leads:write'), asyncHandler(async (req, res) => {
    const { id: _ignoredClientId, ...data } = createSchema.parse(req.body);
    const lead = await prisma.lead.create({ data: { ...data, clinicId: req.user.clinicId } });
    await audit(prisma, req, 'create', 'lead', lead.id, { stage: lead.stage });
    res.status(201).json(lead);
  }));

  router.patch('/:id', requirePerm('leads:write'), asyncHandler(async (req, res) => {
    const data = patchSchema.parse(req.body);
    const existing = await prisma.lead.findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Lead não encontrado.' });
    const lead = await prisma.lead.update({ where: { id: existing.id }, data });
    await audit(prisma, req, 'update', 'lead', lead.id, { stage: lead.stage });
    res.json(lead);
  }));

  router.delete('/:id', requirePerm('leads:delete'), asyncHandler(async (req, res) => {
    const existing = await prisma.lead.findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Lead não encontrado.' });
    await prisma.lead.delete({ where: { id: existing.id } });
    await audit(prisma, req, 'delete', 'lead', existing.id);
    res.json({ ok: true });
  }));

  return router;
}
module.exports = { build, STAGES };
