from __future__ import annotations

import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from macwin.paths import PROFILE_DIR_ENV
from macwin.profiles import find_profile, load_profile_file, load_profiles


VALID_PROFILE = {
    "id": "sample",
    "name": "Sample Game",
    "steam_app_ids": {"game": 123},
    "platform_status": {
        "native_macos": False,
        "listed_windows_requirement": "Windows 10",
    },
    "compatibility": {
        "preferred_backend": "wine",
        "graphics": ["dxvk"],
    },
    "risk_notes": ["Needs testing."],
}


class ProfilesTest(unittest.TestCase):
    def test_load_profile_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "sample.json"
            path.write_text(json.dumps(VALID_PROFILE), encoding="utf-8")

            profile = load_profile_file(path)

        self.assertEqual(profile.id, "sample")
        self.assertEqual(profile.steam_app_ids, {"game": 123})
        self.assertEqual(profile.graphics, ["dxvk"])

    def test_load_profiles_from_env_directory(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "sample.json"
            path.write_text(json.dumps(VALID_PROFILE), encoding="utf-8")

            with patch.dict("os.environ", {PROFILE_DIR_ENV: temp_dir}):
                profiles = load_profiles()

        self.assertEqual([profile.id for profile in profiles], ["sample"])

    def test_legacy_profile_dir_variable_still_works(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            (Path(temp_dir) / "sample.json").write_text(json.dumps(VALID_PROFILE), encoding="utf-8")
            with patch.dict("os.environ", {"MACGAMEBRIDGE_PROFILE_DIR": temp_dir}, clear=False):
                os.environ.pop(PROFILE_DIR_ENV, None)
                profiles = load_profiles()
        self.assertEqual([profile.id for profile in profiles], ["sample"])

    def test_find_profile_reports_valid_options(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "sample.json"
            path.write_text(json.dumps(VALID_PROFILE), encoding="utf-8")

            with patch.dict("os.environ", {PROFILE_DIR_ENV: temp_dir}):
                with self.assertRaises(SystemExit) as error:
                    find_profile("missing")

        self.assertIn("sample", str(error.exception))

    def test_invalid_profile_requires_app_ids(self) -> None:
        invalid = dict(VALID_PROFILE)
        invalid["steam_app_ids"] = {}

        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "sample.json"
            path.write_text(json.dumps(invalid), encoding="utf-8")

            with self.assertRaises(ValueError):
                load_profile_file(path)

    def assert_invalid_fix(self, fix: dict, message: str) -> None:
        invalid = dict(VALID_PROFILE, fixes=[fix])
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "sample.json"
            path.write_text(json.dumps(invalid), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, message):
                load_profile_file(path)

    def test_fix_type_must_be_known(self) -> None:
        self.assert_invalid_fix({"id": "x", "title": "X", "type": "run-script"}, "unknown type 'run-script'")

    def test_fix_needs_its_type_fields(self) -> None:
        self.assert_invalid_fix({"id": "x", "title": "X", "type": "ini-set", "file": "{game}/a.ini"}, "needs 'key'")

    def test_fix_placeholders_must_be_known(self) -> None:
        fix = {"id": "x", "title": "X", "type": "ini-set", "file": "{home}/a.ini", "key": "k", "value": "v"}
        self.assert_invalid_fix(fix, "unknown placeholder {home}")

    def test_shipped_profiles_are_valid(self) -> None:
        profiles = load_profiles()
        self.assertEqual({profile.id for profile in profiles}, {"repentance", "meccha-chameleon"})
        self.assertTrue(all(profile.status and profile.status.get("rating") for profile in profiles))


if __name__ == "__main__":
    unittest.main()
