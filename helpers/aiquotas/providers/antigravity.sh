# Antigravity agent and model quotas. The newer of two snapshots wins:
#
#   cli     `agy usage --json`, which owns agy's keyring login, token refresh
#           and backend routing (returns the 5h and weekly pool buckets).
#   api     POST retrieveUserQuotaSummary on daily-cloudcode-pa.googleapis.com, then
#           cloudcode-pa.googleapis.com. The daily host meters personal accounts, so
#           its value for a bucket wins. Google answers only agy, so the request sends
#           the agy User-Agent. Asked at most once a minute, or on a forced refresh.
#   native  The snapshot that antigravity-statusline.sh writes on each agy turn
#           ($ANTIGRAVITY_USAGE_FILE), for setups without a usable token.
#
# The access token comes from the agy keyring entry (antigravity-unified on
# agy 1.6+, or legacy antigravity) while it is valid; when it expires this
# module renews it from the entry's refresh token (see
# antigravity_refresh_login). Otherwise it comes from a T3 Code Antigravity
# sign-in (~/.t3/userdata/providers/antigravity/*/antigravity-acp/acp_token.json),
# which carries its own OAuth client, so this module renews a token from it in
# memory.
#
# Env: ANTIGRAVITY_USAGE_FILE, ANTIGRAVITY_STATE_FILE,
# ANTIGRAVITY_CLI, ANTIGRAVITY_CLI_TIMEOUT (agy usage override; "" disables),
# ANTIGRAVITY_OAUTH_TOKEN_URL, ANTIGRAVITY_QUOTA_HOSTS (endpoint overrides),
# ANTIGRAVITY_CLIENT_ID, ANTIGRAVITY_CLIENT_SECRET (OAuth client override)

# jq: one bucket {bucketId, window?, remainingFraction, resetAt} to an entry. The
# name comes from the bucket ID, so the API and the status line agree.
ANTIGRAVITY_JQ_ENTRY='
def clamp_pct01: if . < 0 then 0 elif . > 1 then 1 else . end;
def family_rank:
    if . == "Gemini" then 0 elif . == "Gemini Argon" then 1
    elif . == "Gemini Carbon" then 2 elif . == "Claude & GPT" then 3 else 4 end;
