from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

import macgamebridge.fixes as fixes_module
from macgamebridge.config import AppPaths
from macgamebridge.fixes import apply_fixes, plan_fixes, undo_fixes
from macgamebridge.paths import profile_dir
from macgamebridge.prefixes import attach_sikarugir_wrapper, create_prefix
from macgamebridge.profiles import load_profile_file

ISAAC_ACF = '"AppState"\n{\n "appid" "250900"\n "installdir" "The Binding of Isaac Rebirth"\n "StateFlags" "4"\n}\n'
MECCHA_ACF = '"AppState"\n{\n "appid" "4704690"\n "installdir" "MECCHA CHAMELEON"\n "StateFlags" "4"\n}\n'
OPTIONS = "Isaac/Documents/My Games/Binding of Isaac Repentance/options.ini"


def isaac():
    return load_profile_file(profile_dir() / "repentance.json")


def meccha():
    return load_profile_file(profile_dir() / "meccha-chameleon.json")


class FixesTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        root = Path(self.temp.name)
        self.paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
        create_prefix(paths=self.paths)
        self.prefix = self.paths.prefixes / "steam-main"
        self.steamapps = self.prefix / "drive_c/Program Files (x86)/Steam/steamapps"
        self.steamapps.mkdir(parents=True)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_options(self, user: str = "Isaac", text: str = "[Options]\nEnableMods=1\nVSync=1\n") -> Path:
        options = self.prefix / "drive_c/users" / OPTIONS.replace("Isaac", user, 1)
        options.parent.mkdir(parents=True, exist_ok=True)
        options.write_text(text, encoding="utf-8")
        return options

    def install_meccha(self) -> Path:
        (self.steamapps / "appmanifest_4704690.acf").write_text(MECCHA_ACF, encoding="utf-8")
        game = self.steamapps / "common/MECCHA CHAMELEON"
        (game / "Chameleon/Binaries/Win64").mkdir(parents=True)
        return game

    # ini-set

    def test_ini_set_apply_and_undo(self) -> None:
        options = self.write_options()
        backup = options.with_name("options.ini.macwin-mods-backup")

        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "isaac-disable-mods: applied")
        self.assertEqual(options.read_text(), "[Options]\nEnableMods=0\nVSync=1\n")
        self.assertTrue(backup.exists())
        self.assertTrue(plan_fixes(isaac(), paths=self.paths)[0].applied)
        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "isaac-disable-mods: already applied")

        self.assertEqual(undo_fixes(isaac(), paths=self.paths), "isaac-disable-mods: undone")
        self.assertIn("EnableMods=1", options.read_text())
        self.assertFalse(backup.exists())

    def test_ini_set_refuses_existing_backup(self) -> None:
        options = self.write_options()
        options.with_name("options.ini.macwin-mods-backup").write_text("older", encoding="utf-8")

        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "isaac-disable-mods: backup already exists")
        self.assertIn("EnableMods=1", options.read_text())

    def test_ini_set_refuses_missing_key(self) -> None:
        self.write_options(text="[Options]\nVSync=1\n")
        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "isaac-disable-mods: EnableMods setting missing")

    def test_missing_settings_file_is_not_created(self) -> None:
        fix = plan_fixes(isaac(), paths=self.paths)[0]

        self.assertFalse(fix.available)
        self.assertIn("Run the game once", fix.reason)
        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "No applicable fixes.")
        self.assertFalse((self.prefix / "drive_c/users").exists())

    def test_several_wine_users_are_not_modified(self) -> None:
        settings = [self.write_options("alice"), self.write_options("bob")]

        self.assertIn("several Wine users", plan_fixes(isaac(), paths=self.paths)[0].reason)
        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "No applicable fixes.")
        self.assertTrue(all("EnableMods=1" in options.read_text() for options in settings))

    def test_symlinked_wine_users_count_as_one(self) -> None:
        options = self.write_options("Sikarugir")
        users = self.prefix / "drive_c/users"
        (users / "crossover").symlink_to(users / "Sikarugir")

        self.assertEqual(apply_fixes(isaac(), paths=self.paths), "isaac-disable-mods: applied")
        self.assertIn("EnableMods=0", options.read_text())

    # copy-files

    def test_copy_files_apply_and_undo_keeps_preexisting_files(self) -> None:
        game = self.install_meccha()
        system32 = self.prefix / "drive_c/windows/system32"
        system32.mkdir(parents=True)
        files = meccha().fixes[0]["files"]
        for name in files:
            (system32 / name).write_text("runtime", encoding="utf-8")
        (game / files[0]).write_text("shipped with the game", encoding="utf-8")

        result = apply_fixes(meccha(), paths=self.paths)
        self.assertEqual(result, f"meccha-app-local-vcrun2022-x64: applied ({len(files) - 1} copied, 1 already present)")
        self.assertTrue(all((game / name).exists() for name in files))

        self.assertIn("undone", undo_fixes(meccha(), paths=self.paths, fix_id="meccha-app-local-vcrun2022-x64"))
        self.assertEqual((game / files[0]).read_text(), "shipped with the game")
        self.assertFalse(any((game / name).exists() for name in files[1:]))
        self.assertFalse((game / ".macwin-vcrun2022-x64.json").exists())

    def test_copy_files_unavailable_when_sources_missing(self) -> None:
        self.install_meccha()
        fix = plan_fixes(meccha(), paths=self.paths)[0]

        self.assertFalse(fix.available)
        self.assertIn("Missing files", fix.reason)

    def test_experimental_fix_needs_explicit_id(self) -> None:
        wrapper = Path(self.temp.name) / "MacWin.app"
        dxmt = wrapper / "Contents/Frameworks/renderer/dxmt/wine/x86_64-windows"
        dxmt.mkdir(parents=True)
        for name in meccha().fixes[1]["files"]:
            (dxmt / name).write_text("dxmt", encoding="utf-8")
        attach_sikarugir_wrapper(paths=self.paths, wrapper_path=wrapper)
        # attach points the prefix at the wrapper's own folder, so install the game there.
        steamapps = wrapper / "Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steamapps"
        (steamapps / "common/MECCHA CHAMELEON/Chameleon/Binaries/Win64").mkdir(parents=True)
        (steamapps / "appmanifest_4704690.acf").write_text(MECCHA_ACF, encoding="utf-8")
        shipping = steamapps / "common/MECCHA CHAMELEON/Chameleon/Binaries/Win64"

        self.assertEqual(apply_fixes(meccha(), paths=self.paths), "No applicable fixes.")
        self.assertFalse((shipping / "d3d11.dll").exists())
        applied = apply_fixes(meccha(), paths=self.paths, fix_id="meccha-app-local-dxmt-renderer")
        self.assertIn("applied (6 copied", applied)
        self.assertIn("undone (6 removed)", undo_fixes(meccha(), paths=self.paths, fix_id="meccha-app-local-dxmt-renderer"))
        self.assertFalse((shipping / "d3d11.dll").exists())

    def test_manifest_from_the_previous_release_still_undoes(self) -> None:
        game = self.install_meccha()
        (game / "msvcp140.dll").write_text("copied by 0.1.0a1", encoding="utf-8")
        (game / ".macwin-vcrun2022-x64.json").write_text(
            json.dumps({"fix_id": "meccha-app-local-vcrun2022-x64", "copied": ["msvcp140.dll"], "skipped_existing": []}),
            encoding="utf-8",
        )

        self.assertTrue(plan_fixes(meccha(), paths=self.paths)[0].applied)
        self.assertIn("undone (1 removed)", undo_fixes(meccha(), paths=self.paths, fix_id="meccha-app-local-vcrun2022-x64"))
        self.assertFalse((game / "msvcp140.dll").exists())

    # general

    def test_unknown_fix_is_rejected(self) -> None:
        with self.assertRaisesRegex(ValueError, "Unknown fix"):
            apply_fixes(isaac(), paths=self.paths, fix_id="typo")

    def test_engine_has_no_game_specific_code(self) -> None:
        source = Path(fixes_module.__file__).read_text(encoding="utf-8").lower()
        for name in ("isaac", "meccha", "repentance", "enablemods"):
            self.assertNotIn(name, source)


if __name__ == "__main__":
    unittest.main()
