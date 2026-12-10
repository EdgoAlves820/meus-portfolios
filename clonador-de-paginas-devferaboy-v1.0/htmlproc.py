"""
Transformação do HTML capturado para pacote estático local/offline.
"""

from __future__ import annotations

import asyncio
import html as html_lib
import re
import time
import urllib.parse
from typing import Optional

from bs4 import BeautifulSoup, Comment

from assets import AssetManager, URL_RE, css_comment_spans, css_url_fallback, rel_url
from capture import COOKIE_SELECTORS_CSS, normalize_link
from cssopt import ensure_font_display_swap
from models import CloneOptions

TRACKER_RE = re.compile(
    r"(googletagmanager\.com|google-analytics\.com|googlesyndication\.com|doubleclick\.net"
    r"|\bgtag\s*\(|\bga\s*\(|\bfbq\s*\(|connect\.facebook\.net|hotjar\.|clarity\.ms"
    r"|cdn\.segment\.|analytics\.js|mixpanel\.|sentry\.io|sentry-cdn|datadoghq[.-]|newrelic\.|nr-data\.net"
    r"|fullstory\.|intercom|hs-scripts\.com|hs-analytics\.net|mc\.yandex\.|posthog\.|plausible\.io"
    r"|usefathom|loadfathom|fathom\.|carbonads|carbon\.js|adsbygoogle|umami|matomo|_paq\b"
    r"|amplitude|tawk\.to|crisp\.chat|splitbee|platform\.twitter\.com|analytics\.tiktok\.com"
    r"|s\.pinimg\.com/ct/|ct\.pinterest\.com|cloudflareinsights\.com|/cdn-cgi/(?:challenge-platform|rum)\b"
    r"|\bDD_RUM\b|\bpintrk\s*\()",
    re.IGNORECASE,
)

# Verificações de pagamento/anti-bot que dependem de backend online e só geram erros de CSP offline no modo safe
EXTERNAL_GATE_RE = re.compile(
    r"(www\.gstatic\.com/recaptcha/|www\.google\.com/recaptcha/|www\.recaptcha\.net/recaptcha/"
    r"|applepay\.cdn-apple\.com/|js\.stripe\.com/v3/?$|sdk\.mercadopago\.com/)",
    re.IGNORECASE,
)

# Nuxt 2 com publicPath customizado (ex.: CDN próprio): chunks "<id>-<hash>.js" ou runtime/app/commons.<hash>.js
NUXT_BOOTSTRAP_RE = re.compile(r"window\.__NUXT__\s*=", re.IGNORECASE)
WEBPACK_CHUNK_RE = re.compile(
    r"(?:^|/)(?:\d+-[a-f0-9]{16,}|(?:runtime|app|commons|vendor)\.[a-f0-9]{8,})\.js(?:[?#].*)?$",
    re.IGNORECASE,
)

# Bundlers/SPAs cuja re-hidratação reescreveria o DOM estático ou exigiria grafo ESM completo
HYDRATION_HINT_RE = re.compile(
    r"(/_next/|/static/js/(main|runtime|bundle)\.|node_modules/.vite|/@vite/client|webpack|__nuxt|_nuxt/|astro/|gatsby)",
    re.IGNORECASE,
)

SAFE_CSP = (
    "default-src 'self' data: blob: https: http:; "
    "connect-src 'none'; frame-src 'none'; object-src 'none'; form-action 'none'; base-uri 'none'; "
    "script-src 'self' 'unsafe-inline' 'unsafe-eval'; "
    "style-src 'self' 'unsafe-inline'; "
    "img-src 'self' data: blob: https: http:; "
    "font-src 'self' data: https: http:; "
    "media-src 'self' data: blob: https: http:"
)

YOUTUBE_RE = re.compile(
    r"(?:youtube(?:-nocookie)?\.com/(?:embed/|watch\?v=|shorts/)|youtu\.be/)([A-Za-z0-9_-]{6,15})",
    re.IGNORECASE,
)
VIMEO_RE = re.compile(r"player\.vimeo\.com/video/(\d+)", re.IGNORECASE)


