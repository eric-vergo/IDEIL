/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Term.Width
import Ideil.Term.Screen
import Ideil.Core.Buffer
import Ideil.Core.Undo
import Ideil.Core.Document
import Ideil.Project.Document
import Ideil.Core.Path
import Ideil.Core.Text
import Ideil.Core.Hex
import Ideil.Core.JsonDepth
import Ideil.Core.Invisible
import Ideil.Core.Url
import Ideil.Core.KeyValue
import Ideil.Core.Num
import Ideil.Core.Ident
import Ideil.Core.Version
import Ideil.Core.Color

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Text Core" =>
%%%
tag := "arch-core"
htmlSplit := .never
%%%

`Ideil.Core` is the bottom of IDEiL: the text buffer every editor tab holds, its undo history,
the rules for reading and writing a file, and the small helpers (paths, hex digits, the
`key = value` settings format, identifier characters) that the layers above share. Every module
here is pure Lean with no imports outside the core library, so it can be used in another program
as it is; the one place that applies the file rules to an actual file,
{api}`Ideil.Project.Document`,
is a project service, since it does IO. The regular-expression engine also lives in this
directory; it has a chapter of its own, {ref "arch-regex"}[Regular Expressions].

# Positions
%%%
tag := "arch-core-pos"
%%%

A {name}`Ideil.Core.Pos` is a 0-based line and a 0-based *codepoint* column. Codepoints, not
UTF-8 bytes and not UTF-16 code units, are the one unit of column the whole code base speaks:
the buffer, the lexers, the math scanner, the regex engine, the engines' answers and the screen
model all count in codepoints. The conversions to other units happen at the edges and nowhere
else — the engines turn the language server's UTF-16 positions into codepoints when an answer
arrives, and the terminal layer turns codepoints into display cells when a line is drawn
({ref "arch-term"}[The Terminal Layer]).

`Pos` is ordered lexicographically (line first), with `Ord`, `LT` and `LE` instances, so a
range is simply a pair of positions and `a ≤ b` means "`a` comes first in the text".

# The Buffer
%%%
tag := "arch-core-buffer"
%%%

A {name}`Ideil.Core.Buffer` is an array of lines without their newlines, a cursor and a *goal
column* — the column vertical motion tries to return to, so that moving down through a short line
and on to a long one keeps the original column. The invariant is that there is always at least
one line: {name}`Ideil.Core.Buffer.ofLines` turns an empty array into one empty line, and every
operation preserves it.

Every operation is *total*. A position out of range is clamped
({name}`Ideil.Core.Buffer.clamp`) before it is used, so a stale cursor — one left over from before
the text shrank, or sent by an engine about an older version — can never crash the editor or index
out of bounds; it lands on the nearest real position instead. The cursor stored in the structure may
therefore be out of range for a moment; {name}`Ideil.Core.Buffer.cur` is the clamped one, and the
operations read that.

The operations come in three groups:

: Movement

  {name}`Ideil.Core.Buffer.moveLeft`, `moveRight`, `moveUp`, `moveDown`, `moveHome`, `moveEnd`,
  `pageUp`, `pageDown`, the document start and end, and the word motions
  {name}`Ideil.Core.Buffer.wordLeft` / `wordRight`. Left and right cross line boundaries; up and
  down keep the goal column.

: Editing

  {name}`Ideil.Core.Buffer.insertChar`, {name}`Ideil.Core.Buffer.insertText` (text that may
  contain newlines), `insertNewline`, {name}`Ideil.Core.Buffer.backspace` and `delete` (both join
  lines at a line boundary), and {name}`Ideil.Core.Buffer.deleteRange`. Each leaves the cursor
  where an editor user expects it: after inserted text, at the start of a deleted range. Each cuts
  the edited line with {name}`Ideil.Core.Text.splitAtCol` (Backspace and Delete with
  {name}`Ideil.Core.Text.takeCol` and {name}`Ideil.Core.Text.dropCol`, the parts on either side
  of the deleted character, each copied once): on an ASCII line (its codepoint count,
  a stored number, equals its byte count) the column is the byte offset, so an edit on a line of
  millions of characters costs the copies of its bytes; on another line the cut is found by a walk
  from the last edit's cut on that line, or from the nearer end of the line.
  The buffer keeps that cut (`hint`, a {name}`Ideil.Core.Text.ColHint` made by the edit at the
  caret): its line, the position and the column, with a proof that the position is that cut. The
  reads at the caret (the completion prefix, the bracket match, the word) walk from it too, so a
  key in the middle of a long line walks as far as the caret moved. Whether the hint is about the
  line asked about is string equality, which the runtime answers by a pointer comparison first.
  The hint is held as a `Squash` (every two are equal in the logic), so no statement about a
  buffer sees it, and {name}`Ideil.Core.Text.posOfCol` reads it only through the proof that its
  answer does not depend on it. The theorems state the edits as the character lists compute them
  (`IdeilProofs.Core.Text.splitAtCol_eq`, `takeCol_eq` and `dropCol_eq` show the cuts equal them
  on every path and with every hint; `posOfCol_eq` and `window_hint` that a hint changes no
  position and no window).

