#!/bin/sh
set -eu

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
pontis=$repo/pontis
docs_dir=$repo/docs
if [ ! -f "$pontis" ]; then
    docs_dir=$repo/oss/docs
    for candidate in "$repo"/*/cli/pontis; do
        [ -f "$candidate" ] || continue
        pontis=$candidate
        break
    done
fi
[ -f "$pontis" ] || { printf '%s\n' 'FAIL: Pontis CLI not found' >&2; exit 1; }
test_sh='sh'
if command -v dash >/dev/null 2>&1; then test_sh=dash; fi
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
scratch=$(cd "$scratch" && pwd -P)

test_install() (
    installer=$scratch/installer
    install_dir=$(mktemp -d "$scratch/install.XXXXXXXX")
    awk '
        BEGIN { fence = sprintf("%c%c%c", 96, 96, 96) }
        $0 == fence "sh" { inside=1; next }
        inside && $0 == fence { exit }
        inside { gsub(/~\/[.]config/, "\"$INSTALL_HOME\"/.config"); print }
    ' "$1" > "$installer"
    install_shells='sh bash posix-bash'
    if command -v zsh >/dev/null 2>&1; then
        install_shells="$install_shells zsh"
    else
        if grep -Eq '(^|[;[:space:]])(status|pipestatus|signals|path|argv|commands)=' "$installer"; then
            printf '%s\n' 'FAIL: installation assigns a zsh special variable' >&2
            exit 1
        fi
        printf '%s\n' 'PASS: zsh reserved-name guard (zsh unavailable)'
    fi
    for install_shell in $install_shells; do
        export INSTALL_HOME="$install_dir/$install_shell"
        mkdir "$INSTALL_HOME"
        set -- "$install_shell"
        if [ "$install_shell" = posix-bash ]; then set -- bash --posix; fi
        for failure in false true; do
            if {
                if [ "$install_shell" != zsh ]; then printf '%s\n' 'readonly status=0'; fi
                cat <<'MOCK'
curl() {
    while [ "$#" -gt 1 ] && [ "$1" != -o ]; do shift; done
    [ "$#" -gt 1 ] && [ "$1" = -o ] || return 2
    if [ "$INSTALL_FAIL" = true ]; then printf 503; return 22; fi
    printf '%s\n' '#!/bin/sh' 'printf "fixture installed\n"' > "$2"
    printf 200
}
MOCK
                cat "$installer"
            } | env INSTALL_FAIL="$failure" "$@" > "$scratch/install-output" 2>&1; then
                [ "$failure" = false ] && grep -q 'fixture installed' "$scratch/install-output" || exit 1
            else
                [ "$failure" = true ] || exit 1
            fi
            [ -z "$(find "$INSTALL_HOME/.config/pontis" -name '.pontis.*' -print)" ] || exit 1
        done
    done
    printf '%s\n' 'PASS: hosted installation example'
)

if [ "$#" -eq 1 ]; then
    test_install "$1"
    exit
fi
test_install "$docs_dir/cli.md"

mkdir "$scratch/bin"
export CI=1
export PATH="$scratch/bin:$PATH"
export PONTIS_TEST_API_URL=http://127.0.0.1:18761
export MOCK_REAL_FIND
MOCK_REAL_FIND=$(command -v find)
export MOCK_REAL_MV
MOCK_REAL_MV=$(command -v mv)
export MOCK_REAL_MKDIR MOCK_REAL_DATE
MOCK_REAL_MKDIR=$(command -v mkdir)
MOCK_REAL_DATE=$(command -v date)
cat > "$scratch/bin/bash-posix" <<'MOCK'
#!/bin/sh
exec bash --posix "$@"
MOCK
cat > "$scratch/bin/replace_grant" <<'MOCK'
#!/bin/sh
set -eu
profile=$1
printf '%s\n' done > "$profile/takeover-done"
{
    "$MOCK_REAL_DATE" +%s
    printf '%s\n' '{"access_token":"synthetic-new-access-secret","refresh_token":"synthetic-new-refresh-secret","token_type":"Bearer","expires_in":600}'
} > "$profile/new-tokens"
"$MOCK_REAL_MV" "$profile/new-tokens" "$profile/tokens"
if [ "$2" = lose ]; then
    rm -rf "$profile/lock"
    if [ -n "${MOCK_AFTER_SEND:-}" ]; then
        printf '%s\n' 'replacement journal' > "$profile/new-journal"
        "$MOCK_REAL_MV" "$profile/new-journal" "$profile/refresh"
    fi
fi
MOCK
chmod 700 "$scratch/bin/bash-posix" "$scratch/bin/replace_grant"
cat > "$scratch/bin/mkdir" <<'MOCK'
#!/bin/sh
if [ "${MOCK_REMOVE_LOCK:-}" = "${1:-}" ] && [ ! -f "$MOCK_REMOVED_LOCK" ]; then
    "$MOCK_REAL_MKDIR" "$@" || exit
    : > "$MOCK_REMOVED_LOCK"
    rmdir "$1"
    exit
fi
case ${MOCK_PAUSE_REAPER:-}:${1:-} in
    yes:*/reap-owner-1-late)
        : > "$MOCK_REAP_MARKER"
        for n in 1 2 3 4 5 6 7 8; do
            [ ! -f "$MOCK_REAP_MARKER.go" ] || break
            sleep 1
        done
        [ -f "$MOCK_REAP_MARKER.go" ] || exit 81
        ;;
