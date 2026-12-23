"""
CloneAgent 2.0 — Servidor FastAPI (API, UI, extensão do navegador e preview dos clones).
"""

from __future__ import annotations

import asyncio
import ipaddress
import json
import mimetypes
import os
import re
import secrets
import shutil
import time
import urllib.parse
import uuid
from contextlib import asynccontextmanager
from dataclasses import dataclass, field
from pathlib import Path
from typing import Optional
from urllib.parse import urlsplit

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, JSONResponse, PlainTextResponse
from pydantic import BaseModel, Field

from cloner import (
    CloneCancelled,
    CloneError,
    CloneOptions,
    run_clone,
    run_import,
    validate_public_url,
)
from i18n import normalize_lang, translate_message
from security import RateLimiter, get_or_create_token

VERSION = "1.0.0"
APP_ID = "devferaboy-clonador"

for _mime, _ext in [
    ("text/css", ".css"),
    ("text/javascript", ".js"),
    ("text/javascript", ".mjs"),
    ("font/woff2", ".woff2"),
    ("font/woff", ".woff"),
    ("font/ttf", ".ttf"),
    ("font/otf", ".otf"),
    ("image/webp", ".webp"),
    ("image/avif", ".avif"),
    ("image/svg+xml", ".svg"),
    ("image/x-icon", ".ico"),
    ("application/pdf", ".pdf"),
]:
    mimetypes.add_type(_mime, _ext)

from paths import data_dir, resource_dir

BASE_DIR = resource_dir()
JOBS_DIR = data_dir()
STATIC_DIR = BASE_DIR / "static"
JOBS_DIR.mkdir(parents=True, exist_ok=True)

JOB_TTL_SECONDS = 3 * 60 * 60
IMPORT_TOKEN = get_or_create_token(JOBS_DIR / ".import_token")
API_KEY = os.environ.get("CLONEAGENT_API_KEY", "").strip()
rate_limiter = RateLimiter(max_requests=12, window_seconds=600)

# --- Proteção contra DNS rebinding (validação do header Host) ---
# Sem isso, um site malicioso cujo DNS resolve para 127.0.0.1 poderia ler
# /api/config (com o import_token) como se fosse a própria origem.
_DEFAULT_ALLOWED_HOSTS = {"localhost", "127.0.0.1", "::1", "testserver"}


def _normalize_host(value: str) -> str:
    host = (value or "").strip().lower()
    if host.startswith("[") and "]" in host:  # IPv6: [::1]:8000
        return host[1:host.index("]")]
    if host.count(":") == 1:  # host:porta
        host = host.rsplit(":", 1)[0]
    return host.rstrip(".")


def _allowed_hosts() -> set[str]:
    hosts = set(_DEFAULT_ALLOWED_HOSTS)
    for item in os.environ.get("CLONEAGENT_ALLOWED_HOSTS", "").split(","):
        item = _normalize_host(item)
        if item:
            hosts.add(item)
    # HOST específico (ex.: IP da LAN) implica intenção de servir nele.
    bind_host = _normalize_host(os.environ.get("HOST", ""))
    if bind_host and bind_host not in ("0.0.0.0", "::"):
        hosts.add(bind_host)
    return hosts


ALLOWED_HOSTS = _allowed_hosts()


def _host_allowed(host_header: str, allowed: set[str] | None = None) -> bool:
    host = _normalize_host(host_header)
    if not host:
        return False
    for entry in (ALLOWED_HOSTS if allowed is None else allowed):
        if entry.startswith("*.") and host.endswith(entry[1:]) and host != entry[2:]:
            return True
        if host == entry:
            return True
    return False


def _is_loopback_host(host: str) -> bool:
    host = _normalize_host(host)
    if host in ("localhost",):
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False


def validate_bind_config(host: str, api_key: str) -> None:
    """Recusa expor o painel na rede sem chave de API."""
    if not _is_loopback_host(host) and not (api_key or "").strip():
        raise RuntimeError(
            f"HOST={host!r} expõe o Clonador de Páginas fora deste computador, "
            "mas CLONEAGENT_API_KEY não foi definida. Defina uma chave forte em "
            "CLONEAGENT_API_KEY (e os hosts em CLONEAGENT_ALLOWED_HOSTS) ou "
            "use HOST=127.0.0.1 para rodar só localmente."
        )


# Falha já na importação: uvicorn/launcher/scripts passam HOST pelo ambiente.
validate_bind_config(os.environ.get("HOST", "127.0.0.1"), API_KEY)

