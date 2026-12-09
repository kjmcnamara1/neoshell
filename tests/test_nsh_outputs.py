"""Tests for helpers/nsh-outputs (monitor profiles)."""

import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import tomllib
import unittest
from pathlib import Path
from typing import Any, override

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO / "helpers" / "nsh-outputs"

loader = importlib.machinery.SourceFileLoader("nsh_outputs", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_outputs", loader)
assert spec is not None
out = importlib.util.module_from_spec(spec)
loader.exec_module(out)

NIRI = {
    "DP-1": {
        "name": "DP-1",
        "make": "Dell Inc.",
        "model": "DELL S3221QS",
        "serial": "AAA111",
        "modes": [{"width": 3840, "height": 2160, "refresh_rate": 59997, "is_preferred": True}],
        "current_mode": 0,
        "vrr_supported": True,
        "vrr_enabled": True,
        "logical": {"x": 0, "y": 1080, "width": 2560, "height": 1440, "scale": 1.5, "transform": "Normal"},
    },
    "DP-3": {
        "name": "DP-3",
        "make": "Acer Technologies",
        "model": "S241HL",
        "serial": None,
        "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000, "is_preferred": True}],
        "current_mode": None,
        "vrr_supported": False,
        "vrr_enabled": False,
        "logical": None,
    },
    "HDMI-A-1": {
        "name": "HDMI-A-1",
        "make": "Unknown",
        "model": "Unknown",
        "serial": None,
        "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000, "is_preferred": True}],
        "current_mode": 0,
        "vrr_supported": False,
        "vrr_enabled": False,
        "logical": {"x": 2560, "y": 0, "width": 1080, "height": 1920, "scale": 1.0, "transform": "Flipped90"},
    },
}


class Pure(unittest.TestCase):
    def test_from_niri(self) -> None:
        o = {x["id"]: x for x in out.from_niri(NIRI)}
        dell = o["Dell Inc. DELL S3221QS AAA111"]
        self.assertEqual(dell["mode"], "3840x2160@59.997")
        self.assertEqual(dell["position"], [0, 1080])
        self.assertEqual(dell["scale"], 1.5)
        self.assertTrue(dell["vrr"])
        self.assertEqual(dell["connector"], "DP-1")
        acer = o["Acer Technologies S241HL Unknown"]
        self.assertFalse(acer["enabled"])
        self.assertEqual(acer["mode"], "")
        self.assertEqual(o["HDMI-A-1"]["transform"], "flipped-90")
        self.assertEqual(dell["modes"], ["3840x2160@59.997"])
        self.assertNotIn("modes", out.clean(dell))

    def test_render(self) -> None:
        kdl = out.render(out.from_niri(NIRI))
        self.assertIn(
            'output "Dell Inc. DELL S3221QS AAA111" {\n    mode "3840x2160@59.997"\n    scale 1.5\n'
            + '    transform "normal"\n    position x=0 y=1080\n    variable-refresh-rate\n}',
            kdl,
        )
        self.assertIn('output "Acer Technologies S241HL Unknown" {\n    off\n}', kdl)
        self.assertIn('transform "flipped-90"', kdl)
        self.assertNotIn("focus-at-startup", kdl)

    def test_render_focus(self) -> None:
        kdl = out.render([{"id": "x", "focus": True}])
        self.assertIn("position x=0 y=0\n    focus-at-startup\n}", kdl)
        with self.assertRaises(out.OutputsError):
            out.check_output({"id": "x", "focus": "yes"}, "t")

    def test_kdl_escapes_quotes(self) -> None:
        self.assertEqual(out.kdl_str('a "b"\\'), '"a \\"b\\"\\\\"')

    def test_toml_roundtrip(self) -> None:
        profiles = {"desk 2": [out.clean(o) for o in out.from_niri(NIRI)]}
        data = tomllib.loads(out.toml_profiles(profiles, "profiles"))
        self.assertEqual(data["profiles"], {"desk 2": {"outputs": profiles["desk 2"]}})

    def test_match(self) -> None:
        p = {"b": [{"id": "x"}, {"id": "y"}], "a": [{"id": "x"}], "c": [{"id": "y"}, {"id": "x"}]}
        self.assertEqual(out.match(p, ["y", "x"]), "b")
        self.assertEqual(out.match(p, ["x"]), "a")
        self.assertEqual(out.match(p, ["z"]), "")
        self.assertEqual(out.match(p, ["x", "y"], prefer="c"), "c")
        self.assertEqual(out.match(p, ["x", "y"], prefer="a"), "b")

    def test_check_output(self) -> None:
        with self.assertRaises(out.OutputsError):
            out.check_output({"id": "x", "transform": "sideways"}, "t")
        with self.assertRaises(out.OutputsError):
            out.check_output({"id": "x", "position": [0]}, "t")
        with self.assertRaises(out.OutputsError):
            out.check_output({"enabled": True}, "t")


@unittest.skipUnless(shutil.which("niri"), "niri not installed")
def umon(name: str, ident: str, x: int, current: bool = True) -> dict[str, Any]:
    mode = {"current": current, "width": 1920, "height": 1080, "refresh_mhz": 60000, "preferred": True}
    return {
        "name": name,
        "config_name": ident,
        "make": "Acer Technologies",
        "model": "S241HL",
        "serial": "L1",
        "enabled": True,
        "scale": 1.0,
        "position": {"x": x, "y": 0},
        "logical_size": {"width": 1920, "height": 1080},
        "transform": "normal",
        "adaptive_sync": False,
        "modes": [mode],
    }


# Two identical monitors share one identity; a third differs.
UMBRIEL = [
    umon("HDMI-A-1", "Acer S241HL L1", 1920),
    umon("DP-3", "Acer S241HL L1", 0),
    umon("DP-1", "Dell U 9", 3840),
]


class Umbriel(unittest.TestCase):
    def test_from_umbriel(self) -> None:
        o = {x["id"]: x for x in out.from_umbriel(UMBRIEL)}
        self.assertEqual(sorted(o), ["Acer S241HL L1", "Dell U 9", "HDMI-A-1"])
        self.assertEqual(o["Acer S241HL L1"]["connector"], "DP-3")  # first connector keeps the identity
        self.assertTrue(o["Acer S241HL L1"]["shared"])
        self.assertFalse(o["HDMI-A-1"]["shared"])
        self.assertEqual(o["Dell U 9"]["mode"], "1920x1080@60.000")
        self.assertEqual(o["Dell U 9"]["position"], [3840, 0])
        self.assertEqual(
            [o["HDMI-A-1"][k] for k in ("make", "model", "serial")], ["Acer Technologies", "S241HL", "L1"]
        )
        self.assertNotIn("make", out.clean(o["HDMI-A-1"]))  # live-only, never stored

    def test_render_umbriel(self) -> None:
        outs = [out.clean(x) for x in out.from_umbriel(UMBRIEL)]
        outs[1]["focus"] = True
        outs[2]["enabled"] = False
        text = out.render_umbriel(outs, {"Acer S241HL L1": "DP-3"})
        self.assertIn('[output."DP-3"]\nmode = "1920x1080@60.000"\nscale = 1.0', text)
        self.assertNotIn("Acer", text)
        self.assertIn("focus_at_startup = true", text)
        self.assertIn('[output."HDMI-A-1"]\nenabled = false\n', text)
        self.assertEqual(tomllib.loads(text)["output"]["Dell U 9"]["position"], [3840, 0])


def load_state_names(tmp: Path) -> list[str]:
    f = tmp / "state" / "outputs.toml"
    return list(tomllib.loads(f.read_text()).get("profiles", {})) if f.exists() else []


class ConfigRewrite(unittest.TestCase):
    def test_replace_keeps_neighbours(self) -> None:
        text = (
            "[a]\nx = 1\n\n"
            '[[outputs.profiles."p".outputs]]\nid = "A"\n\n'
            '[[outputs.profiles."p".outputs]]\nid = "B"\n\n'
            "# about q\n"
            '[[outputs.profiles."q".outputs]]\nid = "C"\n'
        )
        new = out.replace_config_profile(text, "p", "r", [{"id": "Z"}])
        d = tomllib.loads(new)
        self.assertEqual(
            d["outputs"]["profiles"], {"r": {"outputs": [{"id": "Z"}]}, "q": {"outputs": [{"id": "C"}]}}
        )
        self.assertLess(new.index('"r"'), new.index("# about q"))  # in the old place
        self.assertEqual(out.replace_config_profile(text, "p", "p", None).count("outputs.profiles"), 1)

    def test_appends_when_absent(self) -> None:
        new = out.replace_config_profile("[a]\nx = 1", "n", "n", [{"id": "Z"}])
        self.assertEqual(tomllib.loads(new)["outputs"]["profiles"]["n"]["outputs"], [{"id": "Z"}])


class Cli(unittest.TestCase):
    tmp: Path
    niri: Path
    target: Path
    env: dict[str, str]

    @override
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        (self.tmp / "cfg").mkdir()
        self.niri = self.tmp / "niri.json"
        self.niri.write_text(json.dumps(NIRI))
        self.target = self.tmp / "out" / "outputs.kdl"
        self.env = dict(
            os.environ,
            NEOSHELL_CONFIG_DIR=str(self.tmp / "cfg"),
            NEOSHELL_STATE_DIR=str(self.tmp / "state"),
            NEOSHELL_OUTPUTS_TARGET=str(self.target),
        )

    @override
    def tearDown(self) -> None:
        shutil.rmtree(self.tmp)

    def nsh(self, *args: str, ok: bool = True) -> str:
        p = subprocess.run(
            [str(HELPER), *args, "--niri-json", str(self.niri)],
            capture_output=True,
            text=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(p.returncode, 0 if ok else 1, p.stdout + p.stderr)
        return p.stdout

    def test_save_list_apply_delete(self) -> None:
        self.assertEqual(json.loads(self.nsh("match"))["profile"], "")
        self.nsh("save", "desk")
        listed = json.loads(self.nsh("list"))
        self.assertEqual(listed["match"], "desk")
        self.assertEqual([(p["name"], p["source"]) for p in listed["profiles"]], [("desk", "state")])
        res = json.loads(self.nsh("apply", "desk"))
        self.assertTrue(res["changed"])
        self.assertIn('output "HDMI-A-1"', self.target.read_text())
        self.assertFalse(json.loads(self.nsh("apply", "desk"))["changed"])
        self.assertIn('[[outputs.profiles."desk".outputs]]', self.nsh("toml", "desk"))
        self.nsh("delete", "desk")
        self.assertEqual(json.loads(self.nsh("list"))["profiles"], [])
        self.assertIn("no saved profile", self.nsh("delete", "desk", ok=False))

    def test_rename(self) -> None:
        self.nsh("save", "desk")
        self.nsh("save", "couch")
        self.assertEqual(json.loads(self.nsh("rename", "desk", "--to", "work"))["to"], "work")
        self.assertEqual([p["name"] for p in json.loads(self.nsh("list"))["profiles"]], ["couch", "work"])
        self.assertIn("already exists", self.nsh("rename", "work", "--to", "couch", ok=False))
        self.assertIn("letters, digits", self.nsh("rename", "work", "--to", "a b", ok=False))
        self.assertIn("no saved profile", self.nsh("rename", "desk", "--to", "x", ok=False))
        cfg = self.tmp / "cfg" / "config.toml"
        cfg.write_text('[outputs.profiles.cfg]\noutputs = [{ id = "HDMI-A-1" }]\n')
        self.assertEqual(json.loads(self.nsh("rename", "cfg", "--to", "y"))["source"], "config")
        self.assertEqual(list(tomllib.loads(cfg.read_text())["outputs"]["profiles"]), ["y"])

    def test_save_given_outputs(self) -> None:
        edited = [
            {
                "id": "HDMI-A-1",
                "enabled": True,
                "scale": 2.0,
                "position": [10, 0],
                "transform": "90",
                "size": [1, 1],
            }
        ]
        self.nsh("save", "edited", "--outputs-json", json.dumps(edited))
        saved = json.loads(self.nsh("list"))["profiles"][0]["outputs"]
        self.assertEqual(saved, [{k: v for k, v in edited[0].items() if k != "size"}])
        self.assertIn("expected a list", self.nsh("save", "x", "--outputs-json", "{}", ok=False))
        self.assertIn(
            "unknown transform",
            self.nsh("save", "x", "--outputs-json", '[{"id": "a", "transform": "9"}]', ok=False),
        )

    def test_config_profile_edited_in_place(self) -> None:
        cfg = self.tmp / "cfg" / "config.toml"
        original = (
            "# mine\n[bar]\nheight = 30\n\n"
            '[outputs.profiles.desk]\noutputs = [{ id = "HDMI-A-1", scale = 2.0 }]\n\n'
            "# keep me\n[osd]\ntimeout = 900\n"
        )
        cfg.write_text(original)
        self.assertIn("scale 2", self.nsh("render", "desk"))  # config wins
        edited = [{"id": "HDMI-A-1", "enabled": True, "scale": 1.5, "position": [0, 0]}]
        self.nsh("save", "desk", "--outputs-json", json.dumps(edited))
        text = cfg.read_text()
        self.assertIn("# mine", text)
        self.assertIn("# keep me\n[osd]", text)
        self.assertEqual(tomllib.loads(text)["outputs"]["profiles"]["desk"]["outputs"], edited)
        self.assertEqual(tomllib.loads(text)["osd"], {"timeout": 900})
        self.assertEqual((self.tmp / "cfg" / "config.toml.bak").read_text(), original)
        self.assertEqual(load_state_names(self.tmp), [])  # nothing went to the state file
        self.nsh("delete", "desk")
        self.assertNotIn("outputs", tomllib.loads(cfg.read_text()))
        self.assertIn("# keep me", cfg.read_text())

    def test_invalid_kdl_is_not_installed(self) -> None:
        (self.tmp / "cfg" / "config.toml").write_text(
            '[outputs.profiles.bad]\noutputs = [{ id = "X", mode = "not-a-mode" }]\n'
        )
        self.assertIn("niri validate failed", self.nsh("apply", "bad", ok=False))
        self.assertFalse(self.target.exists())
        self.assertEqual(list(self.target.parent.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
