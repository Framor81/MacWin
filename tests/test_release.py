from __future__ import annotations

import runpy
import tempfile
import unittest
import zipfile
from pathlib import Path

from macgamebridge.cli import build_parser
from macgamebridge.profiles import load_profiles


CHECK_RELEASE = runpy.run_path(str(Path(__file__).resolve().parents[1] / "scripts/check-release.py"))


class ReleaseTest(unittest.TestCase):
    def test_default_profiles_include_isaac(self) -> None:
        self.assertIn("repentance", {profile.id for profile in load_profiles()})

    def test_cli_accepts_targeted_fix_selection(self) -> None:
        args = build_parser().parse_args(["fixes", "apply", "repentance", "--fix-id", "isaac-disable-mods"])
        self.assertEqual(args.fix_id, "isaac-disable-mods")

    def test_archive_rejects_game_or_prefix_content(self) -> None:
        check_member = CHECK_RELEASE["check_member"]
        for name in ("isaac-ng.exe", "runtime.dll", "MacWin.app/Contents/Info.plist", "drive_c/user.txt", "../outside.py"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                check_member(name, b"fixture")

    def test_archive_requires_bundled_profiles(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            wheel = Path(temp_dir) / "sample.whl"
            with zipfile.ZipFile(wheel, "w") as archive:
                archive.writestr("macgamebridge/__init__.py", "")
            with self.assertRaisesRegex(ValueError, "Missing packaged profiles"):
                CHECK_RELEASE["check_archive"](wheel)


if __name__ == "__main__":
    unittest.main()
