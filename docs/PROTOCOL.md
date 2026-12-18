# hackstack coordination protocol

The full contract between the orchestrator, the lead, the worker agents, and
the human. Agents coordinate **only through files in the project repo** — no
shared memory, no side channels. If it is not in a file or in `git log`, it did
not happen.

Audience: whoever implements `lib/`, writes role prompts, or debugs a run.
Agents get the condensed version in each project's `AGENTS.md`.

---

## 1. Actors

| Actor | What it is | Writes |
|---|---|---|
| Human | Gives the idea, answers `NEEDS HUMAN`, presents the demo | anything; `.hack/STOP` |
| Orchestrator | `hack next` / `hack auto` loop in `lib/orchestrator.sh` | `.hack/orchestrator.json`, `.hack/.lock/`, `.hack/runs/`, `.hack/logs/` |
| Lead (`lead`, or `pilot` when solo) | Plans each cycle | `docs/BRIEF.md`, `docs/PLAN.md`, `docs/TASKS.md`, `docs/STACK.md` (readability), `.hack/next.json` |
| Workers (`builder`, `frontend`, `ai`, `qa`, `critic`, `pitch`) | Execute one action per cycle | their file area, appends to shared logs |

## 2. Files and ownership

| Path | Owner | Mode | Purpose |
|---|---|---|---|
| `AGENTS.md` | hackstack, then lead | read by all | The contract, read every turn |
| `docs/BRIEF.md` | lead | rewrite | Problem, user, demo moment, scope, NOT-building list, criteria, validation, alternatives, privacy |
| `docs/STACK.md` | lead (readability); builder/ai (facts) | rewrite, same commit as any stack change | Plain-English stack: each piece, its job, why chosen, alternatives rejected, run/deploy, scripts, security/privacy |
| `docs/PLAN.md` | lead | rewrite | Timebox and phase gates (generated) |
| `docs/TASKS.md` | lead | rewrite (lead) / `hack task` (others) | The board |
| `docs/DECISIONS.md` | all | **append-only** | Stack, interfaces, scope cuts, mocks |
| `docs/JOURNAL.md` | all | **append-only** | Progress, blockers, run commands |
| `docs/DEMO.md` | qa | rewrite | Smoke check, happy path, fallbacks, submission checklist, test log |
| `docs/PITCH_QA.md` | pitch (fallback qa, lead) | rewrite; critic writes the drill table | One-liner, 3-minute script, judge Q&A with evidence, mock-judge drill log |
| `docs/REVIEW.md` | critic | prepend | Judge's-eye reviews, research, security/privacy pass |
| `scripts/` | builder (`dev.sh`, `reset.sh`), qa (`smoke.sh`) | rewrite | One-command start, reset to demo state, pass/fail smoke check |
| `docs/REPORT.md` | orchestrator | rewrite | `hack report` output |
| `.hack/config.json` | hackstack | rewrite by `hack` only | Name, team, roles, backend, deadline |
| `.hack/idea.md` | human | read-only for agents | The rough idea, verbatim |
| `.hack/next.json` | lead | rewrite (atomic) | Plan for the current cycle |
| `.hack/orchestrator.json` | orchestrator | rewrite | Cycle count, status, stop reason |
| `.hack/questions.md` | lead | append | Long-form questions for the human |
| `.hack/STOP` | human | create | Stops `hack auto` before the next cycle |
| `.hack/.lock/` | orchestrator | mkdir lock | One cycle at a time; agents never touch it |
| `.hack/runs/<role>.{pid,json}` | orchestrator | rewrite | Headless run state and exit code |
| `.hack/logs/<role>.log` | orchestrator | rewrite per run | Headless agent output |

**Single-writer rule.** Every rewritable file has exactly one writer. Shared
logs are append-only: agents append with `hack note "…"` or `>>`, never with an
editor tool that rewrites the whole file (lost update when two agents save).

