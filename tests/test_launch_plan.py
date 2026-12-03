from __future__ import annotations

import unittest

from macgamebridge.launch_plan import build_launch_plan, format_launch_plan
from macgamebridge.profiles import GameProfile


class LaunchPlanTest(unittest.TestCase):
    def test_plan_uses_windows_steam_prefix(self) -> None:
        profile = GameProfile(
            id="sample",
            name="Sample Game",
            steam_app_ids={"game": 123},
            native_macos=False,
            listed_windows_requirement="Windows 10",
            preferred_backend="wine",
            graphics=["dxvk"],
            risk_notes=["Known issue."],
        )

        plan = build_launch_plan(profile)
        rendered = format_launch_plan(plan)

        self.assertIn("dedicated Windows Steam prefix", rendered)
        self.assertIn("Do not bypass Steam DRM", rendered)
        self.assertIn("Known issue.", rendered)


if __name__ == "__main__":
    unittest.main()
