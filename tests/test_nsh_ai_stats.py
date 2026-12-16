"""Tests for helpers/nsh-ai-stats (incremental Claude Code and agy usage totals)."""

import json
import os
import sqlite3
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any, override

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-ai-stats"

PRICES = {
    "models": {
        "m-priced": {
            "input": 1,
            "output": 10,
            "cache_read": 0.1,
            "cache_write_5m": 2,
            "cache_write_1h": 4,
            "fast": 2,
        }
    }
}


def line(
    mid: str,
    model: str = "m-priced",
    rid: str = "r",
    inp: int = 0,
    out: int = 0,
    cr: int = 0,
    cw: int = 0,
    ts: str = "2026-12-04T12:00:00Z",
    session: str | None = None,
    **usage: Any,
) -> str:
    u = {
        "input_tokens": inp,
        "output_tokens": out,
        "cache_read_input_tokens": cr,
        "cache_creation_input_tokens": cw,
        **usage,
    }
    d: dict[str, Any] = {
        "type": "assistant",
        "timestamp": ts,
        "requestId": rid,
        "message": {"id": mid, "model": model, "usage": u},
    }
    if session is not None:
        d["sessionId"] = session
    return json.dumps(d) + "\n"


def pb_varint(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out)


def pb(*fields: tuple[int, int | bytes]) -> bytes:
    """(field, int | bytes) pairs -> a protobuf message."""
    out = b""
    for f, v in fields:
        if isinstance(v, int):
            out += pb_varint(f << 3) + pb_varint(v)
        else:
            out += pb_varint(f << 3 | 2) + pb_varint(len(v)) + v
    return out


def agy_db(path: Path, steps: list[tuple[int, int, int, int, int, int]], names: dict[int, str]) -> None:
    """An agy conversation: steps [(epoch, model enum, input, output, cache_write,
    cache_read)], names {enum: model name}."""
    con = sqlite3.connect(path)
    con.execute("CREATE TABLE steps (idx integer primary key, metadata blob)")
    con.execute("CREATE TABLE gen_metadata (idx integer primary key, data blob)")
    for i, (ts, enum, inp, out, cw, cr) in enumerate(steps):
        usage = pb((1, enum), (2, inp), (3, out), (4, cw), (5, cr))
        con.execute("INSERT INTO steps VALUES (?, ?)", (i, pb((1, pb((1, ts), (2, 5))), (9, usage))))
    con.execute("INSERT INTO steps VALUES (?, ?)", (len(steps), pb((1, pb((1, 1))))))  # no usage
    for i, (enum, name) in enumerate(names.items()):
        gen = pb((1, pb((4, pb((1, enum))), (19, name.encode()))))
        con.execute("INSERT INTO gen_metadata VALUES (?, ?)", (i, gen))
    con.commit()
    con.close()


