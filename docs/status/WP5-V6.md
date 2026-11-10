# WP5-V6 status: the remaining cell surfaces on the pixel layer (VS Code 1.145.2, Dark 2026)

Branch `wt-v6` (worktree `/Users/eric/Github/IDEIL-wt-v6`, cut from main `f8e67fd`). Rows:
`docs/qa/round6/VISUAL.md` (VIS-060…); before / after images `docs/qa/round6/v6/` (before left, after
right). Decisions: `docs/decisions/WP5-V6-*.md`. Stub checks: `LeanTests/V6Pages.lean`. GUI scripts:
`tests/gui/v6_*.txt` (run by `scripts/gui-smoke.sh`, V6 section, with probes). Not merged, not pushed.
Resume: read the items below, continue at the first one not `done`.

## Surfaces

| # | Surface | State | VISUAL | Where |
|---|---|---|---|---|
| 1 | Infoview body | done: section heads in the UI font 13 with chevron twisties and the goal count in `lean4.infoView.goalCount`, goal heads with twisties, the Lean 4 extension's colours in the cells (names `#FFCC00`, turnstile `#569CD6` bold, case labels `#A1DF90`, goal text `editor.foreground`; the V2 slots `infoview.hyp / turnstile / case` now generated from the extension's `contributes.colors`), message heads with severity codicons, Restart File as a primary button; targets `infoview.section:<name>`, `infoview.goal:<n>`, `infoview.restart` | VIS-060 | `Ideil/UI/PxInfoBody.lean`, `Infoview.LineRole`, `InfoviewState.gui` |
| 3 | No breadcrumbs on the theme editor | done (with the Welcome tab, V5) | VIS-061 | `State.layout` |

## Timings

(filled at the end)

## Acceptance

(filled at the end)
