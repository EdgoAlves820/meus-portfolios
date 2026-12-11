'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');
const { ROLES, ROLE_LEVEL, publicUser } = require('../rbac');
const { hashPassword } = require('../auth');

const createSchema = z.object({
  name: z.string().trim().min(2).max(120),
  email: z.string().trim().toLowerCase().email().max(254),
  password: z.string().min(10).max(200),
  role: z.enum(ROLES).default('ATENDENTE'),
  active: z.boolean().default(true)
}).strict();
const patchSchema = z.object({
  name: z.string().trim().min(2).max(120).optional(),
  email: z.string().trim().toLowerCase().email().max(254).optional(),
  password: z.string().min(10).max(200).optional(),
  role: z.enum(ROLES).optional(),
  active: z.boolean().optional()
}).strict();

function forbidden(message) {
  const e = new Error(message);
  e.status = 403;
  return e;
}

/* Anti-escalada (A1): só GESTOR cria/promove/altera/desativa/reseta senha
   de GESTOR. Ninguém cria ou promove alguém acima do próprio nível, nem
   altera usuário de nível maior que o seu. */
function assertCanManageRole(actorRole, targetCurrentRole, targetNextRole) {
  const actorLevel = ROLE_LEVEL[actorRole] || 0;
  if (targetCurrentRole && (ROLE_LEVEL[targetCurrentRole] || 0) > actorLevel) {
    throw forbidden('Sem permissão para alterar usuário de nível superior.');
  }
  if (targetNextRole && (ROLE_LEVEL[targetNextRole] || 0) > actorLevel) {
    throw forbidden('Sem permissão para atribuir papel acima do seu nível.');
  }
  if ((targetCurrentRole === 'GESTOR' || targetNextRole === 'GESTOR') && actorRole !== 'GESTOR') {
    throw forbidden('Somente um Gestor pode criar, promover ou alterar outro Gestor.');
  }
}

async function assertNotLastGestor(prisma, clinicId, existing, nextRole, nextActive) {
  const losesGestor = existing.role === 'GESTOR' && existing.active &&
    ((nextRole && nextRole !== 'GESTOR') || nextActive === false);
  if (!losesGestor) return;
  const count = await prisma.user.count({ where: { clinicId, role: 'GESTOR', active: true } });
  if (count <= 1) {
    const e = new Error('A clínica precisa manter pelo menos um Gestor ativo.');
    e.status = 400;
    throw e;
  }
}

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));

  router.get('/', requirePerm('users:read'), asyncHandler(async (req, res) => {
    const users = await prisma.user.findMany({ where: { clinicId: req.user.clinicId }, orderBy: { createdAt: 'asc' } });
    res.json(users.map(publicUser));
  }));

  router.post('/', requirePerm('users:write'), asyncHandler(async (req, res) => {
    const data = createSchema.parse(req.body);
    assertCanManageRole(req.user.role, null, data.role);
    const user = await prisma.user.create({
      data: {
        clinicId: req.user.clinicId,
        name: data.name,
        email: data.email,
        role: data.role,
        active: data.active,
        passwordHash: await hashPassword(data.password)
      }
    });
    await audit(prisma, req, 'create', 'user', user.id, { role: user.role });
    res.status(201).json(publicUser(user));
  }));

  router.patch('/:id', requirePerm('users:write'), asyncHandler(async (req, res) => {
    const data = patchSchema.parse(req.body);
    const existing = await prisma.user.findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Usuário não encontrado.' });
    assertCanManageRole(req.user.role, existing.role, data.role);
    if (existing.id === req.user.id && data.active === false) {
      return res.status(400).json({ error: 'Você não pode desativar a si mesmo.' });
    }
    if (existing.id === req.user.id && data.role && ROLE_LEVEL[data.role] > ROLE_LEVEL[req.user.role]) {
      throw forbidden('Você não pode promover a si mesmo.');
    }
    await assertNotLastGestor(prisma, req.user.clinicId, existing, data.role, data.active);
    const patch = { ...data };
    if (patch.password) { patch.passwordHash = await hashPassword(patch.password); delete patch.password; }
    const user = await prisma.user.update({ where: { id: existing.id }, data: patch });
    if (patch.passwordHash || data.active === false) {
      await prisma.refreshToken.updateMany({ where: { userId: user.id, revokedAt: null }, data: { revokedAt: new Date() } });
    }
    await audit(prisma, req, 'update', 'user', user.id, { role: user.role, active: user.active });
    res.json(publicUser(user));
  }));

  router.delete('/:id', requirePerm('users:write'), asyncHandler(async (req, res) => {
    const existing = await prisma.user.findFirst({ where: { id: req.params.id, clinicId: req.user.clinicId } });
    if (!existing) return res.status(404).json({ error: 'Usuário não encontrado.' });
    assertCanManageRole(req.user.role, existing.role, null);
    if (existing.id === req.user.id) return res.status(400).json({ error: 'Você não pode desativar a si mesmo.' });
    await assertNotLastGestor(prisma, req.user.clinicId, existing, null, false);
    const user = await prisma.user.update({ where: { id: existing.id }, data: { active: false } });
    await prisma.refreshToken.updateMany({ where: { userId: user.id, revokedAt: null }, data: { revokedAt: new Date() } });
    await audit(prisma, req, 'deactivate', 'user', user.id);
    res.json(publicUser(user));
  }));

  return router;
}
module.exports = { build, assertCanManageRole };