class NshAiStatsTest(unittest.TestCase):
    tmp: tempfile.TemporaryDirectory[str]
    claude: Path
    proj: Path
    cache: Path
    prices: Path
    file: Path
    agy: Path
    oc: Path
    caveman: Path

    @override
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.claude = root / "claude"
        self.proj = self.claude / "projects" / "-home-x"
        self.proj.mkdir(parents=True)
        self.cache = root / "cache"
        self.prices = root / "prices.json"
        self.prices.write_text(json.dumps(PRICES))
        self.file = self.proj / "s.jsonl"
        self.agy = root / "agy"
        self.oc = root / "opencode"
        self.caveman = root / "caveman.db"

    @override
    def tearDown(self) -> None:
        self.tmp.cleanup()

    def run_helper(self, today: str = "2026-12-04") -> dict[str, Any]:
        env = {
            **os.environ,
            "CLAUDE_CONFIG_DIR": str(self.claude),
            "NSH_AGY_DIR": str(self.agy),
            "OPENCODE_DATA_DIR": str(self.oc),
            "NEOSHELL_CACHE_DIR": str(self.cache),
            "NSH_CAVEMAN_DB": str(self.caveman),
            "NSH_AI_PRICES": str(self.prices),
            "NSH_AI_TODAY": today,
            "TZ": "UTC",
        }
        p = subprocess.run([str(HELPER)], env=env, capture_output=True, text=True, check=True)
        lines = p.stdout.splitlines()
        self.assertEqual(len(lines), 1, p.stdout)
        out = json.loads(lines[0])
        self.assertTrue(out["ok"], out)
        return out

    def append(self, text: str, path: Path | None = None) -> None:
        with open(path or self.file, "a") as fh:
            fh.write(text)

    def test_empty_projects(self) -> None:
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["total"], 0)
        self.assertEqual(len(out["daily30"]), 30)
        self.assertEqual(out["daily30"][-1]["date"], "2026-12-04")

    def test_incremental_append_reads_only_new_bytes(self) -> None:
        self.append(line("a", inp=100, out=10))
        first = self.run_helper()
        self.assertEqual(first["today"]["tokens"]["input"], 100)
        size = self.file.stat().st_size
        self.assertEqual(first["readBytes"], size)
        again = self.run_helper()
        self.assertEqual(again["readBytes"], 0)
        self.assertEqual(again["today"]["tokens"]["input"], 100)
        extra = line("b", inp=5, out=1)
        self.append(extra)
        third = self.run_helper()
        self.assertEqual(third["readBytes"], len(extra))
        self.assertEqual(third["today"]["tokens"]["input"], 105)
        self.assertEqual(third["today"]["messages"], 2)

    def test_partial_last_line_waits(self) -> None:
        full = line("a", inp=7)
        self.append(full[:20])
        out = self.run_helper()
        self.assertEqual(out["today"]["messages"], 0)
        self.assertEqual(out["readBytes"], 0)
        self.append(full[20:])
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 7)
        self.assertEqual(out["today"]["messages"], 1)

    def test_dedupe_streamed_and_resumed(self) -> None:
        self.append(line("a", inp=10, out=1) * 3)  # streamed reply: 3 lines, one message
        self.append(line("a", rid="other", inp=1))  # same id, other request: counted
        self.append(line("a", inp=10, out=1), self.proj / "resumed.jsonl")  # copied history
        out = self.run_helper()
        self.assertEqual(out["today"]["messages"], 2)
        self.assertEqual(out["today"]["tokens"]["input"], 11)

    def test_synthetic_skipped(self) -> None:
        self.append(line("s", model="<synthetic>", inp=1000))
        self.append(line("a", inp=1))
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 1)
        self.assertEqual([m["model"] for m in out["byModel30"]], ["m-priced"])

    def test_truncation_rereads_from_start(self) -> None:
        self.append(line("a", inp=1) + line("b", inp=2) + line("c", inp=4))
        self.run_helper()
        self.file.write_text(line("d", inp=8))  # shorter than the stored offset
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 15)

    def test_replaced_file_rereads_and_dedupes(self) -> None:
        self.append(line("a", inp=1))
        self.run_helper()
        tmp = self.proj / "new.tmp"
        tmp.write_text(line("a", inp=1) + line("b", inp=2) + line("c", inp=4))
        os.replace(tmp, self.file)  # new inode, larger than the offset
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 7)

    def test_unknown_model_counts_tokens_without_cost(self) -> None:
        self.append(line("a", model="m-mystery", inp=50, out=5))
        self.append(line("b", inp=1_000_000))
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 1_000_050)
        self.assertEqual(out["today"]["cost"], 1.0)
        self.assertEqual(out["unpriced"], ["m-mystery"])
        costs = {m["model"]: m["cost"] for m in out["byModel30"]}
        self.assertEqual(costs, {"m-priced": 1.0, "m-mystery": None})

    def test_cost_cache_write_ttl_and_fast(self) -> None:
        self.append(
            line(
                "a",
                out=1_000_000,
                cr=1_000_000,
                cw=3_000_000,
                cache_creation={
                    "ephemeral_5m_input_tokens": 1_000_000,
                    "ephemeral_1h_input_tokens": 2_000_000,
                },
                speed="fast",
            )
        )
        out = self.run_helper()
        # (10 output + 0.1 read + 2 * 2 (5m) + 2 * 4 (1h)) * 2 fast
        self.assertAlmostEqual(out["today"]["cost"], (10 + 0.1 + 2 + 8) * 2)

    def test_windows_and_local_days(self) -> None:
        self.append(line("old", inp=1, ts="2026-11-01T12:00:00Z"))
        self.append(line("w", inp=10, ts="2026-11-30T12:00:00Z"))
        self.append(line("t", inp=100, ts="2026-12-04T23:30:00Z"))
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 100)
        self.assertEqual(out["d7"]["tokens"]["input"], 110)
        self.assertEqual(out["d30"]["tokens"]["input"], 110)
        # TZ shifts the day of a late-UTC line
        env = {
            **os.environ,
            "CLAUDE_CONFIG_DIR": str(self.claude),
            "NEOSHELL_CACHE_DIR": str(self.cache) + "-ny",
            "NSH_AI_PRICES": str(self.prices),
            "NSH_AI_TODAY": "2026-12-04",
            "TZ": "America/New_York",
        }
        p = subprocess.run([str(HELPER)], env=env, capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(p.stdout)["today"]["tokens"]["input"], 100)
        env["TZ"] = "Asia/Tokyo"
        env["NEOSHELL_CACHE_DIR"] = str(self.cache) + "-tk"
        p = subprocess.run([str(HELPER)], env=env, capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(p.stdout)["today"]["tokens"]["input"], 0)

    def test_price_change_rebuilds(self) -> None:
        self.append(line("a", inp=1_000_000))
        self.assertEqual(self.run_helper()["today"]["cost"], 1.0)
        PRICES2 = json.loads(json.dumps(PRICES))
        PRICES2["models"]["m-priced"]["input"] = 3
        self.prices.write_text(json.dumps(PRICES2))
        out = self.run_helper()
        self.assertEqual(out["today"]["cost"], 3.0)
        self.assertEqual(out["today"]["messages"], 1)

    def test_corrupt_cache_recovers(self) -> None:
        self.append(line("a", inp=3))
        self.cache.mkdir()
        (self.cache / "ai-stats.json").write_text("{nope")
        self.assertEqual(self.run_helper()["today"]["tokens"]["input"], 3)

    def test_subagent_files_included(self) -> None:
        sub = self.proj / "sess" / "subagents"
        sub.mkdir(parents=True)
        self.append(line("x", inp=9), sub / "agent-1.jsonl")
        self.assertEqual(self.run_helper()["today"]["tokens"]["input"], 9)

    def test_daily30_by_model(self) -> None:
        self.append(line("a", model="m-priced", inp=1_000_000, out=100_000))
        self.append(line("b", model="m-mystery", inp=500, out=50))
        out = self.run_helper()
        self.assertEqual(out["daily30"][0]["byModel"], {})
        self.assertEqual(
            out["daily30"][-1]["byModel"],
            {
                "m-priced": {"tokens": 1_100_000, "cost": 2.0},
                "m-mystery": {"tokens": 550, "cost": None},
            },
        )

    def make_caveman(self, rows: list[tuple[str, str, str, int, int, int, int]]) -> None:
        """Caveman request log rows: (ts, session_id, route_to, prompt total, cache read,
        cache write, output)."""
        con = sqlite3.connect(self.caveman)
        con.execute(
            """CREATE TABLE requests (ts TEXT, session_id TEXT, route_to TEXT,
               input_tokens INTEGER, cached_input_tokens INTEGER,
               cache_creation_input_tokens INTEGER, output_tokens INTEGER, endpoint TEXT)"""
        )
        con.executemany(
            "INSERT INTO requests VALUES (?, ?, ?, ?, ?, ?, ?, '/v1/messages')", rows
        )
        con.commit()
        con.close()

    def test_caveman_auto_resolves_same_session(self) -> None:
        self.append(line("a", model="caveman-auto", inp=2, cr=1_000_000, session="s1"))
        self.make_caveman([("2026-12-04 12:00:01.000", "claude:s1", "m-priced", 1000002, 1000000, 0, 0)])
        out = self.run_helper()
        self.assertEqual(out["today"]["cost"], 0.1)
        self.assertEqual([m["model"] for m in out["byModel30"]], ["m-priced"])
        self.assertEqual(out["unpriced"], [])

    def test_caveman_auto_resolves_globally_without_session(self) -> None:
        self.append(line("a", model="caveman-auto", inp=2, cr=1_000_000))
        self.make_caveman([("2026-12-04 12:00:01.000", "", "m-priced", 1000002, 1000000, 0, 0)])
        out = self.run_helper()
        self.assertEqual(out["today"]["cost"], 0.1)
        self.assertEqual([m["model"] for m in out["byModel30"]], ["m-priced"])

    def test_caveman_auto_session_beats_nearer_other_session(self) -> None:
        self.append(line("a", model="caveman-auto", inp=2, cr=1_000_000, session="s1"))
        self.make_caveman(
            [
                ("2026-12-04 12:00:01.000", "claude:other", "m-priced", 1000002, 1000000, 0, 0),
                ("2026-12-04 12:01:40.000", "claude:s1", "m-mystery", 1000002, 1000000, 0, 0),
            ]
        )
        out = self.run_helper()
        self.assertEqual(out["today"]["cost"], 0.0)
        self.assertEqual(out["today"]["tokens"]["cache_read"], 1_000_000)
        self.assertEqual([m["model"] for m in out["byModel30"]], ["m-mystery"])
        self.assertEqual(out["unpriced"], ["m-mystery"])

    def test_caveman_auto_unresolved_without_db(self) -> None:
        self.append(line("a", model="caveman-auto", inp=2, cr=1_000_000, session="s1"))
        out = self.run_helper()
        self.assertEqual(out["today"]["cost"], 0.0)
        self.assertEqual([m["model"] for m in out["byModel30"]], ["caveman-auto"])
        self.assertIsNone(out["byModel30"][0]["cost"])
        self.assertEqual(out["unpriced"], ["caveman-auto"])

    def test_caveman_auto_far_future_row_not_used(self) -> None:
        self.append(line("a", model="caveman-auto", inp=2, cr=1_000_000, session="s1"))
        self.make_caveman([("2026-12-05 12:00:00.000", "claude:s1", "m-priced", 1000002, 1000000, 0, 0)])
        out = self.run_helper()
        self.assertEqual(out["unpriced"], ["caveman-auto"])

    def test_explicit_model_not_rewritten_by_caveman(self) -> None:
        self.append(line("a", inp=2, cr=1_000_000))
        self.make_caveman([("2026-12-04 12:00:01.000", "", "m-mystery", 1000002, 1000000, 0, 0)])
        out = self.run_helper()
        self.assertEqual(out["today"]["cost"], 0.1)
        self.assertEqual([m["model"] for m in out["byModel30"]], ["m-priced"])


