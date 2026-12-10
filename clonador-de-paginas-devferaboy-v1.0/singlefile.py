"""Gera um único arquivo .html autocontido (CSS, fontes, imagens e scripts inline em data: URIs)."""

from __future__ import annotations

import base64
import mimetypes
import posixpath
import re
from pathlib import Path
from typing import Optional
from urllib.parse import unquote, urlsplit

from bs4 import BeautifulSoup

from assets import css_comment_spans
from htmlproc import URL_RE, split_srcset

MAX_EMBED_BYTES = 30 * 1024 * 1024
MAX_TOTAL_EMBED_BYTES = 80 * 1024 * 1024

MIME_OVERRIDES = {
    ".css": "text/css",
    ".js": "text/javascript",
    ".mjs": "text/javascript",
    ".svg": "image/svg+xml",
    ".woff2": "font/woff2",
    ".woff": "font/woff",
    ".ttf": "font/ttf",
    ".otf": "font/otf",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".gif": "image/gif",
    ".avif": "image/avif",
    ".ico": "image/x-icon",
    ".mp4": "video/mp4",
    ".webm": "video/webm",
    ".mp3": "audio/mpeg",
    ".ogg": "audio/ogg",
    ".wav": "audio/wav",
}


def _guess_mime(path: Path) -> str:
    ext = path.suffix.lower()
    if ext in MIME_OVERRIDES:
        return MIME_OVERRIDES[ext]
    return mimetypes.guess_type(path.name)[0] or "application/octet-stream"


