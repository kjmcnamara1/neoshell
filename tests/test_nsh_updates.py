"""Tests for helpers/nsh-updates parsers."""

import importlib.machinery
import importlib.util
import json
import unittest
from pathlib import Path

HELPER = Path(__file__).resolve().parent.parent / "helpers" / "nsh-updates"
loader = importlib.machinery.SourceFileLoader("nsh_updates", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_updates", loader)
assert spec is not None
U = importlib.util.module_from_spec(spec)
loader.exec_module(U)


class Parse(unittest.TestCase):
    def test_arrow(self) -> None:
        text = "linux 6.1-1 -> 6.2-1\nbad line\nyay 12.0-1 -> 12.1-1 [ignored]\n"
        self.assertEqual(
            U.parse_arrow(text),
            [
                {"name": "linux", "from": "6.1-1", "to": "6.2-1"},
                {"name": "yay", "from": "12.0-1", "to": "12.1-1"},
            ],
        )

    def test_mise_skips_missing_and_current(self) -> None:
        text = json.dumps(
            {
                "node": {"current": "22.0.0", "latest": "23.0.0"},
                "ruff": {"current": None, "latest": "0.1"},
                "uv": {"current": "1.0", "latest": "1.0"},
            }
        )
        self.assertEqual(U.parse_mise(text), [{"name": "node", "from": "22.0.0", "to": "23.0.0"}])

    def test_usage(self) -> None:
        self.assertEqual(U.main([]), 2)


if __name__ == "__main__":
    unittest.main()
