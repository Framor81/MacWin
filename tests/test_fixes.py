from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.config import AppPaths
from macgamebridge.fixes import MECCHA_DXMT_DLLS, VCRUN2022_X64_DLLS, apply_fixes, isaac_options_path, plan_fixes, undo_fixes
from macgamebridge.prefixes import attach_sikarugir_wrapper, create_prefix
from macgamebridge.profiles import GameProfile


SAMPLE_ACF = """
"AppState"
{
    "appid"        "250900"
    "name"         "The Binding of Isaac: Rebirth"
    "installdir"   "The Binding of Isaac Rebirth"
    "StateFlags"   "4"
}
"""

MECCHA_ACF = """
"AppState"
{
    "appid"        "4704690"
    "name"         "MECCHA CHAMELEON"
    "installdir"   "MECCHA CHAMELEON"
    "StateFlags"   "4"
}
"""


def sample_profile() -> GameProfile:
    return GameProfile(
        id="repentance",
        name="The Binding of Isaac: Repentance",
        steam_app_ids={"base_game": 250900, "dlc": 1426300},
        native_macos=False,
        listed_windows_requirement="Windows 10",
        preferred_backend="sikarugir",
        graphics=["dxvk"],
        risk_notes=[],
    )


def meccha_profile() -> GameProfile:
    return GameProfile(
        id="meccha-chameleon",
        name="MECCHA CHAMELEON",
        steam_app_ids={"game": 4704690},
        native_macos=False,
        listed_windows_requirement="Windows 10 64-bit",
        preferred_backend="sikarugir",
        graphics=["dxvk", "d3dmetal"],
        risk_notes=[],
    )


