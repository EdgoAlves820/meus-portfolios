'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');
const request = require('supertest');

process.env.NODE_ENV = 'test';
process.env.DATABASE_URL = 'file:./test.db';
process.env.JWT_ACCESS_SECRET = 'test-access-secret-1234567890';
// JWT_REFRESH_SECRET não é mais exigido (refresh opaco).
process.env.INTEGRATION_ENCRYPTION_KEY = 'test-integration-encryption-key-123456';
process.env.ADMIN_PASSWORD = 'Teste@123456';

const dbPath = path.join(__dirname, '..', 'prisma', 'test.db');
for (const f of [dbPath, dbPath + '-journal', dbPath + '-wal', dbPath + '-shm']) { try { fs.unlinkSync(f); } catch {} }
execSync('npx prisma migrate deploy', { cwd: path.join(__dirname, '..'), env: process.env, stdio: 'ignore' });

const { prisma } = require('../src/prisma');
const { createApp } = require('../src/app');
const { hashPassword } = require('../src/auth');

let app, clinic, adminToken, recepToken;

function nextWeekdayKey() {
  const d = new Date();
  d.setDate(d.getDate() + 1);
  while (d.getDay() === 0 || d.getDay() === 6) d.setDate(d.getDate() + 1);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

test.before(async () => {
  clinic = await prisma.clinic.create({ data: { name: 'Clínica Teste' } });
  await prisma.setting.create({ data: { clinicId: clinic.id } });
  await prisma.user.create({ data: { clinicId: clinic.id, email: 'admin@test.local', name: 'Admin', role: 'GESTOR', passwordHash: await hashPassword('Teste@123456') } });
  await prisma.user.create({ data: { clinicId: clinic.id, email: 'recep@test.local', name: 'Recepcionista', role: 'RECEPCIONISTA', passwordHash: await hashPassword('Teste@123456') } });
  await prisma.doctor.create({ data: { id: 'd-test', clinicId: clinic.id, name: 'Dr. Teste', spec: 'Geral' } });
  const other = await prisma.clinic.create({ data: { name: 'Outra Clínica' } });
  await prisma.doctor.create({ data: { id: 'd-other', clinicId: other.id, name: 'Dr. Outra', spec: 'Geral' } });
  app = createApp(prisma);
  const a = await request(app).post('/api/auth/login').send({ email: 'admin@test.local', password: 'Teste@123456' });
  adminToken = a.body.accessToken;
  const s = await request(app).post('/api/auth/login').send({ email: 'recep@test.local', password: 'Teste@123456' });
  recepToken = s.body.accessToken;
});

test.after(async () => { await prisma.$disconnect(); });

test('health', async () => {
  const res = await request(app).get('/api/health');
  assert.equal(res.status, 200);
  assert.equal(res.body.ok, true);
});

test('login inválido retorna 401', async () => {
  const res = await request(app).post('/api/auth/login').send({ email: 'admin@test.local', password: 'errada' });
  assert.equal(res.status, 401);
});

test('bootstrap exige autenticação', async () => {
  const res = await request(app).get('/api/bootstrap');
  assert.equal(res.status, 401);
});

test('RBAC: recepcionista cria paciente, mas não apaga nem vê integrações', async () => {
  const created = await request(app).post('/api/patients')
    .set('Authorization', `Bearer ${recepToken}`).send({ name: 'Paciente Recepção' });
  assert.equal(created.status, 201);

  const del = await request(app).delete(`/api/patients/${created.body.id}`)
    .set('Authorization', `Bearer ${recepToken}`);
  assert.equal(del.status, 403);

  const integrations = await request(app).get('/api/integrations')
    .set('Authorization', `Bearer ${recepToken}`);
  assert.equal(integrations.status, 403);

  const bootstrap = await request(app).get('/api/bootstrap')
    .set('Authorization', `Bearer ${recepToken}`);
  assert.equal(bootstrap.status, 200);
  assert.deepEqual(bootstrap.body.integrations, []);
  assert.equal(bootstrap.body.user.role, 'recepcionista');
});

test('integração guarda segredo criptografado e nunca devolve o valor', async () => {
  const secret = 'token-super-secreto-de-teste';
  const patch = await request(app).patch('/api/integrations/whatsapp')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({ enabled: true, config: { token: secret, phoneId: '123' } });
  assert.equal(patch.status, 200);
  assert.equal(patch.body.configured, true);
  assert.equal(JSON.stringify(patch.body).includes(secret), false);
  assert.equal('config' in patch.body, false);

  const row = await prisma.integration.findFirst({ where: { clinicId: clinic.id, provider: 'whatsapp' } });
  assert.ok(row.config.startsWith('enc:v1:'));
  assert.equal(row.config.includes(secret), false);

  const list = await request(app).get('/api/integrations').set('Authorization', `Bearer ${adminToken}`);
  assert.equal(JSON.stringify(list.body).includes(secret), false);
});

test('admin cria paciente e agendamento futuro em dia útil', async () => {
  const p = await request(app).post('/api/patients').set('Authorization', `Bearer ${adminToken}`).send({ name: 'Paciente Teste', phone: '79999990000' });
  assert.equal(p.status, 201);
  const date = nextWeekdayKey();
  const a = await request(app).post('/api/appointments').set('Authorization', `Bearer ${adminToken}`)
    .send({ patientName: 'Paciente Teste', patientId: p.body.id, doctorId: 'd-test', date, time: '10:00' });
  assert.equal(a.status, 201);
  assert.equal(a.body.date, date);

  const conflict = await request(app).post('/api/appointments').set('Authorization', `Bearer ${adminToken}`)
    .send({ patientName: 'Outro Paciente', doctorId: 'd-test', date, time: '10:15' });
  assert.equal(conflict.status, 409);
});

test('agendamento inválido é bloqueado: passado, 31/02, fora do horário e médico de outra clínica', async () => {
  const past = await request(app).post('/api/appointments').set('Authorization', `Bearer ${adminToken}`)
    .send({ patientName: 'Passado', date: '2020-01-01', time: '10:00' });
  assert.equal(past.status, 400);

  const invalid = await request(app).post('/api/appointments').set('Authorization', `Bearer ${adminToken}`)
    .send({ patientName: 'Data Inválida', date: '2027-02-31', time: '10:00' });
  assert.equal(invalid.status, 400);

  const outside = await request(app).post('/api/appointments').set('Authorization', `Bearer ${adminToken}`)
    .send({ patientName: 'Fora do Horário', date: nextWeekdayKey(), time: '20:00' });
  assert.equal(outside.status, 400);

  const crossClinic = await request(app).post('/api/appointments').set('Authorization', `Bearer ${adminToken}`)
    .send({ patientName: 'Outra Clínica', doctorId: 'd-other', date: nextWeekdayKey(), time: '11:00' });
  assert.equal(crossClinic.status, 400);
});

test('PATCH não troca id do agendamento', async () => {
  const list = await request(app).get('/api/appointments').set('Authorization', `Bearer ${adminToken}`);
  const appt = list.body[0];
  const res = await request(app).patch(`/api/appointments/${appt.id}`)
    .set('Authorization', `Bearer ${adminToken}`).send({ id: 'id-trocado' });
  assert.equal(res.status, 400);
});

test('auditoria registra ações', async () => {
  const res = await request(app).get('/api/audit').set('Authorization', `Bearer ${adminToken}`);
  assert.equal(res.status, 200);
  assert.ok(res.body.length > 0);
});

test('v1.2.0: recepcionista sem metrics/settings/catalog-write; bootstrap mínimo', async () => {
  for (const [method, url] of [['get', '/api/metrics'], ['get', '/api/settings']]) {
    const res = await request(app)[method](url).set('Authorization', `Bearer ${recepToken}`);
    assert.equal(res.status, 403, url);
  }
  const cat = await request(app).post('/api/appt-types')
    .set('Authorization', `Bearer ${recepToken}`)
    .send({ name: 'Retorno', duration: 20, price: 100, color: '#0f766e' });
  assert.equal(cat.status, 403);
  const bootstrap = await request(app).get('/api/bootstrap').set('Authorization', `Bearer ${recepToken}`);
  assert.deepEqual(Object.keys(bootstrap.body.clinic).sort(), ['id', 'name', 'timezone']);
  assert.equal('aiAgent' in bootstrap.body.setting, false);
  assert.equal(bootstrap.body.setting.playbook.pb1, true);
});

test('v1.2.0: settings JSON persistem e voltam no bootstrap', async () => {
  const patch = await request(app).patch('/api/settings')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({
      playbook: { pb2: false },
      quickReplies: [{ id: 'qr1', trigger: 'preço', text: 'R$ 150' }],
      aiAgent: { prompt: 'Você é a Sophia.' },
      autopilotMode: 'hybrid',
      autopilotOptions: { confidence: 80 }
    });
  assert.equal(patch.status, 200);
  assert.equal(patch.body.setting.playbook.pb2, false);
  const bootstrap = await request(app).get('/api/bootstrap').set('Authorization', `Bearer ${adminToken}`);
  assert.equal(bootstrap.body.setting.aiAgent.prompt, 'Você é a Sophia.');
  assert.equal(bootstrap.body.setting.quickReplies.length, 1);
  assert.equal(bootstrap.body.setting.autopilotMode, 'hybrid');
  const row = await prisma.setting.findUnique({ where: { clinicId: clinic.id } });
  assert.equal(JSON.parse(row.quickReplies)[0].id, 'qr1');
});

test('v1.2.0: leads persistem; estático não entrega server/banco', async () => {
  const lead = await request(app).post('/api/leads')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({ name: 'Lead Integração', value: 200, stage: 'qualified' });
  assert.equal(lead.status, 201);
  const moved = await request(app).patch(`/api/leads/${lead.body.id}`)
    .set('Authorization', `Bearer ${adminToken}`).send({ stage: 'scheduled' });
  assert.equal(moved.body.stage, 'scheduled');
  for (const url of ['/server/prisma/test.db', '/package.json', '/MeAtendeAI.html']) {
    const res = await request(app).get(url);
    assert.equal(res.status, 404, url);
  }
});