def build_single_file(
    site_dir: Path,
    page_rel: str = "index.html",
    page_url_map: Optional[dict[str, str]] = None,
) -> bytes:
    """Embute todos os recursos locais de `page_rel` dentro do próprio HTML.

    - `url(...)` dentro de folhas CSS são resolvidos relativamente ao arquivo .css antes de virar data: URI.
    - Links <a> para outras páginas locais do pacote voltam a apontar para a URL pública original,
      pois um .html único baixado sozinho não terá a pasta paginas/ ao lado.
    """
    site_root = site_dir.resolve()
    page_rel = unquote(page_rel).lstrip("/") or "index.html"
    page_path = (site_root / page_rel).resolve()
    if page_path != site_root and site_root not in page_path.parents:
        raise ValueError("Caminho fora do pacote.")
    if not page_path.is_file():
        raise FileNotFoundError(page_rel)

    page_url_map = page_url_map or {}
    data_cache: dict[Path, Optional[str]] = {}
    embed_budget = [MAX_TOTAL_EMBED_BYTES]

    def safe_local(ref: str, base_dir: Path) -> Optional[Path]:
        ref = (ref or "").strip()
        if not ref or ref.startswith(("data:", "http://", "https://", "//", "#", "blob:", "javascript:", "mailto:", "tel:")):
            return None
        clean = unquote(urlsplit(ref).path)
        if not clean:
            return None
        if clean.startswith("/"):
            target = (site_root / clean.lstrip("/")).resolve()
        else:
            target = (base_dir / clean).resolve()
        if target != site_root and site_root not in target.parents:
            return None
        if not target.is_file():
            return None
        try:
            if target.stat().st_size > MAX_EMBED_BYTES:
                return None
        except OSError:
            return None
        return target

    def to_data_uri(target: Path, fragment: str = "") -> Optional[str]:
        if target not in data_cache:
            try:
                size = target.stat().st_size
            except OSError:
                data_cache[target] = None
                return None
            if size > embed_budget[0]:
                # Arquivo único gigante trava navegador/editor; melhor não embutir
                # os excedentes do que gerar um .html de centenas de MB.
                data_cache[target] = None
                return None
            try:
                raw = target.read_bytes()
            except OSError:
                data_cache[target] = None
                return None
            embed_budget[0] -= len(raw)
            data_cache[target] = f"data:{_guess_mime(target)};base64,{base64.b64encode(raw).decode('ascii')}"
        uri = data_cache[target]
        if uri and fragment:
            return f"{uri}#{fragment}"
        return uri

    def ref_fragment(ref: str) -> str:
        return ref.partition("#")[2] if ref and "#" in ref else ""

    def inline_css_urls(css_text: str, base_dir: Path, depth: int = 0, stack: tuple[Path, ...] = ()) -> str:
        # Resolve @import locais primeiro (até 4 níveis, sem ciclos)
        if depth < 4:
            spans = css_comment_spans(css_text)
            css_text = re.sub(
                r"""@import\s+(?:url\(\s*(['"]?)(?P<u1>[^'")]+)\1\s*\)|(['"])(?P<u2>[^'"]+)\3)\s*([^;]*);""",
                lambda m: m.group(0) if any(a <= m.start() < b for a, b in spans) else _inline_import(m, base_dir, depth, stack),
                css_text,
                flags=re.IGNORECASE,
            )

        url_spans = css_comment_spans(css_text)

        def repl_url(m: re.Match) -> str:
            if any(a <= m.start() < b for a, b in url_spans):
                return m.group(0)
            raw = m.group("u").strip()
            target = safe_local(raw, base_dir)
            if not target:
                return m.group(0)
            uri = to_data_uri(target, ref_fragment(raw))
            return f'url("{uri}")' if uri else m.group(0)

        return URL_RE.sub(repl_url, css_text)

    def _wrap_import_condition(css: str, condition: str) -> str:
        """@import ... layer/supports(...)/media vira blocos aninhados equivalentes.

        Envolver tudo em @media (como antes) gerava CSS inválido para
        `@import url(x) layer;` e descartava a folha inteira no navegador.
        """
        cond = (condition or "").strip()
        if not cond:
            return css
        layer_name: Optional[str] = None
        supports: Optional[str] = None
        # supports(...) com parênteses balanceados
        sm = re.search(r"supports\s*\(", cond, re.I)
        if sm:
            start = sm.end() - 1
            depth = 0
            for i in range(start, len(cond)):
                if cond[i] == "(":
                    depth += 1
                elif cond[i] == ")":
                    depth -= 1
                    if depth == 0:
                        supports = cond[start:i + 1]
                        cond = (cond[:sm.start()] + " " + cond[i + 1:]).strip()
                        break
        lm = re.search(r"\blayer\b\s*([\w-]*)", cond, re.I)
        if lm:
            layer_name = lm.group(1) or ""
            cond = (cond[:lm.start()] + " " + cond[lm.end():]).strip()
        out = css
        if layer_name is not None:
            out = f"@layer {layer_name} {{\n{out}\n}}" if layer_name else f"@layer {{\n{out}\n}}"
        if supports:
            out = f"@supports {supports} {{\n{out}\n}}"
        media = re.sub(r"\s+", " ", cond).strip(" ,")
        if media:
            out = f"@media {media} {{\n{out}\n}}"
        return out

    def _inline_import(m: re.Match, base_dir: Path, depth: int, stack: tuple[Path, ...] = ()) -> str:
        raw = m.group("u1") or m.group("u2") or ""
        condition = (m.group(5) or "").strip()
        target = safe_local(raw, base_dir)
        if not target or target.suffix.lower() != ".css":
            return m.group(0)
        if target in stack:
            return "/* @import cíclico removido pelo CloneAgent */"
        try:
            sub = target.read_text("utf-8", errors="replace")
        except OSError:
            return m.group(0)
        inlined = inline_css_urls(sub, target.parent, depth + 1, stack + (target,))
        return _wrap_import_condition(inlined, condition)

    soup = BeautifulSoup(page_path.read_text("utf-8", errors="replace"), "lxml")
    page_dir = page_path.parent

    # 1) Folhas de estilo externas locais -> <style> com url() embutidos
    for link in list(soup.find_all("link")):
        rels = [r.lower() for r in (link.get("rel") or [])]
        href = link.get("href") or ""
        if "stylesheet" in rels:
            if "alternate" in rels or link.has_attr("disabled"):
                # Folha alternativa/desabilitada NÃO pode virar <style> ativo
                link.decompose()
                continue
            target = safe_local(href, page_dir)
            if not target:
                continue
            try:
                css = target.read_text("utf-8", errors="replace")
            except OSError:
                continue
            css = re.sub(r"</style", r"<\\/style", inline_css_urls(css, target.parent, stack=(target,)), flags=re.IGNORECASE)
            st = soup.new_tag("style")
            st["data-cloneagent-inline"] = target.name
            media = link.get("media")
            if media:
                st["media"] = media
            st.string = css
            link.replace_with(st)
        elif any(r in rels for r in ("preload", "modulepreload", "prefetch", "dns-prefetch", "preconnect")):
            # Em arquivo único, pré-carregamentos locais apontariam para arquivos inexistentes ao lado
            if safe_local(href, page_dir) or not href.startswith(("http://", "https://", "//")):
                link.decompose()
        elif any(r in rels for r in ("icon", "shortcut", "apple-touch-icon", "apple-touch-icon-precomposed", "mask-icon")):
            target = safe_local(href, page_dir)
            if target:
                uri = to_data_uri(target)
                if uri:
                    link["href"] = uri

    # 2) <style> inline e atributos style="..."
    for st in soup.find_all("style"):
        if st.get("data-cloneagent-inline"):
            continue  # já resolvido com base no diretório do .css original
        css_raw = st.get_text()
        if css_raw:
            new_css = re.sub(r"</style", r"<\\/style", inline_css_urls(css_raw, page_dir), flags=re.IGNORECASE)
            st.clear()
            st.append(new_css)
    for tag in soup.find_all(style=True):
        if URL_RE.search(tag["style"]):
            tag["style"] = inline_css_urls(tag["style"], page_dir)

    # 3) Scripts locais -> inline
    for sc in list(soup.find_all("script", src=True)):
        target = safe_local(sc.get("src") or "", page_dir)
        if not target:
            continue
        try:
            code = target.read_text("utf-8", errors="replace")
        except OSError:
            continue
        code = re.sub(r"</script", r"<\/script", code, flags=re.IGNORECASE)
        # Remove //# sourceMappingURL=... para não gerar 404 de .map no DevTools
        code = re.sub(r"^\s*//[#@]\s*sourceMappingURL=.*$", "", code, flags=re.MULTILINE)
        attrs = {k: v for k, v in sc.attrs.items() if k not in ("src", "integrity", "crossorigin", "defer", "async")}
        new_sc = soup.new_tag("script", **attrs)
        new_sc.string = "\n" + code + "\n"
        sc.replace_with(new_sc)

    # 4) Imagens, fontes de poster, mídias e srcset
    for tag in soup.find_all(True):
        for attr in ("src", "poster"):
            val = tag.get(attr)
            if not val:
                continue
            target = safe_local(val, page_dir)
            if target:
                uri = to_data_uri(target, ref_fragment(val))
                if uri:
                    tag[attr] = uri
        if tag.name == "object" and tag.get("data"):
            val = tag["data"]
            target = safe_local(val, page_dir)
            if target:
                uri = to_data_uri(target, ref_fragment(val))
                if uri:
                    tag["data"] = uri
        if tag.name in ("image", "use"):
            for attr in ("href", "xlink:href"):
                val = tag.get(attr)
                target = safe_local(val, page_dir) if val else None
                if target:
                    uri = to_data_uri(target, ref_fragment(val))
                    if uri:
                        tag[attr] = uri
        srcset = tag.get("srcset")
        if srcset:
            # Parser WHATWG: vírgulas dentro de data: URIs/URLs não separam candidatos
            parts = []
            for u, desc in split_srcset(srcset):
                suffix = (" " + desc) if desc else ""
                target = safe_local(u, page_dir)
                if target:
                    uri = to_data_uri(target, ref_fragment(u))
                    if uri:
                        parts.append(uri + suffix)
                        continue
                parts.append(u + suffix)
            if parts:
                tag["srcset"] = ", ".join(parts)

    for meta in soup.find_all("meta"):
        key = (meta.get("property") or meta.get("name") or "").lower()
        if key in ("og:image", "og:image:url", "twitter:image", "twitter:image:src") and meta.get("content"):
            target = safe_local(meta["content"], page_dir)
            if target:
                uri = to_data_uri(target, ref_fragment(meta["content"]))
                if uri:
                    meta["content"] = uri

    # 5) Links <a> para outras páginas do pacote -> URL pública original (o .html único viaja sozinho)
    if page_url_map:
        norm_map = {posixpath.normpath(k.lstrip("/")): v for k, v in page_url_map.items()}
        for a in soup.find_all("a", href=True):
            href = a["href"].strip()
            if not href or href.startswith(("#", "http://", "https://", "//", "mailto:", "tel:", "javascript:", "data:")):
                continue
            no_frag, _, frag = href.partition("#")
            if not no_frag:
                continue
            rel = posixpath.normpath(posixpath.join(posixpath.dirname(page_rel), unquote(urlsplit(no_frag).path)))
            if rel in norm_map:
                a["href"] = norm_map[rel] + (f"#{frag}" if frag else "")
                a["target"] = "_blank"
                a["rel"] = "noopener noreferrer"

    html_out = str(soup)
    if not html_out.lstrip().lower().startswith("<!doctype"):
        html_out = "<!DOCTYPE html>\n" + html_out
    return html_out.encode("utf-8")