class NshAiStatsAgyTest(NshAiStatsTest):
    # 2026-12-04 12:00 UTC and 2026-11-20 12:00 UTC
    T1: int = 1796385600
    T2: int = 1795176000
    db: Path

    @override
    def setUp(self) -> None:
        super().setUp()
        (self.agy / "conversations").mkdir(parents=True)
        self.db = self.agy / "conversations" / "c.db"

    def test_agy_totals_and_agents(self) -> None:
        agy_db(self.db, [(self.T1, 7, 100, 20, 3, 50), (self.T2, 7, 1, 2, 0, 0)], {7: "gemini-x"})
        self.append(line("a", inp=10))
        out = self.run_helper()
        self.assertEqual(out["today"]["tokens"]["input"], 10)  # top level stays Claude
        self.assertEqual(sorted(out["agents"]), ["antigravity", "claude"])
        a = out["agents"]["antigravity"]
        want = {"input": 100, "output": 20, "cache_read": 50, "cache_write": 3, "total": 173}
        self.assertEqual(a["today"]["tokens"], want)
        self.assertEqual(a["d30"]["messages"], 2)
        self.assertEqual(a["byModel30"][0]["model"], "gemini-x")
        self.assertIsNone(a["byModel30"][0]["cost"])
        self.assertEqual(a["unpriced"], ["gemini-x"])

    def test_agy_unnamed_model_and_rescan(self) -> None:
        agy_db(self.db, [(self.T1, 9, 5, 5, 0, 0)], {})
        self.assertEqual(self.run_helper()["agents"]["antigravity"]["byModel30"][0]["model"], "model-9")
        self.db.unlink()
        agy_db(self.db, [(self.T1, 9, 7, 0, 0, 0)], {9: "named"})
        a = self.run_helper()["agents"]["antigravity"]
        self.assertEqual(a["today"]["tokens"]["input"], 7)
        self.db.unlink()
        self.assertNotIn("antigravity", self.run_helper()["agents"])

    def test_no_agy_no_claude(self) -> None:
        self.assertEqual(self.run_helper()["agents"], {})


