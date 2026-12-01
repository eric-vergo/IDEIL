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

The mathematical text around a formalization has much TeX in it. Examples are docstrings that state
a lemma as a paper does, and module docs that explain the construction. Markdown notes and the Verso
chapters of a blueprint are also examples. IDEiL shows these formulas typeset, in their place, while
you edit. For example, you read the `$\sum_{i<n} a_i \le C$` of a docstring as mathematics. When the
cursor goes into the formula, its TeX source comes back immediately and you can edit it.

The app typesets each formula itself, with the fonts and the layout of KaTeX, in the same frame
that shows it. Thus you do not wait, and IDEiL does not use the network. The terminal editor
shows a Unicode approximation instead (`∑_(i<n) aᵢ ≤ C`). The preview is on by default.

# Where Math Is Recognised
%%%
tag := "math-syntax"
%%%

IDEiL recognizes math only in prose, never in code:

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
* * Verso documents: the text after the `#doc … =>` line of a file, outside code and `%%%` blocks
  * `` $`…` ``
  * `` $$`…` ``
:::

These rules decide what is math:

* Inline math stays on one line. Display math can continue over more than one line. In Markdown, a
  blank line ends a display formula that has no closing delimiter.
* A delimiter without its closing delimiter is only text, and `\$` is a literal dollar sign.
* A code span (`` `…` ``) or a code block in a comment holds no math. Thus `` `$x$` `` stays as you
  typed it.
* In Verso text, a plain `$` is text. Verso writes math with its roles `` $`…` `` and `` $$`…` ``.

For example, this docstring shows its two formulas typeset. The second formula is a block below the
line:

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

A rendered formula replaces its source on the line. A display formula gets its own rows below the
line where it ends. The source comes back in these conditions:

* The cursor is in the formula. Click the formula, or move into it with the arrow keys.
* The selection touches the formula.
* A diagnostic, or the current find match, touches the formula.
* You scroll the line sideways, and the edge of the editor cuts the formula.

When you move up or down onto a line with a formula, the cursor keeps its column in the source.
Thus the cursor does not jump sideways when the source comes into view. {kbd}[Page Up] and
{kbd}[Page Down] count the display rows, so a page is still a full screen. The scrollbar also
counts these rows. A click on a display block puts the cursor into its formula.

While you type in a formula, the backslash starts a TeX command, not a Unicode abbreviation. Thus
`\alpha` stays `\alpha`.

Put the mouse pointer on a rendered formula to see its source in a hover.

If the right edge of the editor cuts a formula, IDEiL draws the formula up to the `»` mark. This
mark shows that the line continues. The row at the bottom of the editor that is partly shown also
shows its formulas.

:::shot "math-source" "The cursor in the display formula: its TeX source shown"
With the cursor in the display formula, its TeX source is back on the line, ready to edit.
:::

# Errors
%%%
tag := "math-errors"
%%%

IDEiL accepts exactly the formulas that KaTeX accepts. Some formulas cannot be typeset, for
example a formula with a missing brace or an unknown command. The editor shows such a formula as
its source with a red wavy underline. The hover over it gives the message of KaTeX. A display
formula with an error shows the message on its block row, as `KaTeX: …`.

In the Markdown preview,
in hovers and in the infoview, such a formula shows its source with its delimiters, in the error
color and underlined. Correct the source. The formula then renders when the cursor goes out of it.

The work to show a formula has a limit, whatever the formula holds. IDEiL shows a formula that is
too large to draw in the same way as a formula with an error. Its hover and its block row give the
reason of IDEiL, for example `IDEiL: formula too large to draw (1,100 em wide; at most 1,000)`.

These are the limits:

- IDEiL cuts a size written in a formula to 100 em (the `maxSize` of KaTeX).
- At most 10,000 characters of source, and macros that expand to at most 20,000 tokens.
- Arguments nested in other arguments count as at most 1,000,000 tokens in total. (IDEiL reads an
  argument in ten other arguments eleven times.) At most 1,000 levels of nesting.
- At most 1,000 em wide and 1,000 em high, and at most 10,000 parts (glyphs, rules and paths).

IDEiL cuts a display formula that is taller than 200 rows at that height. This applies to the block
rows of the editor, the Markdown preview and the infoview. A hover draws formulas until it has
32,768 drawing operations. The formulas after that show their source. It is possible that a very
large path (a stretched delimiter, a root sign) comes into view one frame after its formula.

