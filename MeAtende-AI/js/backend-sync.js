/* Hidrata o estado a partir da API e sincroniza alterações reais.
   Só atua quando mode === "api". Nenhum sucesso é anunciado antes da
   resposta do servidor: quem chama aguarda a promise e trata o erro.

   Contrato esperado do backend (v1.2):
   - GET /bootstrap: filtrado por permissão. Para papéis sem settings:read,
     deve vir ao menos `workingHours` (objeto ou JSON string) no topo;
     `setting`, `users`, `audit`, `integrations`, `patients`,
     `appointments`, `doctors` e `apptTypes` podem estar ausentes.
   - PATCH /settings (settings:write), além dos campos atuais
     (name, segment, phone, address, greeting, timezone, exchangeUsd,
     exchangeEur, autopilot:boolean, workingHours, holidays,
     appointmentBufferMinutes), aceita e devolve em `setting`:
       playbook:      { pb1..pb6: boolean }
       quickReplies:  [{ id, trigger, text }]
       aiAgent:       { prompt, guardrails, channels, knowledge, tone,
                        procedures, versions }
       autopilotMode: 'full'|'hybrid'|'manual',
       autopilotOptions: { confidence, offhours, followup, remind } (merge)
     Cada um pode vir como objeto/array ou JSON string (como workingHours).
   - Catálogo (rotas existentes): POST /appt-types, PATCH /appt-types/:id,
     DELETE /appt-types/:id — permissão catalog:write.
   - Pacientes: GET /patients?q=, POST /patients {name,phone,email,notes}.
   - Agendamentos: POST /appointments; PATCH /appointments/:id SEM `id`
     no corpo e COM patientId (ou null); DELETE /appointments/:id.
   - Leads: GET/POST /leads, PATCH/DELETE /leads/:id
     {name, desc, value:int, stage, phone}; bootstrap traz `leads`.
   - GET /metrics?days=1825 (metrics:read): revenue só de concluídas,
     expectedRevenue à parte; chats/slaOk/aiShare null = não medido. */
import { state, commit, DOCTORS, setWorkingHours, HOURS } from './store.js';
import { bus } from './utils.js';
import { api, isApiMode, setPermissions, can } from './api.js';
import { setRates, getRates } from './i18n.js';
import { toast } from './ui.js';
import { t } from './i18n.js';

let snapshot = new Map();
let syncingAppointments = false;
let timer = null;
let started = false;

function parseJsonField(value, fallback) {
  if (value === null || value === undefined || value === '') return fallback;
  if (typeof value === 'object') return value;
  try { return JSON.parse(value); } catch { return fallback; }
}
const isObj = v => !!v && typeof v === 'object' && !Array.isArray(v);
const finiteOrNull = v => (v === null || v === undefined || v === '' || !Number.isFinite(Number(v)) ? null : Number(v));

export function toFront(a) {
  return {
    id: a.id, date: a.date, time: a.time, duration: a.duration,
    patient: a.patientName ?? a.patient ?? '', patientId: a.patientId || null,
    doctor: a.doctorId || a.doctor || '', type: a.typeId || a.type || '',
    status: a.status, source: a.source || 'manual', notes: a.notes || ''
  };
}
/* Corpo do POST/PATCH: nunca inclui `id` (schema strict do backend). */
export function toBack(a) {
  return {
    patientId: a.patientId || null,
    patientName: a.patient,
    doctorId: a.doctor || null,
    typeId: a.type || null,
    date: a.date, time: a.time,
    duration: a.duration || 45,
    status: a.status || 'confirmed',
    source: a.source || 'manual',
    notes: a.notes || ''
  };
}
function takeSnapshot() { snapshot = new Map(state.appointments.map(a => [a.id, JSON.stringify(toBack(a))])); }

