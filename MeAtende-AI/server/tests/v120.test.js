'use strict';
/* Testes v1.2.0 sem banco real (fake Prisma em memória): rodam mesmo
   quando o download do engine do Prisma falha. A integração com SQLite
   de verdade fica em api.test.js (CI). */
const test = require('node:test');
const assert = require('node:assert');
const http = require('http');
const { spawnSync } = require('child_process');
const path = require('path');
const request = require('supertest');

process.env.NODE_ENV = 'test';
process.env.JWT_ACCESS_SECRET = 'test-access-secret-0123456789abcdef';
process.env.INTEGRATION_ENCRYPTION_KEY = 'test-integration-key-0123456789abcdef';

const { createApp } = require('../src/app');
const { signAccessToken } = require('../src/auth');
const { dateKeyInTimezone } = require('../src/routes/metrics');

/* ---------- fake Prisma mínimo ---------- */
let seq = 0;
function matches(row, where = {}) {
  return Object.entries(where).every(([key, cond]) => {
    if (key === 'OR') return cond.some(w => matches(row, w));
    if (cond && typeof cond === 'object' && !(cond instanceof Date)) {
      if ('not' in cond) return row[key] !== cond.not;
      if ('gte' in cond && !(row[key] >= cond.gte)) return false;
      if ('lte' in cond && !(row[key] <= cond.lte)) return false;
      if ('lt' in cond && !(row[key] < cond.lt)) return false;
      if ('contains' in cond) return String(row[key] || '').includes(cond.contains);
      return true;
    }
    return row[key] === cond;
  });
}
function collection(rows, hooks = {}) {
  return {
    rows,
    async findUnique({ where, include } = {}) {
      const row = rows.find(r => matches(r, where)) || null;
      return row && hooks.attach ? hooks.attach({ ...row }, include) : (row && { ...row });
    },
    async findFirst({ where } = {}) {
      const row = rows.find(r => matches(r, where));
      return row ? { ...row } : null;
    },
    async findMany({ where = {}, take, include } = {}) {
      let out = rows.filter(r => matches(r, where)).map(r => ({ ...r }));
      if (hooks.attach) out = out.map(r => hooks.attach(r, include));
      return take ? out.slice(0, take) : out;
    },
    async create({ data }) {
      const row = { id: data.id || `id-${++seq}`, createdAt: new Date(), updatedAt: new Date(), ...data };
      rows.push(row);
      return { ...row };
    },
    async update({ where, data }) {
      const row = rows.find(r => matches(r, where));
      if (!row) { const e = new Error('not found'); e.code = 'P2025'; throw e; }
      Object.assign(row, data, { updatedAt: new Date() });
      return { ...row };
    },
    async updateMany({ where = {}, data }) {
      let count = 0;
      for (const row of rows) if (matches(row, where)) { Object.assign(row, data); count++; }
      return { count };
    },
    async delete({ where }) {
      const i = rows.findIndex(r => matches(r, where));
      if (i < 0) { const e = new Error('not found'); e.code = 'P2025'; throw e; }
      return rows.splice(i, 1)[0];
    },
    async deleteMany({ where = {} } = {}) {
      const before = rows.length;
      for (let i = rows.length - 1; i >= 0; i--) if (matches(rows[i], where)) rows.splice(i, 1);
      return { count: before - rows.length };
    },
    async count({ where = {} } = {}) { return rows.filter(r => matches(r, where)).length; },
    async upsert({ where, create, update }) {
      const flatWhere = where.clinicId_provider
        ? { clinicId: where.clinicId_provider.clinicId, provider: where.clinicId_provider.provider }
        : where;
      const row = rows.find(r => matches(r, flatWhere));
      if (row) { Object.assign(row, update); return { ...row }; }
      return this.create({ data: create });
    }
  };
}

