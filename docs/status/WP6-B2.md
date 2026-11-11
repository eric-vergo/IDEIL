# WP6-B2 status: shared production helpers + dead code (round 6)

Branch `wt-b2` (worktree `/Users/eric/Github/IDEIL-wt-b2`), cut from main `163c946`. Briefs: `docs/PLAN-6.md` "B2" and
`docs/review/ROUND6-REVIEW.md` (B1) §1, §3, §6, §7 with the overseer's decisions on Q2–Q9. Decisions:
`docs/decisions/WP6-B2-helpers.md` (homes, kept variants, dead code), `WP6-B2-decl-heads.md` (Q2),
`WP6-B2-fixes.md` (Q5, Q6, Q8). New checks: `LeanTests/R6B2Helpers.lean`, its own executable `ideil-b2-test`
(one `lean_exe` stanza at the end of `lakefile.lean`; B4 folds it into a suite runner and removes its root `main`).

## Outcome

Every B2 cluster of B1 §7 steps 1–9 done, one commit per cluster, the pinning tests committed before each merge.
Behaviour unchanged except the recorded Q2 / Q5 / Q6 / Q8 changes. Not done: B1 §7 step 10 (compile-once regex in
`SearchQuery`, optional, owner not asked).

## Lines (production: `Ideil/`, `IdeilGui/`, the four roots; `scripts/…/loc.py` method: comments and blank lines out)

| | files | lines | code lines |
|---|---|---|---|
| before (`163c946`) | 219 | 56,916 | 40,228 |
| after (B2 head) | 230 | 57,025 | 40,078 |

−150 code lines, +109 lines in all: the 11 new modules carry module docs and a docstring per public definition (the
style and API passes need them), 11 test aliases stay, and Q8 / Q2 add code. Far from B1's −450 estimate: the
message sweep (272 sites) shortens lines rather than removing them, and most merged copies were one-liners.

## Deprecated aliases (remove once B4 has migrated `LeanTests/`)

| Alias | Now | Used by |
|---|---|---|
| `PxMenu.bgOf s x d` | `s.theme.bgOr x d` | `F3Round5` |
| `FileTree.normPath` | `Ideil.Core.Path.normPath` | `Unit`, `Gui`, `W1Welcome`, `R6B2Helpers` |
| `FileTree.relTo root p` | `Path.relToOr p root` | `Unit`, `R6B2Helpers` |
| `FileTree.absOf cwd p` | `Path.absOf p cwd` | `Unit`, `R6B2Helpers` |
| `Git.relTo root p` | `Path.relTo? p root` | `Unit`, `R6B2Helpers` |
| `Ideil.Project.normPath` | `Path.normPathRooted` | `F12Round5`, `R6B2Helpers` |
| `Ideil.Project.isUnder` | `Path.isUnder` | `F12Round5`, `R6B2Helpers` |
| `PxTabs.cpClose`, `PxPanel.cpClose` | `PxIcons.cpClose` | `V3Chrome` |
| `PxScroll.unblend` | `PxIcons.sliderUnblend` | `V3Chrome` |
| `Ideil.Project.Serve.percentDecode` | `Ideil.Core.Url.percentDecode` | `B8Web`, `R6B2Helpers` |

Plain `abbrev`/`def` with a "Deprecated alias (round 6 B2)" docstring, not `@[deprecated]` (its warning would fail
`--wfail` on the test executables).

## Acceptance

(filled in below after the final run on the tree merged with main)
