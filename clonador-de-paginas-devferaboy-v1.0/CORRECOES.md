# Correções e novidades — CloneAgent v2.8.0


## Correção — lojas grandes (CSS de swatches, nota baixa na validação)

Caso real: clone de loja com validação 17/100 — 853 recursos externos,
132 assets falhos e 10 referências quebradas. Causas e correções:

- **Orçamento de arquivos:** o limite era 600 assets por clone; um único
  CSS de variações (swatches) de loja referencia centenas de imagens e
  estourava o limite, deixando o restante como recurso externo residual
  — e de forma silenciosa, sem aviso nem registro para retry. Limite
  subiu para **2.000** (o teto de 220 MB continua valendo) e recurso
  barrado pelo limite agora conta como falha registrada.
- **Srcset enxuto:** lojas geram 10+ larguras por imagem; baixar todas
  consumia o orçamento. Agora são mantidos até 4 candidatos espaçados
  por imagem (menor, dois intermediários e maior).
- **Imagem de CSS que não baixou** vira placeholder transparente
  embutido (clone não depende de rede offline), com a URL original num
  comentário-marcador para o retry restaurar a referência. Fontes e
  outros recursos que falharam são absolutizados em vez de virarem
  caminho local quebrado; `@import` relativo que falhou idem.
- **Source maps:** comentários `sourceMappingURL` de JS/CSS baixados são
  removidos (o `.map` não é clonado; o comentário gerava referência
  local quebrada e 404 no console).
- **Retry maior:** lista de falhas e retry de 100 para **500** recursos.
- Links `preconnect`/`dns-prefetch`/`prefetch` e atributos lazy-load
  restantes (`data-src` etc.) são removidos do clone offline.

## Novidades v2.8.0 — fila de URLs e retry do que falhou

### Fila de URLs (`static/index.html`)

- Campo **Fila de URLs** (até 10, uma por linha, deduplicadas): ao clonar,
  cada URL vira um job, **um por vez**, com as opções do formulário; a
  lista mostra estado por item (na fila / clonando / concluído / erro /
  cancelado) e cada clone concluído entra no histórico como ZIP separado.
- Cancelar durante a fila cancela o item atual e encerra a fila.
  Fila vazia mantém o comportamento de URL única de sempre.

### Tentar de novo só o que falhou (`retry_failed.py`, novo)

- Cada asset que falha no download (inclusive "servidor devolveu HTML")
  passa a ser registrado de forma estruturada em `stats.failed_assets`:
  URL absoluta, URL crua, base, tipo e erro (máx. 100, sem duplicar).
- Botão **Tentar de novo só o que falhou (N)** no resultado e endpoint
  `POST /api/jobs/{id}/retry-failed`: baixa de novo **só** esses recursos
  (com os retries internos de sempre), reescreve as referências nos
  HTML/CSS do clone, reempacota o ZIP e atualiza `stats`
  (`failed`/`failed_assets`/contagens/`zip_size`) — sem recapturar a
  página. Nomes de arquivos já existentes no clone nunca são
  sobrescritos.
- Clones anteriores à v2.8 não têm a lista estruturada: o endpoint
  responde 409 explicando que é preciso recapturar.

### Logo nova inteira no cabeçalho

- Aplicada a opção **3 · Nova inteira**: a nova logo aparece completa e
  transparente no cabeçalho, sem container quadrado ou circular, fundo,
  borda, divisor ou sombra formando caixa.
- Ao lado da logo ficam os textos visíveis **“DevFeraBoy”** e
  **“Clonador de Páginas”**, equilibrados no desktop/mobile e nos temas
  claro/escuro, sem fundo xadrez ou halo.
- Favicon, ícones da extensão (`extension/icon16/48/128.png`) e
  `build/devferaboy.ico` usam a nova logo.

### Testes da v2.8.0

- `tests/test_retry_queue.py` (novo): recuperação de asset falho com
  reescrita de referência e reempacotamento, recurso que continua
  falhando, lista vazia/ausente = 409, registro estruturado de falha no
  `AssetManager` e presença da UI de fila/retry na página.