# Referências fortes às tarefas em segundo plano (sem isso o GC pode
# descartar um clone no meio do caminho).
BACKGROUND_TASKS: set[asyncio.Task] = set()


def _spawn(coro) -> asyncio.Task:
    task = asyncio.create_task(coro)
    BACKGROUND_TASKS.add(task)
    task.add_done_callback(BACKGROUND_TASKS.discard)
    return task


# Uma trava por job: editar e tentar de novo não mexem no mesmo clone juntos.
JOB_LOCKS: dict[str, asyncio.Lock] = {}


def _job_lock(job_id: str) -> asyncio.Lock:
    lock = JOB_LOCKS.get(job_id)
    if lock is None:
        lock = JOB_LOCKS[job_id] = asyncio.Lock()
    return lock


@dataclass
class Job:
    id: str
    url: str
    created_at: float = field(default_factory=time.time)
    status: str = "running"  # running | done | error | cancelled
    phase: str = "Na fila"
    progress: int = 0
    assets_done: int = 0
    assets_total: int = 0
    logs: list[dict] = field(default_factory=list)
    log_seq: int = 0
    result: Optional[dict] = None
    error: Optional[str] = None
    lang: str = "pt"
    cancel_event: asyncio.Event = field(default_factory=asyncio.Event)

    def log(self, message: str, level: str = "info"):
        # Logs/fases/resultado ficam canônicos em português: a interface
        # traduz na tela (static/i18n.js), então trocar de idioma depois do
        # clone retraduz tudo que já está exibido.
        self.log_seq += 1
        self.logs.append({
            "seq": self.log_seq,
            "t": round(time.time() - self.created_at, 1),
            "level": level,
            "msg": message,
        })
        if len(self.logs) > 350:
            del self.logs[:100]

    def set_phase(self, phase: str, progress: int):
        self.phase = phase
        self.progress = progress

    def set_asset_progress(self, done: int, total: int):
        self.assets_done = done
        self.assets_total = total
        if total > 0:
            frac = min(done / max(total, 1), 1.0)
            self.progress = max(self.progress, min(88, int(30 + frac * 58)))

    def to_dict(self, include_logs: bool = True) -> dict:
        d = {
            "id": self.id,
            "url": self.url,
            "created_at": self.created_at,
            "status": self.status,
            "phase": self.phase,
            "progress": self.progress,
            "assets_done": self.assets_done,
            "assets_total": self.assets_total,
            "result": self.result,
            "error": self.error,
        }
        if include_logs:
            d["logs"] = self.logs
        return d


JOBS: dict[str, Job] = {}


def _persist_job(job: Job):
    if not re.fullmatch(r"[a-f0-9]{12}", job.id):
        return
    job_dir = JOBS_DIR / job.id
    job_dir.mkdir(parents=True, exist_ok=True)
    tmp = job_dir / "job.json.tmp"
    tmp.write_text(json.dumps(job.to_dict(include_logs=True), ensure_ascii=False), "utf-8")
    tmp.replace(job_dir / "job.json")


def _load_persisted_jobs():
    now = time.time()
    for job_dir in JOBS_DIR.iterdir():
        if not job_dir.is_dir():
            continue
        meta = job_dir / "job.json"
        if not meta.exists():
            continue
        try:
            data = json.loads(meta.read_text("utf-8"))
            created = float(data.get("created_at", meta.stat().st_mtime))
            if now - created > JOB_TTL_SECONDS:
                shutil.rmtree(job_dir, ignore_errors=True)
                continue
            job_id = str(data.get("id", ""))
            if not re.fullmatch(r"[a-f0-9]{12}", job_id) or job_id != job_dir.name:
                continue
            job = Job(id=job_id, url=data["url"], created_at=created)
            st = data.get("status", "error")
            if st == "running":
                st = "error"
                data["error"] = "Servidor reiniciado durante a clonagem."
                data["phase"] = "Interrompido"
            job.status = st
            job.phase = data.get("phase", "")
            job.progress = data.get("progress", 0)
            job.assets_done = data.get("assets_done", 0)
            job.assets_total = data.get("assets_total", 0)
            job.logs = data.get("logs", [])
            job.log_seq = max([int(l.get("seq", 0)) for l in job.logs if isinstance(l, dict)] or [0])
            job.result = data.get("result")
            job.error = data.get("error")
            if (job_dir / "clone.zip").exists() is False and job.status == "done":
                shutil.rmtree(job_dir, ignore_errors=True)
                continue
            JOBS[job.id] = job
        except Exception:
            continue


