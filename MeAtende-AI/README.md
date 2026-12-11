# 💚 MeAtende AI — v1.2.1

**Atendimento para clínicas com a assistente Sophia + atendimento humano, em interface web responsiva.**
Versão **1.2.1**, de **11/12/2026**. Veja o [`CHANGELOG.md`](CHANGELOG.md).

> **Pronto para uso nos dois modos abaixo — com limites claros:**
>
> 1. **Demo standalone** — arquivo único (`MeAtendeAI.html`) ou site estático
>    (GitHub Pages). Dados fictícios, selo **DEMO** visível, sem backend.
> 2. **Modo real local/Docker** — backend Node.js/Express + SQLite persistente,
>    login, perfis/permissões (RBAC), API e auditoria. Sem métricas fictícias:
>    o que não tem fonte real aparece vazio/zerado.
>
> **Integrações externas continuam em sandbox:** WhatsApp Cloud, LLM/IA,
> Google Agenda e pagamentos **não estão ativos** — dependem de credenciais,
> contas dos provedores e homologação. Nada aqui finge o contrário, e não há
> clientes, métricas de uso ou conformidade LGPD para anunciar: o projeto não
> tem clientes em produção nem certificação de conformidade.

📌 O que já existe e o que ainda falta: [`ROADMAP.md`](ROADMAP.md).
Detalhes do backend: [`server/README.md`](server/README.md).

![Prévia do painel MeAtende AI (demonstração com dados fictícios)](assets/preview.png)

*Imagem de demonstração com dados fictícios — não são métricas de clientes reais.*

---

## 🚀 Como executar

### Opção 1 — demo em arquivo único, sem instalar nada

Abra **`MeAtendeAI.html`** com duplo clique. HTML, CSS, JavaScript e fonte já
estão embutidos; funciona sem servidor e sem internet. É a **demonstração**
(dados fictícios no navegador, selo DEMO) — não cadastre dados reais nela.

### Opção 2 — demo em pastas (desenvolvimento)

O `index.html` usa ES Modules e precisa ser servido por HTTP. Na raiz do
projeto, **sempre com `--bind 127.0.0.1`**:

```bash
# Python 3 (Linux/macOS)
python3 -m http.server 3000 --bind 127.0.0.1

# Windows
py -m http.server 3000 --bind 127.0.0.1
```

Depois abra **http://127.0.0.1:3000**.

> ⚠️ **Por que o `--bind 127.0.0.1` é obrigatório:** servir a pasta do projeto
> expõe **todos os arquivos dela** para quem alcançar o servidor — inclusive
> `server/.env`, se ele existir, com segredos e senha do admin. Sem o bind
> local, qualquer aparelho na mesma rede poderia baixar esse arquivo. Nunca
> sirva a raiz do projeto publicamente; para publicar, use só os arquivos da
> demo (veja “Publicar”) e nunca inclua `.env`.

Alternativa com Node.js 20+ (baixa o servidor `serve` na primeira execução),
também só local:

```bash
npx --yes serve . -l tcp://127.0.0.1:3000
```

Não abra o `index.html` direto com `file://`; para isso existe o
`MeAtendeAI.html`.

### Gerar novamente o arquivo único

Requer **Node.js 20+**. Na raiz do projeto:

```bash
npm ci
npm run build
```

Gera/atualiza **`MeAtendeAI.html`** (o `esbuild` é só ferramenta de build; a
demo não depende de CDN nem de bibliotecas externas em tempo de execução).

---

## 🔐 Modo real local/Docker (backend + login + banco)

Backend com autenticação, permissões por perfil, auditoria e persistência.
**Não** ativa WhatsApp/IA/Google Agenda/pagamentos reais: esses provedores
ficam em sandbox até terem credenciais e homologação (veja “O que falta”).

**Escopo: uma clínica por instalação (single-clinic).** Todos os usuários,
pacientes e agendamentos pertencem à única clínica criada no seed; não há
multi-tenancy nem troca de clínica na interface.

