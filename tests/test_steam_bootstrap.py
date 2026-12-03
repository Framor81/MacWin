from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.config import AppPaths
from macgamebridge.prefixes import create_prefix
from macgamebridge.runners import Runner
from macgamebridge.steam_bootstrap import build_steam_bootstrap_plan, format_steam_bootstrap_plan


class SteamBootstrapTest(unittest.TestCase):
    def test_plan_reports_missing_prefix_and_runner(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")

            plan = build_steam_bootstrap_plan(paths=paths, runners=[])
            rendered = format_steam_bootstrap_plan(plan)

        self.assertFalse(plan.ready_for_manual_install)
        self.assertIn("Prefix 'steam-main' does not exist", rendered)
        self.assertIn("No free runner detected", rendered)
        self.assertIn("does not download, install, launch, or store Steam credentials", rendered)

    def test_plan_is_ready_when_prefix_and_runner_exist(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)

            plan = build_steam_bootstrap_plan(
                paths=paths,
                runners=[
                    Runner(
                        id="wine",
                        name="Wine",
                        path=Path("/usr/local/bin/wine"),
                        free=True,
                        preference=20,
                        user_facing=False,
                        warnings=["Gatekeeper warning"],
                    )
                ],
            )

        self.assertTrue(plan.ready_for_manual_install)
        self.assertEqual(plan.blockers, [])
        self.assertEqual(plan.preferred_runner.name, "Wine")
        self.assertIn("Gatekeeper warning", plan.warnings)

    def test_sikarugir_plan_mentions_template_and_engine(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)

            plan = build_steam_bootstrap_plan(
                paths=paths,
                runners=[
                    Runner(
                        id="sikarugir",
                        name="Sikarugir",
                        path=Path("/Applications/Sikarugir Creator.app"),
                        free=True,
                        preference=10,
                        user_facing=True,
                        warnings=[],
                    )
                ],
            )
            rendered = format_steam_bootstrap_plan(plan)

        self.assertIn("Download Template", rendered)
        self.assertIn("No engine selected", rendered)
        self.assertIn("Click Create", rendered)

    def test_plan_blocks_when_windows_steam_already_exists(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            steam_exe = paths.prefixes / "steam-main/drive_c/Program Files (x86)/Steam/steam.exe"
            steam_exe.parent.mkdir(parents=True)
            steam_exe.write_text("", encoding="utf-8")

            plan = build_steam_bootstrap_plan(
                paths=paths,
                runners=[
                    Runner(
                        id="wine",
                        name="Wine",
                        path=Path("/usr/local/bin/wine"),
                        free=True,
                        preference=20,
                        user_facing=False,
                        warnings=[],
                    )
                ],
            )

        self.assertFalse(plan.ready_for_manual_install)
        self.assertIn("Windows Steam is already detected inside this prefix.", plan.blockers)


if __name__ == "__main__":
    unittest.main()