function applyConfig(setting, bootstrap) {
  const playbook = parseJsonField(setting?.playbook ?? bootstrap?.playbook, null);
  const quickReplies = parseJsonField(setting?.quickReplies ?? bootstrap?.quickReplies, null);
  const aiAgent = parseJsonField(setting?.aiAgent ?? bootstrap?.aiAgent, null);
  const autopilotModeRaw = setting?.autopilotMode ?? bootstrap?.autopilotMode;
  const autopilotOptions = parseJsonField(setting?.autopilotOptions ?? bootstrap?.autopilotOptions, null);
  state.configLoaded = !!(playbook || quickReplies || aiAgent || autopilotModeRaw || autopilotOptions);

  state.settings.playbook = { pb1: false, pb2: false, pb3: false, pb4: false, pb5: false, pb6: false, ...(isObj(playbook) ? playbook : {}) };
  state.quickReplies = Array.isArray(quickReplies)
    ? quickReplies.filter(q => q && typeof q.trigger === 'string' && typeof q.text === 'string')
      .map((q, i) => ({ id: String(q.id || `qr${i + 1}`), trigger: q.trigger, text: q.text }))
    : [];
  const agent = isObj(aiAgent) ? aiAgent : {};
  state.agentPrompt = typeof agent.prompt === 'string' ? agent.prompt : '';
  state.guardrails = { g1: false, g2: false, g3: false, g4: false, g5: false, g6: false, g7: false, g8: false, g9: false, g10: false, ...(isObj(agent.guardrails) ? agent.guardrails : {}) };
  state.channels = { whatsapp: false, instagram: false, webchat: false, telegram: false, ...(isObj(agent.channels) ? agent.channels : {}) };
  state.knowledge = Array.isArray(agent.knowledge) ? agent.knowledge : [];
  state.tone = { formality: 35, warmth: 85, length: 40, emoji: 55, ...(isObj(agent.tone) ? agent.tone : {}) };
  state.procedures = Array.isArray(agent.procedures) && agent.procedures.length ? agent.procedures
    : ['p1', 'p2', 'p3', 'p4', 'p5', 'p6'].map((id, i) => ({ id, key: ['ai.proc.booking', 'ai.proc.reschedule', 'ai.proc.cancel', 'ai.proc.payment', 'ai.proc.handoff', 'ai.proc.followup'][i], enabled: false, steps: [] }));
  state.versions = Array.isArray(agent.versions) ? agent.versions : [];
  state.settings.autopilot = {
    mode: ['full', 'hybrid', 'manual'].includes(autopilotModeRaw) ? autopilotModeRaw : 'manual',
    confidence: 70, offhours: false, followup: false, remind: false,
    ...(isObj(autopilotOptions) ? autopilotOptions : {})
  };
}

