'use strict';
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const config = require('./config');

const REFRESH_COOKIE = 'meatende_refresh';
const JWT_ISSUER = 'meatende-ai';
const JWT_AUDIENCE = 'meatende-ai-app';

async function hashPassword(plain) { return bcrypt.hash(plain, 12); }
async function verifyPassword(plain, hash) { return bcrypt.compare(plain, hash); }

// Hash dummy (custo 12) para comparar mesmo quando o e-mail não existe,
// evitando vazar por timing quais e-mails estão cadastrados.
let dummyHashPromise = null;
async function verifyPasswordDummy(plain) {
  if (!dummyHashPromise) dummyHashPromise = bcrypt.hash(crypto.randomBytes(24).toString('hex'), 12);
  return bcrypt.compare(String(plain || ''), await dummyHashPromise);
}

function signAccessToken(user) {
  return jwt.sign(
    { sub: user.id, clinicId: user.clinicId, role: user.role, email: user.email, name: user.name },
    config.accessSecret,
    { expiresIn: config.accessTtl, algorithm: 'HS256', issuer: JWT_ISSUER, audience: JWT_AUDIENCE }
  );
}

function verifyAccessToken(token) {
  return jwt.verify(token, config.accessSecret, {
    algorithms: ['HS256'], issuer: JWT_ISSUER, audience: JWT_AUDIENCE
  });
}

function hashToken(raw) { return crypto.createHash('sha256').update(raw).digest('hex'); }

async function issueRefreshToken(prisma, userId) {
  const raw = crypto.randomBytes(48).toString('hex');
  const expiresAt = new Date(Date.now() + config.refreshDays * 86400000);
  await prisma.refreshToken.create({ data: { userId, tokenHash: hashToken(raw), expiresAt } });
  // Expurgo oportunista de tokens expirados/revogados antigos do usuário.
  try {
    await prisma.refreshToken.deleteMany({
      where: { userId, OR: [{ expiresAt: { lt: new Date() } }, { revokedAt: { lt: new Date(Date.now() - 30 * 86400000) } }] }
    });
  } catch { /* expurgo não deve derrubar o login */ }
  return raw;
}

function refreshCookieOptions() {
  return {
    httpOnly: true,
    sameSite: 'lax',
    secure: config.cookieSecure,
    path: '/api/auth',
    maxAge: config.refreshDays * 86400000
  };
}

function setRefreshCookie(res, raw) { res.cookie(REFRESH_COOKIE, raw, refreshCookieOptions()); }
function clearRefreshCookie(res) { res.clearCookie(REFRESH_COOKIE, { ...refreshCookieOptions(), maxAge: 0 }); }

async function revokeRefreshToken(prisma, raw) {
  if (!raw) return;
  await prisma.refreshToken.updateMany({ where: { tokenHash: hashToken(raw), revokedAt: null }, data: { revokedAt: new Date() } });
}

module.exports = {
  REFRESH_COOKIE, hashPassword, verifyPassword, verifyPasswordDummy,
  signAccessToken, verifyAccessToken,
  hashToken, issueRefreshToken, setRefreshCookie, clearRefreshCookie, revokeRefreshToken
};
