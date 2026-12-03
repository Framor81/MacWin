from __future__ import annotations

import io
import plistlib
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from macwin import setup
from macwin.config import default_app_paths
from macwin.prefixes import attach_sikarugir_wrapper
from macwin.steam_session import steam_running


def make_sikarugir_files(root: Path) -> None:
    for version in ("1.0.9", "1.0.11"):
        contents = root / f"Template/Template-{version}.app/Contents"
        (contents / "SharedSupport").mkdir(parents=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "template", "Program Name and Path": "/nothing.exe"}))
    (root / "Engines").mkdir()
    with tarfile.open(root / "Engines/WS12WineSikarugir10.0_6.tar.xz", "w:xz") as archive:
        data = b"#!/bin/sh\n"
        info = tarfile.TarInfo("wswine.bundle/bin/wine")
        info.size = len(data)
        archive.addfile(info, io.BytesIO(data))


class SetupTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.files = self.root / "Sikarugir"
        make_sikarugir_files(self.files)
        self.app = self.root / "Apps/Test.app"
        self.app.parent.mkdir()

    def tearDown(self) -> None:
        self.temp.cleanup()

    def test_newest_compares_versions_as_numbers(self) -> None:
        template, engine = setup.find_sikarugir_files(self.files)
        self.assertEqual(template.name, "Template-1.0.11.app")
        self.assertEqual(engine.name, "WS12WineSikarugir10.0_6.tar.xz")

    def test_missing_files_point_to_creator(self) -> None:
        with self.assertRaisesRegex(setup.SetupError, "Sikarugir Creator"):
            setup.find_sikarugir_files(self.root / "empty")

    def test_creates_wrapper_once(self) -> None:
        template, engine = setup.find_sikarugir_files(self.files)
        self.assertIn("created", setup.create_wrapper(template, engine, self.app, "My Steam"))
        self.assertTrue((self.app / "Contents/SharedSupport/wine/bin/wine").exists())
        settings = setup.read_plist(self.app)
        self.assertEqual(settings["CFBundleName"], "My Steam")
        self.assertTrue(setup.made_by_setup(self.app))
        self.assertFalse(self.app.with_name("Test.app.macwin-partial").exists())
        self.assertEqual(setup.create_wrapper(template, engine, self.app, "My Steam"), "already created")

    def test_refuses_an_app_it_did_not_make(self) -> None:
        template, engine = setup.find_sikarugir_files(self.files)
        (self.app / "Contents").mkdir(parents=True)
        (self.app / "Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "com.someone.app"}))
        with self.assertRaisesRegex(setup.SetupError, "wasn't made by"):
            setup.create_wrapper(template, engine, self.app, "Test")

    def test_refuses_prefix_attached_to_another_wrapper(self) -> None:
        paths = default_app_paths(self.root / "home")
        other = self.root / "Other.app"
        other.mkdir()
        attach_sikarugir_wrapper("steam-main", other, paths)
        with self.assertRaisesRegex(setup.SetupError, "already uses"):
            setup.run_setup("Test", "steam-main", paths, self.files, self.app.parent)
        steam = other / "Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steam.exe"
        steam.parent.mkdir(parents=True)
        steam.write_bytes(b"MZ")
        with self.assertRaisesRegex(setup.SetupError, "Already set up"):
            setup.run_setup("Test", "steam-main", paths, self.files, self.app.parent)

    def test_built_prefix_is_skipped(self) -> None:
        prefix = self.app / "Contents/SharedSupport/prefix"
        (prefix / "drive_c/windows").mkdir(parents=True)
        (prefix / "system.reg").write_text("x")
        (prefix / "user.reg").write_text("x")
        with mock.patch.object(setup.subprocess, "Popen") as popen:
            self.assertEqual(setup.build_prefix(self.app, self.root / "log"), "already built")
        popen.assert_not_called()

    def test_installer_validation(self) -> None:
        installer = self.root / "SteamSetup.exe"
        installer.write_bytes(b"MZ" + b"\0" * 2_000_000)
        self.assertTrue(setup.valid_installer(installer))
        installer.write_bytes(b"<html>" + b"\0" * 2_000_000)
        self.assertFalse(setup.valid_installer(installer))
        installer.write_bytes(b"MZ")
        self.assertFalse(setup.valid_installer(installer))

    def test_saved_installer_skips_download(self) -> None:
        installer = self.root / "SteamSetup.exe"
        installer.write_bytes(b"MZ" + b"\0" * 2_000_000)
        with mock.patch.object(setup.urllib.request, "urlopen") as urlopen:
            self.assertEqual(setup.get_steam_installer(installer), "using the saved copy")
        urlopen.assert_not_called()

    def test_bad_download_is_not_kept(self) -> None:
        installer = self.root / "installers/SteamSetup.exe"
        with mock.patch.object(setup.urllib.request, "urlopen", return_value=io.BytesIO(b"<html>error</html>")):
            with self.assertRaisesRegex(setup.SetupError, "isn't a Windows installer"):
                setup.get_steam_installer(installer)
        self.assertFalse(installer.exists())

    def test_installed_steam_is_skipped_and_set_as_program(self) -> None:
        template, engine = setup.find_sikarugir_files(self.files)
        setup.create_wrapper(template, engine, self.app, "Test")
        steam = self.app / "Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steam.exe"
        steam.parent.mkdir(parents=True)
        steam.write_bytes(b"MZ")
        with mock.patch.object(setup.subprocess, "run") as run:
            self.assertEqual(setup.install_steam(self.app, self.root / "SteamSetup.exe", self.root / "log"), "already installed")
        run.assert_not_called()
        self.assertEqual(setup.read_plist(self.app)["Program Name and Path"], setup.STEAM_PROGRAM)


class SteamRunningTests(unittest.TestCase):
    prefix = Path("/Apps/Mine.app/Contents/SharedSupport/prefix")
    mine = "/Apps/Mine.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/"
    other = "/Apps/Other.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/"

    def ps(self, lines: str, lsof: str = ""):
        def fake_run(argv, **kwargs):
            return mock.Mock(stdout=lines if argv[0] == "ps" else lsof)
        return mock.patch("macwin.steam_session.subprocess.run", side_effect=fake_run)

    def test_matches_own_unix_path(self) -> None:
        with self.ps(f"  101 {self.mine}steam.exe -silent\n"):
            self.assertTrue(steam_running(self.prefix))

    def test_ignores_another_wrappers_steam(self) -> None:
        with self.ps(f"  101 {self.other}steam.exe -silent\n  102 C:\\Program Files (x86)\\Steam\\steam.exe\n",
                     lsof=f"n{self.other}steamclient.dll\n"):
            self.assertFalse(steam_running(self.prefix))

    def test_windows_path_steam_matched_by_open_files(self) -> None:
        with self.ps("  102 C:\\Program Files (x86)\\Steam\\steam.exe\n", lsof=f"n{self.mine}steamclient.dll\n"):
            self.assertTrue(steam_running(self.prefix))


if __name__ == "__main__":
    unittest.main()
