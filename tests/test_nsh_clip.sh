#!/usr/bin/env bash
# Tests for helpers/nsh-clip-store and helpers/nsh-clip with stub wl-paste,
# wl-copy, wtype and cliphist on PATH (they log their argv and stdin).
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0

mkdir -p "$tmp/bin"
log="$tmp/log"
# cliphist stub: logs argv + stdin; `list` prints $tmp/list; `decode` prints "data-<id>".
cat >"$tmp/bin/cliphist" <<EOF
#!/usr/bin/env bash
in=""
case " \$* " in *" store "* | *" delete "*) in=\$(cat) ;; esac
printf 'cliphist %s | %s\n' "\$*" "\$in" >>"$log"
case " \$* " in
*" list "*) cat "$tmp/list" 2>/dev/null || true ;;
*" decode "*) printf 'data-%s' "\${@: -1}" ;;
esac
EOF
# wl-paste stub: --list-types prints $tmp/types.
cat >"$tmp/bin/wl-paste" <<EOF
#!/usr/bin/env bash
[ "\$1" = --list-types ] && cat "$tmp/types"
EOF
cat >"$tmp/bin/wl-copy" <<EOF
#!/usr/bin/env bash
printf 'wl-copy | %s\n' "\$(cat)" >>"$log"
EOF
cat >"$tmp/bin/wtype" <<EOF
#!/usr/bin/env bash
printf 'wtype %s\n' "\$*" >>"$log"
EOF
chmod +x "$tmp/bin"/*
export PATH="$tmp/bin:$PATH" NSH_CLIP_PASTE_DELAY=0
unset NSH_CLIPHIST NSH_CLIP_DB NSH_CLIP_MAX NSH_CLIP_THUMBS

expect() { # name, expected log
    local got
    got=$(cat "$log" 2>/dev/null)
    if [ "$got" != "$2" ]; then
        echo "FAIL $1"
        echo "    want: $2" | sed 's/^/    /'
        echo "    got:  $got" | sed 's/^/    /'
        fails=$((fails + 1))
    else
        echo "ok   $1"
    fi
    rm -f "$log"
}

printf 'text/plain\nUTF8_STRING\n' >"$tmp/types"
printf 'hello' | "$repo/helpers/nsh-clip-store"
expect "store: plain text goes to cliphist with the default limit" "cliphist -max-items 750 store | hello"

printf 'text/plain\nx-kde-passwordManagerHint\n' >"$tmp/types"
printf 'hunter2' | "$repo/helpers/nsh-clip-store"
expect "store: password-manager selections are discarded" ""

printf 'image/png\n' >"$tmp/types"
printf 'PNG' | NSH_CLIP_DB="$tmp/db" NSH_CLIP_MAX=5 NSH_CLIPHIST="$tmp/bin/cliphist" "$repo/helpers/nsh-clip-store"
expect "store: db path, limit and binary from env" "cliphist -db-path $tmp/db -max-items 5 store | PNG"

printf 'text/plain\n' >"$tmp/types"
printf 'old' | NSH_CLIP_SKIP_UNTIL=$(($(date +%s%3N) + 60000)) "$repo/helpers/nsh-clip-store"
expect "store: the selection present when the watcher starts is skipped" ""
printf 'new' | NSH_CLIP_SKIP_UNTIL=$(($(date +%s%3N) - 1)) "$repo/helpers/nsh-clip-store"
expect "store: later selections are stored" "cliphist -max-items 750 store | new"

printf '2\thello\n' >"$tmp/list"
out=$(NSH_CLIP_DB="$tmp/db" "$repo/helpers/nsh-clip" list)
[ "$out" = "$(printf '2\thello')" ] || {
    echo "FAIL list output: $out"
    fails=$((fails + 1))
}
expect "list" "cliphist -db-path $tmp/db list | "

"$repo/helpers/nsh-clip" copy 7
expect "copy decodes into wl-copy" "cliphist decode 7 | 
wl-copy | data-7"

"$repo/helpers/nsh-clip" paste 7
expect "paste copies, then Ctrl+V" "cliphist decode 7 | 
wl-copy | data-7
wtype -M ctrl v -m ctrl"

out=$("$repo/helpers/nsh-clip" delete 2)
expect "delete feeds the id line, then lists" "cliphist delete | 2	
cliphist list | "
[ "$out" = "$(printf '2\thello')" ] || {
    echo "FAIL delete prints the new list: $out"
    fails=$((fails + 1))
}

mkdir -p "$tmp/thumbs"
touch "$tmp/thumbs/old.png"
NSH_CLIP_THUMBS="$tmp/thumbs" "$repo/helpers/nsh-clip" wipe >/dev/null
expect "wipe" "cliphist wipe | 
cliphist list | "
[ ! -e "$tmp/thumbs" ] || {
    echo "FAIL wipe removes thumbnails"
    fails=$((fails + 1))
}

"$repo/helpers/nsh-clip" thumb 3 "$tmp/t/3.png"
rm -f "$log"
if [ "$(cat "$tmp/t/3.png")" = data-3 ] && [ ! -e "$tmp/t/3.png.tmp" ]; then
    echo "ok   thumb decodes to the file"
else
    echo "FAIL thumb"
    fails=$((fails + 1))
fi

for bad in "copy" "copy 1;rm" "delete -1" "thumb x f"; do
    # shellcheck disable=SC2086 # split on purpose
    if "$repo/helpers/nsh-clip" $bad 2>/dev/null; then
        echo "FAIL rejects '$bad'"
        fails=$((fails + 1))
    fi
done
expect "bad ids never reach cliphist" ""

[ "$fails" -eq 0 ] || {
    echo "$fails failure(s)"
    exit 1
}