: Ranges and words

  {name}`Ideil.Core.Buffer.ordered` (a range in text order, clamped),
  {name}`Ideil.Core.Buffer.textRange` (the text of a half-open range, lines joined by `\n`),
  {name}`Ideil.Core.Buffer.wordAt` (the run of word or symbol characters around a column) and
  `selectAll`.

Each function returns a new buffer. In compiled code a buffer that is used only once is updated in
place — Lean's reference counting sees that the array is unshared — so typing into a long file
does not copy it. When the old buffer *is* still referenced, by an undo snapshot for instance, the
first edit copies the array of line pointers once; the line strings themselves are shared.

```lean (name := coreBufferEx)
open Ideil.Core in
#eval
  let b := Buffer.ofString "theorem foo : True"
  let b := (b.setCursor ⟨0, 8⟩).insertText "my_"
  (b.toString, b.cur)
```

```leanOutput coreBufferEx
("theorem my_foo : True", { line := 0, col := 11 })
```

The cost model is deliberately simple. An edit within a line rebuilds that line's string, so it is
linear in the line's length; an edit that adds or removes lines rebuilds the array of line
pointers, so it is linear in the number of lines. `insertText` rebuilds the array once however many
lines it inserts, so pasting forty thousand lines is one linear step, not forty thousand of them.
For source files — thousands, rarely more than a few tens of thousands of lines — this is fast
enough that IDEiL has no rope or piece table, and in exchange the buffer is a plain structure that
prints, compares and serialises trivially, which the tests use everywhere.

:::callout "note"
A *word* has three meanings in IDEiL, each on purpose. Word motions and `wordAt` use
{name}`Ideil.Core.Buffer.isWordChar`: ASCII letters and digits, `_ ' ! ?`, and every non-ASCII
character that is not white space or one of a short list of operators (`→ ∀ λ ⟨ ⊢ ∧ …`), so that
`h₁`, `α'` and `é` are words. Whole-word search uses {name}`Ideil.Core.isIdentChar`, which follows
Lean's identifiers more strictly (no Latin-1 letters, no `λ Π Σ`). Syntax highlighting uses the
lexer's own rule, which is Lean's exactly ({ref "arch-lang"}[Languages and Lexers]). Merging them
would change what users see in at least one place, so each keeps the rule its callers rely on;
{api}`Ideil.Core.Ident`'s module docstring has the full table of the identifier predicates in the
code
base and who uses each.
:::

{name}`Ideil.Core.Buffer.identWordAt?` is the identifier under the cursor (the `wordAt` run, if it
is made of word characters and does not start with a digit); go to definition and the
documentation lookup both use it.

# Undo and Redo
%%%
tag := "arch-core-undo"
%%%

{name}`Ideil.Core.Undo` is a stack of steps, newest first, and a redo stack. A step holds the
change that takes the lines after its edits back to the lines before them
({name}`Ideil.Core.LineChange`: how many lines are kept at the start and at the end, and the lines
between), and the cursor to give back. The editor records an edit with the
{name}`Ideil.Core.LineDiff` it finds anyway (the lines the edit kept at both ends,
{name}`Ideil.Core.LineDiff.of`), so the step holds only the lines the edit replaced: a typed
character's step holds one line, whatever the size of the file. The buffer's line array is not
shared with the history, and undo and redo rebuild the array from the change (the cost of an edit
that changes the line count). Two limits keep the history bounded: at most `limit` steps (1000 by
default) and at most `lineBudget` lines held over all of them (two million); the newest step is
always kept. A file of 500,001 lines keeps 1000 steps of typing.

The theorems say that an undo after an edit gives back exactly the buffer before it (given a
`LineDiff` that describes the edit, which {name Ideil.Core.LineDiff.of}`LineDiff.of` always is,
`IdeilProofs.Core.LineDiff.of_valid`), that redo and undo cancel, that a grouped edit's undo goes
back to the group's start, and that the history stays within its limit.

Each step also records where the cursor was *after* the edit it precedes. Undo restores the
text before the edit; redo then puts the cursor after the redone edit, not where it happened to be
when undo was pressed.

