import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class SchemaTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)

    def run_sql(self, path):
        self.db.executescript((ROOT / path).read_text())

    def test_device_event_migration_preserves_existing_logs_and_deduplicates(self):
        self.db.executescript("""
            CREATE TABLE logging (id INTEGER PRIMARY KEY AUTOINCREMENT, log VARCHAR(250) NOT NULL);
            INSERT INTO logging (log) VALUES ('Existing log entry');
        """)
        self.run_sql("data/migrations/005-device-events.sql")
        self.assertEqual(self.db.execute(
            "SELECT log, event_type, source FROM logging"
        ).fetchone(), ("Existing log entry", "legacy", "server"))
        self.db.execute(
            "INSERT INTO logging (log, device_id, event_id) VALUES (?, ?, ?)",
            ("Started", "device-a", "event-1"),
        )
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(
                "INSERT INTO logging (log, device_id, event_id) VALUES (?, ?, ?)",
                ("Repeated", "device-a", "event-1"),
            )
        self.db.execute(
            "INSERT INTO logging (log, device_id, event_id) VALUES (?, ?, ?)",
            ("Other device", "device-b", "event-1"),
        )

    def test_migrations_preserve_schedule_and_initialize_zone_defaults(self):
        self.db.executescript("""
            PRAGMA foreign_keys = ON;
            CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at TEXT);
            CREATE TABLE zones (id INTEGER PRIMARY KEY, max_minutes INTEGER NOT NULL);
            CREATE TABLE schedules (id INTEGER PRIMARY KEY, name TEXT NOT NULL, start_time TEXT NOT NULL, created_at TEXT NOT NULL);
            CREATE TABLE schedule_zones (
                schedule_id INTEGER NOT NULL REFERENCES schedules(id) ON DELETE CASCADE,
                zone_id INTEGER NOT NULL REFERENCES zones(id),
                position INTEGER NOT NULL,
                minutes INTEGER NOT NULL
            );
            INSERT INTO zones (id, max_minutes) VALUES (1, 60);
        """)
        self.db.execute(
            "INSERT INTO schedules (id, name, start_time, created_at) VALUES (?, ?, ?, ?)",
            (1, "Existing", "06:00", "2026-01-01T00:00:00Z"),
        )
        self.db.execute(
            "INSERT INTO schedule_zones (schedule_id, zone_id, position, minutes) VALUES (?, ?, ?, ?)",
            (1, 1, 1, 10),
        )
        self.db.execute("UPDATE zones SET max_minutes = ? WHERE id = ?", (3, 1))
        self.db.commit()
        self.run_sql("data/migrations/001-device-settings.sql")
        self.run_sql("data/migrations/002-zone-default-minutes.sql")

        schedule = self.db.execute("SELECT name, updated_at FROM schedules WHERE id = ?", (1,)).fetchone()
        step = self.db.execute("SELECT zone_id, minutes FROM schedule_zones WHERE schedule_id = ?", (1,)).fetchone()
        zone = self.db.execute("SELECT default_minutes FROM zones WHERE id = ?", (1,)).fetchone()
        self.assertEqual(schedule, ("Existing", "2026-01-01T00:00:00Z"))
        self.assertEqual(step, (1, 10))
        self.assertEqual(zone, (3,))
        self.assertEqual(self.db.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_fresh_schema_creates_usable_zone_relationships(self):
        self.run_sql("data/schema.sql")
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM zones").fetchone(), (16,))
        self.assertEqual(self.db.execute(
            "SELECT value FROM settings WHERE key = ?", ("zone_count",)
        ).fetchone(), ("16",))
        self.assertEqual(self.db.execute(
            "SELECT value FROM settings WHERE key = ?", ("device_url",)
        ).fetchone(), ("",))
        self.assertEqual(
            self.db.execute("SELECT value FROM settings WHERE key = ?", ("default_zone_minutes",)).fetchone(),
            ("5",),
        )
        self.db.execute("INSERT INTO logging (log) VALUES (?)", ("Fresh log",))
        self.assertEqual(self.db.execute("SELECT id, log FROM logging").fetchone(), (1, "Fresh log"))
        self.db.execute("INSERT INTO schedules (id, name, start_time) VALUES (?, ?, ?)", (1, "Test", "06:00"))
        self.db.execute(
            "INSERT INTO schedule_zones (schedule_id, zone_id, position, minutes) VALUES (?, ?, ?, ?)",
            (1, 1, 1, 5),
        )
        self.db.execute("DELETE FROM schedules WHERE id = ?", (1,))
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM schedule_zones").fetchone()[0], 0)
        self.assertEqual(self.db.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_default_duration_migration_preserves_zone_values_and_existing_setting(self):
        self.run_sql("data/schema.sql")
        self.db.execute("DELETE FROM settings WHERE key = ?", ("default_zone_minutes",))
        self.db.execute("UPDATE zones SET default_minutes = ? WHERE id = ?", (12, 1))
        self.db.commit()
        self.run_sql("data/migrations/003-default-zone-minutes.sql")
        self.assertEqual(self.db.execute(
            "SELECT value FROM settings WHERE key = ?", ("default_zone_minutes",)
        ).fetchone(), ("5",))
        self.assertEqual(self.db.execute(
            "SELECT default_minutes FROM zones WHERE id = ?", (1,)
        ).fetchone(), (12,))
        self.db.execute("UPDATE settings SET value = ? WHERE key = ?", ("9", "default_zone_minutes"))
        self.db.commit()
        self.run_sql("data/migrations/003-default-zone-minutes.sql")
        self.assertEqual(self.db.execute(
            "SELECT value FROM settings WHERE key = ?", ("default_zone_minutes",)
        ).fetchone(), ("9",))

    def test_controller_preferences_migration_applies_maximum_and_clamps_durations(self):
        self.run_sql("data/schema.sql")
        self.db.execute("UPDATE settings SET value = ? WHERE key = ?", ("30", "default_zone_minutes_max"))
        self.db.execute("UPDATE settings SET value = ? WHERE key = ?", ("35", "default_zone_minutes"))
        self.db.execute("UPDATE zones SET max_minutes = ?, default_minutes = ? WHERE id = ?", (60, 35, 1))
        self.db.execute("INSERT INTO schedules (id, name, start_time) VALUES (?, ?, ?)", (1, "Existing", "06:00"))
        self.db.execute("INSERT INTO schedule_zones (schedule_id, zone_id, position, minutes) VALUES (?, ?, ?, ?)", (1, 1, 1, 45))
        self.db.commit()
        self.run_sql("data/migrations/004-controller-preferences.sql")
        self.assertEqual(self.db.execute("SELECT max_minutes, default_minutes FROM zones WHERE id = 1").fetchone(), (30, 30))
        self.assertEqual(self.db.execute("SELECT minutes FROM schedule_zones WHERE schedule_id = 1").fetchone(), (30,))
        self.assertEqual(self.db.execute("SELECT value FROM settings WHERE key = 'default_zone_minutes'").fetchone(), ("30",))
        self.assertEqual(self.db.execute("SELECT value FROM settings WHERE key = 'schedule_version'").fetchone(), ("1",))
        self.assertEqual(self.db.execute("SELECT value FROM settings WHERE key = 'default_schedule_start'").fetchone(), ("06:00",))
        self.run_sql("data/migrations/004-controller-preferences.sql")
        self.assertEqual(self.db.execute("SELECT value FROM settings WHERE key = 'schedule_version'").fetchone(), ("1",))

    def test_controller_preferences_migration_rejects_invalid_maximum(self):
        self.run_sql("data/schema.sql")
        self.db.execute("UPDATE settings SET value = ? WHERE key = ?", ("not-a-number", "default_zone_minutes_max"))
        self.db.commit()
        with self.assertRaises(sqlite3.IntegrityError):
            self.run_sql("data/migrations/004-controller-preferences.sql")
        self.db.rollback()
        self.assertEqual(self.db.execute("SELECT max_minutes FROM zones WHERE id = 1").fetchone(), (40,))


if __name__ == "__main__":
    unittest.main()
