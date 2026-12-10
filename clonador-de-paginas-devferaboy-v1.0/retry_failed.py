"""Tentar de novo só os recursos que falharam na clonagem.

Baixa novamente apenas os assets registrados em ``stats.failed_assets``
(URL absoluta, URL crua como estava na página, base e tipo), grava os que
voltaram a responder e reescreve as referências deles nos HTML/CSS do
clone já gerado — sem recapturar a página inteira. Depois reempacota o
ZIP (mesma regra do editor pós-clone).
"""

from __future__ import annotations

import asyncio
import posixpath
import re
from pathlib import Path
from typing import Callable, Optional

from assets import AssetManager, rel_url
from editor import rebuild_package
from models import CloneOptions, CloneStats

_HTML_SUFFIXES = {".html", ".htm"}
_CSS_SUFFIXES = {".css"}
MAX_RETRY = 500


class RetryError(ValueError):
    """Pré-condição do retry não atendida (vira HTTP 409 na API)."""


def _collect_ref_files(site_dir: Path) -> list[Path]:
    root = site_dir.resolve()
    files: list[Path] = []
    for path in sorted(site_dir.rglob("*")):
        if path.is_symlink() or not path.is_file():
            continue
        if root not in path.resolve().parents:
            continue
        if path.suffix.lower() in _HTML_SUFFIXES | _CSS_SUFFIXES:
            files.append(path)
    return files


def _rewrite_references(site_dir: Path, recovered: list[dict]) -> list[str]:
    """Troca URL absoluta/crua de cada recurso recuperado pelo caminho local."""
    if not recovered:
        return []
    changed: list[str] = []
    for path in _collect_ref_files(site_dir):
        rel = path.relative_to(site_dir).as_posix()
        from_dir = posixpath.dirname(rel)
        try:
            text = path.read_text("utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        original = text
        for item in recovered:
            local_rel = rel_url(item["file"], from_dir)
            # Imagens de CSS que falharam viraram placeholder embutido com a
            # URL original num comentário-marcador (ver assets.css_url_fallback).
            marker_re = re.compile(
                r'url\(\s*(?:"|&quot;)data:image/gif;base64,[^")]+(?:"|&quot;)\s*\)'
                r"\s*/\*cloneagent:recurso-nao-baixado\s+"
                + re.escape(item["url"])
                + r"\s*\*/"
            )

            def _marker_sub(m: re.Match, _local: str = local_rel) -> str:
                quote = "&quot;" if "&quot;" in m.group(0) else '"'
                return f"url({quote}{_local}{quote})"

            text = marker_re.sub(_marker_sub, text)
            for needle in (item["url"], item.get("raw_url") or ""):
                if needle and needle in text:
                    text = text.replace(needle, local_rel)
        if text != original:
            path.write_text(text, "utf-8")
            changed.append(rel)
    return changed


async def retry_failed_assets(
    site_dir: Path,
    job_dir: Path,
    failed_assets: list[dict],
    *,
    page_url: str,
    options: Optional[dict] = None,
    log: Optional[Callable[[str, str], None]] = None,
    cancel_event: Optional[asyncio.Event] = None,
) -> dict:
    """Retenta os downloads falhos. Retorna relatório com recuperados/restantes."""
    site_dir = Path(site_dir)
    job_dir = Path(job_dir)
    if not site_dir.is_dir():
        raise RetryError("Pasta do clone não encontrada.")
    items = []
    seen: set[str] = set()
    for item in (failed_assets or [])[:MAX_RETRY]:
        if not isinstance(item, dict):
            continue
        url = str(item.get("url") or "").strip()
        if not url.startswith(("http://", "https://")) or url in seen:
            continue
        seen.add(url)
        items.append({
            "url": url,
            "raw_url": str(item.get("raw_url") or ""),
            "base_url": str(item.get("base_url") or page_url or url),
            "kind": str(item.get("kind") or "auto"),
        })
    if not items:
        raise RetryError(
            "Nenhum recurso falho registrado neste clone. "
            "Clones feitos antes desta versão não guardam a lista — recapture a página."
        )

    opts = CloneOptions(**{k: v for k, v in (options or {}).items()
                           if k in CloneOptions.__dataclass_fields__ and k != "output_format"})
    # Retry é sempre download de assets: ignora a preferência de saída.
    opts.output_format = "zip"
    stats = CloneStats()
    cancel = cancel_event or asyncio.Event()

    def _noop_log(msg: str, level: str = "info"):
        return None

    mgr = AssetManager(
        site_dir=site_dir,
        page_url=page_url or items[0]["url"],
        opts=opts,
        stats=stats,
        log=log or _noop_log,
        progress=lambda *a: None,
        cancel_event=cancel,
    )
    # Nomes já usados no clone original não podem ser sobrescritos.
    assets_root = site_dir / "assets"
    if assets_root.is_dir():
        for f in assets_root.rglob("*"):
            if f.is_file():
                mgr.used_names.add(f.relative_to(site_dir).as_posix().lower())

    recovered: list[dict] = []
    still_failed: list[dict] = []
    try:
        for item in items:
            if cancel.is_set():
                raise asyncio.CancelledError()
            local = await mgr.get(item["url"], item["base_url"], kind=item["kind"])
            if local:
                recovered.append({**item, "file": local})
                if log:
                    log(f"Recuperado: {item['url'][:90]} -> {local}", "success")
            else:
                still_failed.append(item)
                if log:
                    log(f"Ainda falhou: {item['url'][:90]}", "warn")
        while mgr.inflight:
            await asyncio.gather(*list(mgr.inflight.values()), return_exceptions=True)
    finally:
        await mgr.close()

    files_changed = _rewrite_references(site_dir, recovered)
    if recovered:
        rebuild_package(site_dir, job_dir)

    return {
        "recovered": [{"url": r["url"], "file": r["file"]} for r in recovered],
        "still_failed": still_failed,
        "files_changed": files_changed,
        "retry_stats": stats.to_dict(),
    }
