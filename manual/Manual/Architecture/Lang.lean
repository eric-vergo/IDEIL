/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Lang.Lang
import Ideil.Lang.Chars
import Ideil.Lang.Lex
import Ideil.Lang.LeanTokens
import Ideil.Lang.Toml
import Ideil.Lang.Scan
import Ideil.Lang.ScanUtil
import Ideil.Lang.MarkdownLex
import Ideil.Lang.TomlLex
import Ideil.Lang.JsonLex
import Ideil.Lang.YamlLex
import Ideil.Lang.ShellLex
import Ideil.Lang.PythonLex
import Ideil.Lang.LeanDecl
import Ideil.Lang.MathScan
import Ideil.Lang.TexUnicode

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Languages and Lexers" =>
%%%
tag := "arch-lang"
htmlSplit := .never
%%%

`Ideil.Lang` reads source text without an engine. It does these tasks:

* It finds the language of a document from its file name.
* It highlights Lean and six other languages.
* It recognizes the head of a Lean declaration.
* It finds the TeX formulas in comments and Markdown.
* It gives an approximation of a formula in Unicode.

All of this layer is pure, and none of it imports the `Lean` namespace. Thus the view, the
scripted-GUI tests and other programs can use it without a Lean environment. The engines make
some of this better later. Semantic tokens change the color of identifiers, and the outline of the
engine replaces the syntactic outline. But the editor never waits for the engines: it highlights a
file on the first frame.

# Languages
%%%
tag := "arch-lang-lang"
%%%

{name}`Ideil.Lang.Lang` is the closed list of the languages that IDEiL knows: Lean, Markdown, TOML,
JSON, YAML, shell, Python and plain text. {name}`Ideil.Lang.Lang.ofPath` selects one from the
lowercased extension. The files of Lake have explicit names: {file}`lakefile.lean` is Lean,
`lakefile.toml` is TOML, {file}`lake-manifest.json` is JSON and {file}`lean-toolchain` is plain
text. The language sets these properties:

* {name}`Ideil.Lang.Lang.hasEngine`: only Lean has an engine.
* {name}`Ideil.Lang.Lang.abbrevs`: Lean and Markdown accept `\alpha`.
* {name}`Ideil.Lang.Lang.commentPrefix`: the line comment that Toggle Line Comment uses, if there
  is one.
* {name}`Ideil.Lang.Lang.isProjectConfig`: a save of one of the files of Lake changes the search
  path of the engine.

# The Line-Scanner Model
%%%
tag := "arch-lang-model"
%%%

Each highlighter in IDEiL has the same shape. It is a function with two inputs: the *state at the
start of a line* and the text of the line. It gives the *spans* of the line and the state at its
end.

```
  state₀ ──▶ scanLine ──▶ state₁ ──▶ scanLine ──▶ state₂ ──▶ …
                │                       │
             spans of               spans of
              line 0                 line 1
```

A {name}`Ideil.Lang.Lex.Span` is a half-open range of codepoint columns and a
{name}`Ideil.Lang.Lex.Kind` (`comment`, `docComment`, `string`, `number`, `keyword`, `ident`,
`symbol`, …). The spans of a line are sorted and do not overlap. A column that no span covers is
plain text. The state is all that the language must take from one line to the next. For Lean, the
state can hold these items:

* an open block comment and its nesting depth
* a string, with the brace depth of an interpolation hole in it
* a raw string and its number of `#`s
* an attribute `@[…]` across lines, with its bracket depth. A block comment opened in the brackets
  also keeps this depth, so that the lexer can go back to it when the comment closes.

The model exists for the editor. A line uses only the state at its start. Thus
the editor keeps one state for each line ({name}`Ideil.Lang.Lex.LexCache` for Lean,
{name}`Ideil.Lang.Scan.Cache` for any language), and lexes only the rows that it will draw.

After an edit, {name}`Ideil.Lang.Lex.LexCache.rescanN` lexes again from the first changed line. It
stops when the new end state of a line is equal to the state already stored for the next line. After
that line, nothing can be different. Thus a typed character in a definition causes one line to be
lexed again.

