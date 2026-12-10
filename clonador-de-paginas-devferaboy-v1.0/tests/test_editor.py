"""Testes do editor rápido pós-clone (textos e links) e do endpoint /edit."""

import json
import os
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

from editor import EditError, apply_edits, rebuild_package


def make_site(root: Path) -> Path:
    site = root / "site"
    (site / "assets").mkdir(parents=True)
    (site / "assets" / "style.css").write_text(
        "body{background:url(../img/bg-antigo.png)}", "utf-8"
    )
    (site / "index.html").write_text(
        """<!doctype html><html lang="pt-BR"><head>
        <title>Empresa Antiga — Início</title>
        <meta name="description" content="Site da Empresa Antiga">
        <style>.hero{background:url(assets/bg-antigo.png)}</style>
        <script>var nome = "Empresa Antiga";</script>
        </head><body>
        <h1>Empresa Antiga</h1>
        <p>Bem-vindo à Empresa Antiga, serviços desde 2020.</p>
        <img src="assets/logo-antiga.png" alt="Logo da Empresa Antiga" srcset="assets/logo-antiga.png 1x">
        <a href="https://wa.me/5511999999999">Chamar no WhatsApp</a>
        <a href="https://instagram.com/empresaantiga">Instagram</a>
        </body></html>""",
        "utf-8",
    )
    return site


class EditorUnitTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.site = make_site(Path(self.tmp.name))

    def tearDown(self):
        self.tmp.cleanup()

    def test_text_replacement_counts_and_scope(self):
        report = apply_edits(
            self.site,
            text_replacements=[{"from": "Empresa Antiga", "to": "Minha Empresa"}],
        )
        html = (self.site / "index.html").read_text("utf-8")
        self.assertIn("Minha Empresa", html)
        self.assertNotIn("<h1>Empresa Antiga</h1>", html)
        # <script> não é alterado
        self.assertIn('var nome = "Empresa Antiga";', html)
        # título, meta description e alt contam como texto
        item = report["text_replacements"][0]
        self.assertGreaterEqual(item["count"], 5)
        self.assertEqual(report["files_changed"], ["index.html"])

    def test_link_replacement_href_srcset_and_css(self):
        report = apply_edits(
            self.site,
            link_replacements=[
                {"from": "5511999999999", "to": "5521988887777"},
                {"from": "bg-antigo.png", "to": "bg-novo.png"},
                {"from": "logo-antiga.png", "to": "logo-nova.png"},
            ],
        )
        html = (self.site / "index.html").read_text("utf-8")
        css = (self.site / "assets" / "style.css").read_text("utf-8")
        self.assertIn("wa.me/5521988887777", html)
        self.assertIn("assets/logo-nova.png 1x", html)
        self.assertIn("url(../img/bg-novo.png)", css)
        self.assertIn("url(assets/bg-novo.png)", html)  # <style> inline
        self.assertEqual(report["link_replacements"][0]["count"], 1)
        self.assertEqual(sorted(report["files_changed"]), ["assets/style.css", "index.html"])

    def test_unmatched_pair_warns(self):
        report = apply_edits(
            self.site,
            text_replacements=[{"from": "TextoQueNaoExiste", "to": "X"}],
        )
        self.assertEqual(report["total_changes"], 0)
        self.assertEqual(report["files_changed"], [])
        self.assertTrue(any("não encontrado" in w for w in report["warnings"]))

    def test_empty_pairs_rejected(self):
        with self.assertRaises(EditError):
            apply_edits(self.site)

    def test_dangerous_link_scheme_rejected(self):
        with self.assertRaises(EditError):
            apply_edits(
                self.site,
                link_replacements=[{"from": "https://wa.me/1", "to": "javascript:alert(1)"}],
            )

    def test_rebuild_package_after_edit(self):
        apply_edits(
            self.site,
            text_replacements=[{"from": "Empresa Antiga", "to": "Minha Empresa"}],
        )
        job_dir = Path(self.tmp.name) / "job"
        job_dir.mkdir()
        entries = rebuild_package(self.site, job_dir)
        self.assertTrue((job_dir / "clone.zip").exists())
        with zipfile.ZipFile(job_dir / "clone.zip") as zf:
            inner = zf.read("index.html").decode("utf-8")
        self.assertIn("Minha Empresa", inner)
        listing = json.loads((job_dir / "files.json").read_text("utf-8"))
        self.assertEqual([e["path"] for e in listing], [e["path"] for e in entries])


class EditorApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from fastapi.testclient import TestClient

        import app as app_module

        cls.app_module = app_module
        cls.client = TestClient(app_module.app)

    def _make_job(self, job_id: str):
        app_module = self.app_module
        job = app_module.Job(id=job_id, url="https://exemplo.com/")
        job.status = "done"
        job.result = {"slug": "exemplo"}
        app_module.JOBS[job_id] = job
        job_dir = app_module.JOBS_DIR / job_id
        site = make_site(job_dir)
        (job_dir / "clone.zip").write_bytes(b"zip-antigo")
        return job_dir, site

    def _cleanup(self, job_id: str):
        self.app_module.JOBS.pop(job_id, None)

    def test_edit_endpoint_applies_and_rebuilds(self):
        job_id = "editorapi12345"
        job_dir, site = self._make_job(job_id)
        try:
            resp = self.client.post(
                f"/api/jobs/{job_id}/edit",
                json={
                    "text_replacements": [{"from": "Empresa Antiga", "to": "Minha Empresa"}],
                    "link_replacements": [{"from": "5511999999999", "to": "5521988887777"}],
                },
            )
            self.assertEqual(resp.status_code, 200, resp.text)
            data = resp.json()
            self.assertGreater(data["total_changes"], 0)
            html = (site / "index.html").read_text("utf-8")
            self.assertIn("Minha Empresa", html)
            self.assertIn("5521988887777", html)
            # ZIP reempacotado com o conteúdo novo
            with zipfile.ZipFile(job_dir / "clone.zip") as zf:
                inner = zf.read("index.html").decode("utf-8")
            self.assertIn("Minha Empresa", inner)
        finally:
            self._cleanup(job_id)

    def test_edit_endpoint_empty_is_400(self):
        job_id = "editorapi67890"
        self._make_job(job_id)
        try:
            resp = self.client.post(f"/api/jobs/{job_id}/edit", json={})
            self.assertEqual(resp.status_code, 400)
        finally:
            self._cleanup(job_id)

    def test_edit_endpoint_unknown_job_404(self):
        resp = self.client.post(
            "/api/jobs/naoexiste12345/edit",
            json={"text_replacements": [{"from": "a", "to": "b"}]},
        )
        self.assertEqual(resp.status_code, 404)

    def test_index_has_editor_ui(self):
        resp = self.client.get("/")
        self.assertEqual(resp.status_code, 200)
        self.assertIn("editorBox", resp.text)
        self.assertIn("Editar textos e links do clone", resp.text)
        self.assertIn("applyEditsBtn", resp.text)


if __name__ == "__main__":
    unittest.main()
