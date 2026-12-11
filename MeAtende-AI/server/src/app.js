'use strict';
const fs = require('fs');
const path = require('path');
const express = require('express');
const helmet = require('helmet');
const cors = require('cors');
const cookieParser = require('cookie-parser');
const morgan = require('morgan');
const rateLimit = require('express-rate-limit');
const config = require('./config');
const { errorHandler } = require('./middleware');

/* Allowlist do frontend (C1): o backend NUNCA serve a raiz do repositório.
   Só index.html, config.js (injetado), css/*.css, js/*.js e assets de
   imagem/fonte. server/, prisma/*.db, package.json, README, o standalone
   MeAtendeAI.html e assets/preview.png ficam fora — mesmo com encoding
   (%73erver), barras duplicadas, backslash ou ../ no caminho. */
const STATIC_RULES = [
  { prefix: '/css/', extensions: new Set(['.css']) },
  { prefix: '/js/', extensions: new Set(['.js']) },
  { prefix: '/assets/', extensions: new Set(['.svg', '.png', '.jpg', '.jpeg', '.webp', '.ico', '.woff2']) }
];
const STATIC_DENY = new Set(['/assets/preview.png']);

function normalizeRequestPath(rawPath) {
  let p = String(rawPath || '/');
  // Decodifica repetidamente (%2573erver -> %73erver -> server) com teto.
  for (let i = 0; i < 5; i++) {
    try {
      const decoded = decodeURIComponent(p);
      if (decoded === p) break;
      p = decoded;
    } catch { return null; }
  }
  p = p.replace(/\\/g, '/').replace(/\0/g, '');
  if (!p.startsWith('/')) p = '/' + p;
  // Colapsa // e resolve . e .. sem sair da raiz lógica.
  const parts = [];
  for (const part of p.split('/')) {
    if (part === '' || part === '.') continue;
    if (part === '..') { parts.pop(); continue; }
    parts.push(part);
  }
  return '/' + parts.join('/');
}

function serveFrontend(publicDir) {
  const root = path.resolve(publicDir);
  return (req, res, next) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') return next();
    const normalized = normalizeRequestPath(req.path);
    if (normalized === null) return res.status(400).end();

    let relative = null;
    if (normalized === '/' || normalized === '/index.html') {
      relative = 'index.html';
    } else if (!STATIC_DENY.has(normalized.toLowerCase())) {
      const rule = STATIC_RULES.find(r => normalized.toLowerCase().startsWith(r.prefix));
      if (rule && rule.extensions.has(path.extname(normalized).toLowerCase())) {
        relative = normalized.slice(1);
      }
    }
    if (!relative) return res.status(404).end();

    const filePath = path.resolve(root, relative);
    if (filePath !== root && !filePath.startsWith(root + path.sep)) return res.status(404).end();
    fs.stat(filePath, (err, stat) => {
      if (err || !stat.isFile()) return res.status(404).end();
      res.sendFile(filePath);
    });
  };
}

function createApp(prisma) {
  const app = express();
  app.disable('x-powered-by');
  if (config.trustProxy) app.set('trust proxy', config.trustProxy);
  app.use(helmet({
    contentSecurityPolicy: {
      directives: {
        defaultSrc: ["'self'"],
        // 'unsafe-inline' em script é só pelo script inline de tema do
        // index.html; style inline é usado pela UI. Sem origens externas.
        scriptSrc: ["'self'", "'unsafe-inline'"],
        styleSrc: ["'self'", "'unsafe-inline'"],
        imgSrc: ["'self'", 'data:'],
        fontSrc: ["'self'", 'data:'],
        connectSrc: ["'self'"],
        objectSrc: ["'none'"],
        baseUri: ["'self'"],
        formAction: ["'self'"],
        frameAncestors: ["'none'"]
      }
    },
    referrerPolicy: { policy: 'no-referrer' }
  }));
  // Sem CORS_ORIGIN, só same-origin: nunca refletir qualquer origem com
  // credenciais. "*" já é rejeitado na config.
  const corsOrigins = config.corsOrigin ? config.corsOrigin.split(',').map(s => s.trim()).filter(Boolean) : [];
  app.use(cors({ origin: corsOrigins.length ? corsOrigins : false, credentials: true }));
  app.use(express.json({ limit: '1mb' }));
  app.use(cookieParser());
  if (!config.isProd) {
    // Log sem query string (pode conter dado sensível).
    morgan.token('path-only', req => String(req.originalUrl || '').split('?')[0]);
    app.use(morgan(':method :path-only :status :response-time ms'));
  }

  app.get('/api/health', async (req, res) => {
    let db = 'unknown';
    try {
      if (prisma && typeof prisma.$queryRaw === 'function') {
        await prisma.$queryRaw`SELECT 1`;
        db = 'ok';
      }
    } catch { db = 'error'; }
    const ok = db !== 'error';
    res.status(ok ? 200 : 503).json({ ok, mode: 'api', db, time: new Date().toISOString() });
  });

  app.use('/api', rateLimit({
    windowMs: 15 * 60 * 1000, limit: 1000,
    standardHeaders: true, legacyHeaders: false,
    message: { error: 'Muitas requisições. Tente novamente mais tarde.' }
  }));

  app.use('/api/auth', require('./routes/auth').build(prisma));
  app.use('/api/bootstrap', require('./routes/bootstrap').build(prisma));
  app.use('/api/users', require('./routes/users').build(prisma));
  app.use('/api/patients', require('./routes/patients').build(prisma));
  app.use('/api/appointments', require('./routes/appointments').build(prisma));
  const catalog = require('./routes/catalog').build(prisma);
  app.use('/api/doctors', catalog.doctors);
  app.use('/api/appt-types', catalog.types);
  app.use('/api/settings', require('./routes/settings').build(prisma));
  app.use('/api/integrations', require('./routes/integrations').build(prisma));
  app.use('/api/leads', require('./routes/leads').build(prisma));
  app.use('/api/audit', require('./routes/audit').build(prisma));
  app.use('/api/metrics', require('./routes/metrics').build(prisma));

  app.use('/api', (req, res) => res.status(404).json({ error: 'Rota não encontrada.' }));

  // Modo real: o backend injeta a configuração de API (nunca o config.js
  // do disco, que é o da demo).
  app.get('/config.js', (req, res) => {
    res.type('application/javascript').send('window.MEATENDE_CONFIG = { mode: "api", apiBaseUrl: "/api" };\n');
  });

  app.use(serveFrontend(config.publicDir));
  app.use((req, res) => res.status(404).end());

  app.use(errorHandler);
  return app;
}

module.exports = { createApp, normalizeRequestPath };
