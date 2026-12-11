# Changelog

## 1.2.1 — Correção do menu lateral invisível (11/12/2026)

- **Menu lateral voltou a aparecer na demo:** o reveal cinematográfico
  marcava os itens do menu (`.nav-item`) como `data-cine` (invisíveis até
  revelar) e o refresh da página desconectava o observer antes de ele
  revelar o menu — resultado: só os títulos dos grupos apareciam.
  Agora o menu nunca entra no reveal, o observer é persistente e o CSS
  garante o shell (menu/topbar) sempre visível. Teste de regressão incluído.
- Selos **DEMO** repetidos removidos do dashboard (ficam no menu e no topo,
  além do aviso no subtítulo); a demonstração continua identificada.

## 1.2.0 — Pronto para uso: demo + modo real local/Docker (11/12/2026)

Versão de consolidação. A **demo standalone** e o **modo real local/Docker**
ficam prontos para uso nos seus escopos; **WhatsApp Cloud, LLM, Google Agenda
e pagamentos continuam em sandbox** — dependem de credenciais e homologação
dos provedores e não fazem chamadas reais. Sem clientes, métricas de uso ou
conformidade LGPD inventados.

### Frontend / experiência
- Selo **DEMO** visível na demonstração; no modo real, nenhum contador ou
  métrica fictícia — sem fonte real, o valor fica vazio/zerado.
- Telas operacionais simuladas (funil, fila, “precisa de você”, conversas)
  tratadas como simulação, não como fonte real de operação.
- Persistência no modo real de configurações da clínica, playbook, respostas
  rápidas, configurações do agente e tipos de consulta (recarregar não perde).
- Login e troca de senha no primeiro acesso; menu/rotas respeitam o RBAC
  (Recepcionista não vê integrações, configurações nem relatórios).
- Correções de encaixe/responsivo herdadas e consolidadas da linha 1.1.x
  (cards, nomes longos, agenda no celular, telas estreitas sem rolagem
  horizontal).

### Backend / segurança
- **Bind local por padrão:** servidor escuta em `127.0.0.1` (`HOST`
  configurável); Docker publica a porta só no loopback. Expor exige decisão
  consciente + HTTPS + `COOKIE_SECURE=true`.
- Senha do admin definida pelo usuário no `.env` **antes do primeiro seed**;
  senha de exemplo só vale para desenvolvimento em localhost e é barrada com
  `HOST` público/em produção. Segredos placeholder são rejeitados em produção.
- Senhas com **hash bcrypt**, access token curto, refresh rotativo em cookie
  `httpOnly`, rate limit no login, Helmet/CSP, CORS same-origin por padrão e
  validação de entrada com Zod.
- RBAC completo (Gestor, Diretor, Gerente, Atendente, Recepcionista) aplicado
  no backend, com proteção do último Gestor ativo.
- Seed conservador: administrador inicial só é criado se ainda não existir
  nenhum Gestor; restart não sobrescreve catálogo nem recria item apagado.
- Escopo **single-clinic** explícito: uma clínica por instalação.
- Agenda: data real, fuso da clínica, horário de funcionamento, feriados,
  buffer, antecedência mínima e conflito verificado em transação.
- Listagens com **limites/paginação** (sem devolver tabelas inteiras sem teto)
  e métricas dos dados reais — **receita realizada só de agendamentos
  concluídos (`done`)**.
- Excluir paciente **anonimiza nome/notas** dos agendamentos dele.
- Segredos de integração criptografados no banco (AES-256-GCM) e nunca
  devolvidos ao frontend; bootstrap sanitizado e gated por permissão.
- Limites declarados: sem criptografia do banco em repouso, sem fluxo de
  consentimento/retenção, sem MFA/recuperação de senha — nenhuma conformidade
  LGPD é prometida.

