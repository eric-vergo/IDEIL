# Agent model in round 4 on the new machine: Fable 5.1 instead of Opus

2026-11-09. `docs/PLAN-4.md` says "two Opus agent slots". On the resumed night (from B1/B4 at 23:00 on
2026-11-08 through F-3) the orchestrator dispatched every package agent with no model override, so each
inherited the orchestrator session's model, which the user had switched to **Claude Fable 5.1** with
`/model` at the start of the session (`~/.claude/settings.json`: `"model": "claude-fable-5-1[1m]"`, no
separate subagent default). Affected: B1, B4, B2, B6, M1, M2, B5, M3, QA-2, F-2, QA-3, F-3.

The user asked at 10:15 whether the agents were Opus. They were not; the orchestrator should have passed
`model: opus` explicitly. Every one of those packages passed the full acceptance gate on the merged
tree (`scripts/qa.sh`, engine, gui-smoke, gui-regress, bundle), so nothing is redone; the deviation is
recorded here and in `docs/NIGHT-REPORT-4.md`. From Q on, every dispatch passes `model: opus`.