### 1. Configure o `.env` ANTES do primeiro seed

Copie o exemplo e edite `server/.env`:

```powershell
# Windows (PowerShell), na raiz do projeto
Copy-Item server\.env.example server\.env
```

```bash
# Linux/macOS, na raiz do projeto
cp server/.env.example server/.env
```

No `.env`, defina **antes de rodar o seed pela primeira vez**:

- `ADMIN_EMAIL` e uma **`ADMIN_PASSWORD` forte, escolhida por você** — é ela
  que vira a senha do primeiro Gestor. Não existe “senha padrão” como caminho
  normal de uso.
- `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET` e `INTEGRATION_ENCRYPTION_KEY`
  longos e aleatórios (valores de exemplo/placeholder são **rejeitados em
  produção** — o servidor se recusa a subir com eles).
- `HOST=127.0.0.1` (padrão): o servidor só escuta na própria máquina.

> A senha de exemplo do `.env.example` existe só para desenvolvimento em
> `localhost`. Ela é **barrada** quando o servidor é exposto fora do bind
> local (`HOST` público) e em produção — nesses casos o processo não sobe
> até você trocar. Mesmo em localhost, troque-a no primeiro acesso.

### 2. Rodar localmente com Node.js 20+

```bash
cd server
npm ci
npx prisma migrate deploy
npm run seed
npm start
```

Abra **http://127.0.0.1:3000** e faça login com o `ADMIN_EMAIL` /
`ADMIN_PASSWORD` que você definiu. **Troque a senha no primeiro acesso**
(fluxo de troca de senha da própria interface/API) e guarde os segredos fora
do Git — o `.env` nunca deve ser commitado.

O seed é idempotente e conservador: só cria o administrador inicial **se
ainda não existir nenhum Gestor**; rodar de novo não recria admin, não
sobrescreve catálogo e não apaga dados. Catálogo fictício de médicos/tipos
só nasce com `SEED_DEMO_CATALOG=true` na primeira criação da clínica; sem
isso, a clínica começa limpa.

### 3. Rodar com Docker

```powershell
# Windows (PowerShell)
Copy-Item server\.env.example server\.env   # edite segredos/senha antes
docker compose up --build
```

```bash
# Linux/macOS
cp server/.env.example server/.env           # edite segredos/senha antes
docker compose up --build
```

Abra **http://127.0.0.1:3000**. O banco SQLite fica no volume persistente
`meatende-data`. Por padrão a porta é publicada **só no loopback**
(`127.0.0.1:3000:3000`): outros aparelhos da rede **não** alcançam o sistema.

**Expor conscientemente** (rede local ou internet) exige decisão explícita:

1. Troque o mapeamento de porta para `3000:3000` no `docker-compose.yml`
   (ou defina `HOST=0.0.0.0` no modo sem Docker) — sabendo que isso abre o
   acesso para além da própria máquina.
2. Coloque **HTTPS** na frente (proxy reverso com TLS) e defina
   `COOKIE_SECURE=true`; sem isso o cookie de sessão trafega sem proteção.
   Não exponha em HTTP puro.
3. Garanta senha forte e segredos reais no `.env` (placeholders e senha de
   exemplo são barrados fora do localhost/produção), `TRUST_PROXY=true` só
   atrás de proxy confiável e `CORS_ORIGIN` restrito se o frontend ficar em
   outra origem.

### O que o modo real já faz

- Login com senha guardada como **hash bcrypt** (nunca em texto puro),
  access token curto e refresh token rotativo em cookie `httpOnly`.
- Perfis **Gestor, Diretor, Gerente, Atendente e Recepcionista**, com
  permissões aplicadas no backend (RBAC) — a interface só reflete isso.
- CRUD de pacientes, agendamentos, médicos, tipos de consulta, usuários e
  configurações, sempre no escopo da única clínica.
- Agenda com validação de data real, fuso da clínica, horário de
  funcionamento, feriados/bloqueios, buffer entre consultas, antecedência
  mínima e conflito de horário verificado em transação.
