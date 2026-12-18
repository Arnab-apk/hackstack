# hackstack

Turn a rough idea into a working hackathon demo with a coordinated team of AI agents.

You type one sentence. hackstack scaffolds the repo, writes the brief and timeboxed
plan, starts a team of agents (lead, builder, frontend/ai specialist, qa, optional
critic), and runs an orchestration loop that keeps assigning work, verifying the
demo path, and cutting scope until the demo is ready — or until you're needed.

It is **portable**: the same framework runs agents in [herdr](https://herdr.dev)
panes when you're inside herdr, or as plain headless CLI agents (`claude`,
`codex`, `opencode`, `gemini`) anywhere else — a normal terminal, a server, CI.

## Quick start

```bash
./install.sh                 # symlinks ~/.local/bin/hack
hack doctor                  # checks tools + available agent CLIs

# inside herdr: agents appear in tabs/panes you can watch
hack start "an app that turns lecture notes into quizzes" --timebox 24

# anywhere else (or force it): headless agents, same loop
hack start "cli tool that diffs two folders" --backend cli --kind claude --auto
```

`hack start` will:

1. detect the project type (`web`, `api`, `ai`, `cli`, `blank`) and scaffold a running starter
2. write `docs/BRIEF.md`, `docs/PLAN.md`, `docs/TASKS.md`, `docs/DECISIONS.md`, `docs/DEMO.md`, `docs/JOURNAL.md`, `AGENTS.md`
3. start the agent team (herdr panes or headless CLIs)
4. run cycle 1: the lead reads the idea, scopes it, writes `.hack/next.json` with the next actions, and the orchestrator dispatches them
5. optionally keep looping (`--auto`) until the lead marks the demo-ready, someone is blocked, or the deadline nears

Watch and steer:

```bash
hack status                # team states, phase, time left, board count
hack checkpoint            # status + last journal entries
hack auto --detached       # background loop; log in .hack/auto.log
hack ask lead "cut everything except the live demo"
hack read builder --lines 60
hack stop                  # stop after the current step
hack report                # write docs/REPORT.md
```

## How it works

```
 rough idea
     │
     ▼
 hack start ──► scaffold repo + docs + .hack/config.json
     │
     ▼
 team up: lead · builder · specialist (frontend|ai) · qa [· critic]
     │            herdr panes  OR  headless CLI processes
     ▼
 ┌──────────── orchestration cycle (hack next / hack auto) ────────────┐
 │ 1. phase from the clock: discover → build → integrate → harden → demo │
 │ 2. lead reads docs + board + status                                   │
 │ 3. lead updates TASKS.md and writes .hack/next.json:                  │
 │      { phase, summary, stop, actions:[{role, prompt}] }              │
 │ 4. actions dispatched to agents and waited on (parallel)              │
 │ 5. board / journal / decisions stay the shared memory                │
 └───────────────────────────────────────────────────────────────────────┘
     │
     ▼
 stops when: lead sets stop=true · a human answer is needed · deadline < 5m · max cycles
```

Everything is coordinated through files in the repo, so agents are stateless
between turns, crashes are recoverable, and any agent (or human) can join by
reading `AGENTS.md`.

### Phases

| Phase | Time | Goal |
|---|---|---|
| discover | 0–15% | brief filled, scope cut to one demo moment, tasks assigned |
| build | 15–65% | demo happy path runs end to end |
| integrate | 65–80% | real data/model behind the same interface, mock fallback intact |
| harden | 80–90% | errors handled, seed data, README, screenshots |
| demo | 90–100% | feature freeze, pitch rehearsed, fallback recorded |

### Team profiles (`--team`)

