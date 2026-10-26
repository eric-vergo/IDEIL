# WP3-U11: infoview mouse interactions

## Decision

- **Rows know their jump target.** `Infoview.Line` gained `target : Option Pos` (the diagnostic's
  start), set on every line of a `Messages` entry (`messageLines`) and on each `All messages`
  row. `build` returns rows, toggles and targets; `rowTargets` is `rowToggles`' sibling, with the
  same `render` row indexing (a wrapped line carries its target on every screen row; its toggle
  only on the first). The title row has neither, so U8 can add `⌖ ‖` and `pin | pause | restart`
  there by extending `Toggle` / `rowToggles` without touching this.
- **Pure core in `Infoview`**: `rowAt` (body screen row → `render` index, the same arithmetic as
  `View.drawInfoview`), `press` (select the row, toggle it as Enter does, return the target),
  `clampRows` (`sel` / `scroll` back inside the rows without scrolling to `sel`), and `update`
  handles `.left` / `.right` (collapse / expand the selected row's toggle; no-op when it already
  is, or on a row without one).
- **State side in `RunInfoview`**: `rowUnder`, `clickable` (for the GUI pointer), `press` (left
  press in the pane: focus, then the pure `press`; a target → `jumpTo`), `key` (Enter on a
  message row jumps; Left/Right), `jumpTo` (`pushNav` + `setCursorAt` + `centerJump`, focus to
  the editor, `ensureVisible`: the Problems-row path, so Go Back returns; the pane stays shown).
  `jumpTo` works on the active document directly instead of `jumpToLoc` (whose path lookup
  would pick the first of several untitled tabs).
- **Hooks in `Update.lean`, not the `Reduce` `.press` arm (deviation from the PLAN-3 row).**
  `RunInfoview` imports `RunCore`, which imports `Reduce`; `Reduce` cannot call it. The hooks sit
  where P6's tree hooks are: `updateCore` asks `RunInfoview.press` after `treeMouse` (before
  `mouseEvent`), `baseKey` asks `RunInfoview.key` after `treeKey` (before `paneKey`). The
  `Reduce` arm `| some .infoview => focus` is unchanged and is now only reached when
  `RunInfoview.press` declines (a popup open at the press: the press closes it and focuses the
  pane, as before); `Reduce.lean` is untouched.
- **Clamping**: `State.applyInfoUpdate` runs `clampRows` after every goals update, so
  "No goals" or fewer goals pull `sel` / `scroll` back at once (before: on the next key). A
  collapse via Enter/Left/press clamps too (`clampSel` / `clampRows`).
- **Collapsed set**: unchanged rule of `Infoview.apply` (goal toggles survive the same goal count,
  are dropped otherwise; section toggles always survive), now tested.
- **GUI pointer**: `IdeilGui.shapeAt` returns `pointingHand` over `RunInfoview.clickable` rows
  (toggle or target) and `default` (arrow) elsewhere in the pane: a one-line arm in
  `IdeilGui/Loop.lean` (U3 also edits that file; the merge is a one-hunk conflict at most).
- **Focus after a jump**: the editor (as F8, Problems, panel Enter); the pane keeps its state, so
  F6 returns to it with `sel` where it was.

## Tests

- `LeanTests/Unit.lean` `InfoviewMouseTests` (17 checks): press toggles / re-expands Tactic
  state, `case left`; hypothesis and title rows only select / focus; All messages press expands,
  a row press jumps (cursor, nav push, Go Back), Messages row jumps, Enter jumps; Left/Right;
  collapsed goal survives same count / resets on a new count (pure and through
  `applyEngineUpdate`); wheel keeps `sel`; collapse clamps `scroll`; "No goals" clamps.
- `LeanTests/GuiFeatures.lean`: `cursor-shape pointing-hand` over the Tactic state row,
  `cursor-shape default` over a hypothesis row.
- `tests/scenarios/60_infoview_mouse.txt`: SGR presses in the TUI (100x30, embedded, ok.lean).
- `tests/gui/infoview_click.txt` + `scripts/gui-regress.sh`: the real raylib app; a pixel check
  (`png_probe.py ink`, new mode) that the goal rows' cells go blank after the click.