class NshAiStatsOpencodeTest(NshAiStatsTest):
    T1: int = 1796385600000  # 2026-12-04 12:00 UTC, ms

    @override
    def setUp(self) -> None:
        super().setUp()
        self.oc.mkdir()
        con = sqlite3.connect(self.oc / "opencode.db")
        con.execute("CREATE TABLE session_message (id text primary key, time_created integer, data text)")

        def msg(i: int, provider: str, model: str, cost: float, **tokens: int) -> None:
            data: dict[str, Any] = {"model": {"id": model, "providerID": provider}, "cost": cost}
            if tokens:
                data["tokens"] = {
                    "input": tokens.get("inp", 0),
                    "output": tokens.get("out", 0),
                    "reasoning": tokens.get("rsn", 0),
                    "cache": {"read": tokens.get("cr", 0), "write": tokens.get("cw", 0)},
                }
            con.execute("INSERT INTO session_message VALUES (?, ?, ?)", (str(i), self.T1, json.dumps(data)))

        msg(1, "opencode", "free-x", 0, inp=10, out=5, rsn=2, cr=100, cw=1)
        msg(2, "opencode", "free-x", 0.5, inp=1)
        msg(3, "claude-agent", "claude", 0, inp=999)  # counted under Claude already
        msg(4, "opencode", "free-x", 0)  # user message: no tokens
        con.commit()
        con.close()

    def test_opencode_totals_skip_claude_agent(self) -> None:
        a = self.run_helper()["agents"]["opencode"]
        want = {"input": 11, "output": 7, "cache_read": 100, "cache_write": 1, "total": 119}
        self.assertEqual(a["today"]["tokens"], want)
        self.assertEqual(a["today"]["messages"], 2)
        self.assertEqual(a["byModel30"][0]["model"], "free-x")
        # tokens only: the db cost (0.5 above) is ignored, so the popup charts tokens
        self.assertIsNone(a["byModel30"][0]["cost"])
        self.assertEqual(a["unpriced"], ["free-x"])
        self.assertEqual(a["today"]["cost"], 0.0)
        self.assertEqual(a["daily30"][-1]["byModel"], {"free-x": {"tokens": 119, "cost": None}})

    def test_no_opencode_db(self) -> None:
        (self.oc / "opencode.db").unlink()
        self.assertNotIn("opencode", self.run_helper()["agents"])


if __name__ == "__main__":
    unittest.main()