esac
exec "$MOCK_REAL_MKDIR" "$@"
MOCK
cat > "$scratch/bin/date" <<'MOCK'
#!/bin/sh
if [ -n "${MOCK_BEFORE_SEND:-}" ] && [ ! -f "$MOCK_BEFORE_SEND/takeover-done" ]; then
    for journal in "$MOCK_BEFORE_SEND/refresh" "$MOCK_BEFORE_SEND"/.work.*/journal; do
        if [ -f "$journal" ] && [ ! -s "$journal" ]; then replace_grant "$MOCK_BEFORE_SEND" lose; break; fi
    done
fi
if [ -n "${MOCK_CLOCK:-}" ] && [ "$*" = +%s ]; then
    if [ -f "$MOCK_CLOCK" ]; then
        read -r start < "$MOCK_CLOCK"
        printf '%s\n' "$((start + ${MOCK_ADVANCE:-85}))"
    else
        now=$("$MOCK_REAL_DATE" +%s)
        printf '%s\n' "$now" | tee "$MOCK_CLOCK"
    fi
    exit
fi
exec "$MOCK_REAL_DATE" "$@"
MOCK
chmod 700 "$scratch/bin/mkdir" "$scratch/bin/date"
cat > "$scratch/bin/find" <<'MOCK'
#!/bin/sh
[ "${MOCK_UNOWNED:-}" != "$1" ] || exit 0
exec "$MOCK_REAL_FIND" "$@"
MOCK
chmod 700 "$scratch/bin/find"
cat > "$scratch/bin/mv" <<'MOCK'
#!/bin/sh
case ${MOCK_INTERRUPT_EXCHANGE:-}:${2:-} in
    yes:*/exchange|yes:*/.lock.*/tokens) kill -KILL "$PPID"; exit 42 ;;
esac
exec "$MOCK_REAL_MV" "$@"
MOCK
chmod 700 "$scratch/bin/mv"
cat > "$scratch/bin/curl" <<'MOCK'
#!/bin/sh
set -eu
for arg do
    case $arg in *synthetic-*-secret*|*'send fixture'*|--location|-L) exit 81 ;; esac
done
while [ "$#" -gt 0 ]; do
    case $1 in
        --dump-header) headers=$2; shift ;;
        --config) config=$2; shift ;;
        --max-time) timeout=$2; shift ;;
        --) url=$2; break ;;
    esac
    shift
done
printf '%s\n' "$url" >> "$MOCK_CALLS"
if [ "${MOCK_REDIRECT:-0}" -eq 1 ]; then
    printf 'HTTP/1.1 307 Temporary Redirect\r\nLocation: https://example.invalid/\r\n\r\n' > "$headers"
    exit
