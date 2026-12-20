# ESP32 dashboard and HTTP API

The ESP32 serves the dashboard and stores zones, settings and schedules as
JSON in its own LittleFS partition. Lucee is no longer needed. The firmware
is still **experimental and relay-free**: it simulates watering and does not
activate any relay pins.

## Initial installation and SQLite import

1. Build and upload the firmware:

   ```sh
   python3 -m platformio run -d firmware -t upload
   ```

2. Stage and upload the website:

   ```sh
   python3 tools/prepare_website.py
   python3 -m platformio run -d firmware -t uploadfs
   ```

3. If Wi-Fi has not been configured, connect to the password-protected setup
   network shown on the 115200-baud serial monitor and configure Wi-Fi at
   `http://192.168.4.1/`. The serial monitor then prints the controller's
   address. To reopen setup later, hold BOOT for three seconds while the
   firmware is running.
4. Import the existing SQLite configuration once, replacing `DEVICE_IP` with
   the controller address:

   ```sh
   python3 tools/import_configuration.py http://DEVICE_IP
   ```

   `--database PATH` selects a different SQLite file. The import reads the
   database without changing it and replaces the controller configuration,
   including enabled schedules. Do not repeat it after editing the dashboard
   unless you intend to replace those edits with the older SQLite data.
5. Open `http://DEVICE_IP/` in a browser on the same network.

The website staging script compresses the HTML, CSS, JavaScript and drop icon.
The controller serves the compressed files with their original content types and
`Content-Encoding: gzip`; API responses are not compressed. Browsers can use
the drop icon for home-screen shortcuts. Deploy both the
updated firmware and website image when upgrading from the uncompressed
website version.

The website and configuration use separate LittleFS partitions. Repeat step 2
after changing website files; this does not replace the configuration. Back up
the current configuration before changing the partition layout or erasing
flash, for example with `curl http://DEVICE_IP/api/config > config-backup.json`.
To restore it, use
`curl -X PUT -H 'Content-Type: application/json' --data-binary @config-backup.json http://DEVICE_IP/api/config`.

The partition layout differs from older firmware. The first upload installs
the new layout and does not import the old NVS schedule automatically. The
SQLite import is required before the dashboard can load its configuration.
The existing SQLite database is retained as a separate backup.

## API

All dashboard requests use the same origin as the website.

- `GET /api/config` returns the complete configuration.
- `PUT /api/config` replaces and saves it, and immediately updates the
  simulator. The configuration contains `version`, `timezone`,
  `default_schedule_start`, `zone_count`, `default_minutes`,
  `maximum_minutes`, `zones` and `schedules`. Schedules contain ordered
  `steps` and weekday numbers (Sunday = 0). Hidden or out-of-service zones
  remain in the saved configuration but are omitted from simulated runs.
- `GET /api/status` returns the current time, active zone, queue and version.
  When a zone is active, `active.zone_elapsed_s` and `active.run_elapsed_s`
  report elapsed seconds for the zone and the overall run. Skipping a zone
  resets the zone timer but not the overall run timer.
- `POST /api/run` starts an ordered run, e.g.
  `{"source":"manual","steps":[{"zone":1,"minutes":5}]}`. A manual saved
  schedule can also specify `schedule_id`.
- `POST /api/stop` stops the current run and clears its queue.
- `POST /api/skip` advances to the next zone.

The existing direct `/status`, `/run`, `/stop`, `/skip` and read-only
`GET /schedule` endpoints remain available. `GET /schedule` shows the
simulator's filtered schedule, not the complete dashboard configuration.
`PUT /schedule` is no longer supported: configuration changes must use
`PUT /api/config`.

## Current limitations

Automatic scheduling uses network time and starts an enabled schedule at its
local weekday and minute. An occurrence is skipped if another run is active;
missed-run recovery and durable run history are not connected. Scheduled
starts are not remembered across reboots. Configuration editing does not yet
check for overlapping schedules or coordinate simultaneous browser edits.

The API has no authentication or transport encryption. Anyone on the local
network can manage the controller; do not expose it directly to the internet.
GPIO 2 indicates connectivity and commands. The Wi-Fi setup page may briefly
be reachable from the local network while the device joins it.
