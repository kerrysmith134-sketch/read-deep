#!/usr/bin/env bash
# End-to-end BYOK check against a local SSE stub (no real key, no internet).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
PORT_FILE="$TMP/port"
LOG_FILE="$TMP/requests.jsonl"

python3 "$ROOT/scripts/sse_stub_server.py" --port-file "$PORT_FILE" --log "$LOG_FILE" &
SERVER_PID=$!
cleanup() {
  kill "$SERVER_PID" 2>/dev/null || true
  wait "$SERVER_PID" 2>/dev/null || true
  rm -rf "$TMP"
}
trap cleanup EXIT

for _ in $(seq 1 50); do
  [[ -s "$PORT_FILE" ]] && break
  sleep 0.1
done

PORT="$(cat "$PORT_FILE")"
echo "stub listening on 127.0.0.1:$PORT"

READDEEP_SSE_URL="http://127.0.0.1:$PORT" \
READDEEP_SSE_LOG="$LOG_FILE" \
swift test --package-path "$ROOT/Packages/ReadDeepCore" --disable-sandbox \
  --filter LiveBYOKIntegration

echo "--- recorded request ---"
python3 - "$LOG_FILE" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    entry = json.loads(handle.readline())
print("path:", entry["path"])
print("authorization:", entry["authorization"])
print("accept:", entry["accept"])
body = json.loads(entry["body"])
print("model:", body.get("model"), "stream:", body.get("stream"),
      "response_format:", body.get("response_format"))
PY
