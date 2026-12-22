"""Validador automático pós-clone do CloneAgent.

O validador roda sobre o pacote já gerado (pasta ``site/``) e nunca derruba um
clone pronto: qualquer falha interna vira relatório parcial/aviso.

Ele combina três verificações independentes:

1. **Estática** — referências locais/externas em HTML, CSS e SVG
   (``src``/``href``/``srcset``/``poster``/``url()``/``@import`` etc.).
2. **Navegador offline** — abre o clone via ``file://`` no Chromium com rede
   externa bloqueada, coletando erros de console, ``pageerror``, falhas
   locais e tentativas de requisição externa.
3. **Visual** — compara screenshots desktop/mobile do original com o clone
   quando há captura original comparável; sem base comparável, registra a
   indisponibilidade em vez de inventar um diff.

A nota (0–100) é transparente: começa em 100 e aplica descontos com tetos,
listados no relatório em ``descontos`` e ``formula``.
"""

from __future__ import annotations

import base64
import posixpath
import re
import struct
import time
import urllib.parse
from pathlib import Path
from typing import Callable, Optional

from bs4 import BeautifulSoup

from assets import css_comment_spans
from htmlproc import split_srcset

LogFn = Callable[[str, str], None]

MAX_SCAN_FILES = 2000
MAX_TEXT_BYTES = 10 * 1024 * 1024
MAX_ISSUES = 100
MAX_BROWSER_PAGES = 5
DEFAULT_BROWSER_TIMEOUT = 30.0

_CSS_URL_RE = re.compile(r"""url\(\s*(?P<q>['"]?)(?P<u>.*?)(?P=q)\s*\)""", re.IGNORECASE)
_CSS_IMPORT_RE = re.compile(
    r"""@import\s+(?:url\(\s*(?P<q1>['"]?)(?P<u1>.*?)(?P=q1)\s*\)|(?P<q2>['"])(?P<u2>.*?)(?P=q2))""",
    re.IGNORECASE,
)
_SVG_HREF_RE = re.compile(r"""(?:xlink:href|href)\s*=\s*(['"])(.*?)\1""", re.IGNORECASE)
_SOURCEMAP_RE = re.compile(r"""sourceMappingURL=([^\s'"]+)""")
_SECRET_RE = re.compile(
    r"((?:token|api[_-]?key|password|passwd|secret|authorization|cookie)\s*[:=]\s*)[^\s,;]+",
    re.IGNORECASE,
)
_URL_IN_TEXT_RE = re.compile(r"https?://[^\s'\"<>]+", re.IGNORECASE)

FORMULA = [
    "Nota inicial: 100.",
    "Referência local quebrada: -8 cada (teto -40).",
    "Link interno quebrado: -4 cada (teto -20).",
    "Recurso externo residual único: -3 cada (teto -15).",
    "Erro de console/pageerror único: -4 cada (teto -16); aviso de console: -1 cada (teto -5).",
    "Asset que falhou no download: -2 cada (teto -10).",
    "Diferença visual: -(100 - similaridade média) x 0,30 (teto -15), só quando há captura comparável.",
    "Falha ao gerar/validar o arquivo único solicitado: -10.",
    "Sem verificação no navegador (ou validação parcial), a nota máxima é 89.",
    "Status: 90-100 aprovado; 70-89 atenção; abaixo de 70 reprovado.",
]


def _sanitize_ref(ref: str) -> str:
    """Remove query/fragmento de URLs externas (podem conter tokens) e limita o tamanho."""
    ref = (ref or "").strip()
    if ref.lower().startswith(("http://", "https://", "//")):
        try:
            p = urllib.parse.urlsplit(ref if not ref.startswith("//") else "https:" + ref)
            ref = urllib.parse.urlunsplit((p.scheme, p.netloc, p.path, "", ""))
        except ValueError:
            ref = ref.split("?", 1)[0].split("#", 1)[0]
    return ref[:240]


def _sanitize_text(text: str, limit: int = 300) -> str:
    text = _URL_IN_TEXT_RE.sub(lambda m: _sanitize_ref(m.group(0)), str(text or ""))
    text = _SECRET_RE.sub(r"\1***", text)
    return " ".join(text.split())[:limit]


