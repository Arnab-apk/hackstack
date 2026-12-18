# Robustness review — `lib/*.sh`, `lib/board.py`, `bin/hack`

Read-only review for whoever is editing `lib/` and `bin/`. Line numbers are
from the files as of 2026-12-19 ~02:20 local and may drift. Each item:
**what breaks → when → suggested fix.** Items marked *(verified)* were
reproduced in a scratch shell.

Already fixed while I was reviewing (no action): the `need … || ! … && die`
precedence bug in `backend_up`; headless prompts now carry the role brief
(`role_task_prompt`); `run_cycle` no longer requires herdr for the CLI backend;
`validate_hours` rejects fractional timeboxes.

---

## P0 — can lose work, duplicate agents, or act unsafely

### 1. Orphaned headless agents keep running after stop/Ctrl+C/timeout
`backend.sh` `cli_run_bg` (≈185–199), `backend_down` (≈248–262), `orchestrator.sh` `auto_loop` (≈293).

- The PID file stores the **subshell** PID. `kill <subshell>` does not kill the
  `timeout` → `claude`/`codex` child, so `hack down` reports success while the
  agent keeps editing the repo.
- `auto_loop` traps only `release_lock` on EXIT; Ctrl+C or `hack stop` leaves
  every in-flight agent running. The next `hack auto` dispatches the same roles
  again → **two agents per role in one working tree**.
- `timeout` sends SIGTERM to the agent only; dev servers the agent started are
  orphaned and hold ports, so the next run's smoke check hits a stale server.

Fix: start each run in its own process group (`setsid timeout --kill-after=30 …`),
record the group ID, and `kill -- -PGID` in `backend_down` and in an
`INT TERM EXIT` trap in `auto_loop`/`run_cycle`.

### 2. No guard against a second in-flight action for the same role
`orchestrator.sh` dispatch loop (≈241–251), `backend.sh` `role_send_async`.

- Lead writes two actions for `builder` (or a previous run is still `working`):
  CLI backend overwrites `ASYNC_PIDS[builder]`, the pid file, and the log; the
  first run is never waited for. Herdr backend types a second prompt into a
  busy pane.

Fix: before dispatch, dedupe actions by role (keep the first), and skip any
role whose `role_state` is `working` (log "still busy from previous cycle").

### 3. Headless agents run with all permissions bypassed by default
`backend.sh` `build_agent_cmd` (≈157–174): `--dangerously-skip-permissions`,
`--dangerously-bypass-approvals-and-sandbox`, `--yolo`.

The orchestrator itself never auto-answers dialogs, but these flags approve
*everything* the agent decides to do, including `rm -rf`, `git push --force`,
or network posts, in parallel, unattended. The role/AGENTS contracts now tell
agents to self-police, but that is the only barrier.

