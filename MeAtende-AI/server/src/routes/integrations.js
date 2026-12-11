'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm, audit } = require('../middleware');
const { encryptConfig, sanitizeIntegration, ensureEncrypted } = require('../secrets');

/* Integrações continuam SANDBOX honesto: nenhum provedor real é chamado.
   mode diferente de 'sandbox' é rejeitado. Config é criptografada
   (AES-256-GCM) e nunca devolvida; registros legados em JSON puro são
   recriptografados ao serem lidos. */
const PROVIDERS = ['whatsapp', 'llm', 'google_calendar', 'payments', 'crm', 'webhook'];
const patchSchema = z.object({
  enabled: z.boolean().optional(),
  mode: z.enum(['sandbox']).default('sandbox'),
  config: z.record(z.string().max(80), z.union([z.string().max(4000), z.number(), z.boolean()]))
    .refine(obj => Object.keys(obj).length <= 20, { message: 'config com chaves demais.' })
    .optional()
}).strict();

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));

  router.get('/', requirePerm('integrations:read'), asyncHandler(async (req, res) => {
    const rows = await prisma.integration.findMany({ where: { clinicId: req.user.clinicId } });
    const migrated = [];
    for (const row of rows) migrated.push(await ensureEncrypted(prisma, row));
    const byProvider = Object.fromEntries(migrated.map(r => [r.provider, r]));
    res.json(PROVIDERS.map(p => sanitizeIntegration(byProvider[p] || { provider: p, enabled: false, mode: 'sandbox', config: '{}' })));
  }));

  router.patch('/:provider', requirePerm('integrations:write'), asyncHandler(async (req, res) => {
    const provider = req.params.provider;
    if (!PROVIDERS.includes(provider)) return res.status(404).json({ error: 'Provedor desconhecido.' });
    const data = patchSchema.parse(req.body);
    // Sem config nova, preserva a existente já criptografada (e migra legado).
    let preservedConfig;
    if (!data.config) {
      const existing = await prisma.integration.findUnique({
        where: { clinicId_provider: { clinicId: req.user.clinicId, provider } }
      });
      if (existing) preservedConfig = (await ensureEncrypted(prisma, existing)).config;
    }
    const row = await prisma.integration.upsert({
      where: { clinicId_provider: { clinicId: req.user.clinicId, provider } },
      create: {
        clinicId: req.user.clinicId,
        provider,
        enabled: data.enabled ?? false,
        mode: 'sandbox',
        config: encryptConfig(data.config || {})
      },
      update: {
        enabled: data.enabled ?? undefined,
        mode: 'sandbox',
        config: data.config ? encryptConfig(data.config) : preservedConfig
      }
    });
    await audit(prisma, req, 'update', 'integration', row.id, { provider, enabled: row.enabled });
    res.json(sanitizeIntegration(row));
  }));

  router.post('/:provider/test', requirePerm('integrations:write'), asyncHandler(async (req, res) => {
    const provider = req.params.provider;
    if (!PROVIDERS.includes(provider)) return res.status(404).json({ error: 'Provedor desconhecido.' });
    await audit(prisma, req, 'test', 'integration', provider, { mode: 'sandbox' });
    res.json({ ok: true, provider, mode: 'sandbox', message: 'Teste em sandbox concluído. Nenhuma chamada externa real foi realizada.' });
  }));

  return router;
}
module.exports = { build, PROVIDERS };
