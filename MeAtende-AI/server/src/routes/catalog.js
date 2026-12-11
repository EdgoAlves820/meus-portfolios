'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');

/* Catálogo: leitura catalog:read (todos os papéis); escrita catalog:write
   (GESTOR/DIRETOR). Endpoints:
   GET/POST/PATCH/DELETE /api/doctors[/:id]
   GET/POST/PATCH/DELETE /api/appt-types[/:id]  (tipos de consulta)
   O id enviado pelo cliente na criação é IGNORADO (M12): o servidor gera
   o id, evitando colisão/unicidade global entre clínicas. A resposta traz
   o id real — o frontend deve usá-lo. */
const doctorSchema = z.object({
  id: z.string().trim().max(64).optional(), // aceito e ignorado
  name: z.string().trim().min(2).max(160),
  spec: z.string().trim().max(160).default(''),
  active: z.boolean().default(true)
}).strict();
const typeSchema = z.object({
  id: z.string().trim().max(64).optional(), // aceito e ignorado
  name: z.string().trim().min(2).max(160),
  duration: z.number().int().min(5).max(480).default(45),
  price: z.number().int().min(0).max(10000000).default(0),
  color: z.string().regex(/^#[0-9a-fA-F]{6}$/).default('#2D8182')
}).strict();

function crud(router, prisma, model, entity, schema) {
  router.get('/', requirePerm('catalog:read'), asyncHandler(async (req, res) => {
    res.json(await prisma[model].findMany({ where: { clinicId: req.user.clinicId }, orderBy: { name: 'asc' } }));
  }));
  router.post('/', requirePerm('catalog:write'), asyncHandler(async (req, res) => {
    const { id: _ignoredClientId, ...data } = schema.parse(req.body);
    const row = await prisma[model].create({ data: { ...data, clinicId: req.user.clinicId } });
    await audit(prisma, req, 'create', entity, row.id);
    res.status(201).json(row);
  }));
  router.patch('/:id', requirePerm('catalog:write'), asyncHandler(async (req, res) => {
    const data = schema.omit({ id: true }).partial().strict().parse(req.body);
    const existing = await prisma[model].findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Registro não encontrado.' });
    const row = await prisma[model].update({ where: { id: existing.id }, data });
    await audit(prisma, req, 'update', entity, row.id);
    res.json(row);
  }));
  router.delete('/:id', requirePerm('catalog:write'), asyncHandler(async (req, res) => {
    const existing = await prisma[model].findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Registro não encontrado.' });
    await prisma[model].delete({ where: { id: existing.id } });
    await audit(prisma, req, 'delete', entity, existing.id);
    res.json({ ok: true });
  }));
}

function build(prisma) {
  const doctors = express.Router(); doctors.use(authRequired(prisma)); crud(doctors, prisma, 'doctor', 'doctor', doctorSchema);
  const types = express.Router(); types.use(authRequired(prisma)); crud(types, prisma, 'appointmentType', 'appointmentType', typeSchema);
  return { doctors, types };
}
module.exports = { build };
