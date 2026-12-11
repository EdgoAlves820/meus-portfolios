# 🏥 Roadmap — MeAtende AI

Versão atual: **1.2.0 (11/12/2026)**. Este documento separa o que **já está
implementado** do que é **futuro**, para ninguém confundir tela de demonstração
com recurso em produção. Voltar ao [README](README.md).

## Situação atual

| Área | Situação na v1.2.0 |
|---|---|
| Demo standalone (`MeAtendeAI.html`) e demo estática (Pages), com selo DEMO | ✅ Pronta para uso |
| Modo real local/Docker: backend, API, SQLite persistente, migrations e seed | ✅ Pronto para uso local |
| Login (hash bcrypt, access token curto, refresh `httpOnly`) e RBAC no backend | ✅ Implementado |
| Perfis Gestor, Diretor, Gerente, Atendente e Recepcionista | ✅ Implementado |
| Pacientes, agenda, médicos, tipos de consulta e usuários (CRUD) | ✅ Implementado |
| Persistência de configurações/playbook/respostas rápidas/agente/tipos de consulta | ✅ Implementado |
| Agenda: fuso, horários, feriados, buffer, antecedência e conflito em transação | ✅ Implementado |
| Auditoria, limites/paginação nas listagens, métricas dos dados reais | ✅ Implementado |
| Bind local `127.0.0.1` por padrão; exposição só consciente, com HTTPS | ✅ Implementado |
| WhatsApp Cloud real (envio/recebimento, webhook, consentimento) | ⬜ Sandbox — depende de credenciais/homologação |
| LLM/IA real conectada pelo backend | ⬜ Sandbox — Sophia atual é motor de regras simulado |
| Google Agenda real (OAuth/sincronização) | ⬜ Sandbox |
| Pagamentos reais (cobranças/webhooks) | ⬜ Sandbox |
| Funil, fila, “precisa de você” e conversas como fonte real persistida | ⬜ Telas operacionais simuladas |
| Multi-clínica (multi-tenancy) | ⬜ Fora do escopo atual: **single-clinic** |
| LGPD completa (consentimento, retenção, criptografia em repouso) | ⬜ Pendente — sem promessa de conformidade |
| Produção (HTTPS gerenciado, backups, monitoramento, MFA, homologação) | ⬜ Pendente |

## Implementado até a v1.2.0

- Dois modos honestos: demo com dados fictícios e selo DEMO; modo real sem
  métricas fictícias (sem fonte real, contador fica vazio/zerado).
- Backend Node.js 20+/Express + Prisma + SQLite, local ou Docker (volume
  persistente, porta publicada só em `127.0.0.1` por padrão).
- Autenticação e RBAC aplicados no backend; Recepcionista opera
  pacientes/agenda sem apagar e sem ver integrações/configurações/relatórios.
- Seed conservador: admin inicial só é criado se ainda não existir nenhum
  Gestor; catálogo fictício só com `SEED_DEMO_CATALOG=true` na criação.
- Segredos de integração criptografados no banco e nunca devolvidos ao
  frontend; placeholders e senha de exemplo barrados em produção/fora do
  bind local.
- Receita realizada nas métricas conta apenas agendamentos concluídos
  (`done`); exclusão de paciente anonimiza nome/notas dos agendamentos dele.

## Futuro (ordem sugerida)

1. **Piloto controlado:** uma clínica, dados controlados, HTTPS, backups
   testados e revisão de permissões antes de qualquer dado real.
2. **WhatsApp Cloud real:** conta/número do provedor, webhook no backend,
   envio/recebimento, consentimento e handoff humano de verdade — e só então
   funil/fila/needs/conversas passam a ter fonte real.
3. **LLM real pelo backend:** chave fora do frontend, regras de segurança,
   limites de custo/uso, registro de decisões e transferência humana.
4. **Google Agenda e pagamentos:** OAuth/sincronização e cobranças com
   webhooks, idempotência e credenciais próprias de cada provedor.
5. **LGPD e operação clínica:** base legal, consentimento, retenção/exclusão,
   criptografia em repouso, controle de acesso organizacional e revisão
   jurídica/técnica. Hoje **não** há consentimento/retenção implementados nem
   criptografia do banco em repouso — não prometa conformidade.
6. **Produção e escala:** MFA/recuperação de senha, monitoramento/logs,
   PostgreSQL/gerenciado, paginação completa e, se um dia fizer sentido,
   multi-clínica (hoje é explicitamente single-clinic).

## Aviso de segurança

> **Não insira tokens, chaves de pagamento ou dados reais de pacientes na
> demo.** O `localStorage` não é armazenamento seguro para segredos nem para
> dados sensíveis. No modo real, exponha o servidor apenas de forma
> consciente: HTTPS + `COOKIE_SECURE=true`, senha forte e segredos reais.

Concluir este roadmap exige integrações com credenciais/homologação dos
provedores, testes e revisão técnica/jurídica. A presença deste documento
não significa que esses requisitos estejam implementados nem que o sistema
esteja certificado para uso clínico.