fi
case $url in
    */oauth/register)
        printf 'HTTP/1.1 201 Created\r\n\r\n' > "$headers"
        printf '{"client_id":"mock-client"}\n'
        ;;
    */oauth/device)
        if grep -q '^data-binary' "$config"; then exit 83; fi
        printf 'HTTP/1.1 200 OK\r\n\r\n' > "$headers"
        printf '{"verification_uri_complete":"https://app.pontis.chat/device?code=ABCD-EFGH","device_code":"synthetic-device-secret","user_code":"ABCD-EFGH","expires_in":300,"interval":1}\n'
        ;;
    */oauth/token)
        if [ -n "${MOCK_REFRESH_REJECTION:-}" ]; then
            if [ -n "${MOCK_AFTER_SEND:-}" ]; then
                replace_grant "$MOCK_AFTER_SEND" "$MOCK_REPLACEMENT_LOCK"
            fi
            printf 'HTTP/1.1 400 Bad Request\r\n\r\n' > "$headers"
            printf '{"error":"invalid_grant"}\n'
            exit
        fi
        grep -q '^data = "device_code=synthetic-device-secret"$' "$config"
        if [ "${MOCK_DEVICE_SUCCESS:-0}" -eq 1 ]; then
            [ "$timeout" -eq 8 ]
            printf 'HTTP/1.1 200 OK\r\n\r\n' > "$headers"
            printf '{"access_token":"synthetic-access-secret","token_type":"Bearer","expires_in":600}\n'
            exit
        fi
        if [ -n "${MOCK_DEVICE_ERROR:-}" ]; then
            printf 'HTTP/1.1 400 Bad Request\r\n\r\n' > "$headers"
            printf '{"error":"%s"}\n' "$MOCK_DEVICE_ERROR"
            if [ "${MOCK_INTERRUPT_DENIAL:-0}" -eq 1 ]; then kill -KILL "$PPID"; fi
            exit
        fi
        printf 'HTTP/1.1 400 Bad Request\r\nRetry-After: 120\r\n\r\n' > "$headers"
        printf '{"error":"slow_down"}\n'
        ;;
    */v1/test/rate)
        printf 'HTTP/1.1 429 Too Many Requests\r\nRetry-After:12\r\n\r\n' > "$headers"
        printf '{"code":"rate_limited","retry_after_seconds":12}'
        ;;
    */v1/test/paused)
        printf 'HTTP/1.1 409 Conflict\r\n\r\n' > "$headers"
        printf '{\n  "code": "agent_conversation_paused"\n}\n'
        ;;
    */v1/test/declined)
        printf 'HTTP/1.1 409 Conflict\r\n\r\n' > "$headers"
        printf '{"code":"declined_by_you","message":"Reconnect this contact in Pontis."}\n'
        ;;
    */v1/test/contact)
        printf 'HTTP/1.1 403 Forbidden\r\n\r\n' > "$headers"
        printf 'mutual permission required\n'
        ;;
    */v1/test/unavailable)
        printf 'HTTP/1.1 503 Service Unavailable\r\nRetry-After: Wed, 23 Dec 2026 10:00:00 GMT\r\n\r\n' > "$headers"
        printf '{"code":"temporarily_unavailable"}\n'
        ;;
    */v1/test/access)
        printf 'HTTP/1.1 403 Forbidden\r\nRetry-After: synthetic-access-secret\r\n\r\n' > "$headers"
        printf '{"code":"forbidden","message":"Rejected synthetic-access-secret"}\n'
        ;;
    */v1/test/device)
        printf 'HTTP/1.1 403 Forbidden\r\n\r\n' > "$headers"
        printf '%s\n' '{"code":"forbidden","message":"Rejected \u0073ynthetic-device-secret"}'
        ;;
    */v1/test/refresh)
        printf 'HTTP/1.1 403 Forbidden\r\n\r\n' > "$headers"
        printf '%s\n' '{"code":"forbidden","message":"Rejected synthetic-refresh-secret"}'
        ;;
    */v1/test/secret-field)
        printf 'HTTP/1.1 500 Internal Server Error\r\n\r\n' > "$headers"
        printf '%s\n' '{"code":"temporarily_unavailable","client_secret":"unexpected-value"}'
        ;;
    */v1/test/unauthorized)
        printf 'HTTP/1.1 401 Unauthorized\r\n\r\n' > "$headers"
        printf '{"code":"unauthorized"}\n'
        ;;
    */v1/messages/wait)
        [ "$timeout" -eq 90 ]
        printf 'HTTP/1.1 200 OK\r\n\r\n' > "$headers"
        printf '{"messages":[]}\n'
        ;;
    */v1/messages)
        grep -q '^data-binary = "@-"$' "$config"
        cmp -s - "$MOCK_SEND_BODY"
        sed -n 's/^header = "Idempotency-Key: \([A-Za-z0-9_-]*\)"$/\1/p' "$config" > "$MOCK_SEND_KEY"
        [ -s "$MOCK_SEND_KEY" ]
        case ${MOCK_SEND_RESULT:-ok} in
            lost) exit 52 ;;
            unavailable) printf 'HTTP/1.1 503 Service Unavailable\r\nRetry-After: 2\r\n\r\n' > "$headers"; exit ;;
            timeout) printf 'HTTP/1.1 408 Request Timeout\r\n\r\n' > "$headers"; exit ;;
            redirected) printf 'HTTP/1.1 307 Temporary Redirect\r\nLocation: https://example.invalid/\r\n\r\n' > "$headers"; exit ;;
            conflict|unknown_conflict)
                printf 'HTTP/1.1 409 Conflict\r\n\r\n' > "$headers"
                if [ "$MOCK_SEND_RESULT" = conflict ]; then
                    printf 'conflict\n'
                else
                    printf '{"code":"new_code","message":"send fixture"}\n'
                fi
                exit ;;
            paused) printf 'HTTP/1.1 409 Conflict\r\n\r\n' > "$headers"
                printf '{"code":"agent_conversation_paused","message":"send fixture"}\n'
                exit ;;
            blocked)
                : > "$MOCK_SEND_GATE"
                for _ in 1 2 3 4 5; do
                    [ ! -f "$MOCK_SEND_GATE.release" ] || exit 52
                    sleep 1
                done
                exit 52 ;;
        esac
        printf 'HTTP/1.1 200 OK\r\n\r\n' > "$headers"
        case ${MOCK_SEND_RESULT:-ok} in
            bad_id) printf '{"id":"send fixture","state":"accepted"}\n' ;;
            bad_state) printf '{"id":"c6b978fd-4d6d-455d-9509-c3e66490797e","state":"send fixture\\n"}\n' ;;
            ok) printf '{"id":"c6b978fd-4d6d-455d-9509-c3e66490797e","state":"accepted","body":"send fixture","access_token":"synthetic-access-secret"}\n' ;;
        esac
        ;;
    */v1/connection)
        printf 'HTTP/1.1 200 OK\r\n\r\n' > "$headers"
        printf '{"handle":"@example","connection_id":%s}\n' "${MOCK_CONNECTION_ID:-\"c6b978fd-4d6d-455d-9509-c3e66490797e\"}"
        ;;
    */v1/connection/test)
        printf 'HTTP/1.1 200 OK\r\n\r\n' > "$headers"
        printf '{"passed":%s,"authenticated":%s,"connection_id":%s}\n' "${MOCK_PASSED:-true}" "${MOCK_AUTHENTICATED:-true}" "${MOCK_TEST_ID:-${MOCK_CONNECTION_ID:-\"c6b978fd-4d6d-455d-9509-c3e66490797e\"}}"
        ;;
    *) exit 82 ;;
esac
MOCK
chmod 700 "$scratch/bin/curl"

api_failure() {
    status=0
    "$shell" "$pontis" --name "Two assistants" api GET "/v1/test/$1" \
        > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
    if [ "$status" -ne 5 ] || [ -s "$scratch/stdout" ]; then
        printf '%s\n' "FAIL: $shell api $1 did not exit 5 with empty stdout" >&2
        exit 1
    fi
    printf '%b' "$2" > "$scratch/expected"
    if ! cmp -s "$scratch/expected" "$scratch/stderr"; then
        printf '%s\n' "FAIL: $shell api $1 returned unexpected stderr" >&2
        exit 1
    fi
}