class FixesTest(unittest.TestCase):
    def test_apply_and_undo_isaac_disable_mods_fix(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            steamapps = paths.prefixes / "steam-main/drive_c/Program Files (x86)/Steam/steamapps"
            install_dir = steamapps / "common/The Binding of Isaac Rebirth"
            options_dir = paths.prefixes / "steam-main/drive_c/users/Another Player/Documents/My Games/Binding of Isaac Repentance"
            install_dir.mkdir(parents=True)
            options_dir.mkdir(parents=True)
            (steamapps / "appmanifest_250900.acf").write_text(SAMPLE_ACF, encoding="utf-8")
            options = options_dir / "options.ini"
            backup = options_dir / "options.ini.macwin-mods-backup"
            options.write_text("[Options]\nEnableMods=1\nControllerHotplug=1\n", encoding="utf-8")

            planned = plan_fixes(sample_profile(), paths=paths)
            applied = apply_fixes(sample_profile(), paths=paths)
            disabled_text = options.read_text(encoding="utf-8")
            backup_exists = backup.exists()
            undone = undo_fixes(sample_profile(), paths=paths)
            restored_text = options.read_text(encoding="utf-8")

        self.assertEqual(planned[0].id, "isaac-disable-mods")
        self.assertIn("applied", applied)
        self.assertIn("EnableMods=0", disabled_text)
        self.assertTrue(backup_exists)
        self.assertIn("undone", undone)
        self.assertIn("EnableMods=1", restored_text)

    def test_apply_and_undo_meccha_vcrun_fix(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            prefix = paths.prefixes / "steam-main"
            steamapps = prefix / "drive_c/Program Files (x86)/Steam/steamapps"
            install_dir = steamapps / "common/MECCHA CHAMELEON"
            system32 = prefix / "drive_c/windows/system32"
            install_dir.mkdir(parents=True)
            system32.mkdir(parents=True)
            (steamapps / "appmanifest_4704690.acf").write_text(MECCHA_ACF, encoding="utf-8")
            for dll in VCRUN2022_X64_DLLS:
                (system32 / dll).write_text("runtime", encoding="utf-8")

            planned = plan_fixes(meccha_profile(), paths=paths)
            applied = apply_fixes(meccha_profile(), paths=paths)
            dlls_present = [(install_dir / dll).exists() for dll in VCRUN2022_X64_DLLS]
            manifest_exists = (install_dir / ".macwin-vcrun2022-x64.json").exists()
            undone = undo_fixes(meccha_profile(), paths=paths)
            dlls_removed = [not (install_dir / dll).exists() for dll in VCRUN2022_X64_DLLS]

        self.assertEqual(planned[0].id, "meccha-app-local-vcrun2022-x64")
        self.assertIn("applied", applied)
        self.assertTrue(all(dlls_present))
        self.assertTrue(manifest_exists)
        self.assertIn("undone", undone)
        self.assertTrue(all(dlls_removed))

    def test_apply_and_undo_meccha_dxmt_renderer_fix(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            wrapper = root / "MacWin.app"
            prefix = wrapper / "Contents/SharedSupport/prefix"
            steamapps = prefix / "drive_c/Program Files (x86)/Steam/steamapps"
            shipping_dir = steamapps / "common/MECCHA CHAMELEON/Chameleon/Binaries/Win64"
            renderer = wrapper / "Contents/Frameworks/renderer/dxmt/wine/x86_64-windows"
            shipping_dir.mkdir(parents=True)
            renderer.mkdir(parents=True)
            (steamapps / "appmanifest_4704690.acf").write_text(MECCHA_ACF, encoding="utf-8")
            for dll in MECCHA_DXMT_DLLS:
                (renderer / dll).write_text("renderer", encoding="utf-8")
            attach_sikarugir_wrapper(paths=paths, wrapper_path=wrapper)

            planned = plan_fixes(meccha_profile(), paths=paths)
            default_result = apply_fixes(meccha_profile(), paths=paths)
            self.assertFalse((shipping_dir / "d3d11.dll").exists())
            self.assertEqual(default_result, "No applicable fixes.")
            applied = apply_fixes(meccha_profile(), paths=paths, fix_id="meccha-app-local-dxmt-renderer")
            dlls_present = [(shipping_dir / dll).exists() for dll in MECCHA_DXMT_DLLS]
            manifest_exists = (shipping_dir / ".macwin-dxmt-renderer.json").exists()
            undone = undo_fixes(meccha_profile(), paths=paths)
            dlls_removed = [not (shipping_dir / dll).exists() for dll in MECCHA_DXMT_DLLS]

        self.assertEqual(planned[1].id, "meccha-app-local-dxmt-renderer")
        self.assertIn("meccha-app-local-dxmt-renderer: applied", applied)
        self.assertTrue(all(dlls_present))
        self.assertTrue(manifest_exists)
        self.assertIn("meccha-app-local-dxmt-renderer: undone", undone)
        self.assertTrue(all(dlls_removed))

    def test_ambiguous_wine_users_are_not_modified(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            users = paths.prefixes / "steam-main/drive_c/users"
            settings = []
            for username in ("alice", "bob"):
                options = users / username / "Documents/My Games/Binding of Isaac Repentance/options.ini"
                options.parent.mkdir(parents=True)
                options.write_text("[Options]\nEnableMods=1\n", encoding="utf-8")
                settings.append(options)

            self.assertIsNone(isaac_options_path("steam-main", paths))
            self.assertEqual(apply_fixes(sample_profile(), paths=paths), "No applicable fixes.")
            self.assertTrue(all("EnableMods=1" in options.read_text() for options in settings))

    def test_missing_options_does_not_create_a_settings_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            self.assertEqual(apply_fixes(sample_profile(), paths=paths), "No applicable fixes.")
            self.assertFalse((paths.prefixes / "steam-main/drive_c").exists())

    def test_unknown_fix_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            with self.assertRaisesRegex(ValueError, "Unknown fix"):
                apply_fixes(sample_profile(), paths=paths, fix_id="typo")


if __name__ == "__main__":
    unittest.main()
