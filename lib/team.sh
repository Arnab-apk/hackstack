#!/usr/bin/env bash
# Team topology and agent startup.

specialist_role() {
  case "$TYPE" in
    ai) printf 'ai' ;;
    web) printf 'frontend' ;;
    *) printf '' ;;
  esac
}

team_roles() {
  case "$TEAM" in
    solo) printf 'pilot\n' ;;
    duo) printf 'lead\nbuilder\n' ;;
    full)
      printf 'lead\nbuilder\n'
      local s; s="$(specialist_role)"; [[ -n "$s" ]] && printf '%s\n' "$s"
      printf 'qa\ncritic\npitch\n'
      ;;
    squad|*)
      printf 'lead\nbuilder\n'
      local s; s="$(specialist_role)"; [[ -n "$s" ]] && printf '%s\n' "$s"
      printf 'qa\n'
      ;;
  esac
}

role_exists() {
  local want="$1" r
  while IFS= read -r r; do
    [[ "$r" == "$want" ]] && return 0
  done < <(team_roles)
  return 1
}

agent_name_for() {
  local role="$1" slug prefix
  slug="$(jq -r '.slug' "$CONFIG")"
  prefix="${slug:0:22}"
  printf '%s-%s' "$prefix" "$role" | cut -c1-32
}

unique_agent_name() {
  local base="$1" candidate="$1" n=2 out
  while out="$(hcmd agent get "$candidate" 2>/dev/null)" && [[ -n "$out" ]]; do
    if (( n <= 9 )); then
      candidate="${base:0:30}-$n"
    else
      candidate="${base:0:26}-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')"
    fi
    n=$((n + 1))
  done
  printf '%s' "$candidate"
}

# initial_prompt <role>
initial_prompt() {
  local role="$1" idea="" brief
  brief="$(cat "$HACK_HOME/roles/$role.md" 2>/dev/null || printf 'Work on the demo path.')"
  [[ -f "$PROJECT/.hack/idea.md" ]] && idea="$(cat "$PROJECT/.hack/idea.md")"
  cat <<EOF
You are the $role on hackathon project "$NAME".

Project root: $PROJECT
Deadline: $DEADLINE UTC ($TIMEBOX_HOURS hour timebox)
Rough idea from the human:
${idea:-See docs/BRIEF.md}

Read, in this order: AGENTS.md, docs/BRIEF.md, docs/PLAN.md, docs/STACK.md, docs/TASKS.md, docs/DECISIONS.md, docs/PITCH_QA.md, docs/JOURNAL.md.

Your role brief:
$brief

Rules for this first turn:
- Do not write application code yet. Read the docs and inspect the repo.
- Claim a task on docs/TASKS.md only if the lead has assigned one; otherwise wait.
- Reply with exactly five lines: STATUS, DID, NEXT, BLOCKER, FILES.
- The lead will send your first real task through the orchestrator.
EOF
}

# start_one <role> <pane>
start_one() {
  local role="$1" pane="$2" name status="ok"
  name="$(unique_agent_name "$(agent_name_for "$role")")"
  if ! hcmd agent start "$name" --kind "$KIND" --pane "$pane" --timeout 90000 >/dev/null 2>&1; then
    status="failed"
    warn "Could not start $role in $pane (agent may still be loading)."
  fi
  save_config --arg role "$role" --arg name "$name" --arg pane "$pane" --arg kind "$KIND" --arg status "$status" \
    '.agents[$role] = {name:$name, pane:$pane, kind:$kind, status:$status}'
  printf '%s' "$name"
}

