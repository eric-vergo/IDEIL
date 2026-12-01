/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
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
htmlSplit := .never
%%%

`Ideil.Edit` holds the editing operations that are more than one buffer primitive:

* the Unicode abbreviations of Lean
* auto-indent and line comments
* line duplication and line moves, and word deletion
* bracket matching
* the line diff of the side-by-side diff view.

Each operation is a pure function on {ref "arch-core-buffer"}[buffers], or on arrays of lines for
the diff. Thus the reducer of the editor only decides *when* to apply it. No operation knows the
state of the editor. {api}`Ideil.UI.RunEdit` is the small adapter that connects some operations to
editor commands. It is part of the {ref "arch-ui"}[user interface], one layer up.

The module has two conventions:

* An operation that changes more than one line returns the new buffer *and* a function
  `Pos → Pos`. This function moves each other position with the text. Thus the caller can keep the
  anchor of a selection on the same characters.
* Each operation puts the cursor where a user of an editor expects it. Thus the caller never
  calculates the cursor.

# Unicode Abbreviations
%%%
tag := "arch-edit-abbrev"
%%%

When you type `\alpha` in a Lean file, you get `α`, as in the Lean extension of VS Code. The table
is the table of that extension ({api}`Ideil.Lang.AbbrevTable`, 1865 entries).
{file}`scripts/gen-abbrev.py` generates it from the `abbreviations.json` of the extension, and a QA
stage checks that it is current. Thus IDEiL accepts exactly the abbreviations that Lean users know.

The table is sorted, so {name}`Ideil.Edit.Abbrev.lookup` is a binary search.
{name}`Ideil.Edit.Abbrev.hasLongerKey` tells if a different key extends the key typed up to now. It
looks at only one neighbor, because in sorted order the extensions of a key come directly after it.

The input logic is a small state machine with no access to the editor. When you type `\`, an
abbreviation becomes *pending* ({name}`Ideil.Edit.Abbrev.Pending`: the position of the backslash
and the length of the pending text). While an abbreviation is pending, IDEiL gives each key to
{name}`Ideil.Edit.Abbrev.step`. The answer is an {name}`Ideil.Edit.Abbrev.Outcome`:

: `keep p`

  Handle the key as usual (insert the character, or backspace) and stay pending as `p`. This is
  the answer while the text is a proper prefix of a key.

: `replace text off thenInsert`

  Replace the pending range with `text` as one undo step, and put the cursor `off` codepoints into
  it. Some abbreviations put the cursor inside, between brackets. Then handle `thenInsert`, if
  there is one, as usual.

: `cancel k`

  Keep the typed text as it is, drop the pending state, and handle `k` as usual.

The rules are the rules of VS Code:

* IDEiL replaces a complete key that no longer key extends immediately (*eager*). Thus `\alpha`
  becomes `α` when you type the last `a`.
* Space and Enter complete an exact match, and IDEiL then inserts them.
* Tab completes an exact match and inserts nothing.
* A character that extends no key completes the exact match before it, if there is one. If there
  is no exact match, the character cancels.
* Backspace makes the pending text shorter, and cancels when it deletes the backslash.
* Esc and all other keys cancel.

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

`\to` stays pending, because `\top` exists. The space then completes it. Because the machine is
pure, the caller states its part of the contract explicitly. The caller keeps the pending state
in step with the buffer ({name}`Ideil.Edit.Abbrev.textOf`). It drops the state when
{name}`Ideil.Edit.Abbrev.Pending.valid` fails, for example after an edit that did not come from the
keyboard.

# Indentation, Comments and Lines
%%%
tag := "arch-edit-lines"
%%%

*Auto-indent* ({name}`Ideil.Edit.Indent.insertNewline`) keeps the indentation of the line when you
press Enter. It adds one unit of two columns after a line that opens a block. Such a line ends in
`by`, `:=`, `where`, `do`, `=>`, `then`, `else` or an opening bracket, or contains only `·`. A word
must not be the end of a longer identifier, so `standby` opens nothing. Indentation counts only
spaces, as Lean source does. Backspace in the leading white space removes back to the previous
two-column stop, and Tab there indents to the next stop.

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

*Line comments* ({name}`Ideil.Edit.Comment.toggleComment`) take the comment prefix as an argument:
`--` for Lean, and `#` for TOML, YAML, shell and Python ({name}`Ideil.Lang.Lang.commentPrefix`).
The operation works on a range of lines:

* If each non-blank line already has a comment, the operation removes the prefix and one space
  after it.
* If not, it inserts `-- ` at the smallest indentation of the non-blank lines. Thus a block with
  comments stays aligned.

The operation does not change blank lines, unless all lines are blank. Two toggles restore the
text:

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
{name}`Ideil.Edit.LineOps.moveLinesUp`, `moveLinesDown`) work on the block of lines that a selection
touches. {name}`Ideil.Edit.LineOps.selLines` calculates this block. As in other editors, it leaves
out the last line when the selection ends at column 0 of that line. A move of the first line up or
of the last line down answers `none`.

