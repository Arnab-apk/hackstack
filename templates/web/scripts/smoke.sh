#!/usr/bin/env bash
# Smoke check: start the web server, hit /api/health and /, stop it.
set -euo pipefail
cd "$(dirname "$0")/.."
export PORT="${PORT:-38123}"
node server.mjs >/tmp/hack-smoke-web.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for _ in $(seq 1 25); do
  curl -fsS "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1 && break
  sleep 0.2
done
curl -fsS "http://127.0.0.1:$PORT/api/health" | grep -q '"ok":true'
curl -fsS "http://127.0.0.1:$PORT/" | grep -qi '<!doctype html>'
echo "smoke ok: web"
