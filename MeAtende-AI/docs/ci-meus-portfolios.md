# CI no repositório meus-portfolios

Há dois workflows equivalentes:

- `.github/workflows/ci.yml` — para quando o MeAtende AI é o repositório
  (raiz = projeto).
- `.github/workflows-meus-portfolios/ci.yml` — versão pronta para a
  **raiz do meus-portfolios**, onde o projeto fica em `MeAtende-AI/`.
  Para ativar, copie esse arquivo para
  `.github/workflows/meatende-ai-ci.yml` na raiz do meus-portfolios.
  Ele já vem com `permissions: contents: read`, filtro `paths`
  (`MeAtende-AI/**`), cache dos dois `package-lock.json`, build do
  standalone com `git diff --exit-code -- MeAtendeAI.html` (falha se o
  HTML commitado estiver desatualizado) e testes do backend
  (`npm ci`, `prisma generate`, `npm test`).

Não copie os dois para o mesmo repositório: no meus-portfolios só o
`meatende-ai-ci.yml` da raiz deve ficar ativo.