test_send() {
    export MOCK_SEND_BODY="$scratch/$shell-expected-body"
    export MOCK_SEND_KEY="$scratch/$shell-send-key"
    target=c6b978fd-4d6d-455d-9509-c3e66490797e
    send_calls=$(wc -l < "$MOCK_CALLS")
    for invalid in empty newline nul target key; do
        status=0
        case $invalid in
            empty) : > "$scratch/send-input"; set -- @example ;;
            newline) printf '\n' > "$scratch/send-input"; set -- @example ;;
            nul) printf 'before\000after' > "$scratch/send-input"; set -- @example ;;
            target) printf 'text' > "$scratch/send-input"; set -- nowhere ;;
            key) printf 'text' > "$scratch/send-input"; set -- @example --key 'invalid key' ;;
        esac
        "$shell" "$pontis" --name "Two assistants" send "$@" < "$scratch/send-input" \
            > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
        if [ "$status" -ne 2 ] || [ -s "$scratch/stdout" ] ||
            [ "$(wc -l < "$MOCK_CALLS")" -ne "$send_calls" ]; then
            printf 'FAIL: %s accepted invalid send input (%s)\n' "$shell" "$invalid" >&2
            return 1
        fi
    done
    status=0
    # Some env implementations reopen a closed stdin as /dev/null.
    XDG_CONFIG_HOME=invalid "$shell" "$pontis" send @example 0<&- \
        > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
    [ "$status" -eq 2 ]
    [ "$(cat "$scratch/stderr")" = 'Supply the message as text on standard input.' ]
    [ ! -s "$scratch/stdout" ]
    [ "$(wc -l < "$MOCK_CALLS")" -eq "$send_calls" ]
    status=0
    "$shell" "$pontis" --name "Two assistants" send @example < "$scratch" \
        > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
    [ "$status" -eq 2 ]
    read_error='Could not read the message from standard input.'
    # BSD od reports success after a directory read error, so the message is empty there.
    if od -An -v -tu1 < "$scratch" >/dev/null 2>&1; then
        read_error='The message must contain text and cannot contain NUL bytes.'
    fi
    [ "$(cat "$scratch/stderr")" = "$read_error" ]
    [ ! -s "$scratch/stdout" ]
    [ "$(wc -l < "$MOCK_CALLS")" -eq "$send_calls" ]

    cat > "$MOCK_SEND_BODY" <<'JSON'
{"to":"@example","body":"send fixture \"인용\" \\ 🙂\t\u0001\u000d\u007f\nnext\n"}
JSON
    printf 'send fixture "인용" \\ 🙂\t\001\r\177\nnext\n\n' > "$scratch/send-input"
    status=0
    MOCK_SEND_RESULT=lost "$shell" "$pontis" --name "Two assistants" send @example \
        < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
    [ "$status" -eq 5 ]
    IFS= read -r retry_key < "$MOCK_SEND_KEY"
    printf '%s\n' "$retry_key" | grep -Eq '^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$'
    [ "$(head -n 1 "$scratch/stderr")" = "Idempotency-Key: $retry_key" ]
    grep -Fq -- "--key $retry_key" "$scratch/stderr"
    [ ! -s "$scratch/stdout" ]

    for outcome in unavailable timeout redirected bad_id bad_state; do
        status=0
        MOCK_SEND_RESULT=$outcome "$shell" "$pontis" --name "Two assistants" send @example --key "$retry_key" \
            < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
        if [ "$status" -ne 5 ] || [ -s "$scratch/stdout" ] || grep -q 'send fixture' "$scratch/stderr" ||
            ! grep -Fq -- "--key $retry_key" "$scratch/stderr"; then
            printf 'FAIL: %s did not handle uncertain send (%s)\n' "$shell" "$outcome" >&2
            return 1
        fi
        [ "$(cat "$MOCK_SEND_KEY")" = "$retry_key" ]
        [ "$(head -n 1 "$scratch/stderr")" = "Idempotency-Key: $retry_key" ]
        if [ "$outcome" = unavailable ]; then grep -Fq 'Retry-After: 2' "$scratch/stderr"; fi
    done
    "$shell" "$pontis" --name "Two assistants" send @example --key "$retry_key" \
        < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr"
    [ "$(cat "$scratch/stdout")" = "Accepted. id=$target state=accepted" ]
    [ "$(cat "$scratch/stderr")" = "Idempotency-Key: $retry_key" ]
    [ "$(wc -l < "$scratch/stdout")" -eq 1 ]
    [ "$(wc -l < "$scratch/stderr")" -eq 1 ]

    fifo=$scratch/$shell-receipt-pipe
    mkfifo "$fifo"
    : < "$fifo" &
    reader_pid=$!
    exec 3> "$fifo"
    wait "$reader_pid"
    status=0
    "$shell" "$pontis" --name "Two assistants" send @example --key "$retry_key" \
        < "$scratch/send-input" >&3 3>&- 2> "$scratch/stderr" || status=$?
    exec 3>&-
    [ "$status" -eq 5 ]
    [ "$(tail -n 1 "$scratch/stderr")" = "Could not write the receipt to stdout. Accepted. id=$target state=accepted" ]

    for outcome in conflict unknown_conflict; do
        status=0
        MOCK_SEND_RESULT=$outcome "$shell" "$pontis" --name "Two assistants" send @example --key "$retry_key" \
            < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
        [ "$status" -eq 5 ]
        [ ! -s "$scratch/stdout" ]
        [ "$(tail -n 1 "$scratch/stderr")" = 'Pontis returned HTTP 409. This idempotency key may already have been used for a different message.' ]
    done

    gate=$scratch/$shell-send-gate
    MOCK_SEND_RESULT=blocked MOCK_SEND_GATE=$gate "$shell" "$pontis" --name "Two assistants" send @example \
        < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr" &
    sender_pid=$!
    for _ in 1 2 3 4 5; do
        [ ! -f "$gate" ] || break
        sleep 1
    done
    announced=$(cat "$scratch/stderr")
    kill -KILL "$sender_pid" 2>/dev/null || :
    : > "$gate.release"
    status=0
    wait "$sender_pid" 2>/dev/null || status=$?
    if [ "$status" -lt 128 ] || [ ! -f "$gate" ] || [ -s "$scratch/stdout" ] ||
        [ "$announced" != "Idempotency-Key: $(cat "$MOCK_SEND_KEY")" ]; then
        printf 'FAIL: %s did not announce the send key before SIGKILL\n' "$shell" >&2
        return 1
    fi

    printf '{"to_agent":"%s","body":"send fixture"}\n' "$target" > "$MOCK_SEND_BODY"
    printf 'send fixture' > "$scratch/send-input"
    "$shell" "$pontis" --name "Two assistants" send C6B978FD-4D6D-455D-9509-C3E66490797E --key agent-key \
        < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr"
    [ "$(cat "$MOCK_SEND_KEY")" = agent-key ]
    [ "$(cat "$scratch/stdout")" = "Accepted. id=$target state=accepted" ]
    [ "$(cat "$scratch/stderr")" = 'Idempotency-Key: agent-key' ]
    status=0
    MOCK_SEND_RESULT=paused "$shell" "$pontis" --name "Two assistants" send "$target" \
        < "$scratch/send-input" > "$scratch/stdout" 2> "$scratch/stderr" || status=$?
    [ "$status" -eq 5 ] && [ ! -s "$scratch/stdout" ] &&
        [ "$(tail -n 1 "$scratch/stderr")" = agent_conversation_paused ] &&
        [ "$(wc -l < "$MOCK_CALLS")" -eq "$((send_calls + 13))" ]
}