**Code areas** are assigned per role in `AGENTS.md` (builder: server/app/data,
`scripts/dev.sh`/`reset.sh`; frontend: UI and copy; ai: model/prompts/evals;
qa: `scripts/smoke.sh` and tests). A task prompt
may grant a different area explicitly ("Files you own: …"); that grant wins for
that task only.

**Coverage.** Every area has an owner even when the role is not running; the
lead assigns the fallback explicitly in action prompts:

| Area | Owner | Fallback |
|---|---|---|
| Product, user validation, scope, submission | lead | — |
| Research: alternatives, competitors | critic | lead |
| UX/design: flow, copy, states | frontend | builder |
| Engineering, `scripts/`, STACK.md facts | builder | — |
| AI: model, prompts, evals, cost | ai | builder |
| QA: smoke, happy path, cold start, submission checks | qa | builder (smoke), lead |
| Security/privacy basics | builder (code), critic (review) | lead |
| Pitch narrative, script, judge Q&A | pitch | qa, then lead |
| Mock-judge drill | critic asks, pitch answers | lead asks, qa answers |

**Plain-English rule.** `docs/BRIEF.md`, `docs/STACK.md`, and
`docs/PITCH_QA.md` are written for the human and the judges: no jargon without
a one-line explanation, nothing claimed that does not run.

## 3. The cycle

```
            ┌───────────────────────────────────────────────────────────┐
            │ hack auto: loop until stop | STOP file | deadline-5m | max │
            └───────────────────────────────────────────────────────────┘
  1. pre-check  any role blocked on an approval dialog? → notify human, exit 2
  2. plan       rm .hack/next.json; send cycle prompt to lead (sync, timeout)
  3. read       valid next.json? use it : use phase default actions
  4. stop?      stop=true → status=done, notify human, exit
  5. dispatch   send each action to its role (async)
  6. settle     wait for every dispatched role (timeout per role)
  7. post-check any role blocked? → notify human, exit 2
  8. record     cycles+1, last_phase, status=running; sleep interval
```

Phases come from wall-clock percentage of the timebox:

| Phase | % elapsed | Goal | Hard rules |
|---|---|---|---|
| discover | 0–15 | Brief (+ validation, alternatives), one demo moment, cut list, STACK.md draft, first 3 tasks | No feature code beyond starter |
| build | 15–65 | Ugly end-to-end path first, then make it real; pitch one-liner + Q&A draft | No new deps after 60% |
| integrate | 65–80 | Real data/model behind the same interface | Mock kept; `docs/DEMO.md` + 3-min script by 70% |
| harden | 80–90 | Demo-path bugs, seed, states, README, security/privacy pass, mock-judge drill | **Feature freeze at 85%** |
| demo | 90–100 | Rehearse, screenshots, recording, submission checklist | Code only if the demo breaks |
| overtime | >100 | Stabilise what works, record it, stop | Cut everything else |

Autopilot stops by itself when under 5 minutes remain.

## 4. `.hack/next.json`

### Schema

```json
{
  "phase":   "discover | build | integrate | harden | demo | overtime",
  "summary": "string — one line for the human: works / next / biggest risk",
  "stop":    false,
  "actions": [
    { "role": "builder", "prompt": "string — self-contained task" }
  ]
}
```