_WS = " \t\n\r\f"


def split_srcset(value: str) -> list[tuple[str, str]]:
    """Parser de srcset conforme o algoritmo do HTML Standard (WHATWG).

    Vírgulas DENTRO da URL sem espaço depois fazem parte da própria URL — essencial para
    Cloudflare Image Resizing (`/cdn-cgi/image/fit=scale-down,width=2000/...`), Nuxt Image
    (`/_ipx/...`), query strings com vírgula e `data:` URIs. A URL só termina sem descritor
    quando termina em vírgula antes de qualquer espaço.
    """
    parts: list[tuple[str, str]] = []
    i = 0
    n = len(value)
    while i < n:
        while i < n and (value[i] in _WS or value[i] == ","):
            i += 1
        if i >= n:
            break

        start = i
        while i < n and value[i] not in _WS:
            i += 1
        raw_url = value[start:i]

        if raw_url.endswith(","):
            url = raw_url.rstrip(",")
            if url:
                parts.append((url, ""))
            continue

        url = raw_url
        while i < n and value[i] in _WS:
            i += 1
        dstart = i
        in_parens = False
        while i < n:
            ch = value[i]
            if ch == "," and not in_parens:
                break
            if ch == "(":
                in_parens = True
            elif ch == ")":
                in_parens = False
            i += 1
        desc = value[dstart:i].strip()
        if i < n and value[i] == ",":
            i += 1
        if url:
            parts.append((url, desc))
        elif i <= start:
            i = start + 1  # garantia contra loop infinito em entradas degeneradas
    return parts


_split_srcset = split_srcset  # compatibilidade interna


def select_srcset_candidates(candidates: list[tuple[str, str]]) -> list[tuple[str, str]]:
    """Reduz srcsets gigantes (lojas geram 10+ larguras por imagem).

    Baixar todas as variantes consome o orçamento de arquivos do clone e
    estrela os demais assets. Mantém até 4 candidatos bem espaçados
    (menor, dois intermediários e maior), o que preserva o comportamento
    responsivo sem multiplicar downloads da mesma imagem.
    """
    data_candidates = [c for c in candidates if c[0].startswith("data:")]
    remote = [c for c in candidates if not c[0].startswith("data:")]
    if len(remote) <= 4:
        return candidates

    def descriptor_value(desc: str) -> Optional[float]:
        m = re.match(r"^(\d+(?:\.\d+)?)(w|x)$", (desc or "").strip())
        return float(m.group(1)) if m else None

    indexed = list(enumerate(remote))
    if all(descriptor_value(desc) is not None for _, (_, desc) in indexed):
        indexed.sort(key=lambda item: descriptor_value(item[1][1]) or 0)
    n = len(indexed)
    picks = {0, round((n - 1) / 3), round((n - 1) * 2 / 3), n - 1}
    chosen_original = {indexed[i][0] for i in picks}
    # Preserva a ordem original dos candidatos escolhidos
    return data_candidates + [c for i, c in enumerate(remote) if i in chosen_original]


async def _rewrite_srcset(value: str, base_url: str, from_dir: str, mgr: AssetManager) -> str:
    candidates = select_srcset_candidates(split_srcset(value))
    if not candidates:
        return ""
    out = []
    for u, desc in candidates:
        if u.startswith("data:"):
            out.append(f"{u} {desc}".strip())
            continue
        local = await mgr.get(u, base_url, kind="img")
        # Nunca deixa candidato remoto quebrado competir com o <img src> local em telas Retina
        if local:
            frag = urllib.parse.urldefrag(u)[1]
            out.append(f"{rel_url(local, from_dir)}{('#' + frag) if frag else ''} {desc}".strip())
    return ", ".join(out)


