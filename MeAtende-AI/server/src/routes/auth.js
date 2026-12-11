'use strict';
const express = require('express');
const rateLimit = require('express-rate-limit');
const { z } = require('zod');
const { asyncHandler, authRequired, optionalAuth, audit } = require('../middleware');
const { publicUser } = require('../rbac');
const {
  REFRESH_COOKIE, verifyPassword, verifyPasswordDummy, hashPassword, signAccessToken,
  issueRefreshToken, setRefreshCookie, clearRefreshCookie, revokeRefreshToken, hashToken
} = require('../auth');

const loginSchema = z.object({
  email: z.string().trim().toLowerCase().email().max(254),
  password: z.string().min(1).max(200)
}).strict();

function limiter(limit) {
  return rateLimit({
    windowMs: 15 * 60 * 1000, limit,
    standardHeaders: true, legacyHeaders: false,
    message: { error: 'Muitas tentativas. Tente novamente mais tarde.' }
  });
}

function build(prisma) {
  const router = express.Router();
  const loginLimiter = limiter(20);
  const refreshLimiter = limiter(60);
  const changePasswordLimiter = limiter(10);

  router.post('/login', loginLimiter, asyncHandler(async (req, res) => {
    const { email, password } = loginSchema.parse(req.body);
    const user = await prisma.user.findUnique({ where: { email }, include: { clinic: true } });
    // Compare dummy quando o e-mail não existe: mesmo custo de bcrypt,
    // sem vazar por timing quais e-mails existem.
    const passwordOk = user
      ? await verifyPassword(password, user.passwordHash)
      : await verifyPasswordDummy(password);
    if (!user || !passwordOk) {
      if (user) await audit(prisma, { user: { id: user.id, clinicId: user.clinicId }, ip: req.ip }, 'login_failed', 'user', user.id);
      return res.status(401).json({ error: 'E-mail ou senha inválidos.' });
    }
    if (!user.active) return res.status(403).json({ error: 'Usuário inativo.' });
    const accessToken = signAccessToken(user);
    const refresh = await issueRefreshToken(prisma, user.id);
    setRefreshCookie(res, refresh);
    await audit(prisma, { user: { id: user.id, clinicId: user.clinicId }, ip: req.ip }, 'login', 'user', user.id);
    res.json({ accessToken, user: publicUser(user), clinic: { id: user.clinic.id, name: user.clinic.name } });
  }));

  router.post('/refresh', refreshLimiter, asyncHandler(async (req, res) => {
    const raw = req.cookies?.[REFRESH_COOKIE];
    if (!raw) return res.status(401).json({ error: 'Sem sessão.' });
    const stored = await prisma.refreshToken.findUnique({ where: { tokenHash: hashToken(raw) }, include: { user: true } });
    if (!stored || stored.expiresAt < new Date() || !stored.user.active) {
      if (stored) {
        await audit(prisma, { user: { id: stored.userId, clinicId: stored.user.clinicId }, ip: req.ip }, 'refresh_failed', 'user', stored.userId);
      }
      clearRefreshCookie(res);
      return res.status(401).json({ error: 'Sessão expirada.' });
    }
    if (stored.revokedAt) {
      // Reuso de refresh token já rotacionado/revogado: derruba todas as sessões.
      await prisma.refreshToken.updateMany({ where: { userId: stored.userId, revokedAt: null }, data: { revokedAt: new Date() } });
      await audit(prisma, { user: { id: stored.userId, clinicId: stored.user.clinicId }, ip: req.ip }, 'refresh_reuse', 'user', stored.userId);
      clearRefreshCookie(res);
      return res.status(401).json({ error: 'Sessão expirada.' });
    }
    await prisma.refreshToken.update({ where: { id: stored.id }, data: { revokedAt: new Date() } });
    const next = await issueRefreshToken(prisma, stored.userId);
    setRefreshCookie(res, next);
    res.json({ accessToken: signAccessToken(stored.user), user: publicUser(stored.user) });
  }));

  router.post('/logout', optionalAuth(prisma), asyncHandler(async (req, res) => {
    const raw = req.cookies?.[REFRESH_COOKIE];
    await revokeRefreshToken(prisma, raw);
    clearRefreshCookie(res);
    if (req.user) await audit(prisma, req, 'logout', 'user', req.user.id);
    res.json({ ok: true });
  }));

  const changePasswordSchema = z.object({
    currentPassword: z.string().min(1).max(200),
    newPassword: z.string().min(10).max(200)
  }).strict();
  router.post('/change-password', changePasswordLimiter, authRequired(prisma), asyncHandler(async (req, res) => {
    const { currentPassword, newPassword } = changePasswordSchema.parse(req.body);
    const user = await prisma.user.findUnique({ where: { id: req.user.id } });
    if (!user || !(await verifyPassword(currentPassword, user.passwordHash))) {
      await audit(prisma, req, 'change_password_failed', 'user', req.user.id);
      return res.status(401).json({ error: 'Senha atual inválida.' });
    }
    if (currentPassword === newPassword) return res.status(400).json({ error: 'A nova senha deve ser diferente da atual.' });
    await prisma.user.update({ where: { id: user.id }, data: { passwordHash: await hashPassword(newPassword) } });
    await prisma.refreshToken.updateMany({ where: { userId: user.id, revokedAt: null }, data: { revokedAt: new Date() } });
    clearRefreshCookie(res);
    await audit(prisma, req, 'change_password', 'user', user.id);
    res.json({ ok: true, message: 'Senha alterada. Faça login novamente.' });
  }));

  router.get('/me', authRequired(prisma), asyncHandler(async (req, res) => {
    const user = await prisma.user.findUnique({ where: { id: req.user.id }, include: { clinic: true } });
    res.json({ user: publicUser(user), clinic: { id: user.clinic.id, name: user.clinic.name } });
  }));

  return router;
}

module.exports = { build };