def cleanup_old_jobs():
    now = time.time()
    for jid, job in list(JOBS.items()):
        if now - job.created_at > JOB_TTL_SECONDS and job.status != "running":
            JOBS.pop(jid, None)
            lock = JOB_LOCKS.get(jid)
            if lock is not None and not lock.locked():
                JOB_LOCKS.pop(jid, None)
            shutil.rmtree(JOBS_DIR / jid, ignore_errors=True)


async def _sweeper_loop():
    while True:
        await asyncio.sleep(900)
        try:
            await asyncio.to_thread(cleanup_old_jobs)
        except Exception:
            pass


@asynccontextmanager
async def lifespan(app: FastAPI):
    validate_bind_config(os.environ.get("HOST", "127.0.0.1"), API_KEY)
    await asyncio.to_thread(_load_persisted_jobs)
    task = _spawn(_sweeper_loop())
    yield
    task.cancel()


app = FastAPI(title="DevFeraBoy Clonador", version=VERSION, docs_url=None, redoc_url=None, lifespan=lifespan)

# Gzip apenas para payloads textuais (HTML/JSON/CSS/JS/SVG): evita gastar CPU recomprimindo binários
from starlette.middleware.gzip import GZipMiddleware

_BINARY_SUFFIXES = (
    ".zip", ".png", ".jpg", ".jpeg", ".webp", ".gif", ".avif", ".ico", ".svgz",
    ".woff", ".woff2", ".ttf", ".otf", ".eot", ".pdf",
    ".mp4", ".webm", ".mov", ".mp3", ".ogg", ".wav", ".flac",
)


class SelectiveGZipMiddleware:
    def __init__(self, app):
        self.app = app
        self.gzip = GZipMiddleware(app, minimum_size=1024, compresslevel=5)

    async def __call__(self, scope, receive, send):
        if scope["type"] == "http":
            path = scope.get("path", "").lower()
            if (
                not path.endswith(_BINARY_SUFFIXES)
                and not path.endswith(("/download", "/wordpress", "/pdf", "/thumbnail", "/fullpage"))
            ):
                await self.gzip(scope, receive, send)
                return
        await self.app(scope, receive, send)


app.add_middleware(SelectiveGZipMiddleware)


@app.middleware("http")
async def import_cors_and_security(request: Request, call_next):
    # Anti DNS-rebinding: Host fora da lista permitida não recebe nada
    # (em especial o import_token de /api/config).
    if not _host_allowed(request.headers.get("host", "")):
        return JSONResponse(
            {"detail": "Host não permitido. Acesse pelo endereço local ou "
                       "adicione o host em CLONEAGENT_ALLOWED_HOSTS."},
            status_code=403,
        )
    # CORS liberado APENAS para /api/import (que exige X-CloneAgent-Token)
    if request.url.path == "/api/import":
        if request.method == "OPTIONS":
            return JSONResponse(
                {"ok": True},
                headers={
                    "Access-Control-Allow-Origin": "*",
                    "Access-Control-Allow-Methods": "POST, OPTIONS",
                    "Access-Control-Allow-Headers": "Content-Type, X-CloneAgent-Token",
                    "Access-Control-Max-Age": "86400",
                },
            )
        response = await call_next(request)
        response.headers["Access-Control-Allow-Origin"] = "*"
        return response

    # /api/config contém o token local: nunca entregar a origens cruzadas
    if request.url.path == "/api/config":
        sec_site = (request.headers.get("sec-fetch-site") or "").lower()
        origin = request.headers.get("origin")
        if sec_site == "cross-site":
            return JSONResponse({"detail": "Origem cruzada não permitida."}, status_code=403)
        if origin:
            oh = urlsplit(origin).netloc.lower()
            rh = (request.headers.get("host") or "").lower()
            if oh and oh != rh:
                return JSONResponse({"detail": "Origem não permitida."}, status_code=403)

    api_key_ok = False
    if API_KEY and request.url.path.startswith("/api/") and request.url.path != "/api/import":
        # Header (fetch da UI) OU cookie (download/prévia/thumbnail são <a>/<img>/
        # <iframe> comuns e não conseguem mandar header). O cookie só é emitido
        # para quem já provou conhecer a chave (/?key=... ou X-Api-Key válido).
        provided = request.headers.get("x-api-key", "") or request.cookies.get("cloneagent_api_key", "")
        api_key_ok = bool(provided) and secrets.compare_digest(provided, API_KEY)
        if not api_key_ok:
            return JSONResponse({"detail": "X-Api-Key inválida ou ausente."}, status_code=401)

    response = await call_next(request)
    if API_KEY and api_key_ok and request.url.path == "/api/config":
        response.set_cookie(
            "cloneagent_api_key", API_KEY, httponly=True, samesite="lax", path="/",
            secure=request.url.scheme == "https",
        )
    if request.url.path.startswith("/static/") and response.status_code == 200:
        # Estáticos locais versionados por deploy: evita revalidação a cada recarga/navegação
        response.headers.setdefault("Cache-Control", "public, max-age=86400")
    return response