def bucket_entry:
    .bucketId as $id
    | (.window // ($id | capture("-(?<w>5h|weekly)$").w) // "") as $window
    | (if ($id | startswith("gemini-argon-")) then "Gemini Argon"
       elif ($id | startswith("gemini-carbon-")) then "Gemini Carbon"
       elif ($id | startswith("gemini-")) then "Gemini"
       elif ($id | startswith("3p-")) then "Claude & GPT"
       else ($id | sub("-(5h|weekly)$"; "") | gsub("[-_]"; " ")) end) as $family
    | {
        name: ($family + " - "
            + (if $window == "5h" then "5 hour limit" elif $window == "weekly" then "Weekly limit" else "Limit" end)),
        percentUsed: ((1 - (.remainingFraction | clamp_pct01)) * 100 | round),
        resetAt: (.resetAt // 0),
        rank: [($family | family_rank), (if $window == "5h" then 0 elif $window == "weekly" then 1 else 2 end), $id]
      };
def entries_from_buckets: [.[] | bucket_entry] | sort_by(.rank) | map(del(.rank));
'

ANTIGRAVITY_UA="antigravity/hub/2.24.0 (aidev_client; os_type=linux; arch=$(uname -m | sed 's/^x86_64$/x64/; s/^aarch64$/arm64/'); cl=963137146)"

# neoshell: read agy's keyring entry, trying the unified entry first (agy 1.6+)
# and falling back to the legacy entry. Sets _kr_json and _kr_user.
antigravity_keyring_lookup() {
    _kr_json=""
    _kr_user=""
    for _u in antigravity-unified antigravity; do
        _val=$(aiq_secret_lookup service gemini username "$_u")
        if [ -n "$_val" ]; then
            _kr_json="$_val"
            _kr_user="$_u"
            return 0
        fi
    done
    return 1
}

# neoshell: ask `agy usage --json` for the authoritative pool buckets. Skipped
# when ANTIGRAVITY_QUOTA_HOSTS overrides the API endpoints (unless ANTIGRAVITY_CLI
# is explicitly set) or when ANTIGRAVITY_CLI="". Sets `result` on success.
antigravity_poll_cli() {
    if [ "${ANTIGRAVITY_CLI+set}" = set ]; then
        _cli="$ANTIGRAVITY_CLI"
    elif [ -n "${ANTIGRAVITY_QUOTA_HOSTS:-}" ]; then
        return 1
    else
        _cli="agy"
    fi
    [ -n "$_cli" ] && command -v "$_cli" >/dev/null 2>&1 || return 1
    _out=$(timeout "${ANTIGRAVITY_CLI_TIMEOUT:-15}" "$_cli" usage --json 2>/dev/null) || return 1
    _buckets=$(printf '%s' "$_out" | jq -c "$AIQ_JQ_DEFS"'
        select(.status == "SUCCESS" and .command.name == "usage")
        | [(.command.data.groups // [])[] | (.buckets // [])[]
           | select((.id | type) == "string" and (.remaining_fraction | type) == "number")
           | {bucketId: .id, window, remainingFraction: .remaining_fraction,
              resetAt: (.reset_time | timestamp)}]
        | select(length > 0)
    ' 2>/dev/null) || return 1
    [ -n "$_buckets" ] || return 1
    result=$(printf '%s' "$_buckets" | jq -c "$AIQ_JQ_DEFS $ANTIGRAVITY_JQ_ENTRY"'{status: "ok", source: "cli", entries: entries_from_buckets}')
    [ -n "$result" ]
}

# neoshell: renew an expired agy access token with the keyring entry's refresh
# token, the way agy does, using agy's public installed-app OAuth client (the
# client_id/secret baked into every agy copy; not a user secret). Google does
# not rotate the refresh token, but a replacement is kept if one comes back.
# The new access token is written back to the keyring so agy and later polls
# reuse it (under a flock, only if the entry still holds the refresh token we
# spent; a failed write-back still leaves the in-memory token usable here).
# Secrets stay out of process arguments: jq builds the form, curl sends it
# with @file. On any failure the keyring is left untouched and the caller
# falls through as before. Sets access_token and expires_at on success.
antigravity_refresh_login() {
    command -v flock >/dev/null 2>&1 || return 1
    _lock="$(dirname "$state")/antigravity-refresh.lock"
    # A failed exec redirection ends sh, so check that the lock file opens first.
    (: >>"$_lock") 2>/dev/null || return 1
    exec 9>>"$_lock"
    flock -w 20 9 || { exec 9>&-; return 1; }
    _rc=1
    antigravity_keyring_lookup
    _stored="$_kr_json"
    _target_user="$_kr_user"
    _refresh=$(printf '%s' "$_stored" | jq -r '.token.refresh_token // empty' 2>/dev/null)
    _expiry=$(printf '%s' "$_stored" | jq -r '.token.expiry // empty' 2>/dev/null)
    expires_at=0
    [ -z "$_expiry" ] || expires_at=$(date -d "$_expiry" +%s 2>/dev/null || printf '0')
    case "$expires_at" in ''|*[!0-9]*) expires_at=0 ;; esac
    if [ -n "$_refresh" ] && [ "$expires_at" -gt $((now + 60)) ]; then
        # agy (or another run) renewed it while we waited for the lock.
        access_token=$(printf '%s' "$_stored" | jq -r '.token.access_token // empty' 2>/dev/null)
        [ -n "$access_token" ] && _rc=0
    elif [ -n "$_refresh" ]; then
        _body="$auth_dir/antigravity-refresh-token"
        _headers=""
        http_code=""
        jq -r -cn --arg id "${ANTIGRAVITY_CLIENT_ID:-1071006060591-tmhssin2h21lcre235vtolojh4g403ep.apps.googleusercontent.com}" \
            --arg secret "${ANTIGRAVITY_CLIENT_SECRET:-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}" \
            --arg rt "$_refresh" \
            '"client_id=\($id|@uri)&client_secret=\($secret|@uri)&refresh_token=\($rt|@uri)&grant_type=refresh_token"' \
            > "$_body" 2>/dev/null &&
        _headers=$(aiq_headers antigravity-refresh "Content-Type: application/x-www-form-urlencoded") &&
        aiq_request "$_headers" "${ANTIGRAVITY_OAUTH_TOKEN_URL:-https://oauth2.googleapis.com/token}" --data "@$_body"
        case "${http_code:-}" in
            2??)
                _new_access=$(printf '%s' "$http_body" | jq -r '.access_token // empty' 2>/dev/null)
                _expires_in=$(printf '%s' "$http_body" | jq -r '.expires_in // 3600 | floor' 2>/dev/null)
                case "$_expires_in" in ''|*[!0-9]*) _expires_in=3600 ;; esac
                _new_refresh=$(printf '%s' "$http_body" | jq -r '.refresh_token // empty' 2>/dev/null)
                [ -n "$_new_refresh" ] || _new_refresh="$_refresh"
                if [ -n "$_new_access" ]; then
                    access_token="$_new_access"
                    expires_at=$((now + _expires_in))
                    # Write back only if the entry still holds the token we spent.
                    _current=$(aiq_secret_lookup service gemini username "$_target_user")
                    if [ "$(printf '%s' "$_current" | jq -r '.token.refresh_token // empty' 2>/dev/null)" = "$_refresh" ]; then
                        _updated=$(printf '%s' "$_current" | jq -c --arg at "$_new_access" --arg rt "$_new_refresh" \
                            --argjson exp "$expires_at" --argjson ei "$_expires_in" \
                            '.token += {access_token: $at, refresh_token: $rt,
                                        expiry: ($exp | gmtime | strftime("%Y-%m-%dT%H:%M:%SZ")),
                                        expires_in: $ei}' 2>/dev/null)
                        [ -z "$_updated" ] || printf '%s' "$_updated" | timeout "${AIQ_VAULT_TIMEOUT:-3}" \
                            secret-tool store --label="Password for '$_target_user' on 'gemini'" service gemini username "$_target_user" >/dev/null 2>&1 || true
                    fi
                    _rc=0
                fi
                ;;
        esac
        rm -f "$_body" ${_headers:+"$_headers"}
    fi
    exec 9>&-
    [ "$_rc" = 0 ]
}

# Set access_token and project from the first usable sign-in. Returns 1 when none.
antigravity_token() {
    project=""
    if antigravity_keyring_lookup; then
        keyring="$_kr_json"
        access_token=$(printf '%s' "$keyring" | jq -r '.token.access_token // empty' 2>/dev/null)
        expiry=$(printf '%s' "$keyring" | jq -r '.token.expiry // empty' 2>/dev/null)
        expires_at=0
        [ -z "$expiry" ] || expires_at=$(date -d "$expiry" +%s 2>/dev/null || printf '0')
        [ -n "$access_token" ] && [ "$expires_at" -gt $((now + 60)) ] && return 0
        # neoshell: renew an expired token ourselves, so the quota shows
        # without starting agy (the keyring refresh token is still valid).
        antigravity_refresh_login && return 0
    fi
    for token_file in "$HOME"/.t3/userdata/providers/antigravity/*/antigravity-acp/acp_token.json; do
        [ -s "$token_file" ] || continue
        # The refresh request body holds the secret, so it goes in a private file.
        jq -r '"client_id=\(.client_id | @uri)&client_secret=\(.client_secret | @uri)&refresh_token=\(.refresh_token | @uri)&grant_type=refresh_token"' \
            "$token_file" > "$auth_dir/antigravity-refresh" 2>/dev/null || continue
        headers=$(aiq_headers antigravity-oauth "Content-Type: application/x-www-form-urlencoded")
        aiq_request "$headers" https://oauth2.googleapis.com/token --data "@$auth_dir/antigravity-refresh"
        rm -f "$auth_dir/antigravity-refresh"
        case "$http_code" in 2??) ;; *) continue ;; esac
        access_token=$(printf '%s' "$http_body" | jq -r '.access_token // empty' 2>/dev/null)
        project=$(jq -r '.project_id // empty' "$token_file" 2>/dev/null)
        [ -n "$access_token" ] && return 0
    done
    access_token=""
    return 1
}

# Ask both hosts and store the result in the state file. A failure is stored as
# the error to show, and the last good answer stays.
antigravity_poll_api() {
    if antigravity_poll_cli; then
        :
    elif ! antigravity_token; then
        result=$(aiq_status unavailable not_authenticated "Antigravity is not signed in, or its sign-in expired. Use agy or T3 Code once.")
    else
        headers=$(aiq_headers antigravity "Authorization: Bearer $access_token")
        body=$(jq -cn --arg p "$project" 'if $p == "" then {} else {project: $p} end')
        buckets="[]"
        first_code=""
        for host in ${ANTIGRAVITY_QUOTA_HOSTS:-daily-cloudcode-pa cloudcode-pa}; do
            case "$host" in
                *://*) quota_url="$host/v1internal:retrieveUserQuotaSummary" ;;
                *) quota_url="https://$host.googleapis.com/v1internal:retrieveUserQuotaSummary" ;;
            esac
            aiq_request "$headers" "$quota_url" \
                -H "Content-Type: application/json" -H "User-Agent: $ANTIGRAVITY_UA" --data "$body"
            [ -n "$first_code" ] || first_code=$http_code
            case "$http_code" in 2??) ;; *) continue ;; esac
            # An untouched bucket reports a rolling reset one full window ahead, which is not a real reset.
            # A host that answers with unreadable JSON adds nothing and keeps the buckets so far.
            # neoshell: unified accounts get unwindowed per-model remainingFraction=1 stubs with no resetTime; skip those.
            next=$(printf '%s' "$http_body" | jq -c --argjson have "$buckets" --argjson now "$now" "$AIQ_JQ_DEFS"'
                [(.groups // [{buckets: .buckets}])[] | (.buckets // [])[]
                 | select(.disabled != true and (.bucketId | type) == "string" and (.remainingFraction | type) == "number")
                 | select(.window != null or (.bucketId | test("-(5h|weekly)$")) or .remainingFraction < 1 or .resetTime != null)
                 | (.resetTime | timestamp) as $reset
                 | ({"5h": 18000, "weekly": 604800}[.window // ""] // null) as $length
                 | {bucketId, window, remainingFraction,
                    resetAt: (if .remainingFraction == 1 and .description == null and $length != null
                                 and (($reset - $now - $length) | fabs) <= 60 then 0 else $reset end)}] as $new
                | $have + [$new[] | select(.bucketId as $id | $have | map(.bucketId) | index($id) | not)]
            ' 2>/dev/null) && [ -n "$next" ] && buckets=$next
        done
        rm -f "$headers"
        if [ "$buckets" != "[]" ]; then
            result=$(printf '%s' "$buckets" | jq -c "$AIQ_JQ_DEFS $ANTIGRAVITY_JQ_ENTRY"'{status: "ok", entries: entries_from_buckets}')
        else
            case "$first_code" in
                2??) result=$(aiq_status error "" "Antigravity did not return usable quota information.") ;;
                401) result=$(aiq_status error auth_expired "Antigravity sign-in expired. Use agy or T3 Code once.") ;;
                403) result=$(aiq_status error access_denied "Antigravity quota access was denied for this account.") ;;
                *) result=$(aiq_http_failure "$first_code" "the Antigravity quota service") ;;
            esac
        fi
    fi

    old=$(jq -c 'select(type == "object")' "$state" 2>/dev/null)
    tmp=$(mktemp "$(dirname "$state")/.antigravity-api.XXXXXX") || return
    jq -c -n --argjson old "${old:-"{}"}" --argjson now "$now" --argjson result "$result" '
        $old + {checked_at: $now, error: null}
        + (if $result.status == "ok" then {captured_at: $now, result: $result} else {error: $result} end)
    ' > "$tmp" && mv "$tmp" "$state" || rm -f "$tmp"
}

fetch_antigravity() {
    state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/neoshell/ai-quotas"
    state="${ANTIGRAVITY_STATE_FILE:-$state_dir/antigravity-api.json}"
    usage_file="${ANTIGRAVITY_USAGE_FILE:-$state_dir/antigravity-native.json}"
    mkdir -p "$(dirname "$state")" 2>/dev/null

    checked_at=$(jq -r '.checked_at // 0 | floor' "$state" 2>/dev/null)
    case "$checked_at" in ''|*[!0-9]*) checked_at=0 ;; esac
    if [ "${AIQ_FORCE_REFRESH:-0}" = "1" ] || [ $((now - checked_at)) -ge 60 ]; then
        antigravity_poll_api
    fi

    native=$(jq -c "$AIQ_JQ_DEFS $ANTIGRAVITY_JQ_ENTRY"'
        select((.buckets | type) == "array" and (.buckets | length) > 0)
        | {captured_at: (.captured_at // 0), email: (.email // ""), plan: (.plan // ""),
           entries: (.buckets | entries_from_buckets)}' "$usage_file" 2>/dev/null) || native=""

    # agy writes the native snapshot only on a turn, so one older than an hour is marked stale.
    jq -c -n --slurpfile state "$state" --argjson now "$now" --argjson native "${native:-null}" '
        ($state[0] // {}) as $s
        | if $native != null and $native.captured_at > ($s.captured_at // 0) then
              {status: "ok", email: $native.email, plan: $native.plan, source: "native",
               capturedAt: $native.captured_at, stale: ($now - $native.captured_at >= 3600),
               entries: $native.entries}
          elif $s.result != null and $s.error == null then
              ({source: "api"} + $s.result + {capturedAt: $s.captured_at})
          else $s.error // empty
          end
    ' 2>/dev/null || aiq_status error "" "Could not read Antigravity usage."
}