A new block comment causes the lexer to read again up to the line that closes the comment.
`insertLines` and `deleteLines` splice the cache when lines are added or removed. Thus the states of
the unchanged lines below stay.

```lean (name := langCacheEx)
open Ideil.Lang in
#eval
  let lines := #["/- a", "b -/ def x := 1", "c"]
  (Lex.LexCache.build lines).starts.map fun
    | .normal => "code"
    | .blockComment d _ => s!"in a comment, depth {d}"
    | _ => "other"
```

```leanOutput langCacheEx
#["code", "in a comment, depth 1", "code", "code"]
```

{name}`Ideil.Lang.Scan.scanLine` sends the line to the scanner of the language with the state that
it holds. {name}`Ideil.Lang.Scan.LineState` is the sum of the states of the languages. All scanners
use the same small helpers for character arrays ({api}`Ideil.Lang.Chars`).
{api}`Ideil.Lang.ScanUtil` exports these helpers again, with some more.

A line of {name}`Ideil.Core.Text.tokenLimit` codepoints or more is not scanned. Each `scanLine`
returns no spans and its state without change. The `scanLine` and `inMathAt` of the math scanner
do the same. Thus the colors of a very long line cost nothing.

# The Lean Lexer
%%%
tag := "arch-lang-lex"
%%%

{name}`Ideil.Lang.Lex.scanLine` lexes one line of Lean 4. It recognizes these items:

* line, block and doc comments. Block comments nest, as in Lean.
* string literals with their escapes
* interpolated strings (`s!"…{x}…"`). The lexer lexes the code in a hole as code, and the braces
  get the `interp` kind.
* raw strings `r#"…"#`, character literals, numbers and `#`-commands
* attributes. A comment in the brackets gets its own `comment` or `docComment` span. An example is
  the docstring of `@[blueprint (statement := /-- … -/)]`. String literals there do not count for
  the brackets.
* the words `sorry`, `admit` and `stop`, and a static list of keywords.

Identifiers follow the rules of Lean. {name}`Ideil.Lang.Lex.isIdFirst` and
{name}`Ideil.Lang.Lex.isIdRest` are copies of the definitions of the Lean 4.36.0 toolchain. They
accept letter-like symbols, Greek letters other than `λ Π Σ`, Latin-1 and Latin Extended-A letters,
and subscripts. The copies are here so that the lexer does not import `Lean`.

The lexer colors each line and never refuses one. A reader that must not guess uses
{name}`Ideil.Lang.LeanTokens.tokens?` instead. It gives the tokens of the code of a whole file,
each with the number of brackets that are open around it and its column. The text of comments, of
string literals (plain, raw and interpolated, with the code in their holes) and of character
literals is not among the tokens. It gives no tokens at all when it cannot tell code from text
with confidence: a comment or a string does not close, the brackets do not match, or a string
after an identifier ends at a different place if it is an interpolated string. The reader of a
project's {file}`lakefile.lean` ({api}`Ideil.Project.DefaultTarget`) is its caller.

{name}`Ideil.Lang.Toml.read?` is the same kind of reader for TOML: it gives the root table of a
`lakefile.toml` as the Lake of the toolchain builds it. It decodes strings and their escapes, quoted
and dotted keys, multi-line strings, arrays and inline tables, and it follows the rules of Lake
for keys and tables that a file defines two times. It gives no table for a text that Lake refuses.
It also gives no table for a number other than a plain decimal integer, a float, a date-time,
arrays and inline tables nested more than 64 deep, a key of more than 64 parts, and more than
10,000 keys ({name}`Ideil.Lang.Toml.maxDepth`, {name}`Ideil.Lang.Toml.maxKeyParts`,
{name}`Ideil.Lang.Toml.maxKeys`). With these limits, its time is proportional to the length of the
text. A test runs the TOML reader of Lake on random documents and compares the two tables.