export async function hydrateFromApi() {
  if (!isApiMode()) return;
  const b = await api.get('/bootstrap');
  setPermissions(b.permissions);
  const setting = isObj(b.setting) ? b.setting : null;
  if (setting) setRates(setting.exchangeUsd, setting.exchangeEur);
  state.settings.profile = {
    ...state.settings.profile,
    name: b.clinic?.name || state.settings.profile.name,
    segment: b.clinic?.segment || '',
    phone: b.clinic?.phone || '',
    address: b.clinic?.address || '',
    greeting: b.clinic?.greeting || '',
    timezone: b.clinic?.timezone || 'America/Sao_Paulo',
    role: b.user?.role || 'gestor'
  };
  // Horários: setting completa OU campo mínimo no topo (bootstrap filtrado).
  const hoursRaw = b.workingHours ?? b.hours ?? b.clinic?.workingHours ?? setting?.workingHours;
  setWorkingHours(parseJsonField(hoursRaw, null));
  state.holidays = parseJsonField(b.holidays ?? setting?.holidays, []);
  if (!Array.isArray(state.holidays)) state.holidays = [];
  state.appointmentBufferMinutes = Number(b.appointmentBufferMinutes ?? setting?.appointmentBufferMinutes) || 0;
  const autopilotRaw = setting?.autopilot ?? b.autopilot;
  state.autopilotKnown = typeof autopilotRaw === 'boolean';
  state.autopilot = state.autopilotKnown ? autopilotRaw : false;

  DOCTORS.length = 0;
  (Array.isArray(b.doctors) ? b.doctors : []).forEach(d => DOCTORS.push({ id: d.id, name: d.name, spec: d.spec || '', active: d.active !== false }));
  state.apptTypes = (Array.isArray(b.apptTypes) ? b.apptTypes : [])
    .map(x => ({ id: x.id, name: x.name, duration: x.duration, price: x.price, color: x.color }));
  state.appointments = (Array.isArray(b.appointments) ? b.appointments : []).map(toFront);
  state.patients = Array.isArray(b.patients) ? b.patients : [];
  state.users = Array.isArray(b.users) ? b.users : [];
  state.audit = Array.isArray(b.audit) ? b.audit : [];
  state.integrationsApi = Array.isArray(b.integrations) ? b.integrations : [];
  state.limits = isObj(b.limits) ? b.limits : null;

  // Modo real não mistura conversas/fila/funil fictícios da demo.
  state.chats = []; state.queue = []; state.issues = [];
  state.notifications = []; state.activity = []; state.internalChat = [];
  const leads = Array.isArray(b.leads) ? b.leads : [];
  state.funnel = (state.funnel || []).map(c => ({
    ...c,
    items: leads.filter(l => l && l.stage === c.id).map(l => ({
      id: l.id, name: l.name || '', desc: l.desc || '', value: Number(l.value) || 0,
      phone: l.phone || '', stage: l.stage, ts: l.updatedAt ? Date.parse(l.updatedAt) : (l.createdAt ? Date.parse(l.createdAt) : Date.now())
    }))
  }));
  state.integrations = {
    qr: { connected: false, number: '' },
    meta: { connected: false, token: '', phoneId: '', waba: '' },
    google: { connected: false, lastSync: null, account: '' },
    payments: { connected: false, provider: '', pixKey: '', methods: [] },
    crm: { connected: false },
    webhook: { connected: false, url: '' }
  };
  applyConfig(setting, b);

  // Métricas: sem permissão nem chama; não medido = null, nunca 0 fingido.
  state.metrics = { days: [] };
  state.metricsAvailable = false;
  state.counters = { chatsToday: null, solvedPct: null, avgResponse: null, revenueMonth: null };
  if (can('metrics:read')) {
    try {
      const m = await api.get('/metrics?days=1825');
      const days = Array.isArray(m?.days) ? m.days : [];
      state.metrics = {
        days: days.filter(d => d && typeof d.date === 'string').map(d => ({
          date: d.date,
          revenue: finiteOrNull(d.revenue) ?? 0,
          expectedRevenue: finiteOrNull(d.expectedRevenue),
          chats: finiteOrNull(d.chats),
          bookings: finiteOrNull(d.bookings) ?? 0,
          slaOk: finiteOrNull(d.slaOk),
          aiShare: finiteOrNull(d.aiShare)
        }))
      };
      state.metricsAvailable = true;
      state.metricsMeta = isObj(m?.meta) ? m.meta : null;
      state.counters.revenueMonth = state.metrics.days.slice(-30).reduce((s, d) => s + (d.revenue || 0), 0);
    } catch { state.metrics = { days: [] }; state.metricsAvailable = false; }
  }
  takeSnapshot();
  commit('reset');
}

/* ---------------- Settings (playbook/quick/AI/autopilot) ---------------- */
export function settingsPayload() {
  const p = state.settings.profile || {};
  const r = getRates();
  return {
    name: p.name, segment: p.segment, phone: p.phone, address: p.address,
    greeting: p.greeting, timezone: p.timezone || 'America/Sao_Paulo',
    workingHours: HOURS,
    holidays: state.holidays || [],
    appointmentBufferMinutes: state.appointmentBufferMinutes || 0,
    exchangeUsd: r.usd, exchangeEur: r.eur,
    autopilot: !!state.autopilot,
    playbook: { ...state.settings.playbook },
    quickReplies: state.quickReplies.map(q => ({ id: q.id, trigger: q.trigger, text: q.text })),
    aiAgent: {
      prompt: state.agentPrompt || '',
      guardrails: { ...state.guardrails },
      channels: { ...state.channels },
      knowledge: state.knowledge.map(k => ({ id: k.id, q: k.q, a: k.a, cat: k.cat })),
      tone: { ...state.tone },
      procedures: state.procedures.map(pr => ({ id: pr.id, key: pr.key, enabled: !!pr.enabled, steps: pr.steps || [] })),
      versions: state.versions.map(v => ({ id: v.id, v: v.v, note: v.note, ts: v.ts, active: !!v.active }))
    },
    autopilotMode: state.settings.autopilot.mode,
    autopilotOptions: {
      confidence: state.settings.autopilot.confidence,
      offhours: !!state.settings.autopilot.offhours,
      followup: !!state.settings.autopilot.followup,
      remind: !!state.settings.autopilot.remind
    }
  };
}

