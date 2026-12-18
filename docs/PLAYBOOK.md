# Hackathon playbook

Practical tactics for the lead (or pilot). The protocol (`docs/PROTOCOL.md`)
says *how* the team coordinates; this says *what to do* to win. Project files
referenced here: `docs/BRIEF.md`, `docs/STACK.md`, `docs/TASKS.md`,
`docs/DEMO.md`, `docs/PITCH_QA.md`. One rule above all:

> **The demo is the product.** Judges score what they see work in three
> minutes, not what is in the repo.

---

## 1. The first 15% (discover)

Output of this phase, in this order:

1. **One-sentence problem.** "A <specific person> struggles to <task> when
   <moment>, because <reason>." If you cannot name the person, the idea is too vague.
2. **The demo moment.** "When the judge <does X>, they see <Y>, which proves
   <Z>." One interaction, ≤ 20 seconds, visible from the back row.
3. **The NOT-building list.** At least five tempting things, written down: auth,
   settings, onboarding, multi-user, history, admin, payments, mobile app,
   integrations beyond one. Writing them down is what stops agents building them.
4. **The interface contract** (DECISIONS D2): the request/response or command
   output of the demo path. This lets builder, frontend, and ai work in parallel.
5. **Validation, 15 minutes** (BRIEF §9): find evidence real people have this
   problem — a forum thread, a review complaining about an alternative, a
   statistic with a source, the human's own experience. Label guesses
   `ASSUMPTION`. Judges forgive thin evidence; they punish none.
6. **Alternatives** (BRIEF §10, critic researches): what the user does today
   and the 2–3 products a judge will name, with one line on where each falls
   short. This becomes your "why this?" answer.
7. **`docs/STACK.md` draft**: the starter plus anything the demo moment
   obviously needs, each with a plain-English line.
8. **Three tasks in `Now`**, each with an owner and `done when:`.

If the idea is ambiguous, pick the interpretation that gives the most visual
demo moment, record it as a decision, and move on. Ask the human at most one
question, with your default.

## 2. Scope cutting

Score every candidate feature:

| Question | If "no" |
|---|---|
| Does the demo moment need it? | Cut |
| Will a judge see it in 3 minutes? | Cut |
| Can it be faked convincingly with seed data? | Fake it |
| Can it be built and verified in ≤ 45 minutes? | Shrink it until it can |
| Does it add a new dependency or service? | Prefer the stdlib or a mock |

Cut ladder when behind schedule, in order: polish → secondary screens → live
integrations (keep mock) → edge cases off the demo path → the second "wow".
Never cut: the happy path, the mock fallback, the reset/seed command.

Faking is legitimate (seeded data, cached model output, a scripted "live"
event) as long as the pitch is honest when asked "what is real?".

## 3. Demo-first development

1. **Walking skeleton first** (by ~25%): the full demo path runs end to end
   with hard-coded data and an ugly UI. Every later change keeps it running.
2. **Make it real from the front**: replace the fake piece the judges will
   look at hardest first (usually the model output or the core result).
3. **Mock behind the same interface**: one function, two modes, switched by
   env var or missing key. The demo can always fall back without code changes.
4. **Seed data** that tells a story (a named user, a realistic input), not
   `foo`/`test123`.
5. **Smoke check** in `docs/DEMO.md` from the first hour; every agent runs it.
6. **Cache the demo input's live output** so the stage run is instant and
   identical.

## 4. Tech stack: boring, explained, scripted

Pick the most boring stack that delivers the demo moment: the starter, the
stdlib, one hosted API if it *is* the wow. Every extra piece costs setup time
and one more judge question you must answer.

`docs/STACK.md` is the human's (and the judges') window into the tech. Keep it
true and readable:

