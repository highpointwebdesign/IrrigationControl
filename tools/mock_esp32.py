#!/usr/bin/env python3
"""Local-only ESP32 simulator for the irrigation dashboard."""

import argparse
import json
import math
import os
import re
import tempfile
import threading
import time
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
TIME_PATTERN = re.compile(r"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$")


def integer(value, minimum, maximum):
    return type(value) is int and minimum <= value <= maximum


def validate_steps(steps, zones):
    if not isinstance(steps, list) or not steps:
        raise ValueError("At least one step is required.")
    seen = set()
    for step in steps:
        if not isinstance(step, dict):
            raise ValueError("Each step must be an object.")
        zone = step.get("zone")
        if not integer(zone, 1, 16) or zone not in zones or zone in seen:
            raise ValueError("Steps must use distinct, enabled zones.")
        if not integer(step.get("minutes"), 1, zones[zone]):
            raise ValueError("Step minutes must be within the zone maximum.")
        seen.add(zone)


def validate_document(doc):
    if not isinstance(doc, dict):
        raise ValueError("A schedule object is required.")
    if not integer(doc.get("version"), 0, 2147483647):
        raise ValueError("Version must be a nonnegative integer.")
    tz = doc.get("tz")
    if not isinstance(tz, str) or not re.fullmatch(r"[A-Za-z0-9<>,.+:/-]{1,128}", tz):
        raise ValueError("A POSIX time zone is required.")
    count = doc.get("zone_count")
    if not integer(count, 1, 16):
        raise ValueError("Zone count must be between 1 and 16.")
    if not isinstance(doc.get("zones"), list):
        raise ValueError("Zones must be an array.")
    zones = {}
    seen_ids = set()
    relays = set()
    for zone in doc["zones"]:
        if not isinstance(zone, dict):
            raise ValueError("Each zone must be an object.")
        zone_id, relay = zone.get("id"), zone.get("relay")
        if not integer(zone_id, 1, count) or zone_id in seen_ids:
            raise ValueError("Zone IDs must be unique and within zone count.")
        if not integer(relay, 1, 16) or relay in relays:
            raise ValueError("Relay channels must be unique and between 1 and 16.")
        if type(zone.get("enabled")) is not bool or not integer(zone.get("max_minutes"), 1, 2147483647):
            raise ValueError("Each zone requires enabled and positive max_minutes.")
        seen_ids.add(zone_id)
        relays.add(relay)
        if zone["enabled"]:
            zones[zone_id] = zone["max_minutes"]
    if not isinstance(doc.get("schedules"), list):
        raise ValueError("Schedules must be an array.")
    schedule_ids = set()
    for schedule in doc["schedules"]:
        if not isinstance(schedule, dict) or not integer(schedule.get("id"), 1, 2147483647):
            raise ValueError("Each schedule requires a positive ID.")
        if schedule["id"] in schedule_ids:
            raise ValueError("Schedule IDs must be unique.")
        schedule_ids.add(schedule["id"])
        if not isinstance(schedule.get("name"), str) or not schedule["name"].strip():
            raise ValueError("Each schedule requires a name.")
        if type(schedule.get("enabled")) is not bool:
            raise ValueError("Each schedule requires an enabled flag.")
        if not isinstance(schedule.get("start"), str) or not TIME_PATTERN.fullmatch(schedule["start"]):
            raise ValueError("Schedule start must be HH:MM.")
        days = schedule.get("days")
        if not isinstance(days, list) or not days or any(not integer(day, 0, 6) for day in days) or len(set(days)) != len(days):
            raise ValueError("Schedule days must be unique values from 0 to 6.")
        validate_steps(schedule.get("steps"), zones)
    return zones