| Field | Type | Rules |
|---|---|---|
| `phase` | string | Echo the phase from the cycle prompt |
| `summary` | string | One line. Starts with `NEEDS HUMAN:` when asking the human |
| `stop` | boolean | JSON `true`/`false`, not a string |
| `actions` | array | 0–3 items; at most one per role; roles from `.hack/config.json` `roles` |
| `actions[].role` | string | Exact role name (`builder`, not `Builder` or the agent's pane name) |
| `actions[].prompt` | string | Self-contained, ≤ ~150 words, includes task ID, files, `done when:`, verify command |

The orchestrator only reads these four keys. Do not rely on any other key.

### Writing it safely

```bash
cat > .hack/next.json.tmp <<'JSON'
{ "phase": "build", "summary": "…", "stop": false, "actions": [ … ] }
JSON
jq -e '.actions|type=="array" and length<=3' .hack/next.json.tmp >/dev/null \
  && mv .hack/next.json.tmp .hack/next.json
```

Write → validate → atomic `mv`. A half-written file is treated as "no plan"
and the orchestrator falls back to phase defaults, wasting a cycle.

### Action prompt template

```
T<n> · <goal in one sentence>.
Files you own: <paths>. Do not touch: <paths>.
Done when: <observable result>. Verify with: <command>.
Context: <the one fact they need; point to a file, don't paste it>.
If blocked after 2 attempts: mock it, journal the exact error, reply blocked.
```

### Examples

**Discover, squad team:**

```json
{
  "phase": "discover",
  "summary": "Brief filled: 'paste a syllabus, get a week-by-week study plan'. Starter runs. Risk: no LLM key yet.",
  "stop": false,
  "actions": [
    {"role": "builder", "prompt": "T2 · Add POST /api/plan returning the hard-coded plan in docs/DECISIONS.md D2. Files you own: app.py, data/. Do not touch: llm.py, index.html. Done when: curl -s -X POST localhost:8000/api/plan -d '{\"syllabus\":\"x\"}' returns 4 weeks of items. Verify with that curl. Commit with explicit paths and journal the run command."},
    {"role": "ai", "prompt": "T3 · Make llm.py generate a plan matching D2's JSON shape, with a deterministic mock when LLM_API_KEY is unset. Files you own: llm.py, prompts/, evals/. Done when: python3 -c 'import llm; print(llm.plan(\"Intro to ML\"))' prints valid D2 JSON in mock mode. Add 5 eval inputs in evals/."},
    {"role": "qa", "prompt": "T4 · Write the Smoke check and numbered happy path in docs/DEMO.md for the demo moment in docs/BRIEF.md. Files you own: docs/DEMO.md. Done when: the smoke commands run against the current starter and pass."}
  ]
}
```

**Thrash detected — shrink instead of resending:**

```json
{
  "phase": "build",
  "summary": "Live PDF parsing failed 2 cycles (encoding errors). Cutting to pasted text; PDF moved to NOT-building.",
  "stop": false,
  "actions": [
    {"role": "builder", "prompt": "T9 · Remove the PDF upload path from the demo flow; accept pasted text only (see D4). Files you own: app.py. Done when: the smoke check passes with pasted text and no PDF code runs. Verify with the smoke check in docs/DEMO.md."}
  ]
}
```

**Needs the human:**

```json
{
  "phase": "integrate",
  "summary": "NEEDS HUMAN: No LLM key in .env. Ship mock + cached demo output (default), or add LLM_API_KEY and run 'hack auto'?",
  "stop": true,
  "actions": []
}
```

**Done:**

```json
{
  "phase": "demo",
  "summary": "Demo ready: smoke green twice from cold start, mock mode verified, script timed at 2:50. See docs/DEMO.md.",
  "stop": true,
  "actions": []
}
```

## 5. Status, journal, and board formats

**Reply** (every worker, every turn — five lines):

```
STATUS: done | partial | blocked
DID: <what is now true> (verified: <command> → <result>)
NEXT: <single next action>
BLOCKER: none | <exact error + what you need from whom>
FILES: <paths changed>
```

- `done` — the task's `done when:` was observed this turn. Task marked done.
- `partial` — progress committed, more needed; NEXT says exactly what.
- `blocked` — cannot proceed without someone else; BLOCKER is specific.

The lead's cycle reply is one line: `CYCLE <n> <phase> actions=<n> stop=<bool>`.
The critic's DID carries `score <x>/<max>; top risk; cheapest fix`.
The pitch coach's DID carries `script <m:ss>; Q&A <k>/<n>, <w> WEAK; drill avg <x>`.

**Journal entry** (append, newest last):

```
### <UTC ISO time> · <role> · T<n>
- <what changed / what is now true>
- <run command, URL, or the exact error>
```

Blocked entries start the first bullet with `BLOCKED T<n>:` and end with
`need: <what, from whom>`.

**Board line** (`docs/TASKS.md`, parsed by `lib/board.py`):

```
- [ ] T7 · <title> — done when: <observable result> (@owner)
```

`[ ]` open, `[~]` in progress, `[x]` done; title prefixes `BLOCKED:`, `BUG:`,
`CRIT:`, `SEC:`, `PITCH:`. The ` · ` (U+00B7) separator and the trailing `(@owner)` are required
for tooling. Sections: `## Now` (≤ 3), `## Next`, `## Done`.

## 6. Every turn, every agent

Agents may be fresh processes. The protocol assumes **zero memory**:

1. **Orient**: `AGENTS.md` (first turn or if unsure), `docs/BRIEF.md`,
   `docs/STACK.md`, `docs/TASKS.md`, journal tail, `docs/DECISIONS.md`,
   `git log --oneline -15`, `git status --short`. (The orchestrator's cycle
   and task prompts should list the same files, in this order.)
2. **Recover** leftovers in your own files from a killed run.
3. **Pick** the prompt's task; else your claimed task; else reply blocked.
4. **Smallest change** toward `done when:`.
5. **Verify** by running it; quote the evidence.
6. **Record**: commit explicit paths, board, journal.
7. **Reply** five lines.

## 7. Blocked: what to do

| Situation | Worker does | Lead does |
|---|---|---|
| Same error twice | Change approach; read code path; one hypothesis | — |
| Three failures on one piece | Mock/hard-code it behind the same interface; journal | Accept, or cut it next cycle |
| Needs another owner's file | Journal the request with exact change; continue elsewhere | Sequence it into that owner's next action |
| Spec unclear | Pick the reasonable default, record it in DECISIONS, continue | Confirm or supersede |
| Missing key / account / money / hardware | Use mock mode; journal `BLOCKED … need: human` | `NEEDS HUMAN:` with a default |
| Destructive or irreversible action needed | Stop; journal; reply blocked | `NEEDS HUMAN:` — never approve on the human's behalf |
| Approval dialog in a pane | Nothing (agent is waiting) | Orchestrator notifies the human; it never auto-answers |
| No task assigned | Reply `STATUS: blocked` "no task" | Assign or leave idle on purpose |

**Never auto-approved, by anyone:** deleting or overwriting others' files,
anything outside the repo, force push / history rewrite / remote push,
`sudo` / global installs, spending money, creating accounts, sending messages
or posts, committing secrets.

## 8. Recovery

### Agent killed mid-turn (timeout, crash, Ctrl+C)

- Symptoms: `.hack/runs/<role>.json` has `ok:false` (exit 124 = timeout), dirty
  files in `git status`, no journal entry.
- The next turn of **that role** inspects `git diff -- <its files>`; finishes or
  restores them. Other roles leave them alone.
- Lead: if a role timed out twice on the same task, the task is too big —
  split it.
- A killed agent may leave a dev server running. Before starting one, check the
  port; kill only processes you can attribute to your own role (PID files you
  wrote, or the command line you started).

### Lead wrote no plan / invalid JSON

The orchestrator uses phase default actions. Next cycle the lead must
re-orient and write a valid file. Two fallback cycles in a row → the human
should read `.hack/logs/lead.log` (headless) or the lead pane.

### Stale cycle lock

`.hack/.lock/pid` points at a dead process → the next `hack next/auto` reclaims
it automatically. Agents never create or delete `.hack/.lock`.

### Stale git lock

`.git/index.lock` exists: wait and retry. Remove it only when no `git` process
is running and it is older than 2 minutes; journal it.

### Broken `main`

Whoever notices: run the smoke check, find the breaking commit with
`git log --oneline -10` and `git show --stat`, notify its owner via the
journal (`BROKEN by <sha>: <error>`). The owner fixes forward (new commit), or
the lead tells them to `git revert <sha>` — never `reset`.

### Corrupted shared doc

If `docs/TASKS.md` stops parsing (`hack board` errors), the lead restores the
format from `git show HEAD:docs/TASKS.md` and re-applies the latest changes by
hand. Append-only docs: recover lost entries from `git log -p -- docs/JOURNAL.md`.

### Human intervention

- Pause: `touch .hack/STOP` (takes effect before the next cycle). Resume:
  `rm .hack/STOP && hack auto`.
- Redirect: edit `docs/BRIEF.md` or `docs/TASKS.md`, or append to
  `docs/DECISIONS.md`; the lead reads them next cycle. Do not hand-write
  `.hack/next.json` — the orchestrator deletes it before each lead turn.

## 9. Mock-judge drill

Owned by `critic` (asks and scores) and `pitch` (answers and fixes); fallback
lead asks, qa answers. Run at least once in harden, again after fixes.

1. The lead dispatches both in one cycle, or sequentially across two:
   critic writes 10 questions (8 from `docs/PITCH_QA.md`, 2 unseen) into the
   drill table; pitch answers each in ≤ 60 words, citing repo evidence.
2. Critic scores each 0–2 (0 vague/unsupported/wrong, 1 OK, 2 crisp with
   evidence) and logs `round · questions · score · weakest · fix`.
3. Pitch rewrites every 0/1 answer. If the weakness is the product (no
   validation, unclear stack, missing fallback), file a `PITCH:` task for the
   owner instead of polishing words.
4. Exit when average ≥ 1.5 and no 0s. The lead does not set `stop: true`
   before this passes (or the human waives it).

Example action pair:

```json
{"role": "critic", "prompt": "T13 · Mock-judge drill round 1: add 10 rapid-fire questions (8 from docs/PITCH_QA.md, 2 new) to the drill table, then score pitch's existing answers 0–2 with one-line reasons. Files you own: docs/REVIEW.md, the drill table in docs/PITCH_QA.md. Done when: the round row has a score and the 3 weakest answers named."},
{"role": "pitch", "prompt": "T13 · Rewrite every judge answer in docs/PITCH_QA.md scored 0 or 1 in the latest drill round; each ≤ 60 words with a file/command/number as evidence. File PITCH: tasks where the product lacks evidence. Files you own: docs/PITCH_QA.md (not the drill table). Done when: no answer is marked WEAK without a linked task."}
```

(Two actions writing different parts of one file is the one sanctioned
exception to single-writer; if they collide, run them in consecutive cycles.)

## 10. Headless vs. pane (herdr) backends

| | Headless (`cli`) | Panes (`herdr`) |
|---|---|---|
| Process | New `claude -p` / `codex exec` / `opencode run` / `gemini -p` per action | Long-lived interactive agent per role |
| Memory | **None** between turns. Repo is the memory | Session memory, but may be stale; still re-read files |
| Role brief | Must be included in every prompt (orchestrator's job) | Sent once at startup |
| Permissions | Usually auto-approved flags → agent self-polices section 7 rules | Agent may stop on an approval dialog → state `blocked` → human answers |
| Timeouts | Killed after `HACK_ROLE_TIMEOUT`; partial work possible | `--wait` returns; agent may keep working past it |
| Output | `.hack/logs/<role>.log` (lead reads tails) | `hack read <role>` |
| Talking to others | Only through files and `next.json`. **Never `hack ask`** (spawns a nested agent) | `hack ask <role>` allowed for short questions |
| Parallelism | All dispatched roles run at once in one working tree | Same |

Consequences for prompts: in headless mode every prompt must carry the task ID,
files, done condition, and verify command, because the agent knows nothing else
except what it reads from disk.

## 11. Invariants (checked by reviewers, ideally by code)

1. At most one orchestrator cycle runs per project.
2. At most one in-flight action per role.
3. `next.json` has ≤ 3 actions, valid roles, boolean `stop`.
4. Shared logs only grow; nobody rewrites them.
5. `main` passes the smoke check at the end of every turn, or the journal says
   why not and who is fixing it.
6. No agent performs a never-auto-approved action (section 7).
7. Every `stop: true` either has a verified definition of done or starts with
   `NEEDS HUMAN:`.
8. `docs/STACK.md` changes in the same commit as any stack change.
9. Every claim in `docs/PITCH_QA.md` points at something that runs.
