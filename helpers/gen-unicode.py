#!/usr/bin/env python3
"""Generate shell/data/unicode.json for the launcher's `:` provider.

  helpers/gen-unicode.py [out.json]     (mise run gen:unicode)

Downloads UnicodeData.txt and emoji-test.txt from unicode.org and writes a
compact JSON array of [char, name] or [char, name, keywords], emoji first (fully
qualified, ZWJ sequences and flags included; keywords = emoji subgroup), then
every other named character. Controls, surrogates and the ranged blocks
(CJK ideographs, Hangul syllables, Tangut, private use) have no per-character
names in UnicodeData.txt, so they are left out.
"""

import json
import sys
import urllib.request
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Iterator

REPO = Path(__file__).resolve().parent.parent
UCD = "https://www.unicode.org/Public/UCD/latest/ucd/UnicodeData.txt"
EMOJI = "https://www.unicode.org/Public/emoji/latest/emoji-test.txt"
SKIP_CATEGORIES = {"Cc", "Cs", "Co", "Cn"}


def fetch(url: str) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": "neoshell-gen-unicode"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")


def emoji_entries(text: str) -> Iterator[list[str]]:
    subgroup = ""
    for line in text.splitlines():
        if line.startswith("# subgroup:"):
            subgroup = line.split(":", 1)[1].strip()
            continue
        if not line or line.startswith("#") or "; fully-qualified" not in line:
            continue
        codes, rest = line.split(";", 1)
        char = "".join(chr(int(c, 16)) for c in codes.split())
        # "fully-qualified     # 😀 E1.0 grinning face"
        name = rest.split("#", 1)[1].strip().split(" ", 2)[2]
        yield [char, name, subgroup]


def ucd_entries(text: str) -> Iterator[list[str]]:
    for line in text.splitlines():
        fields = line.split(";")
        code, name, cat = fields[0], fields[1], fields[2]
        if cat in SKIP_CATEGORIES or name.startswith("<"):
            continue
        yield [chr(int(code, 16)), name.lower()]


def main(argv: list[str]) -> int:
    out = Path(argv[1]) if len(argv) > 1 else REPO / "shell" / "data" / "unicode.json"
    entries: list[list[str]] = []
    seen: set[str] = set()
    for e in emoji_entries(fetch(EMOJI)):
        seen.add(e[0])
        entries.append(e)
    for e in ucd_entries(fetch(UCD)):
        if e[0] not in seen and e[0] + "️" not in seen:
            entries.append(e)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(entries, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{out}: {len(entries)} entries, {out.stat().st_size} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
