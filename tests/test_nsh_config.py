"""Tests for helpers/nsh-config (TOML config + theme resolver)."""

import json
import os
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path
from typing import Any, override

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-config"

DEFAULTS = textwrap.dedent(
    """
    [theme]
    name = "base"
    animations = true

    [glass]
    alpha = 0.55
    radius = 14

    [bar]
    height = 30
    left = ["workspaces", "title"]
    """
)

BASE_THEME = textwrap.dedent(
    """
    mode = "dark"
    bg = "#000000"
    surface = "#111111"
    overlay = "#222222"
    fg = "#ffffff"
    muted = "#888888"
    accent = "#00ffff"
    accent2 = "#ff00ff"
    ok = "#00ff00"
    warn = "#ffff00"
    urgent = "#ff0000"
    border = "#333333"
    """
)


class NshConfigTest(unittest.TestCase):
    tmp: tempfile.TemporaryDirectory[str]
    root: Path
    defaults: Path
    user: Path
    builtin_themes: Path
    user_themes: Path

    @override
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.defaults = self.root / "defaults.toml"
        self.defaults.write_text(DEFAULTS)
        self.user = self.root / "user" / "config.toml"
        self.user.parent.mkdir()
        self.builtin_themes = self.root / "themes"
        self.user_themes = self.root / "user" / "themes"
        self.write_theme(self.builtin_themes, "base", BASE_THEME)
        self.write_theme(self.builtin_themes, "onenord", BASE_THEME.replace("#000000", "#2e3440"))

    @override
    def tearDown(self) -> None:
        self.tmp.cleanup()

    def write_theme(self, base: Path, name: str, body: str) -> Path:
        d = base / name
        d.mkdir(parents=True, exist_ok=True)
        (d / "theme.toml").write_text(body)
        return d

    def run_helper(self, *extra: str) -> dict[str, Any]:
        args = [
            str(HELPER),
            "--defaults",
            str(self.defaults),
            "--user",
            str(self.user),
            "--themes-dir",
            str(self.user_themes),
            "--themes-dir",
            str(self.builtin_themes),
            *extra,
        ]
        proc = subprocess.run(args, capture_output=True, text=True, check=False)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        lines = proc.stdout.strip().splitlines()
        self.assertEqual(len(lines), 1, proc.stdout)
        return json.loads(lines[0])

    def test_missing_user_file_returns_defaults(self) -> None:
        out = self.run_helper()
        self.assertTrue(out["ok"], out)
        self.assertEqual(out["config"]["bar"]["height"], 30)
        self.assertEqual(out["warnings"], [])

    def test_deep_merge_tables_and_arrays_replace(self) -> None:
        self.user.write_text('[bar]\nleft = ["clock"]\n[glass]\nalpha = 0.3\n')
        out = self.run_helper()
        self.assertTrue(out["ok"], out)
        self.assertEqual(out["config"]["bar"]["left"], ["clock"])
        self.assertEqual(out["config"]["bar"]["height"], 30)
        self.assertEqual(out["config"]["glass"], {"alpha": 0.3, "radius": 14})

    def test_type_mismatch_is_error(self) -> None:
        self.user.write_text('[bar]\nheight = "tall"\n')
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("bar.height", out["error"])

    def test_int_accepted_for_float_default(self) -> None:
        self.user.write_text("[glass]\nalpha = 1\n")
        out = self.run_helper()
        self.assertTrue(out["ok"], out)
        self.assertEqual(out["config"]["glass"]["alpha"], 1)

    def test_unknown_key_is_warning_not_error(self) -> None:
        self.user.write_text("[bar]\nhieght = 40\n")
        out = self.run_helper()
        self.assertTrue(out["ok"], out)
        self.assertTrue(any("bar.hieght" in w for w in out["warnings"]), out)

    def test_toml_syntax_error_has_file_and_line(self) -> None:
        self.user.write_text("[bar]\nheight = = 3\n")
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn(str(self.user), out["error"])
        self.assertIn(":2:", out["error"])

    def test_theme_lookup_user_dir_wins_over_builtin(self) -> None:
        self.write_theme(self.user_themes, "base", BASE_THEME.replace("#00ffff", "#123456"))
        out = self.run_helper()
        self.assertEqual(out["theme"]["accent"], "#123456")
        self.assertEqual(out["theme"]["name"], "base")
        self.assertEqual(out["theme"]["dir"], str(self.user_themes / "base"))

    def test_theme_missing_falls_back_to_onenord_with_warning(self) -> None:
        self.user.write_text('[theme]\nname = "nope"\n')
        out = self.run_helper()
        self.assertTrue(out["ok"], out)
        self.assertEqual(out["theme"]["name"], "onenord")
        self.assertTrue(any("nope" in w for w in out["warnings"]), out)

    def test_theme_tokens_validated_hex(self) -> None:
        self.write_theme(self.builtin_themes, "bad", BASE_THEME.replace('"#ff0000"', '"red"'))
        out = self.run_helper("--theme", "bad")
        self.assertFalse(out["ok"])
        self.assertIn("urgent", out["error"])

    def test_optional_tokens_fall_back(self) -> None:
        out = self.run_helper()
        self.assertEqual(out["theme"]["primary"], out["theme"]["accent"])
        self.assertEqual(out["theme"]["info"], out["theme"]["accent2"])

    def test_theme_missing_token_is_error(self) -> None:
        self.write_theme(self.builtin_themes, "partial", 'bg = "#000000"\n')
        out = self.run_helper("--theme", "partial")
        self.assertFalse(out["ok"])
        self.assertIn("fg", out["error"])

    def test_theme_flag_overrides_config(self) -> None:
        self.user.write_text('[theme]\nname = "base"\n')
        out = self.run_helper("--theme", "onenord")
        self.assertEqual(out["theme"]["name"], "onenord")

    def test_empty_theme_flag_means_config(self) -> None:
        out = self.run_helper("--theme", "")
        self.assertEqual(out["theme"]["name"], "base")

    def test_theme_overrides_glass(self) -> None:
        self.write_theme(self.builtin_themes, "base", BASE_THEME + "\n[glass]\nalpha = 0.8\n")
        out = self.run_helper()
        self.assertEqual(out["theme"]["glass"]["alpha"], 0.8)

    def test_theme_glass_wrong_type_is_error(self) -> None:
        self.write_theme(self.builtin_themes, "base", BASE_THEME + '\nglass = "x"\n')
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("glass", out["error"])

    def test_theme_glass_value_type_checked(self) -> None:
        self.write_theme(self.builtin_themes, "base", BASE_THEME + '\n[glass]\nalpha = "lots"\n')
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("glass.alpha", out["error"])

    def test_non_utf8_config_is_error_not_traceback(self) -> None:
        self.user.write_bytes(b"[bar]\nheight = 3 # \xff\xfe\n")
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn(str(self.user), out["error"])

    def test_unreadable_config_is_error(self) -> None:
        self.user.write_text("[bar]\n")
        self.user.chmod(0)
        try:
            if os.access(self.user, os.R_OK):
                self.skipTest("running as root")
            out = self.run_helper()
        finally:
            self.user.chmod(0o644)
        self.assertFalse(out["ok"])

    def write_keys_defaults(self) -> None:
        self.defaults.write_text(DEFAULTS + '\n[keys.normal]\nclose = ["Escape", "q"]\ndown = ["j"]\n')

    def test_valid_key_specs_accepted(self) -> None:
        self.write_keys_defaults()
        self.user.write_text(
            '[keys.normal]\ndown = ["j", "Down", "Ctrl+n", "g g", "G", "?", "Shift+Tab", "Ctrl++"]\n'
        )
        out = self.run_helper()
        self.assertTrue(out["ok"], out)

    def test_unknown_named_key_rejected(self) -> None:
        self.write_keys_defaults()
        self.user.write_text('[keys.normal]\nclose = ["Esc"]\n')
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("keys.normal.close", out["error"])
        self.assertIn("Esc", out["error"])

    def test_unknown_modifier_rejected(self) -> None:
        self.write_keys_defaults()
        self.user.write_text('[keys.normal]\ndown = ["Ctl+d"]\n')
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("Ctl", out["error"])

    def test_non_string_key_rejected(self) -> None:
        self.write_keys_defaults()
        self.user.write_text("[keys.normal]\ndown = [1]\n")
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("keys.normal.down", out["error"])

    def test_shift_with_printable_rejected(self) -> None:
        self.write_keys_defaults()
        self.user.write_text('[keys.normal]\ndown = ["Shift+g"]\n')
        out = self.run_helper()
        self.assertFalse(out["ok"])
        self.assertIn("G", out["error"])

    def test_real_defaults_keys_valid(self) -> None:
        proc = subprocess.run(
            [str(HELPER), "--user", str(self.root / "none.toml")],
            capture_output=True,
            text=True,
            check=False,
        )
        out = json.loads(proc.stdout)
        self.assertTrue(out["ok"], out)

    def test_env_config_dir_default(self) -> None:
        cfgdir = self.root / "envcfg"
        cfgdir.mkdir()
        (cfgdir / "config.toml").write_text("[bar]\nheight = 44\n")
        env = dict(os.environ, NEOSHELL_CONFIG_DIR=str(cfgdir))
        proc = subprocess.run(
            [str(HELPER), "--defaults", str(self.defaults), "--themes-dir", str(self.builtin_themes)],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        out = json.loads(proc.stdout)
        self.assertEqual(out["config"]["bar"]["height"], 44)

    def test_lists_themes_from_all_dirs(self) -> None:
        self.write_theme(self.user_themes, "mine", BASE_THEME)
        (self.builtin_themes / "notatheme").mkdir()
        out = self.run_helper()
        self.assertEqual(out["themes"], ["base", "mine", "onenord"])

    def test_from_wallpaper_overlays_colours_only(self) -> None:
        self.write_theme(self.builtin_themes, "base", BASE_THEME + "[glass]\nalpha = 0.3\n")
        gen = BASE_THEME.replace('"#000000"', '"#123456"').replace('mode = "dark"', 'mode = "light"')
        self.write_theme(self.user_themes, "wallpaper", gen + "[glass]\nalpha = 0.9\n")
        out = self.run_helper("--from-wallpaper")
        self.assertTrue(out["ok"], out)
        t = out["theme"]
        self.assertEqual(t["bg"], "#123456")
        self.assertEqual(t["mode"], "light")
        self.assertEqual(t["name"], "base")  # dir/backgrounds stay the named theme's
        self.assertEqual(t["glass"]["alpha"], 0.3)
        self.assertTrue(t["fromWallpaper"])

    def test_from_wallpaper_without_generated_theme_warns(self) -> None:
        out = self.run_helper("--from-wallpaper")
        self.assertTrue(out["ok"], out)
        self.assertEqual(out["theme"]["bg"], "#000000")
        self.assertFalse(out["theme"]["fromWallpaper"])
        self.assertTrue(any("from-wallpaper" in w for w in out["warnings"]), out["warnings"])

    def test_default_search_includes_cache_themes(self) -> None:
        cache = self.root / "cache"
        self.write_theme(cache / "themes", "wallpaper", BASE_THEME.replace('"#000000"', '"#abcdef"'))
        env = dict(os.environ, NEOSHELL_CACHE_DIR=str(cache), NEOSHELL_CONFIG_DIR=str(self.root / "nocfg"))
        proc = subprocess.run(
            [str(HELPER), "--defaults", str(self.defaults), "--theme", "wallpaper"],
            capture_output=True,
            text=True,
            env=env,
            check=True,
        )
        out = json.loads(proc.stdout)
        self.assertEqual(out["theme"]["bg"], "#abcdef")
        self.assertIn("wallpaper", out["themes"])


if __name__ == "__main__":
    unittest.main()
