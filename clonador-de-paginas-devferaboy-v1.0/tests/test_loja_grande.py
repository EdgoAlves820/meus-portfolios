"""Loja grande (CSS de swatches): orçamento, srcset, placeholder e sourcemap.

Caso real que motivou: validação 17/100 com 853 recursos externos,
132 assets falhos e 10 referências quebradas num clone de loja.
"""

import asyncio
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import assets as assets_module
from assets import AssetManager, strip_sourcemaps
from htmlproc import process_html, select_srcset_candidates, split_srcset
from models import CloneOptions, CloneStats
from retry_failed import _rewrite_references
from validator import validate_static

PNG_1PX = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
    "0000000a49444154789c6360000000020001e221bc330000000049454e44ae426082"
)


def _mgr(site: Path, prefetched=None, stats=None) -> AssetManager:
    return AssetManager(
        site_dir=site,
        page_url="https://loja.exemplo.com/",
        opts=CloneOptions(js_mode="safe"),
        stats=stats or CloneStats(),
        log=lambda *a: None,
        progress=lambda *a: None,
        cancel_event=asyncio.Event(),
        prefetched=prefetched or {},
    )


class LojaGrandeTests(unittest.TestCase):
    def test_swatches_css_acima_do_limite_antigo_baixa_tudo(self):
        async def run(root: Path):
            site = root / "site"
            site.mkdir(parents=True)
            swatches = "\n".join(
                ".swatch-%d{background-image:url('https://loja.exemplo.com/cdn/cor-%d.jpg')}"
                % (i, i)
                for i in range(900)
            )
            prefetched = {
                "https://loja.exemplo.com/swatches.css": (swatches.encode(), "text/css"),
                "https://loja.exemplo.com/app.js": (
                    b"console.log('loja');\n//# sourceMappingURL=app.js.map\n",
                    "application/javascript",
                ),
            }
            for i in range(900):
                prefetched[f"https://loja.exemplo.com/cdn/cor-{i}.jpg"] = (PNG_1PX, "image/jpeg")
            widths = (100, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000, 2400, 3000)
            for w in widths:
                prefetched[f"https://loja.exemplo.com/produto-{w}.jpg"] = (PNG_1PX, "image/jpeg")
            srcset = ", ".join(
                f"https://loja.exemplo.com/produto-{w}.jpg {w}w" for w in widths
            )
            stats = CloneStats()
            mgr = _mgr(site, prefetched, stats)
            html = f"""<!DOCTYPE html><html><head>
            <link rel="preconnect" href="https://loja.exemplo.com">
            <link rel="stylesheet" href="https://loja.exemplo.com/swatches.css">
            <script src="https://loja.exemplo.com/app.js"></script></head>
            <body><img src="https://loja.exemplo.com/produto-800.jpg"
                       srcset="{srcset}"></body></html>"""
            try:
                out = await process_html(html, "https://loja.exemplo.com/", mgr)
                (site / "index.html").write_text(out, encoding="utf-8")
            finally:
                await mgr.close()
            return site, out, stats

        with tempfile.TemporaryDirectory() as tmp:
            site, out, stats = asyncio.run(run(Path(tmp)))
            report = validate_static(site)
            counts = report["contagens"]
            self.assertEqual(counts.get("recursos_externos", 0), 0, report["problemas"][:5])
            self.assertEqual(counts.get("referencias_quebradas", 0), 0, report["problemas"][:5])
            self.assertEqual(stats.failed, 0)
            self.assertNotIn("preconnect", out)
            # srcset de 12 variantes vira no máximo 4 candidatos locais
            self.assertLessEqual(out.count("produto-"), 5)

    def test_srcset_mantem_candidatos_espacados(self):
        candidates = split_srcset(
            ", ".join(f"https://e.com/a-{w}.jpg {w}w" for w in (100, 200, 400, 800, 1600, 3200))
        )
        chosen = select_srcset_candidates(candidates)
        self.assertEqual(len(chosen), 4)
        self.assertEqual(chosen[0][1], "100w")
        self.assertEqual(chosen[-1][1], "3200w")
        # srcset pequeno não é alterado
        small = split_srcset("https://e.com/a.jpg 1x, https://e.com/b.jpg 2x")
        self.assertEqual(select_srcset_candidates(small), small)

    def test_imagem_css_que_falha_vira_placeholder_e_retry_restaura(self):
        async def run(root: Path):
            site = root / "site"
            (site / "assets" / "css").mkdir(parents=True)
            css = ".hero{background-image:url('https://loja.exemplo.com/falta.jpg')}"
            prefetched = {"https://loja.exemplo.com/tema.css": (css.encode(), "text/css")}
            stats = CloneStats()
            mgr = _mgr(site, prefetched, stats)

            async def fail_fetch(url):
                raise ValueError("HTTP 404")

            mgr._fetch_with_retry = fail_fetch
            try:
                local = await mgr.get("https://loja.exemplo.com/tema.css",
                                      "https://loja.exemplo.com/", kind="css")
            finally:
                await mgr.close()
            return site, local, stats

        with tempfile.TemporaryDirectory() as tmp:
            site, local, stats = asyncio.run(run(Path(tmp)))
            css_out = (site / local).read_text(encoding="utf-8")
            self.assertIn("data:image/gif;base64,", css_out)
            self.assertIn(
                "/*cloneagent:recurso-nao-baixado https://loja.exemplo.com/falta.jpg*/",
                css_out,
            )
            self.assertEqual(stats.failed, 1)
            self.assertEqual(len(stats.failed_assets), 1)
            # Retry recuperou o arquivo: marcador volta a apontar para o local
            (site / "assets" / "img").mkdir(parents=True, exist_ok=True)
            (site / "assets" / "img" / "falta.jpg").write_bytes(PNG_1PX)
            changed = _rewrite_references(site, [{
                "url": "https://loja.exemplo.com/falta.jpg",
                "raw_url": "https://loja.exemplo.com/falta.jpg",
                "file": "assets/img/falta.jpg",
            }])
            self.assertIn(local, changed)
            css_after = (site / local).read_text(encoding="utf-8")
            self.assertIn('url("../img/falta.jpg")', css_after)
            self.assertNotIn("cloneagent:recurso-nao-baixado", css_after)

    def test_limite_de_arquivos_registra_falha(self):
        async def run(root: Path):
            site = root / "site"
            site.mkdir(parents=True)
            prefetched = {
                f"https://loja.exemplo.com/{i}.png": (PNG_1PX, "image/png")
                for i in range(5)
            }
            stats = CloneStats()
            mgr = _mgr(site, prefetched, stats)
            try:
                with mock.patch.object(assets_module, "MAX_ASSETS", 3):
                    results = [
                        await mgr.get(f"https://loja.exemplo.com/{i}.png",
                                      "https://loja.exemplo.com/", kind="img")
                        for i in range(5)
                    ]
            finally:
                await mgr.close()
            return results, stats

        with tempfile.TemporaryDirectory() as tmp:
            results, stats = asyncio.run(run(Path(tmp)))
            self.assertEqual(sum(1 for r in results if r), 3)
            self.assertEqual(stats.failed, 2)
            self.assertEqual(len(stats.failed_assets), 2)
            self.assertTrue(any("Limite de 3 arquivos" in w for w in stats.warnings))

    def test_strip_sourcemaps(self):
        js = b"console.log(1);\n//# sourceMappingURL=app.js.map\n"
        self.assertNotIn(b"sourceMappingURL", strip_sourcemaps(js))
        css = b".a{color:red}/*# sourceMappingURL=tema.css.map */"
        self.assertNotIn(b"sourceMappingURL", strip_sourcemaps(css))
        inline = b"console.log(1);\n//# sourceMappingURL=data:application/json;base64,AAAA\n"
        self.assertIn(b"sourceMappingURL=data:", strip_sourcemaps(inline))


if __name__ == "__main__":
    unittest.main()
