# Tasks — {{NAME}}

> The board. One task = one owner, one file area, one verifiable result.
> Line format (parsed by `hack task`; keep the ` · ` separator):
> `- [ ] T<n> · <title> — done when: <observable result> (@owner)`
> Marks: `[ ]` open · `[~]` in progress · `[x]` done. Title prefixes: `BLOCKED:` `BUG:` `CRIT:` `SEC:` `PITCH:`.
> `Now` holds at most 3 tasks. Only the lead edits this file by hand; others use
> `hack task add|claim|done`. The lead reassigns any task whose owner is not on the team.

## Now

- [ ] T1 · Fill docs/BRIEF.md: problem, user, demo moment, NOT-building list, judging criteria — done when: brief sections 1–8 have no blanks (@lead)
- [ ] T2 · Get the starter running and record the run command — done when: smoke check in docs/DEMO.md passes from a clean shell (@builder)
- [ ] T3 · Write the demo happy path checklist and smoke check — done when: docs/DEMO.md has numbered steps and copy-paste commands (@qa)

## Next

- [ ] T4 · Build the demo flow end to end with hard-coded data — done when: the happy path runs start to finish
- [ ] T5 · Build the demo screen with loading, empty, and error states — done when: all three states are visible on demand
- [ ] T6 · Put the real data/model behind the same interface, keep the mock — done when: live and mock both pass the smoke check
- [ ] T7 · Seed data and a reset command — done when: reset + start always shows the same demo state
- [ ] T8 · README run section — done when: a fresh clone runs with ≤ 10 lines of instructions
- [ ] T9 · Draft docs/STACK.md in plain English — done when: every piece has what/job/why and the run command works verbatim
- [ ] T10 · Research 3–5 alternatives and the validation evidence — done when: BRIEF §9 and §10 are filled with sources or ASSUMPTION labels
- [ ] T11 · Draft the one-liner, 3-minute script, and judge answers — done when: docs/PITCH_QA.md has no empty answer and weak ones are marked WEAK
- [ ] T12 · Security/privacy pass — done when: no secrets in git history, .env ignored, stored/sent data listed in docs/STACK.md
- [ ] T13 · Mock-judge drill and fixes — done when: drill average ≥ 1.5 with no 0 scores
- [ ] T14 · Submission checklist — done when: every item in docs/DEMO.md § Submission checklist is ticked and verified

## Done
