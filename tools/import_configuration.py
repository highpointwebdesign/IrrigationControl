#!/usr/bin/env python3
"""Import the Lucee SQLite configuration into an ESP32 controller."""

import argparse
import json
from pathlib import Path
import sqlite3
from urllib.request import Request, urlopen


def read_configuration(database):
    with sqlite3.connect(f"{Path(database).resolve().as_uri()}?mode=ro", uri=True) as connection:
        connection.row_factory = sqlite3.Row
        settings = dict(connection.execute("SELECT key, value FROM settings"))
        zones = []
        for row in connection.execute(
            "SELECT id, name, relay_channel, max_minutes, enabled, default_minutes FROM zones ORDER BY id"
        ):
            zone = dict(row)
            zone["enabled"] = bool(zone["enabled"])
            zones.append(zone)

        schedules = []
        for row in connection.execute("SELECT id, name, start_time, enabled FROM schedules ORDER BY id"):
            schedule = {
                "id": row["id"],
                "name": row["name"],
                "start": row["start_time"],
                "enabled": bool(row["enabled"]),
                "days": [day[0] for day in connection.execute(
                    "SELECT dow FROM schedule_days WHERE schedule_id = ? ORDER BY dow", (row["id"],)
                )],
                "steps": [
                    {"zone": step["zone_id"], "minutes": step["minutes"]}
                    for step in connection.execute(
                        "SELECT zone_id, minutes FROM schedule_zones WHERE schedule_id = ? ORDER BY position",
                        (row["id"],),
                    )
                ],
            }
            schedules.append(schedule)

    return {
        "version": int(settings["schedule_version"]),
        "timezone": settings["timezone"],
        "default_schedule_start": settings["default_schedule_start"],
        "zone_count": int(settings["zone_count"]),
        "default_minutes": int(settings["default_zone_minutes"]),
        "maximum_minutes": int(settings["default_zone_minutes_max"]),
        "zones": zones,
        "schedules": schedules,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("device", help="ESP32 address, e.g. http://192.168.1.50")
    parser.add_argument(
        "--database", default=Path(__file__).resolve().parents[1] / "data" / "irrigation.db"
    )
    args = parser.parse_args()
    body = json.dumps(read_configuration(args.database)).encode("utf-8")
    request = Request(
        args.device.rstrip("/") + "/api/config", data=body, method="PUT",
        headers={"Content-Type": "application/json"},
    )
    with urlopen(request, timeout=15) as response:
        print(response.read().decode("utf-8"))


if __name__ == "__main__":
    main()