### Arquivos principais alterados/criados na v2.8.0

- `retry_failed.py` (novo), `tests/test_retry_queue.py` (novo)
- `models.py` (`stats.failed_assets`), `assets.py` (registro estruturado)
- `app.py` (versão 2.8.0 + endpoint `/retry-failed`), `static/index.html`
  (fila + botão de retry + cabeçalho da logo nova inteira), assets da nova
  logo (`static/devferaboy-avatar.webp`, `static/favicon.png`, ícones da
  extensão e `build/devferaboy.ico`), `tests/test_api.py` (versão),
  `README.md`, `CORRECOES.md`


## Novidades v2.7.0 — editor rápido pós-clone

### Editor de textos e links (`editor.py`, novo)

- Painel **Editar textos e links do clone** no resultado: pares de/para de
  textos e de links, com botão de aplicar e relatório do que trocou.
- Endpoint `POST /api/jobs/{id}/edit` (mesma chave/cookie dos demais
  endpoints): aplica as trocas na pasta do clone e reempacota
  `clone.zip` + `files.json`; a prévia ao vivo recarrega na UI.
- Textos: nós de texto fora de `<script>`/`<style>`, atributos
  `alt`/`title`/`placeholder` e `content` de `<meta>`. Links:
  `href`/`src`/`action`/`poster`/`data-src`/`cite`/`background`, `srcset`,
  e `url()`/`@import` em CSS, `<style>` inline e `style=""`.
- Relatório por par (ocorrências trocadas), arquivos alterados e avisos
  para pares não encontrados. Arquivo sem alteração não é reescrito.
- Validação: máx. 100 pares por tipo, origem não vazia, limites de
  tamanho, esquemas perigosos (`javascript:` etc.) recusados como destino
  de link; só arquivos dentro do clone, sem symlinks.

### Testes da v2.7.0

- `tests/test_editor.py` (novo): 10 testes — escopo/contagens de texto,
  links em href/srcset/CSS/style inline, avisos de não encontrado,
  validações, reempacotamento e endpoint (aplica + reconstrói o ZIP,
  vazio = 400, job inexistente = 404, UI presente na página).
- Suíte completa: **49/49 aprovada**, incluindo os testes de integração
  com Chromium do validador.

### Arquivos principais alterados/criados na v2.7.0

- `editor.py` (novo), `tests/test_editor.py` (novo)
- `app.py` (versão 2.7.0 + endpoint `/edit`), `static/index.html`
  (painel do editor), `tests/test_api.py` (versão), `README.md`,
  `CORRECOES.md`

## Novidades v2.6.0 — exportação para WordPress

### Botão e endpoint (`wordpress.py`, novo)
- Botão **Exportar para WordPress** no resultado do clone e endpoint
  `GET /api/jobs/{id}/wordpress`, com a mesma chave/cookie dos demais
  downloads. Baixa `<slug>-wordpress.zip` com `README-WORDPRESS.md`,
  `validacao.json` (quando disponível) e duas rotas:
  1. **`1-subpasta-hospedagem/landing/`** — estrutura pronta para enviar a
     `public_html/landing/` (`index.html`, `assets/`, `paginas/` com
     caminhos relativos preservados).
  2. **`2-tema-filho/`** — `template-cloneagent-<slug>.php` (+ templates das
     páginas internas do mini-site) e pasta `cloneagent-<slug>/` para copiar
     à raiz de um **tema filho existente** (não é tema instalável sozinho).
     O template aparece em Atributos da página, preserva título/meta/CSS/JS/
     corpo/classes, reescreve assets para `get_stylesheet_directory_uri()`
     e links internos para `home_url('/slug/')` (slugs sugeridos em tabela
     no `README-WORDPRESS.md`), sem header/footer do tema
     (só `wp_head()`/`wp_footer()`).
