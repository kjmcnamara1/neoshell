#!/usr/bin/env bash
# Install the neoshell greeter + lockscreen PAM file (spec §8.11). Needs root:
#   sudo greeter/install.sh [niri|umbriel] [--dry-run]
#                                        install (backs up everything it replaces); the
#                                        compositor the greeter runs in defaults to umbriel
#                                        when it is installed, else niri. --dry-run prints
#                                        every change and touches nothing.
#   sudo greeter/install.sh --rollback   restore the previous greetd command
# Changes, each printed before it happens:
#   /usr/share/neoshell/{shell,helpers,themes}   copy of this tree (greeter runs it), unless
#                                                the neoshell package installed it
#   /etc/greetd/neoshell/niri.kdl                greeter/niri.kdl (checked with niri validate), or
#   /etc/greetd/neoshell/umbriel.toml            greeter/umbriel.toml (umbriel config validate)
#   /etc/pam.d/neoshell                          greeter/pam-neoshell (lockscreen PAM)
#   /var/lib/neoshell-greeter                    owned by you (`nsh greeter sync` writes it)
#   /var/cache/neoshell-greeter                  owned by the greeter user (last user/session)
#   /etc/greetd/config.toml                      [default_session] command swapped, after a
#                                                copy to /etc/greetd/config.toml.bak
# Replaced files are also copied to /var/backups/neoshell-greeter/<time>/.
# Rollback puts the saved command line back (from /etc/greetd/neoshell/previous-command,
# else config.toml.bak); the other files stay (the lockscreen needs the PAM file).
set -euo pipefail

repo=$(cd "$(dirname "$(realpath "$0")")/.." && pwd)
dry=0 rollback=0 compositor=""
for a in "$@"; do
    case "$a" in
    niri | umbriel) compositor=$a ;;
    --dry-run) dry=1 ;;
    --rollback) rollback=1 ;;
    -h | --help)
        sed -n '2,21p' "$0"
        exit 0
        ;;
    *)
        echo "unknown option: $a" >&2
        exit 2
        ;;
    esac
done

greetd_cfg=${NEOSHELL_GREETD_CONFIG:-/etc/greetd/config.toml}
etc_dir=${NEOSHELL_GREETER_ETC:-/etc/greetd/neoshell}
share_dir=${NEOSHELL_GREETER_SHARE:-/usr/share/neoshell}
pam_file=${NEOSHELL_PAM_FILE:-/etc/pam.d/neoshell}
lib_dir=${NEOSHELL_GREETER_LIB:-/var/lib/neoshell-greeter}
cache_dir=${NEOSHELL_GREETER_CACHE:-/var/cache/neoshell-greeter}
backup_dir=${NEOSHELL_GREETER_BACKUP:-/var/backups/neoshell-greeter}/$(date +%Y%m%d-%H%M%S)
owner=${SUDO_USER:-}
if [ -z "$compositor" ]; then
    if command -v umbriel >/dev/null; then compositor=umbriel; else compositor=niri; fi
fi
case $compositor in
niri) greeter_cfg=niri.kdl validate=(niri validate -c) ;;
umbriel) greeter_cfg=umbriel.toml validate=(umbriel config validate -c) ;;
esac
new_cmd="$compositor -c $etc_dir/$greeter_cfg"

say() { printf '%s %s\n' "$([ $dry = 1 ] && echo '[dry-run]' || echo '>>')" "$*"; }
run() {
    say "$*"
    [ $dry = 1 ] || "$@"
}
backup() { # file
    [ -e "$1" ] || return 0
    run mkdir -p "$backup_dir$(dirname "$1")"
    run cp -a "$1" "$backup_dir$1"
}

# NEOSHELL_INSTALL_NONROOT=1: tests only, with every path above pointed at scratch.
if [ $dry = 0 ] && [ "$(id -u)" != 0 ] && [ "${NEOSHELL_INSTALL_NONROOT:-}" != 1 ]; then
    echo "needs root: sudo $0 $* (or --dry-run to only print)" >&2
    exit 1
