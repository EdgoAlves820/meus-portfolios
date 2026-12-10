"""Exportação do clone para WordPress (subpasta na hospedagem + template de tema filho).

Segurança: o conteúdo clonado é tratado como texto. Nenhuma sequência PHP
vinda da página clonada (``<?php``, ``<?=``, ``<?``, ``?>``) chega executável
ao template gerado — só o PHP que este módulo emite (``get_stylesheet_directory_uri``,
``home_url``, ``wp_head``/``wp_footer``) é código. Arquivos com extensão
executável no servidor (.php, .htaccess etc.) são renomeados com ``.txt``.
"""

from __future__ import annotations

import html as html_lib
import io
import json
import posixpath
import re
import unicodedata
import urllib.parse
import zipfile
from pathlib import Path

from bs4 import BeautifulSoup

from htmlproc import split_srcset

# Extensões/nomes que um servidor poderia executar ou usar como configuração.
_DANGEROUS_SUFFIXES = {
    ".php", ".php3", ".php4", ".php5", ".php7", ".phps", ".phtml", ".phar",
    ".cgi", ".pl", ".asp", ".aspx", ".ashx", ".asmx", ".jsp", ".jspx",
    ".shtml", ".htaccess",
}
_DANGEROUS_NAMES = {".htaccess", ".user.ini", "web.config", "php.ini"}
_WINDOWS_RESERVED = {"CON", "PRN", "AUX", "NUL"} | {f"COM{i}" for i in range(1, 10)} | {
    f"LPT{i}" for i in range(1, 10)
}
# Slugs que o WordPress reserva ou que colidem com rotas/arquivos do tema.
_WP_RESERVED_SLUGS = {
    "wp-admin", "wp-content", "wp-includes", "wp-json", "feed", "comments",
    "author", "category", "tag", "search", "page", "attachment", "embed",
    "index", "home", "front-page", "single", "archive", "header", "footer",
    "functions", "style", "404", "singular", "privacy-policy",
}
_SKIP_ROOT_FILES = {"README.md", "LICENSE", "validacao.json"}
_TEXT_SUFFIXES = {".html", ".htm", ".css", ".js", ".mjs", ".json", ".svg", ".txt", ".xml"}
_URL_ATTRS = ("src", "href", "poster", "data-src", "background", "cite", "longdesc", "data")
_SRCSET_ATTRS = ("srcset", "data-srcset")
_CSS_URL_RE = re.compile(r"url\(\s*(['\"]?)([^'\")]+)\1\s*\)", re.IGNORECASE)
_CSS_IMPORT_RE = re.compile(r"(@import\s+)(['\"])([^'\"]+)\2", re.IGNORECASE)


def safe_slug(value: str, fallback: str = "landing", max_len: int = 48) -> str:
    """Slug seguro para pasta/arquivo/URL: ASCII, minúsculo, só [a-z0-9-]."""
    text = unicodedata.normalize("NFKD", str(value or ""))
    text = text.encode("ascii", "ignore").decode("ascii").lower()
    text = re.sub(r"[^a-z0-9]+", "-", text).strip("-")
    text = text[:max_len].strip("-")
    if not text or text.upper() in _WINDOWS_RESERVED:
        text = fallback
    if text in _WP_RESERVED_SLUGS:
        text = f"{text}-pagina"[:max_len].strip("-")
    return text


def neutralize_php(text: str) -> str:
    """Impede que texto clonado vire código PHP no template gerado."""
    if not text:
        return text
    text = text.replace("<?php", "&lt;?php").replace("<?PHP", "&lt;?PHP")
    text = text.replace("<?=", "&lt;?=")
    text = text.replace("<?", "&lt;?")
    text = text.replace("?>", "?&gt;")
    return text


def _php_single_quoted(value: str) -> str:
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


