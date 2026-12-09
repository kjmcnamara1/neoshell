"""Tests for helpers/nsh-procs (/proc parsers + one live sample)."""

import importlib.machinery
import importlib.util
import json
import subprocess
import unittest
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-procs"

loader = importlib.machinery.SourceFileLoader("nsh_procs", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_procs", loader)
assert spec is not None
P = importlib.util.module_from_spec(spec)
loader.exec_module(P)


class Parse(unittest.TestCase):
    def test_stat_with_spaces_and_parens_in_comm(self) -> None:
        text = "42 (Web (Content) x) S 1 42 42 0 -1 4194560 100 0 0 0 30 12 0 0 20 0 1 0 100 2000000 512 18446744073709551615"
        self.assertEqual(P.parse_stat(text), ("Web (Content) x", 1, 0, 42, 512, False))

    def test_kernel_thread_flag(self) -> None:
        text = "2 (kthreadd) S 0 0 0 0 -1 2129984 0 0 0 0 0 0 0 0 20 0 1 0 1 0 0 18446744073709551615"
        self.assertTrue(P.parse_stat(text)[5])

    def test_meminfo(self) -> None:
        m = P.meminfo("MemTotal: 1000 kB\nMemAvailable: 250 kB\nSwapTotal: 100 kB\nSwapFree: 40 kB\n")
        self.assertEqual(m, {"total": 1024000, "used": 768000, "swapTotal": 102400, "swapUsed": 61440})

    def test_cpu_jiffies(self) -> None:
        self.assertEqual(P.cpu_jiffies("cpu  100 0 50 800 50 0 0 0 0 0\ncpu0 1\n"), (150, 1000))


def proc(ppid: int, comm: str, tty: int = 0, scope: str = "") -> dict[str, Any]:
    return {"ppid": ppid, "comm": comm, "tty": tty, "scope": scope}


class Apps(unittest.TestCase):
    def test_scope(self) -> None:
        self.assertEqual(
            P.scope("0::/user.slice/app.slice/app-niri-brave\\x2dorigin-054c.scope\n"),
            "app-niri-brave\\x2dorigin-054c.scope",
        )
        self.assertEqual(P.scope("0::/user.slice/user@1000.service/session.slice/niri.service\n"), "")

    def test_roots(self) -> None:
        info = {
            1: proc(0, "systemd"),
            800: proc(1, "systemd"),
            # launcher wrapper -> browser -> zygote -> renderer; crashpad reparented to the manager
            10: proc(800, "brave-origin", scope="app-niri-brave.scope"),
            11: proc(10, "brave"),
            12: proc(11, "brave"),
            13: proc(12, "brave"),
            14: proc(800, "chrome_crashpad", scope="app-niri-brave.scope"),
            # terminal: its shells belong to it, commands run in them are their own apps
            20: proc(800, "ghostty", scope="app-niri-ghostty.scope"),
            21: proc(20, "fish", tty=34817, scope="app-ghostty-surface.scope"),
            22: proc(21, "nvim", tty=34817, scope="app-ghostty-surface.scope"),
            23: proc(22, "nvim", scope="app-ghostty-surface.scope"),
            24: proc(21, "cargo", tty=34817, scope="app-ghostty-surface.scope"),
            30: proc(800, "pipewire"),
            31: proc(999, "orphan"),  # parent vanished mid-read
        }
        roots = P.app_roots(info)
        self.assertEqual({p: roots[p] for p in (10, 11, 12, 13, 14)}, dict.fromkeys((10, 11, 12, 13, 14), 10))
        self.assertEqual((roots[20], roots[21], roots[22], roots[23], roots[24]), (20, 20, 22, 22, 24))
        self.assertEqual((roots[30], roots[31], roots[800]), (30, 31, 800))


class Live(unittest.TestCase):
    def test_once(self) -> None:
        out = json.loads(
            subprocess.run(
                [str(HELPER), "once", "--limit", "3"], capture_output=True, text=True, check=True
            ).stdout
        )
        self.assertGreater(out["mem"]["total"], 0)
        self.assertTrue(out["procs"])
        self.assertEqual(set(out["procs"][0]), {"pid", "name", "cmd", "cpu", "mem", "app"})
        apps = {a["pid"]: a for a in out["apps"]}
        for p in out["procs"]:
            self.assertIn(p["app"], apps)
        for a in apps.values():
            self.assertEqual(a["count"], sum(p["app"] == a["pid"] for p in out["procs"]))


if __name__ == "__main__":
    unittest.main()