```lean (name := langLexEx)
open Ideil.Lang in
#eval do
  let line := "theorem foo : 1 = 1 := rfl -- by defn"
  let spans : Array Lex.Span :=
    (Lex.scanLine .normal line).1
  for s in spans.toList do
    let s : Lex.Span := s
    let k := (reprStr s.kind).splitOn "." |>.getLast!
    let text := (line.toList.drop s.start).take
      (s.stop - s.start)
    unless k == "symbol" do
      IO.println s!"{String.ofList text}: {k}"
```

```leanOutput langLexEx
theorem: keyword
foo: ident
1: number
1: number
rfl: ident
-- by defn: comment
```

The keyword list is static on purpose: for the lexer, tactic names are not keywords. Only the
elaborator can tell a tactic from an identifier, and the *semantic tokens* of the engine do this.
{name}`Ideil.Lang.Lex.overlay` puts these tokens over the spans of the lexer. A token changes the
color of its range only where the lexer found an identifier, keyword, symbol or plain text. Thus a
semantic token can never make a comment or a string look like code.

The editor keeps the tokens of a line only while the text of that line does not change. Thus IDEiL
never draws a stale answer of the engine over edited text.

# Other Languages
%%%
tag := "arch-lang-others"
%%%

Each of the other scanners is a module of about a hundred lines. Each scanner gives the same span
kinds, so that one theme gives colors to all of them:

: Markdown ({api}`Ideil.Lang.MarkdownLex`)

  Headings, emphasis, code spans, links, block quotes, list markers, rules and HTML tags. Fenced
  blocks keep their info string. The Lean lexer lexes a block marked `lean`, and the Markdown state
  holds the Lean state. The inline tokenizer is also available as values
  ({name}`Ideil.Lang.MarkdownLex.inlines`), and the Markdown preview renders from it. Thus the
  highlighting and the preview agree on what is bold, code or a link.

  The tokenizer is linear in the line. Each search for a closing delimiter goes through tables
  made one time for each line:

  * {name}`Ideil.Lang.MarkdownLex.closers` for the `]` and `)` of a link, in one stack pass
  * {name}`Ideil.Lang.MarkdownLex.emphClosers` for each emphasis delimiter, filled from the end of
    the line
  * {name}`Ideil.Lang.MarkdownLex.tickRuns` for code spans: the backtick runs by length, with a
    forward cursor for each length.

  The `<` characters of a line share one search for `>`. The fuzz target `markdown-inline` compares
  the tokenizer with the direct scan, which is its definition.

: TOML, YAML, JSON, shell, Python

  * {api}`Ideil.Lang.TomlLex`: tables, keys, and multi-line strings kept across lines.
  * {api}`Ideil.Lang.YamlLex`: keys, and block scalars kept while lines have a deeper indent.
  * {api}`Ideil.Lang.JsonLex`: object keys separate from other strings. It has no state.
  * {api}`Ideil.Lang.ShellLex`: variables, also in double quotes. It has no state.
  * {api}`Ideil.Lang.PythonLex`: triple-quoted strings kept across lines, decorators, and the names
    after `def` and `class`.

To add a language, add these items:

* one scanner module
* one constructor in {name}`Ideil.Lang.Lang` and in {name}`Ideil.Lang.Scan.LineState`
* one arm of {name}`Ideil.Lang.Scan.scanLine`.

# Declaration Heads
%%%
tag := "arch-lang-decl"
%%%

Three features must know which lines start a Lean declaration, without a question to an engine.
They are Go to Symbol in the search of the project, the sorry tracker, and the syntactic outline.
They share {api}`Ideil.Lang.LeanDecl`, which holds these items:

* the declaration keywords ({name}`Ideil.Lang.LeanDecl.declKeywords`). These are the keywords of
  Lean, and also `lemma` and `irreducible_def` of Mathlib.
* the modifiers that can come before them
* {name}`Ideil.Lang.LeanDecl.head?`, which reads a line as those features expect.

`head?` skips attributes (also across more than one word) and modifiers. It reads
`class inductive` as one keyword and skips the priority of an instance. It cuts the declared name
at its universe list, binders or type.

```lean (name := langDeclEx)
open Ideil.Lang in
#eval
  [ "@[simp] private theorem foo.bar {α} : p",
    "instance (priority := low) : Foo Nat where",
    "  exact rfl" ].map LeanDecl.head?
```