class MockESP32:
    def __init__(self, state_path, wall_clock=time.time, monotonic=time.monotonic):
        self.state_path = Path(state_path)
        self.wall_clock = wall_clock
        self.monotonic = monotonic
        self.started = monotonic()
        self.lock = threading.RLock()
        self.document = None
        self.zones = {}
        self.active = None
        self.queue = []
        self.last_minute = None
        self.executed = set()
        if self.state_path.exists():
            with self.state_path.open(encoding="utf-8") as file:
                doc = json.load(file)
            self.zones = validate_document(doc)
            self.document = doc
            self._set_timezone(doc["tz"])

    @staticmethod
    def _set_timezone(tz):
        os.environ["TZ"] = tz
        time.tzset()

    def put_schedule(self, doc):
        zones = validate_document(doc)
        with self.lock:
            self.state_path.parent.mkdir(parents=True, exist_ok=True)
            temporary = None
            try:
                with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=self.state_path.parent, delete=False) as file:
                    temporary = file.name
                    json.dump(doc, file, ensure_ascii=False)
                    file.flush()
                    os.fsync(file.fileno())
                os.replace(temporary, self.state_path)
            finally:
                if temporary is not None and os.path.exists(temporary):
                    os.unlink(temporary)
            self.document = doc
            self.zones = zones
            self._set_timezone(doc["tz"])
            return {"ok": True, "version": doc["version"]}

    def _start_next(self, now):
        if self.queue:
            self.active = self.queue.pop(0)
            self.active["ends_at"] = now + self.active["minutes"] * 60
        else:
            self.active = None

    def tick(self):
        with self.lock:
            now = self.monotonic()
            while self.active is not None and now >= self.active["ends_at"]:
                self._start_next(self.active["ends_at"])
            minute = int(self.wall_clock() // 60)
            if self.document is None or minute == self.last_minute:
                return
            self.last_minute = minute
            local = datetime.fromtimestamp(self.wall_clock())
            today = local.date().isoformat()
            self.executed = {key for key in self.executed if key[0] == today}
            weekday = (local.weekday() + 1) % 7
            for schedule in self.document["schedules"]:
                key = (today, schedule["id"], schedule["start"])
                if (schedule["enabled"] and weekday in schedule["days"]
                        and local.strftime("%H:%M") == schedule["start"] and key not in self.executed):
                    self.executed.add(key)
                    self.queue.extend({**step, "source": "schedule", "label": schedule["name"],
                                       "schedule_id": schedule["id"]} for step in schedule["steps"])
            if self.active is None:
                self._start_next(now)

    def get_schedule(self):
        with self.lock:
            return self.document

    def status(self):
        with self.lock:
            self.tick()
            active = None
            if self.active is not None:
                active = {
                    "zone": self.active["zone"],
                    "seconds_left": max(0, math.ceil(self.active["ends_at"] - self.monotonic())),
                    "source": self.active["source"],
                    "label": self.active["label"],
                }
                if "schedule_id" in self.active:
                    active["schedule_id"] = self.active["schedule_id"]
            return {
                "time": datetime.fromtimestamp(self.wall_clock()).astimezone().isoformat(timespec="seconds"),
                "version": self.document["version"] if self.document is not None else -1,
                "active": active,
                "queue": [{"zone": item["zone"], "minutes": item["minutes"]} for item in self.queue],
                "uptime_s": int(self.monotonic() - self.started),
                "mock": True,
            }

    def run(self, body):
        with self.lock:
            if not isinstance(body, dict) or body.get("source") not in ("manual", "run_all"):
                raise ValueError("Source must be manual or run_all.")
            if "schedule_id" in body and (body["source"] != "manual" or not integer(body["schedule_id"], 1, 2147483647)):
                raise ValueError("Schedule ID must be a positive integer for a manual run.")
            validate_steps(body.get("steps"), self.zones)
            source = body["source"]
            label = "Manual" if source == "manual" else "Run All"
            schedule = {"schedule_id": body["schedule_id"]} if "schedule_id" in body else {}
            self.queue = [{**step, **schedule, "source": source, "label": label} for step in body["steps"]]
            self._start_next(self.monotonic())
            return {"ok": True}

    def stop(self):
        with self.lock:
            self.active = None
            self.queue = []
            return {"ok": True}

    def skip(self):
        with self.lock:
            if self.active is not None:
                self._start_next(self.monotonic())
            return {"ok": True}


class MockHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        if self.command == "GET" and self.path == "/status":
            return
        super().log_message(format, *args)

    def respond(self, status, data):
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def read_json(self):
        try:
            size = int(self.headers.get("Content-Length", "0"))
        except ValueError as error:
            raise ValueError("Invalid content length.") from error
        if size <= 0 or size > 1024 * 1024:
            raise ValueError("A JSON body under 1 MiB is required.")
        try:
            return json.loads(self.rfile.read(size))
        except (UnicodeDecodeError, json.JSONDecodeError) as error:
            raise ValueError("Invalid JSON body.") from error

    def do_GET(self):
        if self.path == "/status":
            self.respond(200, self.server.device.status())
        elif self.path == "/schedule":
            doc = self.server.device.get_schedule()
            self.respond(200 if doc is not None else 404, doc if doc is not None else {"ok": False, "error": "No schedule stored."})
        else:
            self.respond(404, {"ok": False, "error": "Not found."})

    def do_PUT(self):
        if self.path != "/schedule":
            self.respond(404, {"ok": False, "error": "Not found."})
            return
        try:
            self.respond(200, self.server.device.put_schedule(self.read_json()))
        except ValueError as error:
            self.respond(400, {"ok": False, "error": str(error)})
        except OSError as error:
            self.respond(500, {"ok": False, "error": f"Could not persist schedule: {error}"})

    def do_POST(self):
        try:
            if self.path == "/run":
                result = self.server.device.run(self.read_json())
            elif self.path == "/stop":
                result = self.server.device.stop()
            elif self.path == "/skip":
                result = self.server.device.skip()
            else:
                self.respond(404, {"ok": False, "error": "Not found."})
                return
            self.respond(200, result)
        except ValueError as error:
            self.respond(400, {"ok": False, "error": str(error)})


class MockServer(ThreadingHTTPServer):
    def __init__(self, address, device):
        self.device = device
        super().__init__(address, MockHandler)


def main():
    parser = argparse.ArgumentParser(description="Run a loopback-only ESP32 simulator.")
    parser.add_argument("--port", type=int, default=8767)
    parser.add_argument("--state", type=Path, default=ROOT / "data" / "mock-esp32-schedule.json")
    args = parser.parse_args()
    device = MockESP32(args.state)
    server = MockServer(("127.0.0.1", args.port), device)

    def run_clock():
        while True:
            device.tick()
            time.sleep(0.25)

    threading.Thread(target=run_clock, daemon=True).start()
    print(f"Mock ESP32 listening on http://127.0.0.1:{server.server_port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