class _Collector:
    def __init__(self, site_root: Optional[Path]):
        self.site_root = site_root.resolve() if site_root else None
        self.counts = {
            "arquivos_html": 0,
            "arquivos_css": 0,
            "arquivos_svg": 0,
            "referencias_total": 0,
            "referencias_locais_ok": 0,
            "referencias_quebradas": 0,
            "links_internos_quebrados": 0,
            "recursos_externos": 0,
            "links_externos": 0,
            "referencias_embutidas": 0,
        }
        self.issues: list[dict] = []
        self._issue_keys: set[tuple] = set()
        self.external_resources: set[str] = set()

    def issue(self, tipo: str, severidade: str, arquivo: str, referencia: str, detalhe: str):
        referencia = _sanitize_ref(referencia)
        key = (tipo, arquivo, referencia)
        if key in self._issue_keys:
            return
        self._issue_keys.add(key)
        if tipo == "referencia_quebrada":
            self.counts["referencias_quebradas"] += 1
        elif tipo == "link_interno_quebrado":
            self.counts["links_internos_quebrados"] += 1
        if len(self.issues) < MAX_ISSUES:
            self.issues.append({
                "tipo": tipo,
                "severidade": severidade,
                "arquivo": arquivo,
                "referencia": referencia,
                "detalhe": detalhe,
            })

    def external(self, arquivo: str, referencia: str, detalhe: str, severidade: str = "media"):
        clean = _sanitize_ref(referencia)
        if clean not in self.external_resources:
            self.external_resources.add(clean)
            self.counts["recursos_externos"] = len(self.external_resources)
        self.issue("recurso_externo", severidade, arquivo, clean, detalhe)

    def check_ref(self, ref: str, arquivo: str, base_dir_rel: str, kind: str = "resource"):
        """kind: resource | link | iframe | form | hint"""
        ref = (ref or "").strip()
        if not ref or ref.startswith(("#", "javascript:", "mailto:", "tel:", "sms:", "about:", "blob:")):
            return
        self.counts["referencias_total"] += 1
        low = ref.lower()
        if low.startswith("data:"):
            self.counts["referencias_embutidas"] += 1
            return
        if low.startswith(("http://", "https://", "//")):
            if kind == "link":
                self.counts["links_externos"] += 1
            elif kind == "form":
                self.issue("formulario_externo", "baixa", arquivo, ref,
                           "Formulário aponta para fora do clone; o envio não funciona offline.")
            elif kind == "hint":
                self.external(arquivo, ref, "Dica de rede externa residual (preconnect/dns-prefetch).", "baixa")
            elif kind == "iframe":
                self.external(arquivo, ref, "Iframe externo residual; conteúdo não faz parte do clone offline.")
            else:
                self.external(arquivo, ref, "Recurso externo residual; o clone depende de rede para este item.")
            return

        # Referência local
        clean = urllib.parse.unquote(urllib.parse.urlsplit(ref).path)
        if not clean:
            return
        if self.site_root is None:
            # Arquivo único: qualquer referência local é um arquivo que não viajou junto.
            if kind == "link":
                self.issue("link_interno_quebrado", "media", arquivo, ref,
                           "Link local dentro do arquivo único; a página de destino não está embutida.")
            else:
                self.issue("referencia_quebrada", "alta", arquivo, ref,
                           "Referência local não embutida no arquivo único.")
            return

        if clean.startswith("/"):
            rel = posixpath.normpath(clean.lstrip("/"))
        else:
            rel = posixpath.normpath(posixpath.join(base_dir_rel, clean)) if base_dir_rel else posixpath.normpath(clean)
        if rel == ".":
            rel = "index.html"
        target = (self.site_root / rel).resolve()
        if target != self.site_root and self.site_root not in target.parents:
            self.issue("referencia_quebrada", "alta", arquivo, ref,
                       "Referência local aponta para fora do pacote do clone.")
            return
        exists = target.is_file() or (target.is_dir() and (target / "index.html").is_file())
        if exists:
            self.counts["referencias_locais_ok"] += 1
        elif kind == "link":
            self.issue("link_interno_quebrado", "media", arquivo, ref,
                       f"Página interna não encontrada no pacote: {rel}")
        else:
            self.issue("referencia_quebrada", "alta", arquivo, ref,
                       f"Arquivo local não encontrado no pacote: {rel}")


def _scan_css(css_text: str, arquivo: str, base_dir_rel: str, col: _Collector):
    spans = css_comment_spans(css_text)

    def in_comment(pos: int) -> bool:
        return any(a <= pos < b for a, b in spans)

    import_starts = set()
    for m in _CSS_IMPORT_RE.finditer(css_text):
        if in_comment(m.start()):
            continue
        import_starts.add(m.start())
        col.check_ref(m.group("u1") or m.group("u2") or "", arquivo, base_dir_rel, "resource")
    for m in _CSS_URL_RE.finditer(css_text):
        if in_comment(m.start()):
            continue
        # url() que faz parte de um @import já foi contado acima
        prefix = css_text[max(0, m.start() - 12):m.start()].lower()
        if "@import" in prefix:
            continue
        col.check_ref(m.group("u") or "", arquivo, base_dir_rel, "resource")