{name}`Ideil.Edit.LineOps.homeToggle` is the Home key, which goes alternately to the first non-blank
column and to column 0. *Word deletion* ({name}`Ideil.Edit.Words.deleteWordLeft`, `deleteWordRight`)
deletes to the word boundaries of the buffer. Thus `h₁` and `α'` go in one step.

# Matching Brackets
%%%
tag := "arch-edit-brackets"
%%%

{name}`Ideil.Edit.Brackets.matchAt` finds the partner of the bracket immediately before or under
the cursor. It knows six pairs: `()`, `[]`, `{}`, `⟨⟩`, `⦃⦄` and `«»`. Brackets in comments,
strings and character literals do not count, at the start or at the end. To find these places, the
scan runs the Lean lexer ({ref "arch-lang-lex"}[the Lean lexer]) over the lines that it crosses.

The caller gives the lexer state at the start of each line (`startOf`). The editor has these states
in a cache for each line that it has drawn. Thus a backward scan never lexes again from the top of
the file. A forward scan takes the state with it from the line of the cursor. The scan stops
after {lean}`Ideil.Edit.Brackets.maxLines` lines in the two directions. This is the limit on the
cost of a single bracket in a long file.

The scan counts only brackets of the same pair, as VS Code does. On a line that is too long to
tokenize, each bracket counts. The scan then reads at most {name}`Ideil.Core.Text.tokenLimit`
codepoints of the line ({name Ideil.Edit.Brackets.readFrom}`Brackets.readFrom`).

# Line Diff
%%%
tag := "arch-edit-diff"
%%%

{name}`Ideil.Edit.Diff.diffWith` aligns two arrays of lines for a side-by-side view. Each
{name}`Ideil.Edit.DiffRow` names the line on each side (`none` where a side has no line) and a
{name}`Ideil.Edit.RowKind`: `equal`, `removed`, `added` or `changed`.

The algorithm is for an editor that shows one file against its last commit. There, changes are
usually small and local. The algorithm has these steps:

1. It removes the common prefix and suffix. This is linear, and in the usual case it leaves a small
   middle.
2. If the product of the two sizes of the middle is at most `cap` (four million by default), a
   longest common subsequence aligns the middle. The direction table is a `ByteArray` of one byte
   for each cell, and the algorithm keeps the lengths one row at a time. Thus the default cap is
   4 MB of memory for files of any length.
3. If the middle is larger, the algorithm aligns it by position (line `i` against line `i`). The
   result tells this (`truncated`), so that the view can tell the user.
4. In each run of rows that are not equal, it pairs the removed and added lines in order into
   `changed` rows. This puts an edited line next to its old version.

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

{name}`Ideil.Edit.Diff.hunks` lists the runs of rows that are not equal, for the next-change and
previous-change navigation of the view. The module is pure, and imports only the core library.

# Binding Operations to Commands
%%%
tag := "arch-edit-run"
%%%

{name}`Ideil.UI.RunEdit.handle` connects the editing commands to the operations above. The commands
are Toggle Line Comment, Duplicate Line, Move Line Up and Down, Delete Word Left and Right, and the
abbreviation toggle. It is one of the command handlers of the editor
({ref "arch-ui"}[the user interface]). It is not a module of this layer, because it knows the
state of the editor. It does these steps:

* It selects the lines (the lines of the selection or of the cursor).
* It applies the operation as one undo step.
* It moves the anchor of the selection with the returned position map.

The reducer connects keys such as Enter, Tab and Home, and the abbreviation input, directly in its
key handling.

# Testing
%%%
tag := "arch-edit-tests"
%%%

These suites do tests of the editing operations:

* The unit suite ({file}`LeanTests/Unit.lean`) tests the abbreviation machine on bare buffers and
  the indentation rules. It also tests bracket matching through the highlighting of the editor,
  with the brackets in strings and comments skipped.
* The scripted-GUI suite types `\alpha` through the full event loop.
* The dialog suite ({file}`LeanTests/DialogsMouse.lean`) runs Toggle Line Comment as a command.
* The diff has direct tests of empty sides, insertions, the pairs in `changed` rows and the
  fallback to positions past the cap.
* The stage `abbrev-sync` of {file}`scripts/qa.sh` generates the abbreviation table again from the
  vendored JSON. It fails when the table in the repository is different.

# Modules
%%%
tag := "arch-edit-modules"
%%%

: {api}`Ideil.Edit.Abbrev`

  The abbreviation lookup and the input state machine. The generated table is
  {api}`Ideil.Lang.AbbrevTable` in the languages layer.

: {api}`Ideil.Edit.Indent`, {api}`Ideil.Edit.Comment`, {api}`Ideil.Edit.LineOps`,
{api}`Ideil.Edit.Words`

  Auto-indent, line comments, line duplication and moves with the Home toggle, word deletion.

: {api}`Ideil.Edit.Brackets`

  The bracket pair at the cursor. It skips comments and strings with the help of the lexer.

: {api}`Ideil.Edit.Diff`

  The side-by-side line alignment: prefix and suffix, bounded LCS, fallback to positions, pairs.

: {api}`Ideil.UI.RunEdit` (a module of the user interface)

  The command handler that connects the line and word operations to editor commands.
