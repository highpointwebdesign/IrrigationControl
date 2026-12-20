import sqlite3
import tempfile
import unittest
from pathlib import Path

from tools.import_configuration import read_configuration


ROOT = Path(__file__).resolve().parents[1]


class ConfigurationImportTests(unittest.TestCase):
    def test_import_preserves_zone_settings_and_schedule_order(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "irrigation.db"
            with sqlite3.connect(path) as db:
                db.executescript((ROOT / "data/schema.sql").read_text())
                db.execute("UPDATE zones SET name = ?, enabled = 0 WHERE id = 2", ("Side",))
                db.execute("INSERT INTO schedules (id, name, start_time, enabled) VALUES (4, 'Test', '18:30', 1)")
                db.execute("INSERT INTO schedule_days VALUES (4, 3)")
                db.execute("INSERT INTO schedule_days VALUES (4, 1)")
                db.execute("INSERT INTO schedule_zones VALUES (4, 2, 1, 12)")
                db.execute("INSERT INTO schedule_zones VALUES (4, 1, 2, 8)")
            config = read_configuration(path)

        self.assertEqual(config["zones"][1]["name"], "Side")
        self.assertFalse(config["zones"][1]["enabled"])
        self.assertEqual(config["schedules"][0]["days"], [1, 3])
        self.assertEqual(config["schedules"][0]["steps"], [
            {"zone": 2, "minutes": 12}, {"zone": 1, "minutes": 8},
        ])
        self.assertEqual(config["default_minutes"], 5)


if __name__ == "__main__":
    unittest.main()
