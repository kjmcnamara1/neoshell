#!/usr/bin/env bash
# Tests for bin/nsh subcommands that work without a running shell.
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
nsh="$repo/bin/nsh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0

check() { # name, expected exit, command...
    local name=$1 want=$2
    shift 2
    local out code
    out=$("$@" 2>&1)
    code=$?
    if [ "$code" != "$want" ]; then
        echo "FAIL $name: exit $code (want $want)"
        echo "$out" | sed 's/^/    /'
        fails=$((fails + 1))
    else
        echo "ok   $name"
    fi
    LAST_OUT=$out
}

contains() { # name, needle
    if [[ $LAST_OUT != *"$2"* ]]; then
        echo "FAIL $1: output lacks '$2'"
        echo "$LAST_OUT" | sed 's/^/    /'
        fails=$((fails + 1))
    else
        echo "ok   $1"
    fi
}

export NEOSHELL_CONFIG_DIR="$tmp/cfg"
mkdir -p "$NEOSHELL_CONFIG_DIR"

check "help" 0 "$nsh" help
contains "help lists config" "config check"

check "config check: no file is fine" 0 "$nsh" config check

printf '[glass]\nalpha = 0.3\n' >"$NEOSHELL_CONFIG_DIR/config.toml"
check "config check: good file" 0 "$nsh" config check

printf '[glass]\nalpha = "x"\n' >"$NEOSHELL_CONFIG_DIR/config.toml"
check "config check: bad type" 1 "$nsh" config check
contains "config check names the key" "glass.alpha"

printf '[glass]\nalhpa = 0.3\n' >"$NEOSHELL_CONFIG_DIR/config.toml"
check "config check: unknown key warns" 0 "$nsh" config check
contains "warning shown" "glass.alhpa"

check "config path" 0 "$nsh" config path
contains "config path value" "$NEOSHELL_CONFIG_DIR/config.toml"

check "install user dry-run" 0 "$nsh" install user --dry-run
contains "unit runs by real path" "qs -p $repo/shell/shell.qml -n"
contains "unit uses mise exec" "/usr/bin/mise exec -C $repo --"
contains "unit part of session" "PartOf=graphical-session.target"

check "unknown subcommand with no shell running fails" 1 env NEOSHELL_SHELL="$tmp/none/shell.qml" "$nsh" nosuchtarget fn

[ "$fails" -eq 0 ] || {
    echo "$fails failure(s)"
    exit 1
}
