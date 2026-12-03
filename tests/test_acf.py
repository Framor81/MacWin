from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from macgamebridge.acf import load_app_manifest, parse_acf


SAMPLE_ACF = """
"AppState"
{
    "appid"        "250900"
    "name"         "The Binding of Isaac: Rebirth"
    "installdir"   "The Binding of Isaac Rebirth"
    "StateFlags"   "4"
}
"""


class AcfTest(unittest.TestCase):
    def test_parse_acf_nested_object(self) -> None:
        parsed = parse_acf(SAMPLE_ACF)

        self.assertEqual(parsed["AppState"]["appid"], "250900")

    def test_load_app_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "appmanifest_250900.acf"
            path.write_text(SAMPLE_ACF, encoding="utf-8")

            manifest = load_app_manifest(path)

        self.assertEqual(manifest.app_id, 250900)
        self.assertEqual(manifest.install_dir, "The Binding of Isaac Rebirth")


if __name__ == "__main__":
    unittest.main()
