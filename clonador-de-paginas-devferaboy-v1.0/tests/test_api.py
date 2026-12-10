"""Testes da API local (health, config, validações e relatório)."""

import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

from fastapi.testclient import TestClient

import app as app_module


class ApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(app_module.app)

    def test_healthz_and_version(self):
        resp = self.client.get("/healthz")
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertTrue(data["ok"])
        self.assertEqual(data["version"], "1.0.0")

    def test_config(self):
        resp = self.client.get("/api/config")
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertEqual(data["version"], "1.0.0")
        self.assertIn("import_token", data)
        self.assertIn("api_key_required", data)

    def test_index_has_validator_ui(self):
        resp = self.client.get("/")
        self.assertEqual(resp.status_code, 200)
        self.assertIn("optValidate", resp.text)
        self.assertIn("validationBox", resp.text)
        self.assertIn("wordpressBtn", resp.text)
        self.assertIn("Exportar para WordPress", resp.text)

    def test_clone_invalid_port_is_400_not_500(self):
        resp = self.client.post("/api/clone", json={"url": "https://exemplo.com:99999/"})
        self.assertEqual(resp.status_code, 400)

    def test_clone_localhost_blocked(self):
        resp = self.client.post("/api/clone", json={"url": "http://localhost:8000/"})
        self.assertEqual(resp.status_code, 400)

    def test_import_requires_token(self):
        resp = self.client.post("/api/import", json={
            "url": "https://exemplo.com/", "html": "<html><body>oi</body></html>"})
        self.assertEqual(resp.status_code, 401)

    def test_job_not_found(self):
        resp = self.client.get("/api/jobs/000000000000")
        self.assertEqual(resp.status_code, 404)

    def test_validation_endpoint_returns_report(self):
        job_id = "abcdef123456"
        job = app_module.Job(id=job_id, url="https://exemplo.com/")
        job.status = "done"
        job.result = {
            "slug": "exemplo",
            "validation": {"status": "aprovado", "nota": 97, "resumo": "ok"},
        }
        app_module.JOBS[job_id] = job
        try:
            resp = self.client.get(f"/api/jobs/{job_id}/validation")
            self.assertEqual(resp.status_code, 200)
            self.assertEqual(resp.json()["nota"], 97)
        finally:
            app_module.JOBS.pop(job_id, None)

    def test_validate_clone_option_defaults_on(self):
        req = app_module.CloneRequest(url="https://exemplo.com/")
        self.assertTrue(req.validate_clone)
        self.assertTrue(req.to_options().validate_clone)
        req_off = app_module.CloneRequest(url="https://exemplo.com/", validate_clone=False)
        self.assertFalse(req_off.to_options().validate_clone)


if __name__ == "__main__":
    unittest.main()
