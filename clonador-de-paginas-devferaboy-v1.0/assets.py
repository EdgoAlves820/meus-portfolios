"""
Download paralelo de assets, cache do navegador, poda de CSS e reescrita recursiva.
"""

from __future__ import annotations

import asyncio
import contextvars
import hashlib
import mimetypes
import os
import posixpath
import re
import urllib.parse
from pathlib import Path
from typing import Callable, Optional

import httpx

from cssopt import ensure_font_display_swap, prune_stylesheet
from models import CloneOptions, CloneStats
from security import CloneCancelled, CloneError, HttpStatusError, is_safe_remote_url, pinned_get, tls_verify_enabled

MAX_FILE_BYTES = 25 * 1024 * 1024       # 25 MB por arquivo
MAX_TOTAL_BYTES = 220 * 1024 * 1024     # 220 MB por clone
# Lojas grandes (ex.: Shopify) referenciam centenas de imagens só num CSS de
# variações/swatches; com 600 o orçamento acabava antes de baixar tudo e o
# restante ficava como recurso externo residual no clone.
MAX_ASSETS = 2000
MAX_CSS_DEPTH = 5
FAILED_ASSETS_CAP = 500                 # lista estruturada p/ "tentar de novo só o que falhou"
TRANSPARENT_GIF_DATA_URI = (
    "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw=="
)

DESKTOP_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/131.0.0.0 Safari/537.36"
)

EXT_BY_MIME = {
    "text/css": ".css",
    "application/javascript": ".js",
    "text/javascript": ".js",
    "application/x-javascript": ".js",
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
    "image/avif": ".avif",
    "image/gif": ".gif",
    "image/svg+xml": ".svg",
    "image/x-icon": ".ico",
    "image/vnd.microsoft.icon": ".ico",
    "image/bmp": ".bmp",
    "font/woff2": ".woff2",
    "font/woff": ".woff",
    "font/ttf": ".ttf",
    "font/otf": ".otf",
    "application/font-woff2": ".woff2",
    "application/font-woff": ".woff",
    "application/x-font-woff": ".woff",
    "application/x-font-ttf": ".ttf",
    "application/vnd.ms-fontobject": ".eot",
    "video/mp4": ".mp4",
    "video/webm": ".webm",
    "audio/mpeg": ".mp3",
    "audio/ogg": ".ogg",
    "text/vtt": ".vtt",
    "application/json": ".json",
    "application/pdf": ".pdf",
}

VALID_EXTS = {
    "css": {".css"},
    "js": {".js", ".mjs"},
    "fonts": {".woff2", ".woff", ".ttf", ".otf", ".eot"},
    "img": {".png", ".jpg", ".jpeg", ".webp", ".avif", ".gif", ".svg", ".ico", ".bmp", ".tif", ".tiff"},
    "media": {".mp4", ".webm", ".mp3", ".ogg", ".wav", ".m4a", ".vtt", ".pdf"},
}
FALLBACK_EXT = {"css": ".css", "js": ".js", "fonts": ".woff2", "img": ".png", "media": ".mp4"}

URL_RE = re.compile(r"""url\(\s*(?P<q>['"]?)(?P<u>.*?)(?P=q)\s*\)""", re.IGNORECASE)
IMPORT_RE = re.compile(
    r"""@import\s+(?:url\(\s*(?P<q1>['"]?)(?P<u1>.*?)(?P=q1)\s*\)|(?P<q2>['"])(?P<u2>.*?)(?P=q2))(?P<media>[^;]*);""",
    re.IGNORECASE,
)
CHARSET_RE = re.compile(r"""@charset\s+(['"]).*?\1\s*;""", re.IGNORECASE)
FILENAMESAFE_RE = re.compile(r"[^A-Za-z0-9._-]+")
# Source maps (.map) não são clonados: manter o comentário gera referência
# local quebrada no validador e 404 no console ao abrir o clone offline.
SOURCEMAP_LINE_RE = re.compile(
    rb"(?m)^[ \t]*//[#@]\s*sourceMappingURL=(?!data:)[^\r\n]*(?:\r?\n|$)"
)
SOURCEMAP_BLOCK_RE = re.compile(
    rb"/\*[#@]\s*sourceMappingURL=(?!data:).*?\*/", re.DOTALL
)


