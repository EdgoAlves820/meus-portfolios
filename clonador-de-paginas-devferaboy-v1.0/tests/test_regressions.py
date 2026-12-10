"""Regressões importantes corrigidas na v2.4.2 (não podem voltar)."""

import asyncio
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from assets import AssetManager
from capture import _decode_html
from htmlproc import process_html
from models import CloneOptions, CloneStats
from security import CloneError, normalize_url
from singlefile import build_single_file

PNG_1PX = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
    "0000000a49444154789c6360000000020001e221bc330000000049454e44ae426082"
)


class SingleFileRegressionTests(unittest.TestCase):
    def _site(self, root: Path) -> Path:
        site = root / "site"
        (site / "assets" / "css").mkdir(parents=True)
        (site / "assets" / "img").mkdir(parents=True)
        (site / "assets" / "img" / "ok.png").write_bytes(PNG_1PX)
        return site

    def test_cyclic_import_does_not_hang(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = self._site(Path(tmp))
            (site / "assets" / "css" / "a.css").write_text(
                "@import 'b.css'; .a{color:red}", encoding="utf-8")
            (site / "assets" / "css" / "b.css").write_text(
                "@import 'a.css'; /* @import 'fantasma.css'; */ .b{color:blue}",
                encoding="utf-8")
            (site / "index.html").write_text(
                '<link rel="stylesheet" href="assets/css/a.css"><h1>Oi</h1>',
                encoding="utf-8")
            out = build_single_file(site, "index.html", {}).decode("utf-8")
            self.assertIn(".a{color:red}", out)
            self.assertIn(".b{color:blue}", out)
            # O @import comentado continua só como comentário: não é buscado.
            self.assertIn("/* @import 'fantasma.css'; */", out)

    def test_import_layer_is_not_turned_into_media(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = self._site(Path(tmp))
            (site / "assets" / "css" / "main.css").write_text(
                "@import 'extra.css' layer base; .m{color:#000}", encoding="utf-8")
            (site / "assets" / "css" / "extra.css").write_text(
                ".e{color:green}", encoding="utf-8")
            (site / "index.html").write_text(
                '<link rel="stylesheet" href="assets/css/main.css">', encoding="utf-8")
            out = build_single_file(site, "index.html", {}).decode("utf-8")
            self.assertIn("@layer base", out)
            self.assertNotIn("@media layer", out)

    def test_srcset_data_uri_is_preserved(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = self._site(Path(tmp))
            (site / "index.html").write_text(
                '<img src="assets/img/ok.png" '
                'srcset="data:image/png;base64,AAAA,BBBB 1x, assets/img/ok.png 2x">',
                encoding="utf-8")
            out = build_single_file(site, "index.html", {}).decode("utf-8")
            self.assertIn("data:image/png;base64,AAAA,BBBB 1x", out)
            self.assertIn("data:image/png;base64,", out)
            self.assertNotIn('srcset="data:image/png;base64,AAAA,BBBB 1x, assets/', out)


class HtmlProcRegressionTests(unittest.TestCase):
    def test_base_href_and_lazy_load(self):
        async def run(root: Path) -> str:
            site = root / "site"
            site.mkdir(parents=True)
            opts = CloneOptions(js_mode="none")
            stats = CloneStats()
            mgr = AssetManager(
                site_dir=site,
                page_url="https://exemplo.com/pagina",
                opts=opts,
                stats=stats,
                log=lambda *a: None,
                progress=lambda *a: None,
                cancel_event=asyncio.Event(),
                prefetched={
                    "https://cdn.exemplo.com/assets/logo.png": (PNG_1PX, "image/png"),
                    "https://cdn.exemplo.com/assets/og.png": (PNG_1PX, "image/png"),
                },
            )
            html = """<!DOCTYPE html><html><head>
            <base href="https://cdn.exemplo.com/assets/">
            <meta property="og:image" content="og.png">
            </head><body>
            <img data-src="logo.png">
            </body></html>"""
            try:
                return await process_html(html, "https://exemplo.com/pagina", mgr)
            finally:
                await mgr.close()

        with tempfile.TemporaryDirectory() as tmp:
            out = asyncio.run(run(Path(tmp)))
            self.assertIn("assets/img/", out)
            self.assertNotIn("cdn.exemplo.com/assets/logo.png", out)
            self.assertNotIn("<base", out)


class AssetManagerRegressionTests(unittest.TestCase):
    def test_windows_reserved_name_is_prefixed(self):
        with tempfile.TemporaryDirectory() as tmp:
            mgr = AssetManager(
                site_dir=Path(tmp),
                page_url="https://exemplo.com/",
                opts=CloneOptions(),
                stats=CloneStats(),
                log=lambda *a: None,
                progress=lambda *a: None,
                cancel_event=asyncio.Event(),
            )
            try:
                rel = mgr._unique_rel_path("https://exemplo.com/con.png", "image/png", "img")
                rel2 = mgr._unique_rel_path("https://exemplo.com/aux.css", "text/css", "css")
            finally:
                asyncio.run(mgr.close())
            self.assertEqual(rel, "assets/img/_con.png")
            self.assertEqual(rel2, "assets/css/_aux.css")


class CaptureRegressionTests(unittest.TestCase):
    def test_latin1_charset_is_respected(self):
        data = "<html><head><meta charset='iso-8859-1'></head><body>Atenção</body></html>".encode("iso-8859-1")
        text = _decode_html(data, "text/html")
        self.assertIn("Atenção", text)

    def test_charset_from_header_wins(self):
        data = "<html><body>Proteção</body></html>".encode("iso-8859-1")
        text = _decode_html(data, "text/html; charset=iso-8859-1")
        self.assertIn("Proteção", text)


class SecurityRegressionTests(unittest.TestCase):
    def test_invalid_port_is_friendly_error(self):
        for url in ("https://exemplo.com:abc/", "https://exemplo.com:99999/"):
            with self.assertRaises(CloneError):
                normalize_url(url)

    def test_protocol_relative_and_idna(self):
        self.assertTrue(normalize_url("//exemplo.com/pagina").startswith("https://exemplo.com/"))
        normalized = normalize_url("https://exemplo-ação.com.br/")
        self.assertIn("xn--", normalized)

    def test_credentials_in_url_rejected(self):
        with self.assertRaises(CloneError):
            normalize_url("https://usuario:senha@exemplo.com/")


if __name__ == "__main__":
    unittest.main()