- **Segurança:** sequências `<?php`, `<?=`, `<?` e `?>` vindas do conteúdo
  clonado são neutralizadas no template — só o PHP emitido pelo CloneAgent
  é executável. Slugs/caminhos são validados (traversal, nomes reservados do
  Windows e do WordPress) e arquivos com extensão executável
  (.php, .htaccess etc.) são renomeados com `.txt`, com referências ajustadas.
- Avisos no pacote: clone estático não vira página editável no
  Gutenberg/Elementor; formulários/login/checkout/backend precisam de
  plugin/serviço; WordPress.com pode não permitir FTP/template conforme o
  plano; usar só página própria ou com permissão.

### Testes da v2.6.0
- `tests/test_wordpress.py`: estrutura do ZIP, referências relativas da
  subpasta íntegras, template com assets/links reescritos, neutralização de
  PHP clonado, slug/caminho seguro, renomeação de executáveis e
  endpoint/API com autorização (chave/cookie), 409/404.

### Arquivos principais alterados/criados na v2.6.0
`wordpress.py` (novo), `app.py` (versão 2.6.0 + endpoint WordPress),
`static/index.html` (botão no resultado), `tests/test_wordpress.py` (novo),
`tests/test_api.py`, `README.md`, `CORRECOES.md`.

---

## Novidades v2.5.0 — validador automático + testes

### Validador automático pós-clone (`validator.py`, novo)
- Roda ao fim de cada clonagem (opção **Validar clone automaticamente** em
  *Mais opções de captura*, ligada por padrão; API: `validate_clone`).
  Falha do validador nunca derruba o clone: vira relatório parcial.
- **Estático:** varre HTML/CSS/SVG (`src`/`href`/`srcset`/`poster`/`url()`/
  `@import`/`og:image`/sprites) e aponta referência local quebrada, link
  interno de mini-site quebrado e recurso externo residual, com arquivo,
  referência (sem query, para não expor token) e detalhe.
- **Navegador offline:** abre o clone via `file://` no Chromium (desktop,
  mobile e páginas internas, com timeout de ~30s e rede externa bloqueada),
  coletando erros de console, `pageerror`, falhas locais e tentativas de
  requisição externa. No formato arquivo único, o `.html` gerado também é
  aberto e conferido (referência local = não embutida).
- **Visual:** captura original desktop e mobile (390px) no motor Chromium e
  compara com o clone; sem captura comparável (modo rápido, importação,
  dimensões diferentes), o relatório diz "sem base comparável".
- **Relatório:** painel no resultado da UI, `result.validation` na API,
  `GET /api/jobs/{id}/validation` e **`validacao.json` dentro do ZIP**.
  Nota 0–100 com fórmula transparente (descontos com tetos listados no
  relatório): 90–100 aprovado, 70–89 atenção, abaixo de 70 reprovado;
  sem verificação completa no navegador, a nota máxima é 89.
- Histórico da UI guarda a nota da validação de cada clone.

### Suíte de testes (`tests/`, novo) e CI
- `unittest` da stdlib, sem dependência extra de runtime
  (`requirements-dev.txt` só documenta a separação).
- Cobre validador (íntegro aprovado, quebrado detectado, arquivo único,
  teto sem navegador), regressões da v2.4.2 e API local.
- Integração com Chromium separada em `tests/test_integration_browser.py`,
  ligada por `CLONEAGENT_RUN_BROWSER_TESTS=1`.
- `.github/workflows/tests.yml`: Windows + Linux, Python 3.11/3.12,
  instalando o Chromium do Playwright e rodando a suíte completa.
- Rodar no Windows: `python -m unittest discover -s tests -v`
  (integração: `set CLONEAGENT_RUN_BROWSER_TESTS=1` antes).

### Arquivos principais alterados/criados na v2.5.0
`validator.py` (novo), `cloner.py`, `capture.py`, `models.py`, `app.py`
(versão 2.5.0 + endpoint de validação), `static/index.html`, `tests/`,
`.github/workflows/tests.yml`, `requirements-dev.txt`, `README.md`.

---

# Correções — CloneAgent v2.4.2

