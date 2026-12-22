"""Testes da v1.0.2: captura original, ZIP leve, 429, validador e idiomas."""

import asyncio
import json
import os
import re
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

ROOT = Path(__file__).resolve().parent.parent


class CaptureOriginalUiTests(unittest.TestCase):
    def test_thumb_image_fits_width_and_scrolls(self):
        html = (ROOT / "static" / "index.html").read_text("utf-8")
        self.assertIn("#thumbViewport { max-height: 720px; overflow-y: auto; overflow-x: hidden; }", html)
        self.assertIn("#thumbViewport img { display: block; width: 100%; max-width: 100%; height: auto;", html)
        self.assertIn('window.open(`/api/jobs/${currentJobId}/thumbnail`', html)


class ZipWeightTests(unittest.TestCase):
    def test_fullpage_is_jpeg_and_pdf_stays_out_of_zip(self):
        capture = (ROOT / "capture.py").read_text("utf-8")
        self.assertIn('page.screenshot(type="jpeg", quality=72, full_page=True)', capture)
        cloner = (ROOT / "cloner.py").read_text("utf-8")
        self.assertIn('"referencia-fullpage.jpg"', cloner)
        self.assertNotIn('("referencia.pdf", job_dir', cloner)
        editor = (ROOT / "editor.py").read_text("utf-8")
        self.assertNotIn('("referencia.pdf", job_dir', editor)

    def test_rebuild_package_excludes_pdf_and_png(self):
        from editor import rebuild_package

        with tempfile.TemporaryDirectory() as td:
            job_dir = Path(td)
            site = job_dir / "site"
            site.mkdir()
            (site / "index.html").write_text("<html>ok</html>", "utf-8")
            (job_dir / "fullpage.jpg").write_bytes(b"\xff\xd8" + b"x" * 1000)
            (job_dir / "fullpage.png").write_bytes(b"\x89PNG" + b"x" * 500000)
            (job_dir / "referencia.pdf").write_bytes(b"%PDF" + b"x" * 500000)
            entries = rebuild_package(site, job_dir)
            names = [e["path"] for e in entries]
            self.assertIn("referencia-fullpage.jpg", names)
            self.assertNotIn("referencia.pdf", names)
            self.assertNotIn("referencia-fullpage.png", names)
            self.assertLess((job_dir / "clone.zip").stat().st_size, 20000)


class Retry429Tests(unittest.TestCase):
    def test_parse_retry_after(self):
        from security import parse_retry_after

        self.assertEqual(parse_retry_after("7"), 7.0)
        self.assertIsNone(parse_retry_after(None))
        self.assertIsNone(parse_retry_after("lixo"))

    def test_fetch_retries_429_with_retry_after_then_succeeds(self):
        import assets as assets_mod
        from models import CloneOptions, CloneStats
        from security import HttpStatusError

        calls = {"n": 0}
        sleeps = []

        async def fake_pinned_get(client, url, headers=None, max_bytes=None, timeout=None):
            calls["n"] += 1
            if calls["n"] < 3:
                raise HttpStatusError(429, retry_after=3.0)
            return b"ok", "image/png", url

        async def fake_sleep(delay):
            sleeps.append(delay)

        async def run():
            with tempfile.TemporaryDirectory() as td:
                mgr = assets_mod.AssetManager(
                    site_dir=Path(td), page_url="https://exemplo.com/",
                    opts=CloneOptions(), stats=CloneStats(),
                    log=lambda *a: None, progress=lambda *a: None,
                    cancel_event=asyncio.Event(),
                )
                try:
                    with mock.patch.object(assets_mod, "pinned_get", fake_pinned_get), \
                            mock.patch.object(assets_mod.asyncio, "sleep", fake_sleep):
                        return await mgr._fetch_with_retry("https://exemplo.com/logo.jpg")
                finally:
                    await mgr.close()

        data, ctype, _ = asyncio.run(run())
        self.assertEqual(data, b"ok")
        self.assertEqual(calls["n"], 3)
        # Esperou o Retry-After (3s) nas duas falhas, sem dormir de verdade.
        self.assertEqual(len(sleeps), 2)
        self.assertTrue(all(abs(x - 3.0) < 0.1 for x in sleeps))

    def test_fetch_429_persistent_gives_clear_message(self):
        import assets as assets_mod
        from models import CloneOptions, CloneStats
        from security import HttpStatusError

        async def fake_pinned_get(client, url, headers=None, max_bytes=None, timeout=None):
            raise HttpStatusError(429, retry_after=1.0)

        async def fake_sleep(delay):
            return None

        async def run():
            with tempfile.TemporaryDirectory() as td:
                mgr = assets_mod.AssetManager(
                    site_dir=Path(td), page_url="https://exemplo.com/",
                    opts=CloneOptions(), stats=CloneStats(),
                    log=lambda *a: None, progress=lambda *a: None,
                    cancel_event=asyncio.Event(),
                )
                try:
                    with mock.patch.object(assets_mod, "pinned_get", fake_pinned_get), \
                            mock.patch.object(assets_mod.asyncio, "sleep", fake_sleep):
                        await mgr._fetch_with_retry("https://exemplo.com/favicon.png")
                finally:
                    await mgr.close()

        with self.assertRaises(ValueError) as ctx:
            asyncio.run(run())
        self.assertIn("limite de requisições", str(ctx.exception))


