# WP4-P1: quick pick mouse + mouse-script infrastructure

## What

- `Ideil/UI/QuickPick.lean`: `PickGeo {box inputRow firstItem nRows inner x0}` and
  `PickGeo.closeCol` (`box.x + box.w - 3`); `QuickPickState.geometry q cols rows anchor?`
  (centred: input `y+2`, items from `y+3`, `h-4` rows; anchored: input on the bar row, items after
  the QA6-504 title rows); `rowAt q g col row : Option (Nat × Bool)` (filtered index, on the `×`
  cell); `scrollBy q d rows` (scroll clamped to `[0, n - rows]`, `sel` pulled into the window);
  `PickItem.closeAction : Option PickAction := none`, drawn as `×` at `closeCol` (dim, bold on the
  selected row; the detail ends 2 cells earlier). `drawCursor`/`drawAnchored` take every row from
  `geometry` and share `drawItem`; behaviour unchanged (all 409 existing GUI stub checks, the
  palette tests and the QA6-504 title-row checks pass unchanged).
- `Layout.barAnchor?` (the body of `View.barAnchor`, which is now an alias for it).
- `Ideil/UI/RunPick.lean` (imported by `RunBounds`, so no new import in `Update`/`Run`):
  `State.pickGeo?`, `pickClosed`, `quickPickMouse`, `quickPickOutside`, `pickPointer?`.
  Hook in `Update.updateCore`'s mouse branch right after `menuMouse`:
  left press on a row → `{ q with sel := k }` + `quickPickAccept`; on `×` → the item's
  `closeAction` runs through `quickPickAccept` and the pick is put back when the action left no
  overlay; input/title rows, middle presses, drags, releases, motion inside → swallowed; wheel inside
  → `scrollBy ±wheelLines` (wheel outside is swallowed too); right press inside → Esc's state then
  a context menu: on the anchored input row (the bar box) the bar menu, in the command palette
  `ContextMenu.forPalette` (`Close`), elsewhere swallowed (Color Theme, input prompts, files…);
  press outside → `none`, then `quickPickOutside` puts Esc's exact state
  (`restorePreview`, `overlay := none`, `compareFrom? := none`) and the press goes on to the usual
  handlers (text cursor, tree, bar, …).
- `State.openMenuWith items col row from` (`RunMenu.lean`), `ContextMenu.forBar`
  (`Command Palette… / Go to File… / Go to Symbol… / Go to Line…`, `MenuAction.command`),
  `ContextMenu.forPalette`, `MenuAction.dismiss` (new last constructor, runs nothing).
- `IdeilGui/Loop.shapeAt`: hand over item rows (and `×`), default elsewhere in the box.
- Script step `menu <Menu> <Item>` (`Script.menuEvent`, `IdeilGui.Menu.menus` titles →
  `Event.app (.command c)`; unknown menu/item and native items are parse errors).
- `scripts/gui-smoke.sh`: `*_mouse.txt` lint, then `tests/gui/quickpick_mouse.txt`
  (`IDEIL_CHROME=on`). `scripts/gui-drive.sh`: `GUI_DRIVE_NOFILE`, `GUI_DRIVE_WORK`, directory
  arguments passed through, env line `IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off`.
  `tests/pty/harness_py.py`: `<C-Backslash>` (`\x1c`), `open - WxH`. Documented in `docs/QA-GUI.md`.

## Deviations

1. **Signatures take the Update-side functions.** `quickPickAccept` and `restorePreview` are in
   `Update.lean` (they run `Command.run`), which imports everything else, so the hook passes them:
   `s.quickPickMouse quickPickAccept restorePreview m` and `s.quickPickOutside restorePreview m`
   (same pattern as `menuMouse Command.run`). The contract's `quickPickMouse (m) : Option …` shape
   is kept (outside press → `none`); the "close and continue" is the second hook line
   `let s := s.quickPickOutside restorePreview m`. So the Update hook is one `match` plus one `let`.
2. **The bar box right press lives in `openContextMenu`**, not in a `commandBarMouse` `.right`
   arm: `updateCore` opens the region's context menu on every right press (with no overlay) before
   `commandBarMouse` runs, so such an arm would never be reached. `openContextMenu` gained a
   `.commandBar` arm (centre box only) that calls `openMenuWith (ContextMenu.forBar …)`. With a pick
   open in the bar, `quickPickMouse` handles the right press on the input row the same way.
3. **`openMenuWith` = the existing `showMenu`** (the placement part was already factored out by
   U2); `openMenuWith` is the named entry point; `openContextMenu` keeps calling `showMenu`.
4. The palette menu's `Close` needed an action: `MenuAction.dismiss` (no-op; the pick is already
   closed when the menu opens, since there is one overlay slot).
5. Right press in non-palette picks is swallowed (W3 design), not a menu.
6. The GUI script uses `mouse wheel 70 6 18` (18 wheel events, scroll 54) rather than "wheel 3":
   `Preferences: Color Theme…` is item 62 of 85 in the GUI palette, so three steps (9 rows) do not
   reach it. It ends with an extra `menu View Command Palette…` step (exercises the new step on the
   real app) and a press outside.
7. `tests/harness/keys.mjs` was not given `<C-Backslash>` (the node harness is not used by the
   scenarios; minimal edits).

## For W3 / W1

- `PickItem.closeAction := some a` is all a row needs for a `×`: drawing, `rowAt` (`(k, true)`),
  the press and the hand pointer are in place. The press runs `a` via `quickPickAccept` with the
  item's action replaced by `a` (so a `PickAction.command c` works today; a new `PickAction`
  constructor such as `.forgetMru key` needs its arm in `quickPickAccept`). If the action leaves
  `overlay = none`, the **old** `q` is put back with `sel` clamped — a handler that rebuilds the
  items (forget MRU, forget recent) should set the overlay itself (then it is kept as returned).
- `ContextMenu.forPalette` is the palette's right-press menu (W3 adds `Clear recently used`,
  `Forget "<title>"`; the row under the press is `q.rowAt g col row` in `quickPickMouse`'s
  `.right` branch, available for the per-row entry). Handlers that should reopen the palette do
  so themselves (`openQuickPick .commands`).
- W1's path prompt: "a press on a directory row descends" needs a hook before the generic
  `accept` in the `some (k, false)` arm (e.g. a `PickAction.descend p` handled in
  `quickPickAccept` that reopens the prompt).

## Open issues

- A wheel outside the box while a pick is open is swallowed (the old net did the same); VS Code
  scrolls the editor under it.
- With the box too small to draw (`geometry = none`) presses fall through to the old net (ignored).
- `open - WxH` in the pty harness launches `ideil` with no argument (verified), but today's TUI
  prints its usage and exits without a file, so `open -` times out waiting for the status bar
  until W1 makes the no-argument launch open the Welcome tab.
