"""Tests for helpers/nsh-theme-wallpaper (matugen mapper) and helpers/nsh-theme-render."""

import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import ModuleType
from typing import Any, override

REPO = Path(__file__).resolve().parent.parent
WALL = REPO / "helpers" / "nsh-theme-wallpaper"
RENDER = REPO / "helpers" / "nsh-theme-render"


def load(path: Path, name: str) -> ModuleType:
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    assert spec is not None
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


wall = load(WALL, "nsh_theme_wallpaper")
rend = load(RENDER, "nsh_theme_render")


def m3(role_colours: dict[str, tuple[str, str]]) -> dict[str, Any]:
    """matugen 4 shape: role -> {dark/light/default: {color}}."""
    return {
        "colors": {
            r: {"dark": {"color": d}, "light": {"color": li}, "default": {"color": d}}
            for r, (d, li) in role_colours.items()
        }
    }


ROLES = {r: (f"#0000{i:02x}", f"#ff00{i:02x}") for i, r in enumerate(sorted(set(wall.ROLE_MAP.values())))}

THEME = {
    "name": "t",
    "mode": "dark",
    "bg": "#000000ff",
    "surface": "#111111",
    "overlay": "#222222",
    "fg": "#ffffff",
    "muted": "#888888",
    "accent": "#00ffff",
    "accent2": "#ff00ff",
    "ok": "#00ff00",
    "warn": "#ffff00",
    "urgent": "#ff0000",
    "border": "#333333",
}


class MapperTest(unittest.TestCase):
    def test_maps_every_token_for_mode(self) -> None:
        for mode, idx in (("dark", 0), ("light", 1)):
            out = wall.map_roles(m3(ROLES), mode)
            self.assertEqual(out["mode"], mode)
            for tok in rend.TOKENS:
                self.assertIn(tok, out)
            self.assertEqual(out["accent"], ROLES["primary"][idx].upper())
            self.assertEqual(out["bg"], ROLES["surface"][idx].upper())
            self.assertEqual(out["ok"], wall.FIXED[mode]["ok"])

    def test_flat_role_values_accepted(self) -> None:
        flat = {"colors": {r: d for r, (d, _) in ROLES.items()}}
        self.assertEqual(wall.map_roles(flat, "dark")["fg"], ROLES["on_surface"][0].upper())

    def test_missing_role_is_an_error(self) -> None:
        roles = dict(ROLES)
        del roles["primary"]
        with self.assertRaises(wall.ThemeError):
            wall.map_roles(m3(roles), "dark")

    def test_writes_generated_theme_into_cache(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            j = Path(tmp) / "m.json"
            j.write_text(json.dumps(m3(ROLES)))
            env = dict(os.environ, NEOSHELL_CACHE_DIR=tmp)
            proc = subprocess.run(
                [str(WALL), "/x/a b.jpg", "--matugen-json", str(j), "--mode", "light"],
                capture_output=True,
                text=True,
                env=env,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            out = Path(tmp) / "themes" / "wallpaper" / "theme.toml"
            self.assertEqual(proc.stdout.strip(), str(out))
            import tomllib

            t = tomllib.loads(out.read_text())
            self.assertEqual(t["mode"], "light")
            self.assertEqual(t["accent"], ROLES["primary"][1].upper())


class RenderTest(unittest.TestCase):
    tmp: tempfile.TemporaryDirectory[str]
    root: Path
    tpl: Path
    out: Path

    @override
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.tpl = self.root / "templates"
        shutil.copytree(REPO / "templates", self.tpl)
        self.out = self.root / "out"

    @override
    def tearDown(self) -> None:
        self.tmp.cleanup()

    def run_render(
        self,
        apply: list[str],
        theme: dict[str, Any] | None = None,
        targets: dict[str, str] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        data = {
            "ok": True,
            "theme": theme or THEME,
            "config": {
                "theme": {
                    "apply": apply,
                    "targets": targets or {n: str(self.out / n / f) for n, (f, _) in rend.TEMPLATES.items()},
                }
            },
        }
        return subprocess.run(
            [str(RENDER), "--input", "-", "--templates-dir", str(self.tpl)],
            input=json.dumps(data),
            capture_output=True,
            text=True,
            check=False,
        )

    def test_render_substitutes_and_drops_alpha(self) -> None:
        toks = rend.tokens_of(THEME)
        self.assertEqual(rend.render("a {{bg}} {{ name }}", toks), "a #000000 t")

    def test_unknown_token_fails(self) -> None:
        with self.assertRaises(rend.RenderError):
            rend.render("{{nope}}", rend.tokens_of(THEME))

    def test_empty_apply_writes_nothing(self) -> None:
        proc = self.run_render([])
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertFalse(self.out.exists())

    def test_renders_all_shipped_templates(self) -> None:
        proc = self.run_render(list(rend.TEMPLATES))
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        kdl = (self.out / "niri" / "colors.kdl").read_text()
        self.assertIn('active-color "#00ffff"', kdl)
        self.assertNotIn("{{", (self.out / "ghostty" / "ghostty").read_text())
        gtk = (self.out / "gtk4" / "gtk.css").read_text()
        self.assertIn("@define-color window_bg_color #000000;", gtk)
        self.assertIn("@define-color theme_selected_bg_color #00ffff;", gtk)
        qt = (self.out / "qt6" / "qtct.conf").read_text()
        self.assertNotIn("{{", qt)
        active = next(l for l in qt.splitlines() if l.startswith("active_colors="))
        colors = [c.strip() for c in active.split("=", 1)[1].split(",")]
        self.assertEqual(len(colors), 22)  # QPalette roles 0..21 incl. Accent
        self.assertEqual(colors[0], "#ffffff")  # WindowText = fg
        self.assertEqual(colors[9], "#000000")  # Base = bg
        self.assertEqual(colors[12], "#00ffff")  # Highlight = primary (accent fallback)
        kde = (self.out / "kde" / "kde.colors").read_text()
        self.assertNotIn("{{", kde)
        self.assertIn("[Colors:Window]", kde)
        self.assertIn("BackgroundNormal=#000000", kde)
        self.assertIn("DecorationFocus=#00ffff", kde)
        again = self.run_render(["niri"])
        self.assertIn("same niri", again.stdout)

    def test_invalid_niri_result_never_replaces_target(self) -> None:
        target = self.out / "niri" / "colors.kdl"
        target.parent.mkdir(parents=True)
        target.write_text("// good\n")
        (self.tpl / "colors.kdl").write_text('layout { focus-ring { active-color "{{accent}}" bogus 1 } }\n')
        proc = self.run_render(["niri"])
        self.assertEqual(proc.returncode, 1)
        self.assertIn("FAIL niri", proc.stdout)
        self.assertEqual(target.read_text(), "// good\n")
        self.assertEqual(sorted(p.name for p in target.parent.iterdir()), ["colors.kdl"])

    def test_theme_override_replaces_template(self) -> None:
        tdir = self.root / "theme"
        (tdir / "overrides").mkdir(parents=True)
        (tdir / "overrides" / "ghostty").write_text("bg={{bg}}\n")
        proc = self.run_render(["ghostty"], theme=dict(THEME, dir=str(tdir)))
        self.assertEqual(proc.returncode, 0, proc.stdout)
        self.assertEqual((self.out / "ghostty" / "ghostty").read_text(), "bg=#000000\n")

    def test_unknown_template_name_fails(self) -> None:
        proc = self.run_render(["kitty"])
        self.assertEqual(proc.returncode, 1)
        self.assertIn("unknown template", proc.stdout)


if __name__ == "__main__":
    unittest.main()
