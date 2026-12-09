"""Tests for helpers/nsh-capslock (LED state reader)."""

import importlib.machinery
import importlib.util
import tempfile
import unittest
from pathlib import Path

HELPER = Path(__file__).resolve().parent.parent / "helpers" / "nsh-capslock"
loader = importlib.machinery.SourceFileLoader("nsh_capslock", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_capslock", loader)
assert spec is not None
C = importlib.util.module_from_spec(spec)
loader.exec_module(C)


class State(unittest.TestCase):
    def led(self, root: str | Path, name: str, value: str) -> None:
        d = Path(root) / name
        d.mkdir()
        (d / "brightness").write_text(value + "\n")

    def test_any_led_on(self) -> None:
        with tempfile.TemporaryDirectory() as root:
            self.assertEqual(C.state(root), "0")
            self.led(root, "input4::capslock", "0")
            self.led(root, "input4::numlock", "1")
            self.assertEqual(C.state(root), "0")
            self.led(root, "input26::capslock", "1")
            self.assertEqual(C.state(root), "1")


if __name__ == "__main__":
    unittest.main()