const clinic = {
  id: 'clinic1', name: 'Clínica Teste', segment: 'Clínicas', phone: '123',
  address: 'Rua X', greeting: 'Olá', timezone: 'America/Sao_Paulo'
};
const settingRow = {
  id: 'setting1', clinicId: 'clinic1', exchangeUsd: 0.185, exchangeEur: 0.17,
  autopilot: true, autopilotMode: 'full',
  autopilotOptions: '{"confidence":70,"offhours":true,"followup":true,"remind":true}',
  workingHours: '{"0":null,"1":{"open":"07:00","close":"16:30"},"2":{"open":"07:00","close":"16:30"},"3":{"open":"07:00","close":"16:30"},"4":{"open":"07:00","close":"16:30"},"5":{"open":"07:00","close":"16:30"},"6":{"open":"08:00","close":"13:00"}}',
  holidays: '[]', appointmentBufferMinutes: 0,
  playbook: '{"pb1":true,"pb2":true,"pb3":true,"pb4":true,"pb5":true,"pb6":true}',
  quickReplies: '[]',
  aiAgent: JSON.stringify({
    prompt: '', guardrails: { g1: true, g2: true, g3: true, g4: true, g5: true, g6: true, g7: true, g8: true, g9: true, g10: true },
    channels: { whatsapp: false, instagram: false, webchat: false, telegram: false },
    knowledge: [], tone: { formality: 35, warmth: 85, length: 40, emoji: 55 }, procedures: [], versions: []
  })
};
const users = [
  { id: 'u-gestor', clinicId: 'clinic1', email: 'gestor@test.local', name: 'Gestor', role: 'GESTOR', active: true, passwordHash: 'x' },
  { id: 'u-diretor', clinicId: 'clinic1', email: 'diretor@test.local', name: 'Diretor', role: 'DIRETOR', active: true, passwordHash: 'x' },
  { id: 'u-gerente', clinicId: 'clinic1', email: 'gerente@test.local', name: 'Gerente', role: 'GERENTE', active: true, passwordHash: 'x' },
  { id: 'u-recep', clinicId: 'clinic1', email: 'recep@test.local', name: 'Recep', role: 'RECEPCIONISTA', active: true, passwordHash: 'x' }
];
const todayKey = dateKeyInTimezone(new Date(), 'America/Sao_Paulo');

const db = {
  clinic: collection([clinic], {
    attach(row, include) { if (include?.setting) row.setting = { ...settingRow }; return row; }
  }),
  setting: collection([settingRow]),
  user: collection(users, {
    attach(row, include) { if (include?.clinic) row.clinic = { ...clinic }; return row; }
  }),
  doctor: collection([
    { id: 'd1', clinicId: 'clinic1', name: 'Dra. Ativa', spec: 'Geral', active: true },
    { id: 'd-off', clinicId: 'clinic1', name: 'Dr. Inativo', spec: 'Geral', active: false }
  ]),
  appointmentType: collection([
    { id: 't1', clinicId: 'clinic1', name: 'Consulta', duration: 30, price: 150, color: '#2D8182' }
  ]),
  patient: collection([{ id: 'p1', clinicId: 'clinic1', name: 'Paciente Um', phone: '', email: '', notes: 'segredo clínico' }]),
  appointment: collection([
    { id: 'a-done', clinicId: 'clinic1', patientId: 'p1', patientName: 'Paciente Um', doctorId: 'd1', typeId: 't1', date: todayKey, time: '08:00', duration: 30, status: 'done', source: 'manual', notes: 'nota sensível' },
    { id: 'a-conf', clinicId: 'clinic1', patientId: null, patientName: 'Outro', doctorId: 'd1', typeId: 't1', date: todayKey, time: '09:00', duration: 30, status: 'confirmed', source: 'manual', notes: '' }
  ], {
    attach(row, include) {
      if (include?.type) row.type = db.appointmentType.rows.find(t => t.id === row.typeId) || null;
      return row;
    }
  }),
  lead: collection([{ id: 'l1', clinicId: 'clinic1', name: 'Lead Um', desc: '', value: 200, stage: 'lead', phone: '' }]),
  integration: collection([
    { id: 'i1', clinicId: 'clinic1', provider: 'whatsapp', enabled: true, mode: 'sandbox', config: JSON.stringify({ token: 'legado-secreto' }) }
  ]),
  auditLog: collection([]),
  refreshToken: collection([]),
  async $queryRaw() { return [{ ok: 1 }]; },
  async $transaction(fn) { return fn(db); }
};
// setting/clinic compartilham a mesma linha de setting
db.setting.rows[0] = settingRow;

