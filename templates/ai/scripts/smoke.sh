#!/usr/bin/env bash
# Smoke check: start the AI app (mock or live), hit /health and /api/chat.
set -euo pipefail
cd "$(dirname "$0")/.."
export PORT="${PORT:-38125}"
./run.sh >/tmp/hack-smoke-ai.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for _ in $(seq 1 25); do
  curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
  sleep 0.2
done
curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null
curl -fsS -X POST "http://127.0.0.1:$PORT/api/chat" -H 'content-type: application/json' \
  -d '{"message":"hello"}' | grep -q '"reply"'
echo "smoke ok: ai"
