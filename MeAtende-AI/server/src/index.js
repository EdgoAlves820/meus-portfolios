'use strict';
const config = require('./config');
const { prisma } = require('./prisma');
const { createApp } = require('./app');

const app = createApp(prisma);
// Bind padrão só em 127.0.0.1 (HOST configurável). Expor na rede exige
// HOST=0.0.0.0 explícito — e aí config já rejeita placeholders/senha padrão.
const server = app.listen(config.port, config.host, () => {
  console.log(`MeAtende AI API ouvindo em http://${config.host}:${config.port}`);
  if (!config.isLoopbackHost) {
    console.warn('[boot] AVISO: HOST público — coloque atrás de HTTPS/proxy reverso e defina COOKIE_SECURE=true.');
  }
});

async function shutdown() {
  server.close(async () => { await prisma.$disconnect(); process.exit(0); });
  setTimeout(() => process.exit(1), 5000).unref();
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
