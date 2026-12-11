"""Tests for the vendored Claude quota provider's neoshell token refresh."""

import json
import os
import stat
import subprocess
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, ClassVar, final, override

REPO = Path(__file__).resolve().parent.parent
FETCH = REPO / "helpers" / "aiquotas" / "fetch-usage.sh"
ACCOUNT = "acct-1"
USAGE = {
    "five_hour": {"utilization": 12, "resets_at": "2099-01-01T00:00:00Z"},
    "seven_day": {"utilization": 34, "resets_at": "2099-01-02T00:00:00Z"},
}


class FakeAnthropic(BaseHTTPRequestHandler):
    """Token endpoint and usage endpoint. Only the newest access token works."""

    token_status: ClassVar[int] = 200
    valid_token: ClassVar[str] = "new-access"
    refresh_bodies: ClassVar[list[dict[str, Any]]] = []
    usage_auth: ClassVar[list[str]] = []

    def _send(self, code: int, body: dict[str, Any]) -> None:
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self) -> None:
        length = int(self.headers.get("Content-Length", "0"))
        FakeAnthropic.refresh_bodies.append(json.loads(self.rfile.read(length)))
        if FakeAnthropic.token_status != 200:
            self._send(FakeAnthropic.token_status, {"error": "invalid_grant"})
            return
        self._send(
            200,
            {
                "access_token": "new-access",
                "refresh_token": "new-refresh",
                "expires_in": 28800,
                "scope": "user:inference user:profile",
            },
        )

    def do_GET(self) -> None:
        auth = self.headers.get("Authorization", "")
        FakeAnthropic.usage_auth.append(auth)
        if auth == f"Bearer {FakeAnthropic.valid_token}":
            self._send(200, USAGE)
        else:
            self._send(401, {"error": "expired"})

    @override
    def log_message(self, format: str, *args: Any) -> None:
        pass


@final
class ClaudeRefreshTest(unittest.TestCase):
    @override
    def setUp(self) -> None:
        FakeAnthropic.token_status = 200
        FakeAnthropic.valid_token = "new-access"
        FakeAnthropic.refresh_bodies = []
        FakeAnthropic.usage_auth = []
        self.server = HTTPServer(("127.0.0.1", 0), FakeAnthropic)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.config = root / "claude"
        self.config.mkdir()
        self.cache = root / "cache"
        self.creds = self.config / ".credentials.json"
        (self.config / ".claude.json").write_text(
            json.dumps({"oauthAccount": {"accountUuid": ACCOUNT, "organizationType": "claude_pro"}})
        )

    @override
    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        self.tmp.cleanup()

    def write_creds(self, expires_at_s: float) -> None:
        self.creds.write_text(
            json.dumps(
                {
                    "claudeAiOauth": {
                        "accessToken": "old-access",
                        "refreshToken": "old-refresh",
                        "expiresAt": int(expires_at_s * 1000),
                        "scopes": ["user:inference"],
                        "subscriptionType": "pro",
                    },
                    "other": {"keep": True},
                }
            )
        )
        self.creds.chmod(0o600)

    def fetch(self) -> dict[str, Any]:
        port = self.server.server_address[1]
        env = {
            "PATH": os.environ["PATH"],
            "HOME": self.tmp.name,
            "TMPDIR": self.tmp.name,
            "XDG_CACHE_HOME": str(self.cache),
            "CLAUDE_CONFIG_DIR": str(self.config),
            "CLAUDE_USAGE_FILE": str(self.cache / "native.json"),
            "CLAUDE_FALLBACK_STATE_FILE": str(self.cache / "poll.json"),
            "CLAUDE_OAUTH_TOKEN_URL": f"http://127.0.0.1:{port}/v1/oauth/token",
            "CLAUDE_USAGE_URL": f"http://127.0.0.1:{port}/api/oauth/usage",
            "AIQ_FORCE_REFRESH": "1",
            "AIQ_ANTIGRAVITY_ENABLED": "0",
            "AIQ_OPENCODE_ENABLED": "0",
        }
        out = subprocess.run(
            ["sh", str(FETCH)], env=env, capture_output=True, text=True, check=True, timeout=60
        )
        return json.loads(out.stdout)["claude"]

    def test_expired_token_is_refreshed_and_written_back(self) -> None:
        self.write_creds(time.time() - 3600)
        claude = self.fetch()
        self.assertEqual(claude["status"], "ok", claude)
        self.assertEqual([e["percentUsed"] for e in claude["entries"]], [12, 34])
        self.assertEqual(
            FakeAnthropic.refresh_bodies,
            [
                {
                    "grant_type": "refresh_token",
                    "refresh_token": "old-refresh",
                    "client_id": "9d1c250a-e61b-44d9-88ed-5944d1962f5e",
                }
            ],
        )
        creds = json.loads(self.creds.read_text())
        oauth = creds["claudeAiOauth"]
        self.assertEqual(oauth["accessToken"], "new-access")
        self.assertEqual(oauth["refreshToken"], "new-refresh")
        self.assertEqual(oauth["scopes"], ["user:inference", "user:profile"])
        self.assertEqual(oauth["subscriptionType"], "pro")
        self.assertGreater(oauth["expiresAt"], (time.time() + 28000) * 1000)
        self.assertEqual(creds["other"], {"keep": True})
        self.assertEqual(stat.S_IMODE(self.creds.stat().st_mode), 0o600)

    def test_valid_token_is_not_refreshed(self) -> None:
        self.write_creds(time.time() + 3600)
        FakeAnthropic.valid_token = "old-access"
        self.assertEqual(self.fetch()["status"], "ok")
        self.assertEqual(FakeAnthropic.refresh_bodies, [])
        self.assertEqual(json.loads(self.creds.read_text())["claudeAiOauth"]["refreshToken"], "old-refresh")

    def test_failed_refresh_leaves_credentials_alone(self) -> None:
        self.write_creds(time.time() - 3600)
        before = self.creds.read_text()
        FakeAnthropic.token_status = 400
        claude = self.fetch()
        self.assertEqual(claude.get("reason"), "auth_expired", claude)
        self.assertEqual(self.creds.read_text(), before)
        self.assertEqual(list(self.config.glob(".credentials.neoshell.*")), [])

    def test_stored_error_clears_when_credentials_change(self) -> None:
        self.write_creds(time.time() - 3600)
        FakeAnthropic.token_status = 400
        self.assertEqual(self.fetch().get("reason"), "auth_expired")
        # Claude Code logs in again: new token, newer file.
        time.sleep(1.1)
        self.write_creds(time.time() + 3600)
        FakeAnthropic.valid_token = "old-access"
        self.assertEqual(self.fetch()["status"], "ok")


if __name__ == "__main__":
    unittest.main()
