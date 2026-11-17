/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Math Preview" =>
%%%
tag := "math"
htmlSplit := .never
%%%

Mathematical writing around a formalisation is full of TeX: docstrings that state a lemma the way
a paper does, module docs that explain the construction, Markdown notes, Verso chapters of a
blueprint. IDEiL shows those formulas typeset, in place, while you edit: you read a docstring's
`$\sum_{i<n} a_i \le C$` as mathematics, and the moment the cursor enters the formula its TeX
source is back, ready to edit.

The app typesets each formula itself, in KaTeX's fonts and with KaTeX's layout, in the same frame
that shows it: there is nothing to wait for and no network is used. The terminal editor shows a
Unicode approximation instead (`∑_(i<n) aᵢ ≤ C`). The preview is on by default.

# Where Math Is Recognised
%%%
tag := "math-syntax"
%%%

Math is recognised only in prose, never in code:

:::table +header
* * Where
  * Inline
  * Display
* * Lean comments `--` and `/- … -/`, docstrings `/-- … -/`, module docs `/-! … -/`
  * `$…$`, `\(…\)`, `` $`…` ``
  * `$$…$$`, `\[…\]`, `` $$`…` ``
* * Markdown files (`.md`), outside code spans and code blocks
  * `$…$`, `\(…\)`
  * `$$…$$`, `\[…\]`
* * Verso documents: the text after a file's `#doc … =>` line, outside code and `%%%` blocks
  * `` $`…` ``
  * `` $$`…` ``
:::

A few rules decide what counts:

* inline math stays on one line; display math may span several lines (in Markdown a blank line
  ends an unclosed display formula);
* an unclosed delimiter is just text, and `\$` is a literal dollar sign;
* a code span (`` `…` ``) or code block inside a comment holds no math, so `` `$x$` `` stays as
  typed;
* in Verso text a plain `$` is text: Verso writes math with its roles `` $`…` `` and `` $$`…` ``.

For example, this docstring shows its two formulas typeset, the second as a block below the line:

```
/-- The geometric series converges for $|x| < 1$:
$$\sum_{n=0}^\infty x^n = \frac{1}{1-x}.$$ -/
theorem geom_series (x : ℝ) (h : |x| < 1) : …
```

:::annotated IdeilManual.Figures.Shots.mathPreview
A module doc and two docstrings with the math preview: the display formula is typeset on its own
rows below its line.
:::

# Editing a Formula
%%%
tag := "math-editing"
%%%

A rendered formula takes the place of its source on the line, and a display formula gets rows of
its own below the line it ends on. The source comes back when:

* the cursor is inside the formula (click on it, or move into it with the arrow keys);
* the selection touches it;
* a diagnostic, or the current find match, touches it;
* the line is scrolled sideways so that the formula is cut at the edge.

Moving up or down onto a line with a formula keeps the cursor's column in the source, so the
cursor does not jump sideways when the source appears. {kbd}[Page Up] and {kbd}[Page Down] count
the display rows, so a page is still a screenful, and the scrollbar counts them too. A click on a
display block puts the cursor into its formula.

While you type inside a formula, the backslash starts a TeX command, not a Unicode abbreviation:
`\alpha` stays `\alpha`.

Rest the mouse on a rendered formula to see its source in a hover.

A formula cut by the right edge of the editor is drawn up to the `»` mark that shows the line goes
on; the partly shown row at the bottom of the editor shows its formulas too.

:::shot "math-source" "The cursor in the display formula: its TeX source shown"
With the cursor in the display formula, its TeX source is back on the line, ready to edit.
:::

# Errors
%%%
tag := "math-errors"
%%%

IDEiL accepts exactly the formulas KaTeX accepts. A formula it cannot typeset — a missing brace,
an unknown command — is shown in the editor as its source with a red wavy underline, and the hover
over it gives KaTeX's message. A display formula with an error shows the message on its block row,
as `KaTeX: …`. In the Markdown preview, hovers and the infoview, such a formula shows its source,
delimiters included, in the error colour and underlined. Fix the source and the formula renders as
soon as the cursor leaves it.

Looking at a formula costs a bounded amount, whatever it holds. A formula too large to draw is
shown the same way as one with an error, with IDEiL's reason in its hover and block row, for
example `IDEiL: formula too large to draw (1,100 em wide; at most 1,000)`. The limits:

