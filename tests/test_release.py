from __future__ import annotations

import io
import runpy
import tempfile
import unittest
import zipfile
from contextlib import redirect_stderr
from pathlib import Path

from macwin.cli import build_parser
from macwin.profiles import load_profiles


CHECK_RELEASE = runpy.run_path(str(Path(__file__).resolve().parents[1] / "scripts/check-release.py"))


class ReleaseTest(unittest.TestCase):
    def test_default_profiles_include_isaac(self) -> None:
        self.assertIn("repentance", {profile.id for profile in load_profiles()})

    def test_cli_accepts_targeted_fix_selection(self) -> None:
        args = build_parser().parse_args(["fixes", "apply", "repentance", "--fix-id", "isaac-disable-mods"])
        self.assertEqual(args.fix_id, "isaac-disable-mods")

    def test_every_command_has_a_handler(self) -> None:
        commands = [
            ["setup"], ["list"], ["doctor"], ["profile", "repentance"], ["steam", "apps"],
            ["launch", "run", "repentance"], ["launch", "dry-run", "repentance"],
            ["launch", "summary", "repentance"], ["launch", "stop"], ["diagnose", "repentance"],
            ["fixes", "plan", "repentance"], ["fixes", "undo", "repentance"],
            ["prefix", "attach-sikarugir"], ["prefix", "status"], ["prefix", "list"], ["prefix", "create"],
        ]
        for argv in commands:
            with self.subTest(argv=argv):
                self.assertTrue(callable(build_parser().parse_args(argv).handler))

    def test_removed_developer_commands_are_gone(self) -> None:
        for name in ("tooling", "checkpoints", "state", "steam-paths", "plan"):
            with self.subTest(name=name), self.assertRaises(SystemExit), redirect_stderr(io.StringIO()):
                build_parser().parse_args([name])

    def test_archive_rejects_game_or_prefix_content(self) -> None:
        check_member = CHECK_RELEASE["check_member"]
        for name in ("isaac-ng.exe", "runtime.dll", "MacWin.app/Contents/Info.plist", "drive_c/user.txt", "../outside.py"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                check_member(name, b"fixture")

    def test_archive_requires_bundled_profiles(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            wheel = Path(temp_dir) / "sample.whl"
            with zipfile.ZipFile(wheel, "w") as archive:
                archive.writestr("macwin/__init__.py", "")
            with self.assertRaisesRegex(ValueError, "Missing packaged profiles"):
                CHECK_RELEASE["check_archive"](wheel)


if __name__ == "__main__":
    unittest.main()
