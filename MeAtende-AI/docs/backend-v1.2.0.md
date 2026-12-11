# Backend v1.2.0 — contrato para o frontend e decisões

Integrações reais continuam **sandbox honesto**: nenhum provedor externo
(WhatsApp, LLM, calendário, pagamentos) é chamado; `mode` diferente de
`sandbox` é rejeitado. O sistema é **single-clinic**: uma clínica por
instalação/banco (o seed cria a primeira e o admin inicial; não há
cadastro público nem multi-tenancy).

## Segurança / boot

- Bind padrão `127.0.0.1` (`HOST` configurável). Com `HOST` público ou
  `NODE_ENV=production`, o boot **rejeita** placeholders do
  `server/.env.example`, fallbacks de dev e a senha padrão do admin.
  `JWT_REFRESH_SECRET` não é mais exigido (refresh é token opaco com hash).
- Estático por **allowlist**: só `/`, `/index.html`, `/config.js`
  (injetado, modo api), `/css/*.css`, `/js/*.js` e assets de imagem/fonte
  (sem `assets/preview.png`). `server/`, banco, `package.json`, README e
  `MeAtendeAI.html` nunca são servidos — inclusive com encoding/`../`.
- Docker: multi-stage, `USER node`, sem standalone/preview na imagem.
  Compose publica só `127.0.0.1:3000`, `read_only`, `cap_drop: ALL`,
  `no-new-privileges`. Produção atrás de HTTPS: `COOKIE_SECURE=true`
  (o boot avisa se produção estiver com cookie inseguro).
- `GET /api/health` verifica o banco (`SELECT 1`) e retorna 503 se cair.

## Settings JSON persistidos (item 3)

Colunas novas em `Setting` (migration `20261211120000_v120_settings_leads`):
`playbook`, `quickReplies`, `aiAgent`, `autopilotMode`, `autopilotOptions`
(JSON em TEXT, validado com Zod; chave desconhecida/segredo => 400).

`PATCH /api/settings` — exige `settings:write` (GESTOR/DIRETOR). Payload
(todos os campos opcionais; objetos fazem merge, arrays substituem):

```json
{
  "name": "...", "segment": "...", "phone": "...", "address": "...",
  "greeting": "...", "timezone": "America/Sao_Paulo",
  "exchangeUsd": 0.185, "exchangeEur": 0.17,
  "autopilot": true,
  "autopilotMode": "full | hybrid | manual",
  "autopilotOptions": { "confidence": 70, "offhours": true, "followup": true, "remind": true },
  "playbook": { "pb1": true, "pb2": true, "pb3": true, "pb4": true, "pb5": true, "pb6": true },
  "quickReplies": [{ "id": "qr1", "trigger": "preço|valor", "text": "..." }],
  "aiAgent": {
    "prompt": "...",
    "guardrails": { "g1": true, "...": "g2..g10 boolean" },
    "channels": { "whatsapp": false, "instagram": false, "webchat": false, "telegram": false },
    "knowledge": [{ "id": "k1", "q": "...", "a": "...", "cat": "Preços" }],
    "tone": { "formality": 35, "warmth": 85, "length": 40, "emoji": 55 },
    "procedures": [{ "id": "p1", "key": "ai.proc.booking", "enabled": true, "steps": ["..."] }],
    "versions": [{ "id": "v1", "v": "1.0", "note": "...", "ts": 0, "active": true }]
  },
  "workingHours": { "0": null, "1": { "open": "07:00", "close": "16:30" } },
  "holidays": ["2026-12-25"],
  "appointmentBufferMinutes": 0
}
```

Resposta de `GET/PATCH /api/settings`: `{ clinic, setting }` com
`setting.playbook/quickReplies/aiAgent/autopilotOptions` **já parseados**
(objetos) e `workingHours/holidays` como string JSON (compatibilidade).

`GET /api/bootstrap` devolve `setting` no mesmo formato, filtrado:
operacional para todos os autenticados (horários, feriados, buffer,
câmbio, `autopilot/autopilotMode/autopilotOptions`, `playbook`,
`quickReplies`); `aiAgent` só com `settings:read`. `clinic` completa só
com `settings:read`, senão `{id, name, timezone}` (mínimo da agenda).
`doctors/apptTypes` só com `catalog:read`; demais coleções conforme
permissão. Limites: patients 500, appointments 1000, leads 500, audit 50
(sinalizados em `limits`; sem paginação nesta versão).

## Catálogo (tipos de consulta)

`GET/POST /api/appt-types`, `PATCH/DELETE /api/appt-types/:id`
(idem `/api/doctors`). Leitura `catalog:read` (todos); escrita
`catalog:write` (**só GESTOR/DIRETOR** — gerente/atendente/recepcionista
recebem 403). Payload tipo: `{name, duration, price, color}`; médico:
`{name, spec, active}`. **Id enviado pelo cliente é ignorado**; use o id
da resposta 201.

## Leads / fila / needs

Leads do funil **persistem**: modelo `Lead` + `GET/POST /api/leads`,
`PATCH/DELETE /api/leads/:id` (`leads:read` todos; `leads:write`
GESTOR/DIRETOR/GERENTE/ATENDENTE; `leads:delete` GESTOR/DIRETOR/GERENTE).
Payload: `{name, desc, value (inteiro R$), stage, phone}`,
`stage ∈ lead|qualified|scheduled|confirmed|done|lost`. Bootstrap traz
`leads` para quem tem `leads:read`.

**Fila e "Precisa de você" NÃO sincronizam** (decisão): dependem de
conversas reais, que não existem sem integração WhatsApp de verdade
(sandbox). Não criamos modelos falsos para isso; no modo api o frontend
deve manter fila/needs vazios e rotular como não sincronizado/demo.

## Agenda

- Médico `active=false` não recebe agendamento novo/remarcado.
- `done` futuro é proibido; conclusão retroativa > 90 dias e cancelar
  passado exigem `appointments:delete` (GESTOR/DIRETOR/GERENTE).
  Editar agenda de registro done/cancelled também exige essa permissão.
- `PATCH /api/appointments/:id` aceita `patientId` (validado na mesma
  clínica) sem `id` no corpo; sem `patientName`, o nome é sincronizado
  do paciente vinculado. Id de cliente na criação é ignorado.
- `workingHours/holidays` malformados no banco **fecham** o agendamento
  (erro), não liberam tudo. Feriado precisa ser data real.

## Métricas / auditoria

`GET /api/metrics?days=N` (`metrics:read`; recepcionista não tem):
`days` validado e limitado a 1..1825; janela termina hoje no fuso da
clínica. Cada dia: `{date, revenue (só done), expectedRevenue
(pending/confirmed), bookings, chats: null, slaOk: null, aiShare: null}`
+ `meta {timezone, from, to, source, unavailable}`. `null` = sem dados
reais (sem conversas), tratar como "—", não como zero.
`GET /api/audit?limit=N`: validado, 1..500.

## Usuários / auth

Só GESTOR cria/promove/altera/desativa/reseta senha de GESTOR; ninguém
atribui papel acima do próprio nível nem se promove/desativa. Login com
trim/lowercase, compare dummy p/ e-mail inexistente, rate-limit em
login/refresh/change-password, JWT HS256 com `iss/aud`, refresh rotativo
com detecção de reuso e expurgo de expirados.

## Pacientes (LGPD)

`DELETE /api/patients/:id` (`patients:delete`) remove o paciente e
**anonimiza** `patientName/notes` dos agendamentos vinculados na mesma
transação. É minimização de dados — **não** é promessa de conformidade
total com a LGPD (backups/logs/outros sistemas ficam de fora).
