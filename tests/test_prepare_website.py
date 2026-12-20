import gzip
import tempfile
import unittest
from pathlib import Path

from tools.prepare_website import ASSETS, prepare_website


class PrepareWebsiteTests(unittest.TestCase):
    def test_compresses_all_assets_and_removes_old_staged_copies(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "site"
            destination = root / "data"
            for name in ASSETS:
                path = source / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes((name * 30).encode())
                old = destination / name
                old.parent.mkdir(parents=True, exist_ok=True)
                old.write_bytes(b"old content")

            prepare_website(source, destination)

            for name in ASSETS:
                with self.subTest(asset=name):
                    self.assertFalse((destination / name).exists())
                    self.assertEqual(
                        gzip.decompress((destination / (name + ".gz")).read_bytes()),
                        (source / name).read_bytes(),
                    )


if __name__ == "__main__":
    unittest.main()
