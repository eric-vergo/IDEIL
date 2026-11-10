# WP5-T1: how the feature matrix is enumerated and checked

## Decision

- **Registry from the code, not from a document.** `lake exe ideil-features` (`LeanTests/FeatureDump.lean`,
  a non-default `lean_exe` in `lakefile.lean`) prints one tab-separated line per registered feature,
  read from the tables that dispatch them: `Command.all` (key, title, `guiOnly` / `hidden`), the macOS
  menu bar `IdeilGui.Menu.flatWithMenu` (native `IDEIL` / `Window` items + the shared `MenuTree`) and
  the terminal-only rows of `MenuTree.menus` (`tuiOnly`), `KeyMap.table ++ KeyMap.chords` (label,
  command, scope, GUI-only), and the keys `UIConfig.toLines` writes. `IDEIL_*` variables are not a
  table in the code, so the checker greps the string literals `"IDEIL_…"` in `Ideil/`, `IdeilGui/`,
  `c/`, `Main.lean`, `EngineMain.lean`. A dump executable (rather than parsing Lean source with
  regexes) means a constructor added to `Command` and to `all`, a menu row or a binding is seen
  exactly as the app sees it.
- **The checker** (`scripts/feature-coverage.py`, wrapped by `scripts/feature-coverage.sh`, stage
  `feature-coverage` of `scripts/qa.sh`) fails when a registered feature has no row, when a row of an
  enumerated section names a feature that is gone (B7's deletions must delete rows), when a menu row's
  command differs from the menu's, and when a cited test does not exist. Mouse targets and the
  `Pending` section are not enumerable from the code; their refs are still validated.
- **What "a test exists" means per layer.** unit / stub: a string literal starting with the cited
  prefix in the cited `LeanTests/<File>.lean`, and the file belongs to that layer (unit = the files
  `ideil-test` / `ideil-engine-test` run: `Unit`, `Engine`, `Kernel`, `Rt`, `Interp`; stub = the
  ones `ideil-gui-test` runs); `engine: <text>` must occur in `tests/engine/run.sh`. pty: the
  scenario file, or `def test_x` in the cited Python file. gui script: `tests/gui/<name>.txt|.sh` or
  `scripts/<name>.sh`. real QA: free text (paths checked). A prefix (not the full name) is cited
  because many check names are interpolated.
- **Columns** as in PLAN-5 §T1: `unit | stub | pty | gui script | real QA`; a row is *covered* when
  one of the first four has a ref. Cells say `none`, `n.a. (why)` or `pending (who)` otherwise.
- **Menu rows** are covered by a registry-wide wiring check added by T1
  (`T1Coverage`: every menu id round-trips to its command for a mouse choice and for a
  key-equivalent choice; every `≡` row runs its entry's command); whether the command's behaviour
  is tested is the command row's business. Likewise every single-key binding is covered at unit
  level by `Unit: lookup round trip` and every chord by `T1Coverage`'s chord check; the pty / gui
  columns say whether the key is typed end to end.
- **Bootstrap.** `--suggest` prints heuristic rows (a check counts for a command when the 40 lines
  before it name the command in a command context or its title is in the check name; a scenario
  counts for a key when it types the key's harness name; a gui script for a menu item when it has
  that `menu` step). The rows in `docs/FEATURES.md` were produced from it and then reviewed by hand
  (a Sonnet pass reading every cited check, reviewed by the T1 agent): the heuristic over-matches,
  so it is not the gate.
- **Expected failures.** The Lean check layers have no xfail; a check named `T1 XFAIL (<bug>) …`
  asserts the current wrong behaviour and so flips (fails) when the bug is fixed, which forces the
  fixer to turn it into a normal check. Used for T5-01.

## Not done here (T1 part 2)

Golden images (`tests/gui/golden/`), web-view / viewer / freshness rows, the tab-strip and chrome
rows (marked `pending (B8/B9/V3)`), and re-pointing the mouse rows whose cells V3 moves.