Revisão e correção do ZIP enviado (`clone-agent-windows__2.zip`, v2.4.1).
Nenhuma funcionalidade foi removida; o projeto não foi reescrito.

## Como rodar no Windows

1. Extraia **toda** a pasta `clone-agent` do ZIP (não rode de dentro do ZIP).
2. Tenha o Python 3.9+ instalado com **“Add python.exe to PATH”** marcado.
3. Dê dois cliques em **`iniciar.bat`**. Na primeira vez ele cria `.venv`,
   instala as dependências e o Chromium, sobe o servidor e abre
   `http://localhost:8000` no navegador.
4. Cole a URL da página pública e clique em **Clonar página**.
5. Para parar: `Ctrl+C` na janela do servidor ou feche a janela.
   Outra porta: `set PORT=8080 && iniciar.bat` no Prompt de Comando.

Para gerar o executável standalone, use `gerar_exe.bat` num PC Windows
(o PyInstaller não faz cross-compile).

## Bugs corrigidos

### Clonagem que travava ou saía quebrada
- **`assets.py` — deadlock de `@import` cíclico:** CSS A importando B e B
  importando A (ou auto-import) travava a clonagem para sempre. Agora o import
  cíclico é removido, como manda a especificação do CSS.
- **`assets.py` — `@import`/`url()` dentro de comentários CSS** eram tratados
  como reais e geravam downloads/404 fantasmas (ex.: comentários do Compass
  no python.org). Comentários agora são ignorados.
- **`htmlproc.py` — `<base href>` era ignorado:** assets relativos eram
  procurados no caminho da página, não no da base (404 em sites com CDN/base).
- **`htmlproc.py` — lazy-load fora do Chromium:** `data-src`/`data-srcset`
  (modo rápido e importação via extensão/bookmarklet) agora viram `src`/`srcset`.
- **`htmlproc.py` — `<use>`/`<image>` SVG, `<object>`, `modulepreload`,
  preload de vídeo/áudio/worker, `og:image` e fragmento `#ícone`** de sprites
  SVG não eram reescritos/baixados corretamente.
- **`capture.py` — mini-site após redirect:** links internos eram rejeitados
  quando a URL inicial redirecionava (ex.: `www.` → domínio raiz).
- **`capture.py` — página de erro como “clone pronto”:** HTTP 401/403/404/429/5xx
  no Chromium agora é erro claro (com dica de usar “Capturar esta aba”),
  igual ao modo HTTP rápido.
- **`capture.py` — charset:** HTML ISO-8859-1 no modo rápido virava mojibake;
  agora respeita charset do header e do `<meta>`.
- **`assets.py` — poda de CSS com offsets deslocados:** os intervalos do CDP
  são offsets no texto original; podar depois de remover `@charset`/injetar
  `font-display` podava as regras erradas. Ordem corrigida.
- **`cssopt.py` — `@layer` podado ressuscitava as regras removidas.**
- **`singlefile.py` — arquivo único:** `srcset` com `data:` URI era corrompido
  pela divisão ingênua em vírgulas; `@import ... layer/supports(...)` virava
  `@media` inválido; folha `alternate stylesheet` era ativada; fragmento de
  sprite SVG se perdia; `@import` cíclico/comentado e teto total de embutidos.
- **`assets.py` — nomes reservados do Windows:** `con.png`, `aux.css` etc.
  falham ao gravar no Windows; agora são prefixados (`_con.png`).
- **Falha de um asset não derruba o clone:** erro ao salvar/baixar um arquivo
  vira aviso; página HTML de erro/desafio devolvida no lugar de CSS/imagem/
  fonte/JS é detectada em vez de salva como arquivo quebrado. Mídia/JS
  descartados pelo modo escolhido não são mais baixados à toa.
- **`cloner.py`:** páginas duplicadas após redirect são deduplicadas, arquivos
  antigos do job não vazam para o ZIP e os nomes no ZIP usam `/` sempre.

