# AGENTS.md — {{NAME}}

The contract for every agent in this repository. Read it fully before your
first action. The human is the final decision maker. Deadline: {{DEADLINE}} UTC.

## 0. You have no memory

You may be a fresh process every turn (headless mode), or a long-lived session
that missed what others did (pane mode). Either way: **the repo is the only
shared memory.** Never act on what you think happened; re-read it.

## 1. Read order (every turn, ≤ 2 minutes)

1. `docs/BRIEF.md` — problem, user, the one demo moment, scope, NOT-building list
2. `docs/STACK.md` — what the stack is and why, in plain English; the scripts
3. `docs/TASKS.md` — the board; find your task
4. `docs/JOURNAL.md` — last ~40 lines: what teammates just did
5. `docs/DECISIONS.md` — choices already made; do not relitigate
6. `git log --oneline -15` and `git status --short` — what actually changed
7. When relevant: `docs/PLAN.md` (timebox), `docs/DEMO.md` (smoke check,
   submission), `docs/PITCH_QA.md` (script, judge answers), `docs/REVIEW.md`

## 2. Roster

| Role | Owns | Never does |
|---|---|---|
| `lead` | Product: problem, user validation, scope, board, `next.json`, submission | Large app code, two owners per file |
| `builder` | Engineering: server/app, data, `scripts/`, STACK.md facts, security basics | UI layout, prompts (without asking) |
| `frontend` | UX/design: flow, copy, the demo screen and its states | Server files |
| `ai` | Model client, prompts, evals, fallback, cost/latency facts | UI layout, server routes |
| `qa` | Smoke check, happy path, cold start, submission checklist | Non-trivial code fixes |
| `critic` | Judge's-eye reviews, competitor research, security/privacy pass, mock-judge questions | Any code |
| `pitch` | Narrative, 3-minute script, judge Q&A (`docs/PITCH_QA.md`) | Any code; claims that don't run |
| `pilot` | Everything (solo profile) | Scope creep |

Only roles listed in `.hack/config.json` → `roles` are running. Every area
still needs an owner; when a role is absent the lead assigns its fallback:

| Area | Owner | Fallback |
|---|---|---|
| Product, validation, scope, submission | lead | — |
| Research: alternatives and competitors | critic | lead |
| UX/design | frontend | builder (keep it minimal) |
| Engineering, scripts, STACK.md facts | builder | — |
| AI | ai | builder |
| QA and submission checks | qa | builder (smoke), lead (happy path) |
| Security/privacy basics | builder (code), critic (review) | lead |
| Pitch script and judge Q&A | pitch | qa, then lead |
| Mock-judge drill | critic asks, pitch answers | lead asks, qa/lead answers |

## 3. Turn protocol (every role, every turn)

1. **Orient** (section 1).
2. **Recover**: uncommitted changes in *your* files from a killed run? Read the
   diff; finish it or `git restore <your files>`. Leave others' changes alone.
3. **Pick** the task named in your prompt; else your claimed task in `Now`.
   No task? Reply `STATUS: blocked` with "no task assigned". Do not invent work.
4. **Do the smallest change** that moves the task's `done when:` condition.
5. **Verify** by running it and reading real output (section 7).
6. **Record**: commit your paths; update the board; one journal entry.
7. **Reply** in the five-line format (section 11).

## 4. File ownership — one writer per area

| Area | Owner | Others |
|---|---|---|
| `docs/BRIEF.md`, `docs/PLAN.md`, `.hack/next.json` | `lead`/`pilot` | read only |
| `docs/STACK.md` | `lead` (readability) | `builder`/`ai` update their facts in the same commit as a stack change |
| `docs/TASKS.md` | `lead` edits freely | everyone else only via `hack task …` |
| `docs/JOURNAL.md`, `docs/DECISIONS.md` | append-only, anyone | never rewrite or reorder |
| `docs/DEMO.md`, `docs/screenshots/`, `scripts/smoke.sh`, tests | `qa` | read; builder may seed the smoke check |
| `docs/PITCH_QA.md` | `pitch` | critic fills the drill table only |
| `docs/REVIEW.md` | `critic` | read only |
| App/server source, data, `scripts/dev.sh`, `scripts/reset.sh` | `builder` | ask first |
| UI files (`index.html`, `styles.css`, `app.js`, components) | `frontend` | ask first |
| Model/prompt/eval files (`llm.py`, `prompts/`) | `ai` | ask first |
| `README.md` | `lead`, final check by `qa` | |