class CloneRequest(BaseModel):
    url: str = Field(..., max_length=2000)
    render_js: bool = True
    scroll_lazy: bool = True
    js_mode: str = "none"
    include_scripts: Optional[bool] = None  # compatibilidade com clientes antigos
    include_media: bool = False
    sanitize_dom: bool = True
    optimize_css: bool = False
    iframe_placeholders: bool = True
    save_reference: bool = True
    validate_clone: bool = True
    max_pages: int = Field(1, ge=1, le=15)
    same_path_only: bool = False
    output_format: str = "zip"
    lang: str = "pt"

    def to_options(self) -> CloneOptions:
        mode = self.js_mode
        if self.include_scripts is True and mode == "none":
            mode = "full"
        return CloneOptions(
            render_js=self.render_js,
            scroll_lazy=self.scroll_lazy,
            js_mode=mode,
            include_media=self.include_media,
            sanitize_dom=self.sanitize_dom,
            optimize_css=self.optimize_css,
            iframe_placeholders=self.iframe_placeholders,
            save_reference=self.save_reference,
            validate_clone=self.validate_clone,
            max_pages=self.max_pages,
            same_path_only=self.same_path_only,
            output_format=self.output_format,
        )


class ImportRequest(BaseModel):
    url: str = Field(..., max_length=2000)
    html: str = Field(..., max_length=26 * 1024 * 1024)
    title: str = Field("", max_length=500)
    screenshot_data_url: Optional[str] = Field(None, max_length=20 * 1024 * 1024)
    prefetch_assets: list[str] = Field(default_factory=list, max_length=200)
    js_mode: str = "safe"
    include_media: bool = False
    sanitize_dom: bool = True
    optimize_css: bool = False
    iframe_placeholders: bool = True
    validate_clone: bool = True
    output_format: str = "zip"
    lang: str = "pt"


async def _execute_job(job: Job, opts: CloneOptions, import_req: Optional[ImportRequest] = None):
    job_dir = JOBS_DIR / job.id
    try:
        if import_req is not None:
            result = await run_import(
                url=import_req.url,
                html=import_req.html,
                title=import_req.title,
                screenshot_data_url=import_req.screenshot_data_url,
                prefetch_assets=import_req.prefetch_assets,
                job_dir=job_dir,
                opts=opts,
                log=job.log,
                set_phase=job.set_phase,
                set_asset_progress=job.set_asset_progress,
                cancel_event=job.cancel_event,
            )
        else:
            result = await run_clone(
                url=job.url,
                job_dir=job_dir,
                opts=opts,
                log=job.log,
                set_phase=job.set_phase,
                set_asset_progress=job.set_asset_progress,
                cancel_event=job.cancel_event,
            )
        if job.cancel_event.is_set():
            job.status = "cancelled"
            job.phase = "Cancelado"
            return
        job.result = result
        job.status = "done"
    except CloneCancelled:
        job.status = "cancelled"
        job.phase = "Cancelado"
        job.log("Clonagem cancelada pelo usuário.", "warn")
    except CloneError as exc:
        job.status = "error"
        job.phase = "Erro"
        job.error = str(exc)
        job.log(str(exc), "error")
    except Exception as exc:
        job.status = "error"
        job.phase = "Erro"
        job.error = f"Erro inesperado: {str(exc)[:240]}"
        job.log(job.error, "error")
    finally:
        try:
            await asyncio.to_thread(_persist_job, job)
        except Exception:
            pass


def _check_quota(request: Request):
    cleanup_old_jobs()
    running = sum(1 for j in JOBS.values() if j.status == "running")
    if running >= 3:
        raise HTTPException(status_code=429, detail="Há 3 clonagens em andamento. Aguarde uma finalizar.")
    client_ip = request.client.host if request.client else "unknown"
    if not rate_limiter.allow(client_ip):
        raise HTTPException(status_code=429, detail="Limite de requisições atingido. Tente novamente em alguns minutos.")


