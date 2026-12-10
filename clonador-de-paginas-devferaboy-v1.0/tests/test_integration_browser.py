"""Integração com Chromium real (validador abrindo o clone offline).

Estes testes são mais lentos e exigem o Chromium do Playwright instalado.
Eles só rodam com CLONEAGENT_RUN_BROWSER_TESTS=1 (o CI liga essa variável).

Windows:
    set CLONEAGENT_RUN_BROWSER_TESTS=1
    python -m unittest tests.test_integration_browser -v
"""

import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from validator import validate_clone

RUN_BROWSER = os.environ.get("CLONEAGENT_RUN_BROWSER_TESTS", "").strip() == "1"


def _write_site(root: Path, body: str) -> Path:
    site = root / "site"
    (site / "assets" / "css").mkdir(parents=True)
    (site / "assets" / "css" / "style.css").write_text(
        "body{font-family:sans-serif;background:#fff;color:#111}h1{color:#b91c1c}",
        encoding="utf-8")
    (site / "index.html").write_text(f"""<!DOCTYPE html>
<html><head><meta charset="utf-8">
<link rel="stylesheet" href="assets/css/style.css"></head>
<body><h1>Página controlada</h1><p>Texto de teste do validador.</p>{body}</body></html>""",
        encoding="utf-8")
    return site


def _screenshot(html_path: Path, width: int, height: int) -> bytes:
    from playwright.sync_api import sync_playwright

    with sync_playwright() as p:
        browser = p.chromium.launch(args=["--no-sandbox", "--disable-dev-shm-usage"])
        try:
            page = browser.new_page(viewport={"width": width, "height": height})
            page.goto(html_path.resolve().as_uri(), wait_until="load")
            page.wait_for_timeout(300)
            return page.screenshot(type="png", full_page=False)
        finally:
            browser.close()


@unittest.skipUnless(RUN_BROWSER, "defina CLONEAGENT_RUN_BROWSER_TESTS=1 para rodar")
class BrowserValidationTests(unittest.TestCase):
    def test_intact_clone_approved_and_visual_comparable(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = _write_site(Path(tmp), "")
            shots = {
                "desktop": _screenshot(site / "index.html", 1440, 900),
                "mobile": _screenshot(site / "index.html", 390, 844),
            }
            report = validate_clone(site, ["index.html"], {"failed": 0},
                                    original_shots=shots)
            self.assertTrue(report["navegador"]["executado"], report["navegador"])
            self.assertEqual(report["navegador"]["erros_console"], [])
            self.assertEqual(report["navegador"]["requisicoes_externas"], [])
            self.assertTrue(report["visual"]["desktop"]["comparavel"], report["visual"])
            self.assertTrue(report["visual"]["mobile"]["comparavel"], report["visual"])
            self.assertGreaterEqual(report["visual"]["desktop"]["similaridade"], 95)
            self.assertEqual(report["status"], "aprovado")
            self.assertGreaterEqual(report["nota"], 90)

    def test_console_error_and_external_request_detected(self):
        body = """
        <script>
          console.error('erro controlado do teste');
          fetch('https://example.com/recurso-externo.json').catch(() => {});
        </script>
        <img src="assets/img/faltando.png">
        """
        with tempfile.TemporaryDirectory() as tmp:
            site = _write_site(Path(tmp), body)
            report = validate_clone(site, ["index.html"], {"failed": 0})
            self.assertTrue(report["navegador"]["executado"], report["navegador"])
            mensagens = [e["mensagem"] for e in report["navegador"]["erros_console"]]
            self.assertTrue(any("erro controlado" in m for m in mensagens), mensagens)
            self.assertTrue(
                any("example.com" in u for u in report["navegador"]["requisicoes_externas"]),
                report["navegador"]["requisicoes_externas"])
            self.assertGreaterEqual(report["contagens"]["referencias_quebradas_total"], 1)
            self.assertLess(report["nota"], 90)
            # Sem captura original, o visual é registrado como não comparável.
            self.assertFalse(report["visual"]["desktop"]["comparavel"])


if __name__ == "__main__":
    unittest.main()
