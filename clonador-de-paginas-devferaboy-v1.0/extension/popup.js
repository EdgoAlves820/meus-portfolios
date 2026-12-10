const $ = (id) => document.getElementById(id);
const captureBtn = $("captureBtn");
const statusEl = $("status");

function setStatus(msg, kind = "") {
  statusEl.textContent = msg;
  statusEl.className = kind;
}

async function loadSettings() {
  const saved = await chrome.storage.local.get(["serverUrl", "token", "jsMode"]);
  if (saved.serverUrl) $("serverUrl").value = saved.serverUrl;
  if (saved.token) $("token").value = saved.token;
  if (saved.jsMode) $("jsMode").value = saved.jsMode;
}

loadSettings();

captureBtn.addEventListener("click", async () => {
  const serverUrl = $("serverUrl").value.trim().replace(/\/+$/, "");
  const token = $("token").value.trim();
  const jsMode = $("jsMode").value;
  const scrollLazy = $("scrollLazy").checked;
  const sanitizeDom = $("sanitizeDom").checked;

  if (!token) {
    setStatus("Cole o token exibido em Extensão na interface do CloneAgent.", "err");
    return;
  }
  if (!/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(serverUrl)) {
    setStatus("Servidor deve ser http://localhost:8000 ou http://127.0.0.1:8000 (permissões da extensão).", "err");
    return;
  }

  await chrome.storage.local.set({ serverUrl, token, jsMode });
  captureBtn.disabled = true;
  setStatus("Preparando captura da aba...");

  try {
    const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
    if (!tab || !tab.id || !/^https?:/.test(tab.url || "")) {
      throw new Error("Esta aba não permite captura (páginas chrome:// ou Web Store são bloqueadas pelo navegador).");
    }

    let screenshotDataUrl = null;
    try {
      screenshotDataUrl = await chrome.tabs.captureVisibleTab(tab.windowId, { format: "jpeg", quality: 72 });
    } catch (_) {}

    const originalScroll = await chrome.scripting.executeScript({
      target: { tabId: tab.id },
      func: () => ({ x: window.scrollX, y: window.scrollY }),
    }).then((r) => r && r[0] && r[0].result).catch(() => null);

    if (scrollLazy) {
      setStatus("Rolando página para carregar imagens...");
      await chrome.scripting.executeScript({
        target: { tabId: tab.id },
        func: async () => {
          const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
          document.querySelectorAll('img[loading="lazy"]').forEach((i) => (i.loading = "eager"));
          const step = Math.max(420, Math.floor(window.innerHeight * 0.85));
          const maxY = Math.min(document.documentElement.scrollHeight || 0, 24000);
          for (let y = 0, n = 0; y < maxY && n < 24; y += step, n++) {
            window.scrollTo(0, y);
            await sleep(180);
          }
          window.scrollTo(0, 0);
          await sleep(250);
        },
      });
    }

    setStatus("Extraindo DOM renderizado...");
    const [{ result: dom }] = await chrome.scripting.executeScript({
      target: { tabId: tab.id },
      func: (sanitize) => {
        const selectors = [
          "#onetrust-consent-sdk", "#CybotCookiebotDialog", "#didomi-host", "#didomi-popup",
          "#qc-cmp2-container", "#usercentrics-root", ".cc-window", ".osano-cm-window",
          ".fc-consent-root", "#cookie-law-info-bar", ".cookie-consent-banner", "#cookie-notice",
          "[data-testid='cookie-banner']", "#truste-consent-track", ".truste_box_overlay",
        ];
        if (sanitize) {
          document.querySelectorAll(selectors.join(",")).forEach((el) => el.remove());
          [document.documentElement, document.body].forEach((r) => {
            if (r && getComputedStyle(r).overflow === "hidden") r.style.setProperty("overflow", "auto", "important");
          });
          if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
        }
        if (sanitize && !document.querySelector('style[data-cloneagent="motion-freeze"]')) {
          const style = document.createElement("style");
          style.setAttribute("data-cloneagent", "motion-freeze");
          style.textContent = "*,*::before,*::after{animation-duration:.001s!important;animation-delay:0s!important;animation-iteration-count:1!important;transition-duration:0s!important;transition-delay:0s!important;scroll-behavior:auto!important}";
          document.head.appendChild(style);
        }
        document.querySelectorAll("img").forEach((img) => {
          const src = img.getAttribute("src");
          if (!src || src.startsWith("data:image/gif")) {
            const lazy = img.getAttribute("data-src") || img.getAttribute("data-lazy-src") || img.getAttribute("data-original");
            if (lazy) img.setAttribute("src", lazy);
          }
          if (!img.getAttribute("srcset")) {
            const lazySet = img.getAttribute("data-srcset") || img.getAttribute("data-lazy-srcset");
            if (lazySet) img.setAttribute("srcset", lazySet);
          }
          img.removeAttribute("loading");
        });
        document.querySelectorAll("source").forEach((srcEl) => {
          if (!srcEl.getAttribute("srcset")) {
            const lazySet = srcEl.getAttribute("data-srcset") || srcEl.getAttribute("data-lazy-srcset");
            if (lazySet) srcEl.setAttribute("srcset", lazySet);
          }
        });
        const resources = performance.getEntriesByType("resource")
          .filter((e) => ["img", "link", "css"].includes(e.initiatorType) || /\.(woff2?|ttf|otf)(\?|$)/i.test(e.name))
          .map((e) => e.name);
        return {
          url: location.href,
          title: document.title || "",
          html: "<!DOCTYPE html>\n" + document.documentElement.outerHTML,
          resources: Array.from(new Set(resources)).slice(0, 140),
        };
      },
      args: [sanitizeDom],
    });

    if (originalScroll) {
      await chrome.scripting.executeScript({
        target: { tabId: tab.id },
        func: (pos) => window.scrollTo(pos.x, pos.y),
        args: [originalScroll],
      }).catch(() => {});
    }
    if (!dom || !dom.html) throw new Error("Não foi possível ler o DOM desta aba.");

    setStatus("Enviando ao CloneAgent e baixando assets...");
    const resp = await fetch(`${serverUrl}/api/import`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-CloneAgent-Token": token,
      },
      body: JSON.stringify({
        url: dom.url,
        html: dom.html,
        title: dom.title,
        screenshot_data_url: screenshotDataUrl,
        prefetch_assets: dom.resources,
        js_mode: jsMode,
        sanitize_dom: sanitizeDom,
        iframe_placeholders: true,
      }),
    });

    const data = await resp.json().catch(() => ({}));
    if (!resp.ok) throw new Error((typeof data.detail === "string" && data.detail) || (Array.isArray(data.detail) ? data.detail.map((x) => x.msg || String(x)).join("; ") : "") || `Servidor respondeu HTTP ${resp.status}`);

    setStatus("Clonagem iniciada! Abrindo resultado...", "ok");
    await chrome.tabs.create({ url: `${serverUrl}${data.open_url || `/?job=${data.job_id}`}` });
    window.close();
  } catch (err) {
    setStatus(err.message || String(err), "err");
  } finally {
    captureBtn.disabled = false;
  }
});