@app.post("/api/clone")
async def start_clone(req: CloneRequest, request: Request):
    _check_quota(request)
    try:
        normalized_url = await asyncio.to_thread(validate_public_url, req.url)
    except CloneError as exc:
        raise HTTPException(status_code=400, detail=translate_message(str(exc), normalize_lang(getattr(req, "lang", "pt"))))

    opts = req.to_options()
    job_id = uuid.uuid4().hex[:12]
    job = Job(id=job_id, url=normalized_url, lang=normalize_lang(req.lang))
    JOBS[job_id] = job
    job.log(f"URL validada: {normalized_url}", "info")
    if opts.max_pages > 1:
        job.log(f"Modo multi-página ativo: até {opts.max_pages} páginas internas (nav-first).", "info")

    _spawn(_execute_job(job, opts))
    return {"job_id": job_id}


@app.post("/api/import")
async def import_from_extension(req: ImportRequest, request: Request):
    token = request.headers.get("x-cloneagent-token", "")
    if not token or not secrets.compare_digest(token, IMPORT_TOKEN):
        raise HTTPException(status_code=401, detail="Token da extensão inválido. Copie o token na aba 'Extensão' do CloneAgent.")
    _check_quota(request)
    try:
        normalized_url = await asyncio.to_thread(validate_public_url, req.url)
    except CloneError as exc:
        raise HTTPException(status_code=400, detail=translate_message(str(exc), normalize_lang(getattr(req, "lang", "pt"))))

    opts = CloneOptions(
        render_js=False,
        scroll_lazy=False,
        js_mode=req.js_mode,
        include_media=req.include_media,
        sanitize_dom=req.sanitize_dom,
        optimize_css=False,
        iframe_placeholders=req.iframe_placeholders,
        save_reference=False,
        validate_clone=req.validate_clone,
        max_pages=1,
        output_format=req.output_format,
    )
    req.url = normalized_url
    job_id = uuid.uuid4().hex[:12]
    job = Job(id=job_id, url=normalized_url, lang=normalize_lang(req.lang))
    JOBS[job_id] = job
    job.log("Captura recebida da aba do navegador (extensão ou bookmarklet).", "info")
    _spawn(_execute_job(job, opts, import_req=req))
    return {"job_id": job_id, "open_url": f"/?job={job_id}"}


@app.get("/api/config")
async def get_config():
    return {
        "version": VERSION,
        "import_token": IMPORT_TOKEN,
        "api_key_required": bool(API_KEY),
    }


@app.get("/api/jobs/alive")
async def jobs_alive(ids: str = ""):
    """Checagem em lote para o histórico da UI: sempre 200 OK (evita 404s no console em jobs expirados)."""
    out: dict[str, bool] = {}
    for jid in ids.split(",")[:8]:
        jid = jid.strip()
        if re.fullmatch(r"[a-f0-9]{12}", jid):
            job = JOBS.get(jid)
            out[jid] = bool(job and job.status == "done")
    return {"alive": out}


