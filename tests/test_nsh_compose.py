"""Tests for helpers/nsh-compose (XCompose reader for the launcher's `+` mode)."""

import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
from typing import Any, override

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-compose"
_spec = spec_from_loader("nsh_compose", SourceFileLoader("nsh_compose", str(HELPER)))
assert _spec is not None and _spec.loader is not None
nc = module_from_spec(_spec)
_spec.loader.exec_module(nc)

SYMS = {
    "apostrophe": (0x27, "'"),
    "e": (0x65, "e"),
    "C": (0x43, "C"),
    "equal": (0x3D, "="),
    "space": (0x20, " "),
    "dead_acute": (0xFE51, None),
    "Greek_alpha": (0x7E1, "α"),
}


class Fixture(unittest.TestCase):
    dir: Path
    env: dict[str, str]

    @override
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        loc = self.dir / "locale"
        (loc / "xx_XX.UTF-8").mkdir(parents=True)
        (loc / "compose.dir").write_text("# comment\nxx_XX.UTF-8/Compose:\t\txx_XX.UTF-8\n")
        (loc / "xx_XX.UTF-8" / "Compose").write_text(
            "# system\n"
            + '<Multi_key> <apostrophe> <e> : "é" eacute # LATIN SMALL LETTER E WITH ACUTE\n'
            + '<Multi_key> <e> <apostrophe> : "é" eacute # LATIN SMALL LETTER E WITH ACUTE\n'
            + '<Multi_key> <C> <equal> : "€" EuroSign # EURO SIGN\n'
            + '<dead_acute> <e> : "é" eacute # dead key, not Compose\n'
            + '<Multi_key> <dead_acute> <e> : "é" eacute\n'
            + '<Multi_key> <Greek_alpha> <equal> : "\\101" # needs a Greek key\n'
        )
        self.env = {"HOME": str(self.dir), "XLOCALEDIR": str(loc), "LANG": "xx_XX.utf8"}

    def run_main(self, *args: str, env: dict[str, str] | None = None) -> dict[str, Any]:
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(nc.main(["nsh-compose", *args], env or self.env), 0)
        return json.loads(out.getvalue())


class ParseTest(Fixture):
    def defs(self, path: Path) -> dict[tuple[str, ...], tuple[str, str | None, str | None]]:
        defs: dict[tuple[str, ...], tuple[str, str | None, str | None]] = {}
        warnings: list[str] = []
        ctx = {"%H": str(self.dir), "%L": str(self.dir / "locale/xx_XX.UTF-8/Compose"), "%S": "", "%%": "%"}
        nc.collect(path, ctx, defs, warnings, set())
        self.assertEqual(warnings, [])
        return defs

    def test_lines_and_escapes(self) -> None:
        defs = self.defs(self.dir / "locale/xx_XX.UTF-8/Compose")
        self.assertEqual(defs[("Multi_key", "C", "equal")], ("€", "EuroSign", "EURO SIGN"))
        self.assertEqual(defs[("Multi_key", "Greek_alpha", "equal")][0], "A")  # octal escape
        self.assertIn(("dead_acute", "e"), defs)

    def test_include_and_override(self) -> None:
        user = self.dir / "XCompose"
        user.write_text(
            'include "%L"\n<Multi_key> <C> <equal> : "₠" # mine\n<Multi_key> <e> <e> : "#" numbersign\n'
        )
        defs = self.defs(user)
        self.assertEqual(defs[("Multi_key", "C", "equal")], ("₠", None, "mine"))
        self.assertEqual(defs[("Multi_key", "e", "e")][0], "#")
        self.assertEqual(list(defs)[-1], ("Multi_key", "e", "e"))

    def test_entries_group_and_filter(self) -> None:
        defs = self.defs(self.dir / "locale/xx_XX.UTF-8/Compose")
        got = {e["char"]: e for e in nc.entries(defs, SYMS, False)}
        self.assertEqual(sorted(got), ["é", "€"])
        self.assertEqual(got["é"]["seqs"], [["'", "e"], ["e", "'"]])
        self.assertEqual(got["é"]["name"], "latin small letter e with acute")
        self.assertEqual((got["é"]["kind"], got["€"]["kind"]), ("letter", "currency"))
        every = {e["char"]: e for e in nc.entries(defs, SYMS, True)}
        self.assertEqual(every["é"]["seqs"][-1], ["dead_acute", "e"])
        self.assertEqual(every["A"]["seqs"], [["α", "="]])

    def test_space_shows_and_unicode_keysyms(self) -> None:
        self.assertEqual(nc.key_char("U2192", {}), "→")
        defs = {("Multi_key", "space", "space"): (" ", "nobreakspace", None)}
        (e,) = nc.entries(defs, SYMS, False)
        self.assertEqual(e["seqs"], [["␣", "␣"]])
        self.assertEqual(e["name"], "no-break space")

    def test_name_ignores_sequence_in_comment(self) -> None:
        self.assertEqual(nc.describe("√", "U221A", "v / square root"), "square root")
        self.assertEqual(nc.describe("Е̄", None, "CYRILLIC E plus MACRON"), "cyrillic e plus macron")


class MainTest(Fixture):
    def test_locale_file_by_default(self) -> None:
        out = self.run_main()
        self.assertTrue(out["ok"])
        self.assertEqual({e["char"] for e in out["entries"]}, {"é", "€"})

    def test_user_file_wins(self) -> None:
        (self.dir / ".XCompose").write_text('<Multi_key> <o> <c> : "©" copyright\n')
        out = self.run_main()
        self.assertEqual([e["char"] for e in out["entries"]], ["©"])
        env = dict(self.env, XCOMPOSEFILE=str(self.dir / "missing"))
        self.assertEqual([e["char"] for e in self.run_main(env=env)["entries"]], ["©"])

    def test_missing_file_warns(self) -> None:
        out = self.run_main(str(self.dir / "nope"))
        self.assertEqual(out["entries"], [])
        self.assertEqual(len(out["warnings"]), 1)


if __name__ == "__main__":
    unittest.main()