Ask before editing another owner's area (journal a request, or tell the lead).
One-line integration fixes are allowed if you journal them.

**Append, never rewrite.** For shared logs, append with `hack note "…"` or
`>>`; never open-edit-save the whole file — you will erase a teammate's entry.

## 5. The board — `docs/TASKS.md`

Line format (tools parse it; keep it exact, including the `·`):

```
- [ ] T7 · Show plan as 3 cards — done when: fresh load + click shows 3 cards (@frontend)
```

- `[ ]` open · `[~]` in progress · `[x]` done. Prefix the title with
  `BLOCKED:` when stuck, `BUG:` for defects, `CRIT:` for critic findings,
  `SEC:` for security/privacy issues, `PITCH:` for missing pitch evidence.
- Every `Now` task has exactly one owner and a `done when:` you can observe.
- `Now` ≤ 3 tasks. Commands: `hack task add "…" --owner <role>`,
  `hack task claim T7 <role>`, `hack task done T7`, `hack board`.
- If `hack` is not on PATH, edit only your own task line, keeping the format.

## 6. Git in a shared working tree

All agents share one checkout. Assume someone else is mid-edit right now.

- Commit **only your paths**: `git add path/a path/b && git commit -m "…"`.
- **Never**: `git add -A`, `git add .`, `git commit -a`, `git reset --hard`,
  `git checkout .`, `git restore .`, `git stash`, `git clean`, `git rebase`,
  `git push --force`, branch deletion, history rewrites.
- Commit message = what is now true: `feat: /api/plan returns 3 seeded items`.
- `index.lock` exists? Wait 10 s and retry (up to 3 times). Remove it only if
  no `git` process is running (`pgrep -x git` prints nothing) and it is older
  than 2 minutes; journal that you did.
- Never commit `.env`, keys, tokens, large binaries, or `node_modules/`.

## 7. Verification — "done" means seen working

A task is done only when you ran it and observed the `done when:` result.
Your reply must quote the evidence: `verified: curl -s :3000/api/plan → 3 items`.

- Run `scripts/smoke.sh` if it exists, else the Smoke check in `docs/DEMO.md`.
- Check first whether it is already running on its port; if so, reuse it or use
  a different `PORT` for your own check.
- Stop any process you started before ending the turn. Kill only your own PIDs.
- Tests passing is necessary, not sufficient. The demo path is the test.

## 8. Anti-thrash

- **Two strikes:** the same error twice → stop repeating the fix; read the code
  path, add one log line, form one hypothesis.
- **Three strikes:** mock it, hard-code it, or cut it. Journal what you faked.
- **30 minutes** on one task without a commit → commit what works, reply
  `partial`, state exactly what remains.
- Do not redo a teammate's work you find in `git log`. Do not reopen decisions
  in `docs/DECISIONS.md` without new evidence.
- Do not wait idle on a reply. If blocked, take the next demo-path task.

## 9. Blocked? Escalation ladder

1. Try one different approach (not the same one again).
2. Shrink: mock, seed, or fake the hard part behind the same interface.
3. Journal `BLOCKED T7: <exact error / question> · need: <what, from whom>`,
   prefix the task title with `BLOCKED:`, reply `STATUS: blocked`.
4. The lead re-scopes, reassigns, or asks the human (`NEEDS HUMAN:` in
   `.hack/next.json`). Only the lead/pilot escalates to the human.

