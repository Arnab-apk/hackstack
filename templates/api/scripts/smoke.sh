#!/usr/bin/env bash
# Smoke check: start the API server, hit /health and /api/items, stop it.
set -euo pipefail
cd "$(dirname "$0")/.."
export PORT="${PORT:-38124}"
./run.sh >/tmp/hack-smoke-api.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for _ in $(seq 1 25); do
  curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
  sleep 0.2
done
curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null
curl -fsS "http://127.0.0.1:$PORT/api/items" >/dev/null
echo "smoke ok: api"