def _safe_rel_path(rel: str, used: set[str]) -> str:
    """Normaliza um caminho relativo do clone para nome seguro no pacote."""
    parts = []
    for part in rel.split("/"):
        if part in ("", ".", ".."):
            continue
        stem, dot, ext = part.rpartition(".")
        if dot and stem.upper() in _WINDOWS_RESERVED:
            part = "_" + part
        elif not dot and part.upper() in _WINDOWS_RESERVED:
            part = "_" + part
        parts.append(part)
    safe = "/".join(parts) or "arquivo"
    name = parts[-1].lower() if parts else ""
    suffix = Path(name).suffix
    if name in _DANGEROUS_NAMES or suffix in _DANGEROUS_SUFFIXES:
        safe += ".txt"
    if safe in used:
        stem, dot, ext = safe.rpartition(".")
        n = 2
        candidate = f"{stem}-{n}.{ext}" if dot else f"{safe}-{n}"
        while candidate in used:
            n += 1
            candidate = f"{stem}-{n}.{ext}" if dot else f"{safe}-{n}"
        safe = candidate
    used.add(safe)
    return safe


def _collect_files(site_dir: Path) -> dict[str, Path]:
    """Mapa caminho-relativo-posix -> arquivo, sem symlinks nem fugas da pasta."""
    root = site_dir.resolve()
    files: dict[str, Path] = {}
    for path in sorted(site_dir.rglob("*")):
        if path.is_symlink() or not path.is_file():
            continue
        resolved = path.resolve()
        if root not in resolved.parents:
            continue
        rel = path.relative_to(site_dir).as_posix()
        if "/" not in rel and rel in _SKIP_ROOT_FILES:
            continue
        files[rel] = path
    return files


def _discover_pages(site_dir: Path, result: dict, files: dict[str, Path]) -> list[dict]:
    pages = []
    seen = set()
    for page in result.get("pages") or []:
        rel = str(page.get("file") or "").replace("\\", "/").lstrip("/")
        if rel in files and rel not in seen:
            seen.add(rel)
            pages.append({"file": rel, "url": page.get("url") or "", "title": page.get("title") or ""})
    if not pages:
        candidates = [r for r in files if r.lower().endswith((".html", ".htm"))]
        candidates.sort(key=lambda r: (r != "index.html", r))
        for rel in candidates:
            pages.append({"file": rel, "url": "", "title": ""})
    if not pages:
        raise ValueError("Nenhuma página HTML encontrada no clone para exportar.")
    return pages


