/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Editing Text" =>
%%%
tag := "editing"
htmlSplit := .never
%%%

Editing in IDEiL works the way it does in VS Code and other modern editors: you type at the
cursor, the arrow keys move it, Shift with a movement selects, and the usual macOS keys go to the
start and end of lines and files. This chapter lists the details that matter when writing Lean:
how indentation works, what counts as a word, how undo groups your edits, the line commands, and
the Unicode input you know from other Lean editors.

IDEiL has one cursor per editor; it has no multiple cursors and no column selection. For a change
in many places, use {ref "find-bar"}[Replace] (with a regular expression if needed) or
{cmd}[Rename Symbol].

# Typing and Indentation
%%%
tag := "typing"
%%%

Lean source is indented with spaces, and IDEiL indents in steps of two:

* {kbd}[Enter] starts the new line with the current line's indentation, and two more spaces after
  a line that opens a block (one ending in `by`, `:=`, `where`, `do`, `=>`, `then`, `else`, an
  opening bracket `(`, `[`, `{`, `⟨`, or a line that is just `·`);
* {kbd}[Tab] inside a line's leading spaces indents to the next two-column stop; elsewhere it
  inserts two spaces;
* {kbd}[Backspace] inside the leading spaces goes back to the previous two-column stop.

With the cursor on or just after a bracket — `( ) [ ] { } ⟨ ⟩ ⦃ ⦄ « »` — its partner is
highlighted. Brackets in comments and strings are not counted.

# Moving and Selecting
%%%
tag := "moving-selecting"
%%%

The arrow keys, {kbd}[Page Up] and {kbd}[Page Down] move the cursor; with {kbd}[Shift] they
select. In the app, the macOS keys work as in every Mac text field:

:::table +header
* * Key (app)
  * Moves to
* * {kbd}[Cmd-Left] / {kbd}[Cmd-Right]
  * the start of the line (first the first non-blank character, then column 1) / the end
* * {kbd}[Cmd-Up] / {kbd}[Cmd-Down]
  * the top / the bottom of the file
* * {kbd}[Option-Left] / {kbd}[Option-Right]
  * the previous / next word
* * {kbd}[Cmd-Backspace] / {kbd}[Cmd-Delete]
  * deletes to the start / the end of the line
* * {kbd}[Option-Backspace] / {kbd}[Option-Delete]
  * deletes the previous / next word
* * {kbd}[Home] / {kbd}[End]
  * the start (first non-blank, then column 1) / the end of the line
:::

Each movement with {kbd}[Shift] added selects instead. In the terminal editor, {kbd}[Ctrl-Left] and
{kbd}[Ctrl-Right] move by word, {kbd}[Alt-Backspace] and {kbd}[Alt-D] delete a word, and
{kbd}[Ctrl-Home] / {kbd}[Ctrl-End] go to the top and bottom of the file.

*Words* follow Lean's identifiers: letters of any script, digits, `_`, `'`, `!`, `?` and
subscripts belong to a word, so `h₁`, `α'` and `Nat.succ_le` (up to the dot) are each one word, and
a run of other symbols is a word of its own.

With the mouse:

* a click places the cursor, and dragging selects (past the top or bottom of the text the editor
  scrolls);
* {kbd}[Shift] and a click extends the selection to the click;
* a double click selects the word, a triple click the line;
* the wheel scrolls; a horizontal wheel or trackpad swipe scrolls long lines sideways; turning the
  wheel while you drag a selection extends it to the text under the pointer.

{kbd}[Esc] clears the selection.