### Documentação
- README reescrito para a v1.2.0: Node.js 20+, árvore real de pastas
  (incluindo `cinematic`, `config.js`, CI e `CHANGELOG.md`), publicação em
  subpasta `EdgoAlves820/meus-portfolios` (`MeAtende-AI/`) e em repositório
  próprio, limitações do GitHub Pages em subpasta, comandos Windows
  (`Copy-Item`) e Unix (`cp`), aviso de `--bind 127.0.0.1` ao servir a pasta
  (protege `server/.env`), exposição consciente no Docker e onde o workflow
  de CI precisa ficar para rodar.
- `ROADMAP.md` coerente com o implementado (backend/login/RBAC prontos) e com
  o futuro (integrações reais, LGPD, produção, escala).
- `server/README.md` atualizado: variáveis (incluindo `HOST`), endpoints,
  RBAC, testes, segurança e limitações.
- `LICENSE`: correções de texto (“código-fonte”, “CLÍNICO”), autor
  EdgoAlves820 e crédito da fonte sob OFL.

### Testes / CI
- Suíte do backend (`cd server && npm test`, `node --test`) cobrindo saúde,
  login, autenticação obrigatória, RBAC (incluindo Recepcionista), segredo de
  integração, agenda inválida/conflito e auditoria; workflow de CI com build
  standalone + testes do backend.
- Este changelog não afirma resultado de execução que não tenha sido rodado:
  confira a saída do CI/`npm test` da entrega antes de citar “testes
  passando”.

## 1.1.1 — Encaixe de cards e nomes (07/12/2026)

- Nomes longos de paciente/profissional/clínica não quebram os cards:
  reticências onde o espaço é curto e quebra segura onde há espaço.
- Card "Precisa de você" no mobile: medidor de confiança vai para baixo do
  nome, sem espremer o nome em coluna estreita.
- Fila no mobile: anel de SLA e botões ajustados; ações quebram sem cortar texto.
- KPIs com altura alinhada e subtítulo no rodapé do card.
- Centro do gráfico da Sophia sem texto cortado pelo anel.
- Telas de 320–360px sem rolagem horizontal; botões do topo do painel empilham.
- Agenda no celular abre na lista do dia (nomes legíveis); no desktop, na semana.

## 1.1.0 — Fase 0 (07/12/2026)

Correções de base antes do piloto real. Nenhuma integração externa foi ativada:
WhatsApp, LLM, calendário e pagamentos continuam em sandbox.

### Perfis e permissões
- Perfil **Recepcionista** implementado no backend (pacientes/agenda, sem apagar
  registros e sem ver integrações/configurações).
- Perfil antigo **Sócio** removido; migration converte usuários existentes para
  Recepcionista.
- Proteção contra remover/desativar o último Gestor ativo.
- Menu/rotas do modo real respeitam permissão (relatórios, configurações e
  integrações).

### Segredos e modo real
- Config de integrações criptografada no banco (AES-256-GCM) com
  `INTEGRATION_ENCRYPTION_KEY` e nunca devolvida ao frontend.
- `/bootstrap` só entrega integrações para quem tem `integrations:read`, sempre
  sanitizadas.
- Demo não aceita nem guarda token/chave de integração no navegador.
- Modo real não carrega nem grava estado no `localStorage`; logout limpa o
  estado local; contadores/métricas fictícios zerados/removidos.
- CORS same-origin por padrão, CSP no Helmet, `TRUST_PROXY` explícito e cookie
  seguro configurável no Docker Compose.
- Troca de senha pela API, auditoria de login falho e revogação de sessões em
  reuso de refresh token.

### Agenda e seed
- Validação de data real (31/02 é recusado), fuso horário da clínica, horário
  de funcionamento, feriados/bloqueios e buffer entre consultas.
- Conflito verificado em transação; paciente/médico/tipo precisam ser da mesma
  clínica; PATCH não troca `id` e reativar agendamento revalida o horário.
- Seed mínimo por padrão. Catálogo fictício só com `SEED_DEMO_CATALOG=true` na
  primeira criação da clínica; restart nunca sobrescreve preço/nome nem recria
  item apagado.

### Qualidade
- Script de testes do servidor corrigido e suíte ampliada (RBAC da
  Recepcionista, segredo de integração, agenda inválida/conflito/cross-clinic).
- CI no GitHub Actions: build standalone + testes do backend.