class _TemplateBuilder:
    def __init__(self, slug: str, asset_dir_name: str, mapping: dict[str, str],
                 page_slugs: dict[str, str]):
        self.slug = slug
        self.asset_dir_name = asset_dir_name
        self.mapping = mapping          # caminho original -> caminho seguro no pacote
        self.page_slugs = page_slugs    # arquivo HTML local -> slug sugerido no WP
        self.placeholders: dict[str, str] = {}
        self._counter = 0

    def _placeholder(self, php_code: str, source: str) -> str:
        while True:
            token = f"__CLONEAGENT_WP_{self._counter}__"
            self._counter += 1
            if token not in source and token not in self.placeholders:
                break
        self.placeholders[token] = php_code
        return token

    def _resolve(self, ref: str, page_rel: str):
        """Classifica uma referência: ('asset'|'page', alvo, query, fragmento) ou None."""
        raw = (ref or "").strip()
        if not raw or raw.startswith(("#", "data:", "blob:", "mailto:", "tel:", "javascript:", "about:")):
            return None
        split = urllib.parse.urlsplit(raw)
        if split.scheme in ("http", "https") or raw.startswith("//"):
            return None
        path = urllib.parse.unquote(split.path or "")
        if not path:
            return None
        if path.startswith("/"):
            target = posixpath.normpath(path.lstrip("/"))
        else:
            base = posixpath.dirname(page_rel)
            target = posixpath.normpath(posixpath.join(base, path)) if base else posixpath.normpath(path)
        if target.startswith("../") or target == "..":
            return None
        if target in self.page_slugs:
            return ("page", target, split.query, split.fragment)
        if target + "/index.html" in self.page_slugs:
            return ("page", target + "/index.html", split.query, split.fragment)
        if not posixpath.splitext(target)[1] and target + ".html" in self.page_slugs:
            return ("page", target + ".html", split.query, split.fragment)
        if target in self.mapping:
            return ("asset", target, split.query, split.fragment)
        return None

    def rewrite_ref(self, ref: str, page_rel: str, source: str) -> str:
        resolved = self._resolve(ref, page_rel)
        if not resolved:
            return ref
        kind, target, query, fragment = resolved
        suffix = (f"?{query}" if query else "") + (f"#{fragment}" if fragment else "")
        if kind == "page":
            php = (
                "<?php echo esc_url( home_url( "
                + _php_single_quoted(f"/{self.page_slugs[target]}/{suffix}")
                + " ) ); ?>"
            )
        else:
            safe = self.mapping[target]
            encoded = "/".join(urllib.parse.quote(seg) for seg in safe.split("/"))
            php = (
                "<?php echo esc_url( get_stylesheet_directory_uri() . "
                + _php_single_quoted(f"/{self.asset_dir_name}/{encoded}{suffix}")
                + " ); ?>"
            )
        return self._placeholder(php, source)

    def rewrite_css(self, css: str, page_rel: str, source: str) -> str:
        def url_repl(m: re.Match) -> str:
            new = self.rewrite_ref(m.group(2).strip(), page_rel, source)
            return f"url({m.group(1)}{new}{m.group(1)})"

        def import_repl(m: re.Match) -> str:
            new = self.rewrite_ref(m.group(3).strip(), page_rel, source)
            return f"{m.group(1)}{m.group(2)}{new}{m.group(2)}"

        css = _CSS_IMPORT_RE.sub(import_repl, css)
        css = _CSS_URL_RE.sub(url_repl, css)
        return css

    def build(self, page: dict, site_dir: Path, template_name: str) -> str:
        page_rel = page["file"]
        source = (site_dir / page_rel).read_text("utf-8", errors="replace")
        soup = BeautifulSoup(source, "lxml")

        # <base> quebraria os caminhos do template; a CSP injetada pelo modo
        # JS seguro bloquearia wp_head/formulários/plugins no WordPress.
        for base in soup.find_all("base"):
            base.decompose()
        for meta in soup.find_all("meta"):
            if (meta.get("http-equiv") or "").lower() == "content-security-policy":
                content = (meta.get("content") or "").lower()
                if "connect-src 'none'" in content or "form-action 'none'" in content:
                    meta.decompose()

        for tag in soup.find_all(True):
            for attr in _URL_ATTRS:
                value = tag.get(attr)
                if isinstance(value, str) and value.strip():
                    if attr == "data" and tag.name != "object":
                        continue
                    tag[attr] = self.rewrite_ref(value, page_rel, source)
            for attr in _SRCSET_ATTRS:
                value = tag.get(attr)
                if isinstance(value, str) and value.strip():
                    parts = []
                    for url, desc in split_srcset(value):
                        new = self.rewrite_ref(url, page_rel, source)
                        parts.append(f"{new} {desc}".strip())
                    tag[attr] = ", ".join(parts)
            style = tag.get("style")
            if isinstance(style, str) and "url(" in style.lower():
                tag["style"] = self.rewrite_css(style, page_rel, source)
            if tag.name == "meta":
                key = (tag.get("property") or tag.get("name") or tag.get("itemprop") or "").lower()
                if key in ("og:image", "og:image:url", "twitter:image", "image"):
                    content = tag.get("content")
                    if isinstance(content, str) and content.strip():
                        tag["content"] = self.rewrite_ref(content, page_rel, source)
            if tag.name == "form":
                action = tag.get("action")
                if isinstance(action, str) and action.strip():
                    tag["action"] = self.rewrite_ref(action, page_rel, source)
            if tag.name == "style" and tag.string:
                tag.string.replace_with(self.rewrite_css(str(tag.string), page_rel, source))
            if tag.name == "script" and tag.string:
                # Caminhos exatos de assets conhecidos dentro de scripts inline
                # viram URL do tema; o resto do script é preservado como texto.
                script = str(tag.string)
                base = posixpath.dirname(page_rel)
                variants = []
                for original in self.mapping:
                    if original in self.page_slugs:
                        continue
                    variants.append(original)
                    if base:
                        variants.append(posixpath.relpath(original, base))
                for variant in sorted(set(variants), key=len, reverse=True):
                    if variant and variant in script:
                        target = variant
                        if base and not variant.startswith("assets/"):
                            target = posixpath.normpath(posixpath.join(base, variant))
                        if target in self.mapping:
                            script = script.replace(
                                variant, self.rewrite_ref(variant, page_rel, source))
                tag.string.replace_with(script)

        def attrs_text(tag) -> str:
            if tag is None:
                return ""
            out = []
            for key, value in tag.attrs.items():
                if isinstance(value, list):
                    value = " ".join(value)
                out.append(f' {key}="{html_lib.escape(str(value), quote=True)}"')
            return "".join(out)

        head_inner = "".join(str(c) for c in soup.head.contents) if soup.head else ""
        body_inner = "".join(str(c) for c in soup.body.contents) if soup.body else str(soup)
        head_inner = head_inner.replace("CLONEAGENT_WP_HEAD", "").replace("CLONEAGENT_WP_FOOTER", "")
        body_inner = body_inner.replace("CLONEAGENT_WP_HEAD", "").replace("CLONEAGENT_WP_FOOTER", "")
        html_attrs = attrs_text(soup.html)
        body_attrs = attrs_text(soup.body)
        if "lang=" not in html_attrs:
            html_attrs += ' lang="pt-BR"'

        clean_name = re.sub(r"[\r\n*]+", " ", template_name).strip()[:80] or "CloneAgent"
        clean_name = neutralize_php(clean_name).replace("*/", "")
        document = (
            "<?php\n"
            "/**\n"
            f" * Template Name: {clean_name}\n"
            " * Template Post Type: page\n"
            " *\n"
            " * Gerado pelo CloneAgent (DevFeraBoy) a partir de uma página clonada.\n"
            " * Template para copiar à raiz de um TEMA FILHO existente — não é um\n"
            " * tema instalável sozinho. O conteúdo clonado é estático e foi\n"
            " * neutralizado para não virar código PHP executável.\n"
            " */\n"
            "defined( 'ABSPATH' ) || exit;\n"
            "if ( function_exists( 'remove_theme_support' ) ) {\n"
            "\tremove_theme_support( 'title-tag' ); // o <title> clonado é preservado abaixo\n"
            "}\n"
            "?>\n"
            "<!doctype html>\n"
            f"<html{html_attrs}>\n"
            "<head>\n"
            f"{head_inner}\n"
            "<!--CLONEAGENT_WP_HEAD--><?php wp_head(); ?><!--/CLONEAGENT_WP_HEAD-->\n"
            "</head>\n"
            f"<body{body_attrs}>\n"
            f"{body_inner}\n"
            "<!--CLONEAGENT_WP_FOOTER--><?php wp_footer(); ?><!--/CLONEAGENT_WP_FOOTER-->\n"
            "</body>\n"
            "</html>\n"
        )
        # Neutraliza TODO o conteúdo clonado; só depois entram os placeholders
        # com o PHP emitido por este módulo.
        document = neutralize_php(document)
        # O cabeçalho PHP gerado acima também foi neutralizado: restaura-o.
        document = document.replace("&lt;?php\n/**", "<?php\n/**", 1)
        document = document.replace("?&gt;\n<!doctype", "?>\n<!doctype", 1)
        document = document.replace(
            "<!--CLONEAGENT_WP_HEAD-->&lt;?php wp_head(); ?&gt;<!--/CLONEAGENT_WP_HEAD-->",
            "<?php wp_head(); ?>", 1)
        document = document.replace(
            "<!--CLONEAGENT_WP_FOOTER-->&lt;?php wp_footer(); ?&gt;<!--/CLONEAGENT_WP_FOOTER-->",
            "<?php wp_footer(); ?>", 1)
        for token, php in self.placeholders.items():
            document = document.replace(token, php)
        return document


