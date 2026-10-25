# WP2-P2b: editing operations and the abbreviation wiring

What was built against `docs/plan2/editor.md` sections 2-3 and where it differs.

## Files

- `Ideil/Edit/Indent.lean` (`indentOf`, `opensBlock`, `newlineIndent`, `insertNewline`,
  `backspace`, `tab`), `Comment.lean` (`toggleComment`), `Words.lean` (`deleteWordLeft/Right`),
  `LineOps.lean` (`selLines`, `duplicateLines`, `moveLinesUp/Down`, `homeToggle`): pure, on
  `Buffer`. Block operations return `(Buffer, Pos → Pos)`; the map moves the selection anchor
  with the text, so a commented / moved / duplicated selection stays selected.
- `Ideil/Edit/Run.lean`: `handle` for `toggleComment`, `duplicateLine`, `moveLineUp/Down`,
  `deleteWordLeft/Right`, `toggleAbbrev`; first in `Command.handlers` (before `RunCore.handle`).
- `Ideil/UI/Reduce.lean`: P1's `normalKey` body became `plainKey` (Enter / Tab / Backspace /
  Home now call `Indent` / `LineOps`); the new `normalKey` is the abbreviation pre-dispatch
  (`abbrevPending`, `abbrevFresh`) in a `-- P2` block, plus `setAbbrev`, `dropStaleAbbrev`.
- `Ideil/UI/State.lean`: `EditorDoc.abbrev?`, `State.abbrevEnabled` (P2 blocks), the
  `pendingAbbrev?` body (P3 block).

## Decisions and deviations

1. **Eager replacement types the key first.** `Abbrev.step` says the key that completes a
   unique abbreviation is consumed. The wiring inserts it as a normal typing edit and then
   replaces the extended range `[start, start + len + 1)` as its own undo step (`.other`), so
   Ctrl-Z after `α` gives back `\alpha` (the brief), not `\alph`. The pending is not revived.
2. **Stale pending states are dropped after every event** (`dropStaleAbbrev` at the end of
   `State.keyEvent` and after `mouseEvent` in `updateCore`, two one-line hooks in
   `Update.lean`): a command that moves the cursor (Ctrl-Left, F8, go to line), a click, an
   undo, or a selection invalidates `Pending.valid`, and dropping it at once means moving away
   and back cannot revive it. Commands that neither edit nor move (F9, Ctrl-S) keep the pending
   state; the editor.md rule 6 "any other command cancels" is not applied to them (harmless:
   the next key is still checked against the buffer).
3. **A typed `\` that cancels or finalises** (`\foo\alpha`, rule 2's `thenInsert`) goes through
   the not-pending path, so it starts a new pending abbreviation: `\foo\alpha` → `\fooα`.
4. **Enter in the leading whitespace**: the left part (only spaces) becomes empty and the right
   part keeps the line's indent, cursor at that indent (Enter at column 0 of `  h₁` gives
   `""`, `  h₁`). Otherwise the left part is kept as typed (trailing spaces not trimmed) and
   the right part's leading spaces are replaced by `newlineIndent` (the line's indent, + 2 when
   the text before the cursor opens a block).
5. **`opensBlock` word boundary**: alphabetic openers (`by`, `where`, `do`, `then`, `else`) must
   not be the tail of an identifier (`standby`, `undo`, `x.do` do not open). Trailing comments
   are not stripped (`:= by -- note` does not indent).
6. **Backspace in the indent** deletes back to the previous 2-column stop only when everything
   left of the cursor is spaces (column 3 → 2, 4 → 2); Tab there goes to the next stop
   (column 1 → 2). Elsewhere Tab is two spaces as before.
7. **Word deletion** is its own undo step (`.other`), not grouped with Backspace runs
   (`.deleting` grouping only merges one-column steps). It replaces P1's `RunCore` versions
   (same boundaries: `Buffer.wordLeft/wordRight`, whose word class already follows Lean
   identifiers: `h₁`, `α'`, `Nat.succ?` minus the dot).
8. **Comment toggle**: a selection ending at column 0 does not include that line (VS Code);
   when every line is blank, `-- ` is inserted on all of them; stripping removes `-- ` or `--`.
   Positions at or after the insertion column shift by 3, so an anchor at column 0 moves to 3.
9. **Moving a line onto an identical neighbour** leaves the text unchanged, so `State.edit`
   records no undo step (only the cursor moves).
10. **`toggleAbbrev`** also drops any pending state and says `Unicode abbreviations on/off`.
    The command title is P1's `Toggle Unicode Abbreviations`.
11. **Key map**: every binding the brief lists was already in `KeyMap.table` (Ctrl-/, Ctrl-K
    Ctrl-C / Ctrl-U, Ctrl-D, Alt-Up/Down, Ctrl-Shift-Up/Down, Alt-Backspace, Alt-D, Alt-Delete,
    GUI Ctrl-Backspace / Ctrl-Delete); Home stays a `normalKey` key (Shift-Home still selects to
    column 0 via `modKey`). No binding changed.
12. **Test change outside the owned files**: `tests/pty/test_engine_ui.py`
    `test_unsolved_goals_typed` typed its own two-space indent after `:= by` and after
    `constructor`; with auto-indent those spaces doubled. It now types the lines without
    leading spaces (same text, same `Ln 3, Col 13` / `Ln 4, Col 13`).
    `tests/pty/test_project.py` `test_imports_resolve_and_goals` pressed Home then Right Right
    to reach column 2 of `  exact double_eq m`; with the Home toggle, Home alone lands there.