def strip_sourcemaps(data: bytes) -> bytes:
    """Remove comentários sourceMappingURL externos de JS/CSS baixados."""
    if b"sourceMappingURL" not in data:
        return data
    return SOURCEMAP_BLOCK_RE.sub(b"", SOURCEMAP_LINE_RE.sub(b"", data))


def css_url_fallback(raw_url: str, base_url: str) -> str:
    """Token url(...) para um recurso de CSS que não pôde ser baixado.

    Imagens viram um GIF transparente embutido (o clone não chama a rede
    offline) com a URL original num comentário-marcador, para o botão
    "tentar de novo só o que falhou" conseguir restaurar a referência.
    Outros recursos (fontes etc.) são absolutizados: online ainda carregam
    do original, em vez de virarem caminho local quebrado.
    """
    abs_url = urllib.parse.urldefrag(urllib.parse.urljoin(base_url, raw_url.strip()))[0]
    ext = os.path.splitext(urllib.parse.urlsplit(abs_url).path)[1].lower()
    if ext in VALID_EXTS["img"] and "*/" not in abs_url and '"' not in abs_url:
        return (
            f'url("{TRANSPARENT_GIF_DATA_URI}") '
            f"/*cloneagent:recurso-nao-baixado {abs_url}*/"
        )
    return f'url("{abs_url}")'

LogFn = Callable[[str, str], None]

# Pilha de downloads CSS em andamento no contexto atual (detecção de @import cíclico)
_DOWNLOAD_CHAIN: contextvars.ContextVar[tuple[str, ...]] = contextvars.ContextVar(
    "cloneagent_download_chain", default=()
)
_WINDOWS_RESERVED = {"CON", "PRN", "AUX", "NUL"} | {f"COM{i}" for i in range(1, 10)} | {f"LPT{i}" for i in range(1, 10)}


def rel_url(target_rel_path: str, from_dir: str = "") -> str:
    """Caminho relativo POSIX de from_dir (ex.: 'paginas') até target_rel_path (ex.: 'assets/img/a.png')."""
    base = from_dir.strip("/") if from_dir else "."
    return posixpath.relpath(target_rel_path, base or ".")


def css_comment_spans(text: str) -> list[tuple[int, int]]:
    """Intervalos de comentários /* ... */ fora de strings.

    Sem isso, um `@import` apenas COMENTADO no CSS (ex.: Compass/Sass) era
    tratado como import real e gerava download/404 fantasma.
    """
    spans: list[tuple[int, int]] = []
    i, n = 0, len(text)
    while i < n:
        if text.startswith("/*", i):
            end = text.find("*/", i + 2)
            if end == -1:
                spans.append((i, n))
                break
            spans.append((i, end + 2))
            i = end + 2
        elif text[i] in ('"', "'"):
            quote = text[i]
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
        else:
            i += 1
    return spans


def _in_spans(pos: int, spans: list[tuple[int, int]]) -> bool:
    return any(start <= pos < end for start, end in spans)