In the app the line with the cursor has a thin outline (the theme's `editor.currentLineBorder`)
that never covers the text: its left edge is the gutter's last point. A theme that leaves that
colour unset draws no visible outline.

## Very Long Lines
%%%
tag := "long-lines"
%%%

A line longer than 10,000 characters is drawn up to there and ends with a `Show more (1.9 MB)`
marker that gives the size of the rest, as VS Code's `editor.stopRenderingLineAfter` does. The
cursor past that point is drawn after the marker, a click after the marker puts the cursor at the
line's end, and sideways scrolling stops where the marker fits. Everything else works on the whole
line: typing, selection, find, brackets, copy and save. A click on the marker draws the rest of
the line, as in VS Code: from then on that editor tab draws its long lines whole as you scroll
along them (each frame draws the 20,000 characters around the scroll position, so even a line of
2,000,000 characters scrolls as fast as a short one). A line of 20,000 characters or more is
drawn in the text colour, without syntax or semantic colours (VS Code's
`editor.maxTokenizationLineLength`). Neither limit is a setting in IDEiL.

Typing on a long line costs about what typing on a short one costs when the line is plain ASCII:
a key on a line of 2,000,000 characters takes about 3 ms of the frame. On a line with other
characters (Greek letters, mathematical symbols) a typed character or a Backspace takes about 6 ms
of the frame anywhere on such a line: the editor remembers where its last edit cut the line and
finds the next column from there. Enter in the middle of such a line still takes about 20 ms, and
on a line of 20,000,000 characters with other characters each key takes about 40 ms (the check
for invisible characters reads the changed line once).

The other places that quote a line read only what they show: a Search row keeps about 30
characters before its match and 250 after it; the infoview's messages, hovers and Problems rows cut
a line past 10,000 characters with `…`; a diff tab draws each half of a line up to 10,000
characters.

# The Gutter
%%%
tag := "gutter"
%%%

The gutter left of the text shows the line numbers and, between them and the text, one column of
marks. Each mark is also a button:

: Line numbers

  A click on a line number puts the cursor at the start of that line.

: Diagnostics

  An error, warning or information icon on a line with a message; a click shows the message and,
  when Lean offers fixes there, the list of fixes ({ref "diagnostics"}[Diagnostics]).

: The light bulb

  Lean has code actions for the line; a click opens {cmd}[Quick Fix…]
  ({ref "code-actions"}[Code Actions]).

: Declaration marks

  `✓✓`, `–`, `?`, `!`, `✗` on the first line of a declaration
  ({ref "decl-status"}[Declaration Marks]).

: Git bars

  Added, modified or deleted lines since the last commit; a click opens the menu to show the diff
  or revert the block ({ref "git-marks"}[Change Marks]).

# Clipboard and Undo
%%%
tag := "undo-clipboard"
%%%

{kbd}[Cmd-X], {kbd}[Cmd-C] and {kbd}[Cmd-V] cut, copy and paste through the system clipboard;
{kbd}[Cmd-A] selects all. With nothing selected, Cut and Copy do nothing (and say so).

{kbd}[Cmd-Z] undoes and {kbd}[Cmd-Shift-Z] (or {kbd}[Cmd-Y]) redoes. Undo works in steps you
would expect: a run of typing is one step, a run of deleting another, and every command (a line
move, a comment toggle, a replace-all, a rename, a code action) is one step of its own. A pause
of a second, a click or a cursor move ends a run. After undoing back to the saved text the tab is
clean again.

In the terminal editor, Cut and Copy also send the text to your terminal's clipboard (with the
OSC 52 escape sequence, where the terminal allows it), and a paste from the terminal (its own
paste key) is inserted as one edit, without auto-indentation or abbreviations. A paste stays one
paste when the terminal pauses in the middle of sending it; after five seconds of silence the text
received so far is pasted.

# Lines and Comments
%%%
tag := "line-commands"
%%%

: {kbd}[Cmd-/] — {cmd}[Toggle Line Comment]

  Comments or uncomments the cursor's line, or every line the selection touches, with the file's
  line comment: `--` in Lean, `#` in TOML, YAML, Python and shell files. JSON, Markdown and plain
  text have no line comment, so the lines are left alone and IDEiL says so. If every non-blank line
  is already commented, the comment marks are removed; otherwise the mark and a space are added at
  the smallest indentation, so the block stays aligned. In the terminal {kbd}[Ctrl-K Ctrl-C] and
  {kbd}[Ctrl-K Ctrl-U] do the same (in VS Code for Mac, whose keys the app follows, they add and
  remove a comment, which IDEiL does not have).

: {kbd}[Option-Shift-Down] — {cmd}[Duplicate Line]; {kbd}[Option-Shift-Up] — {cmd}[Copy Line Up]

  Copies the line (or the selected lines) below itself, the cursor going to the copy; Copy Line
  Up copies them above, the cursor staying on the upper copy. In the terminal {kbd}[Ctrl-D]
  duplicates.