{name}`Ideil.Core.Undo.recordGrouped` merges runs of small edits into one step, as editors do:
an edit continues the open group when it is of the same kind (typing or deleting; other edits
never group), comes within `gapMs` (one second) of the previous one, and is contiguous on the same
line, starting where the previous edit left the cursor — one column to the right for typing, one
column to the left or none for deleting. Moving the cursor elsewhere therefore ends a group by
itself; {name}`Ideil.Core.Undo.breakGroup` closes one explicitly, which the editor does after a
jump, a replacement or a change of split.

```lean (name := coreUndoEx)
open Ideil.Core in
#eval Id.run do
  let mut b := Buffer.ofString ""
  let mut u : Undo := {}
  for (c, t) in [('a', 0), ('b', 100), ('c', 200)] do
    let b' := b.insertChar c
    let d := LineDiff.of b.lines b'.lines
    u := u.recordGrouped b d b'.cur .typing t
    b := b'
  let some (_, before) := u.undo b | return ("", 0)
  return (before.toString, u.past.length)
```

```leanOutput coreUndoEx
("", 1)
```

Three keystrokes within the gap are one undo step, and undoing it restores the empty buffer.

# Files on Disk
%%%
tag := "arch-core-document"
%%%

{name}`Ideil.Core.Document` holds what the editor must remember about a file besides its text, and
{name}`Ideil.Core.Document.load` and {name}`Ideil.Core.Document.save` (defined in
{api}`Ideil.Project.Document`, which does the IO, under the same names) apply four rules:

: The final newline

  Loading strips one final `\n` and remembers it (`finalNewline`), so a file of N
  newline-terminated lines shows N lines, not N plus an empty one; saving adds it back. An empty
  file has no final newline and stays empty when saved.

: Line endings

  A file whose first line ends in `\r\n` is a CRLF file (`crlf`): `\r\n` becomes `\n` on load,
  and every `\n` is written back as `\r\n` on save. The buffer itself only ever sees `\n`.

: Changed on disk

  `mtime` and `node` are what was at the path at load or at the last save
  ({name}`Ideil.Core.Document.recorded`): the file by its modification time, device, inode and size,
  or no file at all. `save` writes through {name}`Ideil.Rt.IO.writeChecked`, which follows the pure
  decision {name}`Ideil.Core.SaveStep.decide`: it creates the file only where nothing is (an
  exclusive create) and replaces only the file recorded (a swap of names, checked again); any other
  file there is {name}`Ideil.Core.Document.SaveResult.changedOnDisk`, and nothing is written. An
  answer of Overwrite passes the file the conflict found ({name}`Ideil.Core.Recorded.ofFound`), so
  an edit made by another program is never silently lost, also one that appeared at a path the tab
  knew as empty.

: Unreadable files

  A file that cannot be read — not UTF-8, a directory, no permission — opens as an empty buffer with
  `loadError` set, and saving it is refused, so a file IDEiL could not read is never replaced by an
  empty one.

The pure halves of these rules are separate functions ({name}`Ideil.Core.Document.parse`,
{name}`Ideil.Core.Document.serialize`, {name}`Ideil.Core.Document.toLf`, `fromLf`,
{name}`Ideil.Core.Document.detectCrlf`), so they can be tested and reused without a file:

```lean (name := coreDocEx)
open Ideil.Core in
#eval
  let raw := "a\r\nb\r\n"
  let crlf := Document.detectCrlf raw
  let (b, nl) := Document.parse (Document.toLf crlf raw)
  let back := Document.serialize b nl
  (b.lines, nl, Document.fromLf crlf back == raw)
```

```leanOutput coreDocEx
(#["a", "b"], true, true)
```

`load` and `save` make their file system calls through {api}`Ideil.Rt.IO`
({ref "arch-rt"}[The Runtime
Layer]), not the toolchain's `IO.FS`; that is why they live in {api}`Ideil.Project.Document`, above
the
runtime, while the record and the rules' pure halves stay here, below everything.

# Shared Helpers
%%%
tag := "arch-core-helpers"
%%%

The remaining modules are small, and each exists because several layers needed the same function
and private copies would drift apart. Each states its contract precisely,
including the places where two similar-looking functions must stay different.