const app = createApp(db);
const token = role => signAccessToken(users.find(u => u.role === role));
const auth = role => ({ Authorization: `Bearer ${token(role)}` });

function futureWeekdayKey() {
  const d = new Date(); d.setDate(d.getDate() + 7);
  while (d.getDay() === 0 || d.getDay() === 6) d.setDate(d.getDate() + 1);
  return d.toISOString().slice(0, 10);
}
function rawGet(rawPath) {
  return new Promise((resolve, reject) => {
    const server = app.listen(0, '127.0.0.1', () => {
      http.get({ host: '127.0.0.1', port: server.address().port, path: rawPath }, res => {
        let body = '';
        res.on('data', c => { body += c; });
        res.on('end', () => server.close(() => resolve({ status: res.statusCode, body })));
      }).on('error', err => server.close(() => reject(err)));
    });
  });
}

/* C1 — travessia/encoding nunca entrega server/banco/standalone */
test('C1: allowlist estática bloqueia travessia e encoding', async () => {
  for (const p of [
    '/%73erver/prisma/dev.db', '/server/prisma/dev.db', '/server/src/config.js',
    '/%2e%2e/server/.env', '/..%2fserver%2f.env', '/css/../server/.env',
    '/package.json', '/MeAtendeAI.html', '/assets/preview.png', '/README.md',
    '/js/../server/package.json', '//server//src//config.js', '/%252e%252e/server/.env'
  ]) {
    const res = await rawGet(p);
    assert.equal(res.status, 404, `${p} deveria ser 404, foi ${res.status}`);
  }
  assert.equal((await rawGet('/')).status, 200);
  assert.equal((await rawGet('/css/base.css')).status, 200);
  assert.equal((await rawGet('/js/app.js')).status, 200);
  const cfg = await rawGet('/config.js');
  assert.equal(cfg.status, 200);
  assert.match(cfg.body, /mode: "api"/);
});

/* C2 — placeholders/senha padrão rejeitados em produção e HOST público */
test('C2: config rejeita placeholder e senha padrão fora de localhost/dev', () => {
  const run = extraEnv => spawnSync(process.execPath,
    ['-e', "require('./src/config'); console.log('boot-ok')"],
    {
      cwd: path.join(__dirname, '..'),
      env: { ...process.env, ...extraEnv },
      encoding: 'utf8'
    });
  const realSecrets = {
    JWT_ACCESS_SECRET: 'segredo-real-de-teste-0123456789abcdef',
    INTEGRATION_ENCRYPTION_KEY: 'outro-segredo-real-0123456789abcdef'
  };
  let r = run({ NODE_ENV: 'production', ...realSecrets, ADMIN_PASSWORD: 'SenhaForte@2026', JWT_ACCESS_SECRET: 'troque-por-um-segredo-longo-e-aleatorio' });
  assert.notEqual(r.status, 0, 'placeholder JWT em produção deve falhar');
  r = run({ NODE_ENV: 'production', ...realSecrets, ADMIN_PASSWORD: 'Troque@123456' });
  assert.notEqual(r.status, 0, 'senha padrão em produção deve falhar');
  r = run({ NODE_ENV: 'development', HOST: '0.0.0.0', ...realSecrets, ADMIN_PASSWORD: 'Troque@123456' });
  assert.notEqual(r.status, 0, 'senha padrão com HOST público deve falhar');
  r = run({ NODE_ENV: 'production', HOST: '127.0.0.1', ...realSecrets, ADMIN_PASSWORD: 'SenhaForte@2026', CORS_ORIGIN: '*' });
  assert.notEqual(r.status, 0, 'CORS * deve falhar');
  r = run({ NODE_ENV: 'production', HOST: '127.0.0.1', ...realSecrets, ADMIN_PASSWORD: 'SenhaForte@2026' });
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /boot-ok/);
});

