/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Lang.Lang
import Ideil.Lang.Chars
import Ideil.Lang.Lex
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

`Ideil.Lang` reads source text without an engine: it tells a document's language from its file
name, highlights Lean and six other languages, recognises the head of a Lean declaration, finds
the TeX formulas in comments and Markdown, and approximates a formula in Unicode. Everything here
is pure and none of it imports the `Lean` namespace, so the view, the scripted-GUI tests and other
programs can use it without loading a Lean environment. The engines refine some of it later —
semantic tokens recolour identifiers, the engine's outline replaces the syntactic one — but the
editor never waits for them: a file is highlighted on the first frame.

# Languages
%%%
tag := "arch-lang-lang"
%%%

{name}`Ideil.Lang.Lang` is the closed list of languages IDEiL knows: Lean, Markdown, TOML, JSON,
YAML, shell, Python and plain text. {name}`Ideil.Lang.Lang.ofPath` picks one from the lowercased
extension, with Lake's own files named explicitly ({file}`lakefile.lean` is Lean, `lakefile.toml`
TOML,
{file}`lake-manifest.json` JSON, {file}`lean-toolchain` plain text). The language decides the rest:
{name}`Ideil.Lang.Lang.hasEngine` (only Lean has one), {name}`Ideil.Lang.Lang.abbrevs` (Lean and
Markdown accept `\alpha`), {name}`Ideil.Lang.Lang.commentPrefix` (the line comment Toggle Line
Comment uses, if any) and {name}`Ideil.Lang.Lang.isProjectConfig` (saving one of Lake's files
changes the engine's search path).

# The Line-Scanner Model
%%%
tag := "arch-lang-model"
%%%

Every highlighter in IDEiL has the same shape: a function from the *state at the start of a line*
and the line's text to the line's *spans* and the state at its end.

```
  state₀ ──▶ scanLine ──▶ state₁ ──▶ scanLine ──▶ state₂ ──▶ …
                │                       │
             spans of               spans of
              line 0                 line 1
```

A {name}`Ideil.Lang.Lex.Span` is a half-open range of codepoint columns and a
{name}`Ideil.Lang.Lex.Kind` (`comment`, `docComment`, `string`, `number`, `keyword`, `ident`,
`symbol`, …); the spans of a line are sorted and do not overlap, and a column no span covers is
plain text. The state is whatever the language must carry from one line to the next: for Lean, an
open block comment and its nesting depth, a string (with the brace depth of an interpolation hole
inside it), a raw string and its number of `#`s, an attribute `@[…]` spread over lines (with its
bracket depth, which a block comment opened inside the brackets also keeps, to go back to when it
closes).

The model exists for the editor's sake. Because the state at the start of each line is all a line
needs, the editor keeps one state per line ({name}`Ideil.Lang.Lex.LexCache` for Lean,
{name}`Ideil.Lang.Scan.Cache` for any language) and lexes only the rows it is about to draw. After
an edit, {name}`Ideil.Lang.Lex.LexCache.rescanN` re-lexes from the first changed line and stops as
soon as a line's new end state equals the state already stored for the next line: from there on
nothing can differ. Typing a character inside a definition re-lexes one line; opening a block
comment re-lexes up to the line that closes it. `insertLines` and `deleteLines` splice the cache
when lines are added or removed, so the states of the unchanged lines below are kept.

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

{name}`Ideil.Lang.Scan.scanLine` dispatches to the language's scanner with its carried state
({name}`Ideil.Lang.Scan.LineState` is the sum of the languages' states), and every scanner
reuses the same small character-array helpers ({api}`Ideil.Lang.Chars`, re-exported with a few more
by {api}`Ideil.Lang.ScanUtil`). A line of {name}`Ideil.Core.Text.tokenLimit` codepoints or more is
not scanned: every `scanLine` returns no spans and its state unchanged, and so do the math scanner's
`scanLine` and `inMathAt`, so a very long line costs nothing to colour.

# The Lean Lexer
%%%
tag := "arch-lang-lex"
%%%

{name}`Ideil.Lang.Lex.scanLine` lexes one line of Lean 4. It recognises line, block and doc
comments (block comments nest, as in Lean), string literals with their escapes, interpolated
strings (`s!"…{x}…"` — the code inside a hole is lexed as code, and the braces get the `interp`
kind), raw strings `r#"…"#`, character literals, numbers, `#`-commands, attributes (a comment
inside the brackets, such as the docstring of `@[blueprint (statement := /-- … -/)]`, gets its own
`comment` or `docComment` span, and string literals there do not count for the brackets), the words
`sorry`, `admit` and `stop`, and a static list of keywords. Identifiers follow Lean's own rules:
{name}`Ideil.Lang.Lex.isIdFirst` and {name}`Ideil.Lang.Lex.isIdRest` are copies of the 4.35
toolchain's definitions (letter-like symbols, Greek but `λ Π Σ`, Latin-1 and Latin Extended-A
letters, subscripts), kept here so the lexer needs no `Lean` import.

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

The keyword list is deliberately static: tactic names are not keywords to the lexer. Telling a
tactic from an identifier needs the elaborator, and the engine's *semantic tokens* do that.
{name}`Ideil.Lang.Lex.overlay` lays them over the lexer's spans: a token recolours its range only
where the lexer said identifier, keyword, symbol or plain text, so a semantic token can never
make a comment or a string look like code. The editor keeps each line's tokens only while that
line's text is unchanged, so a stale answer from the engine is never drawn over edited text.

# Other Languages
%%%
tag := "arch-lang-others"
%%%

Each of the other scanners is a module of a hundred lines or so, emitting the same span kinds so
that one theme colours them all:

: Markdown ({api}`Ideil.Lang.MarkdownLex`)

  Headings, emphasis, code spans, links, block quotes, list markers, rules and HTML tags. Fenced
  blocks carry their info string, and a block marked `lean` is lexed with the Lean lexer, its state
  carried inside the Markdown state. The inline tokenizer is also exposed as values
  ({name}`Ideil.Lang.MarkdownLex.inlines`), and the Markdown preview renders from it, so the
  highlighting and the preview agree on what is bold, code or a link. It is linear in the line:
  every search for a closing delimiter goes through tables made once per line
  ({name}`Ideil.Lang.MarkdownLex.closers` for a link's `]` and `)` in one stack pass,
  {name}`Ideil.Lang.MarkdownLex.emphClosers` per emphasis delimiter, filled from the line's end,
  {name}`Ideil.Lang.MarkdownLex.tickRuns` for code spans, the backtick runs by length with a forward
  cursor per length), and one search for `>` is shared by a line's `<`. The fuzz target
  `markdown-inline` compares it with the direct scan as its definition.

: TOML, YAML, JSON, shell, Python

  {api}`Ideil.Lang.TomlLex` (tables, keys, multi-line strings carried across lines),
  {api}`Ideil.Lang.YamlLex` (keys, block scalars carried while lines are indented deeper),
  {api}`Ideil.Lang.JsonLex` (object keys apart from other strings; stateless),
  {api}`Ideil.Lang.ShellLex` (variables, also inside double quotes; stateless),
  {api}`Ideil.Lang.PythonLex`
  (triple-quoted strings carried across lines, decorators, the names after
  `def` and `class`).

Adding a language means one scanner module, one constructor in {name}`Ideil.Lang.Lang` and in
{name}`Ideil.Lang.Scan.LineState`, and one arm of {name}`Ideil.Lang.Scan.scanLine`.

# Declaration Heads
%%%
tag := "arch-lang-decl"
%%%

Three features need to know which lines start a Lean declaration without asking an engine: Go to
Symbol in the project search, the sorry tracker, and the syntactic outline. They share
{api}`Ideil.Lang.LeanDecl`: the declaration keywords
({name}`Ideil.Lang.LeanDecl.declKeywords`, Lean's
own plus Mathlib's `lemma` and `irreducible_def`), the modifiers that may precede them, and
{name}`Ideil.Lang.LeanDecl.head?`, which reads a line the way those features expect: attributes
(also spread over several words) and modifiers skipped, `class inductive` as one keyword, an
instance's priority skipped, and the declared name cut at its universe list, binders or type.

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

Syntax highlighting does not use this table; it has its own, larger keyword list.

# Math in Comments and Markdown
%%%
tag := "arch-lang-math"
%%%

IDEiL can show the TeX formulas of docstrings, comments and Markdown as rendered mathematics.
{api}`Ideil.Lang.MathScan` decides where those formulas are; the rendering itself belongs to the
view
and the GUI shell. The rules depend on the kind of text ({name}`Ideil.Lang.MathScan.DocLang`):

: Lean files

  Only inside comments, doc comments and module docs — the Lean lexer's `comment` and
  `docComment` spans, those inside an attribute's brackets included — never in strings or code.
  The delimiters are `$…$`, `$$…$$`, `\(…\)`, `\[…\]` and Verso's roles `` $`…` `` and
  `` $$`…` ``. Markdown code spans and fenced blocks inside a comment hold no math.

: Markdown files

  Outside code spans and fences, with `$…$`, `$$…$$`, `\(…\)` and `\[…\]`; a blank line ends an
  open display block.

: Verso text

  The lines of a Lean file after its `#doc … =>` line: the two roles only (a plain `$` is text in
  Verso), outside code spans, fences and `%%%` metadata blocks.

`\$` is an escape, and an unclosed delimiter is not a formula. A closing `$` must not follow a
blank or precede a digit, so prose such as "costs $5 and $10" holds no formula. Inline forms stay
on one line; display forms may span lines, and the scanner's state
({name}`Ideil.Lang.MathScan.MState`) carries the open block, the fence and the Verso flags from
line to line, exactly like a lexer state. A {name}`Ideil.Lang.MathScan.MathSpan` records the
columns of the whole formula and of its TeX body separately, so the view can hide the delimiters
and still map every column back to the source.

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

Two parts of the editor depend on these rules. The per-document {name}`Ideil.Lang.MathScan.Cache`
is brought up to date from the highlighter's lexer states and invalidated from the first changed
line, as the lexer caches are. And {name}`Ideil.Lang.MathScan.inMathAt` answers whether text typed
at a column lands inside a formula — including one that is still being typed, with an opener and no
closer yet. With the math preview on, a backslash typed there is TeX, not the start of a Unicode
abbreviation, so `$\alpha$` stays `\alpha` for KaTeX.

# TeX as Unicode
%%%
tag := "arch-lang-tex"
%%%

{name}`Ideil.Lang.TexUnicode.approx` turns a formula into one line of Unicode text. The terminal
editor shows inline math this way, and the GUI shows it for an inline formula too tall to read in
its row on a 1× display. It is an approximation by design: a table of TeX commands first (`\to` →
`→`, `\ldots` → `…`, function names such as `\sin` kept as words, spacing commands as a space), then
the Lean input abbreviations for every other command made of letters, so whatever a Lean user can
type with a backslash is understood; an unknown command stays as `\cmd`. Super- and subscripts
become Unicode script characters when every character has one, and `^(…)` / `_(…)` otherwise;
`\frac`, `\sqrt` (with an index), `\binom` and `\pmod` have one-line forms; accents are precomposed
where Unicode has the letter; `\mathbb` and `\mathcal` map to the double-struck and script letters.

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

{api}`Ideil.Lang.TexUnicode` takes its fallback table from {api}`Ideil.Lang.AbbrevTable`, the Lean
input
abbreviations that the editor's `\alpha` → `α` input uses too.

# Outlines Without an Engine
%%%
tag := "arch-lang-outline"
%%%

The outline and the breadcrumbs of a file are computed syntactically as soon as it opens, and for a
Lean file replaced by the engine's answer when that arrives. The scanners live with the user
interface ({api}`Ideil.UI.Outline` for Markdown headings, TOML tables, Python, shell and YAML;
{api}`Ideil.UI.OutlineLean` for Lean's namespaces, sections and declarations, built on
{api}`Ideil.Lang.LeanDecl` and mirroring the language server's symbol kinds so the icons agree).
They
are documented with the {ref "arch-ui"}[user interface].

# Testing
%%%
tag := "arch-lang-tests"
%%%

The unit suite has the Lean lexer's cases (comments nested and across lines, every string form,
interpolation holes, attributes over lines, identifiers with subscripts and letter-like symbols)
and the cache's convergence (how many lines an edit, an opened and a closed block comment
re-lex, and the splices). {file}`LeanTests/AttrMath.lean` has the comments inside attributes (their
spans,
the state over lines, the math scanner and the stub GUI's rendered formulas on them) and the
lexer's properties over random lines from every start state (spans in bounds, non-empty, ordered
and disjoint; an edit re-lexed through the cache gives the states of a fresh build).
{file}`LeanTests/PerTypeLanguages.lean` covers the language table and the six other scanners.
{file}`LeanTests/MathPreviewModel.lean` holds a table of math cases for Lean, Markdown and Verso
text
(each delimiter, escapes, `$` in strings and code, code spans, fences, multi-line display blocks,
typing into a formula), runs the scanner over the fixture files in {file}`tests/fixtures/math/`, and
a
table of TeX approximations. The declaration heads are pinned by the shared-helpers
suite
({file}`LeanTests/SharedHelpers.lean`, which runs Go to Symbol, the sorry tracker and the outline
over
the
same lines) and by the sorry tracker's own tests.

# Modules
%%%
tag := "arch-lang-modules"
%%%

: {api}`Ideil.Lang.Lang`

  The language list and its per-language properties.

: {api}`Ideil.Lang.Lex`

  The Lean lexer, its per-line cache, the semantic overlay.

: {api}`Ideil.Lang.Scan`, {api}`Ideil.Lang.Chars`, {api}`Ideil.Lang.ScanUtil`

  The per-language dispatch and cache; the character helpers every scanner shares.

: {api}`Ideil.Lang.MarkdownLex`, {api}`Ideil.Lang.TomlLex`, {api}`Ideil.Lang.YamlLex`,
{api}`Ideil.Lang.JsonLex`,
  {api}`Ideil.Lang.ShellLex`, {api}`Ideil.Lang.PythonLex`

  The other languages' line scanners.

: {api}`Ideil.Lang.LeanDecl`

  Declaration keywords, modifiers, and the declaration head of a line.

: {api}`Ideil.Lang.MathScan`, {api}`Ideil.Lang.TexUnicode`

  Where the formulas are; their one-line Unicode approximation.

: {api}`Ideil.Lang.AbbrevTable`

  The Lean input abbreviations, generated from VS Code's Lean extension
  ({ref "arch-edit-abbrev"}[Unicode Abbreviations]).