: {api}`Ideil.Core.Path` — paths as text

  Pure path arithmetic with no file system access, arguments *subject first*
  (`relTo? p root` is `p` relative to `root`), so dot notation reads
  naturally. There are two normalisations on purpose: {name}`Ideil.Core.Path.normPath` is purely
  textual and keeps a `..` it cannot apply (the file tree's rule), while
  {name}`Ideil.Core.Path.normPathRooted` drops a leading `..` and keeps `..` at the root at the root
  (project setup's rule). Likewise `relTo?` answers `none` outside the root and at the root itself
  (git's rule), while {name}`Ideil.Core.Path.relToOr` falls back to the path itself (the file
  tree's).

: {api}`Ideil.Core.Text` — strings

  Padding, `takeWithin` (the longest prefix whose widths fit a budget, with the width function
  passed in, so the same code measures terminal cells and GUI points),
  {name}`Ideil.Core.Text.plural`, `leadingSpaces` (which reads only the leading blanks), `oneLine`.
  Lengths are codepoints unless a width function is given. The limits for very long lines live
  here: {name}`Ideil.Core.Text.renderLimit` (10,000 codepoints drawn, VS Code's
  `editor.stopRenderingLineAfter`) and {name}`Ideil.Core.Text.tokenLimit` (20,000: not tokenised,
  `tooLongToLex`), with the helpers that read only what is shown: `shownPart`, `cutForView`,
  `window` (by bytes on an ASCII line), `lineEndFrom`, `cutLongLines`, `overflowCount` (the
  marker's size text).

: {api}`Ideil.Core.Hex` — hexadecimal digits

  {name}`Ideil.Core.Hex.hexVal?` and the formatters. Output case is a per-caller contract: theme
  files, the colour picker and percent-encoding print upper case
  ({name}`Ideil.Core.Hex.hexByteUpper`, `rgbHexUpper`); cache file names and test logs print lower
  case ({name}`Ideil.Core.Hex.hexLower`). Both name files on disk or are compared byte for byte, so
  neither may change.

: {api}`Ideil.Core.Url` — percent-decoding

  {name}`Ideil.Core.Url.percentDecode` decodes `%HH` as bytes and then the bytes as UTF-8 (so
  `%E2%80%99` is `’`), and answers `none` for a malformed escape or invalid UTF-8; `+` is not a
  space. The site server and the Markdown preview's relative links share it.

: {api}`Ideil.Core.JsonDepth` — the nesting cap for JSON

  One scan over a JSON text's bytes that counts how deeply its arrays and objects nest (a bracket
  inside a string does not count) and stops at the first level past
  {name}`Ideil.Core.JsonDepth.maxDepth` (512; the real files nest about ten deep). The project's
  JSON readers ({api}`Ideil.Project.JsonCap`) refuse such a text at once, before any parser runs.

: {api}`Ideil.Core.KeyValue` — the settings format

  The pieces of the line-based `key = value` format that the configuration, session and theme files
  share: `#` comments and blank lines skipped, a byte-order mark ignored, booleans written `on` /
  `off` ({name}`Ideil.Core.KeyValue.parseBool?` also reads `true`/`false`/`1`/`0`). The formats
  differ in one rule, kept as a parameter of {name}`Ideil.Core.KeyValue.splitKV?`: whether a value
  may itself contain `=`.

: {api}`Ideil.Core.Num`, {api}`Ideil.Core.Ident`, {api}`Ideil.Core.Version`

  {name}`Ideil.Core.clampTo` (a value clamped to a closed range; the lower bound wins when the range
  is empty), the identifier predicate {name}`Ideil.Core.isIdentChar` and the identifier under the
  cursor, and {name}`Ideil.version`, the version string the binaries print.

: {api}`Ideil.Core.Invisible` — bidirectional and invisible characters

  {name}`Ideil.Core.Invisible.kind?` classes the characters that make text read differently from
  what Lean reads: the bidirectional controls and the invisible format characters. The screen draws
  each as its one-cell marker ({name}`Ideil.Core.Invisible.markerOf`; {name}`Ideil.Term.charWidth`
  gives
  them one cell, U+034F, U+115F and U+3164 included), and {name}`Ideil.Core.Invisible.Scan` keeps a
  document's per-line counts, read again only for the lines that changed, for the Problems row of a
  file that holds any; a line changed in place is counted from the line it replaced
  ({name}`Ideil.Core.Invisible.lineCountAfter`: the shared start and end compared at memory speed,
  only the stretch between read). A byte check ({name}`Ideil.Core.Invisible.mayHold`, on the
  lead bytes `C2 CD D8 E1 E2 E3 EF F3`) passes over lines without any with one read of their
  bytes. A C0 control or DEL is shown as its glyph from Unicode's Control Pictures
  ({name}`Ideil.Core.Invisible.controlShown`; a tab as a blank), as VS Code's
  `editor.renderControlCharacters` draws them; {name Ideil.Term.Screen.safeChar}`Screen.safeChar`
  combines the two for every cell and every text the app did not write.

: {api}`Ideil.Core.Color` — colour science

  The arithmetic the theme designer builds on. An 8-bit colour ({name}`Ideil.Core.Color.Rgb`) goes
  to linear light and to Björn Ottosson's OKLab and its polar form OKLCH (lightness, chroma, hue in
  degrees) and back. {name}`Ideil.Core.Color.gamutMap` brings an OKLCH colour inside sRGB as CSS
  Color 4 does it: a binary search on chroma, at the same lightness and hue, for a colour whose
  clipped version is within the just-noticeable difference 0.02 (ΔE OK) of it; the result is always
  inside sRGB. {name}`Ideil.Core.Color.relLum` and {name}`Ideil.Core.Color.contrast` are WCAG 2's
  relative luminance and contrast ratio (no APCA). {name}`Ideil.Core.Color.solveL` finds the
  lightness, for a given hue and chroma, at which a colour first reaches a contrast target on the
  lighter or the darker side of a background; it tests the rounded 8-bit colour, so the answer still
  holds when written as hex, and it says when even white or black falls short. Colour-blindness
  simulation applies a 3×3 matrix in linear light ({name}`Ideil.Core.Color.simulateWith`); the
  matrices themselves are not included ({name}`Ideil.Core.Color.simulate?` answers `none`): the
  published values come without stated terms of use, and the theme designer has no
  colour-blindness view.

```lean (name := corePathEx)
open Ideil.Core in
#eval
  let p : System.FilePath := "../a/./b"
  ((Path.normPath p).toString,
   (Path.normPathRooted p).toString,
   Path.relTo? "/w/src/A.lean" "/w",
   Url.percentDecode "it%E2%80%99s%20here")
```

```leanOutput corePathEx
("../a/b", "a/b", some "src/A.lean", some "it’s here")
```

# Testing
%%%
tag := "arch-core-tests"
%%%

The core is covered by the unit suite (`ideil-test`, {file}`LeanTests/Unit.lean`): buffer editing
and
motions through the reducer, the final-newline and CRLF round trips, an empty file that stays empty,
and a file that is not text (the editor opens no tab for it); the overwrite dialog that a
`changedOnDisk` answer opens has stub tests of its own ({file}`LeanTests/DialogsMouse.lean`), and
the
runtime
suite checks the UTF-8 error that names the offending byte. The shared helpers have their own
suite
({file}`LeanTests/SharedHelpers.lean`), which pins the rules this chapter calls deliberate — both
path
normalisations on the same inputs, both `relTo`s, the output case of every hex formatter, the
`=`-in-value rule of each settings format — so a future clean-up cannot merge them by accident.
The colour core has its own suite ({file}`LeanTests/ThColor.lean`): published OKLab values of the
sRGB
primaries and white, known WCAG ratios, and seeded property tests of the round trips, the gamut
mapping and the lightness solver. See
{ref "arch-testing"}[The Test System].

# Modules
%%%
tag := "arch-core-modules"
%%%

: {api}`Ideil.Core.Buffer`

  `Pos` and `Buffer`: lines, cursor, goal column; movement, editing, ranges and words.

: {api}`Ideil.Core.Undo`

  The snapshot undo stack, its limits, and edit grouping.

: {api}`Ideil.Core.Document`

  The document record; the pure halves of the final-newline and CRLF rules.

: {api}`Ideil.Core.SaveCheck`

  What a save may do, from what the tab recorded of its file and what is at the path now
  ({name}`Ideil.Core.SaveStep.decide`).

: {api}`Ideil.Project.Document` (a project service)

  Loading and saving with the final-newline, CRLF, changed-on-disk and unreadable-file rules.

: {api}`Ideil.Core.Path`, {api}`Ideil.Core.Text`, {api}`Ideil.Core.Hex`, {api}`Ideil.Core.Url`

  Textual paths, strings, hexadecimal digits, percent-decoding.

: {api}`Ideil.Core.KeyValue`, {api}`Ideil.Core.Num`, {api}`Ideil.Core.Ident`,
{api}`Ideil.Core.Version`

  The `key = value` settings format, clamping, identifier characters, the version string.

: {api}`Ideil.Core.Invisible`

  Bidirectional and invisible characters: their class, marker and name, and the per-document scan.

: {api}`Ideil.Core.Color`

  OKLab and OKLCH, gamut mapping, WCAG 2 contrast, the lightness solver, the machinery of a
  colour-blindness simulation (no matrices).

: {api}`Ideil.Core.Regex`

  The regular-expression engine: {ref "arch-regex"}[Regular Expressions].
