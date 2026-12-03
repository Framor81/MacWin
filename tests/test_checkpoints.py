from __future__ import annotations

import unittest

from macgamebridge.checkpoints import format_checkpoints, project_checkpoints


class CheckpointsTest(unittest.TestCase):
    def test_checkpoints_include_dry_run_and_prefix_create(self) -> None:
        checkpoint_ids = [checkpoint.id for checkpoint in project_checkpoints()]
        rendered = format_checkpoints()

        self.assertIn("cp06", checkpoint_ids)
        self.assertIn("cp07", checkpoint_ids)
        self.assertIn("launch dry-run repentance", rendered)
        self.assertIn("prefix create steam-main", rendered)


if __name__ == "__main__":
    unittest.main()
