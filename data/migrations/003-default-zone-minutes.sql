INSERT OR IGNORE INTO settings (key, value, updated_at)
VALUES ('default_zone_minutes', '5', strftime('%Y-%m-%dT%H:%M:%SZ', 'now'));