team_up_herdr() {
  require_herdr
  load_config

  if workspace_alive "$WORKSPACE_ID"; then
    ok "Team already running in workspace $WORKSPACE_ID."
    log "Use 'hack status' or 'hack focus'."
    return 0
  fi

  local roles=() role
  mapfile -t roles < <(team_roles)
  [[ ${#roles[@]} -eq 0 ]] && die "No roles for team profile '$TEAM'."

  local ws_json ws root
  ws_json="$(hcmd workspace create --cwd "$PROJECT" --label "hack: $NAME" --no-focus)"
  ws="$(jq -r '.result.workspace.workspace_id' <<<"$ws_json")"
  root="$(jq -r '.result.root_pane.pane_id' <<<"$ws_json")"
  [[ -z "$ws" || "$ws" == "null" ]] && die "Could not create herdr workspace."
  save_config --arg ws "$ws" '.workspace_id = $ws'

  local -A panes=() names=()
  local first="${roles[0]}"
  panes[$first]="$root"

  if role_exists builder; then
    local tj; tj="$(hcmd tab create --workspace "$ws" --cwd "$PROJECT" --label build --no-focus)"
    panes[builder]="$(jq -r '.result.root_pane.pane_id' <<<"$tj")"
  fi

  local spec; spec="$(specialist_role)"
  if [[ -n "$spec" ]] && [[ -n "${panes[builder]:-}" ]]; then
    local sj; sj="$(hcmd pane split --pane "${panes[builder]}" --direction right --cwd "$PROJECT" --no-focus)"
    panes[$spec]="$(jq -r '.result.pane.pane_id' <<<"$sj")"
  fi

  if role_exists qa; then
    local qj; qj="$(hcmd tab create --workspace "$ws" --cwd "$PROJECT" --label qa --no-focus)"
    panes[qa]="$(jq -r '.result.root_pane.pane_id' <<<"$qj")"
  fi

  if role_exists critic; then
    local cj; cj="$(hcmd pane split --pane "${panes[qa]:-$root}" --direction down --cwd "$PROJECT" --no-focus)"
    panes[critic]="$(jq -r '.result.pane.pane_id' <<<"$cj")"
  fi

  if role_exists pitch; then
    local pj; pj="$(hcmd tab create --workspace "$ws" --cwd "$PROJECT" --label pitch --no-focus)"
    panes[pitch]="$(jq -r '.result.root_pane.pane_id' <<<"$pj")"
  fi

  local rj; rj="$(hcmd tab create --workspace "$ws" --cwd "$PROJECT" --label run --no-focus)"
  local run_pane; run_pane="$(jq -r '.result.root_pane.pane_id' <<<"$rj")"
  save_config --arg pane "$run_pane" '.run_pane = $pane'

  info "Starting ${#roles[@]} agents in $ws …"
  for role in "${roles[@]}"; do
    [[ -z "${panes[$role]:-}" ]] && continue
    names[$role]="$(start_one "$role" "${panes[$role]}")"
    log "  $role → ${names[$role]} (${panes[$role]})"
  done

  # Send the role brief to all agents in parallel and wait for them to settle,
  # so the first orchestrated cycle starts from a clean idle team.
  local -a brief_pids=()
  for role in "${roles[@]}"; do
    [[ -z "${names[$role]:-}" ]] && continue
    (
      hcmd agent prompt "${names[$role]}" "$(initial_prompt "$role")" \
        --wait --timeout "${HACK_INIT_TIMEOUT:-240000}" >/dev/null 2>&1
    ) &
    brief_pids+=("$!")
  done
  local bpid
  for bpid in "${brief_pids[@]}"; do wait "$bpid" 2>/dev/null || true; done
  ok "Agents briefed."

  save_config --argjson roles "$(printf '%s\n' "${roles[@]}" | jq -R . | jq -s .)" '.roles = $roles'

  ok "Team is up in workspace $ws."
  log "  tabs: lead/build/qa/run (split panes for specialist + critic)"
  log "  next: hack next        # run one orchestrated cycle"
  log "        hack auto        # run cycles until the demo is ready"
  log "        hack status      # watch the team"
}

team_down_herdr() {
  load_config
  [[ -z "$WORKSPACE_ID" ]] && die "No workspace recorded for this project."
  hcmd workspace close "$WORKSPACE_ID" >/dev/null
  save_config '.workspace_id = null | .run_pane = null | .agents = {}'
  ok "Closed workspace $WORKSPACE_ID. Project files are untouched."
}
