BEGIN;

ALTER TABLE schedules ADD COLUMN updated_at TEXT;
UPDATE schedules SET updated_at = created_at WHERE updated_at IS NULL;

INSERT OR IGNORE INTO settings (key, value) VALUES
  ('device_url', 'http://192.168.87.171'),
  ('timezone', 'CST6'),
  ('schedule_version', '0');

COMMIT;