def _is_tracker_script(tag) -> bool:
    src = tag.get("src") or ""
    sid = tag.get("id") or ""
    if src and TRACKER_RE.search(src):
        return True
    if sid and TRACKER_RE.search(sid):
        return True
    if not src:
        txt = tag.string or tag.get_text() or ""
        if txt:
            sample = txt if len(txt) <= 8000 else (txt[:4000] + "\n" + txt[-4000:])
            if TRACKER_RE.search(sample):
                return True
    return False


def _placeholder_html(kind: str, title: str, link: str, thumb_rel: Optional[str]) -> str:
    esc_title = html_lib.escape(title or "Conteúdo incorporado")
    esc_link = html_lib.escape(link)
    bg = (
        f"background-image:linear-gradient(180deg,rgba(10,12,18,.25),rgba(10,12,18,.78)),url('{html_lib.escape(thumb_rel)}');"
        if thumb_rel
        else "background:linear-gradient(135deg,#151a26,#0d1017);"
    )
    if kind == "youtube":
        icon = '<svg width="58" height="40" viewBox="0 0 68 48" aria-hidden="true"><path fill="#ff0033" d="M66.5 7.7a8.5 8.5 0 0 0-6-6C54.4 0 34 0 34 0S13.6 0 7.5 1.7a8.5 8.5 0 0 0-6 6C0 13.8 0 24 0 24s0 10.2 1.5 16.3a8.5 8.5 0 0 0 6 6C13.6 48 34 48 34 48s20.4 0 26.5-1.7a8.5 8.5 0 0 0 6-6C68 34.2 68 24 68 24s0-10.2-1.5-16.3z"/><path fill="#fff" d="M27 34 45 24 27 14z"/></svg>'
    elif kind == "maps":
        icon = '<svg width="42" height="42" viewBox="0 0 24 24" fill="none" stroke="#8b7dff" stroke-width="1.6" aria-hidden="true"><path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 1 1 16 0Z"/><circle cx="12" cy="10" r="3"/></svg>'
    else:
        icon = '<svg width="42" height="42" viewBox="0 0 24 24" fill="none" stroke="#a8b3cf" stroke-width="1.6" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 9h18M8 4v5"/></svg>'
    return (
        f'<div data-cloneagent="iframe-placeholder" style="{bg}background-size:cover;background-position:center;'
        'display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px;'
        'min-height:220px;width:100%;height:100%;padding:24px;box-sizing:border-box;border-radius:8px;'
        'color:#f1f5f9;text-align:center;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;">'
        f"{icon}"
        f'<strong style="font-size:15px;font-weight:600;">{esc_title}</strong>'
        '<span style="font-size:12px;color:#cbd5e1;">Substituído no clone estático para funcionar offline</span>'
        f'<a href="{esc_link}" target="_blank" rel="noopener noreferrer" style="font-size:12.5px;color:#fff;'
        'text-decoration:none;padding:7px 14px;border-radius:999px;background:rgba(255,255,255,.14);'
        'border:1px solid rgba(255,255,255,.22);">Abrir original ↗</a></div>'
    )


