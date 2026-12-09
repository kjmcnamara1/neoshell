#!/usr/bin/env bash
# dev/git-hooks/commit-msg accepts Conventional Commits and rejects anything else.
set -uo pipefail

hook="$(cd "$(dirname "$0")/.." && pwd)/dev/git-hooks/commit-msg"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0

check() { # expected exit, message
    printf '%s\n' "$2" >"$tmp/msg"
    "$hook" "$tmp/msg" 2>/dev/null
    local got=$?
    if [ "$got" != "$1" ]; then
        echo "FAIL commit-msg exit $got (want $1): $2"
        fails=$((fails + 1))
    fi
}

check 0 "feat(launcher): open vertically centred"
check 0 "fix: crash on empty config"
check 0 "feat(api)!: drop the old IPC names"
check 0 "chore: release v0.1.0"
check 0 "Merge branch 'm6'"
check 0 "fixup! feat: x"
check 0 "# comment line
docs: from a template"
check 1 "added a thing"
check 1 "feat:missing space"
check 1 "Feat: capitalised type"
check 1 "merge(m5): wallpaper"
check 1 ""

[ $fails = 0 ] && echo "ok   commit-msg"
exit $fails