class ValidatorSettleTests(unittest.TestCase):
    def test_clone_screenshot_settles_like_original(self):
        src = (ROOT / "validator.py").read_text("utf-8")
        self.assertIn('reduced_motion="reduce"', src)
        self.assertIn("_SETTLE_JS", src)
        self.assertIn("document.fonts.ready", src)
        self.assertIn("animation-duration:.001s", src)


class I18nTests(unittest.TestCase):
    def _dictionaries(self):
        js = (ROOT / "static" / "i18n.js").read_text("utf-8")
        m = re.search(r"var DATA = (\{.*?\});\n  var KEY", js, re.S)
        self.assertIsNotNone(m)
        return json.loads(m.group(1))

    def test_dictionary_key_parity(self):
        data = self._dictionaries()
        self.assertEqual(set(data["en"]), set(data["es"]))
        self.assertGreater(len(data["en"]), 150)

    def test_static_ui_strings_are_covered(self):
        from html.parser import HTMLParser

        html = (ROOT / "static" / "index.html").read_text("utf-8")
        body = html[html.index("<body"):html.index("<script>", html.index("<body"))]

        class P(HTMLParser):
            def __init__(self):
                super().__init__()
                self.texts = []

            def handle_data(self, d):
                t = " ".join(d.split())
                if t:
                    self.texts.append(t)

        p = P()
        p.feed(body)
        data = self._dictionaries()
        keys = set(data["en"])
        padroes = [re.compile(p[0]) for p in data.get("patterns", [])]
        ignorar = {"DevFeraBoy", "</>", "example.com", "getbootstrap.com", "PDF", "ZIP",
                   "Desktop", "768px", "390px", "↻", "index.html", "cloneagent-extension.zip",
                   "chrome://extensions", "→", "http://localhost:8000", ".", "1", "0", "—",
                   "</> HTML", "0%", "assets 0 / 0", ":hover"}
        faltando = [t for t in dict.fromkeys(p.texts) if t not in keys and t not in ignorar
                    and not any(rx.search(t) for rx in padroes)]
        self.assertEqual(faltando, [])

    def test_backend_messages_translate(self):
        from i18n import normalize_lang, translate_message, translate_validation

        self.assertEqual(normalize_lang("en-US"), "en")
        self.assertEqual(normalize_lang("fr"), "pt")
        self.assertIn("Capturing page", translate_message("Capturando página", "en"))
        self.assertIn("Capturando página", translate_message("Capturando página", "es"))
        v = translate_validation(
            {"resumo": "Reprovado com nota 65/100: 0 referência(s) quebrada(s), "
                       "5 recurso(s) externo(s), 1 erro(s) de console/página. "
                       "Similaridade visual média: 74.2%.",
             "status_rotulo": "Reprovado"}, "en")
        self.assertIn("Failed with score 65/100", v["resumo"])
        self.assertIn("Average visual similarity", v["resumo"])
        self.assertEqual(v["status_rotulo"], "Failed")

    def test_language_selector_present_and_sent(self):
        html = (ROOT / "static" / "index.html").read_text("utf-8")
        self.assertIn('id="langSelect"', html)
        self.assertIn("/static/i18n.js", html)
        self.assertIn("lang: window.DFB_LANG", html)


if __name__ == "__main__":
    unittest.main()
