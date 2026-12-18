#!/usr/bin/env bash
# Orchestration loop: phase clock, lead contract, dispatch, autopilot.

# ---------------------------------------------------------------------------
# Time / phase
# ---------------------------------------------------------------------------

elapsed_pct() {
  local start now total
  start="$(date -d "$STARTED_AT" +%s)"
  now="$(date +%s)"
  total=$(( TIMEBOX_HOURS * 3600 ))
  (( total <= 0 )) && { printf '100'; return; }
  printf '%s' $(( (now - start) * 100 / total ))
}

phase_name() {
  local pct; pct="$(elapsed_pct)"
  if (( pct < 15 )); then printf 'discover'
  elif (( pct < 65 )); then printf 'build'
  elif (( pct < 80 )); then printf 'integrate'
  elif (( pct < 90 )); then printf 'harden'
  elif (( pct <= 100 )); then printf 'demo'
  else printf 'overtime'
  fi
}

phase_goal() {
  case "$1" in
    discover) printf 'Fill the brief, cut scope to one demo moment, assign tasks.' ;;
    build) printf 'Make the demo happy path run end to end.' ;;
    integrate) printf 'Connect the real data/model behind the existing interface; keep the mock fallback.' ;;
    harden) printf 'Handle errors and empty states, seed data, fix only demo-path bugs, and make docs/STACK.md + docs/PITCH_QA.md true.' ;;
    demo) printf 'Freeze features, drill the pitch and judge Q&A, capture screenshots and a fallback recording.' ;;
    *) printf 'Overtime: stabilise the demo, record a fallback, prepare the pitch. Cut scope aggressively.' ;;
  esac
}

# ---------------------------------------------------------------------------
# Orchestrator state
# ---------------------------------------------------------------------------

orch_get() { jq -r "$1 // empty" "$ORCH" 2>/dev/null || true; }

orch_set() {
  local tmp="$ORCH.tmp"
  jq "$@" "$ORCH" >"$tmp" && mv "$tmp" "$ORCH"
}

LOCK_FD_HELD=""

acquire_lock() {
  mkdir -p "$PROJECT/.hack"
  if have flock; then
    exec 9>"$PROJECT/.hack/.lock"
    if ! flock -n 9; then
      exec 9>&- || true
      die "Another hack cycle is already running for $NAME."
    fi
    LOCK_FD_HELD=1
    return 0
  fi
  # Fallback: mkdir lock (best effort on systems without flock).
  if mkdir "$LOCK" 2>/dev/null; then
    printf '%s' "$$" >"$LOCK/pid"
    return 0
  fi
  local pid; pid="$(cat "$LOCK/pid" 2>/dev/null || true)"
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    die "Another cycle is already running (pid $pid)."
  fi
  rm -rf "$LOCK"
  mkdir "$LOCK" 2>/dev/null || die "Could not acquire the cycle lock."
  printf '%s' "$$" >"$LOCK/pid"
}

release_lock() {
  if [[ -n "$LOCK_FD_HELD" ]]; then
    flock -u 9 2>/dev/null || true
    exec 9>&- 2>/dev/null || true
    LOCK_FD_HELD=""
  else
    rm -rf "$LOCK" 2>/dev/null || true
  fi
}

notify_user() {
  local title="$1" body="$2"
  warn "$title — $body"
  if in_herdr; then
    hcmd notification show "$title" --body "$body" --sound request >/dev/null 2>&1 || true
  elif have notify-send; then
    notify-send "$title" "$body" >/dev/null 2>&1 || true
  fi
}

role_in_team() {
  jq -e --arg r "$1" '.roles | index($r) != null' "$CONFIG" >/dev/null 2>&1
}

# ---------------------------------------------------------------------------
# Lead contract
# ---------------------------------------------------------------------------