: {kbd}[Cmd-\]] / {kbd}[Cmd-\[] — {cmd}[Indent Line] / {cmd}[Outdent Line]

  Indents the line or the selected lines by two spaces (a blank line inside a selection is left
  alone), or takes up to two spaces off each; the cursor moves with the text. In the terminal
  {kbd}[Tab] indents at the cursor.

: {kbd}[Option-Up] / {kbd}[Option-Down] — {cmd}[Move Line Up] / {cmd}[Move Line Down]

  Moves the line or the selected lines, keeping the selection.

Each of these is one undo step.

# Unicode Input
%%%
tag := "abbreviations"
%%%

Lean's notation is Unicode, and IDEiL has the same backslash abbreviations as the Lean extension
for VS Code (its table of more than a thousand entries). Type `\` and the abbreviation's name;
the text is replaced as soon as no longer name could follow, or when you type a space, {kbd}[Tab]
or {kbd}[Enter]:

:::table +header
* * You type
  * You get
* * `\to`, `\r`, `\->`
  * `→`
* * `\a`, `\b`, `\G`
  * `α`, `β`, `Γ`
* * `\N`, `\Z`, `\R`
  * `ℕ`, `ℤ`, `ℝ`
* * `\forall`, `\ex`, `\la`
  * `∀`, `∃`, `λ`
* * `\le`, `\ne`, `\sub`
  * `≤`, `≠`, `⊆`
* * `\<`, `\>`
  * `⟨`, `⟩`
* * `\x`, `\o`, `\circ`
  * `×`, `∘`, `∘`
* * `\_1`, `\^2`
  * `₁`, `²`
:::

A space or {kbd}[Enter] that completes an abbreviation is typed too; {kbd}[Tab] completes without
typing anything. {kbd}[Backspace] shortens the name, {kbd}[Esc] or a cursor move leaves the text
as typed, and `\\` gives a backslash. Some abbreviations place the cursor inside the result
(`\<>` gives `⟨⟩` with the cursor between the brackets).

Abbreviations work in Lean and Markdown files, in the editor only: the search box, the command
palette, Go to File and the other prompts take the text as typed, as in VS Code (see
{ref "find-in-files"}[Searching Files]). Inside a TeX formula of a comment or a Markdown
text the backslash starts a TeX command instead, so `$\alpha$` stays as you type it (see
{ref "math"}[Math Preview]). {cmd}[Toggle Unicode Abbreviations]
({menu}[View ▸ Unicode Abbreviations])
turns them off and on.

Characters that change how text reads without being seen are shown instead of hidden: a
bidirectional control (U+061C, U+200E, U+200F, U+202A to U+202E, U+2066 to U+2069), which reorders
the text after it, shows as `⇄`, and an invisible character (U+200B to U+200D, U+2060 to U+2064,
U+FEFF, the soft hyphen U+00AD, U+034F, the Hangul fillers U+115F, U+1160, U+3164 and U+FFA0,
U+17B4, U+17B5, U+180B to U+180F, the line and paragraph separators U+2028 and U+2029, the
deprecated format characters U+206A to U+206F, the variation selectors U+FE00 to U+FE0F and
U+E0100 to U+E01EF, and the tag characters U+E0000 to U+E007F) as `▯`, each in a cell of its own,
in the warning colour and, in the macOS app,
boxed. The cursor steps over a marker as over any character. A file that holds any gets one warning
in the Problems tab, at the first of them, with their number and the first one's name: such text can
read differently from what Lean reads. The same markers stand in for these characters wherever the
app shows a file name or another text it did not write: the tabs, the Explorer, the Problems tab,
the breadcrumbs, the title bar and the window's title, so a name holding U+202E cannot pass for
another name. A control character (U+0000 to U+001F, and DEL) shows as its picture from Unicode's
Control Pictures (`␇` for BEL, `␛` for ESC, `␡` for DEL), as VS Code draws them, in names, titles,
the editor and the terminal editor's cells; a tab character is a blank. Of the C1 controls (U+0080
to U+009F), the app's editor shows U+0085 as `�` (U+FFFD) and draws the others as its font does, as
VS Code's editor; the terminal editor shows every one as `�`, since written to a terminal a C1
control would be a control sequence. In the app's
file names, titles and every other text of its own chrome, and in the window's title, the spaces
other than the plain space that VS Code's invisible-character highlight boxes (U+00A0, U+2000 to
U+200A, U+202F, U+205F, U+3000) show as `␣`; the editor and the terminal editor show them as
blanks. A web tab's page path is
shown percent-decoded only when the decoded text holds none of these characters, nor a control
character or a soft hyphen; otherwise it is shown as encoded.

# Languages and Highlighting
%%%
tag := "languages"
%%%

IDEiL picks a file's language from its name: Lean 4 (`.lean`, {file}`lakefile.lean`), Markdown
(`.md`),
TOML (`.toml`, `lakefile.toml`), JSON (`.json`, {file}`lake-manifest.json`), YAML, Shell (`.sh`,
`.bash`,
`.zsh`), Python and Plain Text ({file}`lean-toolchain` and everything else). Each has its own syntax
colours; a Lean file's colours are refined by Lean itself (semantic highlighting) once it is
checked. Only Lean files have an engine.

The status bar, when it is shown, has the language at the right; a click on it, or
{cmd}[Change Language Mode]
({menu}[View ▸ Change Language Mode…]), switches the tab to another one. Markdown, TOML, Python,
shell and YAML files have an outline too (their headings, tables, functions and keys; see
{ref "outline"}[The Outline and Breadcrumbs]).
