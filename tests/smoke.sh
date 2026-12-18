#!/usr/bin/env bash
# End-to-end smoke test with a fake headless agent. No network, no real model calls.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HACK="$HERE/bin/hack"
BASE="${TMPDIR:-/tmp}/opencode"
mkdir -p "$BASE"
TMP="$(mktemp -d "$BASE/hackstack-smoke.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf 'ok: %s\n' "$*"; }

# Fake agent CLI on PATH.
mkdir -p "$TMP/bin"
cp "$HERE/tests/fake-claude.sh" "$TMP/bin/claude"
chmod +x "$TMP/bin/claude"
export PATH="$TMP/bin:$PATH"
unset HERDR_ENV || true

# 1. start (CLI backend, scaffold + team, no cycle)
"$HACK" start "an app that helps students find study buddies" \
  --name smoke --dir "$TMP/proj" --backend cli --kind claude --timebox 2 --no-cycle >/dev/null
cd "$TMP/proj"
[[ -f .hack/config.json ]] || fail "config missing"
[[ -f docs/BRIEF.md && -f docs/PLAN.md && -f docs/TASKS.md && -f AGENTS.md ]] || fail "docs missing"
[[ "$(jq -r '.backend' .hack/config.json)" == "cli" ]] || fail "backend not cli"
[[ "$(jq -r '.type' .hack/config.json)" == "web" ]] || fail "type detection"
grep -q "study buddies" docs/BRIEF.md || fail "idea not in brief"
pass "scaffold + auto type + brief"

# 2. team (CLI backend)
"$HACK" team >/dev/null
[[ "$(jq -r '.roles | join(",")' .hack/config.json)" == "lead,builder,frontend,qa" ]] || fail "roles wrong: $(jq -c .roles .hack/config.json)"
pass "cli team roles"

# 3. one cycle: fake lead writes next.json, actions run in parallel
"$HACK" next >/dev/null
[[ "$(jq -r '.cycles' .hack/orchestrator.json)" == "1" ]] || fail "cycle not recorded"
jq -e '.ok == true' .hack/runs/builder.json >/dev/null || fail "builder run failed"
jq -e '.ok == true' .hack/runs/qa.json >/dev/null || fail "qa run failed"
[[ -f built.txt && -f qa.txt ]] || fail "action outputs missing"
pass "orchestrated cycle (lead -> builder + qa)"

# 4. autopilot stops when the lead says stop
"$HACK" auto --max-cycles 3 >/dev/null
[[ "$(jq -r '.cycles' .hack/orchestrator.json)" == "2" ]] || fail "auto cycles wrong"
[[ "$(jq -r '.status' .hack/orchestrator.json)" == "done" ]] || fail "auto did not stop"
pass "autopilot stop contract"

# 5. board commands
"$HACK" task add "Smoke task" --owner qa >/dev/null
id="$("$HACK" task list | grep 'Smoke task' | sed -E 's/^\[.\] (T[0-9]+).*/\1/')"
[[ -n "$id" ]] || fail "task id not found"
"$HACK" task claim "$id" qa >/dev/null
"$HACK" task done "$id" >/dev/null
"$HACK" task list | grep -q "\[x\] $id" || fail "task not done"
pass "board add/claim/done"

# 6. status, checkpoint, report, ask all, read
"$HACK" status >/dev/null
"$HACK" checkpoint >/dev/null
"$HACK" report >/dev/null
[[ -s docs/REPORT.md ]] || fail "report missing"
"$HACK" read qa --lines 10 >/dev/null
"$HACK" ask lead "hello" >/dev/null
pass "status/checkpoint/report/read/ask"

# 7. templates actually run
"$HACK" new api-demo --type api --dir "$TMP/api" --backend cli --kind claude --no-agents --timebox 1 >/dev/null
(cd "$TMP/api" && python3 -m unittest -q test_store >/dev/null 2>&1) || fail "api template tests"
pass "api template tests"

"$HACK" new ai-demo --type ai --dir "$TMP/ai" --backend cli --kind claude --no-agents --timebox 1 >/dev/null
(cd "$TMP/ai" && env -u LLM_API_KEY python3 -m unittest -q test_llm >/dev/null 2>&1) || fail "ai template tests"
pass "ai template mock tests"

"$HACK" new cli-demo --type cli --dir "$TMP/cli" --backend cli --kind claude --no-agents --timebox 1 >/dev/null
(cd "$TMP/cli" && python3 -m unittest -q test_main >/dev/null 2>&1 && python3 main.py hack --json | grep -q 'Hello, hack') || fail "cli template"
pass "cli template tests"

# 8. web template server
PORT=38123 node "$TMP/proj/server.mjs" >"$TMP/web.log" 2>&1 &
web_pid=$!
for _ in $(seq 1 20); do
  curl -sf http://127.0.0.1:38123/api/health >/dev/null 2>&1 && break
  sleep 0.2
done
curl -sf http://127.0.0.1:38123/api/health | grep -q '"ok":true' || { kill "$web_pid" 2>/dev/null || true; fail "web health"; }
curl -sf http://127.0.0.1:38123/ | grep -q '<!doctype html>' || { kill "$web_pid" 2>/dev/null || true; fail "web index"; }
kill "$web_pid" 2>/dev/null || true
pass "web template server"

# 9. dry-run herdr backend does not create workspaces
HACK_DRY_RUN=1 "$HACK" new herdr-demo --type blank --dir "$TMP/herdr" --backend herdr --kind claude --no-agents --timebox 1 >/dev/null
[[ "$(jq -r '.backend' "$TMP/herdr/.hack/config.json")" == "herdr" ]] || fail "herdr backend config"
pass "herdr backend config (dry)"

printf '\nALL SMOKE TESTS PASSED\n'
