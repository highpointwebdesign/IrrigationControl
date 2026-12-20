# ESP32 HTTP API

Lucee stores configuration and sends it to the ESP32. The test firmware
persists the latest accepted schedule in flash, obtains time using NTP, and
simulates scheduled runs without Lucee. It does not control relays. Times in
schedules are local; database timestamps are UTC ISO strings. The device URL
and US time zone are configured in dashboard Settings.
The existing default time zone is `CST6` (fixed UTC-6, without daylight saving);
the time-zone selector offers daylight-saving choices.

## PUT /schedule

Replace the complete stored document:

```json
{
  "version": 7,
  "tz": "CST6",
  "zone_count": 12,
  "zones": [
    { "id": 1, "relay": 1, "enabled": true, "max_minutes": 60 },
    { "id": 2, "relay": 2, "enabled": true, "max_minutes": 60 }
  ],
  "schedules": [
    {
      "id": 1,
      "name": "Morning Watering",
      "enabled": true,
      "start": "06:00",
      "days": [1, 3, 5],
      "steps": [
        { "zone": 1, "minutes": 10 },
        { "zone": 2, "minutes": 15 }
      ]
    }
  ]
}
```

`zone_count` is 1–16. Include only zones whose IDs are at most `zone_count`;
zone names are not sent. `relay` is the relay channel. Days are 0 (Sunday)
through 6 (Saturday). Step array order is run order. Step durations must be
positive and no greater than the zone's `max_minutes`.

Only manually enabled schedules with at least one available step are sent.
Steps for disabled zones or zones above `zone_count` are omitted. These steps
remain in Lucee's database and become available again when the zone returns;
manually disabled schedules remain disabled.

Success: HTTP 200, `{"ok": true, "version": 7}`, where the version matches
the accepted document. Validation failure: HTTP 400,
`{"ok": false, "error": "..."}`.

## GET /schedule

Returns the currently stored schedule document, in the same format as
`PUT /schedule`.

## GET /status

```json
{
  "time": "2026-12-18T20:00:00-06:00",
  "version": 7,
  "active": {
    "zone": 3,
    "seconds_left": 360,
    "source": "schedule",
    "label": "Morning Watering",
    "schedule_id": 1
  },
  "queue": [{ "zone": 4, "minutes": 10 }],
  "uptime_s": 12345
}
```

`time` is ISO 8601. `active` is `null` when idle; otherwise its `source` is
`schedule`, `manual`, or `run_all`. The queue is in execution order.
For a scheduled run, `schedule_id` is the schedule's ID. For a manually
started schedule, it is the `schedule_id` supplied to `/run`. Omit it for
ordinary manual runs and Run All. Older devices may omit it; the dashboard
can identify an automatic run by name only when exactly one schedule matches.

## POST /run

Replace any current run with the supplied ordered steps:

```json
{
  "source": "manual",
  "schedule_id": 1,
  "steps": [{ "zone": 1, "minutes": 5 }]
}
```

`source` is `manual` or `run_all`. `schedule_id` is an optional positive
integer used only with `manual` when starting a saved schedule. The device
returns it in `active` for every step of that run; it does not change run
order or cause the device to look up the schedule.

## POST /stop

Stop all watering and clear the queue.

## POST /skip

Skip the active zone and continue with the next queued zone.

The response bodies for `/run`, `/stop`, and `/skip`, and device run-history
reporting, are not yet specified.

## Operation while disconnected

Lucee saves configuration even when synchronization fails. Until a later
successful push, the ESP32 continues using its previously stored document.
The dashboard reports the failed sync or offline state; an offline edit cannot
guarantee that watering has stopped. When disabling or hiding a zone, the
dashboard attempts to stop a known active or queued run before saving and
warns if it cannot do so.

The controller address can be changed in dashboard Settings using an IP
address or hostname, optionally with a port and `http://` or `https://`.
Changing it clears the previous device's sync record; it does not push a
schedule. Use **Sync schedule to controller** in Settings to explicitly
replace the schedule on the selected controller. Subsequent schedule and
device-affecting zone changes still push automatically.

The dashboard's default zone duration applies to saved manual durations for
all zones, capped by each zone's maximum. It does not modify existing
schedules or the device document. Changing the maximum applies it to every
zone and shortens any longer saved manual and scheduled durations; it sends a
new document but does not stop an active run. The default start time applies
only when creating a schedule and is not sent separately to the device.

The HTTP endpoints do not define authentication or transport encryption. Keep
the controller and Lucee API on a trusted network; do not expose them directly
to the public internet.

