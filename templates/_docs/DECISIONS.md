# Decisions — {{NAME}}

> Append-only. Record anything expensive to reverse or that another agent must
> build against: stack, interfaces/API shapes, data format, scope cuts, mocks.
> Newest last. Anyone may append; only the lead edits or supersedes old entries
> (mark the old one `superseded by D<n>`, never delete it).
> Before arguing with a decision, read it. Reopen one only with new evidence.

## Format

```
### D<n> · <short title>
- Date / by: <UTC time> · <role>
- Status: proposed | accepted | superseded by D<m>
- Context: <why a choice was needed, one or two lines>
- Decision: <what we do; for interfaces, the exact shape>
- Consequences: <what this rules out; who must adapt>
- Revisit if: <the signal that would change it>
```

## Log

### D1 · Use the hackstack starter

- Date / by: {{DATE}} · hackstack
- Status: accepted
- Context: Timebox is short; the demo matters more than infrastructure.
- Decision: Start from the `{{TYPE}}` template and keep dependencies near zero.
- Consequences: Less framework magic; swap only if the demo requires it.
  The plain-English what/why of every piece lives in `docs/STACK.md`.
- Revisit if: the demo moment needs a capability the starter cannot provide.

### D2 · Demo-path interface (fill in during discover)

- Date / by: {{DATE}} · lead
- Status: proposed
- Context: builder, frontend, and ai work in parallel and need one contract.
- Decision: <!-- e.g. POST /api/plan {"goal": str} → {"items": [{"title": str, "why": str}], "mode": "live"|"mock"};
  or CLI: `./run.sh plan "<goal>"` prints JSON lines. Errors: {"error": str} with 4xx/5xx. -->
- Consequences: Mocks and fixtures use exactly this shape; changes need a new entry.
- Revisit if: the demo moment changes.