- **One sentence** a non-engineer understands: what happens when you click.
- **A row per piece**: what it is in plain English, its job here, why we
  chose it *for this hackathon* (speed, zero install, the sponsor's API…).
- **What is real vs. mocked**, and how to switch.
- **Alternatives rejected** with one honest reason each ("React: build tooling
  not worth it for one screen").
- **With more time** — what you would change; this is your scalability answer.
- **Security/privacy** — where secrets live, what user data is stored or sent.

The builder updates it in the same commit as any stack change; the lead
re-reads it every phase and rewrites anything jargon-heavy. Scripts make the
stack runnable without reading code: `scripts/dev.sh` (start),
`scripts/reset.sh` (demo state), `scripts/smoke.sh` (pass/fail check).

## 5. A full team, even with few agents

Nothing a judge cares about may be ownerless. Coverage (owner → fallback):

| Area | Owner | Fallback | Minimum bar |
|---|---|---|---|
| Product + user validation | lead | — | Specific user, sourced evidence or labelled assumptions |
| Research / alternatives | critic | lead | 3 alternatives, why ours wins in one sentence |
| UX / design | frontend | builder | Primary action obvious in 3 s; loading/empty/error states; real copy |
| Engineering | builder | — | Happy path runs from a cold start; scripts; STACK.md true |
| AI | ai | builder | Mock + cache fallback; 5-input eval; cost and latency known |
| QA | qa | builder, lead | Smoke check green twice; README verified verbatim |
| Security / privacy | builder + critic | lead | No secrets in git; inputs validated; data flows written down |
| Pitch + Q&A | pitch | qa, lead | Timed script; 15–20 answers with evidence; drill passed |
| Submission | lead (qa verifies) | — | Every checklist item ticked before the deadline |

UX in one paragraph: one screen, one primary action, one unmistakable result.
Write the flow first (arrive → see → do → result → next). Real copy in the
user's words. Design for a projector: big type, high contrast, nothing below
the fold that matters.

Security/privacy in one paragraph: secrets in `.env` only; validate and cap
inputs; never build shell/SQL from user input; escape user content; send the
model only what it needs; store nothing you cannot explain. Have a one-line
answer for "what happens to my data?".

## 6. Judging criteria and how to score on each

Read the actual rubric if the event publishes one; weight effort to match.
Typical criteria:

| Criterion | What judges look for | Cheapest way to score |
|---|---|---|
| Impact / problem fit | Real pain, specific user, why now | Open with one person and one number |
| Technical execution | It works live; something non-trivial is real | Show the hard part working, then one sentence on how |
| Originality | Not "X but with AI" | Name the obvious alternative and the one thing yours does that it cannot |
| Design / UX | Obvious primary action, clear result | One screen, big result, real copy, no lorem ipsum |
| Completeness | End-to-end, not slides | Live happy path, no "imagine if" |
| Presentation | Clear story under time | Problem → demo → how → ask, rehearsed |
| Sponsor/track tech | Meaningful use of their API | Put it on the demo path, say its name on screen |

Ask the critic for a scored review at ~40%, ~70%, and ~88%.

## 7. Timebox and gates

| % | Gate | If missed |
|---|---|---|
| 15 | Brief (+ validation, alternatives) + demo moment + cut list + interface contract + STACK.md draft | Lead decides alone; stop discussing |
| 25 | Walking skeleton runs end to end | Cut to a narrower path immediately |
| 50 | Demo path real (or convincingly faked) | Drop the remaining live integration; use mock |
| 60 | No new dependencies | Anything needing one is cut |
| 40 | Pitch one-liner + Q&A draft; first critic review | Lead writes the one-liner; if it is hard, the scope is unclear |
| 70 | `docs/DEMO.md` fallbacks + 3-min script in `docs/PITCH_QA.md` | QA/pitch write it now; builders keep going |
| 85 | **Feature freeze**; security/privacy pass; mock-judge drill round 1 | Revert unfinished features rather than finish them |
| 90 | Rehearsed twice, fallback recorded, drill avg ≥ 1.5 | Stop all code; rehearse |
| 95 | Submission checklist done; final commit; README verified | Nothing else changes |

Each cycle, the lead asks: "If we had to demo in 30 minutes, what would we
show?" If the answer is "nothing working", the next cycle is about that only.

## 8. Running the team

- **≤ 3 parallel actions**, disjoint files. Parallel work on one file is the
  most common way multi-agent teams lose an hour.
- **Sequence through interfaces**: agree the shape (D2), then builder and
  frontend work against it in parallel; frontend uses a fixture until the API lands.
- **QA runs every cycle** from build onwards; bugs become tasks with repros.
- **Critic at gates**, not every cycle; act on at most three findings.
- **Pitch early**: the one-liner at ~40% exposes fuzzy scope while it is still
  cheap to fix; the script by 70%; the drill in harden.
- **Prompts carry the done condition and the verify command.** Vague prompts
  produce vague work.
- **Watch the commits**: a role with no commit in two cycles is stuck or
  thrashing, whatever its reply says.

## 9. Failure modes and fixes

| Failure | Symptom | Fix |
|---|---|---|
| Scope creep | New tasks appear that are not in the brief | Move to NOT-building; one in, one out |
| Thrash | Same task, same error, 2+ cycles | Shrink, mock, reassign, or cut — never resend unchanged |
| Integration hell at 70% | Parts work alone, not together | Walking skeleton first; interface in DECISIONS; integrate daily |
| Two agents, one file | Lost edits, merge noise | One owner per area; sequence work across cycles |
| "Done" that is not | Task closed, demo fails | Done = `done when:` observed; QA reopens with BUG task |
| Live API dies on stage | Spinner forever | Timeout + mock fallback + cached demo output |
| Empty first screen | Judge sees blank state | Seed data + reset command; empty state with examples |
| Works on one machine | Fresh clone fails | Cold-start smoke check; README verified verbatim |
| Dependency rabbit hole | Hours lost to install/build errors | Stdlib first; after 2 failures, pick a simpler tool; nothing new after 60% |
| Polish before function | Beautiful page, nothing works | Skeleton first; polish only after the path is real |
| Late pitch | Slides at 95%, unrehearsed | DEMO.md by 70%; rehearse at 90% |
| Secrets leak | Key in a commit | `.env` ignored; check `git diff --cached`; rotate if leaked (human) |
| Silent drift | Brief says X, app does Y | Lead updates the brief or the app every phase; pitch matches the demo |
| Stack mumble | Team can't say why this stack | Keep `docs/STACK.md` plain-English; drill question 5 |
| Q&A stumble | Judges ask cost/privacy/competitor; silence | `docs/PITCH_QA.md` answers with evidence; mock-judge drill |
| "Who wants this?" | No user evidence | 15-minute validation in discover; label assumptions honestly |
| Missed submission | Great demo, form not filed / video link private | Submission checklist owned by lead, verified by qa, done by 95% |

## 10. Pitch structure (3 minutes)

The script, one-liner, and judge answers live in `docs/PITCH_QA.md` (owner:
`pitch`). Every sentence must point at something that runs.

| Time | Beat | Content |
|---|---|---|
| 0:00–0:20 | **Hook** | One person, one painful moment. "Meet Priya. It's 11pm before her exam…" |
| 0:20–0:45 | **Problem** | Why it matters (one number or quote), why existing options fail |
| 0:45–2:00 | **Demo** | Live happy path. Narrate what the audience should notice. The wow lands by 1:30 |
| 2:00–2:30 | **How** | One diagram; name the hard part you actually built |
| 2:30–3:00 | **Close** | What's next, the ask, team. End on the product, not a thank-you slide |

Rules:

- Demo before architecture. Problem before solution.
- Say what is mocked if asked; never claim what does not run.
- Prepare a 30-second and a 1-minute version for hallway judging.
- Have the app open, reset, and zoomed (125–150%) before you start talking.
- If the live demo fails, switch to the recording without apology and keep talking.

## 11. Judge Q&A and the mock-judge drill

Judges decide in Q&A whether the team understands its own project. Prepare
15–20 answers in `docs/PITCH_QA.md`, grouped: why/what (problem, users,
alternatives, "just use ChatGPT"), how (stack, built vs. off-the-shelf, what
is mocked, hardest part, quality/evals), will it hold up (scale, security and
privacy, cost, failure modes, feasibility), business and future (who pays,
competitors, 48 more hours, lessons).

Answer shape: **claim → evidence in the repo → honest limit**, ≤ 30 seconds.
"We haven't validated pricing yet; our assumption is X because Y" beats a
confident guess.

**Mock-judge drill** (harden; critic asks, pitch answers; fallback lead/qa):

1. 10 rapid-fire questions: 8 from the list, 2 unseen. Answers in ≤ 60 words.
2. Score 0–2 each: 0 vague/unsupported/wrong, 1 OK, 2 crisp with evidence.
3. Rewrite every 0 and 1. If the gap is in the product (no validation, no
   fallback, unclear stack), file a task for the owner — don't polish words
   over a hole.
4. Repeat until the average is ≥ 1.5 and nothing scores 0. Log each round in
   the drill table.

## 12. Submission

Read the event rules on day one and copy their requirements into
`docs/DEMO.md` § Submission checklist and BRIEF §7 (deadline with time zone).
Common items: repo link, README with screenshot and run steps, demo video
within a length limit (test the link logged-out), written description,
team/track/sponsor fields, deployed link if required. Submit by 95% — portals
are slow at the deadline. Pushing and submitting are the human's call; the lead
prepares everything and asks with `NEEDS HUMAN:` if the human must click.

## 13. Final hour checklist

- [ ] Smoke check green twice from a cold start
- [ ] Mock/offline mode verified with no key and no network
- [ ] Reset command restores the demo state
- [ ] README: run in ≤ 10 lines, verified by a fresh shell
- [ ] Screenshots + 60–90 s recording saved
- [ ] `docs/PITCH_QA.md` script timed ≤ 3:00; judge answers with evidence; drill passed
- [ ] `docs/STACK.md` matches the code and reads clearly to a non-engineer
- [ ] Submission checklist complete; confirmation saved
- [ ] No secrets in git history (`git log -p | grep -iE 'api[_-]?key|secret|token'`)
- [ ] Final commit made; nothing running that you do not need
