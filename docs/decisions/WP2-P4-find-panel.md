# WP2-P4: find bar, bottom panel tabs, diagnostics navigation, navigation stack

What was built against docs/PLAN-2.md and docs/plan2/editor.md section 3 (find bar,
diagnostics navigation, bottom panel generalisation, navigation stack), and where it differs.

## Files

- `Ideil/UI/Find.lean`: `FindState`, `Find.search` (literal, single-line, smart case,
  non-overlapping per line, codepoint columns, cap 10 000 → `10000+`), `Find.visible`
  (binary search on the line), `Find.replaceAll`, field editing, `FindState.draw`.
- `Ideil/UI/Panel.lean`: `PanelTab`, `PanelState` (per-tab selection and scroll),
  `Problem`, `RefEntry`, `PanelState.setReferences`, `Panel.draw` (wraps `BuildPanel.draw`,
  which stays).
- `Ideil/UI/Nav.lean`: `NavLoc {path pos}`, `NavStack {back fwd}` (cap 100).
- `Ideil/UI/RunPanel.lean`: the reducer side of the three (it needs `State`), and
  `RunPanel.handle`, listed before `RunCore.handle` in `Command.handlers`.
- Hooks: `State.lean` P4 block (`find? findLast panel nav diagLast`, `State.problems`,
  the bodies of `findMatches?`/`findCurrent?`), `Layout.compute … (findRows := 0)` and
  `Layout.find`/`Region.findBar`, `View.drawPanel` → `Panel.draw`, `View.drawFind`, the
  find-bar dispatch in `Update.dispatchKey`, `findRefresh` after every key and mouse event,
  `panelKey` in `Update.baseKey`, `p4Mouse`/`findBlur` in `Update.updateCore`, a nav push in
  `quickPickAccept`'s jump case.

## Deviations and choices

1. **Types split from the reducer.** `State` holds `FindState`, `PanelState` and `NavStack`,
   so `Find.lean`/`Panel.lean`/`Nav.lean` cannot import `State`; the key handling lives in
   `RunPanel.lean`. `State.problems` is in `State.lean`'s P4 block because `Diag` is defined
   there and `View` needs the rows.
2. **The find bar is a `State.find?` field, not an `Overlay` constructor.** It stays open
   while the user edits (a click in the text sets `focused := false`; matches follow edits,
   undo and tab switches through `findRefresh`; Ctrl-F or a click on the bar focuses it
   again). While focused it takes the text-editing keys; Ctrl-* / F-keys / Alt-chars fall
   through to the normal dispatch (Ctrl-S, F8, F10 work with the bar open). Esc closes the
   focused bar; with an unfocused bar Esc in the editor closes it before the selection/panel
   (the Esc stack of PLAN-2).
3. **Find keys.** Typing previews: the cursor goes to the start of the first match at or after
   where the bar opened (no selection; layer 7 shows it). Enter / Down / F3 next, Up / Shift-F3
   previous, wrapping; Tab switches between the find and replace fields. Ctrl-F: closed →
   open (with a one-line selection or the last query); open → show the replace row and focus
   the replace field; again → switch fields. Ctrl-H (GUI) opens on the replace field. F3 with
   the bar closed reopens it on the last query. The count (`3/12`, `No results`) is shown in
   the bar and on the message line.
4. **Layout.** The bar takes 1 (2 with replace) full-width rows directly above the message
   line; the panel moves up. It is dropped below `2 + panel + bar + tab bar + 2` rows, and the
   panel is dropped (only while the bar is open) when the editor would keep fewer than 3 rows.
   **Message wrap (QA1-09):** while the bar is open the message keeps to its own row (no
   upward wrap), so it never covers the bar; without the bar the rule is unchanged.
5. **Replace.** Replacing one match places the cursor right after the inserted text and
   recomputes from there (so replacing `a` with `aa` advances). Replace all is one `State.edit`
   over all affected lines: one undo snapshot (`EditKind.other` never groups). Smart case uses
   `Char.toLower`, which is ASCII-only in core Lean (non-ASCII letters match exactly).
6. **Panel.** `BuildPanel.visible` remains the panel's visibility and its height rule is
   unchanged; `PanelState.tab` picks the body. Header: ` [Build: exit 1 in 0.9 s, 1 error]
   Problems (1)  References  (F8 next, Esc hides)`: the Build tab shows its run summary
   inside its brackets so `Build: exit N in` stays on screen (tests and
   `scripts/mathlib-check.sh` grep for it). F7 switches to the Build tab; F10 shows Problems,
   or hides the panel when Problems is showing. Focused panel: Left/Right switch tabs (all
   tabs), Up/Down/PgUp/PgDn/Home/End/Enter in the list tabs (the Build tab keeps WP-B's
   scrolling keys). Mouse: a press on a tab label switches tabs (and still starts the header
   resize drag); a press on a list row selects it, a double click jumps; the wheel moves the
   list selection. Problems rows read `severity file:line:col message` with Lean's 1-based
   line, 0-based column (as Lake prints them). Problems jumps and References jumps push the
   navigation stack; a problem in a file that is not open emits `Cmd.openFile path false
   (some pos)`.
7. **Diagnostics navigation.** `nextDiag`/`prevDiag` sort the active document's diagnostics by
   start (stable), step from the cursor (strictly after / before), wrap, and remember the last
   index so diagnostics with the same start are visited in turn. Message: `error 2/5: …`.
   **A file without diagnostics falls back to the next build error** (`nextBuildError`, Build
   tab), so `test_build_error_in_other_file` (F8 from `B.lean` opens `Bad.lean` at the build
   error) keeps working unchanged, and build errors in other files stay reachable with F8 as
   well as through Problems.
8. **`tests/pty/test_project.py`** (`test_build_streams_and_jumps`): two assertions changed.
   The header hint is `F8 next` instead of `Ctrl-E next error` (the header now names the
   tabs and would not fit 80 columns with the old wording); Ctrl-E on `Bad.lean` now reports
   the file's own diagnostic (`error 1/1: …`, same place 6:8, same `Ln 6, Col 9`) instead of
   `build 1/1: …`, because F8/Ctrl-E walk diagnostics by position, as the brief asks.
9. **Navigation stack.** Pushed by go-to-line (and any quick-pick `jump`, i.e. P7's outline
   later), Problems and References jumps. `back` (Alt-Left, Ctrl-O) / `forward` (Alt-Right)
   jump to a tab when open, else `Cmd.openFile`. A repeat of the top entry is not stored twice.
10. **Unit test change.** `LeanTests/Unit.lean`'s "not available yet" check used `.find`; it
    uses `.gotoDefinition` now. WP-B's "drag panel header" test pressed at column 10, which
    is now the Problems tab label; it presses at column 70 (beyond the tabs).

## Not done / for later

- References: only the placeholder and `PanelState.setReferences`; P7 fills it.
- No regex / whole-word / multi-line search; no "find in selection".
- GUI Ctrl-Alt-Enter (replace all) is bound in `KeyMap` but the GUI's Alt decoding is P8's.
