"""Tests for the vendored Antigravity quota provider's neoshell token refresh."""

import json
import os
import subprocess
import tempfile
import threading
import time
import unittest
from datetime import UTC, datetime
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any, ClassVar, final, override
from urllib.parse import parse_qs

REPO = Path(__file__).resolve().parent.parent
FETCH = REPO / "helpers" / "aiquotas" / "fetch-usage.sh"
# Fake client; the provider's default is agy's public installed-app client.
CLIENT_ID = "test-client-id"
CLIENT_SECRET = "test-client-secret"
BUCKETS = {
    "buckets": [
        {
            "bucketId": "gemini-5h",
            "window": "5h",
            "remainingFraction": 0.88,
            "resetTime": "2099-01-01T00:00:00Z",
        },
        {
            "bucketId": "gemini-weekly",
            "window": "weekly",
            "remainingFraction": 0.66,
            "resetTime": "2099-01-02T00:00:00Z",
        },
    ]
}
# Fake secret-tool: keyed by username when FAKE_KEYRING_DIR is set, else a single FAKE_KEYRING_FILE.
FAKE_SECRET_TOOL = """#!/bin/sh
cmd="$1"
shift
user=""
prev=""
for arg in "$@"; do
    if [ "$prev" = "username" ]; then
        user="$arg"
        prev=""
    else
        prev="$arg"
    fi
done
target="$FAKE_KEYRING_FILE"
if [ -n "${FAKE_KEYRING_DIR:-}" ] && [ -n "$user" ]; then
    target="$FAKE_KEYRING_DIR/$user.json"
fi
case "$cmd" in
lookup) [ -f "$target" ] && cat "$target" ;;
store) cat >"$target" ;;
esac
"""


class FakeGoogle(BaseHTTPRequestHandler):
    """Google token endpoint and quota endpoint. Only the newest access token works."""

    token_status: ClassVar[int] = 200
    valid_token: ClassVar[str] = "new-access"
    rotated_refresh: ClassVar[str | None] = None
    quota_response: ClassVar[dict[str, Any]] = BUCKETS
    token_forms: ClassVar[list[dict[str, list[str]]]] = []
    quota_auth: ClassVar[list[str]] = []

    def _send(self, code: int, body: dict[str, Any]) -> None:
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self) -> None:
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length).decode()
        if self.path == "/token":
            FakeGoogle.token_forms.append(parse_qs(body))
            if FakeGoogle.token_status != 200:
                self._send(FakeGoogle.token_status, {"error": "invalid_grant"})
                return
            payload: dict[str, Any] = {
                "access_token": "new-access",
                "expires_in": 3599,
                "token_type": "Bearer",
            }
            if FakeGoogle.rotated_refresh is not None:
                payload["refresh_token"] = FakeGoogle.rotated_refresh
            self._send(200, payload)
        elif self.path == "/v1internal:retrieveUserQuotaSummary":
            auth = self.headers.get("Authorization", "")
            FakeGoogle.quota_auth.append(auth)
            if auth == f"Bearer {FakeGoogle.valid_token}":
                self._send(200, FakeGoogle.quota_response)
            else:
                self._send(401, {"error": "expired"})
        else:
            self._send(404, {"error": "not found"})

    @override
    def log_message(self, format: str, *args: Any) -> None:
        pass


