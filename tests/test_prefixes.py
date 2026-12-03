from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.config import AppPaths
from macgamebridge.prefixes import (
    attach_sikarugir_wrapper,
    create_prefix,
    format_prefix_list,
    get_prefix_status,
    list_prefix_records,
    metadata_path,
    validate_prefix_id,
)


class PrefixesTest(unittest.TestCase):
    def test_missing_prefix_status(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")

            status = get_prefix_status(paths=paths)

        self.assertFalse(status.exists)
        self.assertFalse(status.ready)

    def test_ready_prefix_status(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            steam_exe = paths.prefixes / "steam-main/drive_c/Program Files (x86)/Steam/steam.exe"
            steam_exe.parent.mkdir(parents=True)
            steam_exe.write_text("", encoding="utf-8")

            status = get_prefix_status(paths=paths)

        self.assertTrue(status.exists)
        self.assertTrue(status.ready)
        self.assertEqual(status.steam_exe, steam_exe)

    def test_create_prefix_writes_metadata(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")

            record = create_prefix(paths=paths, runner_id="wine")
            records = list_prefix_records(paths)
            metadata_exists = metadata_path(record.path).exists()

        self.assertEqual(record.id, "steam-main")
        self.assertEqual(record.runner_id, "wine")
        self.assertEqual([item.id for item in records], ["steam-main"])
        self.assertTrue(metadata_exists)

    def test_format_prefix_list(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)

            rendered = format_prefix_list(list_prefix_records(paths))

        self.assertIn("Recorded prefixes", rendered)
        self.assertIn("steam-main", rendered)
        self.assertIn("Windows Steam: missing", rendered)

    def test_validate_prefix_id_rejects_unsafe_names(self) -> None:
        for prefix_id in ["Steam Main", "../steam", "steam_main", "-steam"]:
            with self.subTest(prefix_id=prefix_id):
                with self.assertRaises(ValueError):
                    validate_prefix_id(prefix_id)

    def test_attach_sikarugir_wrapper_updates_metadata(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            paths = AppPaths(root, root / "config.json", root / "prefixes", root / "logs", root / "cache")
            create_prefix(paths=paths)
            wrapper = root / "MacWin.app"
            wrapper_prefix = wrapper / "Contents/SharedSupport/prefix"
            wrapper_prefix.mkdir(parents=True)

            record = attach_sikarugir_wrapper(paths=paths, wrapper_path=wrapper)
            status = get_prefix_status(paths=paths)

        self.assertEqual(record.runner_id, "sikarugir")
        self.assertEqual(record.wrapper_path, wrapper)
        self.assertEqual(status.path, wrapper_prefix)


if __name__ == "__main__":
    unittest.main()