| Profile | Roles |
|---|---|
| `solo` | pilot |
| `duo` | lead, builder |
| `squad` (default) | lead, builder, specialist (`frontend` for web, `ai` for ai), qa |
| `full` | squad + critic (judge's perspective, security/privacy + competitive research) + pitch coach (story, judge Q&A, drills) |

## Backends

| Backend | When | How agents run | Best for |
|---|---|---|---|
| `herdr` | default inside a herdr pane | one pane per role; you can watch and talk to any agent | live hackathon, human in the loop |
| `cli` | default everywhere else | headless CLI subprocess per action, logs in `.hack/logs/<role>.log` | servers, CI, plain terminals, forcing a specific agent |

Pick an agent with `--kind`:

| Kind | Headless command | Notes |
|---|---|---|
| `claude` | `claude -p --dangerously-skip-permissions` | Claude Code; override flags with `HACK_CLAUDE_ARGS` |
| `codex` | `codex exec --dangerously-bypass-approvals-and-sandbox` | OpenAI Codex CLI |
| `opencode` | `opencode run --auto` | OpenCode |
| `gemini` | `gemini -p <prompt> --yolo` | Gemini CLI |

`--kind auto` picks the first one installed in that order. Headless mode
auto-approves tool use so agents can actually edit files and run commands —
that is the point of the tool, but only run it in a repo/workspace you trust.
Every headless invocation is wrapped in `timeout` (default 30 min, `HACK_ROLE_TIMEOUT`)
and runs in its own process group so `hack stop` / `hack down` / Ctrl+C cannot
leave orphaned agents editing the repo. Set `HACK_SAFE=1` for narrower
edit-only permissions (`claude --permission-mode acceptEdits`,
`codex exec --sandbox workspace-write`, `gemini --approval-mode auto_edit`)
instead of the default auto-approve flags.

You can also run any interactive agent manually: `hack role builder` prints the
role brief; paste it into Claude Code / Codex / whatever along with
"Read AGENTS.md and work as the builder."

## Commands

| Command | Purpose |
|---|---|
| `hack start "<idea>" [flags]` | create project + team (+ cycle 1, or `--auto`) |
| `hack new <name> [flags]` | scaffold only / with team, no idea |
| `hack init [flags]` | add hackstack to an existing repo |
| `hack team [--backend …] [--kind …] [--start]` | start/restart the team |
| `hack status` / `checkpoint` | inspect state |
| `hack next` | one orchestrated cycle |
| `hack auto [--detached] [--interval S] [--max-cycles N]` | loop cycles |
| `hack stop` | stop autopilot after current step |
| `hack ask <role\|all> "<msg>" [--wait]` | message an agent |
| `hack read <role> [--lines N]` | read recent agent output/log |
| `hack note "<msg>"` | append to `docs/JOURNAL.md` |
| `hack board` / `plan` / `stack` / `pitch` / `demo` | show board / plan / plain-English stack & why / pitch script & judge Q&A / demo script |
| `hack task add\|claim\|done\|list\|lint` | edit `docs/TASKS.md` (locked, concurrency-safe) |
| `hack commit -m "<msg>" <paths…>` | locked, path-scoped git commit (safe with parallel agents) |
| `hack report` | write `docs/REPORT.md` |
| `hack role <role>` | print a role brief |
| `hack run` | start the dev server (herdr run pane or foreground) |
| `hack focus` | focus the herdr workspace |
| `hack down [--yes]` | close workspace / stop CLI agents |
| `hack list` | list projects in `~/Projects` |
| `hack doctor` | environment check |

Useful flags: `--type web|api|ai|cli|blank`, `--team solo|duo|squad|full`,
`--backend auto|herdr|cli`, `--kind auto|claude|codex|opencode|gemini`,
`--timebox <hours>`, `--name`, `--dir`, `--no-agents`, `--no-cycle`, `--auto`,
`--detach`, `--dry-run`. Run `hack help` for everything.

## What's in the repo

```
hackstack/
├── bin/hack                 CLI entrypoint
├── lib/
│   ├── common.sh            config, timebox, rendering helpers
│   ├── scaffold.sh          templates, docs generation, git init
│   ├── herdr.sh             herdr API wrappers
│   ├── team.sh              herdr topology + role startup
│   ├── backend.sh           role API over herdr / headless CLIs
│   ├── orchestrator.sh      phases, cycles, autopilot, report
│   └── board.py             TASKS.md editor
├── roles/                   lead, builder, frontend, ai, qa, critic, pitch, pilot
├── templates/               web, api, ai, cli, blank starters (each with scripts/smoke.sh) + shared docs
├── docs/                    PROTOCOL.md (agent contract), PLAYBOOK.md (strategy), REVIEW-claude.md
├── tests/                   smoke.sh + robustness.sh (fake headless agents)
└── install.sh
```

Each generated project gets `.hack/config.json` (project settings), `.hack/next.json`
(lead's next actions, ephemeral), `.hack/runs/` + `.hack/logs/` (CLI backend state),
and the shared docs above.

## Reliability rules

- **No automatic approvals**: if a herdr agent is `blocked` on an approval or
  question dialog, the loop stops and notifies you; it never guesses.
- **Lead contract**: the lead must write `.hack/next.json`; malformed/missing
  plans fall back to phase-appropriate defaults and are logged.
- **Bounded autonomy**: max cycles, lead/action timeouts, deadline stop, and a
  global cycle lock (`flock`). `hack stop` terminates in-flight CLI agents and
  ends autopilot cleanly.
- **Validated lead plans**: `.hack/next.json` roles must belong to the team,
  duplicates are dropped, max 3 actions; invalid/missing plans fall back to
  phase defaults. Previous plans are archived in `.hack/history/`.
- **Self-correcting loop**: each cycle shows the lead a digest (last plan, exit
  codes, log tails, commits since last cycle). Repeated no-progress cycles mark
  the run `stalled` and notify you instead of burning tokens.
- **Honest stop states**: `done` (demo ready), `needs_human` (lead question),
  `blocked` (approval dialog waiting in a herdr pane), `stalled`, `stopped`.
- **One action per role at a time**; agents commit only the paths they changed
  (`hack commit`), and the task board is file-locked so parallel edits are safe.
- **Headless failures are isolated**: a failed agent run sets `error` state and
  logs the tail of its output; other actions still complete.
- **Git history is the durable memory**: agents re-read docs + `git log` each
  turn because headless runs have no memory of previous turns.

## Environment variables

| Variable | Default | Meaning |
|---|---|---|
| `HACK_CYCLE_INTERVAL` | `20` | seconds between autopilot cycles |
| `HACK_MAX_CYCLES` | `60` | max autopilot cycles per run |
| `HACK_LEAD_TIMEOUT` | `900000` | ms to wait for the lead per cycle |
| `HACK_ACTION_TIMEOUT` | `1800000` | ms to wait per herdr action |
| `HACK_ROLE_TIMEOUT` | `1800` | seconds per headless CLI run |
| `HACK_<KIND>_ARGS` | – | extra flags for that agent CLI (e.g. `HACK_CLAUDE_ARGS="--model sonnet"`) |
| `HACK_SAFE` | `0` | `1` = narrower edit-only permissions for headless agents |
| `HACK_STALL_CYCLES` | `3` | stop autopilot after this many no-progress cycles |
| `HACK_LEAD_SETTLE_WAIT` | `60` | seconds to wait for a slow herdr lead before skipping dispatch |
| `HACK_PROJECT` | cwd | target project when running outside its directory |

## Test

```bash
./tests/smoke.sh        # end-to-end: scaffold, cycle, autopilot, board, templates
./tests/robustness.sh   # bad plans, needs-human, stalls, concurrent board edits, special chars
```

Both use fake scripted agents; no network and no model calls.

## More reading

- `docs/PLAYBOOK.md` — how to win the timebox: scope, demo-first build, pitch
- `docs/PROTOCOL.md` — full agent coordination contract and `next.json` schema
- `docs/REVIEW-claude.md` — robustness review notes from the Claude helper session