@final
class AntigravityRefreshTest(unittest.TestCase):
    @override
    def setUp(self) -> None:
        FakeGoogle.token_status = 200
        FakeGoogle.valid_token = "new-access"
        FakeGoogle.rotated_refresh = None
        FakeGoogle.quota_response = BUCKETS
        FakeGoogle.token_forms = []
        FakeGoogle.quota_auth = []
        self.server = HTTPServer(("127.0.0.1", 0), FakeGoogle)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.cache = root / "cache"
        self.keyring = root / "keyring.json"
        self.bin = root / "bin"
        self.bin.mkdir()
        fake = self.bin / "secret-tool"
        fake.write_text(FAKE_SECRET_TOOL)
        fake.chmod(0o755)

    @override
    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        self.tmp.cleanup()

    def write_keyring(self, expires_at_s: float) -> None:
        expiry = datetime.fromtimestamp(expires_at_s, UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
        self.keyring.write_text(
            json.dumps(
                {
                    "token": {
                        "access_token": "old-access",
                        "token_type": "Bearer",
                        "refresh_token": "old-refresh",
                        "expiry": expiry,
                        "expires_in": 3599,
                    },
                    "auth_method": "consumer",
                    "id_token_email": "x@example.com",
                }
            )
        )

    def fetch(self, extra_env: dict[str, str] | None = None) -> dict[str, Any]:
        port = self.server.server_address[1]
        env = {
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            "HOME": self.tmp.name,
            "TMPDIR": self.tmp.name,
            "XDG_CACHE_HOME": str(self.cache),
            "FAKE_KEYRING_FILE": str(self.keyring),
            "ANTIGRAVITY_STATE_FILE": str(self.cache / "antigravity-api.json"),
            "ANTIGRAVITY_USAGE_FILE": str(self.cache / "antigravity-native.json"),
            "ANTIGRAVITY_CLIENT_ID": CLIENT_ID,
            "ANTIGRAVITY_CLIENT_SECRET": CLIENT_SECRET,
            "ANTIGRAVITY_OAUTH_TOKEN_URL": f"http://127.0.0.1:{port}/token",
            "ANTIGRAVITY_QUOTA_HOSTS": f"http://127.0.0.1:{port}",
            "AIQ_FORCE_REFRESH": "1",
            "AIQ_CLAUDE_ENABLED": "0",
            "AIQ_OPENCODE_ENABLED": "0",
        }
        if extra_env:
            env.update(extra_env)
        out = subprocess.run(
            ["sh", str(FETCH)], env=env, capture_output=True, text=True, check=True, timeout=60
        )
        return json.loads(out.stdout)["antigravity"]

    def test_expired_token_is_refreshed_and_written_back(self) -> None:
        self.write_keyring(time.time() - 3600)
        result = self.fetch()
        self.assertEqual(result["status"], "ok", result)
        self.assertEqual([e["percentUsed"] for e in result["entries"]], [12, 34])
        self.assertEqual(
            FakeGoogle.token_forms,
            [
                {
                    "client_id": [CLIENT_ID],
                    "client_secret": [CLIENT_SECRET],
                    "refresh_token": ["old-refresh"],
                    "grant_type": ["refresh_token"],
                }
            ],
        )
        self.assertEqual(FakeGoogle.quota_auth, ["Bearer new-access"])
        keyring = json.loads(self.keyring.read_text())
        token = keyring["token"]
        self.assertEqual(token["access_token"], "new-access")
        # Google does not rotate the refresh token, so the old one is kept.
        self.assertEqual(token["refresh_token"], "old-refresh")
        self.assertEqual(token["expires_in"], 3599)
        expiry = datetime.strptime(token["expiry"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=UTC)
        self.assertGreater(expiry.timestamp(), time.time() + 3500)
        self.assertEqual(keyring["auth_method"], "consumer")
        self.assertEqual(keyring["id_token_email"], "x@example.com")

    def test_rotated_refresh_token_is_written_back(self) -> None:
        FakeGoogle.rotated_refresh = "rotated-refresh"
        self.write_keyring(time.time() - 3600)
        self.assertEqual(self.fetch()["status"], "ok")
        token = json.loads(self.keyring.read_text())["token"]
        self.assertEqual(token["refresh_token"], "rotated-refresh")

    def test_valid_token_is_not_refreshed(self) -> None:
        self.write_keyring(time.time() + 3600)
        FakeGoogle.valid_token = "old-access"
        self.assertEqual(self.fetch()["status"], "ok")
        self.assertEqual(FakeGoogle.token_forms, [])
        token = json.loads(self.keyring.read_text())["token"]
        self.assertEqual(token["access_token"], "old-access")
        self.assertEqual(token["refresh_token"], "old-refresh")

    def test_failed_refresh_leaves_keyring_alone(self) -> None:
        self.write_keyring(time.time() - 3600)
        before = self.keyring.read_text()
        FakeGoogle.token_status = 400
        result = self.fetch()
        self.assertEqual(result.get("reason"), "not_authenticated", result)
        self.assertEqual(FakeGoogle.quota_auth, [])
        self.assertEqual(self.keyring.read_text(), before)

    def test_cli_usage_returns_fresh_pool_buckets(self) -> None:
        cli = self.bin / "fake-agy"
        cli_json = json.dumps(
            {
                "status": "SUCCESS",
                "command": {
                    "name": "usage",
                    "data": {
                        "groups": [
                            {
                                "name": "Gemini Models",
                                "buckets": [
                                    {
                                        "id": "gemini-weekly",
                                        "window": "weekly",
                                        "remaining_fraction": 0.77,
                                        "reset_time": "2099-01-02T00:00:00Z",
                                    },
                                    {
                                        "id": "gemini-5h",
                                        "window": "5h",
                                        "remaining_fraction": 0.94,
                                        "reset_time": "2099-01-01T00:00:00Z",
                                    },
                                ],
                            },
                            {
                                "name": "Claude and GPT models",
                                "buckets": [
                                    {
                                        "id": "3p-weekly",
                                        "window": "weekly",
                                        "remaining_fraction": 0.55,
                                        "reset_time": "2099-01-03T00:00:00Z",
                                    },
                                    {
                                        "id": "3p-5h",
                                        "window": "5h",
                                        "remaining_fraction": 1,
                                    },
                                ],
                            },
                        ]
                    },
                },
            }
        )
        cli.write_text(f"#!/bin/sh\n[ \"$1\" = usage ] && [ \"$2\" = --json ] && printf '%s\\n' '{cli_json}'\n")
        cli.chmod(0o755)
        result = self.fetch({"ANTIGRAVITY_CLI": str(cli)})
        self.assertEqual(result["status"], "ok", result)
        self.assertEqual(result["source"], "cli")
        self.assertFalse(result.get("stale", False))
        self.assertEqual(
            [(e["name"], e["percentUsed"]) for e in result["entries"]],
            [
                ("Gemini - 5 hour limit", 6),
                ("Gemini - Weekly limit", 23),
                ("Claude & GPT - 5 hour limit", 0),
                ("Claude & GPT - Weekly limit", 45),
            ],
        )
        self.assertEqual(FakeGoogle.quota_auth, [])

    def test_cli_failure_falls_back_to_api(self) -> None:
        cli = self.bin / "fake-agy"
        cli.write_text("#!/bin/sh\nexit 1\n")
        cli.chmod(0o755)
        self.write_keyring(time.time() + 3600)
        FakeGoogle.valid_token = "old-access"
        result = self.fetch({"ANTIGRAVITY_CLI": str(cli)})
        self.assertEqual(result["status"], "ok", result)
        self.assertEqual(result["source"], "api")

    def test_unified_keyring_entry_is_refreshed_in_place(self) -> None:
        kr_dir = Path(self.tmp.name) / "kr"
        kr_dir.mkdir()
        unified = kr_dir / "antigravity-unified.json"
        expiry = datetime.fromtimestamp(time.time() - 3600, UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
        unified.write_text(
            json.dumps(
                {
                    "token": {
                        "access_token": "old-access",
                        "token_type": "Bearer",
                        "refresh_token": "old-refresh",
                        "expiry": expiry,
                    },
                    "auth_method": "consumer",
                    "id_token_email": "x@example.com",
                    "unified": True,
                }
            )
        )
        result = self.fetch({"FAKE_KEYRING_DIR": str(kr_dir)})
        self.assertEqual(result["status"], "ok", result)
        updated = json.loads(unified.read_text())
        self.assertEqual(updated["token"]["access_token"], "new-access")
        self.assertTrue(updated["unified"])
        self.assertFalse((kr_dir / "antigravity.json").exists())

    def test_unwindowed_full_model_stubs_are_ignored(self) -> None:
        self.write_keyring(time.time() + 3600)
        FakeGoogle.valid_token = "old-access"
        FakeGoogle.quota_response = {
            "groups": [
                {
                    "buckets": [
                        {"bucketId": "gemini-4-carbon-medium", "remainingFraction": 1},
                        {"bucketId": "claude-opus-5-5-max", "remainingFraction": 1},
                    ]
                }
            ]
        }
        result = self.fetch()
        self.assertEqual(result["status"], "error", result)


if __name__ == "__main__":
    unittest.main()
