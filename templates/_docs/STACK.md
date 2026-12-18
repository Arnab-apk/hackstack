# Stack — {{NAME}}

> What we use, what each piece does, and why — in plain English. Anyone (a
> judge, a teammate, the human) should understand this page in two minutes.
> Owners: `lead` keeps it accurate; `builder` updates it in the same commit as
> any stack change. Every technical term gets a one-line explanation the first
> time it appears. If it is not in the app, it is not on this page.

## In one sentence

<!-- e.g. "A small Python web server serves one page; when you click Generate,
     it asks an AI model for a study plan and shows it as cards. Without an API
     key it uses saved example answers so the demo always works." -->

## The pieces

| Piece | What it is (plain English) | Its job in this project | Why we chose it |
|---|---|---|---|
| Starter: `{{TYPE}}` | hackstack's zero-dependency template | Gives us a running app in minute one | Fastest path to a working demo |
| <!-- e.g. Python http.server --> | <!-- the web server built into Python --> | <!-- serves the page and the /api routes --> | <!-- nothing to install --> |
| <!-- e.g. Vanilla JS --> | <!-- plain browser JavaScript, no framework --> | <!-- the demo screen --> | <!-- no build step --> |
| <!-- e.g. LLM API --> | <!-- an AI model called over the internet --> | <!-- generates the result --> | <!-- quality; mock fallback offline --> |
| <!-- data store --> | | | |

## How the pieces connect

```
<!-- one line per hop, e.g.
browser (index.html) → POST /api/plan → app.py → llm.py → model API
                                                  ↘ mock data (no key / offline)
-->
```

## What is real, what is mocked

| Part | Real or mocked in the demo | How to switch |
|---|---|---|
| <!-- model output --> | <!-- live if LLM_API_KEY is set, else cached --> | <!-- set/unset the key in .env --> |

## Scripts (`scripts/`)

Small shell scripts so anyone can run the project without reading code.
Each starts with a one-line comment saying what it does.

| Script | What it does | Owner |
|---|---|---|
| `scripts/dev.sh` | Start the app locally (same as the README run command) | builder |
| `scripts/smoke.sh` | Start, prove the demo path works, stop; exit 0 = pass | qa (builder may seed it) |
| `scripts/reset.sh` | Put the app back into the demo starting state (seed data) | builder |

Not every project needs all three; the smoke check is mandatory.

## Run it

```bash
# copy-paste, from a fresh clone
<!-- e.g. cp .env.example .env   # optional: add an API key for live mode -->
<!-- ./scripts/dev.sh            # then open http://localhost:8000 -->
```

## Deploy / share (if required)

<!-- How a judge could try it: a URL, a recorded video, or "runs locally only".
     Any hosting service used, with one line on why. -->

## Alternatives we rejected

| Instead of | We considered | Why not (for this hackathon) |
|---|---|---|
| <!-- vanilla JS --> | <!-- React --> | <!-- build tooling costs time; one screen does not need it --> |

## With more time we would change

- <!-- e.g. move from a JSON file to a real database once there are many users -->
- <!-- e.g. add login; today everything is single-user and local -->

## Security and privacy basics

- Secrets: <!-- where keys live (.env, git-ignored) -->
- User data: <!-- what is stored, where, for how long; "nothing stored" is a fine answer -->
- Third parties: <!-- what is sent to external APIs -->