async def process_html(
    html: str,
    base_url: str,
    mgr: AssetManager,
    from_dir: str = "",
    url_to_local: Optional[dict[str, str]] = None,
    captured_at: Optional[str] = None,
) -> str:
    opts: CloneOptions = mgr.opts
    url_to_local = url_to_local or {}
    soup = BeautifulSoup(html, "lxml")

    def loc(root_rel: Optional[str], raw: Optional[str] = None) -> Optional[str]:
        if not root_rel:
            return None
        out = rel_url(root_rel, from_dir)
        if raw:
            frag = urllib.parse.urldefrag(raw.strip())[1]
            if frag:
                out = f"{out}#{frag}"
        return out

    page_url = base_url
    # <base href> muda a resolução de TODAS as URLs relativas da página no navegador.
    # Sem respeitá-lo, assets de CDN/pasta base eram procurados no caminho errado (404).
    for base_tag in soup.find_all("base"):
        base_href = (base_tag.get("href") or "").strip()
        if base_href:
            candidate = urllib.parse.urljoin(base_url, base_href)
            if candidate.startswith(("http://", "https://")):
                base_url = candidate
            break

    # 1) Limpeza de elementos que quebram visualização local
    for tag in soup.find_all("base"):
        tag.decompose()

    # Lazy-load comum (data-src/data-srcset) fora do Chromium: modo rápido e
    # importação via extensão/bookmarklet chegam aqui sem NORMALIZE_LAZY_JS.
    for tag in soup.find_all(["img", "source"]):
        src = (tag.get("src") or "").strip()
        if not src or src.startswith("data:image/gif") or src.startswith("data:image/svg+xml;base64,PHN2Zy"):
            lazy = tag.get("data-src") or tag.get("data-lazy-src") or tag.get("data-original") or tag.get("data-url")
            if lazy:
                tag["src"] = lazy
        if not tag.get("srcset"):
            lazy_set = tag.get("data-srcset") or tag.get("data-lazy-srcset")
            if lazy_set:
                tag["srcset"] = lazy_set
    if opts.optimize_css:
        # Remove apenas marcadores de hidratação de framework (nunca data-v-*, data-bs-* ou data-theme)
        hydration_attrs = (
            "data-reactroot", "data-reactid", "data-react-checksum",
            "data-n-head", "data-server-rendered", "data-hk",
        )
        for tag in soup.find_all(True):
            for attr in hydration_attrs:
                if attr in tag.attrs:
                    del tag.attrs[attr]
    for meta in list(soup.find_all("meta")):
        equiv = (meta.get("http-equiv") or "").lower()
        if equiv in ("content-security-policy", "content-security-policy-report-only", "refresh"):
            meta.decompose()
    if opts.sanitize_dom:
        try:
            for tag in soup.select(COOKIE_SELECTORS_CSS):
                tag.decompose()
        except Exception:
            pass

    # 2) Scripts conforme modo escolhido
    all_scripts = list(soup.find_all("script"))
    is_nuxt_app = False
    nuxt_public_paths: list[str] = []
    if opts.js_mode == "safe":
        has_nuxt_payload = any(
            NUXT_BOOTSTRAP_RE.search(s.get_text() or "") or s.get("id") == "__NUXT_DATA__"
            for s in all_scripts
        )
        is_nuxt_app = has_nuxt_payload or (
            soup.select_one("#__nuxt") is not None
            and any(s.has_attr("data-n-head") for s in all_scripts)
        )
        if is_nuxt_app:
            # Descobre o publicPath do build Nuxt mesmo quando hospedado em CDN própria (sem /_nuxt/)
            for s in all_scripts:
                src = (s.get("src") or "").strip()
                if not src:
                    continue
                abs_src = urllib.parse.urljoin(base_url, src)
                path_part = abs_src.split("?", 1)[0].split("#", 1)[0]
                if WEBPACK_CHUNK_RE.search(path_part) or HYDRATION_HINT_RE.search(path_part):
                    prefix = path_part.rsplit("/", 1)[0] + "/"
                    if prefix not in nuxt_public_paths:
                        nuxt_public_paths.append(prefix)

    for s in all_scripts:
        if (s.get("type") or "").lower() == "speculationrules":
            # Regras de prerender disparam requisições para o site online; não fazem sentido offline
            s.decompose()
            continue
        is_tr = _is_tracker_script(s)
        if opts.js_mode == "none" or (opts.js_mode == "safe" and is_tr):
            if is_tr:
                mgr.stats.removed_trackers += 1
            s.decompose()
            continue
        if opts.js_mode == "safe":
            src = s.get("src") or ""
            stype = (s.get("type") or "").lower()
            abs_src = urllib.parse.urljoin(base_url, src).split("?", 1)[0].split("#", 1)[0] if src else ""
            is_nuxt_chunk = bool(
                is_nuxt_app
                and src
                and (
                    WEBPACK_CHUNK_RE.search(abs_src)
                    or any(abs_src.startswith(pref) for pref in nuxt_public_paths)
                )
            )
            is_nuxt_state = bool(
                is_nuxt_app and not src and NUXT_BOOTSTRAP_RE.search(s.get_text() or "")
            )
            # Sem backend/rota real, o boot do Nuxt reescreve o DOM inteiro com sua tela 404 offline;
            # gateways de pagamento/anti-bot também só quebram no modo interações locais.
            if (
                stype == "module"
                or HYDRATION_HINT_RE.search(src)
                or is_nuxt_chunk
                or is_nuxt_state
                or EXTERNAL_GATE_RE.search(src)
            ):
                s.decompose()
                continue
        # Remove atributos de bootstrap de hidratação que disparam erros sem backend
        if s.get("id") in ("__NEXT_DATA__", "__NUXT_DATA__") and opts.js_mode != "full":
            s.decompose()

    # CSP do modo JS Seguro: roda scripts locais de UI, bloqueia rede externa/iframes/forms
    if opts.js_mode == "safe" and soup.head:
        csp = soup.new_tag("meta")
        csp["http-equiv"] = "Content-Security-Policy"
        csp["content"] = SAFE_CSP
        soup.head.insert(0, csp)

    # 3) Pré-coleta de todos os assets de primeiro nível (download paralelo)
    preload: dict[str, tuple[str, str]] = {}

    def enqueue(raw: Optional[str], kind: str):
        if not raw or mgr.skip_url(raw):
            return
        abs_u = urllib.parse.urldefrag(urllib.parse.urljoin(base_url, raw.strip()))[0]
        if abs_u.startswith(("http://", "https://")) and abs_u not in preload:
            preload[abs_u] = (raw, kind)

    for link in soup.find_all("link"):
        href = link.get("href")
        rels = [r.lower() for r in (link.get("rel") or [])]
        if not href:
            continue
        if opts.js_mode != "full" and TRACKER_RE.search(href):
            link.decompose()
            continue
        if any(r in rels for r in ("preconnect", "dns-prefetch", "prefetch", "prerender")):
            # Dicas de rede para o site online: inúteis offline e só geram
            # requisições externas ao abrir o clone.
            link.decompose()
            continue
        if "stylesheet" in rels:
            enqueue(href, "css")
        elif "modulepreload" in rels:
            if opts.include_scripts:
                enqueue(href, "script")
        elif "preload" in rels:
            as_a = (link.get("as") or "").lower()
            if as_a in ("style", "font", "image") or (as_a in ("script", "worker") and opts.include_scripts):
                enqueue(href, {"style": "css", "font": "font", "script": "script", "worker": "script"}.get(as_a, "img"))
            elif as_a in ("video", "audio") and opts.include_media:
                enqueue(href, "media")
        elif any(r in rels for r in ("icon", "shortcut", "apple-touch-icon", "apple-touch-icon-precomposed", "mask-icon")):
            enqueue(href, "img")

    for tag in soup.find_all(["img", "source", "video", "audio", "input", "image", "use", "object", "embed", "script", "track"]):
        name = tag.name.lower()
        if name == "script":
            if opts.include_scripts and tag.get("src"):
                enqueue(tag["src"], "script")
            continue
        if name == "input" and (tag.get("type") or "").lower() != "image":
            continue
        if tag.get("srcset"):
            for u, _ in select_srcset_candidates(split_srcset(tag["srcset"])):
                enqueue(u, "img")
        is_pic_source = name == "source" and tag.parent is not None and tag.parent.name == "picture"
        for attr in ("src", "poster", "href", "xlink:href", "data"):
            val = tag.get(attr)
            if not val:
                continue
            if attr == "data" and name != "object":
                continue
            if name in ("video", "audio", "track", "source") and attr == "src" and not is_pic_source:
                if opts.include_media:
                    enqueue(val, "media")
                continue
            kind = "media" if name in ("video", "audio", "embed") and attr == "src" else "img"
            if name == "object" and attr == "data" and urllib.parse.urlsplit(val).path.lower().endswith(".pdf"):
                kind = "media"
            enqueue(val, kind)

    for meta in soup.find_all("meta"):
        key = (meta.get("property") or meta.get("name") or "").lower()
        if key in ("og:image", "og:image:url", "twitter:image", "twitter:image:src") and meta.get("content"):
            enqueue(meta["content"], "img")

    iframe_infos: list[tuple[object, str, str, str, Optional[str]]] = []
    if opts.iframe_placeholders:
        for fr in soup.find_all("iframe"):
            src = (fr.get("src") or fr.get("data-src") or "").strip()
            if not src or src.startswith(("about:", "data:")):
                fr.decompose()
                continue
            abs_src = urllib.parse.urljoin(base_url, src)
            yt = YOUTUBE_RE.search(abs_src)
            vm = VIMEO_RE.search(abs_src)
            host = urllib.parse.urlsplit(abs_src).netloc.replace("www.", "")
            if yt:
                vid = yt.group(1)
                watch = f"https://www.youtube.com/watch?v={vid}"
                thumb_u = f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg"
                enqueue(thumb_u, "img")
                title = fr.get("title") or "Vídeo do YouTube"
                iframe_infos.append((fr, "youtube", title, watch, thumb_u))
            elif vm:
                title = fr.get("title") or "Vídeo do Vimeo"
                iframe_infos.append((fr, "vimeo", title, abs_src, None))
            elif "google." in host and "maps" in abs_src:
                iframe_infos.append((fr, "maps", fr.get("title") or "Mapa do Google Maps", abs_src, None))
            else:
                title = fr.get("title") or f"Conteúdo externo · {host}"
                iframe_infos.append((fr, "generic", title, abs_src, None))

    for style_tag in soup.find_all("style"):
        css_text = style_tag.get_text()
        if css_text:
            spans = css_comment_spans(css_text)
            for m in [m for m in URL_RE.finditer(css_text) if not any(a <= m.start() < b for a, b in spans)][:80]:
                enqueue(m.group("u"), "auto")
    for tag in soup.find_all(style=True):
        for m in list(URL_RE.finditer(tag["style"]))[:12]:
            enqueue(m.group("u"), "img")

    if preload:
        # Um asset com falha inesperada não pode derrubar a clonagem inteira;
        # cancelamento do usuário, sim, propaga.
        from security import CloneCancelled

        results = await asyncio.gather(
            *(mgr.get(raw, base_url, kind=kind) for raw, kind in preload.values()),
            return_exceptions=True,
        )
        for r in results:
            if isinstance(r, CloneCancelled):
                raise r

    # 4) Reescrita final usando cache resolvido
    for link in list(soup.find_all("link")):
        rels = [r.lower() for r in (link.get("rel") or [])]
        href = link.get("href")
        if not href:
            continue
        link.attrs.pop("integrity", None)
        if "stylesheet" in rels:
            local = await mgr.get(href, base_url, kind="css")
            link["href"] = loc(local, href) or urllib.parse.urljoin(base_url, href)
            link.attrs.pop("crossorigin", None)
        elif "preload" in rels or "modulepreload" in rels:
            as_attr = (link.get("as") or "").lower()
            if "modulepreload" in rels:
                as_attr = "script"
            if as_attr in ("script", "worker") and not opts.include_scripts:
                link.decompose()
                continue
            if as_attr in ("video", "audio") and not opts.include_media:
                link.decompose()
                continue
            if as_attr in ("style", "font", "image", "script", "worker", "video", "audio"):
                kind = {"style": "css", "font": "font", "script": "script", "worker": "script", "video": "media", "audio": "media"}.get(as_attr, "img")
                local = await mgr.get(href, base_url, kind=kind)
                link["href"] = loc(local, href) or urllib.parse.urljoin(base_url, href)
                link.attrs.pop("crossorigin", None)
            elif as_attr in ("fetch", "document", "object", "embed", "track"):
                # Pré-carga de dados/documento não existe offline; manter o href
                # relativo só geraria 404 no clone.
                link.decompose()
                continue
        elif "manifest" in rels:
            link.decompose()
        elif any(r in rels for r in ("icon", "shortcut", "apple-touch-icon", "apple-touch-icon-precomposed", "mask-icon")):
            local = await mgr.get(href, base_url, kind="img")
            link["href"] = loc(local, href) or urllib.parse.urljoin(base_url, href)
            link.attrs.pop("crossorigin", None)
        elif not mgr.skip_url(href):
            link["href"] = urllib.parse.urljoin(base_url, href)

    for tag in soup.find_all(["img", "source", "video", "audio", "input", "image", "use", "object", "embed", "track"]):
        name = tag.name.lower()
        if tag.get("srcset"):
            rewritten_srcset = await _rewrite_srcset(tag["srcset"], base_url, from_dir, mgr)
            if rewritten_srcset:
                tag["srcset"] = rewritten_srcset
            else:
                del tag["srcset"]  # cai no src local em vez de candidato remoto 404
        for lazy_attr in ("data-srcset", "data-lazy-srcset", "data-src", "data-lazy-src", "data-original"):
            tag.attrs.pop(lazy_attr, None)
        tag.attrs.pop("integrity", None)
        tag.attrs.pop("crossorigin", None)
        if name == "input" and (tag.get("type") or "").lower() != "image":
            continue
        is_pic_source = name == "source" and tag.parent is not None and tag.parent.name == "picture"
        for attr in ("src", "poster", "href", "xlink:href", "data"):
            val = tag.get(attr)
            if not val:
                continue
            if attr == "data" and name != "object":
                continue
            if name in ("video", "audio", "track", "source") and attr == "src" and not is_pic_source:
                if opts.include_media:
                    local = await mgr.get(val, base_url, kind="media")
                    if local:
                        tag[attr] = loc(local, val)
                elif name == "track":
                    # Legenda .vtt é pequena e faz parte do conteúdo, mesmo sem mídia
                    local = await mgr.get(val, base_url, kind="media")
                    if local:
                        tag[attr] = loc(local, val)
                    else:
                        tag.attrs.pop(attr, None)
                else:
                    tag.attrs.pop(attr, None)
                continue
            kind = "media" if name in ("video", "audio", "embed") and attr == "src" else "img"
            if name == "object" and attr == "data" and urllib.parse.urlsplit(val).path.lower().endswith(".pdf"):
                kind = "media"
            local = await mgr.get(val, base_url, kind=kind)
            if local:
                tag[attr] = loc(local, val)
            elif attr in ("src", "poster", "href", "xlink:href", "data") and not mgr.skip_url(val) and not val.startswith("#"):
                tag[attr] = urllib.parse.urljoin(base_url, val)

    for meta in soup.find_all("meta"):
        key = (meta.get("property") or meta.get("name") or "").lower()
        if key in ("og:image", "og:image:url", "twitter:image", "twitter:image:src") and meta.get("content"):
            local = await mgr.get(meta["content"], base_url, kind="img")
            meta["content"] = loc(local, meta["content"]) or urllib.parse.urljoin(base_url, meta["content"])

    if opts.include_scripts:
        for s in soup.find_all("script", src=True):
            s.attrs.pop("integrity", None)
            s.attrs.pop("crossorigin", None)
            local = await mgr.get(s["src"], base_url, kind="script")
            s["src"] = loc(local, s["src"]) or urllib.parse.urljoin(base_url, s["src"])

    for style_tag in soup.find_all("style"):
        css_raw = style_tag.get_text()
        if css_raw:
            css = ensure_font_display_swap(css_raw)
            spans = css_comment_spans(css)
            urls = list(dict.fromkeys(
                m.group("u").strip() for m in URL_RE.finditer(css)
                if not mgr.skip_url(m.group("u")) and not any(a <= m.start() < b for a, b in spans)
            ))
            repl = {}
            for idx, u in enumerate(urls):
                local = await mgr.get(u, base_url, kind="auto") if idx < 80 else None
                repl[u] = f'url("{loc(local, u)}")' if local else css_url_fallback(u, base_url)
            if repl or css != css_raw:
                new_css = URL_RE.sub(
                    lambda m: m.group(0) if any(a <= m.start() < b for a, b in spans)
                    else repl.get(m.group("u").strip(), m.group(0)),
                    css,
                )
                style_tag.clear()
                style_tag.append(new_css)

    for tag in soup.find_all(style=True):
        css = tag["style"]
        urls = list(dict.fromkeys(
            m.group("u").strip() for m in URL_RE.finditer(css) if not mgr.skip_url(m.group("u"))
        ))
        repl = {}
        for idx, u in enumerate(urls):
            local = await mgr.get(u, base_url, kind="img") if idx < 12 else None
            repl[u] = f'url("{loc(local, u)}")' if local else css_url_fallback(u, base_url)
        if repl:
            css = URL_RE.sub(
                lambda m: repl.get(m.group("u").strip(), m.group(0)),
                css,
            )
        tag["style"] = css

    if not opts.iframe_placeholders:
        for fr in soup.find_all("iframe"):
            src = (fr.get("src") or fr.get("data-src") or "").strip()
            if src and not src.startswith(("about:", "data:", "#")):
                fr["src"] = urllib.parse.urljoin(base_url, src)
            fr.attrs.pop("data-src", None)

    # Placeholders de iframes são injetados DEPOIS da reescrita de <style>/[style],
    # pois já contêm caminhos locais (assets/...) que não devem ser resolvidos contra base_url.
    for fr, kind, title, link, thumb_u in iframe_infos:
        if not fr.parent:
            continue
        thumb_rel = None
        if thumb_u:
            local = await mgr.get(thumb_u, base_url, kind="img")
            thumb_rel = loc(local)
        fragment = BeautifulSoup(_placeholder_html(kind, title, link, thumb_rel), "lxml")
        div = fragment.find("div")
        if fr.get("width") and str(fr.get("width")).isdigit():
            div["style"] += f"max-width:{fr['width']}px;"
        fr.replace_with(div)
        mgr.stats.iframes_replaced += 1

    # Atributos lazy-load restantes apontam para a URL original (externa ou
    # caminho que não existe no pacote): o src já foi resolvido acima.
    for tag in soup.find_all(True):
        for attr in ("data-src", "data-lazy-src", "data-original",
                     "data-srcset", "data-lazy-srcset"):
            val = tag.get(attr)
            if val and not str(val).strip().startswith(("data:", "blob:", "#")):
                tag.attrs.pop(attr, None)

    # 5) Links internos clonados x externos
    for a in soup.find_all("a", href=True):
        href = a["href"].strip()
        if not href or href.startswith(("javascript:", "mailto:", "tel:", "data:")):
            continue
        if href.startswith("#"):
            continue
        abs_href = urllib.parse.urljoin(base_url, href)
        no_frag, frag = urllib.parse.urldefrag(abs_href)
        norm = normalize_link(no_frag)
        if norm and norm in url_to_local:
            target = rel_url(url_to_local[norm], from_dir)
            a["href"] = f"{target}#{frag}" if frag else target
            a.attrs.pop("target", None)
            a.attrs.pop("rel", None)
        else:
            a["href"] = abs_href
            a["target"] = "_blank"
            a["rel"] = "noopener noreferrer"

    for form in soup.find_all("form"):
        if opts.js_mode == "safe":
            form["onsubmit"] = "return false"
        else:
            action = form.get("action", "").strip()
            form["action"] = urllib.parse.urljoin(base_url, action) if action else page_url
            form["target"] = "_blank"

    stamp = captured_at or time.strftime("%Y-%m-%d %H:%M:%S")
    if soup.html:
        soup.html.insert(0, Comment(
            f"\n  Clonado por CloneAgent em {stamp}\n  Origem: {page_url}\n"
            f"  Modo JS: {opts.js_mode}\n"
        ))

    prefix = "" if html.lstrip().lower().startswith("<!doctype") else "<!DOCTYPE html>\n"
    return prefix + str(soup)
