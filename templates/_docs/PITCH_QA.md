# Pitch and judge Q&A — {{NAME}}

> Owner: `pitch` (fallback: `qa`, then `lead`). The narrative, the 3-minute
> script, and every answer must match what actually runs. Each answer cites
> evidence in the repo (a file, a command, a number). No evidence → the answer
> says so honestly, or the claim is cut.

## The one-liner

<!-- "<Name> helps <specific user> <do task> by <how>, so they <outcome>."
     Must be sayable in one breath. Test: could a judge repeat it afterwards? -->

## The 3-minute script

| Time | Beat | On screen | Words (≈140 words/min) |
|---|---|---|---|
| 0:00–0:20 | Hook: one person, one painful moment | Title / photo / quote | |
| 0:20–0:45 | Problem: why it matters, why now, why existing options fail | One number | |
| 0:45–2:00 | Demo: live happy path from `docs/DEMO.md`; the wow by 1:30 | The app | |
| 2:00–2:30 | How: one diagram, the hard part we built (from `docs/STACK.md`) | Diagram | |
| 2:30–3:00 | Why us, what's next, the ask | Closing line | |

Also prepare: a **30-second** version (hook + wow + one-liner) and a
**1-minute** version (hook, problem, wow, ask) for hallway judging.

## Judge questions

Scaffold for every answer: **Claim** (one sentence) → **Evidence** (file,
command, or number in this repo) → **Limit** (one honest clause, if any).
≤ 60 words, under 30 seconds spoken. Add `WEAK` to the heading of any answer
without real evidence and file a `PITCH:` task for the owner who can supply it.

<!-- Why and what -->

### Q1 · Why does this problem matter? Who has it?

- Claim: 
- Evidence: see `docs/BRIEF.md` §1–2, §9 validation
- Limit: 

### Q2 · Why this solution and not something simpler?

- Claim: 
- Evidence: see `docs/BRIEF.md` §10 alternatives
- Limit: 

### Q3 · How is this different from <obvious alternative / "just use ChatGPT">?

- Claim: 
- Evidence: see the demo-moment step in `docs/DEMO.md`
- Limit: 

### Q4 · Who did you talk to / how do you know users want it?

- Claim: 
- Evidence: see `docs/BRIEF.md` §9 (say so if these are assumptions)
- Limit: 

<!-- How it works -->

### Q5 · Why this tech stack?

- Claim: 
- Evidence: see `docs/STACK.md` → "Why we chose it"
- Limit: 

### Q6 · What did you build yourselves vs. use off the shelf?

- Claim: 
- Evidence: see `docs/STACK.md` pieces table, `git log --oneline`
- Limit: 

### Q7 · What is real and what is mocked in the demo?

- Claim: 
- Evidence: see `docs/STACK.md` → "What is real"
- Limit: 

### Q8 · What was the hardest technical part?

- Claim: 
- Evidence: see the file/function and the commit that solved it
- Limit: 

### Q9 · How do you know the output is good or correct?

- Claim: 
- Evidence: see eval command and pass rate (AI), tests, QA test log
- Limit: 

<!-- Will it hold up -->

### Q10 · What happens at 1,000 / 100,000 users?

- Claim: 
- Evidence: see `docs/STACK.md` → "With more time"
- Limit: 

### Q11 · How do you handle security and users' data?

- Claim: 
- Evidence: see `docs/STACK.md` security section, BRIEF §11, `.gitignore`
- Limit: 

### Q12 · What does it cost to run, per user or per request?

- Claim: 
- Evidence: see model, tokens per request, hosting (from `ai`/`builder`)
- Limit: 

### Q13 · What happens when the AI / API is wrong or down?

- Claim: 
- Evidence: see fallbacks table in `docs/DEMO.md`
- Limit: 

### Q14 · Is this feasible to actually ship? What is the biggest risk?

- Claim: 
- Evidence: see what already runs today; latest `docs/REVIEW.md`
- Limit: 

<!-- Business and future -->

### Q15 · What is the business model / who pays?

- Claim: 
- Evidence: see the user and the cost of today's alternative (BRIEF §2, §10)
- Limit: 

### Q16 · Who are the competitors and why would you win?

- Claim: 
- Evidence: see `docs/BRIEF.md` §10
- Limit: 

### Q17 · What would you do with 48 more hours?

- Claim: 
- Evidence: see top 3 from the NOT-building list, ranked
- Limit: 

### Q18 · What did you learn / what would you do differently?

- Claim: 
- Evidence: see a decision in `docs/DECISIONS.md`
- Limit: 

<!-- Event-specific -->

### Q19 · How did you use <sponsor/track technology>? (delete if none)

- Claim: 
- Evidence: see where it sits on the demo path
- Limit: 

### Q20 · <the question a sceptic would ask about this exact idea>

- Claim: 
- Evidence: 
- Limit: 

## Mock-judge drill log

Run by `critic` (asks, scores) and `pitch` (answers, fixes). See the playbook.
Score each answer 0–2: 0 = wrong/vague/unsupported, 1 = OK, 2 = crisp + evidence.

| Round (UTC) | Questions asked | Score | Weakest answers | Fix applied |
|---|---|---|---|---|
| | | /  | | |
