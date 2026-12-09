"""docs/config.md is up to date with shell/config/defaults.toml."""

import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class DocsConfig(unittest.TestCase):
    def test_config_docs_fresh(self) -> None:
        r = subprocess.run(
            [str(REPO / "helpers" / "gen-config-docs.py"), "--check"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(r.returncode, 0, r.stderr)


if __name__ == "__main__":
    unittest.main()
