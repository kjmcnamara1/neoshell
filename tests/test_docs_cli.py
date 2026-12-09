"""docs/cli.md lists every IPC function the shell registers (scanned from QML)."""

import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


def ipc_functions() -> set[tuple[str, str]]:
    out: set[tuple[str, str]] = set()
    for f in (REPO / "shell").rglob("*.qml"):
        s = f.read_text()
        for m in re.finditer(r"IpcHandler\s*\{", s):
            i, depth = m.end(), 1
            j = i
            while depth:
                depth += (s[j] == "{") - (s[j] == "}")
                j += 1
            body = s[i:j]
            m_target = re.search(r'target:\s*"([^"]+)"', body)
            assert m_target is not None
            target = m_target.group(1)
            for name in re.findall(r"function\s+(\w+)\s*\(", body):
                out.add((target, name))
    return out


class DocsCli(unittest.TestCase):
    def test_every_ipc_function_documented(self) -> None:
        doc = (REPO / "docs" / "cli.md").read_text()
        missing: list[str] = []
        for target, name in sorted(ipc_functions()):
            # "nsh target name" or a "/ name" continuation in the same row
            row = re.search(rf"`nsh {re.escape(target)} [^\n]*", doc)
            rows = re.findall(rf"\|[^\n]*`nsh {re.escape(target)} [^\n]*", doc)
            if not row or not any(re.search(rf"\b{re.escape(name)}\b", r) for r in rows):
                missing.append(f"{target}.{name}")
        self.assertEqual(missing, [], "add these to docs/cli.md")


if __name__ == "__main__":
    unittest.main()