/* A1 — DIRETOR não escala para GESTOR */
test('A1: diretor não cria/promove/altera gestor', async () => {
  let res = await request(app).post('/api/users').set(auth('DIRETOR'))
    .send({ name: 'Novo Gestor', email: 'novo@test.local', password: 'SenhaForte@2026', role: 'GESTOR' });
  assert.equal(res.status, 403);
  res = await request(app).patch('/api/users/u-gestor').set(auth('DIRETOR')).send({ password: 'SenhaForte@2026' });
  assert.equal(res.status, 403);
  res = await request(app).patch('/api/users/u-diretor').set(auth('DIRETOR')).send({ role: 'GESTOR' });
  assert.equal(res.status, 403);
  res = await request(app).delete('/api/users/u-gestor').set(auth('DIRETOR'));
  assert.equal(res.status, 403);
  res = await request(app).post('/api/users').set(auth('GESTOR'))
    .send({ name: 'Outro Gestor', email: 'outro@test.local', password: 'SenhaForte@2026', role: 'GESTOR' });
  assert.equal(res.status, 201);
  res = await request(app).patch('/api/users/u-gestor').set(auth('GESTOR')).send({ active: false });
  assert.equal(res.status, 400, 'não desativa a si mesmo');
});

/* M1 + settings JSON + RBAC recepcionista */
test('M1/settings: bootstrap filtrado e JSON persistido com RBAC', async () => {
  let res = await request(app).get('/api/bootstrap').set(auth('RECEPCIONISTA'));
  assert.equal(res.status, 200);
  assert.deepEqual(Object.keys(res.body.clinic).sort(), ['id', 'name', 'timezone']);
  assert.equal('aiAgent' in res.body.setting, false);
  assert.equal(res.body.setting.playbook.pb1, true);
  assert.deepEqual(res.body.setting.quickReplies, []);
  assert.ok(res.body.setting.workingHours);
  assert.equal(res.body.doctors.length, 2);
  assert.equal(res.body.users, undefined);
  assert.deepEqual(res.body.integrations, []);
  assert.equal(res.body.leads.length, 1);

  res = await request(app).patch('/api/settings').set(auth('RECEPCIONISTA')).send({ autopilot: false });
  assert.equal(res.status, 403);
  res = await request(app).get('/api/settings').set(auth('RECEPCIONISTA'));
  assert.equal(res.status, 403);
  res = await request(app).get('/api/metrics').set(auth('RECEPCIONISTA'));
  assert.equal(res.status, 403, 'recepcionista sem metrics');

  res = await request(app).patch('/api/settings').set(auth('GESTOR')).send({
    playbook: { pb2: false },
    quickReplies: [{ id: 'qr1', trigger: 'preço', text: 'R$ 150' }],
    aiAgent: { prompt: 'Você é a Sophia.', guardrails: { g3: false } },
    autopilotMode: 'hybrid',
    autopilotOptions: { confidence: 80 }
  });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  assert.equal(res.body.setting.playbook.pb2, false);
  assert.equal(res.body.setting.playbook.pb1, true, 'merge preserva demais chaves');
  assert.equal(res.body.setting.quickReplies[0].trigger, 'preço');
  assert.equal(res.body.setting.aiAgent.prompt, 'Você é a Sophia.');
  assert.equal(res.body.setting.aiAgent.guardrails.g3, false);
  assert.equal(res.body.setting.aiAgent.guardrails.g1, true);
  assert.equal(res.body.setting.autopilotMode, 'hybrid');
  assert.equal(res.body.setting.autopilotOptions.confidence, 80);
  assert.equal(res.body.setting.autopilotOptions.offhours, true);

  res = await request(app).get('/api/bootstrap').set(auth('GESTOR'));
  assert.equal(res.body.setting.aiAgent.prompt, 'Você é a Sophia.', 'bootstrap devolve persistido');
  assert.equal(res.body.setting.quickReplies.length, 1);

  res = await request(app).patch('/api/settings').set(auth('GESTOR'))
    .send({ quickReplies: [{ id: 'x', trigger: 'a', text: 'b', token: 'segredo' }] });
  assert.equal(res.status, 400, 'chave de segredo rejeitada');
  res = await request(app).patch('/api/settings').set(auth('GESTOR')).send({ holidays: ['2026-02-31'] });
  assert.equal(res.status, 400, 'feriado precisa ser data real');
  res = await request(app).patch('/api/settings').set(auth('GESTOR')).send({ autopilotMode: 'turbo' });
  assert.equal(res.status, 400);
});