### Interface e API
- **Tema escuro não persistia** ao recarregar (valor salvo com aspas JSON).
- **Com `CLONEAGENT_API_KEY`, download/prévia/thumbnail davam 401** porque
  `<a>`/`<img>`/`<iframe>` não mandam header: agora quem prova conhecer a
  chave recebe cookie HttpOnly e tudo funciona.
- **URL com porta inválida** (`:abc`, `:99999`) retornava 500; agora é 400 com
  mensagem clara. URLs `//dominio/...`, com espaços e domínio internacional
  (IDNA) são normalizadas.
- Logs da UI acompanham por sequência (a poda de logs antigos no servidor
  fazia linhas sumirem/duplicarem); histórico marca os 8 itens corretamente;
  erros de validação da API são exibidos legíveis; polling sem sobreposição.
- Extensão: valida o servidor local, restaura a rolagem da aba, congela
  animações como promete o rótulo, trata lazy-load e lista recursos certos.

### Segurança e operação
- **TLS verificado por padrão** (antes `verify=False`/`ignore_https_errors`
  em tudo). Para staging próprio com certificado autoassinado/expirado:
  `CLONEAGENT_INSECURE_TLS=1` antes de iniciar.
- Variáveis `HTTP(S)_PROXY`/`NO_PROXY` do ambiente não desviam nem quebram as
  conexões com IP pinning anti-SSRF; sub-recursos/redirects do Chromium
  também passam pela checagem de DNS anti-rebinding.
- `iniciar.bat` valida `PORT`, respeita `HOST` (rede local com chave) e não
  atualiza o pip a cada execução. `start.sh` usa `.venv` própria (PEP 668).
- Build do `.exe` falha alto e claro se o Chromium não estiver presente para
  embutir, em vez de gerar pacote “completo” sem navegador.
- `requirements.txt` com tetos de versão maior para não quebrar numa
  atualização futura incompatível.

## Testes executados nesta revisão

- Compilação de todos os `.py`, `node --check` da UI e da extensão.
- Suíte controlada (29 verificações): normalização de URL/porta inválida/IDNA,
  crawl após redirect, charset Latin-1, pacote multi-página com
  `<base href>`, CSS `@import`/fonte/imagem/JS/sprite/`og:image`, links
  internos localizados, referências locais existentes, asset falho como aviso,
  arquivo único sem referências locais, API (health, config, cookie de chave,
  SSRF localhost bloqueado, porta inválida 400, ZIP da extensão).
- `@import` cíclico A↔B sequencial e concorrente: conclui sem travar.
- Servidor real via uvicorn: `/healthz`, `/` e `/api/config` respondendo.
- Clonagem pública (modo HTTP rápido): `example.com` (1 página, ZIP ok),
  `wikipedia.org` (14 imagens, 0 falhas) e `python.org` (4 CSS, 30 imagens,
  19 fontes, 0 falhas após a correção dos comentários CSS).
  Observação: o ambiente de teste tinha DNS/proxy restritos, então a
  resolução pública foi feita via DNS-over-HTTPS só no harness de teste;
  no Windows o app usa o DNS normal com IP pinning.
- Captura Chromium (Playwright) em site local controlado de 2 páginas:
  DOM, mini-site, reuso de CSS/imagem do navegador, thumbnail, PNG
  full-page e PDF gerados.

## Limitações que continuam (reais)

- Nenhum clonador copia 100% páginas com login, CAPTCHA ou anti-bot pelo
  servidor: nesses casos use **Capturar esta aba** (bookmarklet/extensão),
  que usa a sua sessão do navegador.
- O clone é front-end estático: login real, carrinho, busca com banco de
  dados e APIs privadas não são copiados.
- Scripts `type="module"` com imports relativos e SPAs com hidratação podem
  não funcionar offline; o modo **JS seguro** remove esses bootstraps de
  propósito para preservar o visual capturado.
- Limites operacionais: 25 MB por asset, 220 MB por clone, 600 assets,
  até 15 páginas pela API (10 pelos botões da UI), jobs expiram em 3h.
