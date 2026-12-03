from __future__ import annotations

import unittest

from macgamebridge.tooling import format_tooling_plan, free_tool_requirements


class ToolingTest(unittest.TestCase):
    def test_free_tooling_excludes_paid_tools(self) -> None:
        rendered = format_tooling_plan().lower()

        self.assertNotIn("crossover", rendered)
        self.assertNotIn("parallels", rendered)
        self.assertNotIn("vmware", rendered)
        self.assertIn("does not require a windows vm", rendered)

    def test_standalone_wine_is_optional_with_sikarugir(self) -> None:
        required_ids = {tool.id for tool in free_tool_requirements() if tool.required}

        self.assertNotIn("wine", required_ids)
        self.assertNotIn("sikarugir", required_ids)
        rendered = format_tooling_plan()
        self.assertIn("includes its own Wine engine", rendered)


if __name__ == "__main__":
    unittest.main()
