# Demo — {{NAME}}

> Owned by `qa`. The smoke check exists from the first hour; the happy path and
> fallbacks by 70% of the timebox. The pitch script and judge answers live in
> `docs/PITCH_QA.md` (owner: `pitch`). The demo is the product.

## Smoke check

Proves the demo path works from a cold start, in under a minute. Every agent
runs it before claiming done. Prefer a script: `scripts/smoke.sh` (exit 0 =
pass). Until it exists, keep the commands here.

```bash
# 1. start (pick the line for your starter, delete the rest)
PORT=3000 node server.mjs & APP_PID=$!         # web
# PORT=8000 ./run.sh & APP_PID=$!              # api / ai
# ./run.sh --help                              # cli (no server)
sleep 1

# 2. prove the demo path (replace with the real demo request)
curl -fsS localhost:3000/api/health
# curl -fsS -X POST localhost:8000/api/chat -H 'content-type: application/json' -d '{"message":"demo input"}'

# 3. stop what you started
kill $APP_PID
```

Expected: <!-- the exact output or fields that mean "pass" -->

## Demo happy path

<!-- Numbered steps. Each step: action → what the audience sees. -->

1. Reset to the demo state: `scripts/reset.sh` <!-- or the seed command -->
2. Open `http://localhost:PORT`
3. <!-- action --> → <!-- visible result -->
4. <!-- the demo moment from docs/BRIEF.md --> → <!-- the "wow" -->

## Risky steps and fallbacks

| Step | What could go wrong | Fallback (prepared?) |
|---|---|---|
| Live model/API call | slow, rate-limited, offline | mock or cached response |
| Network/Wi-Fi | venue Wi-Fi dies | everything runs on localhost |
| Empty state | fresh start shows nothing | seed data via reset script |
| <!-- step --> | | |

- [ ] Screenshots of every step in `docs/screenshots/`
- [ ] 60–90 s screen recording saved locally
- [ ] Reset/seed script so the demo never starts empty
- [ ] Works with no API key and no network

## Submission checklist

Read the event's actual rules first; add their items here. Owner: `qa`
verifies, `lead` submits (or tells the human exactly what to submit).

- [ ] Submission deadline and portal noted in `docs/BRIEF.md` §7 (time zone!)
- [ ] Repo is clean: no secrets, no `.env`, no huge files; licence if required
- [ ] `README.md`: one-liner, screenshot, run in ≤ 10 lines, stack link (`docs/STACK.md`)
- [ ] Demo video recorded, within the length limit, uploaded, link tested logged-out
- [ ] Project description written (problem, solution, how it's built, what's next)
- [ ] Team members, track/prizes, and sponsor tech listed as the form asks
- [ ] Live/deployed link works from another network (if required)
- [ ] Slides/pitch exported (PDF) if required
- [ ] Final commit pushed (human approves any push) and the submitted link matches it
- [ ] Submitted before the deadline, with a confirmation screenshot

## Test log

<!-- qa appends one line per run, newest last:
     <UTC time> · smoke pass|fail · happy path k/n · notes -->
