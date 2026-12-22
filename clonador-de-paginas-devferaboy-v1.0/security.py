"""
Segurança de rede e controle de acesso local do CloneAgent.

- Bloqueio de SSRF (localhost, IPs privados/loopback/link-local/reservados).
- IP pinning com SNI + validação de CADA redirecionamento (mitiga DNS rebinding e
  redirects para rede interna / cloud metadata).
- Rate limit por IP para exposição em rede (não restringe 127.0.0.1).
- Token aleatório local exigido no endpoint /api/import (usado pela extensão).
"""

from __future__ import annotations

import ipaddress
import os
import re
import secrets
import socket
import time
import urllib.parse
from collections import defaultdict, deque
from pathlib import Path

import httpx


class CloneError(Exception):
    """Erro esperado com mensagem amigável ao usuário."""


class CloneCancelled(Exception):
    """Operação cancelada pelo usuário."""


class HttpStatusError(ValueError):
    """HTTP >= 400 com status e Retry-After (para backoff em 429/503)."""

    def __init__(self, status: int, retry_after: float | None = None):
        super().__init__(f"HTTP {status}")
        self.status = status
        self.retry_after = retry_after


def parse_retry_after(value: str | None) -> float | None:
    """Retry-After em segundos ou data HTTP; None se ausente/inválido."""
    if not value:
        return None
    value = value.strip()
    if value.isdigit():
        return float(value)
    try:
        from email.utils import parsedate_to_datetime
        from datetime import datetime, timezone
        dt = parsedate_to_datetime(value)
        if dt is not None:
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=timezone.utc)
            return max(0.0, (dt - datetime.now(timezone.utc)).total_seconds())
    except Exception:
        pass
    return None


def is_private_ip(ip_str: str) -> bool:
    try:
        ip = ipaddress.ip_address(ip_str)
    except ValueError:
        return True
    # not is_global cobre também faixas que is_private NÃO marca, como
    # CGNAT 100.64.0.0/10 (inclui 100.100.100.200, metadados de nuvem).
    return (
        not ip.is_global
        or ip.is_private
        or ip.is_loopback
        or ip.is_link_local
        or ip.is_multicast
        or ip.is_reserved
        or ip.is_unspecified
    )


def resolve_public_ip(host: str, port: int) -> str:
    """Resolve DNS sem cache e exige que TODOS os endereços retornados sejam públicos."""
    host_clean = host.strip("[]").lower()
    if host_clean in ("localhost", "localhost.localdomain") or host_clean.endswith((".local", ".internal", ".localhost")):
        raise CloneError("Endereços locais não são permitidos.")

    try:
        ipaddress.ip_address(host_clean)
        if is_private_ip(host_clean):
            raise CloneError("Endereços de rede privada/interna são bloqueados.")
        return host_clean
    except ValueError:
        pass

    try:
        infos = socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)
    except socket.gaierror:
        raise CloneError(f"Domínio não encontrado (DNS): {host}")

    ips: list[str] = []
    for info in infos:
        ip_str = info[4][0]
        if is_private_ip(ip_str):
            raise CloneError("Por segurança, endereços de rede privada/interna são bloqueados.")
        if ip_str not in ips:
            ips.append(ip_str)
    if not ips:
        raise CloneError(f"Nenhum endereço IP válido para: {host}")
    # Prefere IPv4 para compatibilidade quando disponível
    for ip_str in ips:
        if ":" not in ip_str:
            return ip_str
    return ips[0]


def normalize_url(url: str) -> str:
    url = (url or "").strip().strip("\x00\x01\x02\x03\x04\x05\x06\x07\x08\x0b\x0c\x0e\x0f")
    if not url:
        raise CloneError("Informe uma URL válida.")
    if url.startswith("//"):
        url = "https:" + url
    elif "://" not in url:
        url = "https://" + url
    try:
        parsed = urllib.parse.urlsplit(url)
        # Acessar .port pode lançar ValueError para portas inválidas (ex.: :abc, :99999);
        # isso precisa virar erro amigável (400), nunca um 500.
        port = parsed.port
        username = parsed.username
        password = parsed.password
        hostname = parsed.hostname
    except ValueError:
        raise CloneError("URL inválida (verifique o domínio e a porta).")
    if parsed.scheme not in ("http", "https"):
        raise CloneError("Apenas URLs http:// ou https:// são suportadas.")
    if not hostname:
        raise CloneError("Não foi possível identificar o domínio da URL.")
    if username or password:
        raise CloneError("URLs com usuário/senha embutidos não são suportadas.")

    host = hostname.rstrip(".").lower()
    try:
        ipaddress.ip_address(host)
        host_ascii = f"[{host}]" if ":" in host else host
    except ValueError:
        try:
            host_ascii = host.encode("idna").decode("ascii")
        except (UnicodeError, ValueError):
            raise CloneError("Domínio inválido na URL.")
    netloc = host_ascii if port is None else f"{host_ascii}:{port}"
    path = urllib.parse.quote(parsed.path or "/", safe="/%:@!$&'()*+,;=~._-")
    query = urllib.parse.quote(parsed.query, safe="=&%:@!$'()*+,;/?~._-")
    fragment = urllib.parse.quote(parsed.fragment, safe="=&%:@!$'()*+,;/?~._-")
    return urllib.parse.urlunsplit((parsed.scheme.lower(), netloc, path, query, fragment))


