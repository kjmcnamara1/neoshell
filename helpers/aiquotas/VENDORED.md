# Vendored: dms-ai-quotas (Claude provider only)

- Upstream: https://github.com/agneswd/dms-ai-quotas
- Commit: 19e997da9da8f523c6d92fa72af799fcb84b59bf
- License: MIT (`LICENSE`, unchanged)
- Taken from the installed DMS plugin (`~/.config/DankMaterialShell/plugins/aiQuotas/`):
  `fetch-usage.sh`, `providers/lib.sh`, `providers/claude.sh`, `LICENSE`.
  Plus `assets/claude-logo.svg` (provider logo in the bar's AI popup).
  Nothing else (no QML, no other providers, no status-line script).

## Local patches (`fetch-usage.sh` only)

1. Cache path: `$XDG_CACHE_HOME/dms-ai-quotas/usage.json` →
   `$XDG_CACHE_HOME/neoshell/ai-quotas/usage.json` (default of `CACHE_FILE`, and its
   comment).
2. Provider list: `providers="claude codex copilot …"` → `providers="claude"`, since
   only `providers/claude.sh` is vendored.

`providers/lib.sh`, `providers/claude.sh` and `LICENSE` are byte-identical to upstream.
Don't reformat these files; they are `#!/bin/sh` / sourced, so the shebang-based
shellcheck/shfmt in `mise run lint`/`fmt` doesn't pick them up.

## How neoshell runs it

`shell/services/Ai.qml` runs `sh fetch-usage.sh` with
`CLAUDE_FALLBACK_STATE_FILE=$XDG_CACHE_HOME/neoshell/ai-quotas/claude-fallback.json`
(claude.sh's own env override), so neoshell's API poll state never writes into DMS's
`dms-ai-quotas` directory. `CLAUDE_USAGE_FILE` keeps its upstream default: claude.sh
only reads that file (the Claude Code status-line snapshot), and it is the freshest
source while that status line is installed.

Output and credentials are data: never log them.
