#!/usr/bin/env python3
"""Compress and stage the dashboard assets for PlatformIO's LittleFS image."""

import gzip
from pathlib import Path

ASSETS = (
    "index.html",
    "assets/dashboard.css",
    "assets/dashboard-api.js",
    "assets/dashboard.js",
    "assets/hydromesh-icon.png",
    "assets/js/vendor/sweetalert2/sweetalert2.all.min.js",
)


def prepare_website(site, destination):
    for relative in ASSETS:
        target = destination / (relative + ".gz")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(gzip.compress((site / relative).read_bytes(), compresslevel=9, mtime=0))
        uncompressed = destination / relative
        if uncompressed.exists():
            uncompressed.unlink()


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    destination = root / "firmware" / "data"
    prepare_website(root / "wwwroot", destination)
    print(f"Compressed website staged in {destination}")