- **Persistência no banco** de: perfil/configurações da clínica (horários,
  feriados, buffer, câmbio, piloto automático), playbook, respostas rápidas,
  configurações do agente (prompt/regras) e tipos de consulta — além de
  pacientes, médicos e agendamentos. Recarregar a página não perde isso, e o
  modo real não guarda estado de paciente/agenda no `localStorage`.
- Métricas calculadas dos dados reais; **receita realizada conta só
  agendamentos concluídos (`done`)** — confirmado não é receita.
- Auditoria de ações relevantes e limites/paginação nas listagens (a API não
  devolve tabelas inteiras sem teto; veja [`server/README.md`](server/README.md)).
- Integrações externas registradas como **sandbox**, sem chamadas reais;
  segredos de integração criptografados no banco e nunca devolvidos ao
  frontend.

### O que ainda NÃO sincroniza / não é fonte real

Com cautela, para não vender tela como dado: **funil, fila, “precisa de
você” (needs) e conversas** são telas operacionais **simuladas** nesta
versão — no modo real elas não são alimentadas por WhatsApp real nem por uma
fonte persistida própria, e não devem ser lidas como operação verdadeira da
clínica. O mesmo vale para qualquer contador sem fonte: no modo real, sem
dado real, ele fica vazio/zerado em vez de exibir número fictício. A demo,
ao contrário, mostra esses fluxos com dados fictícios e selo **DEMO**.

### Perfis e permissões (resumo)

| Perfil | Pode |
|---|---|
| **Gestor** | Tudo, incluindo usuários, integrações e configurações. |
| **Diretor** | Gestão ampla: usuários, pacientes, agenda, catálogo, configurações, integrações, auditoria e métricas. |
| **Gerente** | Pacientes, agenda e catálogo; leitura de configurações, integrações e métricas. |
| **Atendente** | Pacientes e agenda operacionais (criar/editar, sem apagar); leitura do catálogo e de métricas. |
| **Recepcionista** | Pacientes e agenda operacionais (criar/editar, **sem apagar** registros); leitura do catálogo. **Não** vê integrações, configurações, relatórios/métricas nem auditoria. |

Detalhe completo em [`server/README.md`](server/README.md).

---

## ✨ O que a demonstração inclui

| Área | Comportamento |
|---|---|
| **Painel** | KPIs e gráficos; na demo, dados fictícios; no modo real, só dados do banco. |
| **WhatsApp & Sophia** | Conversa **simulada**: intenção por regras, oferta de horários futuros e agendamento local. Não envia WhatsApp real. |
| **IA + humano** | Assumir/devolver conversa, compositor humano e respostas rápidas (simulação). |
| **Agendamento** | Horários futuros, antecedência mínima de 30 min no mesmo dia, conflitos e datas em **dd/mm/aaaa**. |
| **Fila / SLA** | Contagem regressiva e prioridade (tela simulada — veja o aviso acima). |
| **Agenda** | Visões semanal/diária, faixa de datas com 15 dias, tipos de consulta e horários de funcionamento. |
| **Funil** | Kanban com arrastar/soltar (tela simulada). |
| **Relatórios** | Períodos de 7/15/30/90 dias, gráficos e CSV dos dados exibidos. |
| **Configurações** | Perfil da clínica, playbook, piloto automático, simulador, respostas rápidas e câmbio editável. |
| **Idiomas e moeda** | PT/EN/ES/FR; valores em BRL convertidos para USD/EUR pelas taxas definidas (sem cotação online). |
| **Tema e som** | Claro/escuro e interruptor de som, com preferências persistidas. |
| **Perfis de acesso** | Na demo, seletor apenas visual; no modo real, login + RBAC de verdade. |
| **Integrações** | Telas de WhatsApp, Google Agenda, pagamentos, CRM e webhooks em **sandbox**. |

