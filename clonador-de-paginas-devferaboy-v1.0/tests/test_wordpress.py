"""Testes da exportação para WordPress (subpasta + template de tema filho)."""

import io
import json
import os
import re
import shutil
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

from wordpress import build_wordpress_export, neutralize_php, safe_slug


def make_site(root: Path) -> dict:
    site = root / "site"
    (site / "assets" / "css").mkdir(parents=True)
    (site / "assets" / "img").mkdir(parents=True)
    (site / "paginas").mkdir(parents=True)
    (site / "assets" / "css" / "style.css").write_text(
        "body{background:url(../img/bg.png)}", "utf-8")
    (site / "assets" / "img" / "bg.png").write_bytes(b"PNG-BG")
    (site / "assets" / "img" / "logo.png").write_bytes(b"PNG-LOGO")
    (site / "index.html").write_text(
        """<!doctype html><html lang="pt-BR"><head>
        <title>Minha Landing</title>
        <meta name="viewport" content="width=device-width">
        <meta property="og:image" content="assets/img/logo.png">
        <link rel="stylesheet" href="assets/css/style.css">
        <style>.hero{background:url(assets/img/bg.png)}</style>
        </head><body class="home">
        <h1>Olá</h1>
        <img src="assets/img/logo.png" srcset="assets/img/logo.png 1x, assets/img/bg.png 2x">
        <a href="paginas/sobre-abc.html#equipe">Sobre</a>
        <a href="https://externo.example/pagina">Externo</a>
        </body></html>""",
        "utf-8",
    )
    (site / "paginas" / "sobre-abc.html").write_text(
        """<!doctype html><html><head><title>Sobre</title>
        <link rel="stylesheet" href="../assets/css/style.css"></head>
        <body><a href="../index.html">Início</a>
        <img src="../assets/img/logo.png"></body></html>""",
        "utf-8",
    )
    (site / "validacao.json").write_text(json.dumps({"nota": 100}), "utf-8")
    result = {
        "slug": "minha-landing",
        "title": "Minha Landing",
        "pages": [
            {"file": "index.html", "url": "https://exemplo.com/landing", "title": "Minha Landing"},
            {"file": "paginas/sobre-abc.html", "url": "https://exemplo.com/sobre", "title": "Sobre"},
        ],
    }
    return {"site": site, "result": result}


def open_export(site: Path, result: dict) -> zipfile.ZipFile:
    return zipfile.ZipFile(io.BytesIO(build_wordpress_export(site, result)))


class WordpressExportTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="cloneagent-wp-")
        fixture = make_site(Path(self.tmp))
        self.site = fixture["site"]
        self.result = fixture["result"]

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_zip_structure_and_readme(self):
        with open_export(self.site, self.result) as zf:
            names = set(zf.namelist())
            self.assertIn("README-WORDPRESS.md", names)
            self.assertIn("validacao.json", names)
            self.assertIn("1-subpasta-hospedagem/landing/index.html", names)
            self.assertIn("1-subpasta-hospedagem/landing/paginas/sobre-abc.html", names)
            self.assertIn("1-subpasta-hospedagem/landing/assets/css/style.css", names)
            self.assertIn("2-tema-filho/template-cloneagent-minha-landing.php", names)
            self.assertIn("2-tema-filho/template-cloneagent-minha-landing-sobre.php", names)
            self.assertIn(
                "2-tema-filho/cloneagent-minha-landing/assets/img/logo.png", names)
            readme = zf.read("README-WORDPRESS.md").decode("utf-8")
            self.assertIn("public_html", readme)
            self.assertIn("tema filho", readme)
            self.assertIn("não", readme.lower())
            self.assertIn("Gutenberg/Elementor", readme)
            self.assertIn("minha-landing-sobre", readme)
            self.assertEqual(json.loads(zf.read("validacao.json"))["nota"], 100)

    def test_subfolder_relative_refs_resolve_inside_package(self):
        with open_export(self.site, self.result) as zf:
            names = set(zf.namelist())
            index = zf.read("1-subpasta-hospedagem/landing/index.html").decode("utf-8")
            refs = re.findall(r'(?:src|href)="([^"]+)"', index)
            refs += re.findall(r'property="og:image" content="([^"]+)"', index)
            for ref in refs:
                if ref.startswith(("http://", "https://", "#", "data:")):
                    continue
                target = ref.split("#")[0].split("?")[0]
                if not target:
                    continue
                self.assertIn(f"1-subpasta-hospedagem/landing/{target}", names, ref)
            sobre = zf.read(
                "1-subpasta-hospedagem/landing/paginas/sobre-abc.html").decode("utf-8")
            self.assertIn("../assets/css/style.css", sobre)
            self.assertIn("../index.html", sobre)

    def test_template_rewrites_assets_and_internal_links(self):
        with open_export(self.site, self.result) as zf:
            tpl = zf.read("2-tema-filho/template-cloneagent-minha-landing.php").decode("utf-8")
            sobre = zf.read(
                "2-tema-filho/template-cloneagent-minha-landing-sobre.php").decode("utf-8")
        self.assertIn("Template Name: CloneAgent - Minha Landing", tpl)
        self.assertIn("Template Post Type: page", tpl)
        self.assertIn("<title>Minha Landing</title>", tpl)
        self.assertIn('class="home"', tpl)
        self.assertIn("get_stylesheet_directory_uri()", tpl)
        self.assertIn("/cloneagent-minha-landing/assets/css/style.css", tpl)
        self.assertIn("/cloneagent-minha-landing/assets/img/logo.png", tpl)
        self.assertIn("home_url( '/minha-landing-sobre/#equipe' )", tpl)
        self.assertIn("home_url( '/minha-landing/' )", sobre)
        self.assertIn("<?php wp_head(); ?>", tpl)
        self.assertIn("<?php wp_footer(); ?>", tpl)
        self.assertNotIn("get_header", tpl)
        self.assertNotIn("get_footer", tpl)
        self.assertNotIn('href="assets/', tpl)
        self.assertNotIn('src="assets/', tpl)

    def test_cloned_php_is_neutralized(self):
        index = self.site / "index.html"
        html = index.read_text("utf-8").replace(
            "<h1>Olá</h1>",
            '<h1><?php system($_GET["x"]); ?> <?= $y ?> fim ?></h1>'
            '<script>var a = "<?php evil(); ?>";</script>',
        )
        index.write_text(html, "utf-8")
        with open_export(self.site, self.result) as zf:
            tpl = zf.read("2-tema-filho/template-cloneagent-minha-landing.php").decode("utf-8")
        # Todo bloco PHP executável do template é emitido pelo CloneAgent.
        blocks = re.findall(r"<\?php(.*?)\?>", tpl, re.DOTALL)
        self.assertTrue(blocks)
        for block in blocks:
            self.assertNotIn("system(", block)
            self.assertNotIn("evil(", block)
            self.assertTrue(
                "Template Name:" in block
                or "wp_head()" in block
                or "wp_footer()" in block
                or "esc_url(" in block,
                block,
            )
        self.assertNotIn("<?=", tpl)
        self.assertIn("&lt;?php evil(); ?&gt;", tpl)

    def test_neutralize_php_and_safe_slug(self):
        self.assertEqual(
            neutralize_php("<?php a(); ?> <?= b ?> <? c ?>"),
            "&lt;?php a(); ?&gt; &lt;?= b ?&gt; &lt;? c ?&gt;",
        )
        self.assertEqual(safe_slug("../../etc/passwd"), "etc-passwd")
        self.assertEqual(safe_slug("CON"), "landing")
        self.assertEqual(safe_slug("wp-admin"), "wp-admin-pagina")
        self.assertEqual(safe_slug("Página Ção!"), "pagina-cao")
        self.assertNotIn("/", safe_slug("a/b\\c"))

    def test_executable_assets_are_renamed(self):
        (self.site / "assets" / "evil.php").write_text("<?php evil();", "utf-8")
        (self.site / ".htaccess").write_text("RewriteEngine On", "utf-8")
        index = self.site / "index.html"
        index.write_text(
            index.read_text("utf-8").replace(
                "</body>", '<a href="assets/evil.php">x</a></body>'),
            "utf-8",
        )
        with open_export(self.site, self.result) as zf:
            names = set(zf.namelist())
            self.assertNotIn("1-subpasta-hospedagem/landing/assets/evil.php", names)
            self.assertIn("1-subpasta-hospedagem/landing/assets/evil.php.txt", names)
            self.assertIn("1-subpasta-hospedagem/landing/.htaccess.txt", names)
            self.assertIn(
                "2-tema-filho/cloneagent-minha-landing/assets/evil.php.txt", names)
            landing = zf.read("1-subpasta-hospedagem/landing/index.html").decode("utf-8")
            self.assertIn("assets/evil.php.txt", landing)
            tpl = zf.read("2-tema-filho/template-cloneagent-minha-landing.php").decode("utf-8")
            self.assertIn("/cloneagent-minha-landing/assets/evil.php.txt", tpl)


class WordpressApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from fastapi.testclient import TestClient

        import app as app_module

        cls.app_module = app_module
        cls.client = TestClient(app_module.app)

    def _make_job(self, job_id="abcdef654321", status="done"):
        app_module = self.app_module
        job_dir = app_module.JOBS_DIR / job_id
        shutil.rmtree(job_dir, ignore_errors=True)
        fixture = make_site(job_dir)
        job = app_module.Job(id=job_id, url="https://exemplo.com/landing")
        job.status = status
        job.result = fixture["result"]
        app_module.JOBS[job_id] = job
        return job_id, job_dir

    def _drop_job(self, job_id, job_dir):
        self.app_module.JOBS.pop(job_id, None)
        shutil.rmtree(job_dir, ignore_errors=True)

    def test_wordpress_endpoint_downloads_zip(self):
        job_id, job_dir = self._make_job()
        try:
            resp = self.client.get(f"/api/jobs/{job_id}/wordpress")
            self.assertEqual(resp.status_code, 200)
            self.assertIn("application/zip", resp.headers["content-type"])
            self.assertIn("minha-landing-wordpress.zip",
                          resp.headers.get("content-disposition", ""))
            with zipfile.ZipFile(io.BytesIO(resp.content)) as zf:
                self.assertIn("README-WORDPRESS.md", zf.namelist())
        finally:
            self._drop_job(job_id, job_dir)

    def test_wordpress_endpoint_not_ready_and_not_found(self):
        job_id, job_dir = self._make_job(job_id="abcdef654322", status="running")
        try:
            self.assertEqual(
                self.client.get(f"/api/jobs/{job_id}/wordpress").status_code, 409)
        finally:
            self._drop_job(job_id, job_dir)
        self.assertEqual(
            self.client.get("/api/jobs/000000000000/wordpress").status_code, 404)

    def test_wordpress_endpoint_respects_api_key_cookie(self):
        job_id, job_dir = self._make_job(job_id="abcdef654323")
        old_key = self.app_module.API_KEY
        self.app_module.API_KEY = "chave-de-teste"
        try:
            self.assertEqual(
                self.client.get(f"/api/jobs/{job_id}/wordpress").status_code, 401)
            resp = self.client.get(
                f"/api/jobs/{job_id}/wordpress",
                cookies={"cloneagent_api_key": "chave-de-teste"},
            )
            self.assertEqual(resp.status_code, 200)
            resp = self.client.get(
                f"/api/jobs/{job_id}/wordpress",
                headers={"X-Api-Key": "chave-de-teste"},
            )
            self.assertEqual(resp.status_code, 200)
        finally:
            self.app_module.API_KEY = old_key
            self._drop_job(job_id, job_dir)


if __name__ == "__main__":
    unittest.main()
