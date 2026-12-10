"""Testes do validador automático pós-clone (validator.py)."""

import struct
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import validator
from validator import (
    _sanitize_ref,
    image_dimensions,
    validate_clone,
    validate_single_content,
    validate_static,
)


def _make_site(root: Path, broken: bool = False) -> Path:
    site = root / "site"
    (site / "assets" / "css").mkdir(parents=True)
    (site / "assets" / "img").mkdir(parents=True)
    (site / "paginas").mkdir(parents=True)
    (site / "assets" / "img" / "ok.png").write_bytes(b"\x89PNG")
    extra = ""
    if broken:
        extra = """
        <img src="assets/img/faltando.png">
        <script src="https://cdn.exemplo.com/app.js?token=segredo123"></script>
        <a href="paginas/nao-existe.html">quebrado</a>
        """
    (site / "index.html").write_text(f"""<!DOCTYPE html>
<html><head>
<link rel="stylesheet" href="assets/css/style.css">
<meta property="og:image" content="assets/img/ok.png">
</head><body>
<img src="assets/img/ok.png" srcset="assets/img/ok.png 1x, data:image/png;base64,AAAA 2x">
<a href="paginas/sobre.html">Sobre</a>
<a href="https://exemplo.com/externo">Externo (navegação, não é recurso)</a>
{extra}
</body></html>""", encoding="utf-8")
    (site / "paginas" / "sobre.html").write_text(
        '<!DOCTYPE html><html><body><a href="../index.html">Início</a>'
        '<img src="../assets/img/ok.png"></body></html>', encoding="utf-8")
    css_extra = "@font-face{src:url(https://fonts.exemplo.com/f.woff2)}" if broken else ""
    (site / "assets" / "css" / "style.css").write_text(
        "/* url(comentado.png) não conta */\n"
        "@import 'extra.css';\n"
        "body{background:url(../img/ok.png)}\n" + css_extra,
        encoding="utf-8")
    (site / "assets" / "css" / "extra.css").write_text("h1{color:red}", encoding="utf-8")
    return site


def _fake_browser_ok(*args, **kwargs):
    return (
        {
            "executado": True, "parcial": False,
            "paginas_verificadas": ["index.html (desktop)", "index.html (mobile)"],
            "erros_console": [], "avisos_console": [], "erros_pagina": [],
            "requisicoes_externas": [], "falhas_locais": [],
            "motivo_indisponivel": None,
        },
        {
            "desktop": {"comparavel": True, "similaridade": 100.0},
            "mobile": {"comparavel": True, "similaridade": 100.0},
        },
    )


class StaticValidationTests(unittest.TestCase):
    def test_intact_site_has_no_broken_refs(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = _make_site(Path(tmp))
            result = validate_static(site)
            counts = result["contagens"]
            self.assertEqual(counts["referencias_quebradas"], 0)
            self.assertEqual(counts["links_internos_quebrados"], 0)
            self.assertEqual(counts["recursos_externos"], 0)
            self.assertGreaterEqual(counts["referencias_locais_ok"], 5)
            self.assertEqual(counts["links_externos"], 1)

    def test_broken_site_detects_problems(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = _make_site(Path(tmp), broken=True)
            result = validate_static(site)
            counts = result["contagens"]
            self.assertEqual(counts["referencias_quebradas"], 1)
            self.assertEqual(counts["links_internos_quebrados"], 1)
            # script externo + fonte externa no CSS
            self.assertEqual(counts["recursos_externos"], 2)
            tipos = {p["tipo"] for p in result["problemas"]}
            self.assertIn("referencia_quebrada", tipos)
            self.assertIn("link_interno_quebrado", tipos)
            self.assertIn("recurso_externo", tipos)
            # token da query nunca aparece no relatório
            self.assertNotIn("segredo123", str(result))

    def test_css_comment_is_ignored(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = Path(tmp)
            (site / "index.html").write_text(
                '<link rel="stylesheet" href="a.css">', encoding="utf-8")
            (site / "a.css").write_text(
                "/* @import 'fantasma.css'; url(fantasma.png) */ body{color:#000}",
                encoding="utf-8")
            result = validate_static(site)
            self.assertEqual(result["contagens"]["referencias_quebradas"], 0)


class SingleFileValidationTests(unittest.TestCase):
    def test_local_ref_in_single_is_broken(self):
        html = b"""<!DOCTYPE html><html><body>
        <img src="assets/img/ok.png">
        <img src="data:image/png;base64,AAAA">
        <script src="https://cdn.exemplo.com/x.js"></script>
        </body></html>"""
        result = validate_single_content(html)
        self.assertEqual(result["contagens"]["referencias_quebradas"], 1)
        self.assertEqual(result["contagens"]["referencias_embutidas"], 1)
        self.assertEqual(result["contagens"]["recursos_externos"], 1)


class ScoreTests(unittest.TestCase):
    def test_intact_clone_is_approved(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = _make_site(Path(tmp))
            with mock.patch.object(validator, "_browser_validation", _fake_browser_ok):
                report = validate_clone(site, ["index.html", "paginas/sobre.html"], {"failed": 0})
            self.assertEqual(report["status"], "aprovado")
            self.assertEqual(report["nota"], 100)
            self.assertEqual(report["problemas"], [])

    def test_broken_clone_loses_points_with_breakdown(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = _make_site(Path(tmp), broken=True)
            with mock.patch.object(validator, "_browser_validation", _fake_browser_ok):
                report = validate_clone(site, ["index.html"], {"failed": 2})
            self.assertLess(report["nota"], 100)
            self.assertIn(report["status"], ("atencao", "reprovado"))
            itens = {d["item"] for d in report["descontos"]}
            self.assertIn("referências locais quebradas", itens)
            self.assertIn("recursos externos residuais", itens)
            self.assertTrue(report["formula"])

    def test_no_browser_caps_score_at_89(self):
        def no_browser(*args, **kwargs):
            return (
                {"executado": False, "parcial": True, "paginas_verificadas": [],
                 "erros_console": [], "avisos_console": [], "erros_pagina": [],
                 "requisicoes_externas": [], "falhas_locais": [],
                 "motivo_indisponivel": "sem Chromium"},
                {"desktop": {"comparavel": False, "motivo": "sem captura"},
                 "mobile": {"comparavel": False, "motivo": "sem captura"}},
            )

        with tempfile.TemporaryDirectory() as tmp:
            site = _make_site(Path(tmp))
            with mock.patch.object(validator, "_browser_validation", no_browser):
                report = validate_clone(site, ["index.html"], {"failed": 0})
            self.assertEqual(report["nota"], 89)
            self.assertEqual(report["status"], "atencao")
            self.assertFalse(report["visual"]["desktop"]["comparavel"])


class HelperTests(unittest.TestCase):
    def test_sanitize_ref_drops_query(self):
        self.assertEqual(
            _sanitize_ref("https://cdn.exemplo.com/a.js?token=abc#x"),
            "https://cdn.exemplo.com/a.js")

    def test_image_dimensions_png_and_jpeg(self):
        png = b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR" + struct.pack(">II", 1440, 900) + b"\x08\x06\x00\x00\x00"
        self.assertEqual(image_dimensions(png), (1440, 900))
        jpeg = b"\xff\xd8\xff\xc0" + struct.pack(">H", 17) + b"\x08" + struct.pack(">HH", 844, 390) + b"\x03"
        self.assertEqual(image_dimensions(jpeg), (390, 844))
        self.assertIsNone(image_dimensions(b"nao-e-imagem"))


if __name__ == "__main__":
    unittest.main()