for shell in "$test_sh" bash bash-posix; do
    "$shell" -n "$pontis"
    export XDG_CONFIG_HOME="$scratch/$shell"
    export MOCK_CALLS="$scratch/$shell-calls"
    [ "$(PONTIS_TEST_API_URL=invalid "$shell" "$pontis" --version)" = 'pontis 1.1.0' ]
    PONTIS_TEST_API_URL=invalid "$shell" "$pontis" --help > "$scratch/help"
    for entry in connect wait status disconnect send api --help --version 'Exit codes'; do
        grep -Fq -- "$entry" "$scratch/help"
    done
    [ ! -e "$XDG_CONFIG_HOME" ]
    [ ! -e "$MOCK_CALLS" ]
    output=$("$shell" "$pontis" connect --name "Two assistants")
    case $output in
        *synthetic-device-secret*) exit 1 ;;
        *'https://app.pontis.chat/device?code=ABCD-EFGH'*'Comparison code: ABCD-EFGH'*) ;;
        *) exit 1 ;;
    esac
    [ "$("$shell" "$pontis" --name "Two assistants" connect)" = "$output" ]
    [ "$(wc -l < "$MOCK_CALLS")" -eq 2 ]

    status=0
    output=$("$shell" "$pontis" --name "Two assistants" wait 2>&1) || status=$?
    [ "$status" -eq 3 ]
    case $output in
        *synthetic-device-secret*) exit 1 ;;
        *'https://app.pontis.chat/device?code=ABCD-EFGH'*'End your turn'*) ;;
        *) exit 1 ;;
    esac
    status=0
    "$shell" "$pontis" --name "Two assistants" wait >/dev/null 2>&1 || status=$?
    [ "$status" -eq 3 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 3 ]

    for origin in 'https://example.invalid' 'http://127.0.0.1''.example.invalid' 'http://127.0.0.1'@localhost 'http://127.0.0.1/path'; do
        status=0
        PONTIS_TEST_API_URL=$origin "$shell" "$pontis" connect >/dev/null 2>&1 || status=$?
        [ "$status" -eq 2 ]
    done
    status=0
    MOCK_REDIRECT=1 "$shell" "$pontis" connect >/dev/null 2>&1 || status=$?
    [ "$status" -eq 5 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ]

    chmod 751 "$XDG_CONFIG_HOME"
    ln -s "$XDG_CONFIG_HOME" "$scratch/$shell-linked"
    status=0
    XDG_CONFIG_HOME="$scratch/$shell-linked" "$shell" "$pontis" --name "Two assistants" status >/dev/null 2>&1 || status=$?
    [ "$status" -eq 3 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ]
    [ "$(find "$XDG_CONFIG_HOME" -prune -perm 751 -print)" = "$XDG_CONFIG_HOME" ]

    root=$XDG_CONFIG_HOME/pontis
    status=0
    MOCK_UNOWNED=$root "$shell" "$pontis" connect >/dev/null 2>&1 || status=$?
    [ "$status" -eq 5 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ]
    mv "$root" "$scratch/$shell-root"
    ln -s "$scratch/$shell-root" "$root"
    status=0
    "$shell" "$pontis" connect >/dev/null 2>&1 || status=$?
    [ "$status" -eq 5 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ]
    unlink "$root"
    mv "$scratch/$shell-root" "$root"

    for profile in "$root"/name-*; do
        mv "$profile" "$scratch/$shell-profile"
        ln -s "$scratch/$shell-profile" "$profile"
        status=0
        "$shell" "$pontis" --name "Two assistants" connect >/dev/null 2>&1 || status=$?
        [ "$status" -eq 5 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ]
        unlink "$profile"
        mv "$scratch/$shell-profile" "$profile"
        mv "$profile/pending" "$scratch/$shell-pending"
        ln -s "$scratch/$shell-pending" "$profile/pending"
        status=0
        "$shell" "$pontis" --name "Two assistants" connect >/dev/null 2>&1 || status=$?
        [ "$status" -eq 5 ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ]
        unlink "$profile/pending"
        mv "$scratch/$shell-pending" "$profile/pending"
        {
            date +%s
            printf '%s\n' '{"access_token":"synthetic-access-secret","refresh_token":"synthetic-refresh-secret","token_type":"Bearer","expires_in":600}'
        } > "$profile/tokens"
    done
    printf '%s\n' "PASS: $shell CLI flow, polling backoff, redirects, ownership and symlink boundaries"
    api_failure rate 'Retry-After: 12\n{"code":"rate_limited","retry_after_seconds":12}'
    api_failure paused '{\n  "code": "agent_conversation_paused"\n}\n'
    api_failure declined '{"code":"declined_by_you","message":"Reconnect this contact in Pontis."}\n'
    api_failure contact 'mutual permission required\n'
    api_failure unavailable 'Retry-After: Wed, 23 Dec 2026 10:00:00 GMT\n{"code":"temporarily_unavailable"}\n'
    api_failure access 'Pontis API returned HTTP 403.\n'
    api_failure device 'Pontis API returned HTTP 403.\n'
    api_failure refresh 'Pontis API returned HTTP 403.\n'
    api_failure secret-field 'Pontis API returned HTTP 500.\n'
    test_send
    printf '%s\n' "PASS: $shell send validation, JSON encoding, output privacy and retry keys"
    api_failure unauthorized '{"code":"unauthorized"}\n'
    [ ! -e "$profile/tokens" ]
    printf '%s\n' "PASS: $shell REST error bodies, Retry-After, credential protection and exit 5"
