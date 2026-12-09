"""Tests for helpers/nsh-niri-binds (KDL-subset reader for niri binds)."""

import json
import subprocess
import sys
import tempfile
import textwrap
import unittest
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
from typing import Any, override

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-niri-binds"
_spec = spec_from_loader("nsh_niri_binds", SourceFileLoader("nsh_niri_binds", str(HELPER)))
assert _spec is not None and _spec.loader is not None
nb = module_from_spec(_spec)
_spec.loader.exec_module(nb)


class ParseTest(unittest.TestCase):
    def test_nodes_args_props_children(self) -> None:
        nodes = nb.parse('a 1 "two" k=#true { b; c "x" }\nd')
        self.assertEqual([n.name for n in nodes], ["a", "d"])
        a = nodes[0]
        self.assertEqual(a.args, [1, "two"])
        self.assertEqual(a.props, {"k": True})
        self.assertEqual([(c.name, c.args) for c in a.children], [("b", []), ("c", ["x"])])

    def test_comments_and_slashdash(self) -> None:
        nodes = nb.parse(
            textwrap.dedent("""
            // line
            /* block /* nested */ still */ a /-dropped kept
            /-gone { x }
            b /-{ hidden } { shown }
        """)
        )
        self.assertEqual([n.name for n in nodes], ["a", "b"])
        self.assertEqual(nodes[0].args, ["kept"])
        self.assertEqual([c.name for c in nodes[1].children], ["shown"])

    def test_strings(self) -> None:
        n = nb.parse(r'''a "q\"uote\n" r#"raw "x" \n"# #"v2 raw"# "\u{41}"''')[0]
        self.assertEqual(n.args, ['q"uote\n', 'raw "x" \\n', "v2 raw", "A"])

    def test_continuation_and_semicolons(self) -> None:
        nodes = nb.parse("a 1 \\\n  2; b 3\n(t)c")
        self.assertEqual([(n.name, n.args) for n in nodes], [("a", [1, 2]), ("b", [3]), ("c", [])])

    def test_keywords_v1_and_identifiers_stay_strings(self) -> None:
        n = nb.parse("a true null inf move-left -3 +x")[0]
        self.assertEqual(n.args, [True, None, "inf", "move-left", -3, "+x"])

    def test_errors(self) -> None:
        for bad in ['a "open', "a {", "}", "a \\ x"]:
            with self.assertRaises(nb.KdlError, msg=bad):
                nb.parse(bad)


class BindsTest(unittest.TestCase):
    tmp: tempfile.TemporaryDirectory[str]
    dir: Path

    @override
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    @override
    def tearDown(self) -> None:
        self.tmp.cleanup()

    def write(self, name: str, text: str) -> Path:
        p = self.dir / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(textwrap.dedent(text))
        return p

    def run_helper(self, path: Path) -> dict[str, Any]:
        out = subprocess.run(
            [sys.executable, str(HELPER), str(path)], capture_output=True, text=True, check=True
        )
        return json.loads(out.stdout)

    def test_binds_with_titles_and_argv(self) -> None:
        cfg = self.write(
            "config.kdl",
            """
            binds {
                Mod+T hotkey-overlay-title="Terminal" { spawn "foot" "-e" "htop"; }
                Mod+D hotkey-overlay-title="Shell" { spawn-sh "echo hi | wl-copy"; }
                Mod+1 hotkey-overlay-title="WS 1" { focus-workspace 1; }
                Mod+Q { close-window; }
                Mod+X hotkey-overlay-title=null { spawn "x"; }
                Mod+M hotkey-overlay-title="Move" { move-column-to-workspace 2 focus=false; }
            }
        """,
        )
        out = self.run_helper(cfg)
        self.assertTrue(out["ok"])
        self.assertEqual(out["warnings"], [])
        by = {b["key"]: b for b in out["binds"]}
        self.assertEqual(sorted(by), ["Mod+1", "Mod+D", "Mod+M", "Mod+T"])
        self.assertEqual(by["Mod+T"]["argv"], ["foot", "-e", "htop"])
        self.assertEqual(by["Mod+T"]["title"], "Terminal")
        self.assertEqual(by["Mod+D"]["argv"], ["sh", "-c", "echo hi | wl-copy"])
        self.assertEqual(by["Mod+1"]["argv"], ["niri", "msg", "action", "focus-workspace", "1"])
        self.assertEqual(
            by["Mod+M"]["argv"],
            ["niri", "msg", "action", "move-column-to-workspace", "--focus", "false", "2"],
        )
        self.assertEqual(by["Mod+T"]["file"], str(cfg))

    def test_includes_relative_optional_and_override(self) -> None:
        self.write(
            "sub/binds.kdl",
            """
            binds { Mod+T hotkey-overlay-title="Included" { spawn "b"; } }
            include "more.kdl"
        """,
        )
        self.write("sub/more.kdl", 'binds { Mod+K hotkey-overlay-title="More" { spawn "k"; } }')
        cfg = self.write(
            "config.kdl",
            """
            binds { Mod+T hotkey-overlay-title="First" { spawn "a"; } }
            include "sub/binds.kdl"
            include optional=true "missing.kdl"
            include "also-missing.kdl"
        """,
        )
        out = self.run_helper(cfg)
        by = {b["key"]: b for b in out["binds"]}
        self.assertEqual(by["Mod+T"]["title"], "Included")
        self.assertEqual(by["Mod+K"]["argv"], ["k"])
        self.assertEqual(len(out["warnings"]), 1)
        self.assertIn("also-missing.kdl: not found", out["warnings"][0])

    def test_parse_error_and_cycle_are_warnings(self) -> None:
        self.write("bad.kdl", 'binds { Mod+B "unterminated }')
        cfg = self.write(
            "config.kdl",
            """
            include "bad.kdl"
            include "config.kdl"
            binds { Mod+A hotkey-overlay-title="A" { spawn "a"; } }
        """,
        )
        out = self.run_helper(cfg)
        self.assertTrue(out["ok"])
        self.assertEqual([b["key"] for b in out["binds"]], ["Mod+A"])
        self.assertTrue(any("bad.kdl: line 1" in w for w in out["warnings"]))
        self.assertTrue(any("cycle" in w for w in out["warnings"]))

    def test_real_niri_config_parses(self) -> None:
        real = Path.home() / ".config" / "niri" / "config.kdl"
        if not real.exists():
            self.skipTest("no niri config")
        out = self.run_helper(real)
        self.assertEqual(out["warnings"], [])


if __name__ == "__main__":
    unittest.main()