/* Catálogo RBAC + id do cliente ignorado; leads RBAC */
test('catálogo e leads respeitam RBAC; id do cliente é ignorado', async () => {
  let res = await request(app).post('/api/appt-types').set(auth('RECEPCIONISTA'))
    .send({ name: 'Retorno', duration: 20, price: 100, color: '#0f766e' });
  assert.equal(res.status, 403);
  res = await request(app).post('/api/appt-types').set(auth('GERENTE'))
    .send({ name: 'Retorno', duration: 20, price: 100, color: '#0f766e' });
  assert.equal(res.status, 403, 'gerente só lê catálogo');
  res = await request(app).post('/api/appt-types').set(auth('GESTOR'))
    .send({ id: 't-cliente', name: 'Retorno', duration: 20, price: 100, color: '#0f766e' });
  assert.equal(res.status, 201);
  assert.notEqual(res.body.id, 't-cliente');
  const typeId = res.body.id;
  res = await request(app).patch(`/api/appt-types/${typeId}`).set(auth('DIRETOR')).send({ price: 120 });
  assert.equal(res.status, 200);
  assert.equal(res.body.price, 120);

  res = await request(app).post('/api/leads').set(auth('RECEPCIONISTA')).send({ name: 'Lead Novo' });
  assert.equal(res.status, 403);
  res = await request(app).post('/api/leads').set(auth('GERENTE'))
    .send({ id: 'l-cliente', name: 'Lead Novo', value: 300, stage: 'qualified' });
  assert.equal(res.status, 201);
  assert.notEqual(res.body.id, 'l-cliente');
  res = await request(app).patch(`/api/leads/${res.body.id}`).set(auth('GERENTE')).send({ stage: 'scheduled' });
  assert.equal(res.status, 200);
  assert.equal(res.body.stage, 'scheduled');
  res = await request(app).get('/api/leads').set(auth('RECEPCIONISTA'));
  assert.equal(res.status, 200);
});

/* M4 — metrics/audit validados; M9 receita honesta */
test('M4/M9: metrics e audit sem 500, receita só de done', async () => {
  let res = await request(app).get('/api/metrics?days=abc').set(auth('GESTOR'));
  assert.equal(res.status, 400);
  res = await request(app).get('/api/metrics?days=7').set(auth('GESTOR'));
  assert.equal(res.status, 200);
  assert.equal(res.body.days.length, 7);
  const today = res.body.days[res.body.days.length - 1];
  assert.equal(today.date, todayKey);
  assert.equal(today.revenue, 150, 'só done conta como realizada');
  assert.equal(today.expectedRevenue, 150, 'confirmed é prevista');
  assert.equal(today.chats, null);
  assert.equal(today.slaOk, null);
  assert.equal(res.body.meta.timezone, 'America/Sao_Paulo');
  res = await request(app).get('/api/metrics').set(auth('GESTOR'));
  assert.equal(res.status, 200);
  assert.equal(res.body.days.length, 90, 'days padrão 90');
  res = await request(app).get('/api/audit?limit=abc').set(auth('GESTOR'));
  assert.equal(res.status, 400);
  res = await request(app).get('/api/audit?limit=99999').set(auth('GESTOR'));
  assert.equal(res.status, 200);
});