def _scan_html(html_text: str, arquivo: str, base_dir_rel: str, col: _Collector):
    soup = BeautifulSoup(html_text, "lxml")

    for tag in soup.find_all(True):
        name = (tag.name or "").lower()
        if name == "a" or name == "area":
            if tag.get("href"):
                col.check_ref(tag["href"], arquivo, base_dir_rel, "link")
        elif name == "link" and tag.get("href"):
            rels = [r.lower() for r in (tag.get("rel") or [])]
            kind = "hint" if any(r in rels for r in ("preconnect", "dns-prefetch")) else "resource"
            col.check_ref(tag["href"], arquivo, base_dir_rel, kind)
        elif name == "iframe":
            src = tag.get("src") or tag.get("data-src")
            if src:
                col.check_ref(src, arquivo, base_dir_rel, "iframe")
        elif name == "form":
            if tag.get("action"):
                col.check_ref(tag["action"], arquivo, base_dir_rel, "form")
        elif name == "object":
            if tag.get("data"):
                col.check_ref(tag["data"], arquivo, base_dir_rel, "resource")
        elif name in ("use", "image"):
            for attr in ("href", "xlink:href"):
                if tag.get(attr):
                    col.check_ref(tag[attr], arquivo, base_dir_rel, "resource")
        elif name == "meta":
            key = (tag.get("property") or tag.get("name") or "").lower()
            if key in ("og:image", "og:image:url", "twitter:image", "twitter:image:src") and tag.get("content"):
                col.check_ref(tag["content"], arquivo, base_dir_rel, "resource")
            if (tag.get("http-equiv") or "").lower() == "refresh" and tag.get("content"):
                m = re.search(r"url\s*=\s*(.+)$", tag["content"], re.IGNORECASE)
                if m:
                    col.check_ref(m.group(1).strip(" '\""), arquivo, base_dir_rel, "link")

        # Atributos de recurso genéricos (img/script/source/video/audio/track/embed/input...)
        if name not in ("a", "area", "link", "iframe", "form"):
            for attr in ("src", "poster", "background"):
                if tag.get(attr):
                    col.check_ref(tag[attr], arquivo, base_dir_rel, "resource")
            for attr in ("data-src", "data-lazy-src", "data-original"):
                if tag.get(attr):
                    col.check_ref(tag[attr], arquivo, base_dir_rel, "resource")
        for attr in ("srcset", "data-srcset", "data-lazy-srcset"):
            if tag.get(attr):
                for url, _desc in split_srcset(tag[attr]):
                    col.check_ref(url, arquivo, base_dir_rel, "resource")
        if tag.get("style"):
            _scan_css(tag["style"], arquivo, base_dir_rel, col)

    for style_tag in soup.find_all("style"):
        css = style_tag.get_text()
        if css:
            _scan_css(css, arquivo, base_dir_rel, col)


def validate_static(site_dir: Path) -> dict:
    """Varre HTML/CSS/SVG do pacote e devolve contagens + problemas."""
    site_dir = Path(site_dir)
    col = _Collector(site_dir)
    files = [p for p in sorted(site_dir.rglob("*")) if p.is_file()]
    scanned = 0
    for path in files:
        if scanned >= MAX_SCAN_FILES:
            break
        suffix = path.suffix.lower()
        if suffix not in (".html", ".htm", ".css", ".svg", ".js", ".mjs"):
            continue
        try:
            if path.stat().st_size > MAX_TEXT_BYTES:
                continue
            text = path.read_text("utf-8", errors="replace")
        except OSError:
            continue
        rel = path.relative_to(site_dir).as_posix()
        base_dir_rel = posixpath.dirname(rel)
        scanned += 1
        if suffix in (".html", ".htm"):
            col.counts["arquivos_html"] += 1
            _scan_html(text, rel, base_dir_rel, col)
        elif suffix == ".css":
            col.counts["arquivos_css"] += 1
            _scan_css(text, rel, base_dir_rel, col)
        elif suffix == ".svg":
            col.counts["arquivos_svg"] += 1
            for m in _SVG_HREF_RE.finditer(text):
                col.check_ref(m.group(2), rel, base_dir_rel, "resource")
            _scan_css(text, rel, base_dir_rel, col)
        elif suffix in (".js", ".mjs"):
            for m in _SOURCEMAP_RE.finditer(text):
                ref = m.group(1)
                if not ref.startswith(("data:", "http://", "https://", "//")):
                    col.check_ref(ref, rel, base_dir_rel, "resource")
    return {
        "contagens": col.counts,
        "problemas": col.issues,
        "recursos_externos": sorted(col.external_resources),
        "arquivos_varridos": scanned,
    }


def validate_single_content(content: bytes) -> dict:
    """Valida o HTML único gerado: referências locais = não embutidas."""
    col = _Collector(None)
    col.counts["arquivos_html"] = 1
    _scan_html(content.decode("utf-8", errors="replace"), "arquivo-unico.html", "", col)
    return {
        "contagens": col.counts,
        "problemas": col.issues,
        "recursos_externos": sorted(col.external_resources),
        "tamanho_bytes": len(content),
    }