- **Persistência da demo:** estado no `localStorage`; para voltar aos dados
  fictícios: **Configurações → Perfil → Reiniciar demo**.
- **Regras exibidas da Sophia** (não diagnosticar, emergência → SAMU 192,
  transferência humana etc.) fazem parte da simulação e **não equivalem a
  certificação nem a conformidade legal**.

---

## 📁 Estrutura

```text
meatende-ai/
├── index.html              # Entrada da versão em módulos (servir por HTTP, bind local)
├── MeAtendeAI.html         # Demo standalone autocontida (duplo clique)
├── config.js               # Modo demo/api (o backend serve a variante "api")
├── build-standalone.cjs    # Gera a demo standalone
├── package.json            # Build + scripts do servidor (Node.js 20+)
├── package-lock.json
├── Dockerfile              # Imagem do modo real (backend + frontend)
├── docker-compose.yml      # Modo real com volume; porta só em 127.0.0.1
├── .github/workflows/ci.yml # CI (build standalone + testes do backend)
├── README.md / ROADMAP.md / CHANGELOG.md / LICENSE
├── docs/                   # Contrato backend v1.2.0 + CI para meus-portfolios
├── tests/                  # Smoke tests do frontend (gráficos vazios/NaN)
├── assets/                 # favicon, preview.png, fonts/ (Plus Jakarta Sans + OFL.txt)
├── css/                    # base, layout, components, pages, theme, responsive,
│                           # animations e cinematic.css
├── js/
│   ├── app.js              # Boot, navegação, topbar, notificações, tema e som
│   ├── api.js / auth-ui.js # Cliente HTTP e tela de login do modo real
│   ├── backend-sync.js     # Hidratação/sincronização com a API (modo real)
│   ├── store.js            # Estado + dados fictícios da demo
│   ├── sophia.js           # Motor de regras da Sophia (simulação)
│   ├── cinematic.js        # Efeitos/rolagem da apresentação
│   ├── i18n.js / charts.js / sound.js / ui.js / utils.js / icons.js / content.js
│   └── pages/              # dashboard, whatsapp, queue, needs, schedule, funnel,
│                           # reports, internal, aiAgent, settings, integrations
└── server/                 # Backend Node.js/Express + Prisma + SQLite
    ├── README.md           # Variáveis, endpoints, RBAC, testes e segurança
    ├── .env.example        # Modelo de configuração (nunca commite o .env real)
    ├── prisma/             # schema.prisma, migrations/ e seed.js
    ├── src/                # app, auth, rbac, secrets e routes/
    └── tests/              # Testes de API/RBAC (node --test)
```

---

## 🌐 Publicar (demo estática)

O GitHub Pages publica **só a demonstração** (HTML/CSS/JS). Ele não roda o
backend, não tem login/banco e não transforma o projeto em sistema de
produção. Há dois caminhos:

### A) Subpasta do repositório de portfólio — `EdgoAlves820/meus-portfolios`

Coloque o projeto na pasta **`MeAtende-AI/`** desse repositório. Com o Pages
ativado na raiz (`main` → `/ (root)`), a demo fica em:

```text
https://edgoalves820.github.io/meus-portfolios/MeAtende-AI/
```

Limitações da subpasta, para não tropeçar:

- A URL carrega o caminho da subpasta; os links internos são relativos, então
  a demo funciona, mas não fica na raiz do domínio.
- O Pages serve a partir da **raiz do repositório**: não dá para apontar o
  Pages só para a subpasta sem reorganizar o repositório (ou usar Actions).
- **CI em subpasta não roda:** o GitHub Actions só executa workflows em
  `.github/workflows/` **na raiz do repositório**. O `ci.yml` dentro de
  `MeAtende-AI/.github/workflows/` é ignorado ali — para ter CI nesse
  caminho, copie/ajuste o workflow para a raiz de `meus-portfolios`
  (com `working-directory: MeAtende-AI` nos passos).
- Tudo que for commitado na subpasta fica público no site: **nunca commite
  `server/.env`**, banco local ou segredos. O backend não roda no Pages; a
  pasta `server/` ali é só código para leitura/portfólio.

