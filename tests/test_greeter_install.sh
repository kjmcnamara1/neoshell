#!/usr/bin/env bash
# greeter/install.sh and templates, on scratch copies only (never /etc).
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0
fail() {
    echo "FAIL $1"
    fails=$((fails + 1))
}
check() { # name, then a command that must succeed
    local name=$1
    shift
    if "$@" >/dev/null 2>&1; then echo "ok   $name"; else fail "$name"; fi
}

dms='"/usr/bin/dms-greeter --command niri -C /etc/greetd/niri/config.kdl"'
cat >"$tmp/config.toml" <<TOML
[terminal]
vt = 1

[default_session]
command = $dms
user = "greeter"
TOML
export NEOSHELL_GREETD_CONFIG=$tmp/config.toml NEOSHELL_GREETER_ETC=$tmp/etc \
    NEOSHELL_GREETER_SHARE=$tmp/share NEOSHELL_PAM_FILE=$tmp/pam/neoshell \
    NEOSHELL_GREETER_LIB=$tmp/lib NEOSHELL_GREETER_CACHE=$tmp/cache NEOSHELL_GREETER_BACKUP=$tmp/backup

# dry run: prints the swap, writes nothing
before=$(find "$tmp" | sort)
for c in niri umbriel; do
    command -v $c >/dev/null || continue
    out=$(SUDO_USER=$USER "$repo/greeter/install.sh" $c --dry-run 2>&1)
    want='set [default_session] command = "'$c' -c '"$tmp"'/etc/'$c'.'
    check "dry-run $c prints the command swap" grep -qF "$want" <<<"$out"
done
if command -v umbriel >/dev/null; then
    out=$(SUDO_USER=$USER "$repo/greeter/install.sh" --dry-run 2>&1)
    check "dry-run defaults to umbriel when installed" grep -qF 'command = "umbriel -c' <<<"$out"
fi
check "dry-run writes nothing" test "$(find "$tmp" | sort)" = "$before"
# a PATH with every tool install.sh needs except the compositors
mkdir -p "$tmp/bin"
for t in dirname realpath date id sed head cat; do ln -s "$(command -v $t)" "$tmp/bin/$t"; done
out=$(SUDO_USER=$USER PATH="$tmp/bin" "$BASH" "$repo/greeter/install.sh" umbriel --dry-run 2>&1)
check "refuses a compositor that is not installed" grep -qx 'umbriel is not installed' <<<"$out"
rm -rf "${tmp:?}/bin"

# rollback restores the saved command (non-root test mode, scratch paths)
mkdir -p "$tmp/etc"
printf '%s\n' "$dms" >"$tmp/etc/previous-command"
sed -i 's|^command = .*|command = "niri -c /x/niri.kdl"|' "$tmp/config.toml"
NEOSHELL_INSTALL_NONROOT=1 "$repo/greeter/install.sh" --rollback >/dev/null 2>&1
check "rollback restores the previous command" grep -qxF "command = $dms" "$tmp/config.toml"
check "rollback keeps the other lines" grep -qx 'user = "greeter"' "$tmp/config.toml"
check "rollback keeps the other tables" grep -qx 'vt = 1' "$tmp/config.toml"
check "rollback backs up first" compgen -G "$tmp/backup/*$tmp/config.toml"

# refuses without root outside test mode
SUDO_USER=$USER "$repo/greeter/install.sh" >/dev/null 2>&1
check "refuses without root" test $? = 1

# the greeter niri config validates (include pointed at a placeholder)
echo '// placeholder' >"$tmp/outputs.kdl"
sed "s|/var/lib/neoshell-greeter/outputs.kdl|$tmp/outputs.kdl|" "$repo/greeter/niri.kdl" >"$tmp/niri.kdl"
if command -v niri >/dev/null; then
    check "greeter/niri.kdl validates" niri validate -c "$tmp/niri.kdl"
fi
if command -v umbriel >/dev/null; then
    check "greeter/umbriel.toml validates" umbriel config validate -c "$repo/greeter/umbriel.toml"
fi
check "pam file includes login" grep -q '^auth[[:space:]]*include[[:space:]]*login' "$repo/greeter/pam-neoshell"

exit $((fails > 0))
