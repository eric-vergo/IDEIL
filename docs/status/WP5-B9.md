# WP5-B9 status: blueprint freshness

Branch `wt-b9` (worktree `/Users/eric/Github/IDEIL-wt-b9`, from `e4a55b5`). Spec: `docs/PLAN-5.md` §B9 (+ the
overseer's brief: Eric's requirement, the fork-side fix list). Decision: `docs/decisions/WP5-B9-freshness.md`
(fingerprint definition, what is and is not detected, behaviour (a)–(g), measured timings). One Sonnet helper
(the night-log lines), reviewed.

## Milestones

| # | Milestone | Commit | State |
|---|---|---|---|
| 1 | fingerprint, records, verdict (`BlueprintCache`), freshness types, `ideil --blueprint-status` | `fc272bb` | done |
| 2 | reducer + bridge: Open checks, background rebuild, reload keeping the scroll, rebuild on save, Rebuild (force), status item and menu, page scripts (`c/ideil_gui_webeval.m`) | `855c45f` | done |
| 3 | tests: `LeanTests/B9Fresh.lean`, pty `97_blueprint_fresh`, fake lake logs its runs; redraw when a build ends on a tick | `9865ab2` | done |
| 4 | FEATURES rows, gui script `blueprint_fresh_mouse` + gui-smoke block; night log (Sonnet) | `73f0939` | done |
| 5 | docs, measurements, fork fixes, acceptance | this file | see below |

## Acceptance (tails)

(filled at the end)

## Real projects

(filled at the end)

## Fork fixes (`/Users/eric/Github/verso-blueprint`, pushed to `origin` only)

(filled at the end)

## Open notes

(filled at the end)