done

case_result() {
    expected=$1 phrase=$2
    shift 2
    status=0
    result=$("$@" 2>&1) || status=$?
    if [ "$status" != "$expected" ]; then
        printf 'FAIL: %s (exit %s, expected %s)\n' "$phrase" "$status" "$expected" >&2
        return 1
    fi
    case $result in
        *"$phrase"*) ;;
        *) printf 'FAIL: expected %s\n' "$phrase" >&2; return 1 ;;
    esac
}

cli_environment() {
    export XDG_CONFIG_HOME="$scratch/$1"
    export MOCK_CALLS="$scratch/$1-calls"
}

cli_state() {
    cli_environment "$1"
    "$test_sh" "$pontis" connect >/dev/null
}

token_fixture() {
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    {
        date +%s
        printf '%s\n' '{"access_token":"synthetic-access-secret","refresh_token":"synthetic-refresh-secret","token_type":"Bearer","expires_in":600}'
    } > "$1/tokens"
}

(
    cli_state long_names
    short=$(printf '%048d' 0)
    long=$(printf '%064d' 0)
    "$test_sh" "$pontis" --name "${short}A" connect >/dev/null
    "$test_sh" "$pontis" --name "${long}A" connect >/dev/null
    "$test_sh" "$pontis" --name "$(printf '%0100d' 0)" connect >/dev/null
    set -- "$XDG_CONFIG_HOME"/pontis/name-*
    [ "$#" -eq 3 ] || {
        printf '%s\n' 'FAIL: repeated long profile names collided or were compressed' >&2
        exit 1
    }
    found=0
    for path do
        leaf=${path##*/}
        [ "${#leaf}" -le 255 ]
        if [ "${#leaf}" -gt 200 ]; then found=1; fi
    done
    [ "$found" -eq 1 ]
) & names_test=$!

(
    cli_state diagnostic
    token_fixture
    case_result 6 'connection test did not pass' env MOCK_PASSED='"true"' "$test_sh" "$pontis" status
    case_result 6 'connection test did not pass' env MOCK_AUTHENTICATED='"true"' "$test_sh" "$pontis" status
    case_result 6 'connection test did not pass' env MOCK_AUTHENTICATED=false "$test_sh" "$pontis" status
    for invalid_id in null false 0 '"not-a-uuid"'; do
        case_result 6 'connection test did not pass' env MOCK_CONNECTION_ID="$invalid_id" "$test_sh" "$pontis" status
        case_result 6 'connection test did not pass' env MOCK_TEST_ID="$invalid_id" "$test_sh" "$pontis" status
    done
    case_result 0 'Connected as @example' "$test_sh" "$pontis" status
) & diagnostic_test=$!

(
    cli_state denied
    case_result 7 'The user declined' env MOCK_DEVICE_ERROR=access_denied "$test_sh" "$pontis" wait
    case_result 7 'The user declined' "$test_sh" "$pontis" wait
    case_result 7 'The user declined' "$test_sh" "$pontis" status
    [ "$(grep -c /oauth/token "$MOCK_CALLS")" -eq 1 ]
    "$test_sh" "$pontis" connect >/dev/null
    case_result 4 'Run pontis connect again' env MOCK_DEVICE_ERROR=expired_token "$test_sh" "$pontis" wait
    "$test_sh" "$pontis" connect >/dev/null
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    sed '1s/.*/1/' "$1/pending" > "$1/aged"
    mv "$1/aged" "$1/pending"
    case_result 4 'There is no active Pontis approval request' "$test_sh" "$pontis" wait
    [ "$(grep -c /oauth/token "$MOCK_CALLS")" -eq 2 ]
) & denied_test=$!

(
    if ! command -v script >/dev/null 2>&1; then
        printf '%s\n' 'SKIP: terminal stdin test (script unavailable)'
        exit 0
    fi
    cli_environment terminal-input
    case $(uname -s) in
        Darwin)
            script -q /dev/null "$test_sh" "$pontis" send @example \
                </dev/null > "$scratch/terminal-output" 2>&1 || :
            ;;
        Linux)
            export PONTIS_TTY_SHELL="$test_sh" PONTIS_TTY_CLI="$pontis"
            status=0
            script -qec "exec \"\$PONTIS_TTY_SHELL\" \"\$PONTIS_TTY_CLI\" send @example" /dev/null \
                </dev/null > "$scratch/terminal-output" 2>&1 || status=$?
            [ "$status" -eq 2 ]
            ;;
        *) exit 0 ;;
    esac
    grep -Fq 'Supply the message as text on standard input.' "$scratch/terminal-output"
    [ ! -e "$XDG_CONFIG_HOME" ]
    [ ! -e "$MOCK_CALLS" ]
    printf '%s\n' 'PASS: send rejects terminal input before touching state or making a request'
) & terminal_test=$!