### B) Repositório próprio

Crie um repositório vazio (sem README/licença iniciais) e, na pasta do
projeto:

```bash
git init
git add .
git commit -m "feat: MeAtende AI v1.2.1"
git branch -M main
git remote add origin https://github.com/EdgoAlves820/meatende-ai.git
git push -u origin main
```

Depois: **Settings → Pages → Deploy from a branch → `main` → `/ (root)`**.
A demo fica em `https://edgoalves820.github.io/meatende-ai/`. Nesse
caminho o workflow em `.github/workflows/ci.yml` já está na raiz e o CI roda
(build standalone + testes do backend) a cada push/pull request.

Nos dois caminhos: caminhos relativos + navegação por hash, adequados a
hospedagem estática; selo DEMO visível; nenhum dado real.

---

## 🏥 O que falta (sem contradição com o que já existe)

Backend, login, RBAC, agenda persistida e auditoria **já existem** — o que
falta é o entorno de produção e as integrações reais. Roteiro completo em
[`ROADMAP.md`](ROADMAP.md).

1. **WhatsApp Cloud real:** conta/provedor, número, webhook, envio/recebimento
   e consentimento — hoje é sandbox, sem chamadas reais.
2. **LLM real:** provedor e chave **no backend** (nunca no frontend), com
   regras de segurança, limites e transferência humana — hoje a Sophia é um
   motor de regras simulado.
3. **Google Agenda e pagamentos reais:** OAuth/sincronização e cobranças com
   webhooks e credenciais próprias — hoje são telas sandbox.
4. **Operação de produção:** HTTPS de verdade, backups testados, monitoramento,
   logs centralizados, MFA/recuperação de senha e revisão de permissões.
5. **LGPD e clínica:** base legal, consentimento, retenção/exclusão e revisão
   jurídica/técnica. Limites atuais, sem promessa de conformidade:
   - **Sem criptografia em repouso** do banco (só os segredos de integração
     são criptografados); quem tiver o arquivo do SQLite lê os dados.
   - **Sem fluxo de consentimento nem política de retenção** implementados.
   - Ao excluir um paciente, nome/notas dos agendamentos dele são
     **anonimizados**, mas isso não é um programa completo de eliminação/
     retenção de dados pessoais.
   - Portanto: **não prometa conformidade LGPD** com esta versão e não trate
     o modo local como homologação clínica.
6. **Escala:** SQLite e single-clinic atendem uso local/pequeno; multi-clínica
   e volume maior pedem PostgreSQL/gerenciado e paginação completa das
   listagens (hoje há limites/tetos — veja [`server/README.md`](server/README.md)).

> **Não insira tokens, chaves de pagamento ou dados reais de pacientes na
> demo.** `localStorage` não é armazenamento seguro para segredos nem para
> dados sensíveis.

---

## ✅ Verificações

A suíte do backend roda com `cd server && npm test` e o CI
(`.github/workflows/ci.yml`, na raiz do repositório) executa build standalone
+ testes do backend. O que cada versão mudou está no
[`CHANGELOG.md`](CHANGELOG.md) — sem afirmar teste que não foi executado.
Verificação local de interface não substitui teste de segurança, integração
real nem homologação clínica.

---

## 📄 Licença e créditos de terceiros

- **Código do projeto:** **licença proprietária — todos os direitos
  reservados** a EdgoAlves820. Público para portfólio e avaliação; **não pode
  ser copiado, modificado, distribuído, usado ou vendido sem autorização
  prévia e por escrito do autor**. Veja [`LICENSE`](LICENSE).
- **Fonte Plus Jakarta Sans:** SIL Open Font License 1.1, texto integral em
  [`assets/fonts/OFL.txt`](assets/fonts/OFL.txt).

## 👨‍💻 Autor

Criado e desenvolvido por **[EdgoAlves820](https://github.com/EdgoAlves820)**.
