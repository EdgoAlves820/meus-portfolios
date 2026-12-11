'use strict';
const crypto = require('crypto');
const config = require('./config');

const PREFIX = 'enc:v1:';

function key() {
  // A chave de ambiente pode ser qualquer segredo longo; derivamos 32 bytes
  // para AES-256-GCM sem exigir que o operador gere base64 no formato exato.
  return crypto.createHash('sha256').update(String(config.integrationEncryptionKey)).digest();
}

function encryptConfig(value) {
  const plain = JSON.stringify(value || {});
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key(), iv);
  const encrypted = Buffer.concat([cipher.update(plain, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return PREFIX + [iv, tag, encrypted].map(b => b.toString('base64url')).join(':');
}

function isLegacyPlaintext(stored) {
  return !!stored && !String(stored).startsWith(PREFIX);
}

function decryptConfig(stored) {
  if (!stored) return {};
  if (isLegacyPlaintext(stored)) {
    // Compatibilidade com registros antigos em JSON puro. Eles são
    // recriptografados ao serem lidos (ensureEncrypted) ou no próximo PATCH.
    try { return JSON.parse(stored); } catch { return {}; }
  }
  try {
    const [ivRaw, tagRaw, dataRaw] = String(stored).slice(PREFIX.length).split(':');
    const decipher = crypto.createDecipheriv('aes-256-gcm', key(), Buffer.from(ivRaw, 'base64url'));
    decipher.setAuthTag(Buffer.from(tagRaw, 'base64url'));
    const plain = Buffer.concat([
      decipher.update(Buffer.from(dataRaw, 'base64url')),
      decipher.final()
    ]).toString('utf8');
    return JSON.parse(plain);
  } catch {
    // Sem logar valor nem detalhe do conteúdo: só o fato da falha
    // (chave trocada/corrompido). A config é tratada como vazia.
    console.error('[integrations] falha ao descriptografar config de integração (chave alterada ou dado corrompido); tratando como não configurada.');
    return {};
  }
}

/* Se a linha ainda está em JSON puro (legado), regrava criptografada.
   Retorna a linha (possivelmente atualizada). Nunca loga valores. */
async function ensureEncrypted(prisma, row) {
  if (!row || !row.id || !isLegacyPlaintext(row.config)) return row;
  try {
    const encrypted = encryptConfig(decryptConfig(row.config));
    const updated = await prisma.integration.update({ where: { id: row.id }, data: { config: encrypted } });
    console.warn(`[integrations] config legada em JSON puro recriptografada (provider=${row.provider}).`);
    return updated;
  } catch {
    console.error('[integrations] não foi possível recriptografar config legada; ela será regravada no próximo PATCH.');
    return row;
  }
}

function sanitizeIntegration(row) {
  if (!row) return null;
  const cfg = decryptConfig(row.config);
  const configKeys = Object.keys(cfg || {}).filter(k => cfg[k] !== '' && cfg[k] != null);
  return {
    id: row.id || null,
    provider: row.provider,
    enabled: !!row.enabled,
    mode: row.mode || 'sandbox',
    configured: configKeys.length > 0,
    configKeys
    // Nunca devolver valores de config (token/chave) para o frontend.
  };
}

module.exports = { encryptConfig, decryptConfig, sanitizeIntegration, isLegacyPlaintext, ensureEncrypted };