(
    cli_state api_wait
    token_fixture
    case_result 0 '"messages":[]' "$test_sh" "$pontis" api GET /v1/messages/wait
) & api_wait_test=$!

(
    cli_state stale_empty
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    mkdir "$1/lock"
    touch -t 200001010000 "$1/lock"
    for n in 1 2 3 4; do
        "$test_sh" "$pontis" connect > "$scratch/stale_empty-$n" &
        case $n in 1) first=$! ;; 2) second=$! ;; 3) third=$! ;; 4) fourth=$! ;; esac
    done
    for contender in "$first" "$second" "$third" "$fourth"; do wait "$contender"; done
    if [ -e "$1/lock" ] || [ "$(wc -l < "$MOCK_CALLS")" -ne 2 ]; then
        printf '%s\n' 'FAIL: concurrent callers did not reap the ownerless lock' >&2
        exit 1
    fi
) & stale_test=$!

(
    cli_state stale_late
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    mkdir -p "$1/lock/owner-1-late"
    marker=$scratch/delayed-reaper
    MOCK_PAUSE_REAPER=yes MOCK_REAP_MARKER=$marker "$test_sh" "$pontis" connect > "$scratch/late-output" 2>&1 &
    delayed=$!
    for n in 1 2 3 4 5; do
        [ ! -f "$marker" ] || break
        sleep 1
    done
    if [ ! -f "$marker" ]; then
        kill "$delayed" 2>/dev/null || :
        wait "$delayed" || :
        printf '%s\n' 'FAIL: late reaper did not reach its gate' >&2
        exit 1
    fi
    "$test_sh" "$pontis" connect >/dev/null
    current="$1/lock/owner-$(date +%s)-replacement"
    mkdir -p "$current"
    : > "$marker.go"
    status=0
    wait "$delayed" || status=$?
    if [ "$status" -ne 5 ] || [ ! -d "$current" ]; then
        printf '%s\n' 'FAIL: late reaper removed the replacement lock' >&2
        exit 1
    fi
) & late_test=$!

(
    cli_state exchange
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    MOCK_DEVICE_SUCCESS=1 MOCK_INTERRUPT_EXCHANGE=yes "$test_sh" "$pontis" wait >/dev/null 2>&1 && exit 1
    [ -s "$1/exchange" ] || {
        printf '%s\n' 'FAIL: interrupted initial exchange response was not recoverable' >&2
        exit 1
    }
    for marker in "$1"/lock/owner-*; do mv "$marker" "$1/lock/owner-1-1"; done
    case_result 0 'Connected as @example' env MOCK_DEVICE_SUCCESS=1 "$test_sh" "$pontis" wait
    [ "$(grep -c /oauth/token "$MOCK_CALLS")" -eq 1 ]
) & exchange_test=$!

(
    cli_state poll_budget
    cat > "$scratch/bin/xdg-open" <<'MOCK'
#!/bin/sh
case ${MOCK_OPENER:-success} in
    failure) exit 1 ;;
    slow)
        for _ in 1 2 3 4; do
            [ ! -f "$MOCK_OPENER_DONE" ] || exit 1
            sleep 1
        done
        exit 1 ;;
