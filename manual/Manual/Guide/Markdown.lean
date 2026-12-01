/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Markdown" =>
%%%
tag := "markdown"
htmlSplit := .never
%%%

READMEs, notes and design documents are Markdown, and IDEiL edits them with Markdown's
highlighting, an outline of the headings, the Unicode abbreviations and the math preview. A
rendered preview sits beside the source and follows it as you type.

{kbd}[Cmd-Shift-V] ({cmd}[Markdown: Open Preview]) opens the preview of the active Markdown file
in a tab of its own, `Preview: README.md`; {kbd}[Cmd-K V]
({cmd}[Markdown: Open Preview to the Side]) opens it in the other editor group, so source and
preview are side by side. Both are also in the Markdown file's context menu and in its tab's
menu.

:::annotated IdeilManual.Figures.Shots.markdownPreview
A README and its preview side by side; the formula is typeset in both.
:::

The preview shows headings, paragraphs, lists (nested too), block quotes, rules, tables, code
blocks (Lean code with Lean's colours) and inline code, emphasis and links; an image is shown as
`[image: …]` with its description. Formulas are typeset as in the editor (see
{ref "markdown-math"}[the Markdown preview of the math chapter]).

: Following the source

  A moment after you stop typing in the source, the preview renders again; it also re-flows when
  its width changes.

: Folding

  A click on a heading (or {kbd}[Enter] on its row) folds the section below it, up to the next
  heading of the same or a higher level; again unfolds it.

: Links

  A click on a link (or {kbd}[Enter] on its row) follows it: a web or mail address opens in your
  browser or mail program, a `#heading` link scrolls to that heading, and a relative link opens
  the file in IDEiL. A link's percent escapes are decoded first, so `My%20Notes.md` opens
  `My Notes.md`.

: The toolbar

  {menu}[Edit source] goes back to the source tab (opening it again if you closed it) and
  {menu}[Open to the side] moves the preview into the other group.

The preview is read-only and scrolls like any tab; {kbd}[Esc] closes it. Closing the source keeps
the preview with the last text it showed.
