"""Tests for helpers/nsh-scrollshot (PPM parse, stitching, PNG writer)."""

import importlib.machinery
import importlib.util
import tempfile
import unittest
import zlib
from pathlib import Path

HELPER = Path(__file__).resolve().parent.parent / "helpers" / "nsh-scrollshot"
loader = importlib.machinery.SourceFileLoader("nsh_scrollshot", str(HELPER))
spec = importlib.util.spec_from_loader("nsh_scrollshot", loader)
assert spec is not None
S = importlib.util.module_from_spec(spec)
loader.exec_module(S)


def page(n: int) -> list[bytes]:
    """A tall 'document': row i is unique content."""
    return [bytes([i % 251, (i * 7) % 253, 3]) * 4 for i in range(n)]


def view(doc: list[bytes], offset: int, height: int, header: int = 0, footer: int = 0) -> list[bytes]:
    """What a viewport shows at a scroll offset, with sticky bars."""
    head = [b"\xff\x00\x00" * 4] * header
    foot = [b"\x00\xff\x00" * 4] * footer
    return head + doc[offset : offset + height - header - footer] + foot


class Stitch(unittest.TestCase):
    def test_plain_scroll(self) -> None:
        doc = page(400)
        st = S.Stitcher()
        for off in (0, 0, 40, 95, 150, 150, 210):
            st.feed(view(doc, off, 100))
        self.assertEqual(st.result(), doc[:310])

    def test_sticky_header_and_footer_kept_once(self) -> None:
        doc = page(400)
        st = S.Stitcher()
        for off in (0, 30, 70, 120):
            st.feed(view(doc, off, 100, header=10, footer=5))
        rows = st.result()
        self.assertEqual(rows[:10], [b"\xff\x00\x00" * 4] * 10)
        self.assertEqual(rows[10:-5], doc[: 120 + 85])
        self.assertEqual(rows[-5:], [b"\x00\xff\x00" * 4] * 5)

    def test_jump_beyond_a_frame_is_skipped(self) -> None:
        doc = page(600)
        st = S.Stitcher()
        for off in (0, 50, 400):
            st.feed(view(doc, off, 100))
        self.assertEqual(st.result(), doc[:150])

    def test_ppm_and_png(self) -> None:
        w, h, rows = S.parse_ppm(b"P6\n# c\n2 2\n255\n" + bytes(range(12)))
        self.assertEqual((w, h, rows), (2, 2, [bytes(range(6)), bytes(range(6, 12))]))
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / "x.png"
            S.write_png(str(out), 2, rows)
            data = out.read_bytes()
            self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))
            idat = data[data.index(b"IDAT") + 4 : data.index(b"IEND") - 8]
            self.assertEqual(zlib.decompress(idat), b"\x00" + rows[0] + b"\x00" + rows[1])


if __name__ == "__main__":
    unittest.main()
