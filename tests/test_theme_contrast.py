"""Text contrast on glass for every shipped theme (themes/*/theme.toml).

A GlassPanel is `Theme.bg` at `glass.alpha` over whatever the compositor blurs
behind it, so the worst cases are the panel over pure white and pure black (a
bright or dark wallpaper) and over the theme's own bg. Ratios are WCAG 2.x.
  fg, muted: >= 4.5 over the theme bg (AA). Over white/black is only reported
  (run this file): the owner chose the frosted default alpha 0.55 over
  worst-case legibility; 4.5 over white needs a dark theme at alpha ~0.97.
Themes are merged by helpers/nsh-config exactly as the shell sees them.
"""

import json
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parent.parent
THEMES = sorted(p.parent.name for p in (REPO / "themes").glob("*/theme.toml"))
WHITE, BLACK = (255, 255, 255), (0, 0, 0)


def rgb(hex_colour: str) -> tuple[int, ...]:
    m = re.fullmatch(r"#([0-9a-fA-F]{6})", hex_colour)
    if not m:
        raise ValueError(f"expected #RRGGBB, got {hex_colour!r}")
    return tuple(int(m.group(1)[i : i + 2], 16) for i in (0, 2, 4))


def luminance(c: tuple[float, ...]) -> float:
    def lin(v: float) -> float:
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    r, g, b = map(lin, c)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(a: tuple[float, ...], b: tuple[float, ...]) -> float:
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def over(top: tuple[float, ...], alpha: float, below: tuple[float, ...]) -> tuple[float, ...]:
    return tuple(alpha * t + (1 - alpha) * b for t, b in zip(top, below))


def merged_theme(name: str) -> dict[str, Any]:
    with tempfile.TemporaryDirectory() as d:  # no user config, repo themes only
        out = subprocess.run(
            [
                str(REPO / "helpers" / "nsh-config"),
                "--user",
                str(Path(d) / "none.toml"),
                "--themes-dir",
                str(REPO / "themes"),
                "--theme",
                name,
            ],
            capture_output=True,
            text=True,
            check=True,
        ).stdout
    return json.loads(out)["theme"]


def report(theme: dict[str, Any]) -> dict[str, tuple[float, float]]:
    """{backdrop: (fg ratio, muted ratio)} for the glass panel over each backdrop."""
    tint, alpha = rgb(theme["bg"]), float(theme["glass"]["alpha"])
    backs = {"white": WHITE, "black": BLACK, "bg": rgb(theme["bg"])}
    return {
        k: (ratio(rgb(theme["fg"]), over(tint, alpha, b)), ratio(rgb(theme["muted"]), over(tint, alpha, b)))
        for k, b in backs.items()
    }


class Maths(unittest.TestCase):
    def test_ratio_extremes(self) -> None:
        self.assertAlmostEqual(ratio(WHITE, BLACK), 21.0)
        self.assertAlmostEqual(ratio(WHITE, WHITE), 1.0)

    def test_over(self) -> None:
        self.assertEqual(over(BLACK, 0.5, WHITE), (127.5, 127.5, 127.5))
        self.assertEqual(over(BLACK, 1.0, WHITE), BLACK)


class Themes(unittest.TestCase):
    def test_panel_tint_is_bg(self) -> None:
        # report() assumes this; change both together.
        self.assertIn("property color tint: Theme.bg", (REPO / "shell/components/GlassPanel.qml").read_text())

    def test_shipped_themes_are_legible_on_glass(self) -> None:
        self.assertTrue(THEMES)
        for name in THEMES:
            for back, (fg, muted) in report(merged_theme(name)).items():
                with self.subTest(theme=name, backdrop=back):
                    # Owner chose glassiness over worst-case legibility (alpha 0.55):
                    # only text over the theme's own bg is held to AA. Over white/black
                    # this test reports, see `python3 tests/test_theme_contrast.py`.
                    if back == "bg":
                        self.assertGreaterEqual(fg, 4.5, f"fg {fg:.2f}")
                        self.assertGreaterEqual(muted, 4.5, f"muted {muted:.2f}")


if __name__ == "__main__":
    for n in THEMES:
        print(n, {k: f"fg {f:.2f} muted {m:.2f}" for k, (f, m) in report(merged_theme(n)).items()})
