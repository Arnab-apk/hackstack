#!/usr/bin/env bash
# Shared helpers for hackstack.

HACK_VERSION="0.1.0"

if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'
  C_DIM=$'\033[2m'
  C_BOLD=$'\033[1m'
  C_BLUE=$'\033[34m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
  C_MAGENTA=$'\033[35m'
else
  C_RESET="" C_DIM="" C_BOLD="" C_BLUE="" C_GREEN="" C_YELLOW="" C_RED="" C_MAGENTA=""
fi

log()  { printf '%s\n' "$*"; }
info() { printf '%s%s%s\n' "$C_BLUE" "$*" "$C_RESET"; }
ok()   { printf '%s%s%s\n' "$C_GREEN" "$*" "$C_RESET"; }
warn() { printf '%s%s%s\n' "$C_YELLOW" "$*" "$C_RESET" >&2; }
die()  { printf '%s%s%s\n' "$C_RED" "$*" "$C_RESET" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }
need() { have "$1" || die "Missing dependency: $1"; }

slugify() {
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' \
    | cut -c1-48
}

now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# ---------------------------------------------------------------------------
# Project discovery
# ---------------------------------------------------------------------------

# Walk up from $PWD looking for .hack/config.json unless HACK_PROJECT is set.
project_root() {
  if [[ -n "${HACK_PROJECT:-}" ]]; then
    [[ -f "$HACK_PROJECT/.hack/config.json" ]] || die "HACK_PROJECT has no .hack/config.json: $HACK_PROJECT"
    printf '%s\n' "$HACK_PROJECT"
    return 0
  fi
  local dir="$PWD"
  while [[ "$dir" != "/" ]]; do
    if [[ -f "$dir/.hack/config.json" ]]; then
      printf '%s\n' "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  die "Not inside a hackstack project (no .hack/config.json). Run 'hack new <name>' or 'hack init'."
}

# Load config into globals. Requires project_root() to have succeeded.
load_config() {
  PROJECT="$(project_root)"
  CONFIG="$PROJECT/.hack/config.json"
  [[ -f "$CONFIG" ]] || die "Missing $CONFIG"
  NAME="$(jq -r '.name' "$CONFIG")"
  TYPE="$(jq -r '.type' "$CONFIG")"
  TEAM="$(jq -r '.team' "$CONFIG")"
  KIND="$(jq -r '.kind' "$CONFIG")"
  TIMEBOX_HOURS="$(jq -r '.timebox_hours' "$CONFIG")"
  STARTED_AT="$(jq -r '.started_at' "$CONFIG")"
  DEADLINE="$(jq -r '.deadline' "$CONFIG")"
  DEV_COMMAND="$(jq -r '.dev_command // empty' "$CONFIG")"
  WORKSPACE_ID="$(jq -r '.workspace_id // empty' "$CONFIG")"
  RUN_PANE="$(jq -r '.run_pane // empty' "$CONFIG")"
  ORCH="$PROJECT/.hack/orchestrator.json"
  LOCK="$PROJECT/.hack/.lock"
  NEXT_JSON="$PROJECT/.hack/next.json"
}

save_config() {
  local tmp="$CONFIG.tmp"
  jq "$@" "$CONFIG" >"$tmp" && mv "$tmp" "$CONFIG"
}

# ---------------------------------------------------------------------------
# Time helpers
# ---------------------------------------------------------------------------

deadline_epoch() { date -d "$DEADLINE" +%s 2>/dev/null || date -j -f "%Y-%m-%dT%H:%M:%SZ" "$DEADLINE" +%s; }

seconds_left() {
  local now left
  now="$(date +%s)"
  left=$(( $(deadline_epoch) - now ))
  printf '%s' "$left"
}

human_duration() {
  local s="$1" sign=""
  if (( s < 0 )); then sign="-"; s=$(( -s )); fi
  local d=$(( s / 86400 )) h=$(( (s % 86400) / 3600 )) m=$(( (s % 3600) / 60 ))
  if (( d > 0 )); then printf '%s%dd %dh %dm' "$sign" "$d" "$h" "$m"
  elif (( h > 0 )); then printf '%s%dh %dm' "$sign" "$h" "$m"
  else printf '%s%dm' "$sign" "$m"; fi
}

time_left_line() {
  local left; left="$(seconds_left)"
  if (( left < 0 )); then
    printf '%sOVERTIME by %s%s' "$C_RED" "$(human_duration "$left")" "$C_RESET"
  elif (( left < 3600 )); then
    printf '%s%s left%s' "$C_RED" "$(human_duration "$left")" "$C_RESET"
  elif (( left < 6 * 3600 )); then
    printf '%s%s left%s' "$C_YELLOW" "$(human_duration "$left")" "$C_RESET"
  else
    printf '%s%s left%s' "$C_GREEN" "$(human_duration "$left")" "$C_RESET"
  fi
}

# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------

# render <file> — replaces {{NAME}}, {{TYPE}}, {{DATE}}, {{TIMEBOX}}, {{DEADLINE}}, {{PROJECT}}
# Literal replacement (safe for ideas/names containing &, |, \, newlines).
render() {
  python3 - "$1" "$NAME" "$TYPE" "$(date -u +%Y-%m-%d)" "$TIMEBOX_HOURS" "$DEADLINE" "$PROJECT" <<'PY'
import sys
path, name, typ, date, timebox, deadline, project = sys.argv[1:8]
s = open(path, encoding="utf-8").read()
for key, val in {"NAME": name, "TYPE": typ, "DATE": date, "TIMEBOX": timebox, "DEADLINE": deadline, "PROJECT": project}.items():
    s = s.replace("{{" + key + "}}", val)
sys.stdout.write(s)
PY
}
