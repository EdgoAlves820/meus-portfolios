# DevFeraBoy · Clonador de Páginas

> **Qualquer página. Sua, offline, em segundos.**  
> Cole a URL — ou capture a aba que você já está vendo — e receba o front-end inteiro pronto para rodar sem internet: HTML, CSS, JavaScript, imagens e fontes, com todos os links reescritos. Baixe em **ZIP estruturado** (com `README.md` + `LICENSE`) ou em **um único `.html`** com tudo embutido.

Motor: `FastAPI` · `Playwright (Chromium real)` · `BeautifulSoup + SoupSieve` · Interface: `HTML5` · `CSS3` · `Vanilla JS puro (zero CDNs)` · Licença `MIT` · **v1.0.3**

---

## Sumário

1. [Início rápido](#início-rápido)
2. [Distribuir como .exe sem Python (v2.4)](#distribuir-como-exe-sem-python-v24)
3. [Interface e experiência (v2.2)](#interface-e-experiência-v22)
4. [Formatos de saída](#formatos-de-saída)
5. [Exportar para WordPress (v2.6)](#exportar-para-wordpress-v26)
6. [Editor pós-clone (v2.7)](#editor-pós-clone-v27)
7. [Modos de JavaScript](#modos-de-javascript)
8. [Limpeza da captura e Otimizar saída](#limpeza-da-captura-e-otimizar-saída)
9. [Mini-site (até 10 páginas)](#mini-site-até-10-páginas)
10. [Capturar esta aba (bookmarklet ou extensão)](#capturar-esta-aba-bookmarklet-ou-extensão)
11. [Arquitetura](#arquitetura)
12. [Segurança e exposição em rede](#segurança-e-exposição-em-rede)
13. [API local](#api-local)
14. [Validador automático do clone (v2.5)](#validador-automático-do-clone-v25)
15. [Testes e CI](#testes-e-ci)
16. [Limites honestos, QA e solução de problemas](#limites-honestos-qa-e-solução-de-problemas)
17. [Licença](#licença)

---

## Início rápido

### Windows — dois cliques

**Pré-requisito:** [Python 3.9+](https://www.python.org/downloads/) com **“Add python.exe to PATH”** marcado na instalação.

1. Extraia toda a pasta do projeto (não rode de dentro do `.zip`).
2. Dê dois cliques em **`iniciar.bat`**.
3. Na primeira execução ele cria `.venv`, instala as dependências e o Chromium; em seguida **abre o navegador automaticamente** em `http://localhost:8000`.
4. Para parar: `Ctrl+C` na janela ou feche-a. Outra porta: `set PORT=8080 && iniciar.bat`.

### Linux / macOS

```bash
cd clonador-de-paginas
chmod +x start.sh
./start.sh
# Abra http://localhost:8000
# Se faltarem bibliotecas de sistema do Chromium no Linux:
#   sudo .venv/bin/python -m playwright install-deps chromium
```

### Manual (qualquer sistema)

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate   |   Linux/macOS: source .venv/bin/activate
python -m pip install -r requirements.txt
python -m playwright install chromium
python -m uvicorn app:app --host 127.0.0.1 --port 8000
```

---

## Distribuir como .exe sem Python (v2.4)

Quer mandar o Clonador para outras pessoas **sem elas precisarem instalar Python, pip ou Chromium**? O projeto inclui um empacotador completo baseado em **PyInstaller**:

1. Num **PC Windows** com Python 3.9+ instalado (Python é necessário **só para gerar** o pacote, uma única vez), extraia a pasta do projeto e dê dois cliques em **`gerar_exe.bat`**.
2. Escolha o formato (ou apenas pressione `Enter` para o padrão):

| Modo | O que gera em `dist\` | Para quem recebe |
|---|---|---|
| **1 · Completo (padrão)** | `DevFeraBoy-win64\` + **`DevFeraBoy-win64.zip`** pronto para enviar | **Zero instalação e zero download:** Python, driver Node do Playwright, Chromium + headless shell + ffmpeg, fontes e extensão já vão embutidos. Basta extrair o `.zip` e clicar em **`DevFeraBoy.exe`**. |
| **2 · Leve** | Um único **`DevFeraBoy.exe`** | Arquivo menor para baixar; na **1ª abertura** ele baixa o Chromium (~160 MB) sozinho para a pasta de dados (precisa de internet só nessa 1ª vez). |

Também dá para rodar pelo terminal: `.venv\Scripts\python.exe build_exe.py --mode full` (ou `--mode lite`).

### O que o `.exe` faz sozinho

- **Abre o navegador automaticamente** assim que o servidor local responde em `http://127.0.0.1:8000`.
- **Não duplica servidor:** se já houver um DevFeraBoy aberto, só abre uma nova aba nele.
- **Porta ocupada por outro programa:** escolhe automaticamente a próxima porta livre (8001+). Você também pode definir `set PORT=8080` antes de abrir.
- **Pasta de dados portátil:** grava clones e token em **`DevFeraBoy_Data\jobs`** ao lado do `.exe`; se estiver numa pasta protegida (ex.: `C:\Arquivos de Programas`), usa `%LOCALAPPDATA%\DevFeraBoy\jobs`. Recursos internos (`static/`, `extension/`, `LICENSE`) são lidos de dentro do pacote via `paths.py`.
- **Ícone oficial DevFeraBoy** (`build/devferaboy.ico`, multi-resolução 16–256px) e **`LEIA-ME.txt`** gerado dentro do pacote para orientar quem recebe.

### Limites honestos da distribuição

- **Build por sistema:** o PyInstaller não faz *cross-compile*. Para gerar o `.exe` do Windows, rode `gerar_exe.bat` no Windows (em Linux/macOS ele gera o binário daquele sistema).
- **Por que pasta no modo Completo e não um `.exe` único gigante?** Um `onefile` com ~400 MB de Chromium teria que extrair tudo no `%TEMP%` **toda vez** que abrisse (vários segundos de espera e mais alertas de antivírus). Na pasta `DevFeraBoy-win64` ele abre em ~1s.
- **UPX desligado de propósito:** compressão UPX de executáveis costuma disparar falso-positivo em antivírus (Kaspersky, Windows Defender etc.).
- **Windows SmartScreen:** executáveis novos sem certificado digital de código (que custa centenas de dólares/ano) podem mostrar *"O Windows protegeu o computador"*. Quem confia na origem clica em **Mais informações → Executar mesmo assim**. Para distribuição comercial ampla, assine o `DevFeraBoy.exe` com um certificado *Authenticode*.
- **Não apague `_internal`:** no modo Completo, o `DevFeraBoy.exe` precisa da pasta `_internal` ao lado dele (por isso envie o `.zip` inteiro, não só o `.exe`).

---

## Interface e experiência (v2.2)

Interface **DevFeraBoy · Clonador de Páginas**, em HTML5 + CSS3 + Vanilla JS puro, sem nenhuma fonte, script ou CDN externo:

- **Escala ampliada e fluida:** coluna editorial de **920px** no desktop (**1060px** em ultrawide ≥1900px), menu fixo de 78px com container de até 1160px e painel de prévia expandido até **1280px / 1560px** com iframe de 680px. Títulos de até `4.15rem`, textos de `14.5–18px`, input e botão principal de 56px — tudo dimensionado com `clamp()` (sem `zoom` global, preservando nitidez e mobile 375/390px).
- **Botões refinados e microinterações em todos os controles:** gradiente rubi com brilho interno e sombra ambiente em camadas, **varredura de brilho diagonal (*sheen*)** no hover, elevação `translateY(-2px..-6px)`, setas/ícones com mola (*spring*), círculos de seleção animados nos cartões de opção, switches inteiros clicáveis e **holofote radial que acompanha o mouse** nos cards de recursos, captura, switches e informações. Todos os efeitos de hover ficam sob `@media (hover: hover) and (pointer: fine)` (não "grudam" no toque) e são desativados em `prefers-reduced-motion`.
- **Modo claro / escuro:** botão no cabeçalho (`Escuro` / `Claro`), respeita `prefers-color-scheme` na primeira visita e salva a escolha no navegador. O tema é aplicado **antes da primeira pintura** por um script síncrono no `<head>` — **zero flash branco/preto (FOUC)**.
- **Menu fixo no topo:** cabeçalho *sticky* com avatar DevFeraBoy, vidro (*backdrop-blur*), sombra ao rolar e links com **scrollspy** (`Clonar`, `Recursos`, `Capturar aba`, `Histórico`) que destacam a seção atual.
- **Botão de voltar ao topo:** flutuante no canto inferior direito, surge após 420px de rolagem com transição suave e respeita `prefers-reduced-motion`.
- **Controles fiéis ao layout:** cartões selecionáveis para formato e JavaScript, switches estilo iOS (`Limpeza da captura`, `Otimizar saída`), pílulas de páginas (`1`, `3`, `5`, `10`), atalhos de teste e seção recolhível **Mais opções de captura** (motor Chromium/HTTP, lazy-scroll, cartões de embed, PNG/PDF, mídia, restrição de caminho).
- **Painel de resultado integrado:** selo de status, barra de progresso, terminal de atividade recolhível, métricas (`Páginas`, `Arquivos`, `Pacote ZIP`, `Tempo`, `CSS podado`), botões de download primário + alternativo, PDF, visualizador de HTML e **prévia ao vivo** com abas `Prévia do clone`, `Captura original`, `Página inteira` e `Arquivos`, além de viewports `Desktop / 768px / 390px / Ajustar`. Em telas largas (≥1120px) o painel se expande suavemente até 1040px sem quebrar a coluna editorial.
- **Histórico de clones funcional:** guarda até 8 registros locais (URL, data, tamanho, páginas e opções). Enquanto o job existe no servidor (até 3h) oferece `Prévia` e `Baixar` no formato original; quando expira, **“Clonar de novo”** restaura todas as opções e refaz a captura em um clique.
- **Console limpo e acessível:** favicon local, `localStorage`/`clipboard` protegidos contra `SecurityError` em iframes *sandboxed*, foco visível em todos os controles e fechamento de modais com `Esc`.

---

## Formatos de saída

### 1. ZIP estruturado

```text
index.html                  # página inicial
paginas/                    # páginas internas (quando mini-site > 1)
  docs-Web-HTML-4c1b79.html # referenciam ../assets/ e ../index.html
assets/
  css/  img/  fonts/  js/ (conforme modo JS)  media/ (opcional)
referencia-fullpage.jpg     # captura integral JPEG até 16.000px (opcional; o PDF de referência fica fora do ZIP e é baixável na interface)
validacao.json              # relatório do validador automático (nota, problemas, visual)
README.md                   # metadados da captura, páginas e instruções de uso
LICENSE                     # MIT da ferramenta + aviso sobre conteúdos de terceiros
```

### 2. Arquivo único (`.html`)

Gerado pelo módulo `singlefile.py` sob demanda (`GET /api/jobs/{id}/single`):

- Converte `<link rel="stylesheet">` locais em `<style>`, resolvendo cada `url(...)` **em relação ao diretório do `.css` original** antes de embutir em `data:` URI (fontes, imagens de fundo, SVGs).
- Resolve `@import` locais em até 4 níveis (preservando media conditions).
- Embute `src`, `poster`, `srcset`, `style="url(...)"`, `<style>`, ícones e `<script src>` locais em `data:` URIs / inline (escapando `</script` e removendo `sourceMappingURL` órfãos).
- Remove `<link rel="preload|modulepreload|prefetch">` locais para não gerar erros 404 de recursos que agora já estão embutidos.
- Em clones multi-página, links `<a>` para outras páginas do pacote voltam a apontar para a **URL pública original** com `rel="noopener noreferrer"`, pois o `.html` único viaja sozinho.

**QA de fidelidade:** no Bootstrap, o `.html` único aberto via `file://` teve diff médio de pixels **`[0.0, 0.0, 0.0]`** contra a versão multi-arquivo, sem nenhuma requisição residual a `assets/`.

---


## Exportar para WordPress (v2.6)

No resultado do clone, o botão **Exportar para WordPress** baixa
`<slug>-wordpress.zip` (API: `GET /api/jobs/{id}/wordpress`, com a mesma
chave/cookie dos outros downloads). Dentro vão `README-WORDPRESS.md`,
`validacao.json` (quando disponível) e duas rotas — escolha uma:

1. **Subpasta na hospedagem** (`1-subpasta-hospedagem/landing/`): envie o
   conteúdo para `public_html/landing/` mantendo `index.html`, `assets/` e
   `paginas/`; a página abre em `seusite.com/landing/`, separada do
   WordPress, no mesmo domínio. É a rota mais simples e a que menos quebra.
2. **Template para tema filho existente** (`2-tema-filho/`): copie
   `template-cloneagent-<slug>.php` (e templates das páginas internas) +
   a pasta `cloneagent-<slug>/` para a raiz do tema filho, crie as páginas
   com os slugs indicados no `README-WORDPRESS.md` e selecione o template.
   Os assets são reescritos para `get_stylesheet_directory_uri()`, os links
   internos para `home_url('/slug/')`, e o template não usa header/footer
   do tema (só `wp_head()`/`wp_footer()`). **Não** é um tema filho instalável
   sozinho: precisa de um tema filho já ativo.

Limites honestos: o clone é front-end estático e **não** vira página editável
no Gutenberg/Elementor; formulários, login, checkout e backend precisam de
plugin/serviço. No WordPress.com, FTP/template podem não existir conforme o
plano. Por segurança, sequências PHP vindas da página clonada são
neutralizadas no template (conteúdo clonado não vira código executável) e
arquivos com extensão executável (.php, .htaccess etc.) são renomeados com
`.txt`. Use apenas página própria ou com permissão.

---

## Editor pós-clone (v2.7)

No resultado do clone, **Editar textos e links do clone** personaliza o clone
antes de baixar ou exportar: troque nome da empresa, telefone/WhatsApp,
preços e links de redes sociais. Aplica nas páginas do clone (textos,
`alt`/`title`, meta description, atributos de link, `srcset` e `url()` de
CSS) e reempacota o ZIP, com relatório de quantas trocas aconteceram em cada
par. Textos dentro de `<script>` não são alterados, e pares não encontrados
viram aviso. Depois de aplicar, a prévia ao vivo atualiza na hora — então
baixe o ZIP ou exporte para WordPress já personalizado.

---

## Fila de URLs e retry do que falhou (v2.8)

- **Fila de URLs:** em **Fila de URLs** (abaixo do campo de URL), cole até 10
  URLs, uma por linha. Ao clicar em Clonar, elas são clonadas **uma de cada
  vez, na ordem**, com as opções do formulário; a lista mostra o estado de
  cada uma (na fila / clonando / concluído / erro) e cada clone vira um ZIP
  separado no histórico. Cancelar para a fila no item atual. Deixe a fila
  vazia para clonar só a URL principal.
- **Tentar de novo só o que falhou:** a partir desta versão cada recurso que
  não baixou é registrado de forma estruturada (`stats.failed_assets`).
  Se o clone terminou com falhas, o resultado mostra o botão
  **Tentar de novo só o que falhou (N)**, que baixa novamente apenas esses
  recursos, reescreve as referências nos HTML/CSS, reempacota o ZIP e
  atualiza as estatísticas — sem recapturar a página. Clones feitos antes
  da v2.8 não guardam essa lista; nesses casos recapture a página.
  API: `POST /api/jobs/{id}/retry-failed`.

---

## Modos de JavaScript

| Modo na UI | Valor | Comportamento |
|---|---|---|
| **Só interações locais** *(padrão)* | `safe` | Mantém scripts clássicos de UI (menus, abas, toggles, temas), remove trackers/anúncios (GA/GTM, Meta Pixel, Hotjar, Clarity, Sentry, Segment, **Fathom**, **Carbon Ads**, Plausible, PostHog etc.) e bundles de hidratação SPA (`_next`, Vite, Nuxt, Webpack runtime). Remove `<script type="speculationrules">`. Injeta CSP com `connect-src 'none'`, `frame-src 'none'`, `form-action 'none'`. |
| **Completo** | `full` | Mantém todos os scripts originais locais e de terceiros. Útil quando o comportamento depende do JS original, mas frameworks podem tentar reconectar ou re-hidratar o DOM. |
| **Sem JavaScript** | `none` | Remove todos os `<script>` e atributos `integrity`. O mais leve e previsível, porém sem interações JS. |

**Isolamento da prévia:** nos modos com scripts, o iframe usa `sandbox="allow-scripts"` (origem opaca, sem aviso do Chromium) reforçado por **`Content-Security-Policy: sandbox` no header HTTP** das páginas servidas em `/site/`. Mesmo que um script clonado remova o atributo `sandbox` do iframe e recarregue, o navegador continua bloqueando acesso à origem pai, popups e navegação de topo. Os assets estáticos de `/site/` enviam `Access-Control-Allow-Origin: *` para que `@font-face` e recursos locais carreguem normalmente a partir da origem opaca.

---

## Limpeza da captura e Otimizar saída

- **Limpeza da captura** (`sanitize_dom`): remove muros de cookies/LGPD (OneTrust, Didomi, Cookiebot, Quantcast, Usercentrics, Osano, Sourcepoint, Funding Choices + heurística visual), destrava `overflow: hidden` do `body`, fecha menus abertos por acidente no auto-scroll, move o mouse para fora da tela e leva animações/transições ao estado final.
- **Otimizar saída** (`optimize_css`):
  1. **CSS:** cruza cobertura CDP do Chromium (1440px + 390px) com **SoupSieve** sobre o DOM completo de todas as páginas — incluindo nós ocultos (`[hidden]`, modais e menus fechados, que o `StyleResolver` ignora). Nunca funde intervalos aninhados de `@layer`; mantém `@media`, `@supports` e `@container` **integralmente** (o CDP não reavalia media queries inativas no início do tracking), além de `:hover`, `:focus*`, pseudo-elementos, `[aria-*]`, `[data-*theme/state]`, `@keyframes` e `@font-face`. Em caso de erro de parse ou corte suspeito (>92%), preserva o CSS original.
  2. **HTML:** remove apenas marcadores inertes de hidratação (`data-reactroot`, `data-reactid`, `data-react-checksum`, `data-n-head`, `data-server-rendered`, `data-hk`) — **nunca** toca em `data-v-*` (CSS escopado do Vue), `data-bs-*` (Bootstrap) ou `data-theme`.

---

## Mini-site (até 10 páginas)

- Botões de `1`, `3`, `5` ou `10` páginas (a API aceita `1..15`).
- Prioriza links de `<header>`, `<nav>` e `[role="navigation"]` antes do restante do corpo (*nav-first*).
- Remove parâmetros de tracking (`utm_*`, `fbclid`, `gclid`), ignora downloads (`.pdf`, `.zip`, imagens) e rotas de ação (`logout`, `add-to-cart`, `checkout`, `wp-login`, `replytocom`).
- Opção **seguir apenas links dentro do caminho inicial** (ex.: `/docs/`).
- Reutiliza a mesma sessão do Chromium e o cache de assets entre páginas; links internos viram caminhos relativos locais (`paginas/...`, `../index.html`).

---

## Capturar esta aba (bookmarklet ou extensão)

Para páginas com **login, CAPTCHA, Cloudflare ou anti-bot**, quem renderiza é o seu navegador, já autenticado.

### Opção A — Bookmarklet (sem instalar nada)

1. Arraste o botão vermelho **“Capturar esta aba”** para a barra de favoritos (ou clique em **Copiar o código** e cole como URL de um novo favorito).
2. Na página desejada, clique no favorito: ele copia um JSON com `url`, `title`, `documentElement.outerHTML` renderizado e até 140 recursos vistos via Performance API (com fallback visual em `<textarea>` se o clipboard for bloqueado).
3. Volte ao clonador → **“Já capturei — colar o HTML”** → cole (`Ctrl+V`). A URL é preenchida automaticamente; ao clicar em **Montar clone**, a UI envia a captura a `/api/import` usando as opções escolhidas no formulário.

### Opção B — Extensão MV3 (1 clique + abertura automática)

1. Em **Capturar esta aba → Baixar extensão (.zip)**, extraia a pasta.
2. Abra `chrome://extensions` (ou `edge://extensions`), ative **Modo do desenvolvedor** → **Carregar sem compactação**.
3. Em **Ver token da extensão**, copie o token local e cole no popup da extensão com o servidor `http://localhost:8000`.
4. Clique em **Capturar e clonar esta aba**: o resultado abre automaticamente em `/?job=<id>`.

> **Privacidade:** tanto o bookmarklet quanto a extensão enviam dados **somente** ao seu CloneAgent local. Não há telemetria nem servidores intermediários.

---

## Arquitetura

```text
┌──────────────────────────────────┐    ┌─────────────────────────────────────┐
│ static/index.html (DevFeraBoy)   │    │ Bookmarklet (favoritos)             │
│ claro/escuro · menu fixo · Studio│    │ Extensão MV3 (extension/)           │
└────────────────┬─────────────────┘    └──────────────────┬──────────────────┘
                 │ POST /api/clone                         │ POST /api/import
                 ▼                                         ▼ (X-CloneAgent-Token)
┌──────────────────────────────────────────────────────────────────────────────┐
│ app.py — FastAPI · rate-limit · CORS restrito · CSP sandbox · persistência   │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│ cloner.py (orquestrador)                                                     │
│  ├─ capture.py     Chromium sync em thread · 1..N páginas · CDP usage        │
│  │                 higiene DOM · captura integral JPEG · PDF · cache respostas       │
│  ├─ assets.py      downloads paralelos · semáforo por host · retry           │
│  │                 IP pinning (security.py) · rewrite @import / url()        │
│  ├─ cssopt.py      poda híbrida CDP + SoupSieve (DOM oculto incluído)        │
│  ├─ htmlproc.py    caminhos por profundidade · CSP safe · placeholders       │
│  │                 remoção de trackers · links internos multi-página         │
│  ├─ singlefile.py  embute CSS/fontes/imagens/srcset/JS em 1 arquivo .html    │
│  └─ validator.py   validação offline pós-clone (estática + Chromium + visual)│
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    ▼
             clone.zip (index.html · paginas/ · assets/ · validacao.json · captura JPEG · README · LICENSE)
             ou <slug>-unico.html (tudo embutido em data: URIs)
```

---

## Segurança e exposição em rede

- **SSRF & DNS rebinding:** `security.py` resolve o DNS sem cache, rejeita hosts que resolvam para IPs privados/loopback/link-local/reservados e conecta ao **IP validado** preservando `Host` + `sni_hostname`. Cada redirect passa pela mesma validação; portas privilegiadas não padrão são rejeitadas. Sub-recursos e redirects do Chromium também passam pela checagem de DNS.
- **TLS verificado por padrão:** certificados são validados no modo HTTP, nos assets e no Chromium. Só para staging próprio com certificado autoassinado/expirado, defina `CLONEAGENT_INSECURE_TLS=1` antes de iniciar (opt-in explícito). Variáveis `HTTP(S)_PROXY`/`NO_PROXY` do ambiente são ignoradas nas conexões pinadas, para não desviar nem quebrar o anti-SSRF.
- **CORS mínimo:** `/api/import` exige `X-CloneAgent-Token` (em `jobs/.import_token`, `0600`). `/api/config` recusa `Sec-Fetch-Site: cross-site` e `Origin` diferente do host. `/site/` permite `GET` de qualquer origem apenas para assets estáticos já públicos do job (necessário para fontes em iframe opaco).
- **Rate limit:** clientes não-loopback têm limite de 12 inícios a cada 10 minutos e no máximo **3 jobs simultâneos**.
- **Expor na LAN ou na internet:**
  ```bash
  # Linux/macOS
  HOST=0.0.0.0 CLONEAGENT_API_KEY="sua-chave-forte" ./start.sh
  ```
  ```bat
  :: Windows (cmd)
  set HOST=0.0.0.0
  set CLONEAGENT_API_KEY=sua-chave-forte && iniciar.bat
  iniciar.bat
  ```
  Acesse `http://SEU-IP:8000/?key=sua-chave-forte` (a chave vira cookie HttpOnly para downloads/prévia funcionarem). Para uso público multiusuário, coloque atrás de reverse proxy com HTTPS (Caddy/Nginx).

---

## API local

| Método | Rota | Descrição |
|---|---|---|
| `POST` | `/api/clone` | Inicia clonagem por URL. Campos: `url`, `render_js`, `scroll_lazy`, `js_mode` (`none`/`safe`/`full`), `include_media`, `sanitize_dom`, `optimize_css`, `iframe_placeholders`, `save_reference`, `validate_clone`, `max_pages` (1–15), `same_path_only`, `output_format` (`zip`/`single`). |
| `POST` | `/api/import` | Recebe DOM do bookmarklet/extensão (`X-CloneAgent-Token`). |
| `GET` | `/api/jobs/{id}` | Status, fase, progresso, contadores, logs e `result`. |
| `DELETE` | `/api/jobs/{id}` | Cancelamento cooperativo. |
| `GET` | `/api/jobs/{id}/download` | Baixa `<slug>-clone.zip`. |
| `GET` | `/api/jobs/{id}/single?file=index.html` | Gera e baixa `<slug>-unico.html` com todos os recursos locais embutidos. |
| `GET` | `/api/jobs/{id}/files` · `/html?file=` | Lista arquivos do `.zip` / retorna HTML reescrito como texto. |
| `GET` | `/api/jobs/{id}/wordpress` | Baixa `<slug>-wordpress.zip` (subpasta p/ hospedagem + template de tema filho). |
| `GET` | `/api/jobs/{id}/validation` | Relatório do validador automático (mesmo conteúdo de `validacao.json` e de `result.validation`). |
| `POST` | `/api/jobs/{id}/edit` | Editor pós-clone: troca textos/links no clone e reempacota o ZIP. Campos: `text_replacements`, `link_replacements` (pares `from`/`to`). |
| `GET` | `/api/jobs/{id}/site/{path}` | Serve o clone estático (`nosniff`, CORS `*`, CSP `sandbox` em HTML). |
| `GET` | `/api/jobs/{id}/thumbnail` · `/fullpage` · `/pdf` | Artefatos visuais de referência. |
| `GET` | `/api/config` · `/extension.zip` · `/healthz` | Configuração/token mesma origem, pacote da extensão e health check. |

---

## Validador automático do clone (v2.5)

Ao terminar cada clonagem (opção **Validar clone automaticamente**, ligada por padrão em *Mais opções de captura*), o CloneAgent confere o resultado **offline** antes de empacotar. O relatório aparece no painel de resultado, fica em `result.validation` na API, em `GET /api/jobs/{id}/validation` e dentro do ZIP como **`validacao.json`**. Se o validador falhar, o clone é entregue mesmo assim com relatório parcial — ele nunca derruba um clone pronto.

O que é verificado:

1. **Referências (estático):** HTML/CSS/SVG são varridos atrás de `src`, `href`, `srcset`, `poster`, `url()`, `@import`, `og:image`, sprites SVG etc. Referência local sem arquivo no pacote, link interno de mini-site quebrado e recurso externo residual viram problemas acionáveis (arquivo + referência + detalhe). Links externos de navegação (`<a href>`) não contam como recurso.
2. **Navegador offline:** o clone é aberto via `file://` no Chromium (desktop, mobile e páginas internas, com timeout) com **rede externa bloqueada**. Erros de console, `pageerror`, falhas locais e tentativas de requisição externa são coletados. No formato arquivo único, o `.html` gerado também é aberto e conferido.
3. **Visual desktop/mobile:** quando há captura original comparável (motor Chromium), screenshots do original e do clone são comparados pixel a pixel em grade reduzida. Sem base comparável (modo HTTP rápido, importação sem screenshot do mesmo tamanho, dimensões diferentes), o relatório registra **“sem base comparável”** em vez de inventar um diff.

### Como interpretar a nota

Nota de **0 a 100**, começando em 100 com descontos transparentes (detalhados em `descontos`/`formula` no `validacao.json`):

- referência local quebrada: **-8** cada (teto -40); link interno quebrado: **-4** cada (teto -20);
- recurso externo residual único: **-3** cada (teto -15);
- erro de console/página único: **-4** cada (teto -16); aviso de console: **-1** cada (teto -5);
- asset que falhou no download: **-2** cada (teto -10);
- diferença visual: **-(100 - similaridade média) x 0,30** (teto -15), só com captura comparável;
- sem verificação completa no navegador, a nota máxima é **89**.

Status: **90–100 aprovado** · **70–89 atenção** · **abaixo de 70 reprovado**. A nota mede integridade offline do pacote, não garante login/CAPTCHA/anti-bot nem funcionamento de APIs privadas — nesses casos continue usando **Capturar esta aba**. URLs no relatório vão sem query/fragmento para não expor tokens.

## Testes e CI

A suíte fica em `tests/` e usa **`unittest` da biblioteca padrão** (sem dependência extra de runtime; `requirements-dev.txt` só documenta a separação). Ela cobre a exportação WordPress (estrutura do ZIP, template, neutralização de PHP, endpoint/autorização), o validador, regressões da v2.4.2 (`@import` cíclico/comentado, `<base href>`, charset Latin-1, arquivo único, nomes reservados do Windows, URL/porta inválida) e a API local. Os testes de integração com Chromium são separados e ligados por variável de ambiente.

Windows (na pasta `clone-agent`, com a `.venv` do `iniciar.bat` ou Python no PATH):

```bat
python -m pip install -r requirements.txt
python -m unittest discover -s tests -v
set CLONEAGENT_RUN_BROWSER_TESTS=1
python -m playwright install chromium
python -m unittest tests.test_integration_browser -v
```

Linux/macOS:

```bash
python -m pip install -r requirements.txt
python -m unittest discover -s tests -v
CLONEAGENT_RUN_BROWSER_TESTS=1 python -m unittest tests.test_integration_browser -v
```

O workflow `.github/workflows/tests.yml` roda a suíte completa (incluindo integração com Chromium) em **Windows e Linux**, Python **3.11 e 3.12**, a cada push/pull request.

---

## Limites honestos, QA e solução de problemas

### Limites operacionais

- Até **25 MB** por asset, **220 MB** totais de assets e **2.000** assets por job; HTML importado até **25 MB**.
- Captura integral em **JPEG** limitada a **16.000 px** de altura (o PDF de referência não entra no ZIP, para o pacote não ficar gigante); jobs expiram após **3 horas** (sweeper a cada 15 min).
- O clone é **front-end estático**: login real, carrinho, busca com banco de dados e APIs privadas não são copiados.

### Performance e Web Vitals (v2.2.1)

- **Imagens otimizadas:** avatar em **WebP 144×144** (6,6 kB, cobre DPR até 3x sem upscaling, antes JPEG de 15,2 kB) e favicon em **PNG 48×48 quantizado** (1,8 kB, antes 9,0 kB) — **-65%** nos assets de imagem (`24,2 kB → 8,4 kB`), com `<link rel="preload" fetchpriority="high">` e `width`/`height` explícitos.
- **Gzip seletivo no servidor:** comprime apenas respostas textuais ≥1 kB (HTML/CSS/JS/JSON/SVG) — o HTML da UI cai de **103,4 kB para 26,2 kB (-74,6%)** no fio. Binários já comprimidos (`.zip`, `.pdf`, `.webp`, `.png`, `.woff2`, mídia) nunca são recomprimidos.
- **Cache sensato:** `/static/*` recebe `Cache-Control: public, max-age=86400`; o HTML `/` continua `no-store` para refletir atualizações imediatamente.
- **Zero CDNs ou polyfills na UI:** todos os assets (incluindo as fontes) são locais em `/static`, sem JS legado; o histórico só é renderizado após o primeiro frame (`requestAnimationFrame`) e checa jobs vivos em **1 única requisição em lote** (`GET /api/jobs/alive`), sem gerar 404s no console para clones expirados.
- **Clones sem FOIT:** `ensure_font_display_swap()` (`cssopt.py`) injeta `font-display: swap` em qualquer `@font-face` sem `font-display` — tanto em folhas `.css` externas (`assets.py`) quanto em `<style>` inline (`htmlproc.py`), com ou sem otimizador de CSS. Respeita comentários/strings e nunca sobrescreve `font-display` explícito do autor (`optional`, `block`, `fallback`).

### Tipografia limpa & premium (v2.3)

- **Três famílias variáveis locais (SIL Open Font License 1.1)** em `static/fonts/` (licenças completas em `static/fonts/OFL-LICENSES.txt`), subsetadas com `fontTools` para latino/português, pontuação tipográfica e setas:
  - **Plus Jakarta Sans** (`--font-display`, 26 kB): títulos, marca, cards, números de estatísticas e CTA principal — pesos `700`/`800` com tracking refinado (`-0.03em` no hero).
  - **Inter** (`--font-sans`, 46 kB): textos, descrições, menu, labels e botões secundários — hierarquia mais leve (`400` no corpo, `450` em checkboxes, `500`/`600` na navegação e controles, em vez de `800` em tudo) e entrelinha `1.6`–`1.72` com `text-wrap: pretty`/`balance`.
  - **JetBrains Mono** (`--font-mono`, 39 kB): campo de URL, chips de exemplo, logs, listas de arquivos e código.
- **Zero CLS na troca de fonte:** fallbacks locais (`Segoe UI`/`Arial`/`Liberation Sans`, `Consolas`, `Menlo`) calibrados com `size-adjust`, `ascent-override`, `descent-override` e `line-gap-override` medidos no Chromium. Preload de Jakarta + Inter com `crossorigin`; JetBrains Mono carrega sob demanda sem competir com o LCP.

### Novidades v2.8.0

Fila de URLs (até 10, uma por vez, com estado por item) e botão
"Tentar de novo só o que falhou": baixa novamente apenas os recursos
registrados em `stats.failed_assets`, reescreve as referências e
reempacota o ZIP, sem recapturar a página. Esta versão também traz a nova
logo DevFeraBoy inteira e transparente no cabeçalho (opção “Nova inteira”,
sem caixa quadrada/circular), com “DevFeraBoy” e “Clonador de Páginas” ao
lado, além da nova logo no favicon, na extensão e no ícone do executável.
Detalhes em `CORRECOES.md`.

### Novidades v2.7.0

Editor rápido pós-clone: trocar textos e links (nome da empresa, telefone,
preços, redes sociais) no clone já capturado, com reempacotamento do ZIP e
relatório por troca. Detalhes em `CORRECOES.md`.

### Novidades v2.6.0

Exportação para WordPress no resultado do clone: ZIP com subpasta pronta para
`public_html/landing/` e template para tema filho existente (assets via
`get_stylesheet_directory_uri()`, links internos via `home_url()`), com
neutralização de PHP vindo do conteúdo clonado. Detalhes em `CORRECOES.md`.

### Novidades v2.5.0

Validador automático pós-clone (nota, problemas acionáveis, `validacao.json`, comparação visual desktop/mobile) e suíte de testes em `tests/` com CI no Windows/Linux. Detalhes em `CORRECOES.md`.

### Correções v2.4.2

Veja `CORRECOES.md` para a lista de bugs corrigidos nesta revisão (deadlock de `@import` cíclico, `<base href>`, tema escuro que não persistia, downloads com chave de API, `@import` comentado gerando 404, nomes reservados do Windows, entre outros) e os testes executados.

### QA validado (v2.4.1)

- **Checkouts Nuxt 2 + Cloudflare Image Resizing (caso real Kiwify, `pay.kiwify.com.br`):**
  - **`srcset` conforme o padrão HTML/WHATWG:** vírgulas sem espaço dentro de URLs (ex.: `/cdn-cgi/image/fit=scale-down,width=2000/...`) não quebram mais a URL em candidatos fantasmas 404; candidatos de `srcset` que falham nunca ficam remotos competindo com o `src` local em telas Retina (6/6 casos de borda em teste unitário).
  - **Modo `safe` sem tela 404 do Nuxt:** detecta apps Nuxt 2 mesmo com `publicPath` em CDN própria (chunks `<id>-<hash>.js` + `window.__NUXT__`) e remove o bootstrap que, fora da rota original, apagava o DOM renderizando *"This page could not be found / Nuxt"*.
  - **Trackers e gateways online:** cobre Pinterest Tag (`s.pinimg.com/ct/`, `pintrk(`), Datadog (`datadoghq[.-]`, `DD_RUM`, inclusive blocos inline >8 kB), Cloudflare Insights/challenge e, no modo `safe`, SDKs externos de reCAPTCHA/Apple Pay/pagamento que não funcionam offline.
  - **Resultado E2E no link reportado:** `failed: 0`, `warnings: []`, 3/3 imagens principais servidas localmente em DPR=2, checkout visível e fiel à captura original na prévia HTTP e via `file://` em ~1,4–2,7s.
- **Empacotamento standalone (PyInstaller 6.22):** builds `full` (`onedir` com Chromium embutido) e `lite` (`onefile`) compilados e executados de verdade — `/healthz` `2.4.0`, UI + fontes `.woff2` + `/extension.zip` servidas de dentro do binário congelado, clone E2E real de `https://example.com` com Chromium interno gerando `clone.zip` (`index.html`, `README.md`, `LICENSE`, PNG full-page e PDF) em `DevFeraBoy_Data/jobs/`, e 2ª instância detectando o servidor ativo sem duplicar processo (`rc=0`).
- **Regressão completa no código-fonte:** mantidos 100% dos testes abaixo após a extração de `paths.py`.

- **Web Vitals (Chromium limpo, sem extensões, mediana de 5 cargas frias):**
  - *Local sem throttling:* TTFB **3,7 ms** · LCP/FCP **104 ms** · CLS **0,00** · **147,3 kB** na 1ª carga fria (HTML gzipped + avatar WebP + 3 fontes `.woff2`; ~33 kB nas visitas seguintes com cache de 24h) · **0** sub-recursos render-blocking.
  - *Simulação Lighthouse (CPU 4x + 10 Mbps / 40 ms RTT):* TTFB **41,1 ms** · LCP **312 ms** · CLS **0,00**.
  - *3G lento + CPU 4x (1,6 Mbps / 150 ms RTT):* TTFB **151,0 ms** · LCP **416 ms** · CLS **0,00**.
  - *Observação:* traces coletados na aba de uma plataforma de chat misturam scripts de extensões (ex.: MetaMask, Kaspersky) e recursos da aba hospedeira (`.sc-*`, Figtree/Open Sans/Inter Tight); meça o app em janela anônima sem extensões na URL local (`http://127.0.0.1:8000`).
- **Fontes em clones (`font-display: swap`):** E2E com fonte `.woff` real, `<style>` inline + `.css` externo, com `optimize_css` ligado e desligado — `swap` injetado onde faltava, `optional` preservado, regra morta podada, **pixel-diff RGB máximo = 0** em `file://` e console limpo.
- **Temas × larguras:** **10/10 cenários em PASS** — claro e escuro × **375, 390, 768, 1440 e 2560px**, com **0px de overflow horizontal**, **0 erros/warnings de console**, **0 pageerrors** e **0 respostas HTTP ≥400**.
- **Microinterações de hover:** **11/11 elementos verificados com `transform` real ao passar o mouse** via Playwright (botão principal `-3px`, cartões de opção/switch/captura/info `-4px`, pílulas `-3px`, chips/tema `-2px`, features `-6px`, voltar ao topo `-5px` + `scale(1.05)`).
- **Menu fixo & voltar ao topo:** cabeçalho permanece em `top = 0` com sombra; scrollspy marca a seção correta até o rodapé (`historico`); botão flutuante retorna a `scrollY = 0` e se oculta.
- **Anti-FOUC:** tema correto já no `domcontentloaded` (`rgb(245,245,247)` claro / `rgb(12,12,15)` escuro) e nenhum elemento acima da dobra oculto; reveals só abaixo da dobra, todos concluídos após rolagem.
- **Fidelidade visual:** poda de CSS com diff **`0.0 / 255`** em 12 cenários (Bootstrap **-36%** de CSS em ~2,5s); `.html` único × multi-arquivo via `file://` com diff **`[0.0, 0.0, 0.0]`**.
- **Fluxos ponta a ponta:** clone `Arquivo único` + download ZIP contendo `README.md` e `LICENSE`; bookmarklet executado de verdade em `example.com` → colar no modal → importar → histórico → **Clonar de novo**.

### Problemas comuns

- **Janela do `.bat` fecha / Python não encontrado:** reinstale o Python marcando *Add python.exe to PATH* (o `.bat` também detecta `py -3` e ignora o alias vazio da Microsoft Store).
- **Porta 8000 ocupada:** `set PORT=8080 && iniciar.bat` (Windows) ou `PORT=8080 ./start.sh`.
- **Muitos 429 de imagens (ex.: Wikimedia):** o motor limita a 4 conexões por host com *backoff*; reduza o número de páginas ou capture pela aba na sua sessão.
- **Bookmarklet não copiou automaticamente:** aparece uma caixa na própria página com o conteúdo selecionado — basta `Ctrl+C` / `Cmd+C` e colar no clonador.

---

## Licença

Código distribuído sob a **[Licença MIT](../LICENSE)**.

Os sites, textos, imagens, fontes e marcas clonados pertencem aos seus respectivos titulares. Use a ferramenta para estudar, migrar o seu próprio site ou como base de projeto — não para publicar o site de outra pessoa como se fosse seu.