/* M2/M3 — agenda */
test('M2/M3: médico inativo, done futuro, cancelado passado e PATCH patientId', async () => {
  const date = futureWeekdayKey();
  let res = await request(app).post('/api/appointments').set(auth('RECEPCIONISTA'))
    .send({ patientName: 'Teste', doctorId: 'd-off', typeId: 't1', date, time: '10:00' });
  assert.equal(res.status, 400, 'médico inativo');
  res = await request(app).post('/api/appointments').set(auth('GESTOR'))
    .send({ patientName: 'Teste', doctorId: 'd1', typeId: 't1', date, time: '10:00', status: 'done' });
  assert.equal(res.status, 400, 'done futuro');
  res = await request(app).post('/api/appointments').set(auth('RECEPCIONISTA'))
    .send({ patientName: 'Teste', doctorId: 'd1', typeId: 't1', date: '2020-01-06', time: '10:00', status: 'cancelled' });
  assert.equal(res.status, 403, 'cancelar passado exige permissão maior');
  res = await request(app).post('/api/appointments').set(auth('GERENTE'))
    .send({ patientName: 'Teste', doctorId: 'd1', typeId: 't1', date: '2020-01-06', time: '10:00', status: 'cancelled' });
  assert.equal(res.status, 201);

  res = await request(app).post('/api/appointments').set(auth('RECEPCIONISTA'))
    .send({ id: 'a-cliente', patientName: 'Nome Provisório', doctorId: 'd1', typeId: 't1', date, time: '11:00' });
  assert.equal(res.status, 201);
  assert.notEqual(res.body.id, 'a-cliente');
  const apptId = res.body.id;
  res = await request(app).patch(`/api/appointments/${apptId}`).set(auth('RECEPCIONISTA'))
    .send({ patientId: 'p1' });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  assert.equal(res.body.patientId, 'p1');
  assert.equal(res.body.patientName, 'Paciente Um', 'nome sincronizado do paciente vinculado');
  res = await request(app).patch(`/api/appointments/${apptId}`).set(auth('RECEPCIONISTA'))
    .send({ id: 'id-trocado' });
  assert.equal(res.status, 400, 'PATCH não aceita id no corpo');
  res = await request(app).patch(`/api/appointments/${apptId}`).set(auth('RECEPCIONISTA'))
    .send({ patientId: 'p-outra-clinica' });
  assert.equal(res.status, 400);
});

/* LGPD + legado de integração */
test('excluir paciente anonimiza agendamentos; legado JSON é recriptografado', async () => {
  let res = await request(app).get('/api/integrations').set(auth('GESTOR'));
  assert.equal(res.status, 200);
  assert.equal(JSON.stringify(res.body).includes('legado-secreto'), false);
  assert.ok(db.integration.rows[0].config.startsWith('enc:v1:'), 'legado recriptografado ao ler');

  res = await request(app).delete('/api/patients/p1').set(auth('RECEPCIONISTA'));
  assert.equal(res.status, 403);
  res = await request(app).delete('/api/patients/p1').set(auth('GERENTE'));
  assert.equal(res.status, 200);
  const appt = db.appointment.rows.find(a => a.id === 'a-done');
  assert.equal(appt.patientName, 'Paciente excluído');
  assert.equal(appt.notes, '');
});
