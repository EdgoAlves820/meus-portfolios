'use strict';
/* Settings JSON persistidos (v1.2.0): playbook, quickReplies, aiAgent,
   autopilotMode/autopilotOptions. Guardados como TEXT (JSON) na tabela
   Setting — mesmo padrão de workingHours/holidays — e sempre validados
   com Zod na escrita e na leitura. Nenhum campo de segredo é aceito
   (schemas .strict(): token/chave/senha no payload => 400). */
const { z } = require('zod');

const boolMap = keys => z.object(Object.fromEntries(keys.map(k => [k, z.boolean()]))).strict();

const playbookSchema = boolMap(['pb1', 'pb2', 'pb3', 'pb4', 'pb5', 'pb6']);
const playbookPatchSchema = playbookSchema.partial().strict();

const quickReplySchema = z.object({
  id: z.string().trim().min(1).max(64),
  trigger: z.string().trim().min(1).max(200),
  text: z.string().trim().min(1).max(2000)
}).strict();
const quickRepliesSchema = z.array(quickReplySchema).max(100)
  .refine(list => new Set(list.map(q => q.id)).size === list.length, { message: 'quickReplies com id duplicado.' });

const guardrailsSchema = boolMap(['g1', 'g2', 'g3', 'g4', 'g5', 'g6', 'g7', 'g8', 'g9', 'g10']);
const channelsSchema = boolMap(['whatsapp', 'instagram', 'webchat', 'telegram']);
const toneSchema = z.object({
  formality: z.number().int().min(0).max(100),
  warmth: z.number().int().min(0).max(100),
  length: z.number().int().min(0).max(100),
  emoji: z.number().int().min(0).max(100)
}).strict();
const knowledgeItemSchema = z.object({
  id: z.string().trim().min(1).max(64),
  q: z.string().trim().min(1).max(500),
  a: z.string().trim().min(1).max(4000),
  cat: z.string().trim().max(80).default('Geral')
}).strict();
const procedureSchema = z.object({
  id: z.string().trim().min(1).max(64),
  key: z.string().trim().min(1).max(120),
  enabled: z.boolean(),
  steps: z.array(z.string().trim().min(1).max(500)).max(30)
}).strict();
const versionSchema = z.object({
  id: z.string().trim().min(1).max(64),
  v: z.string().trim().min(1).max(20),
  note: z.string().trim().max(500),
  ts: z.number().int().min(0),
  active: z.boolean()
}).strict();

const aiAgentSchema = z.object({
  prompt: z.string().max(20000),
  guardrails: guardrailsSchema,
  channels: channelsSchema,
  knowledge: z.array(knowledgeItemSchema).max(200),
  tone: toneSchema,
  procedures: z.array(procedureSchema).max(50),
  versions: z.array(versionSchema).max(50)
}).strict();

const aiAgentPatchSchema = z.object({
  prompt: z.string().max(20000).optional(),
  guardrails: guardrailsSchema.partial().strict().optional(),
  channels: channelsSchema.partial().strict().optional(),
  knowledge: z.array(knowledgeItemSchema).max(200).optional(),
  tone: toneSchema.partial().strict().optional(),
  procedures: z.array(procedureSchema).max(50).optional(),
  versions: z.array(versionSchema).max(50).optional()
}).strict();

const autopilotModeSchema = z.enum(['full', 'hybrid', 'manual']);
const autopilotOptionsSchema = z.object({
  confidence: z.number().int().min(0).max(100),
  offhours: z.boolean(),
  followup: z.boolean(),
  remind: z.boolean()
}).strict();
const autopilotOptionsPatchSchema = autopilotOptionsSchema.partial().strict();

const DEFAULTS = {
  playbook: { pb1: true, pb2: true, pb3: true, pb4: true, pb5: true, pb6: true },
  quickReplies: [],
  aiAgent: {
    prompt: '',
    guardrails: { g1: true, g2: true, g3: true, g4: true, g5: true, g6: true, g7: true, g8: true, g9: true, g10: true },
    // Canais desligados por padrão no modo real: integrações são sandbox.
    channels: { whatsapp: false, instagram: false, webchat: false, telegram: false },
    knowledge: [],
    tone: { formality: 35, warmth: 85, length: 40, emoji: 55 },
    procedures: [],
    versions: []
  },
  autopilotMode: 'full',
  autopilotOptions: { confidence: 70, offhours: true, followup: true, remind: true }
};

function parseStored(value, schema, fallback) {
  if (value == null || value === '') return structuredClone(fallback);
  let parsed = value;
  if (typeof value === 'string') {
    try { parsed = JSON.parse(value); } catch { return structuredClone(fallback); }
  }
  const result = schema.safeParse(parsed);
  return result.success ? result.data : structuredClone(fallback);
}

/* Converte a linha Setting (JSON em TEXT) para o payload público:
   playbook/quickReplies/aiAgent/autopilotOptions já parseados (objetos),
   workingHours/holidays mantidos como string JSON (compat. frontend atual).
   Sem segredos: Setting não guarda nenhum. */
function publicSetting(row, { full = true } = {}) {
  if (!row) return null;
  const base = {
    id: row.id,
    clinicId: row.clinicId,
    exchangeUsd: row.exchangeUsd,
    exchangeEur: row.exchangeEur,
    autopilot: row.autopilot,
    autopilotMode: autopilotModeSchema.safeParse(row.autopilotMode).success ? row.autopilotMode : DEFAULTS.autopilotMode,
    autopilotOptions: parseStored(row.autopilotOptions, autopilotOptionsSchema, DEFAULTS.autopilotOptions),
    workingHours: row.workingHours,
    holidays: row.holidays,
    appointmentBufferMinutes: row.appointmentBufferMinutes,
    playbook: parseStored(row.playbook, playbookSchema, DEFAULTS.playbook),
    quickReplies: parseStored(row.quickReplies, quickRepliesSchema, DEFAULTS.quickReplies)
  };
  if (full) {
    base.aiAgent = parseStored(row.aiAgent, aiAgentSchema, DEFAULTS.aiAgent);
  }
  return base;
}

/* Merge de patch parcial sobre o valor atual já validado. Arrays
   (quickReplies, knowledge, procedures, versions) substituem por inteiro. */
function mergePlaybook(current, patch) { return playbookSchema.parse({ ...current, ...patch }); }
function mergeAutopilotOptions(current, patch) { return autopilotOptionsSchema.parse({ ...current, ...patch }); }
function mergeAiAgent(current, patch) {
  return aiAgentSchema.parse({
    ...current,
    ...patch,
    guardrails: { ...current.guardrails, ...(patch.guardrails || {}) },
    channels: { ...current.channels, ...(patch.channels || {}) },
    tone: { ...current.tone, ...(patch.tone || {}) }
  });
}

module.exports = {
  playbookPatchSchema,
  quickRepliesSchema,
  aiAgentPatchSchema,
  autopilotModeSchema,
  autopilotOptionsPatchSchema,
  DEFAULTS,
  parseStored,
  publicSetting,
  mergePlaybook,
  mergeAutopilotOptions,
  mergeAiAgent
};