/* Persiste no servidor e só resolve após a confirmação. Na demo, resolve
   de imediato (persistência local). Lança em erro/sem permissão. */
export async function persistSettings() {
  if (!isApiMode()) { commit('settings'); return null; }
  if (!can('settings:write')) {
    const e = new Error(t('c.readOnly')); e.status = 403; throw e;
  }
  const result = await api.patch('/settings', settingsPayload());
  state.configLoaded = true;
  state.autopilotKnown = true;
  commit('settings');
  return result;
}

/* ---------------- Pacientes ---------------- */
/* Busca paciente existente pelo nome exato (local e, se preciso, na API);
   se não existir, cria via POST /patients e devolve o registro com id. */
export async function ensurePatient(name, { patientId = null, phone = '' } = {}) {
  const clean = String(name || '').trim();
  if (!isApiMode()) return { id: patientId || null, name: clean };
  if (patientId) {
    const known = state.patients.find(p => p.id === patientId);
    return known || { id: patientId, name: clean };
  }
  if (!can('patients:write')) {
    const e = new Error(t('c.readOnly')); e.status = 403; throw e;
  }
  const norm = s => String(s || '').trim().toLocaleLowerCase('pt-BR');
  let matches = state.patients.filter(p => norm(p.name) === norm(clean));
  if (!matches.length && can('patients:read')) {
    const rows = await api.get(`/patients?q=${encodeURIComponent(clean)}`);
    if (Array.isArray(rows)) {
      for (const row of rows) if (!state.patients.some(p => p.id === row.id)) state.patients.push(row);
      matches = rows.filter(p => norm(p.name) === norm(clean));
    }
  }
  if (matches.length === 1) return matches[0];
  if (matches.length > 1) {
    // Homônimos: não chuta vínculo; a UI deve escolher o paciente cadastrado.
    const e = new Error(t('sched.existingPatient')); e.status = 409; throw e;
  }
  const created = await api.post('/patients', { name: clean, phone: phone || '', email: '', notes: '' });
  if (!created?.id) throw new Error(t('api.syncError'));
  state.patients.push(created);
  return created;
}

/* ---------------- Agendamentos (explícito, sem sucesso falso) ---------------- */
export async function createAppointmentApi(appt) {
  if (!isApiMode()) return null;
  const patient = await ensurePatient(appt.patient, { patientId: appt.patientId || null });
  const row = await api.post('/appointments', toBack({ ...appt, patientId: patient.id, patient: patient.name || appt.patient }));
  const front = toFront(row);
  state.appointments.push(front);
  takeSnapshot();
  commit('appointments');
  return front;
}
export async function updateAppointmentApi(id, patch) {
  if (!isApiMode()) return null;
  const current = state.appointments.find(a => a.id === id);
  if (!current) throw new Error(t('c.noData'));
  const merged = { ...current, ...patch };
  if (patch.patient && !patch.patientId) {
    const patient = await ensurePatient(patch.patient, { patientId: current.patientId || null });
    merged.patientId = patient.id; merged.patient = patient.name || patch.patient;
  }
  const row = await api.patch(`/appointments/${encodeURIComponent(id)}`, toBack(merged));
  const front = toFront(row);
  const idx = state.appointments.findIndex(a => a.id === id);
  if (idx >= 0) state.appointments[idx] = front;
  takeSnapshot();
  commit('appointments');
  return front;
}
export async function deleteAppointmentApi(id) {
  if (!isApiMode()) return null;
  await api.del(`/appointments/${encodeURIComponent(id)}`);
  state.appointments = state.appointments.filter(a => a.id !== id);
  takeSnapshot();
  commit('appointments');
  return true;
}

