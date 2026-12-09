"""Tests for helpers/nsh-logind (gdbus monitor line parser + fake watch)."""

import importlib.machinery
import importlib.util
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-logind"

loader = importlib.machinery.SourceFileLoader("nsh_logind", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_logind", loader)
assert spec is not None
L = importlib.util.module_from_spec(spec)
loader.exec_module(L)

S = "/org/freedesktop/login1/session/_310"


class Parse(unittest.TestCase):
    def test_prepare_for_sleep(self) -> None:
        self.assertEqual(
            L.parse("/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (true,)", S),
            "sleep",
        )
        self.assertEqual(
            L.parse("/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (false,)\n", S),
            "wake",
        )

    def test_session_lock_only_ours(self) -> None:
        self.assertEqual(L.parse(S + ": org.freedesktop.login1.Session.Lock ()", S), "lock")
        self.assertEqual(L.parse(S + ": org.freedesktop.login1.Session.Unlock ()", S), "unlock")
        self.assertIsNone(
            L.parse("/org/freedesktop/login1/session/c2: org.freedesktop.login1.Session.Lock ()", S)
        )

    def test_ignores_noise(self) -> None:
        for line in [
            "Monitoring signals from all objects owned by org.freedesktop.login1",
            "The name org.freedesktop.login1 is owned by :1.6",
            "/org/freedesktop/login1: org.freedesktop.login1.Manager.SessionNew ('12', objectpath '/x')",
            S
            + ": org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Session', {}, @as [])",
            "",
            "garbage",
        ]:
            self.assertIsNone(L.parse(line, S), line)

    def test_session_unknown(self) -> None:
        self.assertIsNone(L.parse(S + ": org.freedesktop.login1.Session.Lock ()", ""))


class FakeWatch(unittest.TestCase):
    def test_reads_fake_file(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            fake = Path(d) / "events"
            fake.write_text(
                "/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (true,)\n"
                + "/fake/session: org.freedesktop.login1.Session.Lock ()\n"
                + "/other: org.freedesktop.login1.Session.Unlock ()\n"
                + "/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (false,)\n"
            )
            env = dict(os.environ, NEOSHELL_LOGIND_FAKE=str(fake))
            p = subprocess.Popen([str(HELPER), "watch"], stdout=subprocess.PIPE, text=True, env=env)
            assert p.stdout is not None
            got = [p.stdout.readline().strip() for _ in range(3)]
            p.kill()
            p.wait()
            p.stdout.close()
            self.assertEqual(got, ["sleep", "lock", "wake"])

    def test_fake_inhibit_ends_with_stdin(self) -> None:
        env = dict(os.environ, NEOSHELL_LOGIND_FAKE="/dev/null")
        p = subprocess.Popen(
            [str(HELPER), "inhibit"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env
        )
        assert p.stdout is not None and p.stdin is not None
        self.assertEqual(p.stdout.readline().strip(), "inhibit fake")
        self.assertIsNone(p.poll())
        p.stdin.close()
        self.assertEqual(p.wait(timeout=5), 0)
        p.stdout.close()

    def test_exits_with_parent(self) -> None:
        # A short-lived parent starts `watch` on a FIFO nobody writes to (it blocks
        # opening it) and exits; PR_SET_PDEATHSIG must end the helper too.
        with tempfile.TemporaryDirectory() as d:
            fifo = Path(d) / "events"
            os.mkfifo(fifo)
            env = dict(os.environ, NEOSHELL_LOGIND_FAKE=str(fifo))
            parent = (
                "import subprocess, sys\n"
                "import time\n"
                "p = subprocess.Popen([sys.argv[1], 'watch'], stdin=subprocess.DEVNULL,\n"
                "                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n"
                "print(p.pid, flush=True)\n"
                "time.sleep(0.5)  # let it set PR_SET_PDEATHSIG (a startup race otherwise)\n"
            )
            out = subprocess.run(
                [sys.executable, "-c", parent, str(HELPER)],
                env=env,
                capture_output=True,
                text=True,
                check=True,
                timeout=10,
            )
            pid = int(out.stdout.strip())
            for _ in range(50):
                if (
                    not Path(f"/proc/{pid}").exists()
                    or Path(f"/proc/{pid}/stat").read_text().split()[2] == "Z"
                ):
                    break
                time.sleep(0.1)
            else:
                os.kill(pid, 9)
                self.fail("helper outlived its parent")

    def test_usage(self) -> None:
        r = subprocess.run([str(HELPER)], capture_output=True, text=True, check=False)
        self.assertEqual(r.returncode, 2)


if __name__ == "__main__":
    unittest.main()
