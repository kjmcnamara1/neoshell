#!/usr/bin/env bash
# Lint guard (spec §3.1): lockscreen, greeter and the shared auth UI run where
# mise does not (greeter as user `greeter` from /usr/share/neoshell), so they
# must not start a Process or call a mise-provided binary. Tools are read from
# mise.toml [tools]; mise itself is forbidden too.
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo" || exit 1

files=(shell/greeter.qml shell/components/Auth*.qml shell/components/PamAuth.qml
    shell/components/auth.js shell/components/authnav.js
    shell/modules/lock/* shell/modules/greeter/*)

# Binary names mise installs: "github:owner/Name" -> name (lowercase), plain keys as is.
mapfile -t tools < <(sed -n '/^\[tools\]/,/^\[/p' mise.toml | grep -E '^"?[A-Za-z0-9:_/.-]+"? *=' |
    sed -E 's/^"?([^" =]+)"? *=.*/\1/; s#.*/##; s/^github://' | tr '[:upper:]' '[:lower:]' | sort -u)
tools+=(mise)

fails=0
for f in "${files[@]}"; do
    [ -e "$f" ] || continue
    # (Power actions use execDetached with fixed systemctl/niri argv: allowed.)
    bad=$(grep -nE '^\s*Process\s*\{' "$f" || true)
    if [ -n "$bad" ]; then
        echo "FAIL $f starts a Process:"
        echo "$bad" | sed 's/^/    /'
        fails=$((fails + 1))
    fi
    for t in "${tools[@]}"; do
        hit=$(grep -niE "[\"'\`/ ]${t}[\"' ]" "$f" | grep -viE '^\s*[0-9]+:\s*//' || true)
        if [ -n "$hit" ]; then
            echo "FAIL $f mentions mise tool '$t':"
            echo "$hit" | sed 's/^/    /'
            fails=$((fails + 1))
        fi
    done
done

# The guard must actually see the tools it guards against.
for t in shellcheck ruff mise; do
    printf '%s\n' "${tools[@]}" | grep -qx "$t" || {
        echo "FAIL tool list lacks $t (mise.toml parse broke)"
        fails=$((fails + 1))
    }
done

# And it must catch a violation.
probe=$(mktemp -d)
trap 'rm -rf "$probe"' EXIT
printf 'Item {\n    Process {\n        command: ["cliphist", "list"]\n    }\n}\n' >"$probe/Bad.qml"
if ! grep -qE '^\s*Process\s*\{' "$probe/Bad.qml" || ! grep -qiE "[\"'\`/ ]cliphist[\"' ]" "$probe/Bad.qml"; then
    echo "FAIL guard patterns miss a known violation"
    fails=$((fails + 1))
fi

[ "$fails" -eq 0 ] && echo "ok   auth/lock/greeter: no Process, no mise tools (${tools[*]})"
exit $((fails > 0))