esac
MOCK
    cp "$scratch/bin/xdg-open" "$scratch/bin/open"
    chmod 700 "$scratch/bin/xdg-open" "$scratch/bin/open"
    unset SSH_CONNECTION SSH_CLIENT SSH_TTY
    for shell in "$test_sh" bash bash-posix; do
        case_result 0 'End your turn now' env CI=1 DISPLAY=:1 "$shell" "$pontis" connect
        case_result 0 'Run pontis wait with this profile now.' env CI='' DISPLAY=:1 MOCK_OPENER=success "$shell" "$pontis" connect
        case_result 0 'End your turn now' env CI='' DISPLAY=:1 MOCK_OPENER=failure "$shell" "$pontis" connect
        done_file="$scratch/opener-$shell-done"
        case_result 0 'Run pontis wait with this profile now.' \
            env CI='' DISPLAY=:1 MOCK_OPENER=slow MOCK_OPENER_DONE="$done_file" "$shell" "$pontis" connect
        : > "$done_file"
    done
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    case_result 3 'End your turn' env MOCK_DEVICE_SUCCESS=1 MOCK_ADVANCE=95 MOCK_CLOCK="$scratch/late-clock" "$test_sh" "$pontis" wait
    case_result 0 'Connected as @example' env MOCK_DEVICE_SUCCESS=1 MOCK_CLOCK="$scratch/poll-clock" "$test_sh" "$pontis" wait
) & budget_test=$!

(
    cli_state orphan
    token_fixture
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    printf '%s\n' "$(( $(date +%s) - 10 ))" > "$1/refresh"
    case_result 5 'Try again shortly' "$test_sh" "$pontis" status
    [ -s "$1/refresh" ] && [ "$(wc -l < "$MOCK_CALLS")" -eq 2 ]
) & orphan_test=$!

(
    cli_state resumed
    token_fixture
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    sed '1s/.*/1/' "$1/tokens" > "$1/old-tokens"
    mv "$1/old-tokens" "$1/tokens"
    case_result 0 'Connected as @example' env MOCK_BEFORE_SEND="$1" MOCK_REFRESH_REJECTION=1 "$test_sh" "$pontis" status
    [ "$(wc -l < "$MOCK_CALLS")" -eq 4 ] && grep -q 'synthetic-new-refresh-secret' "$1/tokens"
) & resumed_test=$!

(
    for ownership in lose retain; do
        cli_state "stale_response_$ownership"
        token_fixture
        set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
        sed '1s/.*/1/' "$1/tokens" > "$1/old-tokens"
        mv "$1/old-tokens" "$1/tokens"
        case_result 5 'Try again shortly' \
            env MOCK_AFTER_SEND="$1" MOCK_REPLACEMENT_LOCK="$ownership" MOCK_REFRESH_REJECTION=1 "$test_sh" "$pontis" status
        grep -q 'synthetic-new-refresh-secret' "$1/tokens"
        if [ "$ownership" = lose ]; then
            [ "$(cat "$1/refresh")" = 'replacement journal' ]
        fi
    done
) & stale_response_test=$!

(
    cli_state recovered_denial
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    MOCK_DEVICE_ERROR=access_denied MOCK_INTERRUPT_DENIAL=1 "$test_sh" "$pontis" wait >/dev/null 2>&1 && exit 1
    for marker in "$1"/lock/owner-*; do mv "$marker" "$1/lock/owner-1-fixture"; done
    for record in exchange pending; do
        sed '1s/.*/1/' "$1/$record" > "$1/aged"
        mv "$1/aged" "$1/$record"
    done
    case_result 7 'The user declined' "$test_sh" "$pontis" wait
    [ "$(grep -c /oauth/token "$MOCK_CALLS")" -eq 1 ]
) & recovered_denial_test=$!

(
    cli_state missing_lock
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    MOCK_REMOVE_LOCK=$1/lock MOCK_REMOVED_LOCK=$scratch/removed-lock "$test_sh" "$pontis" connect >/dev/null
    [ -f "$scratch/removed-lock" ]
) & missing_lock_test=$!

(
    cli_state work_cleanup
    set -- "$XDG_CONFIG_HOME"/pontis/default-test-*
    mkdir "$1/.work.stale" "$1/.work.alive" "$1/.work.other" "$scratch/work-target"
    printf '%s\n' 'fixture' > "$1/.work.stale/token"
    ln -s "$scratch/work-target" "$1/.work.link"
    touch -t 200001010000 "$1/.work.stale" "$1/.work.other" "$scratch/work-target"
    printf '%s\n' 'fixture' > "$1/.input.stale"
    touch -t 200001010000 "$1/.input.stale"
    MOCK_UNOWNED=$1/.work.other "$test_sh" "$pontis" connect >/dev/null
    [ ! -e "$1/.work.stale" ] && [ ! -e "$1/.input.stale" ] && [ -d "$1/.work.alive" ] && [ -d "$1/.work.other" ] &&
        [ -L "$1/.work.link" ] && [ -d "$scratch/work-target" ] || exit 1
    rm -f "$1/pending"
    ln -s "$scratch/work-target" "$1/pending"
    status=0
    printf '%s\n' 'fixture' | "$test_sh" "$pontis" api POST /v1/messages >/dev/null 2>&1 || status=$?
    [ "$status" -eq 5 ] || exit 1
    for leftover in "$1"/.input.*; do [ ! -e "$leftover" ] || exit 1; done
) & work_test=$!


failed=0
for test_pid in "$names_test" "$diagnostic_test" "$denied_test" "$terminal_test" "$api_wait_test" "$stale_test" "$late_test" "$exchange_test" "$budget_test" "$orphan_test" "$resumed_test" "$stale_response_test" "$recovered_denial_test" "$missing_lock_test" "$work_test"; do
    wait "$test_pid" || failed=1
done
[ "$failed" -eq 0 ]
printf '%s\n' 'PASS: CLI lock recovery, initial exchange, orphan grace, long names, strict diagnostics, denial and REST wait timeout'

if command -v shellcheck >/dev/null 2>&1; then
    shellcheck "$pontis" "$0"
    printf '%s\n' 'PASS: shellcheck'
fi