```leanOutput langDeclEx
[some ("theorem", some "foo.bar"), some ("instance", none), none]
```

Syntax highlighting does not use this table. It has its own, larger keyword list.

# Math in Comments and Markdown
%%%
tag := "arch-lang-math"
%%%

IDEiL can show the TeX formulas of docstrings, comments and Markdown as rendered mathematics.
{api}`Ideil.Lang.MathScan` finds where those formulas are. The rendering itself is part of the view
and of the GUI shell. The rules depend on the kind of text
({name}`Ideil.Lang.MathScan.DocLang`):

: Lean files

  Only in comments, doc comments and module docs, never in strings or code. These are the
  `comment` and `docComment` spans of the Lean lexer, and this includes the spans in the brackets
  of an attribute. The delimiters are `$…$`, `$$…$$`, `\(…\)`, `\[…\]` and the Verso roles
  `` $`…` `` and `` $$`…` ``. Markdown code spans and fenced blocks in a comment hold no math.

: Markdown files

  Outside code spans and fences, with `$…$`, `$$…$$`, `\(…\)` and `\[…\]`. A blank line ends an
  open display block.

: Verso text

  The lines of a Lean file after its `#doc … =>` line. Only the two roles count, because a plain
  `$` is text in Verso. The roles count outside code spans, fences and `%%%` metadata blocks.

`\$` is an escape, and a delimiter that is not closed is not a formula. A closing `$` must not come
after a blank or before a digit. Thus prose such as "costs $5 and $10" holds no formula. Inline
forms stay on one line. Display forms can go across lines.

The state of the scanner ({name}`Ideil.Lang.MathScan.MState`) takes the open block, the fence and
the Verso flags from line to line, exactly like a lexer state. A
{name}`Ideil.Lang.MathScan.MathSpan` records the columns of the full formula and of its TeX body
separately. Thus the view can hide the delimiters and still map each column back to the source.

```lean (name := langMathEx)
open Ideil.Lang in
#eval
  let lines := #["-- the area is $\\pi r^2$",
                 "def s := \"$1 and $2\""]
  (MathScan.scanLines .lean lines).map (·.map (·.tex))
```

```leanOutput langMathEx
#[#["\\pi r^2"], #[]]
```

Two parts of the editor depend on these rules:

* The {name}`Ideil.Lang.MathScan.Cache` of each document is updated from the lexer states of the
  highlighter. It becomes invalid from the first changed line, as the lexer caches do.
* {name}`Ideil.Lang.MathScan.inMathAt` answers if text typed at a column is in a formula. This
  includes a formula that you still type, with an opener and no closer yet. With the math preview
  on, a backslash typed there is TeX, not the start of a Unicode abbreviation. Thus `$\alpha$`
  stays `\alpha` for KaTeX.

# TeX as Unicode
%%%
tag := "arch-lang-tex"
%%%

{name}`Ideil.Lang.TexUnicode.approx` changes a formula into one line of Unicode text. The terminal
editor shows inline math this way. The GUI also shows an inline formula this way when the formula
is too tall to read in its row on a 1× display. It is an approximation by design. It uses these
rules:

* It first uses a table of TeX commands, for example `\to` → `→` and `\ldots` → `…`. Function
  names such as `\sin` stay as words, and spacing commands become a space.
* For each other command made of letters, it uses the Lean input abbreviations. Thus it understands
  all that a Lean user can type with a backslash. An unknown command stays as `\cmd`.
* Superscripts and subscripts become Unicode script characters when each character has one. If
  not, they become `^(…)` / `_(…)`.
* `\frac`, `\sqrt` (with an index), `\binom` and `\pmod` have one-line forms.
* Accents are precomposed where Unicode has the letter.
* `\mathbb` and `\mathcal` map to the double-struck and script letters.

```lean (name := langTexEx)
open Ideil.Lang in
#eval
  ["\\frac{a}{b} \\le \\sqrt{x}", "x^2 + y_{ij}",
   "\\forall \\epsilon > 0, \\mathbb{R}"].map
    TexUnicode.approx
```