fi
[ -f "$greetd_cfg" ] || {
    echo "no $greetd_cfg: is greetd installed?" >&2
    exit 1
}
greeter_user=$(sed -n 's/^[[:space:]]*user[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' "$greetd_cfg" | head -n1)
greeter_user=${greeter_user:-greeter}
current_cmd=$(sed -n 's/^[[:space:]]*command[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$greetd_cfg" | head -n1)

swap_command() { # TOML value (already quoted)
    local value=$1
    say "set [default_session] command = $value in $greetd_cfg"
    [ $dry = 1 ] && return 0
    local tmp
    tmp=$(mktemp "$greetd_cfg.XXXXXX")
    awk -v v="$value" '
        /^\[/ { sect = $0 }
        sect == "[default_session]" && /^[[:space:]]*command[[:space:]]*=/ && !done { print "command = " v; done = 1; next }
        { print }
    ' "$greetd_cfg" >"$tmp"
    chmod --reference="$greetd_cfg" "$tmp"
    mv "$tmp" "$greetd_cfg"
}

if [ $rollback = 0 ] && ! command -v "$compositor" >/dev/null; then
    echo "$compositor is not installed" >&2
    exit 1
fi

if [ $rollback = 1 ]; then
    if [ -f "$etc_dir/previous-command" ]; then
        prev=$(cat "$etc_dir/previous-command")
    elif [ -f "$greetd_cfg.bak" ]; then
        prev=$(sed -n 's/^[[:space:]]*command[[:space:]]*=[[:space:]]*\(.*\)$/\1/p' "$greetd_cfg.bak" | head -n1)
    else
        echo "nothing to roll back to: no $etc_dir/previous-command or $greetd_cfg.bak" >&2
        exit 1
    fi
    backup "$greetd_cfg"
    swap_command "$prev"
    say "rolled back; restart greetd to use it (logs you out): systemctl restart greetd"
    say "left in place: $share_dir $etc_dir $pam_file $lib_dir $cache_dir"
    exit 0
fi

[ -n "$owner" ] || {
    echo "run through sudo so $lib_dir can be owned by you (SUDO_USER is empty)" >&2
    exit 1
}
id "$greeter_user" >/dev/null || {
    echo "greeter user $greeter_user does not exist" >&2
    exit 1
}

# 1. shell tree (the neoshell package already installs it there)
if pacman -Qqo "$share_dir/shell/shell.qml" >/dev/null 2>&1; then
    say "$share_dir comes from the neoshell package: not copied"
else
    for d in shell helpers themes; do
        backup "$share_dir/$d"
        run rm -rf "${share_dir:?}/$d"
        run mkdir -p "$share_dir"
        run cp -r "$repo/$d" "$share_dir/$d"
    done
    run chmod -R a+rX "$share_dir"
fi

# 2. synced + cache dirs (placeholder outputs.kdl: niri refuses a missing include)
run install -d -m 0755 -o "$owner" "$lib_dir"
if [ ! -e "$lib_dir/outputs.kdl" ]; then
    say "write $lib_dir/outputs.kdl (placeholder until nsh greeter sync)"
    [ $dry = 1 ] || {
        echo '// Placeholder: run nsh greeter sync.' >"$lib_dir/outputs.kdl"
        chown "$owner" "$lib_dir/outputs.kdl"
    }
fi
run install -d -m 0700 -o "$greeter_user" "$cache_dir"

# 3. greeter compositor config, validated before greetd can use it
say "greeter compositor: $compositor"
backup "$etc_dir/$greeter_cfg"
run install -D -m 0644 "$repo/greeter/$greeter_cfg" "$etc_dir/$greeter_cfg"
if [ $dry = 0 ]; then
    "${validate[@]}" "$etc_dir/$greeter_cfg" || {
        echo "$compositor config validation failed; greetd config untouched" >&2
        exit 1
    }
fi

# 4. lockscreen PAM
backup "$pam_file"
run install -D -m 0644 "$repo/greeter/pam-neoshell" "$pam_file"

# 5. greetd command swap (last: everything it needs exists now)
if [ "$current_cmd" = "\"$new_cmd\"" ]; then
    say "greetd already runs the neoshell greeter"
else
    backup "$greetd_cfg"
    # Switching compositor keeps the pre-neoshell command as the rollback target.
    case $current_cmd in
    *"$etc_dir/"*) say "switch the greeter from: $current_cmd" ;;
    *)
        run cp -a "$greetd_cfg" "$greetd_cfg.bak"
        say "save previous command to $etc_dir/previous-command: $current_cmd"
        [ $dry = 1 ] || printf '%s\n' "$current_cmd" >"$etc_dir/previous-command"
        ;;
    esac
    swap_command "\"$new_cmd\""
fi

say "done. Next: as $owner run \`nsh greeter sync\`, then test with \`mise run greeter:mock\`;"
say "the new greeter starts at the next greetd restart (logs you out): systemctl restart greetd"
say "undo: sudo $0 --rollback"