- a size written in a formula is cut to 100 em (KaTeX's `maxSize`);
- at most 10,000 characters of source, and macros that expand to at most 20,000 tokens;
- arguments nested in each other read as at most 1,000,000 tokens in all (an argument inside ten
  others is read eleven times), and at most 1,000 levels of nesting;
- at most 1,000 em wide and 1,000 em high, and at most 10,000 parts (glyphs, rules and paths).

A display formula taller than 200 rows is cut there, in the editor's block rows, the Markdown
preview and the infoview. A hover draws formulas until it has drawn 32,768 drawing operations; the
formulas after that show their source. A very large path (a stretched delimiter, a root sign) may
appear a frame after its formula.

The supported mathematics is KaTeX's: most of LaTeX's (the AMS symbols and environments such as
`aligned`, `cases` and `pmatrix` included) but not text-mode LaTeX; for the details see
[KaTeX's list of supported functions](https://katex.org/docs/supported). Commands that would load
something (`\href`, `\includegraphics`) are not allowed. A character KaTeX's fonts do not have
(`‖`, `•`, another script inside `\text{…}`, an emoji) is drawn from the font macOS picks for it,
as a browser would.

# A Project's Own Macros
%%%
tag := "math-macros"
%%%

A blueprint usually defines TeX macros its formulas use, such as `\RR` for `\mathbb{R}`. In the app,
IDEiL reads the project's own definitions and typesets every formula with them, in the editor, the
Markdown preview, hovers and the infoview, as the blueprint's site does. It reads them where the
generated sites do:

- in a Verso blueprint, the `tex_prelude` commands of its Lean files (for example
  `tex_prelude r#"\newcommand{\Q}{\mathbb{Q}}"#` in `Contents/TeXPrelude.lean`);
- in a leanblueprint folder, the TeX files of `blueprint/src` and the files they `\input` from
  there, such as `macros/common.tex`.

`\newcommand`, `\renewcommand`, `\providecommand`, `\DeclareMathOperator`, `\def` and `\let` are
understood, in the order the files are read; a definition with an optional argument's default is
left out, as on the site. A later definition of a name replaces an earlier one. A macro takes the
arguments it declares, also those its body does not use (`\newcommand{\first}[2]{#1}` draws
`\first{a}{b}` as `a`). `\let\A\B` gives `\A` the meaning `\B` has at that point, so the
leanblueprint template's pair `\let\oldmathbb\mathbb` and `\let\mathbb\oldmathbb` leaves `\mathbb`
as
it was; a definition whose body is only its own name is ignored. One case differs from the site:
when a project lets a name stand for a KaTeX command and then redefines that command
(`\let\oldbb\mathbb` followed by `\renewcommand{\mathbb}…`), the editor cannot reach KaTeX's own
command through the copy, so it leaves the copy out, and a formula that uses `\oldbb` shows its
source in red. When you save a file, or come back to IDEiL from
another app, the definitions are read again, so a macro you add or change takes effect without a
restart. A formula that uses a macro nobody defines still shows its source in red
({ref "math-errors"}[Errors]).

The definitions are the project's text and are read with limits: only files inside the project
(a link that leads out of it is not followed), at most 2,000 definitions of at most 4,096
characters each, and at most 4 MiB of macro text in all. A macro whose expansion explodes is
rejected by the limits above, not laid out. In a folder in restricted mode
({ref "workspace-trust"}[Workspace Trust]) nothing is read: its formulas use only KaTeX's own macros
until you trust it.

# The Markdown Preview
%%%
tag := "markdown-math"
%%%

The Markdown preview ({ref "markdown"}[Markdown]) typesets the same formulas: inline math in the
text, and a paragraph that is one display formula as a block. An inline formula wider than the
preview breaks between its parts (after a relation such as `=` or an operator such as `+`), as in a
browser; a display formula wider than the preview starts at the left edge and is cut at the right
one. In the terminal the preview shows the Unicode approximation.

# Turning It On and Off
%%%
tag := "math-settings"
%%%

{cmd}[Lean: Toggle Math Preview] turns the preview off and on; the choice is saved as `mathPreview`
in the settings file ({ref "config-file"}[The Settings File]). For a single run,
`IDEIL_MATH_PREVIEW=on` or `off` in the environment overrides the saved choice without changing
it.

The formulas follow the theme and the zoom: a theme change or {kbd}[Cmd-=] draws them in the new
colours and size in the same frame. On a display at 1× (no Retina), an inline formula too tall to
stay legible in one line — a fraction, stacked scripts — keeps the Unicode approximation.

# Hovers and the Infoview
%%%
tag := "math-panes"
%%%

With the preview on, the app also typesets the formulas in hovers (a docstring's TeX) and in the
infoview's messages. An inline formula wider than the pane breaks between its parts, as in the
Markdown preview. The terminal shows them as written.
