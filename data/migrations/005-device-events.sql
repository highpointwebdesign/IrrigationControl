BEGIN IMMEDIATE;

ALTER TABLE logging ADD COLUMN event_time_utc TEXT;
ALTER TABLE logging ADD COLUMN event_type TEXT NOT NULL DEFAULT 'legacy';
ALTER TABLE logging ADD COLUMN source TEXT NOT NULL DEFAULT 'server';
ALTER TABLE logging ADD COLUMN schedule_id INTEGER;
ALTER TABLE logging ADD COLUMN zone_id INTEGER;
ALTER TABLE logging ADD COLUMN device_id TEXT;
ALTER TABLE logging ADD COLUMN event_id TEXT;
ALTER TABLE logging ADD COLUMN uptime_ms INTEGER;
ALTER TABLE logging ADD COLUMN details TEXT;

CREATE UNIQUE INDEX logging_device_event ON logging(device_id, event_id);

COMMIT;
