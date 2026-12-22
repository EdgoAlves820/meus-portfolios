"""
Captura de páginas: Chromium headless (Playwright) ou HTTP rápido com IP pinning.

Responsável por:
- Sessão única de navegador para 1..N páginas (crawler nav-first).
- Preparação de lazy-load e higiene de DOM (cookies/overlays, menus abertos no scroll,
  saída de :hover/focus, animações levadas ao estado final).
- Reuso das respostas já baixadas pelo navegador (CSS/imagens/fontes).
- Captura integral JPEG (até 16000px) + PDF de referência com estilos de tela.
- Coleta de CSS Rule Usage (CDP) em 1440px e 390px para otimização segura.
"""

from __future__ import annotations

import asyncio
import os
import re
import time
import urllib.parse
from typing import Callable, Optional

from bs4 import BeautifulSoup

from models import CaptureBundle, CapturedPage, CloneOptions
from security import (
    CloneCancelled,
    CloneError,
    is_safe_remote_url,
    pinned_get,
    resolve_public_ip,
    tls_verify_enabled,
    validate_public_url,
)

DESKTOP_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/131.0.0.0 Safari/537.36"
)

LogFn = Callable[[str, str], None]

TRACKING_PARAMS = {"utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "fbclid", "gclid", "ref_src"}
SKIP_EXTENSIONS = (
    ".pdf", ".zip", ".rar", ".7z", ".tar", ".gz", ".dmg", ".exe", ".msi",
    ".jpg", ".jpeg", ".png", ".webp", ".avif", ".gif", ".svg", ".ico",
    ".mp4", ".webm", ".mp3", ".ogg", ".wav", ".woff", ".woff2", ".ttf", ".otf", ".css", ".js",
    ".xml", ".json", ".rss", ".atom",
)
SKIP_PATH_HINTS = ("logout", "log-out", "signout", "sign-out", "add-to-cart", "add_to_cart", "checkout", "wp-login", "replytocom", "/share", "print=")

# Seletores conhecidos de banners de cookies / consentimento / paywalls de consentimento
COOKIE_SELECTORS = [
    "#onetrust-consent-sdk", "#onetrust-banner-sdk", ".onetrust-pc-dark-filter", "#onetrust-button-group-parent",
    "#CybotCookiebotDialog", "#CybotCookiebotDialogBodyUnderlay", "#CybotCookiebotDialogBodyLevelButtonLevelOptinAllowAll",
    "#didomi-host", "#didomi-popup", ".didomi-popup-container", ".didomi-consent-popup-overlay",
    "#qc-cmp2-container", "#qc-cmp2-ui", ".qc-cmp2-summary",
    "#usercentrics-root", "#usercentrics-cmp-ui",
    ".cc-window", ".cc-banner", ".cc-overlay",
    "#cookie-law-info-bar", ".cli-modal", ".cli-tab-container",
    ".osano-cm-window", ".osano-cm-dialog", "#hs-eu-cookie-confirmation", ".hs-cookie-consent",
    ".truste_box_overlay", "#truste-consent-track", "#truste-consent-content",
    ".fc-consent-root", ".fc-dialog-container", ".fc-dialog-overlay",
    "#cmpbox", "#cmpbox2", ".cmp-overlay", ".sp_veil", "[id^='sp_message_container']",
    "[data-testid='cookie-banner']", "[data-testid='consent-banner']", "[aria-label='Cookie banner']",
    ".cookie-consent-banner", "#cookie-consent-banner", "#cookie-notice", ".cookie-notice-container",
    "#gdpr-banner", ".gdpr-cookie-notice", "#laravel-cookie-consent", ".js-cookie-consent",
]
COOKIE_SELECTORS_CSS = ", ".join(COOKIE_SELECTORS)

PREPARE_SCROLL_JS = """() => {
    for (const img of document.querySelectorAll('img[loading="lazy"]')) {
        img.loading = 'eager';
    }
    const expanded = [];
    for (const el of document.querySelectorAll('[aria-expanded]')) {
        expanded.push([el, el.getAttribute('aria-expanded')]);
    }
    const detailsOpen = new Set(Array.from(document.querySelectorAll('details[open]')));
    window.__caState = { expanded, detailsOpen };
}"""

SCROLL_JS = """async () => {
    const sleep = (ms) => new Promise(r => setTimeout(r, ms));
    const step = Math.max(420, Math.floor(window.innerHeight * 0.85));
    let y = 0;
    let steps = 0;
    const maxY = Math.min(document.documentElement.scrollHeight || document.body.scrollHeight || 0, 24000);
    while (y < maxY && steps < 24) {
        window.scrollTo(0, y);
        y += step;
        steps++;
        await sleep(200);
    }
    window.scrollTo(0, document.documentElement.scrollHeight);
    await sleep(350);
    window.scrollTo(0, 0);
    await sleep(250);
}"""

SANITIZE_JS = """({ removeCookies, freezeAnimations }) => {
    const report = { cookies: 0, menus: 0 };

    if (removeCookies) {
        for (const el of document.querySelectorAll(%s)) {
            if (el && el.parentNode) { el.remove(); report.cookies++; }
        }
        // Heurística para banners fixos de cookies sem ID conhecido
        const cookieRe = /(cookies?|consentimento|privacy preferences|preferências de privacidade)/i;
        const btnRe = /(aceit|accept|concord|agree|rejeit|reject|allow all|permitir)/i;
        const vw = window.innerWidth, vh = window.innerHeight;
        for (const el of Array.from(document.querySelectorAll('body *'))) {
            if (!el.isConnected) continue;
            const tag = el.tagName;
            if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'SVG' || tag === 'MAIN' || tag === 'NAV' || tag === 'HEADER') continue;
            const rect = el.getBoundingClientRect();
            if (rect.width < vw * 0.5 || rect.height < 36 || rect.height > vh * 0.75) continue;
            const cs = getComputedStyle(el);
            if (cs.position !== 'fixed') continue;
            const txt = (el.innerText || '').slice(0, 900);
            if (txt.length > 900 || !cookieRe.test(txt)) continue;
            const btns = el.querySelectorAll('button, a[role="button"], input[type="button"]');
            if (btns.length && Array.from(btns).some(b => btnRe.test(b.innerText || b.value || b.getAttribute('aria-label') || ''))) {
                el.remove();
                report.cookies++;
            }
        }
        // Destrava rolagem presa por modal de consentimento
        for (const root of [document.documentElement, document.body]) {
            if (root) {
                const cs = getComputedStyle(root);
                if (cs.overflow === 'hidden' || cs.overflowY === 'hidden') {
                    root.style.setProperty('overflow', 'auto', 'important');
                    root.style.setProperty('overflow-y', 'auto', 'important');
                }
                root.classList.remove('modal-open', 'no-scroll', 'noscroll', 'overflow-hidden', 'didomi-popup-open', 'onetrust-pc-open');
            }
        }
    }

    // Restaura menus que abriram por acidente durante o scroll automático
    const st = window.__caState;
    if (st) {
        for (const [el, val] of st.expanded) {
            if (el.isConnected && el.getAttribute('aria-expanded') !== val) {
                el.setAttribute('aria-expanded', val);
                report.menus++;
            }
        }
        for (const d of document.querySelectorAll('details[open]')) {
            if (!st.detailsOpen.has(d) && d.closest('nav, header')) {
                d.removeAttribute('open');
                report.menus++;
            }
        }
    }
    if (document.activeElement && document.activeElement !== document.body) {
        try { document.activeElement.blur(); } catch (_) {}
    }

    if (freezeAnimations) {
        const style = document.createElement('style');
        style.setAttribute('data-cloneagent', 'motion-freeze');
        style.textContent = '*,*::before,*::after{animation-duration:.001s!important;animation-delay:0s!important;animation-iteration-count:1!important;transition-duration:0s!important;transition-delay:0s!important;scroll-behavior:auto!important}';
        document.head.appendChild(style);
    }
    return report;
}""" % (repr(COOKIE_SELECTORS_CSS),)

NORMALIZE_LAZY_JS = """() => {
    for (const img of document.querySelectorAll('img')) {
        const src = img.getAttribute('src');
        if (!src || src.startsWith('data:image/gif')) {
            const lazy = img.getAttribute('data-src') || img.getAttribute('data-lazy-src')
                || img.getAttribute('data-original') || img.getAttribute('data-url');
            if (lazy) img.setAttribute('src', lazy);
        }
        if (!img.getAttribute('srcset')) {
            const lazySet = img.getAttribute('data-srcset') || img.getAttribute('data-lazy-srcset');
            if (lazySet) img.setAttribute('srcset', lazySet);
        }
        img.removeAttribute('loading');
    }
    for (const srcEl of document.querySelectorAll('source')) {
        if (!srcEl.getAttribute('srcset')) {
            const lazySet = srcEl.getAttribute('data-srcset') || srcEl.getAttribute('data-lazy-srcset');
            if (lazySet) srcEl.setAttribute('srcset', lazySet);
        }
        if (!srcEl.getAttribute('src') && srcEl.getAttribute('data-src')) {
            srcEl.setAttribute('src', srcEl.getAttribute('data-src'));
        }
    }
    for (const ns of document.querySelectorAll('noscript')) {
        const prev = ns.previousElementSibling;
        if (prev && prev.tagName === 'IMG' && !prev.getAttribute('src')) {
            const tmp = document.createElement('div');
            tmp.innerHTML = ns.textContent;
            const inner = tmp.querySelector('img');
            if (inner && inner.getAttribute('src')) {
                prev.setAttribute('src', inner.getAttribute('src'));
            }
        }
    }
}"""

EXTRACT_LINKS_JS = """() => {
    const pick = (root) => Array.from(root.querySelectorAll('a[href]'))
        .map(a => a.href)
        .filter(h => h && /^https?:/.test(h));
    const nav = Array.from(document.querySelectorAll('header a[href], nav a[href], [role="navigation"] a[href]'))
        .map(a => a.href).filter(h => h && /^https?:/.test(h));
    const body = pick(document.body || document);
    return { nav, body };
}"""


def normalize_link(href: str) -> Optional[str]:
    try:
        u = urllib.parse.urldefrag(href)[0]
        p = urllib.parse.urlsplit(u)
        if p.scheme not in ("http", "https") or not p.hostname:
            return None
        path = p.path or "/"
        low_path = path.lower()
        if low_path.endswith(SKIP_EXTENSIONS):
            return None
        low_full = (path + "?" + p.query).lower()
        if any(h in low_full for h in SKIP_PATH_HINTS):
            return None
        qs = [(k, v) for k, v in urllib.parse.parse_qsl(p.query, keep_blank_values=True) if k.lower() not in TRACKING_PARAMS]
        query = urllib.parse.urlencode(qs)
        if path != "/" and path.endswith("/"):
            path = path.rstrip("/")
        if low_path.endswith("/index.html"):
            path = path[: -len("index.html")] or "/"
            path = path.rstrip("/") or "/"
        netloc = p.netloc.lower()
        if (p.scheme == "https" and netloc.endswith(":443")) or (p.scheme == "http" and netloc.endswith(":80")):
            netloc = netloc.rsplit(":", 1)[0]
        return urllib.parse.urlunsplit((p.scheme.lower(), netloc, path, query, ""))
    except Exception:
        return None


def filter_crawl_links(raw_links: dict, current_url: str, start_url: str, seen: set[str], same_path_only: bool) -> list[str]:
    origin = urllib.parse.urlsplit(start_url)
    start_dir = origin.path if origin.path.endswith("/") else origin.path.rsplit("/", 1)[0] + "/"
    cur_norm = normalize_link(current_url)
    out: list[str] = []
    local_seen: set[str] = set()
    for group in (raw_links.get("nav", []), raw_links.get("body", [])):
        for href in group:
            n = normalize_link(urllib.parse.urljoin(current_url, href))
            if not n or n in local_seen or n == cur_norm:
                continue
            if normalize_link(start_url) == n:
                continue
            p = urllib.parse.urlsplit(n)
            current_origin = urllib.parse.urlsplit(current_url)
            # A URL inicial pode redirecionar (www -> domínio raiz, http -> https):
            # links internos são os do domínio FINAL, não só os da URL digitada.
            if p.netloc not in (origin.netloc, current_origin.netloc):
                continue
            if same_path_only and not (p.path + "/").startswith(start_dir):
                continue
            local_seen.add(n)
            if n not in seen:
                out.append(n)
    return out


def _merge_prefetched(
    responses: list,
    prefetched: dict[str, tuple[bytes, str]],
    budget_box: list[int],
    include_scripts: bool = False,
) -> int:
    added = 0
    for r in responses:
        if budget_box[0] <= 0 or len(prefetched) >= 400:
            break
        try:
            if r.status != 200 or r.request.resource_type not in (("stylesheet", "image", "font", "script") if include_scripts else ("stylesheet", "image", "font")):
                continue
            u = urllib.parse.urldefrag(r.url)[0]
            if u in prefetched or not is_safe_remote_url(u):
                continue
            body = r.body()
            if body and len(body) <= 15 * 1024 * 1024:
                prefetched[u] = (body, r.headers.get("content-type", ""))
                budget_box[0] -= len(body)
                added += 1
        except Exception:
            continue
    return added


def capture_with_browser_sync(
    start_url: str,
    opts: CloneOptions,
    log: LogFn,
    cancel_event: asyncio.Event,
) -> CaptureBundle:
    """Executa em thread dedicada (asyncio.to_thread) isolando o Playwright do loop do servidor."""
    from playwright.sync_api import sync_playwright

    bundle = CaptureBundle()
    budget_box = [100 * 1024 * 1024]

    log("Iniciando motor Chromium...", "info")
    with sync_playwright() as p:
        browser = p.chromium.launch(
            args=["--no-sandbox", "--disable-dev-shm-usage", "--disable-blink-features=AutomationControlled"]
        )
        try:
            context = browser.new_context(
                viewport={"width": opts.viewport_width, "height": opts.viewport_height},
                user_agent=DESKTOP_UA,
                locale="pt-BR",
                device_scale_factor=1,
                ignore_https_errors=not tls_verify_enabled(),
            )
            page = context.new_page()
            responses: list = []
            page.on("response", lambda r: responses.append(r))

            dns_cache: dict[tuple[str, int], bool] = {}

            def guard_route(route):
                req_url = route.request.url
                if req_url.startswith(("http://", "https://")):
                    if not is_safe_remote_url(req_url):
                        return route.abort()
                    # Anti-SSRF/DNS-rebinding também nos sub-recursos e redirects do
                    # Chromium: hostname público que resolve para IP privado é barrado.
                    try:
                        parsed_req = urllib.parse.urlsplit(req_url)
                        req_host = parsed_req.hostname or ""
                        req_port = parsed_req.port or (443 if parsed_req.scheme == "https" else 80)
                    except ValueError:
                        return route.abort()
                    cache_key = (req_host.lower(), req_port)
                    ok = dns_cache.get(cache_key)
                    if ok is None:
                        try:
                            resolve_public_ip(req_host, req_port)
                            ok = True
                        except Exception:
                            ok = False
                        dns_cache[cache_key] = ok
                    if not ok:
                        return route.abort()
                if route.request.resource_type == "media":
                    return route.abort()
                return route.continue_()

            page.route("**/*", guard_route)

            cdp = None
            sheets: dict[str, str] = {}
            if opts.optimize_css:
                try:
                    cdp = context.new_cdp_session(page)
                    cdp.on("CSS.styleSheetAdded", lambda ev: sheets.__setitem__(
                        ev["header"]["styleSheetId"], ev["header"].get("sourceURL") or ""
                    ))
                    cdp.send("DOM.enable")
                    cdp.send("CSS.enable")
                    cdp.send("CSS.startRuleUsageTracking")
                except Exception as exc:
                    log(f"Cobertura de CSS indisponível ({str(exc)[:80]}); seguindo sem poda.", "warn")
                    cdp = None

            queue: list[str] = [start_url]
            seen: set[str] = {normalize_link(start_url) or start_url}
            first_origin = urllib.parse.urlsplit(start_url).netloc

            while queue and len(bundle.pages) < opts.max_pages:
                if cancel_event.is_set():
                    raise CloneCancelled()
                target = queue.pop(0)
                idx = len(bundle.pages) + 1
                label = f"[{idx}/{opts.max_pages}] " if opts.max_pages > 1 else ""
                log(f"{label}Abrindo {target} ...", "info")
                responses.clear()

                try:
                    resp = page.goto(target, wait_until="domcontentloaded", timeout=40000)
                    if resp is not None and resp.status >= 400:
                        # Não entregar página de erro/desafio como se fosse clone pronto
                        # (o modo HTTP rápido já tratava assim; agora é consistente).
                        if idx == 1:
                            hint = " Use 'Capturar esta aba' se a página exige login ou bloqueia robôs." if resp.status in (401, 403, 429) else ""
                            raise CloneError(f"O servidor respondeu HTTP {resp.status} para {target}.{hint}")
                        log(f"{label}Ignorando link com HTTP {resp.status}: {target}", "warn")
                        continue
                except CloneError:
                    raise
                except Exception as exc:
                    msg = str(exc).splitlines()[0][:160]
                    if idx == 1:
                        raise CloneError(f"Falha ao abrir a página no navegador: {msg}")
                    log(f"{label}Ignorando link com falha: {msg}", "warn")
                    continue

                try:
                    page.wait_for_load_state("networkidle", timeout=7000)
                except Exception:
                    pass

                try:
                    if opts.scroll_lazy:
                        page.evaluate(PREPARE_SCROLL_JS)
                        page.evaluate(SCROLL_JS)
                    else:
                        page.evaluate(PREPARE_SCROLL_JS)
                except Exception as exc:
                    log(f"{label}Preparação de lazy-load falhou ({str(exc).splitlines()[0][:80]}); capturando assim mesmo.", "warn")

                if cancel_event.is_set():
                    raise CloneCancelled()

                # Cobertura também no viewport mobile (390px) antes de congelar o DOM
                if cdp is not None:
                    try:
                        page.set_viewport_size({"width": 390, "height": 844})
                        page.evaluate("async () => { window.scrollTo(0, 800); await new Promise(r=>setTimeout(r,350)); window.scrollTo(0,0); }")
                        page.wait_for_timeout(350)
                        page.set_viewport_size({"width": opts.viewport_width, "height": opts.viewport_height})
                        page.wait_for_timeout(300)
                    except Exception:
                        page.set_viewport_size({"width": opts.viewport_width, "height": opts.viewport_height})

                try:
                    report = page.evaluate(
                        SANITIZE_JS,
                        {"removeCookies": opts.sanitize_dom, "freezeAnimations": opts.sanitize_dom},
                    )
                    if opts.sanitize_dom and (report.get("cookies") or report.get("menus")):
                        log(
                            f"{label}Higiene de DOM: {report.get('cookies', 0)} banner(s)/overlay(s) removido(s), "
                            f"{report.get('menus', 0)} menu(s) restaurado(s).",
                            "info",
                        )
                    page.evaluate(NORMALIZE_LAZY_JS)
                    # Tira o ponteiro de cima de qualquer elemento para limpar :hover residual
                    try:
                        cdp_hover = cdp or context.new_cdp_session(page)
                        cdp_hover.send("Input.dispatchMouseEvent", {
                            "type": "mouseMoved", "x": opts.viewport_width + 40, "y": opts.viewport_height + 40
                        })
                    except Exception:
                        pass
                    page.wait_for_timeout(200)
                except Exception:
                    pass

                final_url = page.url
                if not is_safe_remote_url(final_url):
                    raise CloneError("Redirecionamento para endereço interno bloqueado.")

                title = (page.title() or "").strip()
                raw_links = {"nav": [], "body": []}
                if opts.max_pages > 1 and len(bundle.pages) + 1 < opts.max_pages:
                    try:
                        raw_links = page.evaluate(EXTRACT_LINKS_JS)
                    except Exception:
                        pass

                viewport_shot = None
                desktop_shot = None
                mobile_shot = None
                fullpage_shot = None
                pdf_bytes = None
                if idx == 1:
                    try:
                        viewport_shot = page.screenshot(type="jpeg", quality=78, full_page=False)
                    except Exception:
                        pass
                    if opts.validate_clone:
                        try:
                            desktop_shot = page.screenshot(type="png", full_page=False)
                        except Exception:
                            pass
                    if opts.save_reference:
                        try:
                            h = page.evaluate("Math.min(document.documentElement.scrollHeight || 0, document.body.scrollHeight || 0)")
                            # JPEG: PNG full-page de página longa passava de
                            # 100 MB e inchava o ZIP; JPEG q72 fica em poucos MB.
                            if h and h <= 16000:
                                fullpage_shot = page.screenshot(type="jpeg", quality=72, full_page=True)
                            else:
                                fullpage_shot = page.screenshot(
                                    type="jpeg", quality=72,
                                    clip={"x": 0, "y": 0, "width": opts.viewport_width, "height": 16000},
                                )
                                log("Página muito longa: captura integral limitada aos primeiros 16.000px.", "warn")
                        except Exception as exc:
                            log(f"Não foi possível gerar a captura integral: {str(exc)[:80]}", "warn")
                        try:
                            page.emulate_media(media="screen")
                            pdf_bytes = page.pdf(
                                format="A4",
                                print_background=True,
                                margin={"top": "10mm", "bottom": "10mm", "left": "8mm", "right": "8mm"},
                            )
                        except Exception as exc:
                            log(f"PDF de referência indisponível ({str(exc).splitlines()[0][:70]}).", "warn")

                html = page.content()
                if idx == 1 and opts.validate_clone:
                    # Captura mobile do original DEPOIS de ler o DOM desktop,
                    # para a comparação visual do validador não alterar o clone.
                    try:
                        page.set_viewport_size({"width": 390, "height": 844})
                        page.wait_for_timeout(450)
                        page.evaluate("window.scrollTo(0, 0)")
                        page.wait_for_timeout(150)
                        mobile_shot = page.screenshot(type="png", full_page=False)
                    except Exception:
                        pass
                    finally:
                        try:
                            page.set_viewport_size(
                                {"width": opts.viewport_width, "height": opts.viewport_height})
                        except Exception:
                            pass
                added = _merge_prefetched(responses, bundle.prefetched, budget_box, include_scripts=opts.include_scripts)
                log(
                    f"{label}DOM capturado ({len(html) / 1024:.0f} KB)"
                    + (f" · {added} recursos reaproveitados do navegador." if added else "."),
                    "success",
                )

                links = filter_crawl_links(raw_links, final_url, start_url, seen, opts.same_path_only)
                bundle.pages.append(
                    CapturedPage(
                        url=final_url,
                        html=html,
                        title=title,
                        links=links,
                        viewport_shot=viewport_shot,
                        desktop_shot=desktop_shot,
                        mobile_shot=mobile_shot,
                        fullpage_shot=fullpage_shot,
                        pdf_bytes=pdf_bytes,
                    )
                )

                final_norm = normalize_link(final_url)
                if final_norm:
                    seen.add(final_norm)
                if idx == 1:
                    # Domínio final após redirects é a origem real do mini-site
                    first_origin = urllib.parse.urlsplit(final_url).netloc

                for nxt in links:
                    if len(bundle.pages) + len(queue) >= opts.max_pages:
                        break
                    if nxt not in seen:
                        seen.add(nxt)
                        queue.append(nxt)

                # Garante que páginas seguintes permaneçam no mesmo domínio de origem
                queue = [q for q in queue if urllib.parse.urlsplit(q).netloc == first_origin]

            if cdp is not None:
                try:
                    usage = cdp.send("CSS.stopRuleUsageTracking").get("ruleUsage", [])
                    by_sid: dict[str, list[tuple[int, int]]] = {}
                    for item in usage:
                        if item.get("used"):
                            by_sid.setdefault(item["styleSheetId"], []).append(
                                (int(item["startOffset"]), int(item["endOffset"]))
                            )
                    prunable = 0
                    page_urls = {pg.url for pg in bundle.pages}
                    for sid, url in sheets.items():
                        if not url or sid not in by_sid or url in page_urls:
                            # sourceURL == URL da página é <style> inline, não folha externa:
                            # misturar os intervalos dela com os de um .css podaria errado.
                            continue
                        try:
                            txt = cdp.send("CSS.getStyleSheetText", {"styleSheetId": sid}).get("text", "")
                            if txt:
                                if url in bundle.css_texts and bundle.css_texts[url] != txt:
                                    continue
                                if url not in bundle.css_texts:
                                    prunable += 1
                                bundle.css_texts[url] = txt
                                bundle.css_used_ranges.setdefault(url, []).extend(by_sid[sid])
                        except Exception:
                            continue
                    log(f"Cobertura de CSS coletada em {prunable} folha(s) de estilo (1440px + 390px).", "info")
                except Exception as exc:
                    log(f"Falha ao ler cobertura de CSS: {str(exc)[:80]}", "warn")

            return bundle
        finally:
            browser.close()


def _extract_links_from_html(html: str, base_url: str) -> dict:
    soup = BeautifulSoup(html, "lxml")
    effective_base = base_url
    base_tag = soup.find("base", href=True)
    if base_tag:
        candidate = urllib.parse.urljoin(base_url, base_tag["href"].strip())
        if candidate.startswith(("http://", "https://")):
            effective_base = candidate
    nav = [urllib.parse.urljoin(effective_base, a["href"]) for a in soup.select("header a[href], nav a[href], [role='navigation'] a[href]")]
    body = [urllib.parse.urljoin(effective_base, a["href"]) for a in soup.find_all("a", href=True)]
    return {"nav": nav, "body": body}


def _decode_html(data: bytes, content_type: str) -> str:
    """Decodifica HTML respeitando charset do header e do <meta> (ex.: ISO-8859-1)."""
    candidates: list[str] = []
    m = re.search(r"charset=([\w-]+)", content_type or "", re.I)
    if m:
        candidates.append(m.group(1))
    m2 = re.search(rb"<meta[^>]+charset\s*=\s*[\"']?([\w-]+)", data[:4096], re.I)
    if m2:
        candidates.append(m2.group(1).decode("ascii", "ignore"))
    candidates.append("utf-8")
    for enc in candidates:
        try:
            return data.decode(enc)
        except (LookupError, UnicodeDecodeError):
            continue
    return data.decode("utf-8", errors="replace")


async def capture_fast(
    start_url: str,
    opts: CloneOptions,
    log: LogFn,
    cancel_event: asyncio.Event,
) -> CaptureBundle:
    """Modo HTTP rápido com IP pinning (sem Chromium / sem PNG / sem cobertura CDP)."""
    import httpx

    if opts.optimize_css:
        log("Otimização de CSS por cobertura exige o Chromium; usando CSS completo.", "warn")
    bundle = CaptureBundle()
    queue = [start_url]
    seen = {normalize_link(start_url) or start_url}
    headers = {"User-Agent": DESKTOP_UA, "Accept-Language": "pt-BR,pt;q=0.9,en;q=0.8"}

    async with httpx.AsyncClient(verify=tls_verify_enabled(), trust_env=False, timeout=30.0) as fast_client:
        while queue and len(bundle.pages) < opts.max_pages:
            if cancel_event.is_set():
                raise CloneCancelled()
            target = queue.pop(0)
            idx = len(bundle.pages) + 1
            log(f"Baixando HTML ({idx}/{opts.max_pages}): {target}", "info")
            try:
                data, ctype, final_url = await pinned_get(
                    fast_client, target, headers=headers, max_bytes=25 * 1024 * 1024
                )
            except Exception as exc:
                if idx == 1:
                    raise CloneError(f"Falha ao baixar a página: {str(exc)[:160]}")
                log(f"Ignorando link com falha: {str(exc)[:100]}", "warn")
                continue

            text = _decode_html(data, ctype)
            if "html" not in ctype.lower() and not text.lstrip().lower().startswith(("<!doctype", "<html")):
                if idx == 1:
                    raise CloneError(f"A URL não retornou HTML (Content-Type: {ctype or 'desconhecido'}).")
                continue

            soup = BeautifulSoup(text, "lxml")
            title = soup.title.get_text(strip=True) if soup.title else ""
            raw_links = _extract_links_from_html(text, final_url) if opts.max_pages > 1 else {"nav": [], "body": []}
            links = filter_crawl_links(raw_links, final_url, start_url, seen, opts.same_path_only)
            bundle.pages.append(CapturedPage(url=final_url, html=text, title=title, links=links))
            final_norm = normalize_link(final_url)
            if final_norm:
                seen.add(final_norm)

            for nxt in links:
                if len(bundle.pages) + len(queue) >= opts.max_pages:
                    break
                if nxt not in seen:
                    seen.add(nxt)
                    queue.append(nxt)

    return bundle
