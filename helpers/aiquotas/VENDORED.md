# Vendored: dms-ai-quotas (Claude, Antigravity and OpenCode providers)

- Upstream: https://github.com/agneswd/dms-ai-quotas
- Commit: 19e997da9da8f523c6d92fa72af799fcb84b59bf
- License: MIT (`LICENSE`, unchanged)
- Taken from the installed DMS plugin (`~/.config/DankMaterialShell/plugins/aiQuotas/`):
  `fetch-usage.sh`, `providers/lib.sh`, `providers/claude.sh`,
  `providers/antigravity.sh`, `providers/opencode.sh`, `antigravity-statusline.sh`,
  `LICENSE`.
  Plus `assets/{claude,antigravity,opencode}-logo.svg` (provider logos
  in the bar's AI popup). Nothing else (no QML, no other providers).

## Local patches

1. Cache path: `$XDG_CACHE_HOME/dms-ai-quotas/usage.json` →
   `$XDG_CACHE_HOME/neoshell/ai-quotas/usage.json` (default of `CACHE_FILE`, and its
   comment).
2. Provider list: `providers="claude codex copilot …"` →
   `providers="claude antigravity opencode"`, since only those providers are vendored.
3. `providers/antigravity.sh` and `antigravity-statusline.sh`: the default state dir
   `$XDG_CACHE_HOME/dms-ai-quotas` → `$XDG_CACHE_HOME/neoshell/ai-quotas`.

4. `providers/claude.sh` (marked `neoshell:`): `claude_refresh_login` renews an
   expired access token through `platform.claude.com/v1/oauth/token` (Claude Code's
   client id, `refresh_token` grant) and writes the rotated tokens back to
   `.credentials.json` (atomic rename, under a `flock`, only if the file still holds
   the spent refresh token). A stored login error is ignored once the credentials
   file is newer than it. `CLAUDE_OAUTH_TOKEN_URL` and `CLAUDE_USAGE_URL` override
   the endpoints (tests: `tests/test_aiquotas_claude.py`).

5. `providers/antigravity.sh` (marked `neoshell:`): `antigravity_refresh_login`
   renews an expired agy access token through `oauth2.googleapis.com/token`
   (agy's public installed-app OAuth client, `refresh_token` grant) and writes
   the new access token back to the keyring entry (under a `flock`, only if the
   entry still holds the spent refresh token), so the quota shows without
   starting agy. Google does not rotate the refresh token; a replacement is
   kept if one comes back. `ANTIGRAVITY_OAUTH_TOKEN_URL` and
   `ANTIGRAVITY_QUOTA_HOSTS` override the endpoints (tests:
   `tests/test_aiquotas_antigravity.py`, with a fake `secret-tool`).

6. `providers/antigravity.sh` (marked `neoshell:`): `antigravity_poll_cli`
   runs `agy usage --json` first (unless `ANTIGRAVITY_QUOTA_HOSTS` overrides
   the API endpoints or `ANTIGRAVITY_CLI=""`), because agy 1.6+ moved to the
   `antigravity-unified` keyring entry and `retrieveUserQuotaSummary` returns
   unwindowed `remainingFraction: 1` per-model stubs for those accounts. The
   API path now tries `username antigravity-unified` before `antigravity`
   (writing back to the entry it read) and skips unwindowed
   `remainingFraction: 1` stubs with no `resetTime`. `ANTIGRAVITY_CLI` and
   `ANTIGRAVITY_CLI_TIMEOUT` override the binary and timeout.

`providers/lib.sh`, `providers/opencode.sh` and `LICENSE` are byte-identical to upstream.
Don't reformat these files; they are `#!/bin/sh` / sourced, so the shebang-based
shellcheck/shfmt in `mise run lint`/`fmt` doesn't pick them up.

## How neoshell runs it

`shell/services/Ai.qml` runs `sh fetch-usage.sh` with
`CLAUDE_FALLBACK_STATE_FILE`, `ANTIGRAVITY_STATE_FILE` and `ANTIGRAVITY_USAGE_FILE`
under `$XDG_CACHE_HOME/neoshell/ai-quotas/` (the providers' own env overrides), so
neoshell's API poll state never writes into DMS's `dms-ai-quotas` directory, and
`AIQ_<ID>_ENABLED` from `[ai] providers`. `CLAUDE_USAGE_FILE` keeps its upstream default: claude.sh
only reads that file (the Claude Code status-line snapshot), and it is the freshest
source while that status line is installed.

antigravity.sh reads agy's keyring token (`secret-tool`), renews it from the
entry's refresh token once it expires (patch 5), or uses a T3 Code sign-in, and
asks Google's quota endpoint the way agy does. When that is refused, it falls back to
the snapshot `antigravity-statusline.sh` saves on each agy turn; to use it, set the
script as agy's status line in `~/.gemini/antigravity-cli/settings.json`:
`"statusLine": {"type": "command", "command": "sh <repo>/helpers/aiquotas/antigravity-statusline.sh", "enabled": true}`.

Output and credentials are data: never log them.
