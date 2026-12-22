"""
CloneAgent — Orquestrador de clonagem (URL direta ou importação via extensão).
"""

from __future__ import annotations

import asyncio
import base64
import shutil
import hashlib
import posixpath
import time
import urllib.parse
import zipfile
from pathlib import Path
from typing import Callable, Optional

from assets import FILENAMESAFE_RE, AssetManager
from capture import (
    capture_fast,
    capture_with_browser_sync,
    normalize_link,
)
from htmlproc import process_html
from models import CaptureBundle, CapturedPage, CloneOptions, CloneStats
from security import (
    CloneCancelled,
    CloneError,
    pinned_get,
    tls_verify_enabled,
    validate_public_url,
)

from paths import resource_dir
from validator import disabled_report, partial_report, validate_clone

BASE_DIR = resource_dir()

LogFn = Callable[[str, str], None]
PhaseFn = Callable[[str, int], None]
ProgressFn = Callable[[int, int], None]

# Re-exporta tipos usados pela API externa (compatibilidade)
__all__ = [
    "CloneOptions",
    "CloneStats",
    "CloneError",
    "CloneCancelled",
    "validate_public_url",
    "run_clone",
    "run_import",
]


def _local_html_name(idx: int, url: str, used: set[str]) -> str:
    if idx == 0:
        return "index.html"
    p = urllib.parse.urlsplit(url)
    slug = FILENAMESAFE_RE.sub("-", p.path.strip("/").replace("/", "-")).strip("-")[:44] or "pagina"
    digest = hashlib.sha1((normalize_link(url) or url).encode()).hexdigest()[:6]
    name = f"paginas/{slug}-{digest}.html"
    n = 2
    while name in used:
        name = f"paginas/{slug}-{digest}-{n}.html"
        n += 1
    return name


