from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.config import default_app_paths, ensure_app_paths, reject_secret_keys


class ConfigTest(unittest.TestCase):
    def test_default_app_paths_use_macos_locations(self) -> None:
        paths = default_app_paths(Path("/Users/example"))

        self.assertIn("Library/Application Support", str(paths.app_support))
        self.assertIn("Library/Logs", str(paths.logs))

    def test_ensure_app_paths_creates_directories(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            paths = default_app_paths(Path(temp_dir))
            ensure_app_paths(paths)

            self.assertTrue(paths.prefixes.exists())
            self.assertTrue(paths.logs.exists())
            self.assertTrue(paths.cache.exists())

    def test_reject_secret_keys(self) -> None:
        with self.assertRaises(ValueError):
            reject_secret_keys({"steam_token": "nope"})


if __name__ == "__main__":
    unittest.main()
