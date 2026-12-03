from __future__ import annotations

import plistlib
import tempfile
import unittest
from pathlib import Path

from macgamebridge.commands import build_dry_run, launch_profile
from macgamebridge.prefixes import attach_sikarugir_wrapper, create_prefix
from macgamebridge.config import AppPaths
from macgamebridge.profiles import GameProfile
from macgamebridge.runners import Runner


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
        preferred_backend="wine",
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
        graphics=["dxmt", "dxvk", "d3dmetal"],
        risk_notes=[],
        launch={
            "default_executable": "Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe",
            "renderer": "d3dmetal",
            "arguments": ["-d3d11"],
            "env": {"DXVK_HUD": "1"},
        },
    )


class CommandsTest(unittest.TestCase):
    def test_dry_run_reports_blockers_for_missing_prefix(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(
                app_support=root,
                config_file=root / "config.json",
                prefixes=root / "prefixes",
                logs=root / "logs",
                cache=root / "cache",
            )

            result = build_dry_run(sample_profile(), paths=paths, runners=[])

        self.assertFalse(result.ready)
        self.assertIn("Prefix 'steam-main' does not exist.", result.blockers)

    def test_dry_run_builds_command_for_ready_prefix(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(
                app_support=root,
                config_file=root / "config.json",
                prefixes=root / "prefixes",
                logs=root / "logs",
                cache=root / "cache",
            )
            prefix = paths.prefixes / "steam-main"
            steam_dir = prefix / "drive_c/Program Files (x86)/Steam"
            steamapps = steam_dir / "steamapps"
            steamapps.mkdir(parents=True)
            steam_exe = steam_dir / "steam.exe"
            steam_exe.write_text("", encoding="utf-8")
            (steamapps / "appmanifest_250900.acf").write_text(SAMPLE_ACF, encoding="utf-8")

            result = build_dry_run(
                sample_profile(),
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

        self.assertTrue(result.ready)
        self.assertIsNotNone(result.command)
        self.assertIn("-applaunch", result.command.argv)
        self.assertEqual(result.command.env["WINEPREFIX"], str(prefix))
        self.assertEqual(result.runner_name, "Wine")
        self.assertIn("Gatekeeper warning", result.warnings)

    def test_launch_profile_writes_blocked_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(
                app_support=root,
                config_file=root / "config.json",
                prefixes=root / "prefixes",
                logs=root / "logs",
                cache=root / "cache",
            )

            result = launch_profile(sample_profile(), paths=paths, runners=[])

        self.assertEqual(result.summary.status, "blocked")
        self.assertIn("Prefix 'steam-main' does not exist.", result.summary.blockers)
        self.assertEqual(result.summary_path.name, "latest.json")

    def test_dry_run_uses_sikarugir_bundled_wine_for_wrapper(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(
                app_support=root,
                config_file=root / "config.json",
                prefixes=root / "prefixes",
                logs=root / "logs",
                cache=root / "cache",
            )
            create_prefix(paths=paths)
            wrapper = root / "MacWin.app"
            prefix = wrapper / "Contents/SharedSupport/prefix"
            steam_dir = prefix / "drive_c/Program Files (x86)/Steam"
            steamapps = steam_dir / "steamapps"
            steamapps.mkdir(parents=True)
            (wrapper / "Contents/SharedSupport/wine/bin").mkdir(parents=True)
            (wrapper / "Contents/Frameworks").mkdir(parents=True)
            steam_exe = steam_dir / "steam.exe"
            steam_exe.write_text("", encoding="utf-8")
            (steamapps / "appmanifest_250900.acf").write_text(SAMPLE_ACF, encoding="utf-8")
            attach_sikarugir_wrapper(paths=paths, wrapper_path=wrapper)

            result = build_dry_run(
                sample_profile(),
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

        self.assertTrue(result.ready)
        self.assertIn("SharedSupport/wine/bin/wine", result.command.argv[0])
        self.assertIn("DYLD_FALLBACK_LIBRARY_PATH", result.command.env)

    def test_dry_run_uses_profile_default_executable(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(
                app_support=root,
                config_file=root / "config.json",
                prefixes=root / "prefixes",
                logs=root / "logs",
                cache=root / "cache",
            )
            create_prefix(paths=paths)
            wrapper = root / "MacWin.app"
            prefix = wrapper / "Contents/SharedSupport/prefix"
            steam_dir = prefix / "drive_c/Program Files (x86)/Steam"
            steamapps = steam_dir / "steamapps"
            game_dir = steamapps / "common/MECCHA CHAMELEON"
            binary = game_dir / "Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe"
            renderer = wrapper / "Contents/Frameworks/renderer/d3dmetal/wine"
            renderer_external = wrapper / "Contents/Frameworks/renderer/d3dmetal/external"
            binary.parent.mkdir(parents=True)
            (wrapper / "Contents/SharedSupport/wine/bin").mkdir(parents=True)
            renderer.mkdir(parents=True)
            renderer_external.mkdir(parents=True)
            steam_exe = steam_dir / "steam.exe"
            steam_exe.parent.mkdir(parents=True, exist_ok=True)
            steam_exe.write_text("", encoding="utf-8")
            binary.write_text("", encoding="utf-8")
            (steamapps / "appmanifest_4704690.acf").write_text(MECCHA_ACF, encoding="utf-8")
            (wrapper / "Contents/Info.plist").write_bytes(
                plistlib.dumps({"WINEESYNC": 1, "WINEMSYNC": 1, "DXVK": 0})
            )
            attach_sikarugir_wrapper(paths=paths, wrapper_path=wrapper)

            result = build_dry_run(
                meccha_profile(),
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

        self.assertTrue(result.ready)
        self.assertNotIn("-applaunch", result.command.argv)
        self.assertEqual(result.command.argv[1], str(binary))
        self.assertEqual(result.command.argv[2], "-d3d11")
        self.assertEqual(result.command.env["SteamAppId"], "4704690")
        self.assertEqual(result.command.env["SteamGameId"], "4704690")
        self.assertEqual(result.command.env["WINEDLLPATH_PREPEND"], str(renderer))
        self.assertEqual(result.command.env["CX_D3DMETALPATH"], str(renderer_external))
        self.assertEqual(
            result.command.env["CX_APPLEGPTK_LIBD3DSHARED_PATH"],
            str(renderer_external / "libd3dshared.dylib"),
        )
        self.assertNotIn("WINEDLLPATH", result.command.env)
        self.assertNotIn("WINEDLLOVERRIDES", result.command.env)
        self.assertEqual(result.command.env["WINEMSYNC"], "1")
        self.assertEqual(result.command.env["DXVK_HUD"], "1")
        self.assertEqual(result.command.env["WINEESYNC"], "1")
        self.assertNotIn("DXVK", result.command.env)
        self.assertIn(str(renderer_external), result.command.env["DYLD_FALLBACK_LIBRARY_PATH"])
        self.assertEqual(result.command.cwd, binary.parent)


if __name__ == "__main__":
    unittest.main()