def image_dimensions(data: Optional[bytes]) -> Optional[tuple[int, int]]:
    """Lê dimensões de PNG/JPEG/GIF/WebP sem dependências externas."""
    if not data or len(data) < 10:
        return None
    try:
        if len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n" and data[12:16] == b"IHDR":
            w, h = struct.unpack(">II", data[16:24])
            return int(w), int(h)
        if data[:6] in (b"GIF87a", b"GIF89a"):
            w, h = struct.unpack("<HH", data[6:10])
            return int(w), int(h)
        if data[:2] == b"\xff\xd8":  # JPEG: procura SOF0/SOF2
            i = 2
            while i + 9 < len(data):
                if data[i] != 0xFF:
                    i += 1
                    continue
                marker = data[i + 1]
                if marker in (0xC0, 0xC1, 0xC2):
                    h, w = struct.unpack(">HH", data[i + 5:i + 9])
                    return int(w), int(h)
                if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
                    i += 2
                    continue
                seg_len = struct.unpack(">H", data[i + 2:i + 4])[0]
                i += 2 + seg_len
            return None
        if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
            chunk = data[12:16]
            if chunk == b"VP8X" and len(data) >= 30:
                w = int.from_bytes(data[24:27], "little") + 1
                h = int.from_bytes(data[27:30], "little") + 1
                return w, h
            if chunk == b"VP8L" and len(data) >= 25:
                bits = int.from_bytes(data[21:25], "little")
                return (bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1
            if chunk == b"VP8 " and len(data) >= 30:
                w = struct.unpack("<H", data[26:28])[0] & 0x3FFF
                h = struct.unpack("<H", data[28:30])[0] & 0x3FFF
                return w, h
    except Exception:
        return None
    return None


def _mime_for_image(data: bytes) -> str:
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png"
    if data[:2] == b"\xff\xd8":
        return "image/jpeg"
    if data[:4] == b"RIFF":
        return "image/webp"
    if data[:6] in (b"GIF87a", b"GIF89a"):
        return "image/gif"
    return "image/png"


_DIFF_JS = """
async ({a, b}) => {
  const load = (src) => new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = reject;
    img.src = src;
  });
  const [ia, ib] = await Promise.all([load(a), load(b)]);
  const wa = ia.naturalWidth, ha = ia.naturalHeight;
  const wb = ib.naturalWidth, hb = ib.naturalHeight;
  if (!wa || !ha || !wb || !hb) return {comparavel: false, motivo: 'imagem sem dimensoes'};
  const dw = Math.abs(wa - wb) / Math.max(wa, wb);
  const dh = Math.abs(ha - hb) / Math.max(ha, hb);
  if (dw > 0.02 || dh > 0.02) {
    return {comparavel: false, motivo: `dimensoes diferentes (${wa}x${ha} vs ${wb}x${hb})`,
            original: [wa, ha], clone: [wb, hb]};
  }
  const W = Math.min(360, wa);
  const H = Math.max(1, Math.round(W * ha / wa));
  const draw = (img) => {
    const c = document.createElement('canvas');
    c.width = W; c.height = H;
    const ctx = c.getContext('2d', {willReadFrequently: true});
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, W, H);
    ctx.drawImage(img, 0, 0, W, H);
    return ctx.getImageData(0, 0, W, H).data;
  };
  const da = draw(ia), db = draw(ib);
  let sum = 0, diffPixels = 0;
  const total = W * H;
  for (let i = 0; i < da.length; i += 4) {
    const d = (Math.abs(da[i] - db[i]) + Math.abs(da[i+1] - db[i+1]) + Math.abs(da[i+2] - db[i+2])) / 3;
    sum += d;
    if (d > 24) diffPixels += 1;
  }
  const mean = sum / total;
  const pct = diffPixels / total * 100;
  const similarity = Math.max(0, Math.min(100, 100 - mean * 1.2 - pct * 0.35));
  return {comparavel: true, similaridade: Math.round(similarity * 10) / 10,
          diferenca_media: Math.round(mean * 10) / 10,
          pixels_diferentes_pct: Math.round(pct * 10) / 10,
          original: [wa, ha], clone: [wb, hb]};
}
"""



_SETTLE_JS = """
async () => {
  // Congela animações/transições no estado final (igual à captura do
  // original) para a comparação não punir reveal/animação em andamento.
  const st = document.createElement('style');
  st.textContent = '*,*::before,*::after{animation-duration:.001s!important;animation-delay:0s!important;animation-iteration-count:1!important;transition-duration:0s!important;transition-delay:0s!important;scroll-behavior:auto!important}';
  document.head.appendChild(st);
  try { await document.fonts.ready; } catch (e) {}
  // Rola a página inteira para disparar reveals/lazy e volta ao topo.
  const h = Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0);
  const step = Math.max(400, window.innerHeight);
  for (let y = 0; y < h; y += step) {
    window.scrollTo(0, y);
    await new Promise(r => setTimeout(r, 60));
  }
  window.scrollTo(0, 0);
  await new Promise(r => setTimeout(r, 250));
  // Espera imagens da viewport terminarem (com teto).
  const imgs = [...document.images].filter(i => !i.complete);
  if (imgs.length) {
    await Promise.race([
      Promise.all(imgs.map(i => new Promise(r => { i.onload = i.onerror = r; }))),
      new Promise(r => setTimeout(r, 1500)),
    ]);
  }
  window.scrollTo(0, 0);
}
"""


def _browser_validation(
    site_dir: Path,
    page_files: list[str],
    original_shots: dict[str, Optional[bytes]],
    single_path: Optional[Path],
    timeout_seconds: float,
) -> tuple[dict, dict]:
    """Abre o clone offline no Chromium. Retorna (seção navegador, seção visual)."""
    deadline = time.monotonic() + timeout_seconds
    browser_info: dict = {
        "executado": False,
        "parcial": False,
        "paginas_verificadas": [],
        "erros_console": [],
        "avisos_console": [],
        "erros_pagina": [],
        "requisicoes_externas": [],
        "falhas_locais": [],
        "motivo_indisponivel": None,
    }
    visual: dict = {
        "desktop": {"comparavel": False, "motivo": "sem captura original desktop comparável"},
        "mobile": {"comparavel": False, "motivo": "sem captura original mobile comparável"},
    }
    try:
        from playwright.sync_api import sync_playwright
    except Exception as exc:
        browser_info["motivo_indisponivel"] = f"Playwright indisponível: {_sanitize_text(str(exc), 120)}"
        return browser_info, visual

    console_errors: dict[str, dict] = {}
    console_warnings: dict[str, dict] = {}
    page_errors: dict[str, dict] = {}
    external_requests: set[str] = set()
    local_failures: dict[str, dict] = {}
    clone_shots: dict[str, bytes] = {}

    def add_unique(store: dict, key: str, item: dict):
        if key not in store and len(store) < 50:
            store[key] = item

    desktop_dims = image_dimensions(original_shots.get("desktop"))
    if desktop_dims and 320 <= desktop_dims[0] <= 2560 and 320 <= desktop_dims[1] <= 1600:
        desktop_viewport = {"width": desktop_dims[0], "height": desktop_dims[1]}
    else:
        desktop_viewport = {"width": 1440, "height": 900}
    mobile_dims = image_dimensions(original_shots.get("mobile"))
    if mobile_dims and 300 <= mobile_dims[0] <= 800 and 400 <= mobile_dims[1] <= 1400:
        mobile_viewport = {"width": mobile_dims[0], "height": mobile_dims[1]}
    else:
        mobile_viewport = {"width": 390, "height": 844}

    checks: list[tuple[str, Path, dict, Optional[str]]] = []
    pages = [p for p in (page_files or ["index.html"]) if p][:MAX_BROWSER_PAGES]
    if pages:
        checks.append((f"{pages[0]} (desktop)", site_dir / pages[0], desktop_viewport, "desktop"))
        checks.append((f"{pages[0]} (mobile)", site_dir / pages[0], mobile_viewport, "mobile"))
        for extra in pages[1:]:
            checks.append((f"{extra} (desktop)", site_dir / extra, desktop_viewport, None))
    if single_path is not None:
        checks.append(("arquivo-unico.html (desktop)", single_path, desktop_viewport, None))

    try:
        with sync_playwright() as p:
            browser = p.chromium.launch(args=["--no-sandbox", "--disable-dev-shm-usage"])
            try:
                for label, target, viewport, shot_key in checks:
                    if time.monotonic() > deadline:
                        browser_info["parcial"] = True
                        browser_info["motivo_indisponivel"] = "tempo limite da validação no navegador atingido"
                        break
                    if not target.is_file():
                        add_unique(local_failures, label, {
                            "pagina": label, "referencia": target.name,
                            "detalhe": "Página do clone não encontrada para abrir no navegador.",
                        })
                        continue
                    context = browser.new_context(viewport=viewport, device_scale_factor=1, reduced_motion="reduce")
                    page = context.new_page()

                    def on_console(msg, _label=label):
                        text = _sanitize_text(msg.text)
                        if not text:
                            return
                        if msg.type == "error":
                            add_unique(console_errors, text, {"pagina": _label, "mensagem": text})
                        elif msg.type == "warning":
                            add_unique(console_warnings, text, {"pagina": _label, "mensagem": text})

                    def on_pageerror(err, _label=label):
                        text = _sanitize_text(str(err))
                        if text:
                            add_unique(page_errors, text, {"pagina": _label, "mensagem": text})

                    def on_request_failed(req, _label=label):
                        url = req.url or ""
                        if url.startswith("file://"):
                            ref = _sanitize_ref(urllib.parse.unquote(urllib.parse.urlsplit(url).path))
                            failure = ""
                            try:
                                failure = req.failure or ""
                            except Exception:
                                pass
                            add_unique(local_failures, f"{_label}|{ref}", {
                                "pagina": _label, "referencia": ref,
                                "detalhe": _sanitize_text(failure or "falha ao carregar recurso local"),
                            })

                    def route_handler(route):
                        url = route.request.url or ""
                        if url.lower().startswith(("http://", "https://", "ws://", "wss://")):
                            external_requests.add(_sanitize_ref(url))
                            return route.abort()
                        return route.continue_()

                    page.on("console", on_console)
                    page.on("pageerror", on_pageerror)
                    page.on("requestfailed", on_request_failed)
                    page.route("**/*", route_handler)
                    try:
                        remaining_ms = max(1500, int((deadline - time.monotonic()) * 1000))
                        page.goto(target.resolve().as_uri(), wait_until="load",
                                  timeout=min(10000, remaining_ms))
                        if shot_key:
                            # Medição justa: mesmo estado final do original
                            # (animações congeladas, reveals disparados,
                            # fontes/imagens assentadas) antes do screenshot.
                            try:
                                page.evaluate(_SETTLE_JS)
                            except Exception:
                                page.wait_for_timeout(600)
                        else:
                            page.wait_for_timeout(600)
                        browser_info["paginas_verificadas"].append(label)
                        if shot_key:
                            try:
                                clone_shots[shot_key] = page.screenshot(type="png", full_page=False)
                            except Exception:
                                pass
                    except Exception as exc:
                        browser_info["parcial"] = True
                        add_unique(local_failures, f"{label}|goto", {
                            "pagina": label, "referencia": target.name,
                            "detalhe": _sanitize_text(f"falha ao abrir no navegador: {str(exc).splitlines()[0]}"),
                        })
                    finally:
                        context.close()

                # Comparação visual usando o próprio Chromium para decodificar as imagens
                for key in ("desktop", "mobile"):
                    original = original_shots.get(key)
                    clone = clone_shots.get(key)
                    if not original:
                        visual[key] = {"comparavel": False,
                                       "motivo": f"sem captura original {key} (modo rápido, importação ou referência desativada)"}
                        continue
                    if not clone:
                        visual[key] = {"comparavel": False,
                                       "motivo": f"não foi possível capturar o clone em {key}"}
                        continue
                    if time.monotonic() > deadline:
                        visual[key] = {"comparavel": False, "motivo": "tempo limite da validação atingido"}
                        browser_info["parcial"] = True
                        continue
                    try:
                        ctx = browser.new_context()
                        pg = ctx.new_page()
                        pg.goto("about:blank")
                        result = pg.evaluate(_DIFF_JS, {
                            "a": f"data:{_mime_for_image(original)};base64,{base64.b64encode(original).decode('ascii')}",
                            "b": f"data:image/png;base64,{base64.b64encode(clone).decode('ascii')}",
                        })
                        ctx.close()
                        if isinstance(result, dict) and result.get("comparavel"):
                            visual[key] = {
                                "comparavel": True,
                                "similaridade": result.get("similaridade"),
                                "diferenca_media": result.get("diferenca_media"),
                                "pixels_diferentes_pct": result.get("pixels_diferentes_pct"),
                                "dimensoes_original": result.get("original"),
                                "dimensoes_clone": result.get("clone"),
                            }
                        else:
                            motivo = (result or {}).get("motivo") or "capturas não comparáveis"
                            visual[key] = {"comparavel": False, "motivo": _sanitize_text(motivo, 160)}
                    except Exception as exc:
                        visual[key] = {"comparavel": False,
                                       "motivo": _sanitize_text(f"comparação visual falhou: {str(exc).splitlines()[0]}", 160)}
            finally:
                browser.close()
        browser_info["executado"] = bool(browser_info["paginas_verificadas"])
        if not browser_info["executado"] and not browser_info["motivo_indisponivel"]:
            browser_info["motivo_indisponivel"] = "nenhuma página pôde ser aberta no navegador"
    except Exception as exc:
        browser_info["executado"] = False
        browser_info["parcial"] = True
        browser_info["motivo_indisponivel"] = _sanitize_text(
            f"Chromium indisponível para validar: {str(exc).splitlines()[0]}", 180)

    browser_info["erros_console"] = list(console_errors.values())
    browser_info["avisos_console"] = list(console_warnings.values())
    browser_info["erros_pagina"] = list(page_errors.values())
    browser_info["requisicoes_externas"] = sorted(external_requests)
    browser_info["falhas_locais"] = list(local_failures.values())
    return browser_info, visual


def _score_report(static: dict, browser_info: dict, visual: dict,
                  single: Optional[dict], failed_assets: int, single_error: bool) -> tuple[int, str, list[dict], dict]:
    counts = dict(static.get("contagens") or {})
    broken = int(counts.get("referencias_quebradas") or 0)
    broken_links = int(counts.get("links_internos_quebrados") or 0)
    external = set(static.get("recursos_externos") or [])
    external.update(browser_info.get("requisicoes_externas") or [])
    if single:
        sc = single.get("contagens") or {}
        broken += int(sc.get("referencias_quebradas") or 0)
        broken_links += int(sc.get("links_internos_quebrados") or 0)
        external.update(single.get("recursos_externos") or [])
    console_errors = len(browser_info.get("erros_console") or []) + len(browser_info.get("erros_pagina") or [])
    console_warnings = len(browser_info.get("avisos_console") or [])
    similarities = [
        v["similaridade"] for v in (visual or {}).values()
        if isinstance(v, dict) and v.get("comparavel") and isinstance(v.get("similaridade"), (int, float))
    ]

    deductions: list[dict] = []

    def deduct(item: str, quantidade: int, pontos: int):
        if pontos > 0:
            deductions.append({"item": item, "quantidade": quantidade, "pontos": pontos})

    deduct("referências locais quebradas", broken, min(40, broken * 8))
    deduct("links internos quebrados", broken_links, min(20, broken_links * 4))
    deduct("recursos externos residuais", len(external), min(15, len(external) * 3))
    deduct("erros de console/página", console_errors, min(16, console_errors * 4))
    deduct("avisos de console", console_warnings, min(5, console_warnings))
    deduct("assets que falharam no download", int(failed_assets or 0),
           min(10, int(failed_assets or 0) * 2))
    if similarities:
        avg = sum(similarities) / len(similarities)
        deduct("diferença visual", len(similarities), min(15, round((100 - avg) * 0.30)))
    if single_error:
        deduct("arquivo único solicitado com falha", 1, 10)

    score = 100 - sum(d["pontos"] for d in deductions)
    browser_ok = bool(browser_info.get("executado")) and not browser_info.get("parcial")
    if not browser_ok and score > 89:
        deductions.append({"item": "teto sem verificação completa no navegador",
                           "quantidade": 1, "pontos": score - 89})
        score = 89
    score = max(0, min(100, int(score)))
    status = "aprovado" if score >= 90 else ("atencao" if score >= 70 else "reprovado")
    summary_counts = {
        **counts,
        "referencias_quebradas_total": broken,
        "links_internos_quebrados_total": broken_links,
        "recursos_externos_total": len(external),
        "erros_console_total": console_errors,
        "avisos_console_total": console_warnings,
        "assets_falhos": int(failed_assets or 0),
        "similaridade_visual_media": (
            round(sum(similarities) / len(similarities), 1) if similarities else None
        ),
    }
    return score, status, deductions, summary_counts


def validate_clone(
    site_dir: Path,
    page_files: Optional[list[str]] = None,
    stats: Optional[dict] = None,
    output_format: str = "zip",
    page_url_map: Optional[dict[str, str]] = None,
    original_shots: Optional[dict[str, Optional[bytes]]] = None,
    work_dir: Optional[Path] = None,
    log: Optional[LogFn] = None,
    browser_timeout: float = DEFAULT_BROWSER_TIMEOUT,
) -> dict:
    """Valida o clone gerado e devolve o relatório (JSON-serializável)."""
    started = time.monotonic()
    site_dir = Path(site_dir)
    stats = stats or {}
    original_shots = original_shots or {}

    static = validate_static(site_dir)

    single: Optional[dict] = None
    single_error = False
    single_path: Optional[Path] = None
    single_section: dict = {"solicitado": output_format == "single", "validado": False}
    if output_format == "single":
        try:
            from singlefile import build_single_file

            content = build_single_file(site_dir, "index.html", page_url_map or {})
            single = validate_single_content(content)
            single_section = {"solicitado": True, "validado": True, **single}
            tmp_dir = Path(work_dir) if work_dir else site_dir.parent
            tmp_dir.mkdir(parents=True, exist_ok=True)
            single_path = tmp_dir / ".validacao-arquivo-unico.html"
            single_path.write_bytes(content)
        except Exception as exc:
            single_error = True
            single_section = {
                "solicitado": True, "validado": False,
                "erro": _sanitize_text(f"falha ao gerar/validar arquivo único: {exc}", 200),
            }
    else:
        single_section["motivo"] = "formato escolhido foi ZIP; arquivo único não foi gerado nesta validação"

    try:
        browser_info, visual = _browser_validation(
            site_dir, page_files or ["index.html"], original_shots, single_path, browser_timeout)
    finally:
        if single_path is not None:
            try:
                single_path.unlink(missing_ok=True)
            except OSError:
                pass

    score, status, deductions, summary_counts = _score_report(
        static, browser_info, visual, single, int(stats.get("failed") or 0), single_error)

    problems = list(static.get("problemas") or [])
    if single:
        problems.extend(single.get("problemas") or [])
    for req in browser_info.get("requisicoes_externas") or []:
        if not any(p.get("referencia") == req for p in problems):
            problems.append({
                "tipo": "recurso_externo", "severidade": "media", "arquivo": "navegador (offline)",
                "referencia": req,
                "detalhe": "Tentativa de requisição externa ao abrir o clone; bloqueada na validação.",
            })
    for err in (browser_info.get("erros_console") or []) + (browser_info.get("erros_pagina") or []):
        problems.append({
            "tipo": "erro_console", "severidade": "media", "arquivo": err.get("pagina", ""),
            "referencia": "", "detalhe": err.get("mensagem", ""),
        })
    for fail in browser_info.get("falhas_locais") or []:
        problems.append({
            "tipo": "falha_local_navegador", "severidade": "alta", "arquivo": fail.get("pagina", ""),
            "referencia": fail.get("referencia", ""), "detalhe": fail.get("detalhe", ""),
        })
    problems = problems[:MAX_ISSUES]

    status_label = {"aprovado": "Aprovado", "atencao": "Atenção", "reprovado": "Reprovado"}[status]
    resumo = (
        f"{status_label} com nota {score}/100: "
        f"{summary_counts['referencias_quebradas_total']} referência(s) quebrada(s), "
        f"{summary_counts['recursos_externos_total']} recurso(s) externo(s), "
        f"{summary_counts['erros_console_total']} erro(s) de console/página."
    )
    if summary_counts["similaridade_visual_media"] is not None:
        resumo += f" Similaridade visual média: {summary_counts['similaridade_visual_media']}%."
    if log:
        level = "success" if status == "aprovado" else "warn"
        log(f"Validação do clone: {resumo}", level)

    return {
        "versao_validador": 1,
        "executado": True,
        "status": status,
        "status_rotulo": status_label,
        "nota": score,
        "resumo": resumo,
        "formula": FORMULA,
        "descontos": deductions,
        "contagens": summary_counts,
        "problemas": problems,
        "estatico": {
            "arquivos_varridos": static.get("arquivos_varridos"),
            "recursos_externos": static.get("recursos_externos"),
        },
        "navegador": browser_info,
        "visual": visual,
        "arquivo_unico": single_section,
        "duracao_segundos": round(time.monotonic() - started, 2),
        "gerado_em": time.strftime("%Y-%m-%d %H:%M:%S"),
    }


def disabled_report() -> dict:
    return {
        "versao_validador": 1,
        "executado": False,
        "status": "nao_executado",
        "status_rotulo": "Não executado",
        "nota": None,
        "resumo": "Validação automática desativada nas opções desta clonagem.",
        "formula": FORMULA,
        "descontos": [],
        "contagens": {},
        "problemas": [],
        "navegador": {"executado": False},
        "visual": {
            "desktop": {"comparavel": False, "motivo": "validação desativada"},
            "mobile": {"comparavel": False, "motivo": "validação desativada"},
        },
        "arquivo_unico": {"solicitado": False, "validado": False},
        "duracao_segundos": 0,
        "gerado_em": time.strftime("%Y-%m-%d %H:%M:%S"),
    }


def partial_report(exc: Exception) -> dict:
    """Relatório quando o próprio validador falha — o clone continua válido."""
    return {
        "versao_validador": 1,
        "executado": False,
        "status": "atencao",
        "status_rotulo": "Atenção",
        "nota": None,
        "resumo": "O clone foi gerado, mas o validador não conseguiu concluir a verificação.",
        "erro": _sanitize_text(str(exc), 240),
        "formula": FORMULA,
        "descontos": [],
        "contagens": {},
        "problemas": [{
            "tipo": "validador", "severidade": "media", "arquivo": "",
            "referencia": "", "detalhe": _sanitize_text(str(exc), 240),
        }],
        "navegador": {"executado": False, "parcial": True},
        "visual": {
            "desktop": {"comparavel": False, "motivo": "validador não concluiu"},
            "mobile": {"comparavel": False, "motivo": "validador não concluiu"},
        },
        "arquivo_unico": {"solicitado": False, "validado": False},
        "duracao_segundos": 0,
        "gerado_em": time.strftime("%Y-%m-%d %H:%M:%S"),
    }
