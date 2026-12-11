# MeAtende AI — Backend local/Docker (v1.2.0)

Backend do modo real: **Node.js 20+ + Express + Prisma + SQLite**, com
autenticação, RBAC, auditoria e API REST. Pronto para uso **local/Docker**;
integrações externas (WhatsApp Cloud, LLM, Google Agenda, pagamentos)
continuam em **sandbox** — dependem de credenciais/homologação e não fazem
chamadas reais. Voltar ao [README principal](../README.md) e ao
[ROADMAP](../ROADMAP.md).

> **Escopo single-clinic:** uma clínica por instalação. Todos os usuários,
> pacientes e agendamentos pertencem à clínica criada no seed; não há
> multi-tenancy. E não é sistema clínico homologado: sem promessa de
> conformidade LGPD (limites abaixo).

## Como rodar

Configure o `.env` **antes do primeiro seed**, com senha forte escolhida por
você — não existe senha padrão como caminho normal:

```powershell
# Windows (PowerShell), na raiz do projeto
Copy-Item server\.env.example server\.env
```

```bash
# Linux/macOS, na raiz do projeto
cp server/.env.example server/.env
cd server
npm ci
npx prisma migrate deploy
npm run seed
npm start
```

API e frontend em **http://127.0.0.1:3000** (bind local por padrão). Faça
login com `ADMIN_EMAIL`/`ADMIN_PASSWORD` do seu `.env` e **troque a senha no
primeiro acesso**.

- A senha de exemplo do `.env.example` só serve para desenvolvimento em
  `localhost`: é **barrada** com `HOST` público e em produção.
- Segredos placeholder (`JWT_*`, `INTEGRATION_ENCRYPTION_KEY`) são
  **rejeitados em produção** — o processo não sobe até trocar por valores
  longos e aleatórios.
- O seed só cria o administrador inicial **se ainda não existir nenhum
  Gestor**; rodar de novo não recria admin nem sobrescreve catálogo.
  `SEED_DEMO_CATALOG=true` cria médicos/tipos fictícios só na primeira
  criação da clínica.

## Docker

Na raiz do projeto, com `server/.env` já editado:

```bash
docker compose up --build
```

Banco SQLite no volume `meatende-data`; porta publicada **só em
`127.0.0.1:3000`** por padrão. Para expor conscientemente: altere o
mapeamento para `3000:3000`, coloque **HTTPS** na frente e defina
`COOKIE_SECURE=true` (nunca exponha em HTTP puro), com senha forte e
segredos reais no `.env`.

## Variáveis de ambiente

Modelo em [`.env.example`](.env.example). Nunca commite o `.env` real.

| Variável | Função |
|---|---|
| `NODE_ENV` | `development` local; `production` no Docker/exposição (ativa as barreiras de segredo/senha). |
| `HOST` | Interface de escuta. Padrão `127.0.0.1` (só a própria máquina). `0.0.0.0` expõe na rede — exige HTTPS + `COOKIE_SECURE=true`. |
| `PORT` | Porta HTTP (padrão `3000`). |
| `DATABASE_URL` | SQLite local (`file:./dev.db`); no Docker, arquivo no volume. |
| `JWT_ACCESS_SECRET` / `JWT_REFRESH_SECRET` | Segredos dos tokens; longos e aleatórios; placeholder rejeitado em produção. |
| `ACCESS_TOKEN_TTL` / `REFRESH_TOKEN_DAYS` | Validade do access token (ex.: `15m`) e do refresh. |
| `ADMIN_EMAIL` / `ADMIN_PASSWORD` / `ADMIN_NAME` | Gestor inicial criado pelo seed (só se não houver Gestor). Senha forte definida por você antes do primeiro seed. |
| `CLINIC_NAME` | Nome inicial da única clínica. |
| `CORS_ORIGIN` | Origens permitidas, separadas por vírgula. Vazio = só same-origin. |
| `COOKIE_SECURE` | `true` atrás de HTTPS — obrigatório ao expor. |
| `INTEGRATION_ENCRYPTION_KEY` | Segredo longo para criptografar config de integrações no banco. |
| `TRUST_PROXY` | `true` só atrás de proxy reverso confiável. |
| `SEED_DEMO_CATALOG` | `true` cria catálogo fictício só na primeira criação da clínica. |
| `PUBLIC_DIR` | Pasta do frontend servida pelo backend. |

## Perfis e permissões (RBAC)

Aplicadas **no backend**; a interface apenas reflete.

| Perfil | Permissões |
|---|---|
| `GESTOR` | Todas (`*`). |
| `DIRETOR` | Usuários, pacientes, agenda, catálogo, configurações, integrações, auditoria e métricas (leitura/escrita conforme a rota). |
| `GERENTE` | Pacientes/agenda/catálogo; leitura de configurações, integrações e métricas. |
| `ATENDENTE` | Pacientes e agenda (criar/editar, sem apagar); leitura de catálogo e métricas. |
| `RECEPCIONISTA` | Pacientes e agenda (criar/editar, **sem apagar**); leitura de catálogo. **Sem** integrações, configurações, métricas/relatórios nem auditoria. |

