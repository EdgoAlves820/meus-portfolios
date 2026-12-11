'use strict';
const test = require('node:test');
const assert = require('node:assert');

process.env.NODE_ENV = 'test';
process.env.JWT_ACCESS_SECRET = 'test-access-secret-1234567890';
process.env.JWT_REFRESH_SECRET = 'test-refresh-secret-1234567890';
process.env.INTEGRATION_ENCRYPTION_KEY = 'test-integration-encryption-key-123456';

const { ROLES, can } = require('../src/rbac');
const { encryptConfig, decryptConfig, sanitizeIntegration } = require('../src/secrets');
const { isRealDate, zonedDateTimeToUtc } = require('../src/routes/appointments');

test('perfis padronizados incluem Recepcionista e não incluem Sócio', () => {
  assert.deepEqual(ROLES, ['GESTOR', 'DIRETOR', 'GERENTE', 'ATENDENTE', 'RECEPCIONISTA']);
  assert.equal(can('RECEPCIONISTA', 'appointments:write'), true);
  assert.equal(can('RECEPCIONISTA', 'patients:delete'), false);
  assert.equal(can('RECEPCIONISTA', 'integrations:read'), false);
  assert.equal(can('SOCIO', 'patients:read'), false);
});

test('config de integração é criptografada e sanitizada', () => {
  const stored = encryptConfig({ token: 'segredo', phoneId: '123' });
  assert.ok(stored.startsWith('enc:v1:'));
  assert.equal(stored.includes('segredo'), false);
  assert.deepEqual(decryptConfig(stored), { token: 'segredo', phoneId: '123' });

  const pub = sanitizeIntegration({ id: 'i1', provider: 'whatsapp', enabled: true, mode: 'sandbox', config: stored });
  assert.equal(pub.configured, true);
  assert.deepEqual(pub.configKeys.sort(), ['phoneId', 'token']);
  assert.equal(JSON.stringify(pub).includes('segredo'), false);
  assert.equal('config' in pub, false);
});

test('datas reais e conversão por fuso da clínica', () => {
  assert.equal(isRealDate('2027-02-31'), false);
  assert.equal(isRealDate('2027-02-28'), true);
  // São Paulo é UTC-3: 10:00 local = 13:00 UTC.
  assert.equal(
    zonedDateTimeToUtc('2027-01-15', '10:00', 'America/Sao_Paulo').toISOString(),
    '2027-01-15T13:00:00.000Z'
  );
});
