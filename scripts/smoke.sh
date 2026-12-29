#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.blood:$PATH"
PORT="${SMOKE_PORT:-18765}"
BIN="/tmp/djugular-camp-smoke-bin"
LOG="/tmp/djugular-camp-smoke.log"

cleanup() {
    if [[ -n "${SERVER_PID:-}" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill -TERM "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    rm -f "$BIN" "$LOG"
}
trap cleanup EXIT

echo "1. Building src/camp..."
blood build src/camp -o "$BIN"

echo "2. Migrating and inspecting src/camp..."
"$BIN" migrate
"$BIN" inspect --json | grep -q '"coroner_active":true'
"$BIN" check --json | grep -q '"ok":true'
"$BIN" coroner list --json | grep -q '^\['

echo "3. Booting live camp server on 127.0.0.1:$PORT..."
"$BIN" runserver "127.0.0.1:$PORT" >"$LOG" 2>&1 &
SERVER_PID=$!

for _ in $(seq 1 40); do
    if curl -fsS "http://127.0.0.1:$PORT/healthz" >/dev/null 2>&1; then
        break
    fi
    sleep 0.25
done

echo "4. Probing healthz, readyz, index, non-ASCII, and spoofed X-Djugular-Peer..."
test "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/healthz")" = "200"
test "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/readyz")" = "200"
test "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/camp/")" = "200"
# Non-ASCII path/query must NEVER trap the server process (exit 101)
CODE_UTF8="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/camp/?q=Caf%C3%A9-%C3%A9")"
test "$CODE_UTF8" = "200"
# Spoofed X-Djugular-Peer must be stripped cleanly by server.blood
CODE_SPOOF="$(curl -s -o /dev/null -w '%{http_code}' -H "X-Djugular-Peer: 6.6.6.6" "http://127.0.0.1:$PORT/accounts/login/")"
test "$CODE_SPOOF" = "200"
# Server must still be alive after hostile probes
kill -0 "$SERVER_PID"

echo "5. Sending SIGTERM and verifying graceful exit..."
kill -TERM "$SERVER_PID"
wait "$SERVER_PID"
SERVER_PID=""
echo "smoke: PASS"
