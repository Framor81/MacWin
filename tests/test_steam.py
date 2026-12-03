from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.profiles import GameProfile
from macgamebridge.steam import (
    find_steam_roots,
    format_profile_steam_statuses,
    get_app_status,
    load_prefix_manifests,
)


SAMPLE_ACF = """
"AppState"
{
    "appid"        "250900"
    "name"         "The Binding of Isaac: Rebirth"
    "installdir"   "The Binding of Isaac Rebirth"
    "StateFlags"   "4"
}
"""


class SteamTest(unittest.TestCase):
    def test_find_steam_roots_returns_existing_candidates(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            home = Path(temp_dir)
            expected = home / "Library/Application Support/Steam"
            expected.mkdir(parents=True)

            roots = find_steam_roots(home)

        self.assertEqual(roots, [expected])

    def test_load_prefix_manifests(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            prefix = Path(temp_dir)
            steamapps = prefix / "drive_c/Program Files (x86)/Steam/steamapps"
            steamapps.mkdir(parents=True)
            (steamapps / "appmanifest_250900.acf").write_text(SAMPLE_ACF, encoding="utf-8")

            manifests = load_prefix_manifests(prefix)

        self.assertEqual([manifest.app_id for manifest in manifests], [250900])

    def test_get_app_status_reads_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            prefix = Path(temp_dir)
            steamapps = prefix / "drive_c/Program Files (x86)/Steam/steamapps"
            steamapps.mkdir(parents=True)
            (steamapps / "appmanifest_250900.acf").write_text(SAMPLE_ACF, encoding="utf-8")

            status = get_app_status(prefix, 250900)

        self.assertTrue(status.installed)
        self.assertEqual(status.manifest.name, "The Binding of Isaac: Rebirth")

    def test_format_profile_steam_statuses(self) -> None:
        profile = GameProfile(
            id="repentance",
            name="The Binding of Isaac: Repentance",
            steam_app_ids={"base_game": 250900, "dlc": 1426300},
            native_macos=False,
            listed_windows_requirement="Windows 10",
            preferred_backend="wine",
            graphics=["dxvk"],
            risk_notes=[],
        )

        with tempfile.TemporaryDirectory() as temp_dir:
            prefix = Path(temp_dir)
            steamapps = prefix / "drive_c/Program Files (x86)/Steam/steamapps"
            steamapps.mkdir(parents=True)
            (steamapps / "appmanifest_250900.acf").write_text(SAMPLE_ACF, encoding="utf-8")
            statuses = {
                key: get_app_status(prefix, app_id)
                for key, app_id in profile.steam_app_ids.items()
            }

        from macgamebridge.steam import ProfileSteamStatus

        rendered = format_profile_steam_statuses(
            "steam-main",
            [ProfileSteamStatus(profile=profile, app_statuses=statuses)],
        )

        self.assertIn("base_game (250900): installed", rendered)
        self.assertIn("dlc (1426300): missing", rendered)


if __name__ == "__main__":
    unittest.main()
