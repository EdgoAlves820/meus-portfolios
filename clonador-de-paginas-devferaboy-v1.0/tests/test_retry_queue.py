"""Testes da fila de URLs (UI) e do 'tentar de novo só o que falhou' (v2.8)."""

import asyncio
import os
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

import assets as assets_module
from assets import AssetManager
from models import CloneOptions, CloneStats
from retry_failed import RetryError, retry_failed_assets

PNG_1PX = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
    "0000000a49444154789c6360000000020001e221bc330000000049454e44ae426082"
)
LOGO_URL = "https://cdn.exemplo.com/assets/logo.png"


def make_site(root: Path) -> Path:
    site = root / "site"
    site.mkdir(parents=True)
    (site / "index.html").write_text(
        f'<!doctype html><html lang="pt-BR"><body><h1>Loja</h1>'
        f'<img src="{LOGO_URL}" alt="Logo"></body></html>',
        "utf-8",
    )
    return site


class RetryFailedTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.site = make_site(self.root)
        self.job_dir = self.root / "job"
        self.job_dir.mkdir()
        self._orig_pinned = assets_module.pinned_get
        self._orig_safe = assets_module.is_safe_remote_url

    def tearDown(self):
        assets_module.pinned_get = self._orig_pinned
        assets_module.is_safe_remote_url = self._orig_safe
        self.tmp.cleanup()

    def _patch_fetch(self, fail: bool):
        async def fake_pinned_get(client, url, headers=None, max_bytes=None, timeout=None):
            if fail:
                raise RuntimeError("HTTP 503 indisponível")
            return PNG_1PX, "image/png", url

        assets_module.pinned_get = fake_pinned_get
        assets_module.is_safe_remote_url = lambda url: True

    def test_retry_recovers_asset_rewrites_and_repacks(self):
        self._patch_fetch(fail=False)
        failed = [{
            "url": LOGO_URL, "raw_url": LOGO_URL,
            "base_url": "https://exemplo.com/", "kind": "img",
        }]
        report = asyncio.run(retry_failed_assets(
            self.site, self.job_dir, failed,
            page_url="https://exemplo.com/", options={"js_mode": "none"},
        ))
        self.assertEqual(len(report["recovered"]), 1)
        self.assertEqual(report["still_failed"], [])
        local = report["recovered"][0]["file"]
        self.assertTrue((self.site / local).is_file())
        html = (self.site / "index.html").read_text("utf-8")
        self.assertNotIn(LOGO_URL, html)
        self.assertIn(local, html)
        self.assertIn("index.html", report["files_changed"])
        self.assertEqual(report["retry_stats"]["images"], 1)
        # ZIP reempacotado já contém o asset recuperado e o HTML novo
        with zipfile.ZipFile(self.job_dir / "clone.zip") as zf:
            names = zf.namelist()
            self.assertIn(local, names)
            inner = zf.read("index.html").decode("utf-8")
        self.assertIn(local, inner)

    def test_retry_keeps_still_failing_asset(self):
        self._patch_fetch(fail=True)
        failed = [{
            "url": LOGO_URL, "raw_url": LOGO_URL,
            "base_url": "https://exemplo.com/", "kind": "img",
        }]
        report = asyncio.run(retry_failed_assets(
            self.site, self.job_dir, failed,
            page_url="https://exemplo.com/", options={"js_mode": "none"},
        ))
        self.assertEqual(report["recovered"], [])
        self.assertEqual(len(report["still_failed"]), 1)
        html = (self.site / "index.html").read_text("utf-8")
        self.assertIn(LOGO_URL, html)

    def test_retry_without_failed_list_is_error(self):
        with self.assertRaises(RetryError):
            asyncio.run(retry_failed_assets(
                self.site, self.job_dir, [], page_url="https://exemplo.com/",
            ))

    def test_asset_manager_records_structured_failure(self):
        self._patch_fetch(fail=True)

        async def run():
            stats = CloneStats()
            mgr = AssetManager(
                site_dir=self.site, page_url="https://exemplo.com/",
                opts=CloneOptions(js_mode="none"), stats=stats,
                log=lambda *a: None, progress=lambda *a: None,
                cancel_event=asyncio.Event(),
            )
            try:
                result = await mgr.get(LOGO_URL, "https://exemplo.com/", kind="img")
            finally:
                await mgr.close()
            return result, stats

        result, stats = asyncio.run(run())
        self.assertIsNone(result)
        self.assertEqual(stats.failed, 1)
        self.assertEqual(len(stats.failed_assets), 1)
        item = stats.failed_assets[0]
        self.assertEqual(item["url"], LOGO_URL)
        self.assertEqual(item["base_url"], "https://exemplo.com/")
        self.assertEqual(item["kind"], "img")
        self.assertIn("503", item["error"])


class RetryQueueApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from fastapi.testclient import TestClient

        import app as app_module

        cls.app_module = app_module
        cls.client = TestClient(app_module.app)
        cls._orig_pinned = assets_module.pinned_get
        cls._orig_safe = assets_module.is_safe_remote_url

    @classmethod
    def tearDownClass(cls):
        assets_module.pinned_get = cls._orig_pinned
        assets_module.is_safe_remote_url = cls._orig_safe

    def _make_job(self, job_id: str, failed_assets):
        app_module = self.app_module
        job = app_module.Job(id=job_id, url="https://exemplo.com/")
        job.status = "done"
        job.result = {
            "slug": "exemplo",
            "final_url": "https://exemplo.com/",
            "options": {"js_mode": "none"},
            "stats": {
                "css": 0, "images": 0, "fonts": 0, "scripts": 0, "media": 0,
                "total_files": 0, "total_bytes": 0, "failed": len(failed_assets),
                "failed_assets": failed_assets, "warnings": [],
            },
        }
        app_module.JOBS[job_id] = job
        job_dir = app_module.JOBS_DIR / job_id
        site = make_site(job_dir)
        (job_dir / "clone.zip").write_bytes(b"zip-antigo")
        return job_dir, site

    def test_retry_endpoint_recovers_and_updates_stats(self):
        async def fake_pinned_get(client, url, headers=None, max_bytes=None, timeout=None):
            return PNG_1PX, "image/png", url

        assets_module.pinned_get = fake_pinned_get
        assets_module.is_safe_remote_url = lambda url: True
        job_id = "retryapi123456"
        failed = [{
            "url": LOGO_URL, "raw_url": LOGO_URL,
            "base_url": "https://exemplo.com/", "kind": "img",
        }]
        job_dir, site = self._make_job(job_id, failed)
        try:
            resp = self.client.post(f"/api/jobs/{job_id}/retry-failed")
            self.assertEqual(resp.status_code, 200, resp.text)
            data = resp.json()
            self.assertEqual(len(data["recovered"]), 1)
            self.assertEqual(data["still_failed"], [])
            job = self.app_module.JOBS[job_id]
            self.assertEqual(job.result["stats"]["failed"], 0)
            self.assertEqual(job.result["stats"]["images"], 1)
            html = (site / "index.html").read_text("utf-8")
            self.assertNotIn(LOGO_URL, html)
        finally:
            self.app_module.JOBS.pop(job_id, None)

    def test_retry_endpoint_without_list_is_409(self):
        job_id = "retryapi789012"
        job_dir, site = self._make_job(job_id, [])
        try:
            resp = self.client.post(f"/api/jobs/{job_id}/retry-failed")
            self.assertEqual(resp.status_code, 409)
        finally:
            self.app_module.JOBS.pop(job_id, None)

    def test_retry_endpoint_unknown_job_404(self):
        resp = self.client.post("/api/jobs/naoexiste12345/retry-failed")
        self.assertEqual(resp.status_code, 404)

    def test_index_has_queue_and_retry_ui(self):
        resp = self.client.get("/")
        self.assertEqual(resp.status_code, 200)
        self.assertIn("queueInput", resp.text)
        self.assertIn("Fila de URLs", resp.text)
        self.assertIn("startQueue", resp.text)
        self.assertIn("retryFailedBtn", resp.text)
        self.assertIn("Tentar de novo só o que falhou", resp.text)


if __name__ == "__main__":
    unittest.main()