@app.get("/api/jobs/{job_id}")
async def get_job(job_id: str):
    job = JOBS.get(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job não encontrado ou expirado.")
    return job.to_dict()


@app.delete("/api/jobs/{job_id}")
async def cancel_job(job_id: str):
    job = JOBS.get(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job não encontrado.")
    if job.status == "running":
        job.cancel_event.set()
        job.log("Solicitação de cancelamento recebida...", "warn")
    return {"ok": True}


def _job_paths(job_id: str) -> tuple[Job, Path]:
    job = JOBS.get(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job não encontrado ou expirado.")
    return job, JOBS_DIR / job_id


@app.get("/api/jobs/{job_id}/download")
async def download_zip(job_id: str):
    job, job_dir = _job_paths(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    zip_path = job_dir / "clone.zip"
    if not zip_path.exists():
        raise HTTPException(status_code=404, detail="Arquivo .zip não encontrado.")
    return FileResponse(zip_path, media_type="application/zip", filename=f"{job.result.get('slug', 'site')}-clone.zip")


@app.get("/api/jobs/{job_id}/single")
async def download_single(job_id: str, file: str = "index.html"):
    from singlefile import build_single_file

    job, job_dir = _job_paths(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    site_dir = (job_dir / "site").resolve()
    rel = urllib.parse.unquote(file).lstrip("/") or "index.html"
    target = (site_dir / rel).resolve()
    if site_dir not in target.parents or target.suffix.lower() != ".html" or not target.is_file():
        raise HTTPException(status_code=404, detail="Página HTML não encontrada.")

    page_url_map = {p["file"]: p["url"] for p in job.result.get("pages", [])}
    try:
        content = await asyncio.to_thread(build_single_file, site_dir, rel, page_url_map)
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Falha ao gerar HTML único: {exc}")

    pages = job.result.get("pages") or []
    is_main = rel == "index.html"
    base_slug = job.result.get("slug", "site") if is_main else Path(rel).stem[:48]
    filename = f"{base_slug}-unico.html"
    from fastapi.responses import Response
    return Response(
        content=content,
        media_type="text/html; charset=utf-8",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "X-Single-Size": str(len(content)),
            "X-Single-Pages": str(len(pages)),
        },
    )


@app.get("/api/jobs/{job_id}/wordpress")
async def download_wordpress(job_id: str):
    """ZIP de exportação WordPress: subpasta na hospedagem + template de tema filho.

    Passa pelo mesmo middleware de chave/cookie dos demais downloads.
    """
    from wordpress import build_wordpress_export, safe_slug

    job, job_dir = _job_paths(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    site_dir = job_dir / "site"
    if not site_dir.is_dir():
        raise HTTPException(status_code=404, detail="Pasta do clone não encontrada.")
    try:
        content = await asyncio.to_thread(build_wordpress_export, site_dir, job.result)
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Falha ao gerar exportação WordPress: {exc}")
    filename = f"{safe_slug(job.result.get('slug') or 'site')}-wordpress.zip"
    from fastapi.responses import Response
    return Response(
        content=content,
        media_type="application/zip",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


class Replacement(BaseModel):
    model_config = {"populate_by_name": True}

    from_: str = Field(..., alias="from", min_length=1, max_length=2000)
    to: str = Field(..., max_length=2000)


class EditRequest(BaseModel):
    # Limites alinhados ao editor.py (MAX_PAIRS=100, textos de até 2000).
    text_replacements: list[Replacement] = Field(default_factory=list, max_length=100)
    link_replacements: list[Replacement] = Field(default_factory=list, max_length=100)


@app.post("/api/jobs/{job_id}/edit")
async def edit_clone(job_id: str, req: EditRequest):
    """Editor pós-clone: troca textos/links no clone e reempacota o ZIP.

    Passa pelo mesmo middleware de chave dos demais endpoints /api/.
    """
    from editor import EditError, apply_edits, rebuild_package

    job, job_dir = _job_paths(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    site_dir = job_dir / "site"
    if not site_dir.is_dir():
        raise HTTPException(status_code=404, detail="Pasta do clone não encontrada.")

    text_pairs = [r.model_dump(by_alias=True) for r in req.text_replacements]
    link_pairs = [r.model_dump(by_alias=True) for r in req.link_replacements]

    def _run() -> dict:
        report = apply_edits(site_dir, text_pairs, link_pairs)
        if report["files_changed"]:
            rebuild_package(site_dir, job_dir)
        return report

    try:
        async with _job_lock(job_id):
            report = await asyncio.to_thread(_run)
    except EditError as exc:
        raise HTTPException(status_code=400, detail=translate_message(str(exc), normalize_lang(getattr(req, "lang", "pt"))))
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Falha ao aplicar edições: {exc}")
    return JSONResponse(report)


@app.post("/api/jobs/{job_id}/retry-failed")
async def retry_failed(job_id: str):
    """Tenta baixar de novo só os recursos que falharam, sem recapturar a página.

    Reescreve as referências recuperadas nos HTML/CSS, reempacota o ZIP e
    atualiza as estatísticas do job. Passa pelo mesmo middleware de chave
    dos demais endpoints /api/.
    """
    from retry_failed import RetryError

    job, job_dir = _job_paths(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    site_dir = job_dir / "site"
    if not site_dir.is_dir():
        raise HTTPException(status_code=404, detail="Pasta do clone não encontrada.")
    stats = job.result.get("stats") or {}
    failed_assets = stats.get("failed_assets") or []
    if not failed_assets:
        raise HTTPException(
            status_code=409,
            detail="Nenhum recurso falho registrado neste clone. "
                   "Clones feitos antes desta versão não guardam a lista — recapture a página.",
        )

    job.log(f"Tentando de novo {len(failed_assets)} recurso(s) que falharam...", "info")
    try:
        async with _job_lock(job_id):
            return await _retry_failed_locked(job, job_dir, site_dir, stats, failed_assets)
    except RetryError as exc:
        raise HTTPException(status_code=409, detail=str(exc))
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Falha ao tentar de novo: {exc}")


async def _retry_failed_locked(job, job_dir, site_dir, stats, failed_assets):
    from retry_failed import retry_failed_assets

    try:
        report = await retry_failed_assets(
            site_dir,
            job_dir,
            failed_assets,
            page_url=job.result.get("final_url") or job.url,
            options=job.result.get("options") or {},
            log=job.log,
            cancel_event=asyncio.Event(),
        )
    except RetryError as exc:
        raise HTTPException(status_code=409, detail=str(exc))
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Falha ao tentar de novo: {exc}")

    retry_stats = report.pop("retry_stats", {})
    merged = dict(stats)
    for key in ("css", "images", "fonts", "scripts", "media", "total_bytes",
                "css_bytes_before", "css_bytes_after", "reused_from_browser",
                "removed_trackers", "iframes_replaced"):
        merged[key] = int(merged.get(key) or 0) + int(retry_stats.get(key) or 0)
    merged["total_files"] = (
        merged.get("css", 0) + merged.get("images", 0) + merged.get("fonts", 0)
        + merged.get("scripts", 0) + merged.get("media", 0)
    )
    merged["failed_assets"] = report["still_failed"]
    merged["failed"] = len(report["still_failed"])
    job.result["stats"] = merged
    try:
        zip_path = job_dir / "clone.zip"
        if zip_path.exists():
            job.result["zip_size"] = zip_path.stat().st_size
    except OSError:
        pass
    job.log(
        f"Retry concluído: {len(report['recovered'])} recuperado(s), "
        f"{len(report['still_failed'])} ainda falhando.",
        "success" if report["recovered"] else "warn",
    )
    try:
        await asyncio.to_thread(_persist_job, job)
    except Exception:
        pass
    return JSONResponse(report)


@app.get("/api/jobs/{job_id}/validation")
async def job_validation(job_id: str):
    job, job_dir = _job_paths(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    report = job.result.get("validation")
    if not report:
        saved = job_dir / "site" / "validacao.json"
        if saved.exists():
            try:
                report = json.loads(saved.read_text("utf-8"))
            except Exception:
                report = None
    if not report:
        raise HTTPException(status_code=404, detail="Relatório de validação indisponível.")
    return JSONResponse(report)


@app.get("/api/jobs/{job_id}/files")
async def list_files(job_id: str):
    _, job_dir = _job_paths(job_id)
    f = job_dir / "files.json"
    if not f.exists():
        raise HTTPException(status_code=404, detail="Listagem indisponível.")
    return JSONResponse(json.loads(f.read_text("utf-8")))


@app.get("/api/jobs/{job_id}/thumbnail")
async def thumbnail(job_id: str):
    _, job_dir = _job_paths(job_id)
    thumb = job_dir / "thumbnail.jpg"
    if not thumb.exists():
        raise HTTPException(status_code=404, detail="Captura não disponível.")
    return FileResponse(thumb, media_type="image/jpeg", headers={"Cache-Control": "no-store"})


@app.get("/api/jobs/{job_id}/fullpage")
async def fullpage(job_id: str):
    _, job_dir = _job_paths(job_id)
    fp = job_dir / "fullpage.jpg"
    media = "image/jpeg"
    if not fp.exists():  # jobs antigos (v1.0.x) gravavam PNG
        fp = job_dir / "fullpage.png"
        media = "image/png"
    if not fp.exists():
        raise HTTPException(status_code=404, detail="Captura integral não disponível.")
    return FileResponse(fp, media_type=media, headers={"Cache-Control": "no-store"})


@app.get("/api/jobs/{job_id}/pdf")
async def reference_pdf(job_id: str):
    _, job_dir = _job_paths(job_id)
    pdf = job_dir / "referencia.pdf"
    if not pdf.exists():
        raise HTTPException(status_code=404, detail="PDF não disponível.")
    return FileResponse(pdf, media_type="application/pdf", filename="referencia.pdf")


@app.get("/api/jobs/{job_id}/html")
async def view_html(job_id: str, file: str = "index.html"):
    job, job_dir = _job_paths(job_id)
    if job.status != "done":
        raise HTTPException(status_code=409, detail="O clone ainda não está pronto.")
    site_dir = (job_dir / "site").resolve()
    target = (site_dir / urllib.parse.unquote(file).lstrip("/")).resolve()
    if site_dir not in target.parents or target.suffix.lower() not in (".html", ".htm") or not target.is_file():
        raise HTTPException(status_code=404, detail="Arquivo HTML não encontrado.")
    return PlainTextResponse(target.read_text("utf-8", errors="replace"))


@app.get("/api/jobs/{job_id}/site/{file_path:path}")
async def serve_clone(job_id: str, file_path: str = ""):
    _, job_dir = _job_paths(job_id)
    site_dir = (job_dir / "site").resolve()
    rel = urllib.parse.unquote(file_path).strip("/") or "index.html"
    target = (site_dir / rel).resolve()

    if target != site_dir and site_dir not in target.parents:
        raise HTTPException(status_code=403, detail="Caminho inválido.")
    if target.is_dir():
        target = target / "index.html"
    if not target.exists() or not target.is_file():
        raise HTTPException(status_code=404, detail="Arquivo não encontrado no clone.")

    suffix = target.suffix.lower()
    media_types = {
        ".html": "text/html; charset=utf-8",
        ".htm": "text/html; charset=utf-8",
        ".css": "text/css; charset=utf-8",
        ".js": "text/javascript; charset=utf-8",
        ".mjs": "text/javascript; charset=utf-8",
        ".json": "application/json; charset=utf-8",
        ".svg": "image/svg+xml",
        ".woff2": "font/woff2",
        ".woff": "font/woff",
        ".ttf": "font/ttf",
        ".otf": "font/otf",
        ".txt": "text/plain; charset=utf-8",
    }
    # Assets estáticos do clone são públicos dentro do job; CORS * permite @font-face/fetch
    # quando o iframe de prévia roda em origem opaca (sandbox="allow-scripts").
    headers = {
        "Cache-Control": "no-store",
        "X-Content-Type-Options": "nosniff",
        "Access-Control-Allow-Origin": "*",
        "Referrer-Policy": "no-referrer",
        # Sandbox em TODOS os arquivos do clone: um SVG malicioso aberto
        # direto não pode executar script na origem da API.
        "Content-Security-Policy": "sandbox",
    }
    if suffix in (".html", ".htm"):
        # Sandbox via header HTTP NÃO pode ser removido por scripts dentro do iframe.
        # Coincide com o atributo sandbox do iframe na UI para evitar aviso do Chromium.
        job = JOBS.get(job_id)
        opts = (job.result or {}).get("options", {}) if job else {}
        js_mode = opts.get("js_mode", "none")
        headers["Content-Security-Policy"] = (
            "sandbox allow-same-origin" if js_mode == "none" else "sandbox allow-scripts"
        )

    return FileResponse(target, media_type=media_types.get(suffix), headers=headers)


@app.get("/extension.zip")
async def download_extension():
    import io
    import zipfile

    ext_dir = BASE_DIR / "extension"
    if not ext_dir.exists():
        raise HTTPException(status_code=404, detail="Pasta da extensão não encontrada.")
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        for f in sorted(ext_dir.rglob("*")):
            if f.is_file() and not f.name.startswith("."):
                zf.write(f, arcname=f"cloneagent-extension/{f.relative_to(ext_dir).as_posix()}")
    buf.seek(0)
    from fastapi.responses import StreamingResponse
    return StreamingResponse(
        buf,
        media_type="application/zip",
        headers={"Content-Disposition": 'attachment; filename="cloneagent-extension.zip"'},
    )


@app.get("/favicon.ico", include_in_schema=False)
async def favicon_ico():
    return FileResponse(STATIC_DIR / "favicon.png", media_type="image/png", headers={"Cache-Control": "max-age=86400"})


@app.get("/")
async def index_page(request: Request):
    response = FileResponse(STATIC_DIR / "index.html", headers={"Cache-Control": "no-store"})
    key = request.query_params.get("key", "")
    if API_KEY and key and secrets.compare_digest(key, API_KEY):
        response.set_cookie(
            "cloneagent_api_key", API_KEY, httponly=True, samesite="lax", path="/",
            secure=request.url.scheme == "https",
        )
    return response


from fastapi.staticfiles import StaticFiles
app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")


@app.get("/healthz")
async def healthz():
    return {"ok": True, "app": APP_ID, "version": VERSION}
