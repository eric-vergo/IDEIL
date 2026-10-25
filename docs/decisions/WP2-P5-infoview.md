# WP2-P5: infoview

Status: accepted (P5)

## What exists

- `Ideil/UI/Infoview.lean`: UI mirrors `UIHyp` / `UIGoal` / `UIGoals` (no `Lean.*`), and
  `Infoview.InfoviewState` with `render`, `rowToggles`, `update`, `toggle`, `apply`,
  `togglePin`, `maxScroll`, `scrollBy`, `withDiags`. `render` and `rowToggles` come from one
  builder (`Infoview.build`), so their row indexes always agree.
- `Ideil/UI/RunInfoview.lean`: `pinInfoview` (Ctrl-K Ctrl-P), `toggleInfoview` (F9: RunCore's
  toggle, plus it ends auto-show for the document and gives the focus back when the focused pane
  is hidden), and Ctrl-Shift-Left/Right while the infoview has the focus.
- `EngineBridge`: the goals task asks `goalsStructuredAt (pinned.getD cursor) width` and falls
  back to `goalsAt` when that answers `none`. It delivers `EngineUpdate.goals : Option (UIGoals ×
  Pos)`, which is applied to the active document only (`EngineUpdate.path`). It sets
  `EngineUpdate.infoStale := some true` when the engine goes busy.
- `View.drawInfoview` draws `Infoview.render` at the pane width: the title row stays on top
  and the body rows start at the scroll position.

## Decisions

1. **Per-document state.** `InfoviewState` is in `EditorDoc.info`, a `-- P5` block. Pins,
   collapsed goals, scroll and `autoShown` belong to a document, and `goalsText` was already per
   document. `focused` is not stored: `State.infoState` derives it from `s.focus`. That function
   also recomputes `messagesAt` and `allMessages` from `State.diagnostics` for the cursor line
   (the pinned line when pinned), so diagnostics that arrive without new goals still show.
2. **`Diag` and `wrapLine` moved into `Infoview.lean`.** The infoview needs both, and `State`
   imports the infoview. `wrapLine` is now `wrapItems` (a generic version of the same algorithm)
   applied to characters, and the infoview wraps styled characters with exactly the same breaks.
   `wrapLine`'s behaviour is unchanged: the old unit test still passes.
3. **`goalsText` kept.** Applying goals also sets `EditorDoc.goalsText := UIGoals.toLines`, a
   plain-text projection, and the no-engine path still sends it. Nothing draws it any more.
   `State.infoRows` was removed. `infoMaxScroll` now counts infoview rows.
   `State.infoScroll` is left in place but unused (the scroll is `EditorDoc.info.scroll`). It
   sits next to P6's `sidebar` field, so removing it would conflict with P6.
4. **Selection model.** Up/Down/PgUp/PgDn/Home/End move a selected row, shown reversed while
   focused, and the body scrolls to keep it visible. Enter toggles the section or goal on that
   row. The mouse wheel scrolls without moving the selection. `update` takes `width` as well as
   `height` (a deviation from the editor.md signature): `rowToggles` needs it.
5. **Pseudo-goals.** For the external engine, each plain goal string from `goalsAt` becomes one
   pseudo-goal (`hyps := #[]`, `goalPrefix := ""`). The spec has one pseudo-goal for all of them;
   one per string gives the right goal count. A pseudo-goal's lines are shown as they are, and
   its `⊢` lines are styled as targets. A lone pseudo-goal has no `goal 1` header.
   `goalsAt = none` shows `No goals at cursor`, and a read-only tab shows `(read-only file; no
   engine)`. Both go through `UIGoals.note?`.
6. **Auto-show.** To notice the first goals of a document, the bridge must ask for goals even
   while the pane is hidden. It does so only until `autoShown` is set for that document. The
   flag is set by the auto-show itself, by goals arriving while the pane is visible, and by any
   F9. Turn auto-show off with `IDEIL_INFOVIEW_AUTO=off`. `tests/pty/harness_py.py` sets that
   by default, because most pty tests assume the layout without the pane. Scenario 35 turns it
   back on.
7. **Width keys.** P1's `sidebarNarrower` / `sidebarWider` are not focus-aware, so
   `RunInfoview` (ahead of RunCore) handles them when the infoview has the focus. Left makes the
   pane narrower and Right makes it wider, 2 columns a step, clamped to `[minInfoWidth, what
   fits]`.
8. **Styles are local constants** (`Infoview.targetStyle`, bold cyan; inserted green, removed
   bright red; message heads `messageFg`). This keeps `Theme.lean` unchanged while P6 works in
   parallel, at the cost that a GUI theme cannot restyle them yet (P8 can move them into
   `Theme`). Nothing in the pane uses plain `red`, because the pty tests read a red foreground
   as an editor diagnostic.
9. **Goal request key** is `(position, op epoch, width)` with width `infoWidth - 6` (at least
   20). Lean lays hypotheses out at about the pane's text width, and `wrapLine` handles the rest.
10. **Sections.** Tactic state for tactic goals, or Expected type instead of it for term
    goals. Messages appears only when diagnostics cover the line, and All messages only when the
    file has any (collapsed by default: `L12:C5 error: first line`). Goal marks (`+` / `-`) go
    on the `⊢` row, hypothesis marks on the hypothesis row.

## Not done

- Pins are not shifted by edits: a pinned position keeps its line and column while text above
  it changes.
- Clicking a row in the infoview focuses the pane but does not select or toggle the row.
- Hover inside goals is out of scope (editor.md).