# collect_digest <cycle> — a compact account of the previous cycle so a
# headless lead can see what it asked for and what actually happened.
collect_digest() {
  local cycle="$1" prev=$(( $1 - 1 )) out="" r log
  local hfile="$PROJECT/.hack/history/$prev-next.json"
  if [[ -f "$hfile" ]]; then
    out+="PREVIOUS PLAN (cycle $prev):"$'\n'
    out+="  summary: $(jq -r '.summary // "(none)"' "$hfile" 2>/dev/null)"$'\n'
    out+="  actions: $(jq -r '[.actions[]? | "\(.role): \(.prompt[0:80])"] | join(" | ")' "$hfile" 2>/dev/null)"$'\n'
  fi
  while IFS= read -r r; do
    [[ -z "$r" ]] && continue
    local line="  $r:"
    if is_herdr_backend; then
      line+=" $(role_state "$r")"
    else
      local rf="$PROJECT/.hack/runs/$r.json"
      if [[ -f "$rf" ]]; then
        line+=" exit=$(jq -r '.exit' "$rf" 2>/dev/null) ok=$(jq -r '.ok' "$rf" 2>/dev/null)"
      else
        line+=" (never ran)"
      fi
      log="$PROJECT/.hack/logs/$r.log"
      if [[ -f "$log" ]]; then
        local tail_txt
        tail_txt="$(tail -n 6 "$log" 2>/dev/null | sed 's/^/      /')"
        [[ -n "$tail_txt" ]] && line+=$'\n'"$tail_txt"
      fi
    fi
    out+="$line"$'\n'
  done < <(jq -r '.roles[]?' "$CONFIG" 2>/dev/null || true)

  local lh; lh="$(orch_get '.last_head')"
  if have git && git -C "$PROJECT" rev-parse --git-dir >/dev/null 2>&1; then
    local glog
    if [[ -n "$lh" ]]; then
      glog="$(git -C "$PROJECT" log --oneline "$lh..HEAD" 2>/dev/null | head -12 || true)"
    else
      glog="$(git -C "$PROJECT" log --oneline -8 2>/dev/null || true)"
    fi
    if [[ -n "$glog" ]]; then
      out+="COMMITS SINCE LAST CYCLE:"$'\n'"$glog"$'\n'
    else
      out+="COMMITS SINCE LAST CYCLE: (none — no progress!)"$'\n'
    fi
  fi
  if [[ -n "$out" ]]; then
    printf 'DIGEST FROM LAST CYCLE (do not repeat work that already landed):\n%s' "$out"
  fi
}

