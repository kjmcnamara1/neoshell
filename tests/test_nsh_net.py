"""Tests for helpers/nsh-net parsers (no NetworkManager calls)."""

import importlib.machinery
import importlib.util
import unittest
from pathlib import Path

HELPER = Path(__file__).resolve().parent.parent / "helpers" / "nsh-net"
loader = importlib.machinery.SourceFileLoader("nsh_net", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_net", loader)
assert spec is not None
N = importlib.util.module_from_spec(spec)
loader.exec_module(N)


class Parse(unittest.TestCase):
    def test_split_terse_escapes(self) -> None:
        self.assertEqual(N.split_terse(r"*:my\:net:70:WPA2:AA\:BB"), ["*", "my:net", "70", "WPA2", "AA:BB"])

    def test_band(self) -> None:
        self.assertEqual([N.band(f) for f in (2412, 5180, 5955, 0)], ["2.4 GHz", "5 GHz", "6 GHz", ""])

    def test_wifi_dedup_sort(self) -> None:
        text = (
            " :Cafe:40:WPA2:2437 MHz:6:AA\\:01\n"
            " :Cafe:80:WPA2:5180 MHz:36:AA\\:02\n"
            "*:Home:60:WPA3:5180 MHz:36:AA\\:03\n"
            " ::90:WPA2:2412 MHz:1:AA\\:04\n"
            " :Open:20:--:2412 MHz:1:AA\\:05\n"
        )
        nets = N.parse_wifi(text, {"Cafe"})
        self.assertEqual([n["ssid"] for n in nets], ["Home", "Cafe", "Open"])
        self.assertEqual(nets[1]["signal"], 80)
        self.assertEqual(nets[1]["band"], "5 GHz")
        self.assertTrue(nets[1]["known"])
        self.assertEqual(nets[2]["security"], "")

    def test_qr_text(self) -> None:
        self.assertEqual(N.wifi_qr_text('a;b"c', "wpa-psk", "p:w\\"), 'WIFI:T:WPA;S:a\\;b\\"c;P:p\\:w\\\\;;')
        self.assertEqual(N.wifi_qr_text("open", "", ""), "WIFI:T:nopass;S:open;;")


if __name__ == "__main__":
    unittest.main()