/* Rede de segurança: alterações locais de agenda fora dos fluxos explícitos
   (ex.: Sophia na demo nunca roda aqui) ainda sincronizam, com PATCH sem id
   e patientId. Erro é mostrado e o estado é recarregado do servidor. */
async function syncAppointments() {
  if (!isApiMode() || syncingAppointments) return;
  syncingAppointments = true;
  try {
    const current = new Map(state.appointments.map(a => [a.id, a]));
    for (const [id, a] of current) {
      const serialized = JSON.stringify(toBack(a));
      if (!snapshot.has(id)) {
        const patient = await ensurePatient(a.patient, { patientId: a.patientId || null });
        const row = await api.post('/appointments', toBack({ ...a, patientId: patient.id, patient: patient.name || a.patient }));
        const idx = state.appointments.findIndex(x => x.id === id);
        if (idx >= 0) state.appointments[idx] = toFront(row);
      } else if (snapshot.get(id) !== serialized) {
        await api.patch(`/appointments/${encodeURIComponent(id)}`, toBack(a));
      }
    }
    for (const id of snapshot.keys()) if (!current.has(id)) await api.del(`/appointments/${encodeURIComponent(id)}`);
    takeSnapshot();
  } catch (e) {
    toast(e.message || t('api.syncError'), 'error');
    try {
      const rows = await api.get('/appointments');
      state.appointments = rows.map(toFront);
      takeSnapshot();
      commit('appointments');
    } catch {}
  } finally { syncingAppointments = false; }
}

/* ---------------- Leads (funil persistente) ---------------- */
function leadToFront(l) {
  return { id: l.id, name: l.name || '', desc: l.desc || '', value: Number(l.value) || 0, phone: l.phone || '', stage: l.stage, ts: Date.now() };
}
function upsertLeadLocal(lead) {
  state.funnel.forEach(c => c.items = c.items.filter(i => i.id !== lead.id));
  const col = state.funnel.find(c => c.id === lead.stage) || state.funnel[0];
  if (col) col.items.unshift(lead);
}
export async function createLeadApi(lead) {
  if (!isApiMode()) return null;
  const row = await api.post('/leads', {
    name: lead.name, desc: lead.desc || '', value: Math.round(Number(lead.value) || 0),
    stage: lead.stage || 'lead', phone: lead.phone || ''
  });
  const front = leadToFront(row);
  upsertLeadLocal(front);
  commit('funnel');
  return front;
}
export async function updateLeadApi(id, patch) {
  if (!isApiMode()) return null;
  const body = {};
  if (patch.name !== undefined) body.name = patch.name;
  if (patch.desc !== undefined) body.desc = patch.desc;
  if (patch.value !== undefined) body.value = Math.round(Number(patch.value) || 0);
  if (patch.stage !== undefined) body.stage = patch.stage;
  if (patch.phone !== undefined) body.phone = patch.phone;
  const row = await api.patch(`/leads/${encodeURIComponent(id)}`, body);
  const front = leadToFront(row);
  upsertLeadLocal(front);
  commit('funnel');
  return front;
}
export async function deleteLeadApi(id) {
  if (!isApiMode()) return null;
  await api.del(`/leads/${encodeURIComponent(id)}`);
  state.funnel.forEach(c => c.items = c.items.filter(i => i.id !== id));
  commit('funnel');
  return true;
}

/* ---------------- Catálogo: tipos de consulta ---------------- */
export async function createApptTypeApi(type) {
  if (!isApiMode()) return null;
  const row = await api.post('/appt-types', {
    name: type.name, duration: type.duration, price: type.price, color: type.color
  });
  const front = { id: row.id, name: row.name, duration: row.duration, price: row.price, color: row.color };
  state.apptTypes.push(front);
  commit('appointments');
  return front;
}
export async function deleteApptTypeApi(id) {
  if (!isApiMode()) return null;
  await api.del(`/appt-types/${encodeURIComponent(id)}`);
  state.apptTypes = state.apptTypes.filter(x => x.id !== id);
  commit('appointments');
  return true;
}

export function startApiSync() {
  if (!isApiMode() || started) return;
  started = true;
  bus.on('appointments', () => { clearTimeout(timer); timer = setTimeout(syncAppointments, 350); });
}
