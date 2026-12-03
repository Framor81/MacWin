from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.config import AppPaths
from macgamebridge.logs import LaunchSummary, read_launch_summary, write_launch_summary


class LogsTest(unittest.TestCase):
    def test_write_and_read_launch_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            summary = LaunchSummary(
                profile_id="repentance",
                prefix_id="steam-main",
                runner="Sikarugir",
                app_id=250900,
                command=["open", "MacWin.app"],
                cwd=str(root),
                log_path=str(root / "latest.log"),
                started_at="2026-07-22T17:00:00+00:00",
                process_id=123,
                status="started",
                blockers=[],
            )

            summary_path = write_launch_summary(summary, paths)
            loaded = read_launch_summary("repentance", paths)

        self.assertEqual(summary_path.name, "latest.json")
        self.assertEqual(loaded["status"], "started")


if __name__ == "__main__":
    unittest.main()