def _readme(slug: str, asset_dir_name: str, pages_info: list[dict], has_validation: bool) -> str:
    rows = "\n".join(
        f"| `{p['template']}` | `{p['wp_slug']}` | {p['title'] or p['file']} |"
        for p in pages_info
    )
    validation_line = (
        "- `validacao.json` — relatório do validador automático do clone.\n"
        if has_validation else ""
    )
    return f"""# Exportação para WordPress — CloneAgent

Pacote gerado pelo **DevFeraBoy · Clonador de Páginas** com duas rotas.
Escolha **uma** delas. Use apenas página própria ou com permissão do titular.

## Conteúdo deste ZIP

- `README-WORDPRESS.md` — este guia.
{validation_line}- `1-subpasta-hospedagem/landing/` — página estática pronta para a hospedagem.
- `2-tema-filho/` — template(s) PHP + pasta `{asset_dir_name}/` para um tema filho existente.

> **Importante:** o clone é **front-end estático**. Ele **não** vira página
> editável no Gutenberg/Elementor. Formulários, login, checkout, busca e
> qualquer backend precisam de plugin ou serviço próprio. No WordPress.com,
> FTP e template de tema podem não estar disponíveis conforme o plano.

---

## Rota 1 — Subpasta na hospedagem (mais simples, menos quebra)

1. No gerenciador de arquivos/FTP da hospedagem, abra `public_html/`.
2. Crie a pasta `landing` (ou outro nome, se já existir uma).
3. Envie **o conteúdo** de `1-subpasta-hospedagem/landing/` para dentro dela,
   mantendo `index.html`, `assets/` e `paginas/` na mesma estrutura.
4. Acesse `https://seusite.com/landing/`.

A página fica separada do WordPress, no mesmo domínio. Para atualizar,
reenvie os arquivos por cima. Não envie a pasta `landing` para dentro de
`wp-admin/` nem substitua arquivos do WordPress.

## Rota 2 — Template em tema filho existente

Pré-requisito: um **tema filho ativo** no WordPress. Este pacote **não** é um
tema filho instalável sozinho (não tem tema pai nem `style.css` de tema).

1. Copie de `2-tema-filho/` para a **raiz do tema filho** (ex.:
   `wp-content/themes/seu-tema-filho/`):
   - o(s) arquivo(s) `template-cloneagent-*.php`;
   - a pasta `{asset_dir_name}/` inteira, sem renomear.
2. No painel do WordPress, crie uma **Página** para cada linha da tabela,
   usando exatamente o slug indicado, e selecione o template correspondente
   em **Atributos da página → Modelo/Template**.
3. Publique e abra a página. O template não usa header/footer do tema
   (só `wp_head()`/`wp_footer()` para plugins), preservando o visual clonado.

| Arquivo de template | Slug da página a criar | Página clonada |
|---|---|---|
{rows}

Os links internos entre as páginas clonadas apontam para esses slugs
(`home_url('/slug/')`). Se você mudar um slug, ajuste também os links no
template ou crie um redirecionamento.

## Observações

- A CSP do modo “JS seguro” do clone foi removida só no template PHP, para
  não bloquear `wp_head()`, plugins e formulários do WordPress. Revise os
  scripts clonados antes de publicar.
- Sequências PHP vindas da página clonada foram neutralizadas no template:
  conteúdo clonado não vira código executável no servidor.
- Arquivos com extensão executável (.php, .htaccess etc.) foram renomeados
  com `.txt` por segurança.
- Para editar textos/imagens depois, edite os arquivos exportados ou refaça
  o clone; não há edição visual no painel do WordPress.
"""


