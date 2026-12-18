#!/usr/bin/env bash
# Robustness tests with scripted fake agents: bad plans, needs-human, stalls, stop.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HACK="$HERE/bin/hack"
TMP="$(mktemp -d /tmp/opencode/hackstack-robust.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf 'ok: %s\n' "$*"; }

mkdir -p "$TMP/bin"
cat >"$TMP/bin/claude" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
prompt="${!#}"
case "${FAKE_MODE:-valid}" in
  badplan)
    printf '{"actions":[{"role":"ghost","prompt":"x"},{"role":"builder","prompt":"build"},{"role":"builder","prompt":"dup"},{"role":"qa","prompt":"q"},{"role":"builder","prompt":"3rd"},{"role":"qa","prompt":"4th"}]}' >.hack/next.json
    ;;
  invalid)
    printf 'not json' >.hack/next.json
    ;;
  human)
    printf '{"phase":"build","summary":"NEEDS HUMAN: which database should we use?","stop":true,"actions":[]}' >.hack/next.json
    ;;
  stall)
    printf '{"phase":"build","summary":"spin","stop":false,"actions":[]}' >.hack/next.json
    ;;
  *)
    if [[ "$prompt" == *"ORCHESTRATOR CYCLE"* ]]; then
      printf '{"phase":"discover","summary":"plan","stop":false,"actions":[{"role":"builder","prompt":"do build"}]}' >.hack/next.json
    fi
    ;;
esac
if [[ "$prompt" == *"do build"* ]]; then echo hi >built.txt; fi
echo "STATUS: done"
FAKE
chmod +x "$TMP/bin/claude"
export PATH="$TMP/bin:$PATH"
unset HERDR_ENV

# 1. invalid plan -> fallback, unknown/dup roles dropped, capped at 3
FAKE_MODE=badplan "$HACK" start "study app" --name r1 --dir "$TMP/r1" --backend cli --kind claude --timebox 2 --no-cycle >/dev/null
cd "$TMP/r1"
"$HACK" team >/dev/null
FAKE_MODE=badplan "$HACK" next >/dev/null 2>&1 || true
hist="$(jq -c '.actions | map(.role)' .hack/history/1-next.json)"
[[ "$hist" == '["builder","qa"]' ]] || fail "bad roles not filtered: $hist"
pass "plan validation filters unknown roles and dedupes"

# but a truly invalid next.json -> fallback defaults, only team roles
FAKE_MODE=invalid "$HACK" next >/dev/null 2>&1 || true
hist="$(jq -c '.actions | map(.role)' .hack/history/2-next.json)"
[[ "$hist" == '["lead"]' ]] || fail "fallback actions wrong: $hist"
pass "invalid next.json falls back to team-valid default actions"

# 2. NEEDS HUMAN stop
FAKE_MODE=human "$HACK" next >/dev/null
[[ "$(jq -r '.status' .hack/orchestrator.json)" == "needs_human" ]] || fail "needs_human status"
grep -q "which database" .hack/orchestrator.json || fail "question not stored"
pass "NEEDS HUMAN stop status"

# 3. stall detection in auto_loop
FAKE_MODE=stall HACK_CYCLE_INTERVAL=0 HACK_MAX_CYCLES=10 "$HACK" auto >/dev/null
[[ "$(jq -r '.status' .hack/orchestrator.json)" == "stalled" ]] || fail "stall not detected: $(jq -c . .hack/orchestrator.json)"
pass "stall detection stops autopilot"

# 4. board lock concurrency: 8 parallel adds all present
"$HACK" new boardtest --type blank --dir "$TMP/b" --backend cli --kind claude --no-agents --timebox 1 >/dev/null
cd "$TMP/b"
for i in $(seq 1 8); do "$HACK" task add "Parallel task $i" >/dev/null & done
wait
[[ "$("$HACK" task list | grep -c "Parallel task")" == "8" ]] || fail "lost board update: $("$HACK" task list | grep -c "Parallel task")"
"$HACK" task lint >/dev/null || fail "board lint"
pass "board locking under concurrent add"

# 5. name/idea with shell-special chars
"$HACK" new "R&D tools" --type blank --dir "$TMP/r&d" --backend cli --kind claude --no-agents --timebox 1 --idea 'notes & quizzes | "x" \ y' >/dev/null
grep -q 'notes & quizzes' "$TMP/r&d/docs/BRIEF.md" || fail "special chars in BRIEF"
grep -q 'notes & quizzes' "$TMP/r&d/README.md" || fail "special chars in README"
pass "special characters (R&D, &, |, backslash)"

printf '\nALL ROBUSTNESS TESTS PASSED\n'
