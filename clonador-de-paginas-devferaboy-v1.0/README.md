<p align="center">
  <img src="assets/devferaboy-logo.png" alt="Logo DevFeraBoy" width="140">
</p>

<h1 align="center">Clonador de Páginas</h1>

<p align="center"><strong>DevFeraBoy &lt; / &gt;</strong></p>

<p align="center">
  Qualquer página. Sua, offline, em segundos.
</p>

<p align="center">
  <img src="docs/social-preview.png" alt="Clonador de Páginas — DevFeraBoy" width="900">
</p>

**Versão 1.0** — interface em Português, English e Español (seletor no topo da página). — cole uma URL, ou capture a aba que você já está vendo, e receba o front-end inteiro pronto para rodar sem internet: HTML, CSS, JavaScript, imagens e fontes, com os links reescritos para arquivos locais.

> **Para usar sem instalar Python:** baixe o pacote da versão mais recente em **Releases** (quando publicado), extraia a pasta completa e abra `DevFeraBoy.exe`. Para rodar pelo código-fonte, veja [Como rodar](#como-rodar).

## O que ele faz

- **Clone offline completo** — baixa HTML, CSS, JS, imagens e fontes e reescreve as referências para funcionar sem rede.
- **Dois formatos de saída** — ZIP estruturado (com `README.md` + `LICENSE`) ou um único `.html` com tudo embutido.
- **Capturar esta aba** — bookmarklet e extensão do navegador para páginas com login ou anti-bot, usando a sua própria sessão.
- **Mini-site** — clona até 10 páginas internas do mesmo domínio, com links entre elas reescritos.
- **Fila de URLs** — até 10 endereços, um clone por vez, cada um com seu ZIP no histórico.
- **Validador automático** — ao terminar, abre o clone offline e confere referências quebradas, recursos externos restantes, erros de console e diferença visual, com nota de 0 a 100 e relatório `validacao.json` dentro do ZIP.
- **Tentar de novo só o que falhou** — rebaixa apenas os recursos que falharam, sem recapturar a página.
- **Editor pós-clone** — troca textos e links do clone (nome, telefone, preços) e reempacota.
- **Exportar para WordPress** — pacote pronto para subpasta na hospedagem ou template de tema filho.
- **Modos de JavaScript** — estático puro, interações locais sem rede, ou completo.
- **Limpeza da captura** — remove banners de cookies, fecha menus abertos e congela animações; otimização de CSS opcional por cobertura do Chromium.

## Como rodar

### Windows — dois cliques

**Pré-requisito:** [Python 3.9+](https://www.python.org/downloads/) com **“Add python.exe to PATH”** marcado na instalação.

1. Baixe o código (**Code → Download ZIP**) e extraia toda a pasta — não rode de dentro do `.zip`.
2. Dê dois cliques em **`iniciar.bat`**.
3. Na primeira execução ele cria o ambiente virtual, instala as dependências e o Chromium, e abre o navegador em `http://localhost:8000`.
4. Para parar, feche a janela ou pressione `Ctrl+C`. Outra porta: `set PORT=8080 && iniciar.bat`.

### Linux / macOS

```bash
cd clonador-de-paginas
chmod +x start.sh
./start.sh
# Abra http://localhost:8000
```

### Gerar o executável para distribuir

Num PC Windows com Python instalado, dê dois cliques em **`gerar_exe.bat`**:

| Modo | O que gera em `dist\` | Para quem recebe |
|---|---|---|
| **1 · Completo (padrão)** | `DevFeraBoy-win64\` + `DevFeraBoy-win64.zip` | Zero instalação: Python, Chromium e fontes já embutidos. Extrair e clicar em `DevFeraBoy.exe`. |
| **2 · Leve** | Um único `DevFeraBoy.exe` | Baixa o Chromium (~160 MB) sozinho na primeira abertura. |

## Limites honestos

- O clone é **front-end estático**: login real, carrinho, busca com banco de dados e APIs privadas não são copiados.
- Nenhum clonador copia 100% sem erro em páginas com login, Cloudflare ou JavaScript pesado — nesses casos, use **Capturar esta aba**.
- Limites por clone: até 2.000 arquivos, 25 MB por arquivo, 220 MB no total.
- Vídeos e mapas incorporados viram cartões com link para o original.

O guia detalhado, com arquitetura, API local, segurança e solução de problemas, está em [`docs/GUIA-COMPLETO.md`](docs/GUIA-COMPLETO.md). O histórico de desenvolvimento está em [`CORRECOES.md`](CORRECOES.md) e o resumo de versões em [`CHANGELOG.md`](CHANGELOG.md).

## Testes

```bash
python -m pip install -r requirements.txt -r requirements-dev.txt
python -m playwright install chromium
python -m unittest discover -s tests -v
```

Os testes também rodam no GitHub Actions (Windows e Linux, Python 3.11 e 3.12), incluindo a integração com Chromium real.

## Segurança e rede local

Por padrão o painel escuta só em `127.0.0.1` e aceita apenas os hosts `localhost`, `127.0.0.1` e `::1` (proteção contra DNS rebinding, que poderia vazar o token da extensão). Para acessar de outro aparelho da sua rede:

```bash
HOST=0.0.0.0 CLONEAGENT_API_KEY="uma-chave-forte" CLONEAGENT_ALLOWED_HOSTS="192.168.0.10,meu-pc.local" ./start.sh
```

- `CLONEAGENT_API_KEY` é **obrigatória** com `HOST` fora do loopback — sem ela o servidor se recusa a iniciar.
- `CLONEAGENT_ALLOWED_HOSTS` lista (separados por vírgula) os hosts/IPs pelos quais você acessa o painel; requisições com outro `Host` recebem 403.

## Licença

Código distribuído sob a **[Licença MIT](LICENSE)**.

Os sites, textos, imagens, fontes e marcas clonados pertencem aos seus respectivos titulares. Use a ferramenta para estudar, migrar o seu próprio site ou como base de projeto — não para publicar o site de outra pessoa como se fosse seu.