cycle_prompt() {
  local cycle="$1" phase="$2" left="$3" lr brief digest
  lr="$(jq -r '.roles | if index("lead") then "lead" elif index("pilot") then "pilot" else "lead" end' "$CONFIG" 2>/dev/null || printf 'lead')"
  brief="$(cat "$HACK_HOME/roles/$lr.md" 2>/dev/null || true)"
  digest="$(collect_digest "$cycle")"
  local pilot_note=""
  if [[ "$lr" == "pilot" ]]; then
    pilot_note=$'\nYou are a solo team: do the highest-value task YOURSELF this turn (build, run, verify, commit), then write .hack/next.json with "actions": [] and the real result in "summary".'
  fi
  cat <<EOF
You are the $lr on hackathon project "$NAME" (root: $PROJECT).
Your previous turns are not remembered — the repository is the source of truth.
Read AGENTS.md, docs/BRIEF.md, docs/PLAN.md, docs/STACK.md, docs/TASKS.md,
docs/DECISIONS.md, docs/PITCH_QA.md, docs/DEMO.md, docs/JOURNAL.md,
and run \`git log --oneline -10\` before deciding anything.

Your role brief:
$brief

ORCHESTRATOR CYCLE $cycle · phase: $phase · $left remaining · deadline $DEADLINE UTC
Goal for this phase: $(phase_goal "$phase")

$digest
Do this now, in order:
1. Inspect the repo and run \`hack status\` (or \`hack board\`), \`hack stack\`, \`hack pitch\`.
2. Update docs/TASKS.md: mark finished work done, keep "Now" to at most 3 tasks,
   give every active task one owner. Add missing tasks.
3. Choose at most 3 concrete next actions for the team. Each action needs one
   role, one non-overlapping file area, and a prompt that stands on its own.
   Do not assign yourself work that duplicates another action.
4. Write the actions to .hack/next.json atomically (write .hack/next.json.tmp
   then \`mv .hack/next.json.tmp .hack/next.json\`; check with \`jq -e . .hack/next.json\`)
   in EXACTLY this shape:

{
  "phase": "$phase",
  "summary": "one line for the human",
  "stop": false,
  "actions": [
    {"role": "builder", "prompt": "Specific instruction with the done condition."}
  ]
}

Rules for the contract:
- Roles must be one of: $(jq -r '.roles | join(", ")' "$CONFIG" 2>/dev/null || printf 'lead, builder, qa, frontend, ai, critic, pitch').
- Max 3 actions, one per role; unknown roles and duplicates are dropped.
- \`stop\` is true ONLY when the demo happy path works twice and docs/DEMO.md is
  rehearsed, or when you need a human decision. If you need a human, set
  stop=true and put the exact question in "summary" starting with NEEDS HUMAN:.
- From the harden phase on (85%+), do not start new features.
- Do not run \`hack auto\` or \`hack next\` yourself.$pilot_note
5. Reply with one line: CYCLE $cycle $phase actions=<n> stop=<true|false>

Time left: $left. Bias towards a smaller demo that works.
EOF
}

# role_task_prompt <role> <task> — self-contained action prompt. Headless agents
# have no memory of earlier turns, so every task re-establishes context.
role_task_prompt() {
  local role="$1" task="$2" brief
  brief="$(cat "$HACK_HOME/roles/$role.md" 2>/dev/null || true)"
  cat <<EOF
You are the $role on hackathon project "$NAME" (root: $PROJECT).
Deadline: $DEADLINE UTC · time left: $(human_duration "$(seconds_left)") · phase: $(phase_name).

Before acting, read AGENTS.md, docs/BRIEF.md, docs/PLAN.md, docs/STACK.md,
docs/TASKS.md, docs/DECISIONS.md, docs/PITCH_QA.md, docs/DEMO.md,
docs/JOURNAL.md and run \`git log --oneline -10\`.
The repository is the source of truth. Do not redo work that is already done.

Your role brief:
$brief

TASK FROM LEAD:
$task

Before you finish:
- update docs/TASKS.md (claim with \`hack task claim <id> $role\`, finish with \`hack task done <id>\`)
- append a 2-3 line entry to docs/JOURNAL.md
- commit ONLY the paths you changed: \`git add <paths> && git commit -m "..."\`
  (or \`hack commit -m "..." <paths>\`). NEVER use \`git add -A\`, \`git commit -a\`,
  \`git reset\`, \`git stash\`, or \`git push\` — other agents share this working tree.
- verify it actually runs (run the command, test the flow) before claiming done.
Reply with the 5-line status format.
EOF
}

# normalize_plan <next.json> — validates and prints a normalized plan JSON:
# lowercase roles, only team roles, first occurrence per role, max 3, stop bool.
normalize_plan() {
  local file="$1" allowed
  allowed="$(jq -c '.roles // []' "$CONFIG")"
  jq -c --argjson allowed "$allowed" '
    select((.actions | type) == "array")
    | {
        phase: (if (.phase | type) == "string" then .phase else null end),
        summary: (if (.summary | type) == "string" then .summary else "" end),
        stop: (if (.stop | type) == "boolean" then .stop else false end),
        actions: (
          reduce (
            .actions[]
            | select(type == "object")
            | {
                role: ((.role // "") | tostring | ascii_downcase | gsub("^\\s+|\\s+$"; "")),
                prompt: ((.prompt // "") | tostring)
              }
            | select(.role != "" and (.prompt | gsub("\\s"; "") | length) > 0)
            | select(.role as $r | $allowed | index($r))
          ) as $a ([]; if any(.[]; .role == $a.role) then . else . + [$a] end)
          | .[:3]
        )
      }
  ' "$file" 2>/dev/null
}

# da <role> <prompt> — emit an action only if that role is on the team;
# otherwise map to builder or lead when available.
da() {
  local role="$1" prompt="$2"
  if role_in_team "$role"; then
    jq -n -c --arg r "$role" --arg p "$prompt" '{role:$r, prompt:$p}'
  elif role_in_team builder; then
    jq -n -c --arg p "$prompt" '{role:"builder", prompt:$p}'
  elif role_in_team lead; then
    jq -n -c --arg p "$prompt" '{role:"lead", prompt:$p}'
  elif role_in_team pilot; then
    jq -n -c --arg p "$prompt" '{role:"pilot", prompt:$p}'
  fi
}

default_actions() {
  local phase="$1" spec
  spec="$(specialist_role)"
  case "$phase" in
    discover)
      da lead "Finish docs/BRIEF.md (incl. user validation and alternatives), draft docs/STACK.md in plain English and the one-liner in docs/PITCH_QA.md, cut scope to one demo moment, assign the first three tasks in docs/TASKS.md, then tell each owner their first task." ;;
    build)
      da builder "Make the demo happy path run end to end from a clean shell. Run it, commit, and post the run command in docs/JOURNAL.md. Do not add new features outside the brief."
      [[ -n "$spec" ]] && da "$spec" "Build the one screen/interaction the demo needs. Keep loading, empty, and error states. Test at mobile width." ;;
    integrate)
      da builder "Connect the real integration behind the existing interface. Keep the mock fallback. Verify the demo path end to end and commit."
      [[ -n "$spec" ]] && da "$spec" "Polish the demo-facing integration: real data or model output, with a deterministic fallback if the live call fails." ;;
    harden)
      da qa "Run the full demo checklist from docs/DEMO.md against a fresh start. File every failure as a task with reproduction steps. Do not fix code yourself."
      da builder "Fix only demo-path bugs reported by qa. Add seed data so the demo never starts empty. Commit each fix."
      if role_in_team critic; then
        da critic "Security/privacy + judge review: scan git history for secrets, confirm .env is ignored and inputs are validated, score the pitch in docs/PITCH_QA.md against what runs, and file at most 3 SEC:/CRIT: tasks."
      fi
      if role_in_team pitch; then
        da pitch "Draft/refresh every answer in docs/PITCH_QA.md (Claim → Evidence → Honest limit) and the 3-minute script; mark WEAK any answer without repo evidence and file PITCH: tasks."
      fi ;;
    demo)
      da qa "Walk the submission checklist in docs/DEMO.md item by item, record results and timings, capture screenshots of every demo step and a 60-90s fallback recording. Update docs/DEMO.md. Do not fix code yourself."
      if role_in_team critic; then
        da critic "Run a mock-judge drill: ask 8-10 rapid-fire questions from docs/PITCH_QA.md plus 2 unseen, score each answer 0-2, log the round in the drill table, and file at most 3 tasks for product-evidence gaps."
      fi
      if role_in_team pitch; then
        da pitch "Rehearse the 3-minute and 60-second scripts in docs/PITCH_QA.md twice, timed; rewrite every answer scored 0 or 1 in the latest drill round with repo evidence; hand the lead the final script."
      fi
      da lead "Final pass: verify the README, confirm the demo works twice, check docs/STACK.md and docs/PITCH_QA.md are true, prepare the submission. Do not add features. Set stop=true when done." ;;
    *)
      da qa "Stabilise the demo: verify the happy path, capture a fallback recording, walk the submission checklist in docs/DEMO.md, and report the single riskiest thing."
      da lead "Cut scope to what is already working. Update the brief and docs/PITCH_QA.md to match the demo exactly, then set stop=true." ;;
  esac
}

# ---------------------------------------------------------------------------
# One cycle
# ---------------------------------------------------------------------------

cycle_body() {
  local cycle phase left lead stop=false summary="" prompt prev lead_rc=0
  prev="$(orch_get '.cycles')"
  cycle=$(( ${prev:-0} + 1 ))
  phase="$(phase_name)"
  left="$(human_duration "$(seconds_left)")"

  # Never auto-answer an approval or question dialog.
  local role state blocked=()
  while IFS= read -r role; do
    [[ -z "$role" ]] && continue
    state="$(role_state "$role")"
    [[ "$state" == "blocked" ]] && blocked+=("$role")
  done < <(jq -r '.roles[]?' "$CONFIG" 2>/dev/null || true)
  if (( ${#blocked[@]} > 0 )); then
    notify_user "Hackathon team needs you" "${blocked[*]} blocked on a prompt. Open the pane and answer, then run 'hack auto'."
    orch_set --arg ts "$(now_utc)" '.status="blocked" | .last_cycle_at=$ts'
    return 2
  fi

  lead="$(jq -r '.roles | if index("lead") then "lead" elif index("pilot") then "pilot" else empty end' "$CONFIG" 2>/dev/null || true)"
  [[ -z "$lead" ]] && { warn "No lead agent. Run 'hack team'."; return 1; }

  info "── Cycle $cycle · $phase · $left left ─────────────────────────"
  mkdir -p "$PROJECT/.hack/history"
  if [[ -f "$NEXT_JSON" ]]; then
    cp "$NEXT_JSON" "$PROJECT/.hack/history/$(( cycle - 1 ))-next.json" 2>/dev/null || true
  fi
  rm -f "$NEXT_JSON"

  local lead_timeout="${HACK_LEAD_TIMEOUT:-900000}"
  [[ "$lead" == "pilot" ]] && lead_timeout="${HACK_ACTION_TIMEOUT:-1800000}"

  prompt="$(cycle_prompt "$cycle" "$phase" "$left")"
  if ! role_prompt_sync "$lead" "$prompt" "$lead_timeout"; then
    lead_rc=1
    warn "Lead did not settle (timeout or blocked). Checking for a written plan anyway."
    if is_herdr_backend && [[ "$(role_state "$lead")" == "working" ]]; then
      local waited=0 maxw="${HACK_LEAD_SETTLE_WAIT:-60}"
      while [[ "$(role_state "$lead")" == "working" ]] && (( waited < maxw )); do
        sleep 2; waited=$(( waited + 2 ))
      done
      if [[ "$(role_state "$lead")" == "working" ]]; then
        notify_user "Hackathon $lead still busy" "$lead is still working after ${maxw}s. Skipping dispatch this cycle; run 'hack next' again or check the pane."
        orch_set --argjson n "$cycle" --argjson np "$(( $(orch_get '.no_progress' || echo 0) + 1 ))" \
          --arg ts "$(now_utc)" '.cycles=$n | .no_progress=$np | .last_cycle_at=$ts | .last_lead_ok=false'
        return 3
      fi
    fi
  fi

  local -a actions=()
  local norm="" allowed_n
  if [[ -f "$NEXT_JSON" ]]; then
    norm="$(normalize_plan "$NEXT_JSON" || true)"
  fi
  if [[ -n "$norm" ]]; then
    stop="$(jq -r '.stop' <<<"$norm")"
    summary="$(jq -r '.summary' <<<"$norm")"
    mapfile -t actions < <(jq -c '.actions[]?' <<<"$norm")
    local raw_n clean_n
    raw_n="$(jq -r '.actions | length' "$NEXT_JSON" 2>/dev/null || echo '?')"
    clean_n="${#actions[@]}"
    log "  lead: ${summary:-(no summary)}"
    if [[ "$raw_n" != "$clean_n" ]]; then
      warn "Plan had $raw_n action(s); kept $clean_n after validating roles/deduping/capping."
    fi
    jq . <<<"$norm" >"$PROJECT/.hack/history/$cycle-next.json" 2>/dev/null || true
  else
    warn "Lead did not write a valid .hack/next.json; using phase defaults."
    mapfile -t actions < <(default_actions "$phase")
    jq -n --arg ph "$phase" --argjson actions "$(printf '%s\n' "${actions[@]}" | jq -R 'select(length>0) | fromjson' | jq -s .)" \
      '{phase:$ph, summary:"fallback: phase defaults (lead did not write next.json)", stop:false, actions:$actions}' \
      >"$PROJECT/.hack/history/$cycle-next.json" 2>/dev/null || true
  fi

  if [[ "$stop" == "true" ]]; then
    if [[ "$summary" == NEEDS\ HUMAN* ]]; then
      orch_set --argjson n "$cycle" --arg ts "$(now_utc)" --arg s "$summary" \
        '.cycles=$n | .status="needs_human" | .last_cycle_at=$ts | .stop_reason=$s'
      notify_user "Hackathon team needs your decision" "$summary"
      return 0
    fi
    orch_set --argjson n "$cycle" --arg ts "$(now_utc)" --arg head "$(git -C "$PROJECT" rev-parse HEAD 2>/dev/null || true)" \
      '.cycles=$n | .status="done" | .last_cycle_at=$ts | .stop_reason="lead: demo ready" | .no_progress=0 | .last_head=$head'
    notify_user "Hackathon demo is ready" "Cycle $cycle stopped. Check docs/DEMO.md and run 'hack report'."
    return 0
  fi

  # Solo team: the pilot did the work inside the cycle prompt.
  local nroles; nroles="$(jq -r '.roles | length' "$CONFIG" 2>/dev/null || printf 1)"
  local head_before tasks_before head_after tasks_after
  head_before="$(git -C "$PROJECT" rev-parse HEAD 2>/dev/null || true)"
  tasks_before="$(sha1sum "$PROJECT/docs/TASKS.md" 2>/dev/null | awk '{print $1}' || true)"
  if (( nroles <= 1 )); then
    head_after="$(git -C "$PROJECT" rev-parse HEAD 2>/dev/null || true)"
    tasks_after="$(sha1sum "$PROJECT/docs/TASKS.md" 2>/dev/null | awk '{print $1}' || true)"
    local sprog=false
    [[ "$head_after" != "$head_before" || "$tasks_after" != "$tasks_before" ]] && sprog=true
    local sprev; sprev="$(orch_get '.no_progress' || true)"; sprev="${sprev:-0}"
    local snp=$sprev
    if [[ "$sprog" == "true" && "$lead_rc" == "0" ]]; then snp=0; else snp=$(( sprev + 1 )); fi
    local slok=true; (( lead_rc != 0 )) && slok=false
    orch_set --argjson n "$cycle" --arg phase "$phase" --arg ts "$(now_utc)" --arg head "$head_after" \
      --arg th "$tasks_after" --argjson np "$snp" --argjson prog "$sprog" --argjson lok "$slok" \
      '.cycles=$n | .last_phase=$phase | .last_cycle_at=$ts | .status="running" | .last_head=$head | .last_tasks_hash=$th | .no_progress=$np | .last_progress=$prog | .last_lead_ok=$lok'
    return 0
  fi

  local action role_name aprompt sent=() seen=" "
  for action in "${actions[@]}"; do
    role_name="$(jq -r '.role // empty' <<<"$action")"
    aprompt="$(jq -r '.prompt // empty' <<<"$action")"
    [[ -z "$role_name" || -z "$aprompt" ]] && continue
    case "$seen" in *" $role_name "*) warn "Duplicate action for $role_name; keeping the first."; continue ;; esac
    seen+="$role_name "
    if [[ "$(role_state "$role_name")" == "working" ]]; then
      warn "$role_name is still working from a previous cycle; skipping this action."
      continue
    fi
    if role_send_async "$role_name" "$(role_task_prompt "$role_name" "$aprompt")"; then
      sent+=("$role_name")
      log "  → $role_name: ${aprompt:0:90}…"
    else
      warn "Could not dispatch to '$role_name' (not on this team or failed to start)."
    fi
  done

  # Wait for dispatched agents; honour .hack/STOP while waiting.
  if (( ${#sent[@]} > 0 )); then
    local stopped=0
    while :; do
      local any=0 pid
      for role_name in "${sent[@]}"; do
        pid="${ASYNC_PIDS[$role_name]:-}"
        [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && any=1
      done
      (( any == 0 )) && break
      if [[ -f "$PROJECT/.hack/STOP" ]]; then
        warn "STOP requested while agents are running — terminating in-flight work."
        if ! is_herdr_backend; then kill_all_runs "$PROJECT"; fi
        for role_name in "${sent[@]}"; do
          pid="${ASYNC_PIDS[$role_name]:-}"
          [[ -n "$pid" ]] && kill "$pid" 2>/dev/null || true
        done
        stopped=1
        break
      fi
      sleep 1
    done
    for role_name in "${sent[@]}"; do role_wait_async "$role_name"; done
    if (( stopped == 1 )); then
      orch_set --arg ts "$(now_utc)" '.status="stopped" | .stop_reason="human stop mid-cycle" | .last_cycle_at=$ts'
      return 0
    fi
  fi

  # Post-action checks.
  local post_blocked=()
  for role_name in "${sent[@]}"; do
    if [[ "$(role_state "$role_name" 2>/dev/null || true)" == "blocked" ]]; then post_blocked+=("$role_name"); fi
  done
  if (( ${#post_blocked[@]} > 0 )); then
    notify_user "Hackathon team needs you" "${post_blocked[*]} blocked. Answer in the pane, then 'hack auto'."
    orch_set --argjson n "$cycle" --arg ts "$(now_utc)" '.cycles=$n | .status="blocked" | .last_cycle_at=$ts'
    return 2
  fi

  head_after="$(git -C "$PROJECT" rev-parse HEAD 2>/dev/null || true)"
  tasks_after="$(sha1sum "$PROJECT/docs/TASKS.md" 2>/dev/null | awk '{print $1}' || true)"
  local progress=false
  if [[ "$head_after" != "$head_before" || "$tasks_after" != "$tasks_before" ]]; then progress=true; fi

  local prev_np; prev_np="$(orch_get '.no_progress' || true)"; prev_np="${prev_np:-0}"
  local np=$prev_np
  if [[ "$progress" == "true" && "$lead_rc" == "0" ]]; then
    np=0
  elif [[ "$progress" == "true" ]]; then
    np=$(( prev_np + 1 ))   # work landed but the lead itself is failing
  else
    np=$(( prev_np + 1 ))
  fi
  local lead_ok=true; (( lead_rc != 0 )) && lead_ok=false
  orch_set --argjson n "$cycle" --arg phase "$phase" --arg ts "$(now_utc)" \
    --arg head "$head_after" --arg th "$tasks_after" --argjson np "$np" \
    --argjson prog "$progress" --argjson lok "$lead_ok" \
    '.cycles=$n | .last_phase=$phase | .last_cycle_at=$ts | .status="running" | .last_head=$head | .last_tasks_hash=$th | .no_progress=$np | .last_progress=$prog | .last_lead_ok=$lok'
  return 0
}

cleanup_active_runs() {
  if [[ "${HACK_ROLE:-}" == "" ]]; then
    if [[ -n "${PROJECT:-}" ]] && ! is_herdr_backend; then
      kill_all_runs "$PROJECT" 2>/dev/null || true
    fi
  fi
}

run_cycle() {
  load_config
  if is_herdr_backend; then
    require_herdr
    [[ -z "$WORKSPACE_ID" ]] && die "No herdr workspace for this project. Run 'hack team' first."
  fi
  local rc=0
  acquire_lock
  trap 'cleanup_active_runs; release_lock; exit 130' INT TERM
  set +e
  cycle_body
  rc=$?
  set -e
  trap - INT TERM
  cleanup_active_runs
  release_lock
  return "$rc"
}

# ---------------------------------------------------------------------------
# Autopilot
# ---------------------------------------------------------------------------

auto_loop() {
  local interval="${HACK_CYCLE_INTERVAL:-20}"
  local max="${HACK_MAX_CYCLES:-60}"
  local stall_limit="${HACK_STALL_CYCLES:-3}"
  local n=0 rc
  acquire_lock
  trap 'cleanup_active_runs; release_lock; exit 130' INT TERM
  trap release_lock EXIT
  orch_set '.status="running" | .stop_reason=null | .no_progress=0'
  info "Autopilot started (max $max cycles, ${interval}s between cycles). Ctrl+C to stop."

  while :; do
    if [[ -f "$PROJECT/.hack/STOP" ]]; then
      orch_set '.status="stopped" | .stop_reason="human stop file"'
      ok "Stopped by .hack/STOP."
      break
    fi
    if (( $(seconds_left) < 300 )); then
      orch_set '.status="stopped" | .stop_reason="deadline"'
      notify_user "Hackathon deadline" "Under 5 minutes left. Stop building; rehearse and record."
      break
    fi

    set +e
    cycle_body
    rc=$?
    set -e

    if (( rc == 1 )); then
      orch_set '.status="error" | .stop_reason="no lead agent"'
      warn "Autopilot stopped: no lead agent. Run 'hack team'."
      break
    fi
    if (( rc == 2 )); then break; fi
    local st; st="$(orch_get '.status')"
    if [[ "$st" == "done" || "$st" == "needs_human" || "$st" == "blocked" || "$st" == "stopped" ]]; then break; fi

    n=$((n + 1))
    if (( n >= max )); then
      orch_set '.status="stopped" | .stop_reason="max cycles"'
      warn "Reached max cycles ($max). Run 'hack auto' again to continue."
      break
    fi

    local np; np="$(orch_get '.no_progress' || true)"; np="${np:-0}"
    if [[ "$rc" == "3" ]] || (( np >= stall_limit )); then
      if (( np >= stall_limit )); then
        orch_set --arg s "no progress for $np cycle(s)" '.status="stalled" | .stop_reason=$s'
        notify_user "Hackathon loop stalled" "No commits or task-board changes for $np cycle(s). Check .hack/logs/ or run 'hack read <role>', then 'hack next'."
        break
      fi
    fi
    sleep "$interval"
  done
  cleanup_active_runs
  log "Autopilot finished after $n cycle(s). Log: .hack/orchestrator.json"
}

# ---------------------------------------------------------------------------
# Report / checkpoint
# ---------------------------------------------------------------------------

write_report() {
  local out="$PROJECT/docs/REPORT.md"
  local cycles status stop_reason open done tasks decisions
  cycles="$(orch_get '.cycles')"
  status="$(orch_get '.status')"
  stop_reason="$(orch_get '.stop_reason')"
  local board_list
  board_list="$(python3 "$HACK_HOME/lib/board.py" "$PROJECT/docs/TASKS.md" list 2>/dev/null || true)"
  open="$(grep -c '^\[[ ~]\]' <<<"$board_list" 2>/dev/null || true)"
  done="$(grep -c '^\[x\]' <<<"$board_list" 2>/dev/null || true)"

  {
    printf '# Report — %s\n\n' "$NAME"
    printf -- '- Generated: %s\n' "$(now_utc)"
    printf -- '- Type: %s · Team: %s · Timebox: %sh\n' "$TYPE" "$TEAM" "$TIMEBOX_HOURS"
    printf -- '- Deadline: %s (%s)\n' "$DEADLINE" "$(time_left_line)"
    printf -- '- Orchestrator: %s cycles · status: %s' "${cycles:-0}" "${status:-unknown}"
    [[ -n "$stop_reason" ]] && printf ' · %s' "$stop_reason"
    printf '\n\n'

    printf '## Demo moment\n\n'
    sed -n '/## 3. The demo moment/,/## 4./p' "$PROJECT/docs/BRIEF.md" | sed '1d;$d' | sed '/^$/d' | head -8

    printf '\n## Tech stack and why\n\n'
    if [[ -f "$PROJECT/docs/STACK.md" ]]; then
      sed -n '1,45p' "$PROJECT/docs/STACK.md"
    else
      printf '_Not documented yet. Ask the builder/lead to fill docs/STACK.md._\n'
    fi

    printf '\n## Pitch Q&A\n\n'
    if [[ -f "$PROJECT/docs/PITCH_QA.md" ]]; then
      local qcount acount
      qcount="$(grep -c '^### Q' "$PROJECT/docs/PITCH_QA.md" 2>/dev/null || true)"
      acount="$(grep -c '^- Claim: .\+' "$PROJECT/docs/PITCH_QA.md" 2>/dev/null || true)"
      printf 'Docs: docs/PITCH_QA.md (%s questions, %s answered). Drill before the pitch.\n' "${qcount:-0}" "${acount:-0}"
    else
      printf '_Not drafted yet. Ask the pitch/critic/lead agent for docs/PITCH_QA.md._\n'
    fi

    printf '\n## Tasks\n\n'
    printf -- '- Open: %s · Done: %s\n\n' "${open:-0}" "${done:-0}"
    printf '### Completed\n\n'
    grep '^\[x\]' <<<"$board_list" | sed 's/^\[x\] /- /' || true
    [[ -z "$(grep '^\[x\]' <<<"$board_list" || true)" ]] && printf '_none yet_\n'
    printf '\n### Open\n\n'
    grep '^\[[ ~]\]' <<<"$board_list" | sed -E 's/^\[[ ~]\] /- /' || true
    [[ -z "$(grep '^\[[ ~]\]' <<<"$board_list" || true)" ]] && printf '_none_\n'

    printf '\n## Team\n\n'
    while IFS= read -r role; do
      [[ -z "$role" ]] && continue
      printf -- '- `%s` → %s · %s\n' "$role" "$(role_label "$role")" "$(role_state "$role")"
    done < <(jq -r '.roles[]?' "$CONFIG" 2>/dev/null || true)

    printf '\n## Recent decisions\n\n'
    tail -n 25 "$PROJECT/docs/DECISIONS.md" 2>/dev/null || true

    printf '\n## Recent journal\n\n'
    tail -n 30 "$PROJECT/docs/JOURNAL.md" 2>/dev/null || true
  } >"$out"
  ok "Wrote $out"
}

checkpoint() {
  load_config
  local phase left
  phase="$(phase_name)"
  left="$(human_duration "$(seconds_left)")"
  info "Checkpoint — $NAME"
  log "  phase: $phase ($(phase_goal "$phase"))"
  log "  time:  $left left · deadline $DEADLINE UTC"
  log "  cycles: $(orch_get '.cycles') · status: $(orch_get '.status')"
  local sr; sr="$(orch_get '.stop_reason')"; [[ -n "$sr" ]] && log "  reason: $sr"
  log "  board: $(python3 "$HACK_HOME/lib/board.py" "$PROJECT/docs/TASKS.md" count 2>/dev/null || printf '?')"
  if [[ -n "$WORKSPACE_ID" ]] && in_herdr; then
    log "  workspace: $WORKSPACE_ID"
  fi
  log "  agents:"
  local role
  while IFS= read -r role; do
    [[ -z "$role" ]] && continue
    printf '    %-10s %-24s %s\n' "$role" "$(role_label "$role")" "$(role_state "$role")"
  done < <(jq -r '.roles[]?' "$CONFIG" 2>/dev/null || true)
  printf '\n  last journal:\n'
  tail -n 8 "$PROJECT/docs/JOURNAL.md" | sed 's/^/    /'
}