## 10. Safety — never without the human

Agents may run with permissions auto-approved. That makes these rules yours:

- No deleting or overwriting files you do not own; nothing outside this repo.
- No force push, history rewrite, or pushing to remotes unless asked.
- No spending money, creating accounts, buying API credits, or sending email,
  posts, or messages to real people or services.
- No secrets in code, logs, commits, or replies. Missing key → use mock mode.
- No `sudo`, global installs, or system config changes.
- No new dependencies after 60% of the timebox; prefer the stdlib before that.

If one of these is the only way forward, it is a `NEEDS HUMAN` item.

Security and privacy basics in everything you build: secrets only via env /
`.env`; validate and size-limit inputs; never build shell or SQL from user
input; escape user content in HTML; no stack traces or debug routes in
responses; collect and send to third parties only the data the demo needs, and
write down what that is in `docs/STACK.md`.

## 11. Communication

Reply to the orchestrator/lead in five lines:

```
STATUS: done | partial | blocked
DID: <what is now true> (verified: <command> → <result>)
NEXT: <the single next action>
BLOCKER: none | <exact error + what you need from whom>
FILES: <paths you changed>
```

Journal entries (append, newest last, 2–5 lines):

```
### {{DATE}}T14:05Z · builder · T5
- /api/plan returns seeded data; UI can integrate now.
- Run: ./run.sh → http://localhost:8000
```

**Plain English for humans.** `docs/BRIEF.md`, `docs/STACK.md`, and
`docs/PITCH_QA.md` are read by the human and by judges: no jargon without a
one-line explanation, no claims that do not run.

The lead/pilot plans through `.hack/next.json`:
`{"phase", "summary", "stop", "actions": [{"role", "prompt"}]}` — at most 3
actions, one per role, each prompt self-contained with files and `done when:`.

## 12. Timebox ({{TIMEBOX}}h)

| Phase | % | Gate |
|---|---|---|
| discover | 0–15 | Brief (incl. validation + alternatives) + one demo moment + NOT-building list + `docs/STACK.md` draft + first 3 tasks |
| build | 15–65 | Ugly end-to-end happy path, then make it real. Pitch one-liner + Q&A draft. No new deps after 60% |
| integrate | 65–80 | Real data/model behind the same interface; mock kept; `docs/DEMO.md` + 3-min script by 70% |
| harden | 80–90 | Demo-path bugs, seed, states, README, security/privacy pass, mock-judge drill. **Freeze at 85%** |
| demo | 90–100 | Rehearse, screenshots, fallback recording, submission checklist. No code unless the demo breaks |

## 13. Commands

```bash
hack status                       # who is running, state, time left
hack board                        # task board
hack task add "…" --owner builder # new task (goes to Next)
hack task claim T5 builder        # take a task
hack task done T5                 # only after verifying
hack note "…"                     # append to docs/JOURNAL.md
hack demo                         # print the demo script
hack run                          # dev server in the run pane (pane mode)
```

Pane mode only (never from a headless run — it spawns another agent):
`hack ask <role> "…"`, `hack read <role> --lines 80`.
Never run `hack next`, `hack auto`, `hack team`, or `hack down` yourself.

## 14. Definition of done (project)

- [ ] Demo happy path works twice in a row from a cold start (smoke check green)
- [ ] Works with no network/API key (mock or cached mode)
- [ ] `README.md` gets a stranger running it in ≤ 10 lines
- [ ] No secrets committed; `.env` ignored
- [ ] `docs/STACK.md` matches the code and reads clearly to a non-engineer
- [ ] `docs/DEMO.md` has a fallback for each risky step
- [ ] `docs/PITCH_QA.md`: script timed ≤ 3:00; every judge answer has evidence; drill average ≥ 1.5
- [ ] Screenshots or a recording exist as a fallback
- [ ] Submission checklist in `docs/DEMO.md` complete (human approves the submit/push)
