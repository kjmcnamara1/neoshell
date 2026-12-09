"""The AUR PKGBUILD matches the repo: deps vs `nsh doctor`, pkgver, the user unit."""

import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PKGBUILD = REPO / "packaging" / "aur" / "neoshell" / "PKGBUILD"


def pkgbuild(var: str) -> list[str]:
    script = f'source "$1"; printf "%s\\n" "${{{var}[@]}}"'
    out = subprocess.run(["bash", "-c", script, "bash", PKGBUILD], capture_output=True, text=True, check=True)
    return out.stdout.splitlines()


def doctor_table() -> list[list[str]]:
    s = (REPO / "bin" / "nsh").read_text()
    body = s.split("deps_table() {\n    cat <<'EOF'\n", 1)[1].split("\nEOF\n", 1)[0]
    return [line.split("\t") for line in body.splitlines()]


class Packaging(unittest.TestCase):
    def test_depends_are_the_required_rows(self) -> None:
        required = {pkg for group, _, pkg, _ in doctor_table() if group == "required"}
        self.assertEqual(set(pkgbuild("depends")), required)

    def test_optdepends_are_the_other_rows(self) -> None:
        rest = {pkg for group, _, pkg, _ in doctor_table() if group != "required"}
        self.assertEqual({o.split(":", 1)[0] for o in pkgbuild("optdepends")}, rest)

    def test_pkgver_is_the_shell_version(self) -> None:
        self.assertEqual(pkgbuild("pkgver"), [(REPO / "shell" / "VERSION").read_text().strip()])

    def test_packaged_unit_is_what_nsh_install_user_writes(self) -> None:
        out = subprocess.run(
            [REPO / "bin" / "nsh", "install", "user", "--dry-run"], capture_output=True, text=True, check=True
        )
        unit = (REPO / "packaging" / "neoshell.service").read_text()
        self.assertEqual(out.stdout.replace(str(REPO), "/usr/share/neoshell"), unit)


if __name__ == "__main__":
    unittest.main()
