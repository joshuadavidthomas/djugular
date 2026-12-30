#!/usr/bin/env bash
# Live end-to-end smoke gate for the example site (examples/camp): build, check migrations, migrate, boot,
# probe (HTTP, hostile headers, and a database-backed WebSocket), and shut down. Run from the repository
# root: `scripts/smoke.sh` (set SMOKE_PORT to change the port). It only ever stops the one server it
# started, by PID.
set -euo pipefail

export PATH="$HOME/.blood/bin:$HOME/.blood:$PATH"
PORT="${SMOKE_PORT:-18765}"
BASE="http://127.0.0.1:$PORT"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHUTDOWN_TIMEOUT_SECS=10

# Every artifact (binary, log, SQLite databases) lives in a private temp dir, never a fixed /tmp path.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/djugular-smoke.XXXXXX")"
BIN="$WORK/camp"
LOG="$WORK/server.log"
SERVER_PID=""

cleanup() {
    local status=$?
    if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill -KILL "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    if [[ $status -ne 0 && -f "$LOG" ]]; then
        echo "smoke: FAIL (exit $status). Last server log lines:" >&2
        # Drop bare stack-frame addresses so a trap message isn't pushed out of view.
        grep -Ev '^[[:space:]]+#[0-9]+ 0x[0-9a-f]+$' "$LOG" | tail -n 40 >&2 || true
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

fail() {
    echo "smoke: $*" >&2
    exit 1
}

# Returns the HTTP status for a request; `000` means no valid HTTP answer (crash, reset, or timeout).
status_of() {
    curl -s -o /dev/null --max-time 10 -w '%{http_code}' "$@" || true
}

expect_status() {
    local want="$1"; shift
    local got
    got="$(status_of "$@")"
    [[ "$got" == "$want" ]] || fail "expected HTTP $want, got $got for: $*"
}

# Any real HTTP status (100-599) is fine; the server just has to answer and stay alive.
expect_answer_and_alive() {
    local what="$1"; shift
    local got
    got="$(status_of "$@")"
    [[ "$got" =~ ^[1-5][0-9][0-9]$ ]] || fail "$what: no valid HTTP status (got '$got')"
    kill -0 "$SERVER_PID" 2>/dev/null || fail "$what: server process died"
    echo "   $what -> HTTP $got (server alive)"
}

echo "1. Building examples/camp..."
(cd "$ROOT" && blood build examples/camp -o "$BIN")

# The camp settings use paths relative to the repo root (examples/camp/...). Mirror that layout in $WORK
# with a copy (static serving refuses symlinks) of the real templates/static/sources, so the
# databases are created in $WORK and the checkout is never touched.
mkdir -p "$WORK/examples/camp"
for entry in "$ROOT"/examples/camp/*; do
    case "$(basename "$entry")" in
        *.db|*.db-*|staticfiles) continue ;;
    esac
    cp -R "$entry" "$WORK/examples/camp/"
done
cd "$WORK"

echo "2. Checking migrations, migrating, and inspecting examples/camp..."
"$BIN" makemigrations --check || fail "makemigrations --check: models and migrations differ"
"$BIN" migrate
"$BIN" inspect --json | grep -q '"apps":\[' || fail "inspect --json: no apps"
"$BIN" inspect --json | grep -q '"name":"coroner"' || fail "inspect --json: missing wired package extras"
"$BIN" check --json | grep -q '"ok":true' || fail "check --json: not ok"
# Closed stdout must NEVER corrupt the live SQLite database (Blood 0.0.28 sanitizes closed fd 1
# to /dev/null at startup, so `1>&-` may exit 0 writing to /dev/null or fail via stdout_guard).
# Read-only stdout (`1</dev/null`) must still fail loudly on write.
"$BIN" dumpdata 1>&- 2>/dev/null || true
if "$BIN" dumpdata 1</dev/null 2>/dev/null; then
    fail "dumpdata with read-only stdout unexpectedly exited 0"
fi
"$BIN" check --json | grep -q '"ok":true' || fail "database damaged after closed-stdout dumpdata"
"$BIN" dumpdata -o "$WORK/fixture.json" || fail "dumpdata failed"
grep -q '"model":"camp.Incident"' "$WORK/fixture.json" || fail "dumpdata: missing camp.Incident rows"
"$BIN" flush --no-input || fail "flush --no-input failed"
"$BIN" loaddata "$WORK/fixture.json" || fail "loaddata failed"
"$BIN" dumpdata -o "$WORK/fixture-after.json" || fail "post-load dumpdata failed"
cmp -s "$WORK/fixture.json" "$WORK/fixture-after.json" || fail "dumpdata -> flush -> loaddata round-trip diffed"
"$BIN" coroner list --json | grep -q '^\[' || fail "coroner list --json: not a JSON list"

echo "3. Booting live camp server on 127.0.0.1:$PORT..."
"$BIN" runserver "127.0.0.1:$PORT" >"$LOG" 2>&1 &
SERVER_PID=$!

up=""
for _ in $(seq 1 40); do
    if curl -fsS --max-time 2 "$BASE/healthz" >/dev/null 2>&1; then
        up="yes"
        break
    fi
    kill -0 "$SERVER_PID" 2>/dev/null || fail "server exited during boot"
    sleep 0.25
done
[[ -n "$up" ]] || fail "server did not answer /healthz within 10s"

echo "4. Probing healthz, readyz, index, non-ASCII, and spoofed X-Djugular-Peer..."
expect_status 200 "$BASE/healthz"
expect_status 200 "$BASE/readyz"
expect_status 200 "$BASE/camp/"
# Non-ASCII path/query must NEVER trap the server process (exit 101)
expect_status 200 "$BASE/camp/?q=Caf%C3%A9-%C3%A9"
# Spoofed X-Djugular-Peer must be stripped cleanly by server.blood
expect_status 200 -H "X-Djugular-Peer: 6.6.6.6" "$BASE/accounts/login/"

echo "5. Opening the database-backed WebSocket (guards the manage() + socket build)..."
# curl doesn't speak WebSocket frames here: it sees `101`, keeps reading until --max-time, and saves the
# first frame. The Welcome frame carries an incident count read from the database.
WS_OUT="$WORK/ws.out"
ws_code="$(curl -s --http1.1 --max-time 3 -o "$WS_OUT" -w '%{http_code}' \
    -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
    -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' "$BASE/ws/incidents/" || true)"
[[ "$ws_code" == "101" ]] || fail "WebSocket upgrade: expected HTTP 101, got $ws_code"
# The frame starts with non-UTF-8 header bytes, so match bytes (LC_ALL=C), not characters.
if ! LC_ALL=C grep -aq '"type":"Welcome","incidents":' "$WS_OUT"; then
    od -c "$WS_OUT" | head -n 5 >&2 || true
    fail "WebSocket: no Welcome frame with an incident count"
fi
# A plain GET on the socket path is refused with a real HTTP answer.
expect_status 400 "$BASE/ws/incidents/"
kill -0 "$SERVER_PID" 2>/dev/null || fail "server died after the WebSocket probe"

echo "6. Hostile header probes that previously crashed the server..."
# Non-ASCII bytes in Authorization (UTF-8 byte-slicing trap in auth parsing)
expect_answer_and_alive "Authorization: €€€" -H "Authorization: €€€" "$BASE/camp/"
expect_answer_and_alive "Authorization: Bearer €€€" -H "Authorization: Bearer €€€" "$BASE/accounts/login/"
# Non-ASCII bytes inside an Accept-Language q-value (locale negotiation trap)
expect_answer_and_alive "Accept-Language: es;q=0.12é" -H "Accept-Language: es;q=0.12é" "$BASE/camp/"
# Server must still be healthy after every hostile probe
expect_status 200 "$BASE/healthz"

echo "7. Sending SIGTERM and verifying graceful exit within ${SHUTDOWN_TIMEOUT_SECS}s..."
kill -TERM "$SERVER_PID"
deadline=$((SECONDS + SHUTDOWN_TIMEOUT_SECS))
while kill -0 "$SERVER_PID" 2>/dev/null; do
    if (( SECONDS >= deadline )); then
        fail "server did not exit within ${SHUTDOWN_TIMEOUT_SECS}s of SIGTERM"
    fi
    sleep 0.1
done
exit_code=0
wait "$SERVER_PID" || exit_code=$?
SERVER_PID=""
[[ "$exit_code" -eq 0 ]] || fail "server exited with status $exit_code after SIGTERM (expected 0)"
echo "smoke: PASS"
