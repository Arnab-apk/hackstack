#!/usr/bin/env bash
# Pluggable agent backends: "herdr" (interactive panes) or "cli" (headless agents).
# Everything above this file talks in terms of roles, never panes or agent names.

declare -gA ASYNC_PIDS=()

backend_kind() {
  if [[ -z "${CONFIG:-}" || ! -f "${CONFIG:-}" ]]; then load_config; fi
  jq -r '.backend // "herdr"' "$CONFIG"
}
is_herdr_backend() { [[ "$(backend_kind)" == "herdr" ]]; }

agent_mode_label() {
  if [[ "${HACK_SAFE:-0}" == "1" ]]; then printf 'safe (edits only, no bypass)'; else printf 'auto-approve (HACK_SAFE=1 for narrow permissions)'; fi
}

# Which backend should a new project use?
resolve_backend() {
  local requested="${1:-auto}"
  case "$requested" in
    auto)
      if in_herdr; then printf 'herdr'; else printf 'cli'; fi
      ;;
    herdr|cli) printf '%s' "$requested" ;;
    *) die "Unknown backend '$requested' (use auto, herdr, or cli)." ;;
  esac
}

agent_bin_available() {
  case "$1" in
    claude|codex|opencode|gemini) have "$1" ;;
    *) return 1 ;;
  esac
}

# Pick an installed agent CLI. Order: claude, codex, opencode, gemini.
resolve_agent_kind() {
  local requested="${1:-auto}" k
  if [[ "$requested" != "auto" ]]; then
    agent_bin_available "$requested" || warn "Agent CLI '$requested' is not in PATH (will fail when the team runs)."
    printf '%s' "$requested"
    return 0
  fi
  for k in claude codex opencode gemini; do
    if agent_bin_available "$k"; then printf '%s' "$k"; return 0; fi
  done
  printf 'claude'
}

# ---------------------------------------------------------------------------
# Process-group helpers (CLI backend)
# ---------------------------------------------------------------------------

# Emit a command prefix that starts the target in its own process group.
pg_prefix() {
  if have setsid; then printf 'setsid'; fi
}

# kill_pg <pgid> — terminate a whole headless agent process group.
kill_pg() {
  local pgid="$1"
  [[ "$pgid" =~ ^[0-9]+$ ]] || return 0
  kill -TERM -- "-$pgid" 2>/dev/null || return 0
  local i
  for i in 1 2 3 4 5; do
    kill -0 -- "-$pgid" 2>/dev/null || return 0
    sleep 0.2
  done
  kill -KILL -- "-$pgid" 2>/dev/null || true
}