async def _build_package(
    bundle: CaptureBundle,
    original_url: str,
    job_dir: Path,
    opts: CloneOptions,
    log: LogFn,
    set_phase: PhaseFn,
    set_asset_progress: ProgressFn,
    cancel_event: asyncio.Event,
    source_label: str = "url",
) -> dict:
    started = time.monotonic()
    site_dir = job_dir / "site"
    # Sem arquivos de uma execução anterior no mesmo job_dir vazando para o ZIP
    shutil.rmtree(site_dir, ignore_errors=True)
    site_dir.mkdir(parents=True, exist_ok=True)

    # Redirects podem fazer duas URLs da fila caírem na mesma página final
    deduped_pages: list[CapturedPage] = []
    seen_page_urls: set[str] = set()
    for pg in bundle.pages:
        key = normalize_link(pg.url) or pg.url
        if key in seen_page_urls:
            continue
        seen_page_urls.add(key)
        deduped_pages.append(pg)
    bundle.pages = deduped_pages
    if not bundle.pages:
        raise CloneError("Nenhuma página pôde ser capturada.")
    captured_at = time.strftime("%Y-%m-%d %H:%M:%S")

    first = bundle.pages[0]
    if first.viewport_shot:
        await asyncio.to_thread((job_dir / "thumbnail.jpg").write_bytes, first.viewport_shot)
    if first.fullpage_shot:
        await asyncio.to_thread((job_dir / "fullpage.jpg").write_bytes, first.fullpage_shot)
    if first.pdf_bytes:
        await asyncio.to_thread((job_dir / "referencia.pdf").write_bytes, first.pdf_bytes)

    # Mapa de URLs internas clonadas -> arquivo HTML local
    used_names = {"index.html"}
    page_files: list[str] = []
    url_to_local: dict[str, str] = {}
    for i, pg in enumerate(bundle.pages):
        local_name = _local_html_name(i, pg.url, used_names)
        used_names.add(local_name)
        page_files.append(local_name)
        norm = normalize_link(pg.url) or pg.url
        url_to_local[norm] = local_name
        url_to_local.setdefault(pg.url, local_name)

    set_phase("Baixando e reescrevendo assets", 30)
    stats = CloneStats()

    dom_matcher = None
    if opts.optimize_css:
        import soupsieve
        from bs4 import BeautifulSoup

        soups = [BeautifulSoup(pg.html, "lxml") for pg in bundle.pages]
        sel_cache: dict[str, bool] = {}

        def dom_matcher(selector: str) -> bool:
            key = selector.strip()
            if key in sel_cache:
                return sel_cache[key]
            try:
                compiled = soupsieve.compile(key)
                found = any(bool(compiled.select(sp, limit=1)) for sp in soups)
            except Exception:
                found = True  # seletor não suportado: preserva por segurança
            sel_cache[key] = found
            return found

    mgr = AssetManager(
        site_dir=site_dir,
        page_url=first.url,
        opts=opts,
        stats=stats,
        log=log,
        progress=set_asset_progress,
        cancel_event=cancel_event,
        prefetched=bundle.prefetched,
        css_texts=bundle.css_texts,
        css_used_ranges=bundle.css_used_ranges,
        dom_matcher=dom_matcher,
    )

    pages_meta: list[dict] = []
    total_html_bytes = 0
    try:
        if bundle.prefetched:
            log(f"{len(bundle.prefetched)} recurso(s) disponíveis do cache do navegador.", "info")
        for i, (pg, local_name) in enumerate(zip(bundle.pages, page_files)):
            if cancel_event.is_set():
                raise CloneCancelled()
            from_dir = posixpath.dirname(local_name)
            log(f"Processando página {i + 1}/{len(bundle.pages)}: {local_name} ...", "info")
            final_html = await process_html(
                pg.html,
                pg.url,
                mgr,
                from_dir=from_dir,
                url_to_local=url_to_local,
                captured_at=captured_at,
            )
            dest = site_dir / local_name
            dest.parent.mkdir(parents=True, exist_ok=True)
            html_bytes = final_html.encode("utf-8", errors="replace")
            await asyncio.to_thread(dest.write_bytes, html_bytes)
            total_html_bytes += len(html_bytes)
            pages_meta.append({
                "url": pg.url,
                "title": pg.title or urllib.parse.urlsplit(pg.url).path or pg.url,
                "file": local_name,
                "bytes": len(html_bytes),
            })

        while mgr.inflight:
            if cancel_event.is_set():
                for t in list(mgr.inflight.values()):
                    t.cancel()
                raise CloneCancelled()
            await asyncio.gather(*list(mgr.inflight.values()), return_exceptions=True)
    finally:
        await mgr.close()

    if cancel_event.is_set():
        raise CloneCancelled()

    # Validador automático pós-clone: roda sobre a pasta gerada, antes do ZIP,
    # para o relatório (validacao.json) viajar dentro do pacote. Falha do
    # validador nunca derruba um clone já gerado: vira relatório parcial.
    if opts.validate_clone:
        set_phase("Validando clone offline", 92)
        log("Validando clone offline (referências, console, rede externa e visual)...", "info")
        try:
            validation = await asyncio.to_thread(
                validate_clone,
                site_dir,
                page_files,
                stats.to_dict(),
                opts.output_format,
                {local: pg.url for pg, local in zip(bundle.pages, page_files)},
                {
                    "desktop": first.desktop_shot or first.viewport_shot,
                    "mobile": first.mobile_shot,
                },
                job_dir,
                log,
            )
        except Exception as exc:  # validador não pode derrubar o clone
            validation = partial_report(exc)
            log(f"Validador não concluiu ({str(exc)[:100]}); clone entregue mesmo assim.", "warn")
        if cancel_event.is_set():
            raise CloneCancelled()
    else:
        validation = disabled_report()
    import json as _json
    await asyncio.to_thread(
        (site_dir / "validacao.json").write_text,
        _json.dumps(validation, ensure_ascii=False, indent=2),
        "utf-8",
    )

    set_phase("Empacotando .zip", 95)

    if mgr.css_pruned_count:
        saved = max(0, stats.css_bytes_before - stats.css_bytes_after)
        pct = (saved / stats.css_bytes_before * 100) if stats.css_bytes_before else 0
        log(
            f"CSS otimizado em {mgr.css_pruned_count} folha(s): "
            f"{stats.css_bytes_before / 1024:.0f} KB → {stats.css_bytes_after / 1024:.0f} KB (-{pct:.0f}%).",
            "success",
        )
    if stats.iframes_replaced:
        log(f"{stats.iframes_replaced} iframe(s) substituído(s) por placeholder local.", "info")
    if stats.removed_trackers:
        log(f"{stats.removed_trackers} script(s) de rastreamento removido(s).", "info")

    origem_label = {"extension": "Extensão do navegador", "bookmarklet": "Bookmarklet (aba do usuário)"}.get(
        source_label, "Servidor CloneAgent (DevFeraBoy)"
    )
    readme = (
        f"# Clone estático — {first.title or first.url}\n\n"
        "Gerado por **DevFeraBoy · Clonador de Páginas**.\n\n"
        "## Metadados da captura\n\n"
        f"- **Origem:** {first.url}\n"
        f"- **URL inicial:** {original_url}\n"
        f"- **Gerado em:** {captured_at}\n"
        f"- **Entrada:** {origem_label}\n"
        f"- **Modo JavaScript:** `{opts.js_mode}` (`none` = estático puro · `safe` = só interações locais sem rede externa · `full` = completo)\n"
        f"- **Otimizar saída:** {'ativada (coverage 1440px + 390px + DOM oculto)' if mgr.css_pruned_count else 'desativada / não aplicável'}\n"
        f"- **Assets locais:** {stats.total_files} arquivos ({stats.css} CSS, {stats.images} imagens, "
        f"{stats.fonts} fontes, {stats.scripts} scripts, {stats.media} mídias)\n"
        f"- **Reuso do navegador:** {stats.reused_from_browser} recursos\n"
        f"- **Validação automática:** {validation.get('resumo', 'não executada')} "
        "(detalhes em `validacao.json`)\n\n"
        "## Páginas clonadas\n\n"
        + "".join(f"- `{p['file']}` ← {p['url']}\n" for p in pages_meta)
        + "\n## Como usar\n\n"
        "1. Extraia todo o conteúdo do `.zip` mantendo a estrutura de pastas.\n"
        "2. Abra `index.html` direto no navegador, ou sirva a pasta com `python -m http.server 8080`.\n"
        "3. Quando incluída, `referencia-fullpage.jpg` mostra a página original para comparação (o PDF de referência fica disponível para baixar na interface, fora do ZIP, para o pacote não ficar gigante).\n\n"
        "## Observações importantes\n\n"
        "- Este é um clone **front-end estático**: login real, busca com banco de dados, carrinho e APIs privadas não são copiados.\n"
        "- Embeds externos (YouTube, Maps, widgets) viram cartões com link para o original.\n"
        "- Os conteúdos capturados pertencem aos seus respectivos titulares (veja `LICENSE`).\n"
    )
    license_txt = (BASE_DIR / "LICENSE").read_text("utf-8") if (BASE_DIR / "LICENSE").exists() else (
        "MIT License — código da ferramenta DevFeraBoy / CloneAgent.\n"
        "Os conteúdos clonados de terceiros permanecem sob os direitos de seus titulares.\n"
    )
    await asyncio.to_thread((site_dir / "README.md").write_text, readme, "utf-8")
    await asyncio.to_thread((site_dir / "LICENSE").write_text, license_txt, "utf-8")

    zip_path = job_dir / "clone.zip"
    host_slug = FILENAMESAFE_RE.sub("-", urllib.parse.urlsplit(first.url).netloc).strip("-") or "site"

    def make_zip() -> list[dict]:
        entries: list[dict] = []
        with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            for f in sorted(site_dir.rglob("*")):
                if f.is_file():
                    rel = f.relative_to(site_dir).as_posix()
                    zf.write(f, arcname=rel)
                    entries.append({"path": rel, "size": f.stat().st_size})
            # Só a captura integral (JPEG leve) entra no ZIP. O PDF de
            # referência pode passar de dezenas de MB em páginas longas;
            # ele continua baixável pela interface (/pdf), fora do pacote.
            for extra_name, src in (
                ("referencia-fullpage.jpg", job_dir / "fullpage.jpg"),
            ):
                if src.exists():
                    zf.write(src, arcname=extra_name)
                    entries.append({"path": extra_name, "size": src.stat().st_size})
        return entries

    files_listing = await asyncio.to_thread(make_zip)
    zip_size = zip_path.stat().st_size
    elapsed = round(time.monotonic() - started, 2)

    # Persiste listagem de arquivos para a aba "Arquivos" da UI
    import json
    await asyncio.to_thread(
        (job_dir / "files.json").write_text,
        json.dumps(files_listing, ensure_ascii=False),
        "utf-8",
    )

    set_phase("Concluído", 100)
    log(
        f"Concluído em {elapsed:.1f}s: {len(pages_meta)} página(s), {stats.total_files} assets "
        f"({stats.css} CSS, {stats.images} img, {stats.fonts} fontes). ZIP: {zip_size / 1024:.0f} KB.",
        "success",
    )
    if stats.failed:
        log(f"{stats.failed} recurso(s) não baixado(s) — ver avisos para detalhes.", "warn")

    return {
        "original_url": original_url,
        "final_url": first.url,
        "title": first.title or urllib.parse.urlsplit(first.url).netloc,
        "slug": host_slug,
        "elapsed_seconds": elapsed,
        "zip_size": zip_size,
        "html_size": total_html_bytes,
        "has_thumbnail": first.viewport_shot is not None,
        "has_fullpage": first.fullpage_shot is not None,
        "has_pdf": first.pdf_bytes is not None,
        "source": source_label,
        "pages": pages_meta,
        "stats": stats.to_dict(),
        "validation": validation,
        "options": opts.to_dict(),
    }


