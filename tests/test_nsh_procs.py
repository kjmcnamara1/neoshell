"""Tests for helpers/nsh-procs (/proc parsers + one live sample)."""

import importlib.machinery
import importlib.util
import json
import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-procs"

loader = importlib.machinery.SourceFileLoader("nsh_procs", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_procs", loader)
P = importlib.util.module_from_spec(spec)
loader.exec_module(P)


class Parse(unittest.TestCase):
    def test_stat_with_spaces_and_parens_in_comm(self):
        text = "42 (Web (Content) x) S 1 42 42 0 -1 4194560 100 0 0 0 30 12 0 0 20 0 1 0 100 2000000 512 18446744073709551615"
        comm, ticks, rss, kthread = P.parse_stat(text)
        self.assertEqual((comm, ticks, rss, kthread), ("Web (Content) x", 42, 512, False))

    def test_kernel_thread_flag(self):
        text = "2 (kthreadd) S 0 0 0 0 -1 2129984 0 0 0 0 0 0 0 0 20 0 1 0 1 0 0 18446744073709551615"
        self.assertTrue(P.parse_stat(text)[3])

    def test_meminfo(self):
        m = P.meminfo("MemTotal: 1000 kB\nMemAvailable: 250 kB\nSwapTotal: 100 kB\nSwapFree: 40 kB\n")
        self.assertEqual(m, {"total": 1024000, "used": 768000, "swapTotal": 102400, "swapUsed": 61440})

    def test_cpu_jiffies(self):
        self.assertEqual(P.cpu_jiffies("cpu  100 0 50 800 50 0 0 0 0 0\ncpu0 1\n"), (150, 1000))


class Live(unittest.TestCase):
    def test_once(self):
        out = json.loads(
            subprocess.run(
                [str(HELPER), "once", "--limit", "3"], capture_output=True, text=True, check=True
            ).stdout
        )
        self.assertGreater(out["mem"]["total"], 0)
        self.assertTrue(out["procs"])
        self.assertLessEqual(len(out["procs"]), 6)
        self.assertEqual(set(out["procs"][0]), {"pid", "name", "cmd", "cpu", "mem"})


if __name__ == "__main__":
    unittest.main()
