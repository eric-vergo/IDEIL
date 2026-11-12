/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta
import Ideil.Edit.Abbrev
import Ideil.Edit.Brackets
import Ideil.Edit.Comment
import Ideil.Edit.Diff
import Ideil.Edit.Indent
import Ideil.Edit.LineOps
import Ideil.Edit.Words
import Ideil.UI.RunEdit

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Editing Operations" =>
%%%
tag := "arch-edit"
%%%

`Ideil.Edit` holds the editing operations that are more than a single buffer primitive: Lean's
Unicode abbreviations, auto-indent, line comments, line duplication and moves, word deletion,
bracket matching and the line diff of the side-by-side diff view. Each is a pure function on
{ref "arch-core-buffer"}[buffers] (or, for the diff, on arrays of lines), written so that the
editor's reducer only has to decide *when* to apply it. None of them knows the editor's state: the
small adapter that binds some of them to editor commands, `Ideil.UI.RunEdit`, belongs to the
{ref "arch-ui"}[user interface], one layer up.

Two conventions run through the module. Operations that change several lines return the new buffer
*and* a function `Pos → Pos` that moves any other position along with the text, so the caller can
keep a selection's anchor attached to the characters it was on. And every operation leaves the
cursor where an editor user expects it, so the caller never has to compute it.

# Unicode Abbreviations
%%%
tag := "arch-edit-abbrev"
%%%

Typing `\alpha` in a Lean file gives `α`, as in VS Code's Lean extension. The table is that
extension's own (`Ideil.Lang.AbbrevTable`, 1865 entries, generated from its `abbreviations.json` by
`scripts/gen-abbrev.py` and checked by a QA stage to be current), so IDEiL accepts exactly the
abbreviations Lean users know. It is sorted, so {name}`Ideil.Edit.Abbrev.lookup` is a binary search,
and {name}`Ideil.Edit.Abbrev.hasLongerKey` — whether some other key extends the one typed so far —
needs to look at one neighbour only: in sorted order, a key's extensions directly follow it.

The input logic is a small state machine with no access to the editor. Typing `\` makes an
abbreviation *pending* ({name}`Ideil.Edit.Abbrev.Pending`: where the backslash is and how long the
pending text is); while one is pending, each key is passed to {name}`Ideil.Edit.Abbrev.step`, which
answers with an {name}`Ideil.Edit.Abbrev.Outcome`:

: `keep p`

  Handle the key as usual (insert the character, or backspace) and stay pending as `p`. This is
  the answer while the text is a proper prefix of some key.

: `replace text off thenInsert`

  Replace the pending range with `text` — one undo step — and put the cursor `off` codepoints into
  it (some abbreviations place the cursor inside, between brackets); then handle `thenInsert`, if
  any, as usual.

: `cancel k`

  Leave the typed text as it is, drop the pending state, and handle `k` as usual.

The rules follow VS Code's. A complete key that no longer key extends is replaced at once
(*eager*: `\alpha` becomes `α` as soon as the `a` is typed). Space and Enter finalise an exact
match and are then inserted; Tab finalises without inserting anything; a character that extends no
key finalises the exact match before it, if there is one, and cancels otherwise. Backspace shrinks
the pending text and cancels when it deletes the backslash; Esc and any other key cancel.

```lean (name := editAbbrevEx)
open Ideil.Edit.Abbrev in
def ArchEdit.showOutcome : Outcome → String
  | .keep p => s!"keep, {p.len} pending"
  | .replace t _ none => s!"replace by {t}"
  | .replace t _ (some _) => s!"replace by {t}, then key"
  | .cancel _ => "cancel"

open Ideil.Edit.Abbrev in
#eval
  let p := Pending.begin ⟨0, 0⟩
  [step p "alph" (.char 'a'), step p "t" (.char 'o'),
   step p "to" (.char ' '), step p "zz" (.char 'z')].map
    ArchEdit.showOutcome
