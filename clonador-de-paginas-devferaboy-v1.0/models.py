"""Estruturas de dados compartilhadas do CloneAgent."""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Optional

VALID_JS_MODES = ("none", "safe", "full")


@dataclass
class CloneOptions:
    render_js: bool = True
    scroll_lazy: bool = True
    js_mode: str = "none"                 # none | safe | full
    include_media: bool = False
    sanitize_dom: bool = True             # remove banners de cookies, fecha menus, congela animações
    optimize_css: bool = False            # remove regras CSS não usadas (coverage 1440px + 390px)
    iframe_placeholders: bool = True      # substitui iframes externos por cards locais (thumb do YouTube)
    save_reference: bool = True           # salva captura integral JPEG no ZIP + PDF de referência fora do pacote
    validate_clone: bool = True           # valida o clone offline (referências, console, visual) e gera validacao.json
    max_pages: int = 1                    # 1 = página única; até 15 páginas internas
    same_path_only: bool = False          # restringe crawler ao caminho inicial
    output_format: str = "zip"            # zip | single (preferência de download da UI)
    viewport_width: int = 1440
    viewport_height: int = 900

    def __post_init__(self):
        self.js_mode = str(self.js_mode or "none").strip().lower()
        if self.js_mode not in VALID_JS_MODES:
            self.js_mode = "none"
        self.output_format = str(self.output_format or "zip").strip().lower()
        if self.output_format not in ("zip", "single"):
            self.output_format = "zip"
        try:
            self.max_pages = max(1, min(int(self.max_pages or 1), 15))
        except (TypeError, ValueError):
            self.max_pages = 1
        try:
            self.viewport_width = max(320, min(int(self.viewport_width or 1440), 3840))
            self.viewport_height = max(320, min(int(self.viewport_height or 900), 2160))
        except (TypeError, ValueError):
            self.viewport_width, self.viewport_height = 1440, 900

    @property
    def include_scripts(self) -> bool:
        return self.js_mode != "none"

    def to_dict(self) -> dict:
        return {
            "render_js": self.render_js,
            "scroll_lazy": self.scroll_lazy,
            "js_mode": self.js_mode,
            "include_scripts": self.include_scripts,
            "include_media": self.include_media,
            "sanitize_dom": self.sanitize_dom,
            "optimize_css": self.optimize_css,
            "iframe_placeholders": self.iframe_placeholders,
            "save_reference": self.save_reference,
            "validate_clone": self.validate_clone,
            "max_pages": self.max_pages,
            "same_path_only": self.same_path_only,
            "output_format": self.output_format,
        }


@dataclass
class CloneStats:
    css: int = 0
    images: int = 0
    fonts: int = 0
    scripts: int = 0
    media: int = 0
    total_bytes: int = 0
    css_bytes_before: int = 0
    css_bytes_after: int = 0
    failed: int = 0
    failed_assets: list[dict] = field(default_factory=list)
    reused_from_browser: int = 0
    removed_trackers: int = 0
    iframes_replaced: int = 0
    warnings: list[str] = field(default_factory=list)

    @property
    def total_files(self) -> int:
        return self.css + self.images + self.fonts + self.scripts + self.media

    def to_dict(self) -> dict:
        return {
            "css": self.css,
            "images": self.images,
            "fonts": self.fonts,
            "scripts": self.scripts,
            "media": self.media,
            "total_files": self.total_files,
            "total_bytes": self.total_bytes,
            "css_bytes_before": self.css_bytes_before,
            "css_bytes_after": self.css_bytes_after,
            "failed": self.failed,
            "failed_assets": self.failed_assets[:500],
            "reused_from_browser": self.reused_from_browser,
            "removed_trackers": self.removed_trackers,
            "iframes_replaced": self.iframes_replaced,
            "warnings": self.warnings[:30],
        }


@dataclass
class CapturedPage:
    url: str
    html: str
    title: str = ""
    links: list[str] = field(default_factory=list)
    viewport_shot: Optional[bytes] = None
    desktop_shot: Optional[bytes] = None  # PNG desktop p/ comparação visual do validador
    mobile_shot: Optional[bytes] = None   # PNG mobile (390px) p/ comparação visual do validador
    fullpage_shot: Optional[bytes] = None
    pdf_bytes: Optional[bytes] = None


@dataclass
class CaptureBundle:
    pages: list[CapturedPage] = field(default_factory=list)
    # url sem fragmento -> (bytes, content_type)
    prefetched: dict[str, tuple[bytes, str]] = field(default_factory=dict)
    # sourceURL do stylesheet -> texto completo visto pelo Chromium (CDP)
    css_texts: dict[str, str] = field(default_factory=dict)
    # sourceURL do stylesheet -> intervalos (start, end) utilizados em 1440px ou 390px
    css_used_ranges: dict[str, list[tuple[int, int]]] = field(default_factory=dict)