class AssetManager:
    def __init__(
        self,
        site_dir: Path,
        page_url: str,
        opts: CloneOptions,
        stats: CloneStats,
        log: LogFn,
        progress: Callable[[int, int], None],
        cancel_event: asyncio.Event,
        prefetched: Optional[dict[str, tuple[bytes, str]]] = None,
        css_texts: Optional[dict[str, str]] = None,
        css_used_ranges: Optional[dict[str, list[tuple[int, int]]]] = None,
        dom_matcher: Optional[Callable[[str], bool]] = None,
    ):
        self.site_dir = site_dir
        self.page_url = page_url
        self.opts = opts
        self.stats = stats
        self.log = log
        self.progress = progress
        self.cancel_event = cancel_event
        self.prefetched = prefetched or {}
        self.css_texts = css_texts or {}
        self.css_used_ranges = css_used_ranges or {}
        self.dom_matcher = dom_matcher

        self.cache: dict[str, Optional[str]] = {}
        self.inflight: dict[str, asyncio.Task] = {}
        self.used_names: set[str] = set()
        self.css_seen: set[str] = set()
        self.css_pruned_count = 0
        self.sem = asyncio.Semaphore(12)
        self.host_sems: dict[str, asyncio.Semaphore] = {}
        self.host_cooldown: dict[str, float] = {}
        self._content_hashes: dict[str, str] = {}
        self.discovered = 0
        self.completed = 0
        self._lock = asyncio.Lock()
        self._waiting: dict[asyncio.Task, set[str]] = {}
        self.cycle_urls: set[str] = set()
        self._reserved_bytes = 0
        self._failed_seen: set[str] = set()
        self._limit_warned = False

        self.client = httpx.AsyncClient(
            follow_redirects=False,
            # trust_env=False: variáveis HTTP(S)_PROXY/NO_PROXY do ambiente não podem
            # desviar (nem quebrar) a conexão direta com IP pinning anti-SSRF.
            trust_env=False,
            verify=tls_verify_enabled(),
            timeout=httpx.Timeout(25.0, connect=12.0),
            limits=httpx.Limits(max_connections=24, max_keepalive_connections=10),
        )
        self.base_headers = {
            "User-Agent": DESKTOP_UA,
            "Referer": page_url,
            "Accept": "*/*",
            "Accept-Language": "pt-BR,pt;q=0.9,en;q=0.8",
        }

    async def close(self):
        current = asyncio.current_task()
        pending = [t for t in list(self.inflight.values()) if t is not current and not t.done()]
        for t in pending:
            t.cancel()
        if pending:
            await asyncio.gather(*pending, return_exceptions=True)
        await self.client.aclose()

    def warn(self, msg: str):
        self.stats.failed += 1
        if len(self.stats.warnings) < 30:
            self.stats.warnings.append(msg)

    def _record_failure(self, abs_url: str, raw_url: str, base_url: str, kind: str, error: str):
        """Registra falha estruturada para o botão 'tentar de novo só o que falhou'."""
        if abs_url in self._failed_seen or len(self.stats.failed_assets) >= FAILED_ASSETS_CAP:
            return
        self._failed_seen.add(abs_url)
        self.stats.failed_assets.append({
            "url": abs_url,
            "raw_url": (raw_url or "")[:2000],
            "base_url": (base_url or self.page_url or "")[:2000],
            "kind": kind or "auto",
            "error": str(error or "")[:200],
        })

    @staticmethod
    def skip_url(u: str) -> bool:
        u = (u or "").strip()
        return (
            not u
            or u.startswith(("data:", "blob:", "#", "javascript:", "mailto:", "tel:", "about:"))
        )

    def _unique_rel_path(self, raw_url: str, content_type: str, category: str) -> str:
        parsed = urllib.parse.urlsplit(raw_url)
        base = os.path.basename(urllib.parse.unquote(parsed.path))
        base = FILENAMESAFE_RE.sub("-", base).strip("-.")
        if len(base) > 70:
            stem0, ext0 = os.path.splitext(base)
            base = stem0[:60] + ext0[:10]

        stem, ext = os.path.splitext(base)
        ext = ext.lower()
        mime_main = (content_type or "").split(";")[0].strip().lower()
        allowed = VALID_EXTS.get(category, set())
        if ext not in allowed:
            guessed = EXT_BY_MIME.get(mime_main) or mimetypes.guess_extension(mime_main) or ""
            if guessed == ".jpe":
                guessed = ".jpg"
            ext = guessed if guessed in allowed else FALLBACK_EXT.get(category, ext)
        elif mime_main in ("image/jpeg", "image/jpg") and ext == ".jpeg":
            ext = ".jpg"

        if stem.lower().endswith((".php", ".html", ".htm", ".aspx", ".jsp")):
            stem = os.path.splitext(stem)[0]
        stem = stem.rstrip(". ")
        if not stem:
            stem = "arquivo"
        if stem.upper() in _WINDOWS_RESERVED:
            # CON/AUX/NUL/COM1... são nomes de dispositivo no Windows: escrever
            # "con.png" falha lá. Prefixar mantém o nome reconhecível e gravável.
            stem = f"_{stem}"

        digest = hashlib.sha1(raw_url.encode("utf-8", "ignore")).hexdigest()[:7]
        candidate = f"assets/{category}/{stem}{ext}"
        if candidate.lower() in self.used_names:
            candidate = f"assets/{category}/{stem}-{digest}{ext}"
        counter = 2
        while candidate.lower() in self.used_names:
            candidate = f"assets/{category}/{stem}-{digest}-{counter}{ext}"
            counter += 1
        self.used_names.add(candidate.lower())
        return candidate

    @staticmethod
    def _category_for(kind: str, url: str, content_type: str) -> str:
        if kind in ("css", "script", "font", "media"):
            return {"script": "js", "font": "fonts"}.get(kind, kind)
        if kind == "auto":
            ext = os.path.splitext(urllib.parse.urlsplit(url).path)[1].lower()
            mime = (content_type or "").lower()
            if ext in VALID_EXTS["fonts"] or "font" in mime:
                return "fonts"
            if ext == ".css" or "text/css" in mime:
                return "css"
            if ext in (".mp4", ".webm", ".mp3", ".ogg", ".wav", ".m4a", ".pdf") or mime.startswith(("video/", "audio/")) or mime == "application/pdf":
                return "media"
            if ext in VALID_EXTS["js"] or "javascript" in mime:
                return "js"
        return "img"

    def _bump_stat(self, category: str, size: int):
        if category == "css":
            self.stats.css += 1
        elif category == "fonts":
            self.stats.fonts += 1
        elif category == "js":
            self.stats.scripts += 1
        elif category == "media":
            self.stats.media += 1
        else:
            self.stats.images += 1
        self.stats.total_bytes += size

    def _creates_cycle(self, start_task: asyncio.Task, current: Optional[asyncio.Task]) -> bool:
        """True se aguardar start_task fecharia um ciclo de espera (CSS A <-> B)."""
        if current is None:
            return False
        stack = [start_task]
        seen: set[int] = set()
        while stack:
            task = stack.pop()
            if id(task) in seen:
                continue
            seen.add(id(task))
            for waiting_url in self._waiting.get(task, ()):  # URLs que essa task aguarda
                owner = self.inflight.get(waiting_url)
                if owner is current:
                    return True
                if owner is not None and id(owner) not in seen:
                    stack.append(owner)
        return False

    async def get(self, raw_url: str, base_url: str, kind: str = "auto", depth: int = 0) -> Optional[str]:
        if self.skip_url(raw_url):
            return None
        abs_url = urllib.parse.urldefrag(urllib.parse.urljoin(base_url, raw_url.strip()))[0]
        if not abs_url.startswith(("http://", "https://")) or not is_safe_remote_url(abs_url):
            return None

        if abs_url in self.cache:
            return self.cache[abs_url]
        # @import cíclico (A importa B, B importa A) ou auto-import: pela especificação
        # do CSS o import cíclico é ignorado. Retornar None aqui evita deadlock —
        # aguardar a própria task ancestral travaria a clonagem para sempre.
        if abs_url in _DOWNLOAD_CHAIN.get():
            self.cycle_urls.add(abs_url)
            return None

        async with self._lock:
            if abs_url in self.cache:
                return self.cache[abs_url]
            if abs_url in self.inflight:
                task = self.inflight[abs_url]
            else:
                if self.discovered >= MAX_ASSETS:
                    # Antes isso era silencioso: o recurso ficava externo no
                    # clone sem entrar nos avisos nem na lista de retry.
                    self.cache[abs_url] = None
                    self.stats.failed += 1
                    self._record_failure(
                        abs_url, raw_url, base_url, kind,
                        f"limite de {MAX_ASSETS} arquivos por clone atingido",
                    )
                    if not self._limit_warned:
                        self._limit_warned = True
                        if len(self.stats.warnings) < 30:
                            self.stats.warnings.append(
                                f"Limite de {MAX_ASSETS} arquivos por clone atingido; "
                                "recursos restantes não foram baixados."
                            )
                    return None
                self.discovered += 1
                self.progress(self.completed, self.discovered)
                task = asyncio.create_task(self._download(abs_url, kind, depth, raw_url=raw_url, base_url=base_url))
                self.inflight[abs_url] = task

                def _cleanup(done_task: asyncio.Task, url: str = abs_url):
                    if self.inflight.get(url) is done_task:
                        self.inflight.pop(url, None)

                task.add_done_callback(_cleanup)

        current = asyncio.current_task()
        if task is current or self._creates_cycle(task, current):
            self.cycle_urls.add(abs_url)
            return None
        if current is not None:
            self._waiting.setdefault(current, set()).add(abs_url)
        try:
            # shield: cancelar UM aguardante não cancela o download compartilhado
            # pelos demais (ex.: mesma imagem em várias páginas do mini-site).
            return await asyncio.shield(task)
        finally:
            if current is not None:
                waiting = self._waiting.get(current)
                if waiting is not None:
                    waiting.discard(abs_url)
                    if not waiting:
                        self._waiting.pop(current, None)

    async def _download(self, abs_url: str, kind: str, depth: int, raw_url: str = "", base_url: str = "") -> Optional[str]:
        token = _DOWNLOAD_CHAIN.set(_DOWNLOAD_CHAIN.get() + (abs_url,))
        try:
            return await self._download_inner(abs_url, kind, depth, raw_url=raw_url, base_url=base_url)
        finally:
            _DOWNLOAD_CHAIN.reset(token)

    async def _download_inner(self, abs_url: str, kind: str, depth: int, raw_url: str = "", base_url: str = "") -> Optional[str]:
        if self.cancel_event.is_set():
            raise CloneCancelled()
        if self.stats.total_bytes >= MAX_TOTAL_BYTES or self._reserved_bytes >= MAX_TOTAL_BYTES:
            self.warn(f"Limite total atingido; ignorado: {abs_url[:90]}")
            self._record_failure(abs_url, raw_url, base_url, kind, "limite total de tamanho do clone atingido")
            self.cache[abs_url] = None
            self._tick()
            return None
        ext_hint = os.path.splitext(urllib.parse.urlsplit(abs_url).path)[1].lower()
        if (kind == "script" or (kind == "auto" and ext_hint in VALID_EXTS["js"])) and not self.opts.include_scripts:
            self.cache[abs_url] = None
            self._tick()
            return None
        if (kind == "media" or (kind == "auto" and ext_hint in (".mp4", ".webm", ".mp3", ".ogg", ".wav", ".m4a"))) and not self.opts.include_media and ext_hint != ".vtt":
            self.cache[abs_url] = None
            self._tick()
            return None

        try:
            if abs_url in self.prefetched:
                data, ctype = self.prefetched[abs_url]
                final_url = abs_url
                self.stats.reused_from_browser += 1
            else:
                data, ctype, final_url = await self._fetch_with_retry(abs_url)
        except CloneCancelled:
            raise
        except Exception as exc:
            name = os.path.basename(urllib.parse.urlsplit(abs_url).path) or abs_url[:60]
            self.warn(f"{name}: {exc}")
            self._record_failure(abs_url, raw_url, base_url, kind, exc)
            self.cache[abs_url] = None
            self._tick()
            return None

        category = self._category_for(kind, final_url, ctype)
        if category == "media" and not self.opts.include_media and not urllib.parse.urlsplit(final_url).path.lower().endswith(".vtt"):
            self.cache[abs_url] = None
            self._tick()
            return None
        if category == "js" and not self.opts.include_scripts:
            self.cache[abs_url] = None
            self._tick()
            return None

        mime_main = (ctype or "").split(";")[0].strip().lower()
        if mime_main in ("text/html", "application/xhtml+xml") and category in ("css", "js", "img", "fonts"):
            # Página de erro/desafio anti-bot devolvida no lugar do asset: salvar
            # isso como .css/.png só quebra o clone silenciosamente.
            name = os.path.basename(urllib.parse.urlsplit(abs_url).path) or abs_url[:60]
            self.warn(f"{name}: servidor devolveu HTML em vez do arquivo ({mime_main})")
            self._record_failure(abs_url, raw_url, base_url, kind, f"servidor devolveu HTML ({mime_main})")
            self.cache[abs_url] = None
            self._tick()
            return None
        if category in ("js", "css"):
            data = strip_sourcemaps(data)
        if category != "css" and len(data) >= 1024:
            # Mesmo conteúdo em URLs diferentes (ex.: logo repetida) entra uma
            # vez só no pacote; as demais referências apontam para o mesmo arquivo.
            digest = hashlib.sha256(data).hexdigest()
            existing = self._content_hashes.get(digest)
            if existing:
                self.cache[abs_url] = existing
                self._tick()
                return existing
        if self._reserved_bytes + len(data) > MAX_TOTAL_BYTES and self._reserved_bytes > 0:
            self.warn(f"Limite total atingido; ignorado: {abs_url[:90]}")
            self._record_failure(abs_url, raw_url, base_url, kind, "limite total de tamanho do clone atingido")
            self.cache[abs_url] = None
            self._tick()
            return None
        self._reserved_bytes += len(data)

        effective_kind = "css" if category == "css" else kind
        if effective_kind == "css" and depth <= MAX_CSS_DEPTH and abs_url not in self.css_seen:
            self.css_seen.add(abs_url)
            try:
                encoding = "utf-8"
                m = re.search(r"charset=([\w-]+)", ctype, re.I)
                if not m:
                    m = re.search(rb"@charset\s+[\"']([\w-]+)[\"']", data[:256], re.I)
                if m:
                    candidate = m.group(1).decode("ascii", "ignore") if isinstance(m.group(1), bytes) else m.group(1)
                    try:
                        data.decode(candidate)
                        encoding = candidate
                    except (LookupError, UnicodeDecodeError):
                        pass
                css_text = data.decode(encoding, errors="replace")
                self.stats.css_bytes_before += len(css_text.encode("utf-8"))

                if self.opts.optimize_css:
                    cdp_txt = self.css_texts.get(final_url) or self.css_texts.get(abs_url)
                    ranges = self.css_used_ranges.get(final_url) or self.css_used_ranges.get(abs_url)
                    if cdp_txt and ranges:
                        # Os intervalos do CDP são offsets no texto ORIGINAL do Chromium:
                        # podar depois de remover @charset/injetar font-display deslocaria
                        # todos os offsets e podaria as regras erradas.
                        pruned, applied = prune_stylesheet(
                            cdp_txt,
                            ranges,
                            max_viewport_px=self.opts.viewport_width,
                            dom_matcher=self.dom_matcher,
                        )
                        if applied:
                            css_text = pruned
                            self.css_pruned_count += 1
                css_text = ensure_font_display_swap(CHARSET_RE.sub("", css_text))

                css_text = await self.rewrite_css(css_text, final_url, depth + 1)
                data = css_text.encode("utf-8")
                self.stats.css_bytes_after += len(data)
            except CloneCancelled:
                raise
            except Exception as exc:
                self.log(f"Aviso ao processar CSS: {str(exc)[:100]}", "warn")

        rel_path = self._unique_rel_path(final_url, ctype, category)
        dest = self.site_dir / rel_path
        try:
            dest.parent.mkdir(parents=True, exist_ok=True)
            await asyncio.to_thread(dest.write_bytes, data)
        except OSError as exc:
            self._reserved_bytes = max(0, self._reserved_bytes - len(data))
            self.warn(f"{dest.name}: não foi possível salvar ({exc.strerror or exc})")
            self.cache[abs_url] = None
            self._tick()
            return None

        if category != "css" and len(data) >= 1024:
            self._content_hashes[hashlib.sha256(data).hexdigest()] = rel_path
        self._bump_stat(category, len(data))
        self.cache[abs_url] = rel_path
        self._tick()
        return rel_path

    async def _fetch_with_retry(self, abs_url: str) -> tuple[bytes, str, str]:
        host = (urllib.parse.urlsplit(abs_url).hostname or "").lower()
        headers = dict(self.base_headers)
        headers["Referer"] = self.page_url

        async with self.sem:
            host_sem = self.host_sems.setdefault(host, asyncio.Semaphore(4))
            async with host_sem:
                last_exc: Exception = RuntimeError("falha de rede")
                # 429/503 merecem mais tentativas espaçadas (rate limit de CDN
                # costuma liberar em segundos); outros erros, 3 tentativas.
                for attempt in range(5):
                    if self.cancel_event.is_set():
                        raise CloneCancelled()
                    # Cooldown compartilhado: se outro asset do mesmo host
                    # tomou 429, todos esperam em vez de martelar o servidor.
                    wait = self.host_cooldown.get(host, 0.0) - asyncio.get_event_loop().time()
                    if wait > 0:
                        await asyncio.sleep(min(wait, 20.0))
                    try:
                        return await pinned_get(
                            self.client,
                            abs_url,
                            headers=headers,
                            max_bytes=MAX_FILE_BYTES,
                            timeout=25.0,
                        )
                    except (CloneCancelled, CloneError):
                        raise
                    except HttpStatusError as exc:
                        last_exc = exc
                        if exc.status in (429, 503):
                            delay = exc.retry_after if exc.retry_after is not None else min(2.0 * (2 ** attempt), 16.0)
                            delay = max(1.0, min(delay, 20.0))
                            self.host_cooldown[host] = asyncio.get_event_loop().time() + delay
                            if attempt < 4:
                                continue  # a espera acontece no topo do loop (cooldown)
                            raise ValueError(
                                f"HTTP {exc.status} (limite de requisições do servidor; "
                                "tentamos de novo com espera — use 'tentar de novo só o que falhou' daqui a pouco)"
                            ) from exc
                        if attempt < 2 and exc.status in (408, 500, 502, 504):
                            await asyncio.sleep(1.0 + attempt * 1.5)
                            continue
                        raise
                    except ValueError as exc:
                        last_exc = exc
                        if attempt < 2 and any(code in str(exc) for code in ("HTTP 408", "HTTP 500", "HTTP 502", "HTTP 504")):
                            await asyncio.sleep(1.0 + attempt * 1.5)
                            continue
                        raise
                    except Exception as exc:
                        last_exc = exc
                        if attempt < 2:
                            await asyncio.sleep(0.8 + attempt)
                            continue
                        raise
                raise last_exc

    async def rewrite_css(self, css_text: str, css_base_url: str, depth: int) -> str:
        from_dir = "assets/css"

        comment_spans = css_comment_spans(css_text)
        imports: list[tuple[str, str, str]] = []
        for m in IMPORT_RE.finditer(css_text):
            if _in_spans(m.start(), comment_spans):
                continue
            u = m.group("u1") if m.group("u1") is not None else m.group("u2")
            imports.append((m.group(0), u, (m.group("media") or "").strip()))

        imported_local_refs: set[str] = set()
        import_replacements: dict[str, str] = {}
        for whole, u, media in imports:
            if depth > MAX_CSS_DEPTH or self.skip_url(u) or whole in import_replacements:
                continue
            local = await self.get(u, css_base_url, kind="css", depth=depth)
            if local:
                rel = rel_url(local, from_dir)
                imported_local_refs.add(rel)
                tail = f" {media}" if media else ""
                import_replacements[whole] = f'@import url("{rel}"){tail};'
            else:
                abs_u = urllib.parse.urldefrag(urllib.parse.urljoin(css_base_url, u.strip()))[0]
                if abs_u in self.cycle_urls:
                    import_replacements[whole] = "/* @import cíclico removido pelo CloneAgent */"
                elif not self.skip_url(u):
                    # @import relativo que falhou viraria caminho local quebrado;
                    # absolutizado, pelo menos carrega do original quando online.
                    tail = f" {media}" if media else ""
                    import_replacements[whole] = f'@import url("{abs_u}"){tail};'
        if import_replacements:
            spans_before = css_comment_spans(css_text)
            css_text = IMPORT_RE.sub(
                lambda m: m.group(0) if _in_spans(m.start(), spans_before) else import_replacements.get(m.group(0), m.group(0)),
                css_text,
            )

        url_spans = css_comment_spans(css_text)
        urls = list(dict.fromkeys(
            m.group("u").strip() for m in URL_RE.finditer(css_text) if not _in_spans(m.start(), url_spans)
        ))
        replacements: dict[str, str] = {}
        fallbacks: dict[str, str] = {}
        tasks = []
        valid_urls = []
        for u in urls:
            if self.skip_url(u) or u in imported_local_refs:
                # Já é o caminho local de um @import reescrito acima: não tentar
                # baixar "tema-abc123.css" do servidor original (404 fantasma).
                continue
            ext = os.path.splitext(urllib.parse.urlsplit(u).path)[1].lower()
            kind = "font" if ext in VALID_EXTS["fonts"] else "auto"
            valid_urls.append(u)
            tasks.append(self.get(u, css_base_url, kind=kind, depth=depth))

        if tasks:
            results = await asyncio.gather(*tasks, return_exceptions=True)
            for r in results:
                if isinstance(r, CloneCancelled):
                    raise r
            results = [None if isinstance(r, BaseException) else r for r in results]
            for u, local in zip(valid_urls, results):
                if local:
                    replacements[u] = rel_url(local, from_dir)
                else:
                    # Não baixou (falha/limite): imagem vira placeholder
                    # embutido p/ o clone não depender de rede offline;
                    # o restante é absolutizado (ver css_url_fallback).
                    fallbacks[u] = css_url_fallback(u, css_base_url)

        if not replacements and not fallbacks:
            return css_text

        spans_before = css_comment_spans(css_text)

        def sub(m: re.Match) -> str:
            if _in_spans(m.start(), spans_before):
                return m.group(0)
            u = m.group("u").strip()
            if u in replacements:
                return f'url("{replacements[u]}")'
            if u in fallbacks:
                return fallbacks[u]
            return m.group(0)

        return URL_RE.sub(sub, css_text)

    def _tick(self):
        self.completed += 1
        self.progress(self.completed, self.discovered)
