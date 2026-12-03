from __future__ import annotations

import json
import unittest

from macgamebridge.doctor import Diagnostic, diagnostics_to_json, format_diagnostics


class DoctorTest(unittest.TestCase):
    def test_diagnostics_to_json(self) -> None:
        rendered = diagnostics_to_json([Diagnostic("Wine", "ok", "found")])
        parsed = json.loads(rendered)

        self.assertEqual(parsed["diagnostics"][0]["name"], "Wine")
        self.assertEqual(parsed["diagnostics"][0]["status"], "ok")

    def test_format_diagnostics(self) -> None:
        rendered = format_diagnostics([Diagnostic("Wine", "ok", "found")])

        self.assertIn("System doctor", rendered)
        self.assertIn("Wine: ok (found)", rendered)


if __name__ == "__main__":
    unittest.main()