def tls_verify_enabled() -> bool:
    """TLS é verificado por padrão; CLONEAGENT_INSECURE_TLS=1 é um opt-in explícito
    para staging próprio com certificado autoassinado/expirado."""
    return os.environ.get("CLONEAGENT_INSECURE_TLS", "").strip().lower() not in ("1", "true", "yes", "sim")


def validate_public_url(url: str) -> str:
    url = normalize_url(url)
    parsed = urllib.parse.urlsplit(url)
    port = parsed.port or (443 if parsed.scheme == "https" else 80)
    if port not in (80, 443, 8080, 8443, 3000, 5000):
        # Evita uso como scanner de portas arbitrárias (SMTP, SSH, bancos etc.)
        if port < 1024:
            raise CloneError(f"Porta privilegiada não permitida: {port}")
    resolve_public_ip(parsed.hostname or "", port)
    return url


def is_safe_remote_url(url: str) -> bool:
    """Checagem léxica rápida (usada no route handler do Chromium)."""
    try:
        parsed = urllib.parse.urlsplit(url)
        if parsed.scheme not in ("http", "https"):
            return False
        host = (parsed.hostname or "").lower()
        if not host or host == "localhost" or host.endswith((".local", ".internal", ".localhost")):
            return False
        if re.fullmatch(r"[0-9.]+|\[?[0-9a-fA-F:]+\]?", host):
            return not is_private_ip(host.strip("[]"))
        return True
    except Exception:
        return False


def _pin_request(
    client: httpx.AsyncClient,
    method: str,
    url: str,
    headers: dict | None,
    timeout: float | None = None,
) -> httpx.Request:
    parsed = urllib.parse.urlsplit(url)
    host = parsed.hostname or ""
    port = parsed.port or (443 if parsed.scheme == "https" else 80)
    ip = resolve_public_ip(host, port)

    host_for_header = f"[{host}]" if ":" in host and not host.startswith("[") else host
    host_hdr = host_for_header if parsed.port is None else f"{host_for_header}:{parsed.port}"
    req_headers = dict(headers or {})
    req_headers["Host"] = host_hdr

    ip_part = f"[{ip}]" if ":" in ip else ip
    default_port = 443 if parsed.scheme == "https" else 80
    netloc = ip_part if port == default_port else f"{ip_part}:{port}"
    path = parsed.path or "/"
    if parsed.query:
        path += "?" + parsed.query

    pinned_url = f"{parsed.scheme}://{netloc}{path}"
    extensions = {"sni_hostname": host} if parsed.scheme == "https" else {}
    return client.build_request(
        method, pinned_url, headers=req_headers, extensions=extensions, timeout=timeout
    )


async def pinned_get(
    client: httpx.AsyncClient,
    url: str,
    headers: dict | None = None,
    max_bytes: int | None = None,
    max_redirects: int = 6,
    timeout: float | None = None,
) -> tuple[bytes, str, str]:
    """
    GET com IP pinning e validação de cada redirect.
    Retorna (corpo, content_type, url_lógica_final).
    """
    current = normalize_url(url)
    for _ in range(max_redirects + 1):
        req = _pin_request(client, "GET", current, headers, timeout=timeout)
        resp = await client.send(req, follow_redirects=False)
        try:
            if resp.status_code in (301, 302, 303, 307, 308):
                loc = resp.headers.get("location")
                if not loc:
                    raise ValueError(f"HTTP {resp.status_code} sem Location")
                current = urllib.parse.urljoin(current, loc)
                if not is_safe_remote_url(current):
                    raise CloneError("Redirecionamento para endereço interno bloqueado.")
                continue

            if resp.status_code >= 400:
                raise HttpStatusError(
                    resp.status_code,
                    parse_retry_after(resp.headers.get("retry-after")),
                )

            ctype = resp.headers.get("content-type", "")
            clen = resp.headers.get("content-length")
            if max_bytes and clen and clen.isdigit() and int(clen) > max_bytes:
                raise ValueError(f"arquivo maior que {max_bytes // (1024 * 1024)} MB")

            chunks: list[bytes] = []
            size = 0
            async for chunk in resp.aiter_bytes(65536):
                size += len(chunk)
                if max_bytes and size > max_bytes:
                    raise ValueError(f"arquivo maior que {max_bytes // (1024 * 1024)} MB")
                chunks.append(chunk)
            return b"".join(chunks), ctype, current
        finally:
            await resp.aclose()

    raise ValueError("muitos redirecionamentos")


class RateLimiter:
    """Janela deslizante em memória (aplicada apenas a clientes não-loopback)."""

    def __init__(self, max_requests: int = 12, window_seconds: int = 600):
        self.max_requests = max_requests
        self.window = window_seconds
        self.hits: dict[str, deque[float]] = defaultdict(deque)

    def allow(self, key: str) -> bool:
        if key in ("127.0.0.1", "::1", "localhost", "testclient"):
            return True
        now = time.monotonic()
        q = self.hits[key]
        while q and now - q[0] > self.window:
            q.popleft()
        if len(q) >= self.max_requests:
            return False
        q.append(now)
        if len(self.hits) > 4096:
            stale = [k for k, v in self.hits.items() if not v or now - v[-1] > self.window]
            for k in stale[:1024]:
                self.hits.pop(k, None)
        return True


def get_or_create_token(path: Path) -> str:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        tok = path.read_text("utf-8").strip()
        if len(tok) >= 24:
            return tok
    tok = secrets.token_urlsafe(32)
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(tok)
    except OSError:
        path.write_text(tok, "utf-8")
    try:
        path.chmod(0o600)
    except OSError:
        pass
    return tok
