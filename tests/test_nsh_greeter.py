"""Tests for helpers/nsh-greeter (greeter sync)."""

import importlib.machinery
import importlib.util
import json
import os
import subprocess
import tempfile
import tomllib
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-greeter"

loader = importlib.machinery.SourceFileLoader("nsh_greeter", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_greeter", loader)
assert spec is not None
G = importlib.util.module_from_spec(spec)
loader.exec_module(G)


class TomlDump(unittest.TestCase):
    def test_roundtrip(self) -> None:
        tables = {
            "": {"mode": "dark", "n": 3, "f": 0.5, "b": True},
            "keys.normal": {"down": ["j", "Down"], "Ctrl+x": ['a "q"']},
        }
        back = tomllib.loads(G.toml_dump(tables))
        self.assertEqual(back["mode"], "dark")
        self.assertEqual(back["n"], 3)
        self.assertEqual(back["b"], True)
        self.assertEqual(back["keys"]["normal"]["down"], ["j", "Down"])
        self.assertEqual(back["keys"]["normal"]["Ctrl+x"], ['a "q"'])


class Sync(unittest.TestCase):
    def run_sync(self, home: Path, *extra: str) -> subprocess.CompletedProcess[str]:
        env = dict(
            os.environ,
            HOME=str(home),
            USER="tester",
            NEOSHELL_CONFIG_DIR=str(home / "cfg"),
            NEOSHELL_STATE_DIR=str(home / "state"),
            NEOSHELL_CACHE_DIR=str(home / "cache"),
            NEOSHELL_OUTPUTS_TARGET=str(home / "outputs.kdl"),
        )
        env.pop("NEOSHELL_GREETER_DIR", None)
        return subprocess.run(
            [str(HELPER), "sync", *extra], capture_output=True, text=True, env=env, check=False
        )

    def test_sync_writes_readable_tree(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            (home / "cfg").mkdir()
            (home / "cfg" / "config.toml").write_text('[keys.normal]\nclose = ["Escape"]\n')
            (home / "state").mkdir()
            wp = home / "wall.PNG"
            wp.write_bytes(b"\x89PNG fake")
            (home / "state" / "state.json").write_text(json.dumps({"wallpaper": {"DP-1": str(wp)}}))
            (home / ".face").write_bytes(b"face")
            (home / "outputs.kdl").write_text('output "DP-1" { scale 1.5; }\n')
            umbriel = home / ".config" / "umbriel" / "neoshell"
            umbriel.mkdir(parents=True)
            (umbriel / "outputs.toml").write_text('[output."DP-1"]\n  scale = 1.5\n')
            out = home / "sync"
            r = self.run_sync(home, "--dir", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("write " + str(out / "config.toml"), r.stdout)
            cfg = tomllib.loads((out / "config.toml").read_text())
            self.assertEqual(cfg["theme"]["name"], "synced")
            self.assertEqual(cfg["wallpaper"]["default"], str(out / "wallpaper.png"))
            self.assertEqual(cfg["keys"]["normal"]["close"], ["Escape"])
            self.assertNotIn("syncDir", cfg["greeter"])
            theme = tomllib.loads((out / "themes" / "synced" / "theme.toml").read_text())
            self.assertIn("accent", theme)
            self.assertIn("alpha", theme["glass"])
            self.assertEqual((out / "faces" / "tester").read_bytes(), b"face")
            self.assertEqual((out / "wallpaper.png").read_bytes(), b"\x89PNG fake")
            self.assertIn("scale 1.5", (out / "outputs.kdl").read_text())
            self.assertIn("scale = 1.5", (out / "outputs.toml").read_text())
            self.assertEqual((out / "config.toml").stat().st_mode & 0o777, 0o644)
            # the greeter's own config resolves with no warnings
            env = dict(os.environ, NEOSHELL_CONFIG_DIR=str(out))
            res = json.loads(
                subprocess.run(
                    [str(REPO / "helpers" / "nsh-config")],
                    capture_output=True,
                    text=True,
                    env=env,
                    check=True,
                ).stdout
            )
            self.assertTrue(res["ok"])
            self.assertEqual(res["warnings"], [])
            self.assertEqual(res["theme"]["dir"], str(out / "themes" / "synced"))

    def test_dry_run_writes_nothing(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            out = home / "sync"
            r = self.run_sync(home, "--dir", str(out), "--dry-run")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("would write", r.stdout)
            self.assertFalse(out.exists())

    def test_unwritable_dir_fails(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            out = home / "ro"
            out.mkdir()
            out.chmod(0o555)
            try:
                r = self.run_sync(home, "--dir", str(out))
            finally:
                out.chmod(0o755)
            self.assertEqual(r.returncode, 1)
            self.assertIn("not writable", r.stderr)


if __name__ == "__main__":
    unittest.main()