async def run_clone(
    url: str,
    job_dir: Path,
    opts: CloneOptions,
    log: LogFn,
    set_phase: PhaseFn,
    set_asset_progress: ProgressFn,
    cancel_event: asyncio.Event,
) -> dict:
    url = await asyncio.to_thread(validate_public_url, url)
    set_phase("Capturando página", 8)

    if opts.render_js:
        try:
            bundle = await asyncio.to_thread(capture_with_browser_sync, url, opts, log, cancel_event)
        except (CloneCancelled, CloneError):
            raise
        except Exception as exc:
            log(f"Chromium indisponível ({str(exc).splitlines()[0][:90]}). Usando modo HTTP rápido...", "warn")
            bundle = await capture_fast(url, opts, log, cancel_event)
    else:
        bundle = await capture_fast(url, opts, log, cancel_event)

    if not bundle.pages:
        raise CloneError("Nenhuma página pôde ser capturada.")
    if cancel_event.is_set():
        raise CloneCancelled()

    # Revalida DNS da URL final de cada página após redirects
    for pg in bundle.pages:
        await asyncio.to_thread(validate_public_url, pg.url)

    return await _build_package(
        bundle, url, job_dir, opts, log, set_phase, set_asset_progress, cancel_event, source_label="url"
    )


async def run_import(
    url: str,
    html: str,
    job_dir: Path,
    opts: CloneOptions,
    log: LogFn,
    set_phase: PhaseFn,
    set_asset_progress: ProgressFn,
    cancel_event: asyncio.Event,
    title: str = "",
    screenshot_data_url: Optional[str] = None,
    prefetch_assets: Optional[list[str]] = None,
) -> dict:
    """Clona a partir do DOM enviado pela extensão do navegador do usuário (aba já autenticada)."""
    import httpx

    url = await asyncio.to_thread(validate_public_url, url)
    if not html or len(html) > 25 * 1024 * 1024:
        raise CloneError("HTML inválido ou maior que 25 MB.")

    set_phase("Recebendo DOM da extensão", 12)
    log(f"DOM recebido da aba ativa ({len(html) / 1024:.0f} KB).", "success")

    shot_bytes = None
    if screenshot_data_url and screenshot_data_url.startswith("data:image/"):
        try:
            _, b64 = screenshot_data_url.split(",", 1)
            raw = base64.b64decode(b64, validate=False)
            if len(raw) <= 15 * 1024 * 1024:
                shot_bytes = raw
        except Exception:
            pass

    prefetched: dict[str, tuple[bytes, str]] = {}
    candidates = [u for u in (prefetch_assets or []) if isinstance(u, str) and u.startswith(("http://", "https://"))][:120]
    if candidates:
        log(f"Pré-baixando até {len(candidates)} recursos vistos pela aba...", "info")
        sem = asyncio.Semaphore(6)
        async with httpx.AsyncClient(verify=tls_verify_enabled(), trust_env=False, timeout=20.0) as client:
            async def fetch_one(u: str):
                if cancel_event.is_set():
                    return
                async with sem:
                    try:
                        data, ctype, final_u = await pinned_get(
                            client, u,
                            headers={"Referer": url},
                            max_bytes=12 * 1024 * 1024,
                            timeout=18.0,
                        )
                        prefetched[urllib.parse.urldefrag(final_u)[0]] = (data, ctype)
                        prefetched.setdefault(urllib.parse.urldefrag(u)[0], (data, ctype))
                    except Exception:
                        pass
            await asyncio.gather(*(fetch_one(u) for u in candidates))

    if opts.max_pages > 1:
        log("Importação da extensão clona a aba atual (1 página).", "info")

    pg = CapturedPage(url=url, html=html, title=title, viewport_shot=shot_bytes,
                      desktop_shot=shot_bytes)
    bundle = CaptureBundle(pages=[pg], prefetched=prefetched)
    return await _build_package(
        bundle, url, job_dir, opts, log, set_phase, set_asset_progress, cancel_event, source_label="extension"
    )
