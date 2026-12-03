from __future__ import annotations

import unittest
from pathlib import Path

from macgamebridge.runners import Runner, discover_runners, select_preferred_runner


class RunnersTest(unittest.TestCase):
    def test_discovery_returns_runner_objects(self) -> None:
        runners = discover_runners()

        for runner in runners:
            self.assertTrue(runner.free)
            self.assertTrue(runner.id)
            self.assertTrue(runner.name)

    def test_sikarugir_is_preferred_over_wine(self) -> None:
        selection = select_preferred_runner(
            [
                Runner(
                    id="wine",
                    name="Wine",
                    path=Path("/usr/local/bin/wine"),
                    free=True,
                    preference=20,
                    user_facing=False,
                    warnings=["warning"],
                ),
                Runner(
                    id="sikarugir",
                    name="Sikarugir",
                    path=Path("/Applications/Sikarugir Creator.app"),
                    free=True,
                    preference=10,
                    user_facing=True,
                    warnings=[],
                ),
            ]
        )

        self.assertEqual(selection.preferred.id, "sikarugir")

    def test_wine_fallback_has_warning(self) -> None:
        selection = select_preferred_runner(
            [
                Runner(
                    id="wine",
                    name="Wine",
                    path=Path("/usr/local/bin/wine"),
                    free=True,
                    preference=20,
                    user_facing=False,
                    warnings=["Gatekeeper warning"],
                )
            ]
        )

        self.assertEqual(selection.preferred.id, "wine")
        self.assertIn("Gatekeeper", selection.preferred.warnings[0])


if __name__ == "__main__":
    unittest.main()