## Automatic scheduling and planned recovery

The firmware source starts an enabled schedule when its configured local
weekday and minute arrive and the device has a plausible clock time. Steps
run in order in the simulator. A schedule is started at most once per local
date while the device remains running, including after a schedule update. If
another run is active at the scheduled minute, that occurrence is skipped;
the skip is not logged.

The following decisions describe deferred work, not the behavior of the
current firmware:

- Obtain valid network time before automatic runs after startup, synchronize
  daily, and retry failed synchronization.
- Skip nonexistent daylight-saving times and use only the first occurrence of
  a repeated local time.
- After an outage, start only the most recent missed schedule no more than
  four hours late; skip older missed schedules.
- Skip and log a scheduled start when a manual run is active. If an automatic
  run is active instead, queue the scheduled start; skip and log a queued run
  if it reaches the front more than four hours after its scheduled start.
- Retain already queued runs in order after reboot while they remain eligible.
  Add at most the most recent eligible schedule newly missed during the outage.
- Persist an active scheduled run's actual start, ordered steps, and state.
  Following a reboot and time synchronization, resume the remaining portion
  of the current time slot, not the watering missed during the outage. Never
  resume beyond the planned end or after a recorded stop.
- Store a bounded event backlog on the ESP32. If it fills, discard the oldest
  events and report the loss. Lucee will collect and acknowledge events in the
  background, even when the dashboard is closed.

Missed-run replay, durable recovery, and device-event collection are not yet
connected. The device does not remember a scheduled start across a reboot;
rebooting during its start minute can run it again. Relay activation remains
disabled pending hardware verification.

## Local ESP32 mock

For dashboard testing, run `python3 tools/mock_esp32.py` from the project root.
The mock listens only on `127.0.0.1:8767`; set that address in Settings and use
**Sync schedule to controller**. The header identifies it as a MOCK device.
It persists its schedule in `data/mock-esp32-schedule.json`, simulates manual
commands and scheduled runs, and queues scheduled runs behind an active run.
This older mock behavior has not yet been updated to the planned manual-run
skip policy above.
It does not control relays. Restarting clears active runs and the execution
history; it checks only the current minute rather than replaying missed runs.

Switching the dashboard to the mock does not stop or change a real controller.
To return to hardware, restore its address in Settings and explicitly sync the
schedule when ready. Stop a foreground mock with Ctrl+C.

The mock's `/status` adds `"mock": true` for dashboard identification; real
ESP32 firmware does not need to include this field. Enabled schedules are
validated by Lucee to prevent overlaps, including across midnight and the week
boundary. Disabled schedules are checked when enabled.

## ESP32 relay-free test firmware

The PlatformIO project in `firmware/` is an **experimental simulator**, not
the finished controller. It stores accepted schedules, simulates automatic
scheduled runs and manual `/run`, `/stop`, and `/skip` commands, and returns
`"mock": true`. It does not control any relay pins. Do not connect relay
boards for this test. Building the project does not update a device; an
earlier uploaded build may not include automatic scheduling.

Build with `python3 -m platformio run -d firmware`. After uploading, open a
115200-baud serial monitor, for example:

```sh
python3 -m platformio device monitor -d firmware -b 115200
```

If no Wi-Fi credentials are saved, the ESP32 opens a temporary, password-protected
setup network. The serial monitor shows its network name and a newly generated
password; press the board's EN/reset button if necessary to see the startup
messages. Connect a phone to that network and open `http://192.168.4.1/` to
choose a 2.4 GHz network. The portal closes after five minutes. To reopen it,
hold the board's BOOT button for three seconds **while the firmware is running**,
then release it. Do not hold BOOT while resetting, which can enter download mode.
The temporary password is displayed only over serial; don't share serial logs
containing it. Wi-Fi credentials are stored on the device, not in this project.

After connecting, the serial monitor prints the device API address. To test
without changing the dashboard's configured device, run:

```sh
curl http://DEVICE_IP/status
curl -X POST http://DEVICE_IP/stop
```

GPIO 2's onboard LED is steady HIGH while connected, blinks rapidly while
disconnected, and briefly goes LOW for each received schedule update or
run/stop/skip command, including rejected commands. Read-only polling does not
flash it. This assumes the board's GPIO 2 LED is active HIGH. The status
`time` is null until a plausible clock time is available. The HTTP API is
unauthenticated; use a trusted network and never expose it to the internet.
The Wi-Fi setup page can also be reachable from the local network briefly
while the device joins it.