```

```leanOutput editAbbrevEx (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
["replace by α", "keep, 2 pending", "replace by →, then key",
 "cancel"]
```

`\to` stays pending because `\top` exists; the space then finalises it. Because the machine is
pure, the caller states its side of the contract explicitly: it keeps the pending state in step
with the buffer ({name}`Ideil.Edit.Abbrev.textOf`) and drops it when
{name}`Ideil.Edit.Abbrev.Pending.valid` fails, for instance after an edit that did not come from
the keyboard.

# Indentation, Comments and Lines
%%%
tag := "arch-edit-lines"
%%%

*Auto-indent* ({name}`Ideil.Edit.Indent.insertNewline`) keeps the line's indentation on Enter and
adds one unit of two columns after a line that opens a block — one ending in `by`, `:=`, `where`,
`do`, `=>`, `then`, `else` or an opening bracket, or consisting of `·` alone; a word must not be the
tail of a longer identifier, so `standby` opens nothing. Indentation counts spaces only, as Lean
source does. Backspace in the leading white space removes back to the previous two-column stop, and
Tab there indents to the next one.

```lean (name := editIndentEx)
open Ideil.Core Ideil.Edit in
#eval
  let b := (Buffer.ofString "theorem t : p := by").moveEnd
  let b := Indent.insertNewline b
  (b.lines, b.cur)
```

```leanOutput editIndentEx
(#["theorem t : p := by", "  "], { line := 1, col := 2 })
```

*Line comments* ({name}`Ideil.Edit.Comment.toggleComment`) take the comment prefix as an argument
(`--` for Lean, `#` for TOML, YAML, shell and Python, from `Ideil.Lang.Lang.commentPrefix`). Over a
range of lines: when every non-blank line is already commented, the prefix (and one space after it)
is removed; otherwise `-- ` is inserted at the smallest indentation of the non-blank lines, so a
commented block stays aligned. Blank lines are left alone unless every line is blank. Toggling twice
restores the text:

```lean (name := editCommentEx)
open Ideil.Core Ideil.Edit in
#eval
  let b := Buffer.ofLines #["  a", "", "    b"]
  let (b1, _) := Comment.toggleComment b 0 2
  let (b2, _) := Comment.toggleComment b1 0 2
  (b1.lines, b2.lines == b.lines)
```

```leanOutput editCommentEx
(#["  -- a", "", "  --   b"], true)
```

*Line operations* ({name}`Ideil.Edit.LineOps.duplicateLines`,
{name}`Ideil.Edit.LineOps.moveLinesUp`, `moveLinesDown`) work on the block of lines a selection
touches; {name}`Ideil.Edit.LineOps.selLines` computes it, leaving out the last line when the
selection ends at its column 0, as editors do. Moving the first line up or the last line down
answers `none`. {name}`Ideil.Edit.LineOps.homeToggle` is the Home key that alternates between the
first non-blank column and column 0. *Word deletion* ({name}`Ideil.Edit.Words.deleteWordLeft`,
`deleteWordRight`) deletes to the buffer's own word boundaries, so `h₁` and `α'` go in one step.

# Matching Brackets
%%%
tag := "arch-edit-brackets"
%%%

{name}`Ideil.Edit.Brackets.matchAt` finds the partner of the bracket just before or under the
cursor, for the six pairs `()`, `[]`, `{}`, `⟨⟩`, `⦃⦄` and `«»`. Brackets inside comments, strings
and character literals do not count, on either end; to know which those are, the scan runs the Lean
lexer ({ref "arch-lang-lex"}[the Lean lexer]) over the lines it crosses. The caller passes the lexer
state at the start of each line (`startOf`); the editor has these cached for every line it has
drawn, so a backward scan never re-lexes from the top of the file, and a forward scan carries the
state along from the cursor's line. The scan stops after {lean}`Ideil.Edit.Brackets.maxLines` lines
either way, which bounds the cost of a lone bracket in a long file. Only brackets of the same pair
are counted, as in VS Code.

# Line Diff
%%%
tag := "arch-edit-diff"
%%%

{name}`Ideil.Edit.Diff.diffWith` aligns two arrays of lines for a side-by-side view: each
{name}`Ideil.Edit.DiffRow` names the line on each side (`none` where a side has no line) and a
{name}`Ideil.Edit.RowKind` — `equal`, `removed`, `added` or `changed`.

The algorithm is chosen for an editor showing one file against its last commit, where changes are
usually small and local. The common prefix and suffix are stripped first, which is linear and in
the common case leaves a small middle. The middle is aligned by a longest common subsequence when
its two sizes multiplied are at most `cap` (four million by default): the direction table is a
`ByteArray` of one byte per cell and the lengths are kept one row at a time, so the default cap is
4 MB of memory however long the files are. A larger middle is aligned positionally (line `i`
against line `i`), and the result says so (`truncated`), so the view can tell the user. Finally,
in each run of non-equal rows the removed and added lines are paired in order into `changed` rows,
which is what puts an edited line beside its old version.

```lean (name := editDiffEx)
open Ideil.Edit in
def ArchEdit.kindName : RowKind → String
  | .equal => "=" | .added => "+" | .removed => "-"
  | .changed => "~"

open Ideil.Edit in
#eval do
  let a := #["import A", "def x := 1", "end"]
  let b := #["import A", "def x := 2", "def y := 3", "end"]
  for r in (Diff.diffLines a b).toList do
    let r : DiffRow := r
    let k := ArchEdit.kindName r.kind
    IO.println s!"{r.left} {r.right} {k}"
```

```leanOutput editDiffEx
(some 0) (some 0) =
(some 1) (some 1) ~
none (some 2) +
(some 2) (some 3) =
```

{name}`Ideil.Edit.Diff.hunks` lists the runs of non-equal rows, for the view's next- and
previous-change navigation. The module is pure and imports nothing but the core library.

# Binding Operations to Commands
%%%
tag := "arch-edit-run"
%%%

`Ideil.UI.RunEdit.handle` maps the editing commands — Toggle Line Comment, Duplicate Line, Move
Line Up and Down, Delete Word Left and Right, and the abbreviation toggle — to the operations above.
It is one of the editor's command handlers ({ref "arch-ui"}[the user interface]), not a module of
this layer, since it knows the editor's state: it picks the lines (the selection's or the cursor's),
applies the operation as one undo step, and moves the selection anchor with the returned position
map. Keys such as Enter, Tab, Home and the abbreviation input are wired into the reducer's
key handling directly.

:::callout "note"
`Ideil.Edit.Abbrev` describes keys with the terminal layer's `Key` type, and that type's module
(`Ideil.Term.Input`) also defines the shells' `Event`, which imports the user interface's message
type; a program that uses the abbreviation machine therefore currently builds part of
`Ideil.UI` with it. The machine itself uses nothing from there.
:::

# Testing
%%%
tag := "arch-edit-tests"
%%%

The unit suite (`LeanTests/Unit.lean`) tests the abbreviation machine on bare buffers, the
indentation rules, and bracket matching (with brackets in strings and comments skipped) through
the editor's highlighting; the scripted-GUI suite types `\alpha` through the whole event loop; the
dialog suite (`LeanTests/M1Dialogs.lean`) runs Toggle Line Comment as a command. The diff has
direct tests of empty sides, insertions, the pairing into `changed` rows and the positional
fallback past the cap.
`scripts/qa.sh`'s stage `abbrev-sync` regenerates the abbreviation table from the vendored JSON and
fails when the checked-in table differs.

# Modules
%%%
tag := "arch-edit-modules"
%%%

: `Ideil.Edit.Abbrev`

  The abbreviation lookup and input state machine (the generated table is the languages layer's
  `Ideil.Lang.AbbrevTable`).

: `Ideil.Edit.Indent`, `Ideil.Edit.Comment`, `Ideil.Edit.LineOps`, `Ideil.Edit.Words`

  Auto-indent, line comments, line duplication and moves with the Home toggle, word deletion.

: `Ideil.Edit.Brackets`

  The bracket pair at the cursor, skipping comments and strings with the lexer's help.

: `Ideil.Edit.Diff`

  The side-by-side line alignment: prefix and suffix, bounded LCS, positional fallback, pairing.

: `Ideil.UI.RunEdit` (a module of the user interface)

  The command handler that binds the line and word operations to editor commands.
