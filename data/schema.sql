PRAGMA foreign_keys = ON;

CREATE TABLE logging (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  log VARCHAR(250) NOT NULL,
  event_time_utc TEXT,
  event_type TEXT NOT NULL DEFAULT 'legacy',
  source TEXT NOT NULL DEFAULT 'server',
  schedule_id INTEGER,
  zone_id INTEGER,
  device_id TEXT,
  event_id TEXT,
  uptime_ms INTEGER,
  details TEXT
);
CREATE UNIQUE INDEX logging_device_event ON logging(device_id, event_id);

CREATE TABLE settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at VARCHAR(250)
);

CREATE TABLE zones (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  relay_channel INTEGER NOT NULL UNIQUE,
  max_minutes INTEGER NOT NULL DEFAULT 40,
  enabled INTEGER NOT NULL DEFAULT 1,
  default_minutes INTEGER NOT NULL DEFAULT 5
);

CREATE TABLE schedules (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  start_time TEXT NOT NULL,
  enabled INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
  updated_at TEXT
);

CREATE TABLE schedule_days (
  schedule_id INTEGER NOT NULL REFERENCES schedules(id) ON DELETE CASCADE,
  dow INTEGER NOT NULL CHECK (dow BETWEEN 0 AND 6),
  PRIMARY KEY (schedule_id, dow)
);

CREATE TABLE schedule_zones (
  schedule_id INTEGER NOT NULL REFERENCES schedules(id) ON DELETE CASCADE,
  zone_id INTEGER NOT NULL REFERENCES zones(id),
  position INTEGER NOT NULL,
  minutes INTEGER NOT NULL CHECK (minutes > 0),
  PRIMARY KEY (schedule_id, zone_id),
  UNIQUE (schedule_id, position)
);

CREATE TABLE runs (
  id INTEGER PRIMARY KEY,
  source TEXT NOT NULL CHECK (source IN ('schedule', 'manual', 'run_all')),
  schedule_id INTEGER REFERENCES schedules(id) ON DELETE SET NULL,
  label TEXT,
  started_at TEXT NOT NULL,
  ended_at TEXT,
  status TEXT NOT NULL DEFAULT 'running' CHECK (status IN ('running', 'completed', 'stopped'))
);

CREATE TABLE run_items (
  id INTEGER PRIMARY KEY,
  run_id INTEGER NOT NULL REFERENCES runs(id) ON DELETE CASCADE,
  zone_id INTEGER NOT NULL REFERENCES zones(id),
  position INTEGER NOT NULL,
  planned_minutes INTEGER NOT NULL,
  started_at TEXT,
  ended_at TEXT,
  status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'running', 'done', 'skipped', 'stopped'))
);

CREATE INDEX idx_run_items_status ON run_items(status);
CREATE INDEX idx_runs_started ON runs(started_at);

INSERT INTO settings (key, value) VALUES
  ('zone_count', '16'),
  ('default_zone_minutes', '5'),
  ('default_zone_minutes_max', '40'),
  ('default_schedule_start', '06:00'),
  ('device_url', ''),
  ('timezone', 'CST6'),
  ('schedule_version', '0');

WITH RECURSIVE n(i) AS (
  SELECT 1
  UNION ALL
  SELECT i + 1 FROM n WHERE i < 16
)
INSERT INTO zones (id, name, relay_channel)
SELECT i, 'Zone ' || i, i FROM n;
