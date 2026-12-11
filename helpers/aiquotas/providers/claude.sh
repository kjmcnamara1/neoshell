# Claude plan usage. The newest of three snapshots wins:
#
#   claude-code  The usage cache that Claude Code keeps in .claude.json. Every
#                Claude Code process writes it, also SDK and IDE sessions. Free.
#   native       The status line snapshot from claude-statusline.sh. Interactive
#                sessions write it after each response. Free.
#   oauth        This module's own request to api.anthropic.com/api/oauth/usage.
#
# The module asks the API only when the snapshots are likely out of date: one
# minute after Claude Code was used (a transcript changed after the newest
# snapshot), or every 15 minutes to see use from other devices. It asks at most
# once a minute and honors Retry-After on HTTP 429. Claude Code uses the same
# endpoint, so the module stays quiet when it is not needed.
#
# A login or access error from the API shows until a newer snapshot arrives.
#
# Env: CLAUDE_CONFIG_DIR, CLAUDE_USAGE_FILE, CLAUDE_FALLBACK_STATE_FILE

claude_plan_name() {
    case "$2" in
        *max_20x*) printf 'Max 20x' ;;
        *max_5x*) printf 'Max 5x' ;;
        *)
            case "$1" in
                pro) printf 'Pro' ;;
                max) printf 'Max' ;;
                team) printf 'Team' ;;
                enterprise) printf 'Enterprise' ;;
                free) printf 'Free' ;;
                '') printf 'Claude' ;;
                *) printf '%s' "$1" ;;
            esac
            ;;
    esac
}

# jq: usage API body (also the Claude Code cache) to entries. Prefers the
# "limits" list, which also has model-scoped weekly limits.
CLAUDE_JQ_ENTRIES='
def claude_entries:
    if (.limits | type) == "array" and (.limits | length) > 0 then
        [.limits[] | select(.percent != null) | {
            name: (if .kind == "session" then "5h"
                   elif .kind == "weekly_all" then "Weekly"
                   elif .kind == "weekly_scoped" then
                       "Weekly " + (.scope.model.display_name // .scope.surface.display_name // "scoped")
                   else .kind end),
            percentUsed: (.percent | number | clamp_pct),
            resetAt: (.resets_at | timestamp)
        }]
    else
        [{name: "5h", window: .five_hour}, {name: "Weekly", window: .seven_day}]
        | map(select(.window.utilization != null) | {
            name: .name,
            percentUsed: (.window.utilization | number | clamp_pct),
            resetAt: (.window.resets_at | timestamp)
        })
    end;
'

# Print the snapshots as one JSON array of {source, captured_at, entries}.
claude_snapshots() {
    {
        jq -c '{source: "native", captured_at, entries}' "$usage_file" 2>/dev/null
        jq -c --arg account "$account" 'select(.account == $account)
            | {source: "oauth", captured_at, entries}' "$poll_state" 2>/dev/null
        jq -c --arg account "$account" "$AIQ_JQ_DEFS $CLAUDE_JQ_ENTRIES"'
            .cachedUsageUtilization
            | select(.accountUuid == $account and .utilization != null)
            | {source: "claude-code", captured_at: (.fetchedAtMs / 1000 | floor),
               entries: (.utilization | claude_entries)}' "$global_config" 2>/dev/null
    } | jq -s -c 'map(select(
            (.captured_at | type) == "number"
            and (.entries | type) == "array" and (.entries | length) > 0))'
}

# True when a Claude Code transcript changed after the given time.
claude_used_since() {
    [ -d "$projects_dir" ] || return 1
    touch -d "@$1" "$auth_dir/claude-since" 2>/dev/null || return 0
    [ -n "$(find "$projects_dir" -name '*.jsonl' -newer "$auth_dir/claude-since" -print -quit 2>/dev/null)" ]
}