```leanOutput langTexEx
["a⁄b ≤ √x", "x² + yᵢⱼ", "∀ ϵ > 0, ℝ"]
```

{api}`Ideil.Lang.TexUnicode` takes its fallback table from {api}`Ideil.Lang.AbbrevTable`. These
are the Lean input abbreviations, which the `\alpha` → `α` input of the editor also uses.

# Outlines Without an Engine
%%%
tag := "arch-lang-outline"
%%%

IDEiL calculates the outline and the breadcrumbs of a file syntactically when the file opens. For a
Lean file, the answer of the engine replaces them when it arrives. The scanners are part of the user
interface:

* {api}`Ideil.UI.Outline` for Markdown headings, TOML tables, Python, shell and YAML
* {api}`Ideil.UI.OutlineLean` for the namespaces, sections and declarations of Lean. It uses
  {api}`Ideil.Lang.LeanDecl`, and it copies the symbol kinds of the language server so that the
  icons agree.

The chapters of the {ref "arch-ui"}[user interface] tell about them.

# Testing
%%%
tag := "arch-lang-tests"
%%%

These suites do tests of the languages layer:

* The unit suite has the cases of the Lean lexer. These are comments, nested and across lines, each
  string form, interpolation holes, attributes across lines, and identifiers with subscripts and
  letter-like symbols. It also tests the convergence of the cache. It counts how many lines an
  edit, an opened block comment and a closed block comment cause to be lexed again, and tests the
  splices.
* {file}`LeanTests/AttrMath.lean` has the comments in attributes: their spans, the state across
  lines, the math scanner and the rendered formulas of the stub GUI on them. It also has properties
  of the lexer over random lines from each start state. The spans are in bounds, not empty, ordered
  and disjoint. An edit lexed again through the cache gives the states of a new build.
* {file}`LeanTests/PerTypeLanguages.lean` covers the language table and the six other scanners.
* {file}`LeanTests/MathPreviewModel.lean` holds a table of math cases for Lean, Markdown and Verso
  text. The cases are each delimiter, escapes, `$` in strings and code, code spans, fences,
  multi-line display blocks, and text typed into a formula. The suite also runs the scanner over the
  fixture files in {file}`tests/fixtures/math/`, and holds a table of TeX approximations.
* The shared-helpers suite ({file}`LeanTests/SharedHelpers.lean`) fixes the declaration heads. It
  runs Go to Symbol, the sorry tracker and the outline over the same lines. The tests of the sorry
  tracker also fix them.

# Modules
%%%
tag := "arch-lang-modules"
%%%

: {api}`Ideil.Lang.Lang`

  The language list and the properties of each language.

: {api}`Ideil.Lang.Lex`

  The Lean lexer, its cache for each line, the semantic overlay.

: {api}`Ideil.Lang.LeanTokens`

  The tokens of the code of a Lean file, for a reader that must not guess.

: {api}`Ideil.Lang.Toml`

  The root table of a TOML document as Lake reads it, for a reader that must not guess.

: {api}`Ideil.Lang.Scan`, {api}`Ideil.Lang.Chars`, {api}`Ideil.Lang.ScanUtil`

  The dispatch and cache for each language. The character helpers that all scanners share.

: {api}`Ideil.Lang.MarkdownLex`, {api}`Ideil.Lang.TomlLex`, {api}`Ideil.Lang.YamlLex`,
{api}`Ideil.Lang.JsonLex`,
  {api}`Ideil.Lang.ShellLex`, {api}`Ideil.Lang.PythonLex`

  The line scanners of the other languages.

: {api}`Ideil.Lang.LeanDecl`

  Declaration keywords, modifiers, and the declaration head of a line.

: {api}`Ideil.Lang.MathScan`, {api}`Ideil.Lang.TexUnicode`

  Where the formulas are. Their one-line Unicode approximation.

: {api}`Ideil.Lang.AbbrevTable`

  The Lean input abbreviations, generated from the Lean extension of VS Code
  ({ref "arch-edit-abbrev"}[Unicode Abbreviations]).
