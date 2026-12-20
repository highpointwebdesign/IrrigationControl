BEGIN IMMEDIATE;

INSERT OR IGNORE INTO settings (key, value) VALUES
  ('default_zone_minutes_max', '40'),
  ('default_schedule_start', '06:00');

CREATE TEMP TABLE migration_maximum (
  value TEXT NOT NULL CHECK (
    length(value) BETWEEN 1 AND 10 AND value NOT GLOB '*[^0-9]*'
    AND CAST(value AS INTEGER) BETWEEN 1 AND 2147483647
  )
);
INSERT INTO migration_maximum SELECT value FROM settings WHERE key = 'default_zone_minutes_max';

UPDATE settings SET value = CAST(value AS INTEGER) + 1,
  updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
WHERE key = 'schedule_version' AND (
  EXISTS (SELECT 1 FROM zones WHERE max_minutes != CAST((SELECT value FROM migration_maximum) AS INTEGER))
  OR EXISTS (SELECT 1 FROM schedule_zones WHERE minutes > CAST((SELECT value FROM migration_maximum) AS INTEGER))
);

UPDATE schedules SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
WHERE id IN (SELECT schedule_id FROM schedule_zones WHERE minutes > CAST((SELECT value FROM migration_maximum) AS INTEGER));
UPDATE schedule_zones SET minutes = CAST((SELECT value FROM migration_maximum) AS INTEGER)
WHERE minutes > CAST((SELECT value FROM migration_maximum) AS INTEGER);
UPDATE zones SET max_minutes = CAST((SELECT value FROM migration_maximum) AS INTEGER),
  default_minutes = MIN(default_minutes, CAST((SELECT value FROM migration_maximum) AS INTEGER));
UPDATE settings SET value = (SELECT value FROM migration_maximum),
  updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
WHERE key = 'default_zone_minutes' AND CAST(value AS INTEGER) > CAST((SELECT value FROM migration_maximum) AS INTEGER);

DROP TABLE migration_maximum;
COMMIT;