# neoshell: renew an expired Claude Code access token with its refresh token, the
# way Claude Code does, and write the new tokens back to the credentials file
# (the refresh token is single-use, so Claude Code must get the new one). Secrets
# stay in files: jq reads them, curl sends them with @file. On any failure the
# credentials are left untouched and the poll reports the 401 as before.
claude_refresh_login() {
    [ -f "$creds" ] && [ ! -L "$creds" ] || return 1
    command -v flock >/dev/null 2>&1 || return 1
    _lock="$(dirname "$poll_state")/claude-refresh.lock"
    # A failed exec redirection ends sh, so check that the lock file opens first.
    (: >>"$_lock") 2>/dev/null || return 1
    exec 9>>"$_lock"
    flock -w 20 9 || { exec 9>&-; return 1; }
    _rc=1
    _old_refresh=$(jq -r '.claudeAiOauth.refreshToken // empty | @sh' "$creds" 2>/dev/null)
    _expires=$(jq -r '.claudeAiOauth.expiresAt // 0 | floor' "$creds" 2>/dev/null)
    case "$_expires" in '' | *[!0-9]*) _expires=0 ;; esac
    if [ $((_expires / 1000)) -gt $((now + 300)) ]; then
        # Someone (Claude Code, another run) renewed it while we waited.
        _rc=0
    elif [ -n "$_old_refresh" ]; then
        _body="$auth_dir/claude-refresh-body"
        _resp="$auth_dir/claude-refresh-response"
        http_code=""
        jq -c '{grant_type: "refresh_token", refresh_token: .claudeAiOauth.refreshToken,
                client_id: "9d1c250a-e61b-44d9-88ed-5944d1962f5e"}' "$creds" > "$_body" 2>/dev/null &&
        _headers=$(aiq_headers claude-refresh "Content-Type: application/json") &&
        aiq_request "$_headers" "${CLAUDE_OAUTH_TOKEN_URL:-https://platform.claude.com/v1/oauth/token}" \
            -X POST --data-binary "@$_body" -H "User-Agent: neoshell-ai-quotas"
        case "${http_code:-}" in
            2??)
                printf '%s' "$http_body" > "$_resp"
                _tmp=$(mktemp "$(dirname "$creds")/.credentials.neoshell.XXXXXX") && {
                    # Write only if the file still holds the token we spent, and the
                    # response has a new access token.
                    if jq -e --argjson nowms "$((now * 1000))" -s '
                        .[0] as $c | .[1] as $r
                        | if ($r.access_token | type) != "string" or $r.access_token == "" then error("no token")
                          else $c | .claudeAiOauth += ({accessToken: $r.access_token,
                                expiresAt: ($nowms + (($r.expires_in // 28800) * 1000))}
                              + (if ($r.refresh_token | type) == "string" then {refreshToken: $r.refresh_token} else {} end)
                              + (if ($r.scope | type) == "string" then {scopes: ($r.scope | split(" "))} else {} end))
                          end' "$creds" "$_resp" > "$_tmp" 2>/dev/null &&
                       [ "$(jq -r '.claudeAiOauth.refreshToken // empty | @sh' "$creds" 2>/dev/null)" = "$_old_refresh" ] &&
                       chmod 600 "$_tmp" && mv -f "$_tmp" "$creds"; then
                        _rc=0
                    else
                        rm -f "$_tmp"
                    fi
                }
                ;;
        esac
        rm -f "$_body" "$_resp" "${_headers:-}"
    fi
    exec 9>&-
    [ "$_rc" = 0 ] || return 1
    eval "$(jq -r '.claudeAiOauth // {} | @sh "access_token=\(.accessToken // "")
        expires_at=\(.expiresAt // 0 | floor)"' "$creds" 2>/dev/null)"
}

# Ask the usage API. On success, store the snapshot in the poll state. Always
# store when to ask next, and a login or access error to show until a newer
# snapshot arrives. Sets claude_error when the request fails.
claude_poll_api() {
    response_headers="$auth_dir/claude-response"
    headers=$(aiq_headers claude "Authorization: Bearer $access_token")
    aiq_request "$headers" "${CLAUDE_USAGE_URL:-https://api.anthropic.com/api/oauth/usage}" \
        -D "$response_headers" \
        -H "anthropic-beta: oauth-2025-04-20" \
        -H "User-Agent: dms-ai-quotas"
    retry_at=0
    entries=null
    stored_error=null

    case "$http_code" in
        2??)
            entries=$(printf '%s' "$http_body" | jq -c "$AIQ_JQ_DEFS $CLAUDE_JQ_ENTRIES"'
                claude_entries | if length == 0 then error("no quota windows") else . end' 2>/dev/null) ||
                entries=null
            [ -n "$entries" ] || entries=null
            [ "$entries" != null ] ||
                claude_error=$(aiq_status error "" "Could not parse Claude usage response")
            ;;
        401)
            retry_at=$((now + 300))
            claude_error=$(aiq_status error auth_expired "Claude login expired. Start Claude Code to refresh it.")
            stored_error=$claude_error
            ;;
        403)
            retry_at=$((now + 3600))
            claude_error=$(aiq_status error access_denied "Claude usage access was denied for this account.")
            stored_error=$claude_error
            ;;
        429)
            retry_after=$(sed -n 's/^[Rr]etry-[Aa]fter:[[:space:]]*//p' "$response_headers" | tr -d '\r' | tail -n 1)
            case "$retry_after" in
                '') retry_at=$((now + 300)) ;;
                *[!0-9]*) retry_at=$(date -d "$retry_after" +%s 2>/dev/null || printf '%s' 0) ;;
                *) retry_at=$((now + retry_after)) ;;
            esac
            [ "$retry_at" -gt "$now" ] || retry_at=$((now + 300))
            claude_error=$(aiq_http_failure 429 "the Claude usage service")
            ;;
        *)
            claude_error=$(aiq_http_failure "$http_code" "the Claude usage service")
            ;;
    esac
    rm -f "$response_headers" "$headers"

    old=$(jq -c 'select(type == "object")' "$poll_state" 2>/dev/null)
    tmp=$(mktemp "$(dirname "$poll_state")/.claude-poll.XXXXXX") || return
    jq -c -n --argjson old "${old:-"{}"}" --argjson now "$now" --argjson retry "$retry_at" \
        --argjson entries "$entries" --arg account "$account" --argjson error "$stored_error" '
        $old + {checked_at: $now, retry_at: $retry,
                error: (if $error == null then null else {at: $now, account: $account, result: $error} end)}
        + (if $entries == null then {}
           else {captured_at: $now, account: $account, entries: $entries} end)
    ' > "$tmp" && mv "$tmp" "$poll_state" || rm -f "$tmp"
}