def build_wordpress_export(site_dir: Path, result: dict | None = None) -> bytes:
    """Gera o ZIP de exportação WordPress a partir da pasta `site/` do job."""
    result = result or {}
    site_dir = Path(site_dir)
    if not site_dir.is_dir():
        raise ValueError("Pasta do clone não encontrada para exportar.")
    files = _collect_files(site_dir)
    pages = _discover_pages(site_dir, result, files)

    slug = safe_slug(result.get("slug") or result.get("title") or "landing")
    asset_dir_name = f"cloneagent-{slug}"

    used: set[str] = set()
    mapping = {rel: _safe_rel_path(rel, used) for rel in files}
    renamed = {old: new for old, new in mapping.items() if old != new}

    # Slugs sugeridos das páginas no WordPress (únicos e seguros).
    page_slugs: dict[str, str] = {}
    used_slugs: set[str] = set()
    for i, page in enumerate(pages):
        if i == 0:
            candidate = slug
        else:
            url_path = urllib.parse.urlsplit(page.get("url") or "").path.strip("/")
            base_name = url_path.rsplit("/", 1)[-1] if url_path else Path(page["file"]).stem
            candidate = safe_slug(f"{slug}-{base_name}")
        unique = candidate
        n = 2
        while unique in used_slugs:
            unique = f"{candidate}-{n}"[:48].strip("-")
            n += 1
        used_slugs.add(unique)
        page_slugs[page["file"]] = unique

    builder = _TemplateBuilder(slug, asset_dir_name, mapping, page_slugs)
    pages_info = []
    templates: dict[str, str] = {}
    for i, page in enumerate(pages):
        title = (page.get("title") or result.get("title") or slug).strip()
        if i == 0:
            template_file = f"template-cloneagent-{slug}.php"
            template_name = f"CloneAgent - {title}"
        else:
            suffix = page_slugs[page["file"]][len(slug):].strip("-") or f"pagina-{i + 1}"
            template_file = f"template-cloneagent-{slug}-{safe_slug(suffix)}.php"
            template_name = f"CloneAgent - {title}"
        n = 2
        base_template = template_file
        while template_file in templates:
            template_file = base_template.replace(".php", f"-{n}.php")
            n += 1
        templates[template_file] = builder.build(page, site_dir, template_name)
        pages_info.append({
            "file": page["file"],
            "template": template_file,
            "wp_slug": page_slugs[page["file"]],
            "title": title,
        })

    validation_bytes = None
    saved_validation = site_dir / "validacao.json"
    if saved_validation.is_file() and not saved_validation.is_symlink():
        validation_bytes = saved_validation.read_bytes()
    elif isinstance(result.get("validation"), dict):
        validation_bytes = json.dumps(
            result["validation"], ensure_ascii=False, indent=2).encode("utf-8")

    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.writestr("README-WORDPRESS.md",
                    _readme(slug, asset_dir_name, pages_info, validation_bytes is not None))
        if validation_bytes is not None:
            zf.writestr("validacao.json", validation_bytes)
        page_files = {p["file"] for p in pages}
        for rel, path in sorted(files.items()):
            safe_rel = mapping[rel]
            data = path.read_bytes()
            # Referências a arquivos renomeados por segurança acompanham o novo nome.
            if renamed and Path(rel).suffix.lower() in _TEXT_SUFFIXES:
                try:
                    text = data.decode("utf-8")
                except UnicodeDecodeError:
                    text = None
                if text is not None:
                    for old, new in renamed.items():
                        text = text.replace(old, new)
                        text = text.replace(Path(old).name, Path(new).name)
                    data = text.encode("utf-8")
            zf.writestr(f"1-subpasta-hospedagem/landing/{safe_rel}", data)
            if rel not in page_files:
                zf.writestr(f"2-tema-filho/{asset_dir_name}/{safe_rel}", data)
        for template_file, content in templates.items():
            zf.writestr(f"2-tema-filho/{template_file}", content)
    return buf.getvalue()
