"""Testes das correções de segurança da v1.0.2.

Cobre: validação de Host (DNS rebinding), CSP em todos os arquivos do
clone, SSRF em faixas não-globais (CGNAT), recusa de HOST de rede sem
chave e limites do editor.
"""

import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

from fastapi.testclient import TestClient
from pydantic import ValidationError

import app as app_module
from security import is_private_ip


class HostValidationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(app_module.app)

    def test_evil_host_gets_403_and_no_token(self):
        resp = self.client.get("/api/config", headers={"Host": "evil.example"})
        self.assertEqual(resp.status_code, 403)
        self.assertNotIn("import_token", resp.text)
        self.assertNotIn(app_module.IMPORT_TOKEN, resp.text)

    def test_evil_host_with_port_and_origin_spoof_blocked(self):
        resp = self.client.get(
            "/api/config",
            headers={"Host": "evil.example:8000", "Origin": "http://evil.example:8000"},
        )
        self.assertEqual(resp.status_code, 403)

    def test_localhost_ok(self):
        resp = self.client.get("/api/config", headers={"Host": "localhost:8000"})
        self.assertEqual(resp.status_code, 200)
        self.assertIn("import_token", resp.json())

    def test_loopback_and_ipv6_ok(self):
        for host in ("127.0.0.1:8000", "[::1]:8000"):
            resp = self.client.get("/healthz", headers={"Host": host})
            self.assertEqual(resp.status_code, 200, host)

    def test_host_allowed_helper(self):
        allowed = {"localhost", "192.168.0.10", "*.local"}
        self.assertTrue(app_module._host_allowed("192.168.0.10:8000", allowed))
        self.assertTrue(app_module._host_allowed("meu-pc.local", allowed))
        self.assertFalse(app_module._host_allowed("local", allowed))
        self.assertFalse(app_module._host_allowed("", allowed))
        self.assertFalse(app_module._host_allowed("evil.example", allowed))


class CloneCspTests(unittest.TestCase):
    JOB_ID = "c0ffee123456"

    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(app_module.app)
        cls.site_dir = app_module.JOBS_DIR / cls.JOB_ID / "site"
        cls.site_dir.mkdir(parents=True, exist_ok=True)
        (cls.site_dir / "index.html").write_text("<html><body>oi</body></html>", "utf-8")
        (cls.site_dir / "logo.svg").write_text(
            '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>', "utf-8")
        (cls.site_dir / "style.css").write_text("body{}", "utf-8")
        job = app_module.Job(id=cls.JOB_ID, url="https://exemplo.com/")
        job.status = "done"
        job.result = {"slug": "exemplo", "options": {"js_mode": "none"}}
        app_module.JOBS[cls.JOB_ID] = job
        cls.job = job

    @classmethod
    def tearDownClass(cls):
        app_module.JOBS.pop(cls.JOB_ID, None)
        shutil.rmtree(app_module.JOBS_DIR / cls.JOB_ID, ignore_errors=True)

    def test_svg_and_css_get_sandbox_csp(self):
        for name in ("logo.svg", "style.css"):
            resp = self.client.get(f"/api/jobs/{self.JOB_ID}/site/{name}")
            self.assertEqual(resp.status_code, 200, name)
            self.assertEqual(resp.headers.get("content-security-policy"), "sandbox", name)
            self.assertEqual(resp.headers.get("referrer-policy"), "no-referrer", name)

    def test_html_keeps_js_mode_csp(self):
        resp = self.client.get(f"/api/jobs/{self.JOB_ID}/site/index.html")
        self.assertEqual(resp.headers.get("content-security-policy"), "sandbox allow-same-origin")
        self.job.result["options"]["js_mode"] = "safe"
        try:
            resp = self.client.get(f"/api/jobs/{self.JOB_ID}/site/index.html")
            self.assertEqual(resp.headers.get("content-security-policy"), "sandbox allow-scripts")
        finally:
            self.job.result["options"]["js_mode"] = "none"


class SsrfTests(unittest.TestCase):
    def test_cgnat_blocked(self):
        self.assertTrue(is_private_ip("100.64.0.1"))
        self.assertTrue(is_private_ip("100.100.100.200"))

    def test_public_allowed(self):
        self.assertFalse(is_private_ip("8.8.8.8"))
        self.assertFalse(is_private_ip("1.1.1.1"))

    def test_private_still_blocked(self):
        for ip in ("127.0.0.1", "192.168.0.1", "10.0.0.5", "::1", "169.254.169.254"):
            self.assertTrue(is_private_ip(ip), ip)


class BindConfigTests(unittest.TestCase):
    def test_network_host_without_key_refused(self):
        for host in ("0.0.0.0", "::", "192.168.0.10"):
            with self.assertRaises(RuntimeError, msg=host):
                app_module.validate_bind_config(host, "")

    def test_network_host_with_key_ok(self):
        app_module.validate_bind_config("0.0.0.0", "chave-forte")

    def test_loopback_without_key_ok(self):
        for host in ("127.0.0.1", "127.0.0.2", "localhost", "::1"):
            app_module.validate_bind_config(host, "")


class EditLimitsTests(unittest.TestCase):
    def test_too_many_replacements_rejected(self):
        pairs = [{"from": f"a{i}", "to": "b"} for i in range(101)]
        with self.assertRaises(ValidationError):
            app_module.EditRequest(text_replacements=pairs)

    def test_oversized_text_rejected(self):
        with self.assertRaises(ValidationError):
            app_module.EditRequest(text_replacements=[{"from": "x" * 2001, "to": "y"}])
        with self.assertRaises(ValidationError):
            app_module.EditRequest(link_replacements=[{"from": "a", "to": "y" * 2001}])

    def test_empty_from_rejected(self):
        with self.assertRaises(ValidationError):
            app_module.EditRequest(text_replacements=[{"from": "", "to": "y"}])

    def test_valid_pairs_keep_from_to_format(self):
        req = app_module.EditRequest(
            text_replacements=[{"from": "Empresa Antiga", "to": "Minha Empresa"}])
        self.assertEqual(
            req.text_replacements[0].model_dump(by_alias=True),
            {"from": "Empresa Antiga", "to": "Minha Empresa"},
        )


class JobLockTests(unittest.TestCase):
    def test_same_lock_per_job(self):
        self.assertIs(app_module._job_lock("job-a"), app_module._job_lock("job-a"))
        self.assertIsNot(app_module._job_lock("job-a"), app_module._job_lock("job-b"))


if __name__ == "__main__":
    unittest.main()
