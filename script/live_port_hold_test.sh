#!/usr/bin/env bash
set -euo pipefail

REQUESTED_PORT="${RUNTIME_RADAR_TEST_PORT:-5000}"
HOST="${RUNTIME_RADAR_TEST_HOST:-127.0.0.1}"
RESULT_FILE="$(mktemp "${TMPDIR:-/tmp}/runtime-radar.XXXXXX.json")"
SERVER_PID=""

pick_free_port() {
  python3 - <<'PY'
import socket

with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
}

cleanup() {
  rm -f "$RESULT_FILE"
  if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" >/dev/null 2>&1; then
    kill "$SERVER_PID" >/dev/null 2>&1 || true
    wait "$SERVER_PID" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

if [[ "$REQUESTED_PORT" == "auto" ]]; then
  PORT="$(pick_free_port)"
else
  PORT="$REQUESTED_PORT"
fi

if ! [[ "$PORT" =~ ^[0-9]+$ ]]; then
  echo "RUNTIME_RADAR_TEST_PORT must be a number or 'auto'."
  exit 2
fi

LOG_FILE="${TMPDIR:-/tmp}/runtime-radar-live-port-${PORT}.log"

if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "Port $PORT is already in use; choose another with RUNTIME_RADAR_TEST_PORT=<port> or RUNTIME_RADAR_TEST_PORT=auto."
  lsof -nP -iTCP:"$PORT" -sTCP:LISTEN
  exit 2
fi

python3 -m http.server "$PORT" --bind "$HOST" >"$LOG_FILE" 2>&1 &
SERVER_PID="$!"

sleep 1

swift run runtime-radar --json >"$RESULT_FILE"

python3 - "$RESULT_FILE" "$PORT" <<'PY'
import json
import sys

path = sys.argv[1]
port = int(sys.argv[2])

with open(path, "r", encoding="utf-8") as handle:
    services = json.load(handle)

matches = [
    service for service in services
    if service.get("port") == port and service.get("status") == "live"
]

if not matches:
    print(f"Expected a live service on port {port}, but runtime-radar did not report one.")
    print(json.dumps(services, indent=2, sort_keys=True))
    sys.exit(1)

service = matches[0]
print(f"PASS live port {port}: {service.get('name')} {service.get('host')}:{service.get('port')}")
PY
