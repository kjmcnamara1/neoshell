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
contains "unit runs qs directly" "ExecStart=/usr/bin/qs -p"
contains "unit part of session" "PartOf=graphical-session.target"

# No display at all (and none from systemd --user): qs must not reach the live
# session's shell, which it would for a missing -p path.
mkdir -p "$tmp/nodisplay"
printf '#!/bin/sh\n' >"$tmp/nodisplay/systemctl"
chmod +x "$tmp/nodisplay/systemctl"
check "unknown subcommand with no shell running fails" 1 env -u WAYLAND_DISPLAY PATH="$tmp/nodisplay:$PATH" XDG_RUNTIME_DIR="$tmp/nodisplay" NEOSHELL_SHELL="$tmp/none/shell.qml" "$nsh" nosuchtarget fn

# Passthrough to a running shell, with a stub qs that records its argv and
# reports an instance only for the -p path in $FAKE_RUNNING (`qs -p PATH list`).
mkdir -p "$tmp/bin"
cat >"$tmp/bin/qs" <<'EOF'
#!/usr/bin/env bash
case " $* " in
*" list "*)
    [ "${2:-}" = "${FAKE_RUNNING:-}" ] && echo "Instance stub:"
    ;;
*) printf '<%s>' "$@"; echo ;;
esac
EOF
chmod +x "$tmp/bin/qs"
check "passthrough calls qs ipc call" 0 env PATH="$tmp/bin:$PATH" NEOSHELL_SHELL=/x/shell.qml FAKE_RUNNING=/x/shell.qml "$nsh" wallpaper set "/a b.png"
contains "argv preserved" "<-p></x/shell.qml><ipc><call><--><wallpaper><set></a b.png>"
check "function named show passes through" 0 env PATH="$tmp/bin:$PATH" NEOSHELL_SHELL=/x/shell.qml FAKE_RUNNING=/x/shell.qml "$nsh" osd show volume 0.5
contains "show argv after --" "<ipc><call><--><osd><show><volume><0.5>"
check "ipc show passthrough" 0 env PATH="$tmp/bin:$PATH" NEOSHELL_SHELL=/x/shell.qml FAKE_RUNNING=/x/shell.qml "$nsh" ipc show
contains "ipc show argv" "<-p></x/shell.qml><ipc><show>"
# Unpinned: own shell preferred, else fall back to the packaged install.
check "own shell preferred when running" 0 env PATH="$tmp/bin:$PATH" FAKE_RUNNING="$repo/shell/shell.qml" "$nsh" wallpaper set /a.png
contains "own shell argv" "<-p><$repo/shell/shell.qml><ipc><call><--><wallpaper><set></a.png>"
check "falls back to packaged shell" 0 env PATH="$tmp/bin:$PATH" FAKE_RUNNING=/usr/share/neoshell/shell/shell.qml "$nsh" wallpaper set /a.png
contains "fallback argv" "<-p></usr/share/neoshell/shell/shell.qml><ipc><call><--><wallpaper><set></a.png>"
check "target without function is usage error" 1 env PATH="$tmp/bin:$PATH" "$nsh" demo

[ "$fails" -eq 0 ] || {
    echo "$fails failure(s)"
    exit 1
}