# kill_all_runs [project] — stop every recorded headless agent group.
kill_all_runs() {
  local proj="${1:-$PROJECT}" f pgid
  for f in "$proj"/.hack/runs/*.pid; do
    [[ -f "$f" ]] || continue
    pgid="$(cat "$f" 2>/dev/null || true)"
    [[ -n "$pgid" ]] && kill_pg "$pgid"
    rm -f "$f"
  done
}

# ---------------------------------------------------------------------------
# Unified role API
# ---------------------------------------------------------------------------

# role_state <role> → working | idle | done | error | blocked | down
role_state() {
  local role="$1"
  if [[ -z "$role" ]]; then printf 'down'; return 0; fi
  if is_herdr_backend; then
    local name; name="$(jq -r --arg r "$role" '.agents[$r].name // empty' "$CONFIG")"
    if [[ -z "$name" ]]; then printf 'down'; return 0; fi
    local out; out="$(hcmd agent get "$name" 2>/dev/null || true)"
    if [[ -z "$out" ]]; then printf 'down'; return 0; fi
    jq -r '.result.agent.agent_status // "unknown"' <<<"$out" 2>/dev/null || printf 'unknown'
  else
    local pidfile="$PROJECT/.hack/runs/$role.pid"
    if [[ -f "$pidfile" ]]; then
      local pid; pid="$(cat "$pidfile" 2>/dev/null || true)"
      if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then printf 'working'; return 0; fi
    fi
    local runfile="$PROJECT/.hack/runs/$role.json"
    if [[ -f "$runfile" ]]; then
      if jq -e '.ok == true' "$runfile" >/dev/null 2>&1; then printf 'done'; else printf 'error'; fi
    else
      printf 'idle'
    fi
  fi
}

# Human-readable label for a role.
role_label() {
  local role="$1"
  if is_herdr_backend; then
    local nm; nm="$(jq -r --arg r "$role" '.agents[$r].name // "-"' "$CONFIG")"
    local st; st="$(jq -r --arg r "$role" '.agents[$r].status // empty' "$CONFIG")"
    if [[ -n "$nm" && -n "$st" ]]; then printf '%s [%s]' "$nm" "$st"; else printf '%s' "$nm"; fi
  else
    printf '%s [%s cli]' "$role" "$KIND"
  fi
}

# Quiet foreground run (used for the lead cycle). Returns agent exit code;
# treats a timeout or missing plan as failure.
role_prompt_sync() {
  local role="$1" prompt="$2" timeout_ms="${3:-900000}"
  if is_herdr_backend; then
    local name; name="$(jq -r --arg r "$role" '.agents[$r].name // empty' "$CONFIG")"
    [[ -z "$name" ]] && return 1
    hcmd agent prompt "$name" "$prompt" --wait --timeout "$timeout_ms" >/dev/null 2>&1
  else
    cli_run_fg "$role" "$prompt" quiet "" "$timeout_ms"
  fi
}

# Start an action without blocking; wait for it later with role_wait_async.
role_send_async() {
  local role="$1" prompt="$2"
  if is_herdr_backend; then
    local name; name="$(jq -r --arg r "$role" '.agents[$r].name // empty' "$CONFIG")"
    [[ -z "$name" ]] && return 1
    mkdir -p "$PROJECT/.hack/runs"
    local exitfile="$PROJECT/.hack/runs/$role.prompt.exit"
    rm -f "$exitfile"
    (
      set +e
      hcmd agent prompt "$name" "$prompt" --wait --timeout "${HACK_ACTION_TIMEOUT:-1800000}" >/dev/null 2>&1
      printf '%s' "$?" >"$exitfile"
    ) &
    ASYNC_PIDS[$role]=$!
  else
    cli_run_bg "$role" "$prompt"
  fi
}

role_wait_async() {
  local role="$1"
  local pid="${ASYNC_PIDS[$role]:-}"
  if [[ -n "$pid" ]]; then
    wait "$pid" 2>/dev/null || true
  fi
  unset 'ASYNC_PIDS[$role]' 2>/dev/null || true
  if is_herdr_backend; then
    local ef="$PROJECT/.hack/runs/$role.prompt.exit"
    if [[ -f "$ef" ]]; then
      local erc; erc="$(cat "$ef" 2>/dev/null || true)"
      if [[ -n "$erc" && "$erc" != "0" ]]; then
        warn "$role: herdr prompt exited $erc (timeout, or agent is blocked/working)."
      fi
      rm -f "$ef"
    fi
  fi
}

# Foreground ask; streams output in CLI mode (with --wait herdr waits for settle).
role_ask() {
  local role="$1" prompt="$2" wait="${3:-0}"
  if is_herdr_backend; then
    local name; name="$(jq -r --arg r "$role" '.agents[$r].name // empty' "$CONFIG")"
    [[ -z "$name" ]] && die "Role '$role' is not running. Run 'hack team' first."
    local -a extra=()
    if [[ "$wait" == "1" ]]; then extra=(--wait --timeout "${HACK_ACTION_TIMEOUT:-1800000}"); fi
    hcmd agent prompt "$name" "$prompt" "${extra[@]}"
  else
    cli_run_fg "$role" "$prompt" stream "" "${HACK_ACTION_TIMEOUT:-1800000}"
  fi
}

role_read() {
  local role="$1" lines="${2:-80}"
  if is_herdr_backend; then
    local name; name="$(jq -r --arg r "$role" '.agents[$r].name // empty' "$CONFIG")"
    [[ -z "$name" ]] && die "Role '$role' is not running. Run 'hack team' first."
    hcmd agent read "$name" --source recent-unwrapped --lines "$lines"
  else
    local log="$PROJECT/.hack/logs/$role.log"
    [[ -f "$log" ]] || die "No log yet for '$role'. Run 'hack next' or 'hack ask $role \"...\"' first."
    tail -n "$lines" "$log"
  fi
}

# ---------------------------------------------------------------------------
# CLI backend (headless agents)
# ---------------------------------------------------------------------------

# build_agent_cmd <kind> <prompt>
# Sets global AGENT_CMD. Default mode auto-approves tool use so headless agents
# can edit and run the project. Set HACK_SAFE=1 for narrower edit-only modes.
build_agent_cmd() {
  local kind="$1" prompt="$2"
  local var="HACK_$(printf '%s' "$kind" | tr '[:lower:]' '[:upper:]')_ARGS"
  local -a extra=()
  if [[ -n "${!var:-}" ]]; then read -r -a extra <<<"${!var}"; fi
  local safe="${HACK_SAFE:-0}"
  case "$kind" in
    claude)
      if [[ "$safe" == "1" ]]; then
        AGENT_CMD=(claude -p --permission-mode acceptEdits "${extra[@]}" "$prompt")
      else
        AGENT_CMD=(claude -p --dangerously-skip-permissions "${extra[@]}" "$prompt")
      fi ;;
    codex)
      if [[ "$safe" == "1" ]]; then
        AGENT_CMD=(codex exec --sandbox workspace-write "${extra[@]}" "$prompt")
      else
        AGENT_CMD=(codex exec --dangerously-bypass-approvals-and-sandbox "${extra[@]}" "$prompt")
      fi ;;
    opencode)
      AGENT_CMD=(opencode run --auto "${extra[@]}" "$prompt") ;;
    gemini)
      if [[ "$safe" == "1" ]]; then
        AGENT_CMD=(gemini -p "$prompt" --approval-mode auto_edit "${extra[@]}")
      else
        AGENT_CMD=(gemini -p "$prompt" --yolo "${extra[@]}")
      fi ;;
    *)
      die "Unsupported agent kind '$kind' for the cli backend (use claude, codex, opencode, or gemini)." ;;
  esac
}

cli_write_run() {
  local role="$1" rc="$2" proj="${3:-${PROJECT}}"
  local runfile="$proj/.hack/runs/$role.json"
  jq -n --arg role "$role" --arg kind "$KIND" --arg ts "$(now_utc)" --argjson exit "$rc" \
    '{role:$role, kind:$kind, finished_at:$ts, exit:$exit, ok:($exit==0)}' >"$runfile.tmp" \
    && mv "$runfile.tmp" "$runfile"
  rm -f "$proj/.hack/runs/$role.pid"
}

# Start a timestamped log file for a role and point <role>.log at it.
cli_log_for() {
  local role="$1" proj="$2" stamp actual
  stamp="$(date -u +%Y%m%d-%H%M%S)"
  actual="$proj/.hack/logs/$role-$stamp.log"
  ln -sfn "$(basename "$actual")" "$proj/.hack/logs/$role.log"
  printf '%s' "$actual"
}

# Environment passed to every headless agent.
cli_agent_env() {
  local role="$1" proj="$2"
  printf '%s\n' \
    "HACK_ROLE=$role" \
    "HACK_PROJECT=$proj" \
    "HACK_HOME=$HACK_HOME" \
    "PATH=$HACK_HOME/bin:$PATH"
}

# cli_run_bg <role> <prompt>
cli_run_bg() {
  local role="$1" prompt="$2" proj="$PROJECT" kind="$KIND" log rc
  mkdir -p "$proj/.hack/logs" "$proj/.hack/runs"
  log="$(cli_log_for "$role" "$proj")"
  build_agent_cmd "$kind" "$prompt"
  local -a prefix=()
  if have setsid; then prefix=(setsid); fi
  local -a agent_env=()
  while IFS= read -r line; do agent_env+=("$line"); done < <(cli_agent_env "$role" "$proj")

  (
    set +e
    cd "$proj" || exit 1
    printf '=== %s · %s · %s · cycle start %s ===\n' "$role" "$kind" "$(agent_mode_label)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >>"$log"
    env "${agent_env[@]}" "${prefix[@]}" timeout --kill-after=30 "${HACK_ROLE_TIMEOUT:-1800}" \
      "${AGENT_CMD[@]}" >>"$log" 2>&1 &
    apid=$!
    printf '%s' "$apid" >"$proj/.hack/runs/$role.pid"
    wait "$apid"
    rc=$?
    # Reap anything the agent spawned that is still in its process group.
    kill_pg "$apid" 2>/dev/null || true
    printf '\n=== %s exit %s at %s ===\n' "$role" "$rc" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >>"$log"
    PROJECT="$proj" KIND="$kind" cli_write_run "$role" "$rc" "$proj"
  ) &
  ASYNC_PIDS[$role]=$!
}

# cli_run_fg <role> <prompt> <stream|quiet> [ignored] [timeout_ms]
cli_run_fg() {
  local role="$1" prompt="$2" mode="${3:-stream}" _unused="${4:-}" timeout_ms="${5:-}"
  local proj="$PROJECT" kind="$KIND" log rc=0 timeout_s
  mkdir -p "$proj/.hack/logs" "$proj/.hack/runs"
  log="$(cli_log_for "$role" "$proj")"
  if [[ -n "$timeout_ms" ]]; then
    timeout_s=$(( timeout_ms / 1000 ))
    (( timeout_s < 30 )) && timeout_s=30
  else
    timeout_s="${HACK_ROLE_TIMEOUT:-1800}"
  fi
  build_agent_cmd "$kind" "$prompt"
  local -a prefix=()
  if have setsid; then prefix=(setsid); fi
  local -a agent_env=()
  while IFS= read -r line; do agent_env+=("$line"); done < <(cli_agent_env "$role" "$proj")

  {
    printf '=== %s · %s · %s · start %s ===\n' "$role" "$kind" "$(agent_mode_label)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  } >>"$log"

  local pid
  set +e
  if [[ "$mode" == "stream" ]]; then
    ( cd "$proj" && exec env "${agent_env[@]}" "${prefix[@]}" timeout --kill-after=30 "$timeout_s" \
        "${AGENT_CMD[@]}" ) > >(tee -a "$log") 2>&1 &
    pid=$!
    wait "$pid"; rc=$?
  else
    ( cd "$proj" && exec env "${agent_env[@]}" "${prefix[@]}" timeout --kill-after=30 "$timeout_s" \
        "${AGENT_CMD[@]}" ) >>"$log" 2>&1 &
    pid=$!
    printf '%s' "$pid" >"$proj/.hack/runs/$role.pid"
    wait "$pid"; rc=$?
  fi
  # Clean up any stragglers left in the agent's process group.
  kill_pg "$pid" 2>/dev/null || true
  set -e
  printf '\n=== %s exit %s at %s ===\n' "$role" "$rc" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >>"$log"
  if (( rc != 0 )) && [[ "$mode" != "stream" ]]; then
    if (( rc == 124 || rc == 137 )); then
      warn "$role ($kind) timed out after ${timeout_s}s. Last lines of .hack/logs/$role.log:"
    else
      warn "$role ($kind) exited with code $rc. Last lines of .hack/logs/$role.log:"
    fi
    tail -n 8 "$log" 2>/dev/null | sed 's/^/  /' >&2 || true
  fi
  cli_write_run "$role" "$rc"
  return "$rc"
}

# ---------------------------------------------------------------------------
# Backend lifecycle
# ---------------------------------------------------------------------------

backend_up() {
  load_config
  if is_herdr_backend; then
    team_up_herdr
  else
    if ! agent_bin_available "$KIND"; then
      die "Agent CLI '$KIND' is not in PATH. Install it or pass --kind claude|codex|opencode|gemini."
    fi
    load_config
    mapfile -t _roles < <(team_roles)
    save_config --argjson roles "$(printf '%s\n' "${_roles[@]}" | jq -R . | jq -s .)" '.roles = $roles | .agents = {}'
    mkdir -p "$PROJECT/.hack/logs" "$PROJECT/.hack/runs"
    ok "CLI team configured: ${_roles[*]} · agent: $KIND · mode: $(agent_mode_label)"
    log "  Each cycle runs the agents headless in $PROJECT; logs in .hack/logs/."
    log "  next: hack next   # one cycle   ·   hack auto   # loop until demo-ready"
  fi
}

backend_down() {
  load_config
  if is_herdr_backend; then
    team_down_herdr
  else
    kill_all_runs "$PROJECT"
    ok "Stopped CLI agents (if any). Project files are untouched."
  fi
}
