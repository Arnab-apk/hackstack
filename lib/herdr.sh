#!/usr/bin/env bash
# Herdr API wrappers. All layout/agent control goes through here.

in_herdr() { [[ "${HERDR_ENV:-}" == "1" ]] && have herdr; }

# hcmd — run herdr, or print the command in dry-run mode.
hcmd() {
  if [[ "${HACK_DRY_RUN:-0}" == "1" ]]; then
    printf '+ herdr %s\n' "$*" >&2
    return 0
  fi
  herdr "$@"
}

# hjson <jq-filter> <herdr args...>
hjson() {
  local filter="$1"; shift
  local out
  out="$(hcmd "$@")" || return $?
  [[ -z "$out" ]] && return 0
  jq -r "$filter" <<<"$out"
}

require_herdr() {
  have herdr || die "herdr is not installed (or not in PATH)."
  in_herdr || die "Not running inside a herdr pane (HERDR_ENV != 1). Run 'hack new ... --no-agents' and start the team from inside herdr."
}

# Print herdr agents in this workspace as JSON.
workspace_agents_json() {
  local ws="$1"
  hcmd agent list 2>/dev/null | jq -c --arg ws "$ws" \
    '[.result.agents[]? | select(.workspace_id == $ws)]'
}

# status <role> — human-readable state for one role, empty if not running.
agent_state() {
  local name="$1" out
  out="$(hcmd agent get "$name" 2>/dev/null || true)"
  [[ -z "$out" ]] && { printf 'down'; return 0; }
  jq -r '.result.agent.agent_status // "unknown"' <<<"$out" 2>/dev/null || printf 'unknown'
}

agent_pane() {
  local name="$1" out
  out="$(hcmd agent get "$name" 2>/dev/null || true)"
  [[ -z "$out" ]] && { printf ''; return 0; }
  jq -r '.result.agent.pane_id // empty' <<<"$out" 2>/dev/null || true
}

agent_title() {
  local name="$1" out
  out="$(hcmd agent get "$name" 2>/dev/null || true)"
  [[ -z "$out" ]] && { printf ''; return 0; }
  jq -r '.result.agent.terminal_title_stripped // ""' <<<"$out" 2>/dev/null || true
}

workspace_alive() {
  local ws="$1" out
  [[ -z "$ws" ]] && return 1
  out="$(hcmd workspace get "$ws" 2>/dev/null || true)"
  [[ -n "$out" ]] || return 1
  jq -e '.result.workspace.workspace_id' >/dev/null 2>&1 <<<"$out"
}

# Focus the project workspace without stealing focus if we're already there.
focus_workspace() {
  local ws="$1"
  [[ -z "$ws" ]] && die "No workspace recorded for this project. Run 'hack team' first."
  hcmd workspace focus "$ws" >/dev/null
}