Proteção extra: não é possível remover/desativar/rebaixar o último Gestor
ativo da clínica.

## Endpoints principais

### Saúde e sessão
- `GET /api/health`
- `POST /api/auth/login` · `POST /api/auth/refresh` · `POST /api/auth/logout`
- `POST /api/auth/change-password`
- `GET /api/auth/me`

### Carga inicial
- `GET /api/bootstrap` — clínica, usuário, permissões, catálogo,
  pacientes/agenda conforme perfil, configurações persistidas (incluindo
  playbook, respostas rápidas e agente, quando aplicável), integrações
  sanitizadas (só com `integrations:read`) e auditoria recente.

### Recursos (CRUD conforme RBAC)
- `GET/POST/PATCH/DELETE /api/users` (`DELETE` desativa)
- `GET/POST/PATCH/DELETE /api/patients` — excluir paciente anonimiza
  nome/notas dos agendamentos dele.
- `GET/POST/PATCH/DELETE /api/appointments`
- `GET/POST/PATCH/DELETE /api/doctors`
- `GET/POST/PATCH/DELETE /api/appt-types` (tipos de consulta persistidos)
- `GET/PATCH /api/settings` — perfil da clínica, horários, feriados, buffer,
  câmbio, piloto automático, playbook, respostas rápidas e agente.
- `GET /api/integrations` · `PATCH /api/integrations/:provider` ·
  `POST /api/integrations/:provider/test` (sandbox)
- `GET /api/audit` · `GET /api/metrics?days=90`

Provedores de integração: `whatsapp`, `llm`, `google_calendar`, `payments`,
`crm`, `webhook` — todos em **sandbox** nesta versão.

Regras de agenda: data real (31/02 é recusado), fuso da clínica, horário de
funcionamento/feriados/buffer configuráveis, antecedência mínima de 30
minutos, conflito em transação e referências apenas da mesma clínica.

### Limites, paginação e métricas
Listagens têm **tetos** para não devolver tabelas inteiras (ex.: pacientes,
agendamentos e bootstrap limitados; auditoria aceita `limit` com teto).
Paginação completa (cursor/página em todas as rotas) é evolução futura —
clientes não devem assumir “todos os registros” em bases grandes.
Métricas são calculadas dos dados reais e **receita realizada conta só
agendamentos `done`** (concluídos); `confirmed` não entra como receita.

## Testes

```bash
cd server
npm test
```

Suíte com `node --test` cobrindo saúde, login inválido, autenticação
obrigatória, RBAC (incluindo Recepcionista), segredo de integração
criptografado/nunca devolvido, criação de paciente/agendamento, bloqueios de
agenda (passado, data inválida, fora do horário, outra clínica) e auditoria.
O CI (`.github/workflows/ci.yml` na raiz do repositório) roda build
standalone + esta suíte; em subpasta de outro repositório, o workflow precisa
ser copiado para a raiz daquele repositório para executar. Confira a saída
real antes de citar resultado — esta página não afirma execução não rodada.

## Segurança implementada

- Senhas com **hash bcrypt**; access token curto + refresh rotativo em cookie
  `httpOnly`, com revogação em reuso e auditoria de login falho.
- Bind `127.0.0.1` por padrão (`HOST` configurável, com risco documentado);
  Docker publicando só no loopback.
- Barreiras de produção/exposição: placeholder e senha de exemplo rejeitados.
- RBAC por perfil no backend e escopo por clínica (`clinicId`) nas consultas.
- Validação com Zod, Helmet com CSP, CORS same-origin por padrão, rate limit
  no login e arquivos estáticos sem dotfiles.
- Config de integrações criptografada (AES-256-GCM) e nunca devolvida ao
  frontend; demo não aceita/guarda token de integração no navegador.
- Modo real sem estado sensível no `localStorage`; logout limpa estado local.
- `.env`, bancos locais e `node_modules` fora do Git.

## Limitações conscientes (LGPD e produção)

- **Sem criptografia em repouso** do SQLite (só segredos de integração são
  criptografados): proteja o arquivo/volume como dado sensível.
- **Sem fluxo de consentimento nem política de retenção** implementados; a
  anonimização ao excluir paciente não é programa completo de eliminação.
- **Nenhuma conformidade LGPD é prometida**; uso com dados reais exige base
  legal, revisão jurídica/técnica, backups, monitoramento e homologação.
- Sem MFA, recuperação de senha, SSO ou gestão organizacional avançada.
- Sem WhatsApp/LLM/Google Agenda/pagamentos reais (sandbox).
- Funil, fila, “precisa de você” e conversas são telas simuladas, sem fonte
  real persistida nesta versão.
- SQLite + single-clinic para uso local/pequeno; escala pede
  PostgreSQL/gerenciado e paginação completa.

Próximos passos: [`ROADMAP.md`](../ROADMAP.md).