The supported mathematics is that of KaTeX. This is most of LaTeX, with the AMS symbols and
environments such as `aligned`, `cases` and `pmatrix`, but not text-mode LaTeX. For the details,
see [KaTeX's list of supported functions](https://katex.org/docs/supported). IDEiL does not permit
commands that load something (`\href`, `\includegraphics`). Some characters are not in the fonts of
KaTeX, for example `‖`, `•`, a different script in `\text{…}`, or an emoji. IDEiL draws such a
character from the font that macOS selects for it, as a browser does.

# A Project's Own Macros
%%%
tag := "math-macros"
%%%

A blueprint usually defines TeX macros that its formulas use, such as `\RR` for `\mathbb{R}`. In
the app, IDEiL reads the definitions of the project itself. It typesets each formula with them in
the editor, the Markdown preview, hovers and the infoview, as the site of the blueprint does. It
reads the definitions from the same places as the generated sites:

- In a Verso blueprint, the `tex_prelude` commands of its Lean files (for example
  `tex_prelude r#"\newcommand{\Q}{\mathbb{Q}}"#` in `Contents/TeXPrelude.lean`).
- In a leanblueprint folder, the TeX files of `blueprint/src` and the files that they `\input` from
  there, such as `macros/common.tex`.

IDEiL understands `\newcommand`, `\renewcommand`, `\providecommand`, `\DeclareMathOperator`, `\def`
and `\let`, in the order in which it reads the files. Like the site, it ignores a definition that
gives a default for an optional argument. A later definition of a name replaces an earlier one. A
macro takes the arguments that it declares, also those that its body does not use. For example,
`\newcommand{\first}[2]{#1}` draws `\first{a}{b}` as `a`.

`\let\A\B` gives `\A` the meaning that `\B` has at that point. Thus the pair
`\let\oldmathbb\mathbb` and `\let\mathbb\oldmathbb` of the leanblueprint template leaves `\mathbb`
as it was. IDEiL ignores a definition whose body is only its own name.

One case is different from the site. A project can let a name stand for a KaTeX command and then
define that command again (`\let\oldbb\mathbb` followed by `\renewcommand{\mathbb}…`). The editor
cannot reach the command of KaTeX itself through the copy. Thus it ignores the copy, and a formula
that uses `\oldbb` shows its source in red.

IDEiL reads the definitions again when you save a file or when you go back to IDEiL from a
different app. Thus a macro that you add or change has an effect without a restart. A formula that
uses a macro that nobody defines still shows its source in red ({ref "math-errors"}[Errors]).

The definitions are text of the project, and IDEiL reads them with these limits:

- only files in the project (IDEiL does not follow a link that goes out of it)
- at most 2,000 definitions, each of at most 4,096 characters
- at most 4 MiB of macro text in total.

If the expansion of a macro becomes too large, the limits above refuse it, and IDEiL does not lay
it out. In a folder in restricted mode ({ref "workspace-trust"}[Workspace Trust]), IDEiL reads
nothing. Its formulas use only the macros of KaTeX itself until you trust the folder.

# The Markdown Preview
%%%
tag := "markdown-math"
%%%

The Markdown preview ({ref "markdown"}[Markdown]) typesets the same formulas. It shows inline math
in the text, and it shows a paragraph that is one display formula as a block. If an inline formula
is wider than the preview, it breaks between its parts, as in a browser. For example, it breaks
after a relation such as `=` or an operator such as `+`. A display formula that is wider than the
preview starts at the left edge, and the right edge cuts it. In the terminal, the preview shows the
Unicode approximation.

# Turning It On and Off
%%%
tag := "math-settings"
%%%

{cmd}[Lean: Toggle Math Preview] sets the preview to off and on. IDEiL saves the choice as
`mathPreview` in the settings file ({ref "config-file"}[The Settings File]). For one run,
`IDEIL_MATH_PREVIEW=on` or `off` in the environment overrides the saved choice. It does not change
the saved choice.

The formulas follow the theme and the zoom. After a theme change or {kbd}[Cmd-=], IDEiL draws them
in the new colors and size in the same frame. On a display at 1× (not Retina), some inline formulas
are too tall to stay legible in one line. Examples are a fraction or stacked scripts. Such a
formula keeps the Unicode approximation.

# Hovers and the Infoview
%%%
tag := "math-panes"
%%%

When the preview is on, the app also typesets the formulas in hovers (the TeX of a docstring) and
in the messages of the infoview. If an inline formula is wider than the pane, it breaks between
its parts, as in the Markdown preview. The terminal shows the formulas as they are written.
