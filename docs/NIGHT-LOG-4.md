# Night log, round 4 (resume point)

Plan: `docs/PLAN-4.md` (== `~/.claude/plans/ticklish-tumbling-galaxy.md`), design notes `docs/plan4/*.md`.
Protocol as round 3: two Opus worktree agents, acceptance on the merged tree, push after every merge, decision
files `docs/decisions/WP4-*.md`, status files `docs/status/WP4-*.md`, manual QA passes and fix passes solo.
Rokicki copy for GUI runs: `/tmp/rok4` (full `cp -a`, no symlink into ~/Documents; never the real repo).
The user's `~/.config/ideil/{config,recent}` are theirs: agents launch with `IDEIL_CONFIG=/tmp/... IDEIL_RECENT=off
IDEIL_THEME=off IDEIL_SESSION=off` and never touch that directory.

- 2026-10-27 15:55  Round 4 approved (plan written from three exploration + three design agents + a mouse-parity
  inventory; user decisions: both blueprint routes, languages + Markdown preview + image viewer, session restore per
  project, split editor, docs lookup + scratchpad, work queue + sorry tracker; round-wide mouse-parity rule). Phase 0:
  PLAN-4.md + docs/plan4 committed, heartbeat armed, /tmp/rok4 copy started. Dispatched P1 (A) and C3 (B) at 16:05; C1 waits
  for P1 (pick mouse).