Fix: make the bypass opt-in (`HACK_UNSAFE=1` or `--unsafe`), and default to
the narrowest non-interactive mode each CLI offers, e.g. Claude
`--permission-mode acceptEdits` plus an `--allowedTools` list (git, node,
python3, npm, curl, the project's run script); Codex
`exec --sandbox workspace-write`; Gemini `--approval-mode auto_edit`. Verify
the exact flags against the installed versions (`opencode run --auto` in
particular). Print the active mode in `hack status` and `hack doctor`.

### 4. Agents share one working tree and commit concurrently
`orchestrator.sh` `role_task_prompt` (≈148: "commit your work").

Three agents running at once means `git add -A` by one commits another's
half-written file, and simultaneous commits collide on `.git/index.lock`.

Fix (cheap): change the prompt text to "commit only the paths you changed:
`git add <paths> && git commit`; never `git add -A`/`commit -a`/`reset`/`stash`".
Fix (better): add `hack commit <paths…> -m …` that wraps `git add`/`commit` in
`flock .git/hack-commit.lock`, and tell agents to use it.

### 5. `docs/TASKS.md` has no locking
`lib/board.py` read-modify-write in every command.

Two agents running `hack task claim`/`done` at the same moment (or one while the
lead rewrites the file) → lost update; a task silently reappears or vanishes.

Fix: `fcntl.flock` on a sibling lock file around read+write, and write via
temp file + `os.replace`.

---

## P1 — breaks a run or wastes cycles

### 6. `next.json` is not validated beyond "actions is an array"
`orchestrator.sh` ≈216–223.

Not checked: role ∈ `.roles` (CLI backend happily spawns an agent for a role
that is not on the team, e.g. `qa` in a duo, with an empty brief because
`roles/Builder.md` does not exist); action count ≤ 3; non-empty prompt; `stop`
is boolean. `default_actions` itself emits `qa` for duo teams in harden/demo.

Fix: one jq filter that normalises: lowercase roles, drop unknown roles with a
warning, dedupe by role, cap at 3; in `default_actions`, only emit roles present
in `.roles` (fall back to `builder`/`lead`).

### 7. The lead has no memory of what it asked last cycle
`orchestrator.sh` ≈209 (`rm -f "$NEXT_JSON"`), `cycle_prompt`.

`next.json` is deleted every cycle and agent replies go only to logs, so a
headless lead cannot detect thrash ("I sent the same prompt twice").

Fix: archive each plan as `.hack/history/<cycle>-next.json` and inject a short
digest into `cycle_prompt`: previous summary and actions, each role's exit code
from `.hack/runs/<role>.json`, the last ~15 lines of each role log (headless),
and `git log --oneline <last-cycle-head>..HEAD`. Store the HEAD SHA in
`orchestrator.json` each cycle.

### 8. No stall/no-progress detection; failures loop for 60 cycles
`orchestrator.sh` `auto_loop` (≈314–328).

- `rc == 1` (no lead) is not a break condition → 60 cycles × 20 s of warnings.
- A headless lead that fails every time (auth error, quota) silently falls
  back to `default_actions` each cycle, burning tokens with no human alert.
- A lead that writes `actions: []` repeatedly loops until max cycles.

Fix: break on `rc == 1`; count consecutive cycles where (lead exit ≠ 0) or
(HEAD unchanged and `docs/TASKS.md` hash unchanged); after 2–3, set
`status="stalled"`, `notify_user`, and stop.

### 9. `stop: true` with `NEEDS HUMAN:` is reported as "demo is ready"
`orchestrator.sh` ≈225–230.

The human gets "Hackathon demo is ready" when the lead is actually asking a
question. Fix: if summary starts with `NEEDS HUMAN`, set `status="needs_human"`,
`stop_reason=<summary>`, and notify with the question text; also print it in
`hack status`.

### 10. Pilot (solo) gets the team-lead cycle prompt
`orchestrator.sh` `cycle_prompt` (≈97–123) and solo early return (≈233–238).

The orchestrator relies on the pilot doing the work inside the cycle turn, but
the prompt says "choose at most 3 next actions for the team". The pilot may
plan and stop. Also `HACK_LEAD_TIMEOUT` (15 min) is short for a pilot that
builds in the same turn (herdr backend).

Fix: a pilot variant: "Do the highest-value task yourself this turn, verify it,
then write next.json with `actions: []`". Use `HACK_ACTION_TIMEOUT` for the pilot.

### 11. Timeout settings are inconsistent across backends
`backend.sh` `role_prompt_sync`/`cli_run_fg`.

`HACK_LEAD_TIMEOUT` (ms) is ignored by the CLI backend, which uses
`HACK_ROLE_TIMEOUT` (s) for everything. Fix: pass the timeout through
`cli_run_fg` and convert ms → s; document one unit.

### 12. `hack run` crashes on the herdr backend *(verified)*
`bin/hack` `cmd_run` (≈432): `$RUN_PANE` is never set by `load_config`, and the
script runs with `set -u` → `RUN_PANE: unbound variable`.

Fix: `RUN_PANE="$(jq -r '.run_pane // empty' "$CONFIG")"` in `load_config`.

### 13. Scaffold aborts on ideas containing `&`, `|`, `\`, or newlines *(verified)*
`scaffold.sh` README tagline `sed` (≈193); `common.sh` `render` (≈123–133) for `$NAME`.

`&` is replaced by the match (`notes {{TAGLINE}} quizzes`); `|` → "unknown
option to s"; a multi-line idea → "unterminated 's' command". Under `set -e`
the scaffold exits **after** writing docs but **before** `.hack/config.json`,
leaving a half-built directory that `hack start` then refuses ("not empty").
`hack init` in a folder named `R&D` corrupts every rendered doc.

Fix: render with Python (`str.replace`) or escape replacement strings
(`s/[&|\\]/\\&/g`) and collapse newlines for the tagline. Write config first,
or scaffold into a temp dir and move into place at the end.

### 14. `detect_type` misclassifies common ideas *(verified)*
`scaffold.sh` ≈12–25 (substring globs).

"storage manager", "drag and drop", "average grade" → `ai` (`rag`);
"rapid prototyping" → `api`; "client", "click", "clinic" → `cli`;
"description", "subscription" → `cli` (`script`); "promptly" → `ai`.

Fix: word-boundary regex, e.g. `grep -Eqw 'llm|ai|chatbot|agents?|rag|gpt|model'`.

### 15. `.env` is not ignored for `blank` and `init` projects
`scaffold.sh` ≈216–218; `templates/blank` has no `.gitignore`.

Agents told to commit can commit a key in a blank project or an existing repo
without its own ignore rules. Fix: add `.env`, `.env.*`, `!.env.example`,
`node_modules/` to the hackstack block.

### 16. Agents can't attribute journal notes or call `hack` reliably
`bin/hack` `cmd_note` (≈418–427) hard-codes `· human`; agents are not given
`hack` on PATH.

Fix: export `HACK_ROLE=<role>`, `HACK_PROJECT`, and `PATH="$HACK_HOME/bin:$PATH"`
into every headless agent's environment (`env … timeout …`); `cmd_note` writes
`· ${HACK_ROLE:-human}`. Bonus: when `HACK_ROLE` is set, make `hack ask`,
`next`, `auto`, `team`, `down` refuse (prevents a headless lead from spawning
nested agents via `hack ask`, which runs `cli_run_fg` synchronously).

### 17. Herdr: a timed-out lead keeps working while actions are dispatched
`orchestrator.sh` ≈211–213.

If `--wait` times out, the lead may still be rewriting `docs/TASKS.md` (and
later write a `next.json` that the next cycle deletes) while workers start.
Fix: after a lead timeout, poll `role_state lead` for up to N seconds before
reading `next.json`; if still working, skip dispatch this cycle and notify.

---

## P2 — quality and portability

18. **Logs are overwritten every run** (`cli_run_bg`/`cli_run_fg`: `>"$log"`).
    A human `hack ask builder` wipes the builder's last cycle output. Write
    `.hack/logs/<role>-<cycle>-<ts>.log` and keep `<role>.log` as a symlink, or
    append with a header line per run.
19. **Herdr prompt failures are invisible.** `role_send_async` writes
    `.hack/runs/<role>.prompt.exit` but nothing reads it. Report non-zero exits
    in the cycle log and in the lead digest (item 7).
20. **`STOP` is only checked between cycles**, so `hack stop` may take
    15 + 30 minutes. Check it inside the settle loop (poll `wait -n` with a
    1–5 s tick) and stop dispatching remaining actions.
21. **GNU-only `date -d`** in `elapsed_pct`, `generate_plan`, and the scaffold
    `DEADLINE` calculation; `deadline_epoch` has a BSD fallback, these do not.
    Also `declare -gA` / `mapfile` need bash ≥ 4.3 (macOS ships 3.2). Either
    document "GNU date + bash ≥ 4.4" in `hack doctor` or route all date math
    through one helper with a `python3` fallback.
22. **Lock reclaim race** in `acquire_lock`: two processes that both see a dead
    PID can each `rm -rf` and `mkdir`, the later `rm` deleting the earlier
    process's fresh lock. Use `flock` on a lock file (Linux) or re-check the
    PID after `mkdir`.
23. **`board.py` format fragility.** Hand edits with `-` or `—` instead of
    ` · ` make tasks invisible to `list`, `count`, and the report. `claim`
    resets the mark to `[ ]` (should set `[~]` and keep it); `done` drops the
    owner; `add` can only target `Next` (add `--now`); `done` inserts directly
    under `## Done` with no blank line. Make the regex tolerant
    (`\s+[·\-—]\s+`) and add a `lint` subcommand the lead can run.
24. **Report misses in-progress tasks**: `write_report` greps `^- \[ \]` for
    Open, so `[~]` tasks disappear. Use `board.py list`.
25. **PROTOCOL/PLAYBOOK never reach the project.** Roles reference project
    files only, but the long-form docs live in hackstack. Copy
    `docs/PROTOCOL.md` and `docs/PLAYBOOK.md` into the project's `docs/` at
    scaffold time (they are static) so agents can consult them.
26. **Cycle prompt wording**: "Do not start a new feature after the harden
    phase" should be "from the harden phase on (freeze at 85%)"; also mention
    the atomic write (`next.json.tmp` → `mv`) and `jq -e .` validation.
27. **Duplicate reading instructions** in `cycle_prompt`/`role_task_prompt`
    (preamble + step 1 both list the docs) cost tokens every cycle; the role
    briefs now carry the orient step, so keep one short line.
28. **`unique_agent_name`** gives up after `-9` and returns a name that may
    already exist, so prompts can go to another project's agent. Fail loudly
    instead, or append a random suffix.
29. **`start_one` saves the agent even if `agent start` failed**; the initial
    prompt is then sent to nothing. Record `status:"failed"` and surface it in
    `hack status`.
30. **`hack init` copies template files into an existing repo** (`cp -Rn`),
    e.g. a stray `server.mjs`/`package.json` next to the user's code. Only copy
    docs unless `--type` is given explicitly.
31. *(fixed)* README template no longer says "herdr" only.

---

## P1/P2 — consistency with the new pitch / STACK / all-rounder contracts

The role briefs and templates now define: `docs/STACK.md` (lead owns
readability, builder/ai own facts), `docs/PITCH_QA.md` (pitch owns script and
answers; critic owns only the drill table), `scripts/{dev,reset,smoke}.sh`,
BRIEF §9–11 (validation, alternatives, privacy), the submission checklist in
`docs/DEMO.md`, and task prefixes `SEC:`/`PITCH:`. Wiring I saw in progress
mostly matches; these spots disagree:

32. **Pitch script location.** `orchestrator.sh` default actions (≈303, ≈305)
    say "update docs/DEMO.md with timings" / "tighten the 3-minute narrative in
    docs/DEMO.md". The script now lives in `docs/PITCH_QA.md`; `docs/DEMO.md`
    is smoke check, happy path, fallbacks, and submission checklist.
33. **Drill roles.** The critic default action (≈307) tells the critic to
    *rewrite* weak answers. Contract: critic asks and scores, pitch rewrites
    (fallback when no pitch role: lead or qa answers). Also the playbook and
    protocol put the first drill in **harden** (≥ 85% freeze), not only demo;
    consider adding the critic+pitch drill pair to the harden defaults.
34. **Question count in the report** (`write_report` ≈635 counts `^### `):
    the template now uses one `### Q<n> · …` heading per question (20), so the
    count is right. Counting answered ones would be more useful:
    `grep -c '^- Claim: .\+'`.
35. **Default actions never touch the new areas.** Discover defaults should
    include STACK.md draft + BRIEF §9/§10 (critic research if present); demo
    defaults should include the submission checklist (qa verifies, lead
    prepares). Today a lead that writes no `next.json` skips them entirely.
36. **Role list strings.** `cmd_role` usage text and `cycle_prompt`'s
    fallback role list (`'lead, builder, qa'`) should include `pitch` and
    `critic`; `specialist_role` and the duo/squad profiles have no pitch, so
    the coverage fallback (qa, then lead) applies — the lead brief says so.
37. **`scripts/` is a convention, not scaffolded.** Consider shipping a
    per-template `scripts/smoke.sh` (web: start `node server.mjs`, curl
    `/api/health`, kill; api/ai: `./run.sh` + curl; cli: `./run.sh --help`) so
    the smoke check exists at minute one instead of waiting for qa.

---

## Suggested order of work

1. Items 1, 2, 4 (process groups, per-role single flight, commit discipline) —
   these are the ones that silently corrupt a run.
2. Items 6, 7, 8, 9 (validated plan, lead digest/history, stall detection,
   honest stop status) — these make the loop self-correcting.
3. Items 12, 13, 15 (crashes and secret leaks on day one).
4. Item 3 (safer permission defaults) — needs a decision from the human on the
   default mode.
5. Items 32–37 (keep orchestrator defaults consistent with the role briefs).
6. The rest opportunistically.
