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

READMEs, notes and design documents are Markdown files. IDEiL edits them with Markdown
highlighting, an outline of the headings, the Unicode abbreviations and the math preview. A
rendered preview sits beside the source. The preview follows the source while you type.

Press {kbd}[Cmd-Shift-V] ({cmd}[Markdown: Open Preview]) to open the preview of the active
Markdown file. The preview opens in a tab of its own, `Preview: README.md`. Press {kbd}[Cmd-K V]
({cmd}[Markdown: Open Preview to the Side]) to open the preview in the other editor group. Then
the source and the preview are side by side. Both commands are also in the context menu of the
Markdown file and in the menu of its tab.

:::annotated IdeilManual.Figures.Shots.markdownPreview
A README and its preview side by side. The formula is typeset in both.
:::

The preview shows these elements:

* headings and paragraphs
* lists, also nested lists
* block quotes and rules
* tables
* code blocks, with Lean code in the colors of Lean, and inline code
* emphasis and links.

The preview shows an image as `[image: …]` with its description. It typesets formulas as the
editor does (see {ref "markdown-math"}[the Markdown preview of the math chapter]).

: Updates

  The preview renders again when you do not type in the source for a moment. It also lays out
  the text again when its width changes.

: Folds

  Click a heading, or press {kbd}[Enter] on its row, to fold the section below the heading. The
  section ends at the next heading of the same or a higher level. Repeat the action to unfold the
  section.

: Links

  Click a link, or press {kbd}[Enter] on its row, to follow the link. IDEiL first decodes the
  percent escapes of the link. Thus `My%20Notes.md` opens `My Notes.md`. Then IDEiL does one of
  these:

  * A web or mail address opens in your browser or mail program.
  * A `#heading` link scrolls to that heading.
  * A relative link opens the file in IDEiL.

: The toolbar

  {menu}[Edit source] returns to the source tab. If you closed the source tab, the button opens it
  again. {menu}[Open to the side] moves the preview to the other group.

The preview is read-only and scrolls like any tab. Press {kbd}[Esc] to close the preview. If you
close the source, the preview stays with the last text that it showed.
