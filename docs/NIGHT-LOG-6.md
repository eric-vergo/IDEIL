# Night log, round 6 (resume point)

Plan: `docs/PLAN-6.md` (== `~/.claude/plans/federated-baking-widget.md`, made executable by P0).
Protocol (PLAN-6 "Operating rules"): Fable is the overseer only (no file edits); packages run by Opus agents
(explicit `model: "opus"`) in worktrees (`git worktree add -b wt-<pkg> ../IDEIL-wt-<pkg>`, symlinks
`vendor/lean4lean` and `tests/harness/node_modules`, never added), each may use one Sonnet subagent at a time;
agents commit in their worktree, never push or merge; acceptance on the merged tree, push after every merge;
decision files `docs/decisions/WP6-*.md`, status files `docs/status/WP6-*.md`; QA and fix passes solo; GUI-input
lock `/tmp/ideil-gui.lock`; guarded `scripts/mac-drive.sh` only; the machine is never restarted, shut down,
logged out or put to sleep. Forks: `/Users/eric/Github/{verso,subverso,verso-blueprint}` (`sbs`, push to `origin`
only).

- 2026-11-10 ~20:45  Round 6 plan approved by Eric (federated-baking-widget, round 6). Base `b902b6b`.
  P0 (setup: PLAN-6, HANDOFF pointer, this log) dispatched as Opus in `/Users/eric/Github/IDEIL-wt-p0` (`wt-p0`).
  A1 (logo variants, `scripts/mac-icon.py` only) dispatched as Opus in `/Users/eric/Github/IDEIL-wt-a1` (`wt-a1`).
- 2026-11-10 22:25  P0 done on `wt-p0`: `docs/PLAN-6.md` (per-package specs, B5 split B5a–B5j, C2 split C2a–C2f,
  order, risks), HANDOFF round-6 pointer, this log; `/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`
  present. Next: A2 (slot A) once A1's slot allows; see PLAN-6 "Order".
