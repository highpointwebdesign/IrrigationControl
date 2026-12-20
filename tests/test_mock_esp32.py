import json
import os
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

from tools.mock_esp32 import MockESP32, MockServer


class Clock:
    def __init__(self):
        self.wall = datetime(2026, 1, 5, 11, 59, tzinfo=timezone.utc).timestamp()
        self.elapsed = 100


class MockESP32Tests(unittest.TestCase):
    def setUp(self):
        self.original_tz = os.environ.get("TZ")
        self.addCleanup(self.restore_timezone)
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.state = Path(directory.name) / "schedule.json"
        self.clock = Clock()
        self.device = MockESP32(self.state, lambda: self.clock.wall, lambda: self.clock.elapsed)
        self.doc = {
            "version": 4,
            "tz": "CST6",
            "zone_count": 2,
            "zones": [
                {"id": 1, "relay": 1, "enabled": True, "max_minutes": 40},
                {"id": 2, "relay": 2, "enabled": True, "max_minutes": 40},
            ],
            "schedules": [{
                "id": 1, "name": "Morning", "enabled": True, "start": "06:00",
                "days": [1], "steps": [{"zone": 1, "minutes": 2}, {"zone": 2, "minutes": 3}],
            }],
        }

    def restore_timezone(self):
        if self.original_tz is None:
            os.environ.pop("TZ", None)
        else:
            os.environ["TZ"] = self.original_tz
        time.tzset()

    def test_schedule_persists_and_invalid_replacement_does_not_overwrite(self):
        self.assertEqual(self.device.put_schedule(self.doc), {"ok": True, "version": 4})
        invalid = {**self.doc, "zone_count": 0}
        with self.assertRaises(ValueError):
            self.device.put_schedule(invalid)
        restarted = MockESP32(self.state, lambda: self.clock.wall, lambda: self.clock.elapsed)
        self.assertEqual(restarted.get_schedule(), self.doc)
        self.assertEqual(restarted.status()["version"], 4)
        self.assertTrue(restarted.status()["mock"])

    def test_manual_run_progress_skip_replace_and_stop(self):
        self.device.put_schedule(self.doc)
        self.device.run({"source": "run_all", "steps": [{"zone": 1, "minutes": 1}, {"zone": 2, "minutes": 2}]})
        self.assertEqual(self.device.status()["active"]["zone"], 1)
        self.clock.elapsed += 60
        self.assertEqual(self.device.status()["active"]["zone"], 2)
        self.device.skip()
        self.assertIsNone(self.device.status()["active"])
        self.device.run({"source": "run_all", "steps": [{"zone": 1, "minutes": 1}, {"zone": 2, "minutes": 2}]})
        self.device.run({"source": "manual", "steps": [{"zone": 2, "minutes": 1}]})
        status = self.device.status()
        self.assertEqual((status["active"]["zone"], status["active"]["source"], status["queue"]), (2, "manual", []))
        self.device.stop()
        self.assertIsNone(self.device.status()["active"])

    def test_schedule_id_for_run_now_and_manual_replacement(self):
        self.device.put_schedule(self.doc)
        steps = [{"zone": 1, "minutes": 1}, {"zone": 2, "minutes": 1}]
        self.device.run({"source": "manual", "schedule_id": 1, "steps": steps})
        self.assertEqual(self.device.status()["active"]["schedule_id"], 1)
        self.device.skip()
        self.assertEqual(self.device.status()["active"]["schedule_id"], 1)
        with self.assertRaises(ValueError):
            self.device.run({"source": "run_all", "schedule_id": 1, "steps": steps})
        with self.assertRaises(ValueError):
            self.device.run({"source": "manual", "schedule_id": True, "steps": steps})
        self.device.run({"source": "manual", "steps": steps})
        self.assertNotIn("schedule_id", self.device.status()["active"])

    def test_scheduled_run_queues_behind_manual_and_does_not_repeat(self):
        self.device.put_schedule(self.doc)
        self.device.tick()
        self.device.run({"source": "manual", "steps": [{"zone": 2, "minutes": 5}]})
        self.clock.wall += 60
        self.clock.elapsed += 60
        status = self.device.status()
        self.assertEqual(status["active"]["source"], "manual")
        self.assertEqual(status["queue"], [{"zone": 1, "minutes": 2}, {"zone": 2, "minutes": 3}])
        self.device.put_schedule(self.doc)
        self.device.tick()
        self.assertEqual(len(self.device.status()["queue"]), 2)
        self.device.skip()
        self.assertEqual(self.device.status()["active"]["label"], "Morning")
        self.assertEqual(self.device.status()["active"]["schedule_id"], 1)
        self.device.stop()
        self.device.tick()
        self.assertIsNone(self.device.status()["active"])

    def test_http_endpoints_validate_and_report_status(self):
        server = MockServer(("127.0.0.1", 0), self.device)
        worker = threading.Thread(target=server.serve_forever)
        worker.start()
        self.addCleanup(worker.join)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        base = f"http://127.0.0.1:{server.server_port}"

        def request(path, method="GET", body=None):
            data = None if body is None else json.dumps(body).encode()
            req = urllib.request.Request(base + path, data=data, method=method, headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=5) as response:
                return json.load(response)

        self.assertEqual(request("/schedule", "PUT", self.doc), {"ok": True, "version": 4})
        self.assertEqual(request("/schedule"), self.doc)
        with self.assertRaises(urllib.error.HTTPError) as failure:
            request("/run", "POST", {"source": "manual", "steps": [{"zone": 1, "minutes": 41}]})
        self.assertEqual(failure.exception.code, 400)
        request("/run", "POST", {"source": "manual", "steps": [{"zone": 1, "minutes": 1}]})
        self.assertEqual(request("/status")["active"]["zone"], 1)
        request("/skip", "POST")
        self.assertIsNone(request("/status")["active"])
        self.assertTrue(request("/stop", "POST")["ok"])


if __name__ == "__main__":
    unittest.main()
