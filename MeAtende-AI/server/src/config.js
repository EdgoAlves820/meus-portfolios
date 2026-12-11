'use strict';
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

const env = process.env;
const isProd = env.NODE_ENV === 'production';
const host = (env.HOST || '127.0.0.1').trim();
const isLoopbackHost = ['127.0.0.1', 'localhost', '::1'].includes(host.toLowerCase());

// Placeholders conhecidos do server/.env.example e fallbacks de desenvolvimento.
// Em produção (ou com HOST público) nenhum deles pode subir: são valores
// públicos/documentados, equivalentes a não ter segredo.
const PLACEHOLDER_RE = /(troque|change[-_ ]?me|placeholder|example|exemplo|dev-(access|refresh|integration)|your[-_ ]?(secret|key|password)|segredo-longo-e-aleatorio)/i;
const KNOWN_PLACEHOLDERS = new Set([
  'dev-access-secret-change-me-please',
  'dev-refresh-secret-change-me-please',
  'dev-integration-encryption-key-change-me',
  'Troque@123456'
]);

function isPlaceholder(value) {
  if (value == null) return true;
  const v = String(value).trim();
  return v === '' || KNOWN_PLACEHOLDERS.has(v) || PLACEHOLDER_RE.test(v);
}

function secret(name, devFallback) {
  const v = env[name];
  if (v && v.length >= 16 && !isPlaceholder(v)) return v;
  if (isProd || !isLoopbackHost) {
    throw new Error(
      `${name} deve ser definido com um valor real de pelo menos 16 caracteres ` +
      `(placeholders do .env.example são rejeitados) em produção ou com HOST público.`
    );
  }
  if (v && isPlaceholder(v)) {
    console.warn(`[config] ${name} está com placeholder de exemplo; usando fallback de desenvolvimento (somente localhost).`);
  }
  return devFallback;
}

function parsePort(raw) {
  const port = Number(raw || 3000);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PORT deve ser um inteiro entre 1 e 65535.');
  }
  return port;
}

function parseTtl(raw) {
  const ttl = String(raw || '15m').trim();
  if (!/^\d+[smhd]$/.test(ttl)) throw new Error('ACCESS_TOKEN_TTL inválido (use ex.: 15m, 1h).');
  return ttl;
}

function parseRefreshDays(raw) {
  const days = Number(raw || 7);
  if (!Number.isInteger(days) || days < 1 || days > 90) {
    throw new Error('REFRESH_TOKEN_DAYS deve ser um inteiro entre 1 e 90.');
  }
  return days;
}

function parseCorsOrigin(raw) {
  const value = String(raw || '').trim();
  if (!value) return '';
  const origins = value.split(',').map(s => s.trim()).filter(Boolean);
  for (const origin of origins) {
    if (origin === '*') {
      throw new Error('CORS_ORIGIN="*" é proibido com credenciais; liste as origens exatas.');
    }
    let url;
    try { url = new URL(origin); } catch { throw new Error(`CORS_ORIGIN inválido: ${origin}`); }
    if (!['http:', 'https:'].includes(url.protocol) || url.pathname !== '/') {
      throw new Error(`CORS_ORIGIN deve ser só esquema+host+porta: ${origin}`);
    }
  }
  return origins.join(',');
}

const accessSecret = secret('JWT_ACCESS_SECRET', 'dev-access-secret-change-me-please');
const integrationEncryptionKey = secret('INTEGRATION_ENCRYPTION_KEY', 'dev-integration-encryption-key-change-me');
if (accessSecret === integrationEncryptionKey && (isProd || !isLoopbackHost)) {
  throw new Error('JWT_ACCESS_SECRET e INTEGRATION_ENCRYPTION_KEY devem ser diferentes.');
}
// JWT_REFRESH_SECRET não é mais exigido: o refresh token é opaco (aleatório),
// guardado só como hash SHA-256 no banco — não é um JWT assinado.

const adminPassword = env.ADMIN_PASSWORD || 'Troque@123456';
if ((isProd || !isLoopbackHost) && (isPlaceholder(adminPassword) || adminPassword.length < 10)) {
  throw new Error(
    'ADMIN_PASSWORD deve ser uma senha real com pelo menos 10 caracteres ' +
    '(a senha padrão/placeholder é rejeitada) em produção ou com HOST público.'
  );
}

const cookieSecure = env.COOKIE_SECURE === 'true';
if (isProd && !cookieSecure && !isLoopbackHost) {
  console.warn('[config] AVISO: NODE_ENV=production com HOST público e COOKIE_SECURE!=true — o cookie de refresh viajará sem flag Secure. Use HTTPS e COOKIE_SECURE=true.');
} else if (isProd && !cookieSecure) {
  console.warn('[config] AVISO: NODE_ENV=production e COOKIE_SECURE!=true (ok apenas em localhost/HTTP local; atrás de HTTPS use COOKIE_SECURE=true).');
}

module.exports = {
  isProd,
  host,
  isLoopbackHost,
  port: parsePort(env.PORT),
  accessSecret,
  accessTtl: parseTtl(env.ACCESS_TOKEN_TTL),
  refreshDays: parseRefreshDays(env.REFRESH_TOKEN_DAYS),
  corsOrigin: parseCorsOrigin(env.CORS_ORIGIN),
  cookieSecure,
  trustProxy: env.TRUST_PROXY === 'true' ? 1 : (Number(env.TRUST_PROXY) || false),
  integrationEncryptionKey,
  seedDemoCatalog: env.SEED_DEMO_CATALOG === 'true',
  // Raiz do frontend. Mesmo com PUBLIC_DIR apontando para a raiz do repo,
  // app.js só serve a allowlist (index.html, css/, js/, assets/, config.js).
  publicDir: env.PUBLIC_DIR || path.join(__dirname, '..', '..'),
  admin: {
    email: (env.ADMIN_EMAIL || 'admin@meatende.local').trim().toLowerCase(),
    password: adminPassword,
    name: env.ADMIN_NAME || 'Administrador',
    clinicName: env.CLINIC_NAME || 'Clínica Exemplo Teste'
  },
  // Exportado para testes unitários.
  _isPlaceholder: isPlaceholder
};