fetch_claude() {
    config_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
        global_config="$CLAUDE_CONFIG_DIR/.claude.json"
    else
        global_config="$HOME/.claude.json"
    fi
    projects_dir="$config_dir/projects"
    creds="$config_dir/.credentials.json"
    # One jq run per file: .claude.json can be large, and the local refresh runs often.
    access_token="" expires_at=0 login_type="" login_tier="" account="" plan_type="" plan_tier=""
    eval "$(jq -r '.claudeAiOauth // {} | @sh "access_token=\(.accessToken // "")
        expires_at=\(.expiresAt // 0 | floor)
        login_type=\(.subscriptionType // "") login_tier=\(.rateLimitTier // "")"' "$creds" 2>/dev/null)"
    # Claude Code refreshes the profile in .claude.json. The credentials keep the
    # plan from login time, so they are only the fallback.
    eval "$(jq -r '.oauthAccount // {} | @sh "account=\(.accountUuid // "")
        plan_type=\(.organizationType // "" | tostring | sub("^claude_"; ""))
        plan_tier=\(.userRateLimitTier // .organizationRateLimitTier // "")"' "$global_config" 2>/dev/null)"
    if [ -z "$plan_type" ]; then
        plan_type=$login_type
        plan_tier=$login_tier
    fi
    plan=$(claude_plan_name "$plan_type" "$plan_tier")

    state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dms-ai-quotas"
    usage_file="${CLAUDE_USAGE_FILE:-$state_dir/claude-native.json}"
    poll_state="${CLAUDE_FALLBACK_STATE_FILE:-$state_dir/claude-fallback.json}"
    mkdir -p "$(dirname "$usage_file")" "$(dirname "$poll_state")" 2>/dev/null

    snapshots=$(claude_snapshots)
    newest=$(printf '%s' "$snapshots" | jq 'map(.captured_at) | max // 0 | floor')
    age=$((now - newest))
    # Use only matters for data at least a minute old, so skip the transcript scan before that.
    used=0
    [ "$age" -lt 60 ] || ! claude_used_since "$newest" || used=1

    retry_at=0 checked_at=0 error_at=0
    eval "$(jq -r '@sh "retry_at=\(.retry_at // 0 | floor) checked_at=\(.checked_at // 0 | floor) error_at=\(.error.at // 0 | floor)"' \
        "$poll_state" 2>/dev/null)"
    case "$retry_at$checked_at$error_at" in *[!0-9]*) retry_at=0 checked_at=0 error_at=0 ;; esac
    case "$expires_at" in '' | *[!0-9]*) expires_at=0 ;; esac
    # neoshell: credentials written after a stored error (Claude Code logged in or
    # renewed the token) make that error stale, so ask again now.
    creds_mtime=$(stat -c %Y "$creds" 2>/dev/null || echo 0)
    if [ "$error_at" -gt 0 ] && [ "$creds_mtime" -gt "$error_at" ]; then
        retry_at=0 checked_at=0 error_at=$creds_mtime
    else
        error_at=0
    fi

    claude_error=""
    if [ -n "$access_token" ] &&
       [ "$now" -ge "$retry_at" ] &&
       [ $((now - checked_at)) -ge 60 ] &&
       { [ "$age" -ge 900 ] || { [ "$used" = 1 ] && [ "$age" -ge 60 ]; }; }; then
        # neoshell: renew an expired token first, so the quota shows without starting Claude Code.
        if [ "$expires_at" -gt 0 ] && [ "$now" -ge $((expires_at / 1000 - 60)) ]; then
            claude_refresh_login || true
        fi
        claude_poll_api
        [ -n "$claude_error" ] || {
            snapshots=$(claude_snapshots)
            newest=$now
            age=0
            used=0
        }
    fi

    # A stored login or access error newer than every snapshot wins, also while
    # the module waits to ask again.
    stored_error=$(jq -c --arg account "$account" --argjson newest "$newest" --argjson since "$error_at" '
        .error | select(. != null and .account == $account and .at > $newest and .at >= $since) | .result' "$poll_state" 2>/dev/null)
    if [ -n "$stored_error" ]; then
        printf '%s\n' "$stored_error"
        return
    fi

    # The newest full snapshot (Claude Code or oauth) is the base. A newer status
    # line snapshot replaces its windows, because it has no model-scoped limits.
    data=$(printf '%s' "$snapshots" | jq -c --arg plan "$plan" \
        --argjson stale "$([ "$used" = 1 ] && [ "$age" -ge 300 ] && echo true || echo false)" '
        select(length > 0)
        | (map(select(.source != "native")) | max_by(.captured_at)) as $base
        | (map(select(.source == "native")) | max_by(.captured_at)) as $native
        | (if $base == null then $native
           elif $native != null and $native.captured_at > $base.captured_at then
               $native + {entries: (
                   [$base.entries[] | . as $e | ($native.entries | map(select(.name == $e.name)) | first) // $e]
                   + [$native.entries[] | select(.name as $n | $base.entries | map(.name) | index($n) | not)])}
           else $base end)
        | {
            status: "ok",
            plan: $plan,
            source: .source,
            capturedAt: .captured_at,
            stale: $stale,
            entries
          }
    ' 2>/dev/null)

    if [ -n "$data" ]; then
        printf '%s\n' "$data"
    elif [ -n "$claude_error" ]; then
        printf '%s\n' "$claude_error"
    elif [ -n "$access_token" ]; then
        aiq_status unavailable usage_pending "Claude usage data is not available yet. Send a Claude Code message."
    else
        aiq_status unavailable not_authenticated "Claude is not logged in. Run claude in a terminal and sign in."
    fi
}
