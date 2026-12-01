/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.Find
import Ideil.Core.Regex

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Regular Expressions" =>
%%%
tag := "arch-regex"
htmlSplit := .never
%%%

{api}`Ideil.Core.Regex` is a regular-expression engine written in Lean, with no dependencies beyond
the identifier predicate of {api}`Ideil.Core.Ident`. The find bar and project-wide search use it
when
the `.*` toggle is on. It is built for an editor's needs: patterns typed by a person, matched line
by line against source text, where a slow pattern must never freeze the window. It therefore makes
a guarantee that the backtracking engines of most languages do not: *the time to search a line is
bounded by the line's length times the pattern's size, whatever the pattern*. And it reads the
syntax that users of VS Code type, with the same match preference, so a pattern finds in IDEiL
what it finds there.

# Syntax
%%%
tag := "arch-regex-syntax"
%%%

The syntax is the subset of JavaScript's that covers what people type into a search box:

: Literals and `.`

  Any character other than `\ . [ ] ( ) | * + ? { ^ $` is itself; `.` is any character.

: Classes

  `[abc]`, ranges `[a-z]`, negated classes `[^…]`; `[]` matches nothing and `[^]` anything (as in
  JavaScript). Inside a class, `\d \w \s` and their negations work, `\b` is a backspace, and a `-`
  first or last is literal.

: Character escapes

  `\d` `[0-9]`, `\w` `[A-Za-z0-9_]`, `\s` JavaScript's white space, and `\D \W \S`; `\t \n \r \f
  \v \0`, `\xHH`, `\uHHHH`, `\u{H…}`; a backslash before punctuation is that character.

: Anchors

  `^` and `$` are the start and end of the line; `\b` and `\B` a word boundary (`\w` against
  non-`\w`) and its negation.

: Groups and alternation

  `(…)` captures (`$1`, `$2`, … in a replacement), `(?:…)` does not; `a|b` is alternation, the
  first alternative preferred.

: Repetition

  `*`, `+`, `?`, `{m}`, `{m,}`, `{m,n}` (counts up to {lean}`Ideil.Core.Regex.maxRepeat`), greedy;
  followed by `?` they are lazy. A `{` that does not begin a valid count is a literal, as in
  JavaScript.

What is not supported is reported as an error rather than silently misread: backreferences
(`\1`), lookahead and lookbehind, named groups, `\p{…}` and any other letter escape. The error is
a short message meant for the find bar's count area (`missing )`, `nothing to repeat`,
`backreferences are not supported`, `repeat count over 1000`, `pattern too large`, …).

Matching is case-sensitive or not by a flag; case-insensitive matching compares Unicode simple case
folds ({name}`Ideil.Core.foldCase`, from a table {file}`scripts/gen-casefold.py` generates into
{api}`Ideil.Core.CaseFold` from the Unicode data of the interpreter that ran it: one character to
one, no `ß` to `ss`, no Turkic folding), and a class compares every case variant of the character
({name}`Ideil.Core.CaseFold.anyCaseVariant`). {name}`Ideil.Core.Regex.hasUpperLiteral` implements
*smart case*: a pattern is case-sensitive when it names a capital outside an escape, and a capital
is what {name}`Ideil.Core.foldCase` changes and is not a lowercase letter
({name}`Ideil.Core.isCapital`; {name}`Ideil.Core.CaseFold.foldsLowercase` names the 108 lowercase
letters with a fold, such as final sigma and long s), so a query the folding would match
case-insensitively is searched so unless it holds a real capital; `\W` does not count, and a
character folding does not change (a mathematical capital, `İ`, `ß`) is matched exactly.

*Whole word* is a compile flag too. It wraps the pattern in two edge tests built on
{name}`Ideil.Core.isIdentChar` — Lean identifier characters, so `_`, `'`, subscripts and Greek
letters continue a word and `.` does not — and a match must not continue an identifier on either
side, unless the match itself begins (or ends) with a non-identifier character, which is VS Code's
rule.

# Using It
%%%
tag := "arch-regex-use"
%%%

{name}`Ideil.Core.Regex.compile` turns a pattern into a {name}`Ideil.Core.Regex`, or an error
message. A compiled pattern is plain data and can be reused for any number of lines (project search
compiles once for all files). Columns are codepoint indices, as in {name}`Ideil.Core.Pos`.
{name}`Ideil.Core.Regex.findAll` returns the matches of a line and whether the step budget (below)
stopped the search before the end of the line:

```lean (name := rxFindAll)
open Ideil.Core in
#eval
  match Regex.compile "h[₀-₉]+" true with
  | .ok r => r.findAll "intro h₁ h₂₃ h"
  | .error e => panic! e
```

```leanOutput rxFindAll
(#[(6, 8), (9, 12)], false)
```

{name}`Ideil.Core.Regex.allMatches` also returns each group's text (`none` for a group that did
not take part), {name}`Ideil.Core.Regex.matchAt?` the match at a given column and length (Replace
uses it to recover the groups of each match it found earlier), and
{name}`Ideil.Core.Regex.expand` builds a replacement: `$1` … `$99` (two digits when that group
exists), `$&` or `$0` for the whole match, `$$` for a dollar sign; any other `$` is literal.

```lean (name := rxExpand)
open Ideil.Core in
#eval Id.run do
  let .ok r := Regex.compile "(\\w+) = (\\w+)" true
    | return "bad pattern"
  let line := "let x = y"
  let some m := (r.allMatches line)[0]? | return "no match"
  return r.expand m "$2 = $1"
```

```leanOutput rxExpand
"y = x"
```

```lean (name := rxError)
open Ideil.Core in
#eval
  ["(a)\\1", "a{2000}", "a)"].map fun p =>
    match Regex.compile p true with
    | .ok _ => "ok"
    | .error e => e
```

```leanOutput rxError (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
["backreferences are not supported", "repeat count over 1000",
 "unmatched )"]
```

# How It Works
%%%
tag := "arch-regex-design"
%%%

The engine is a Thompson NFA run as a *Pike VM*, the design of Russ Cox's well-known articles and
of RE2. It has three stages.

*Parsing.* A recursive-descent parser over the pattern's characters builds a small syntax tree
({name}`Ideil.Core.Regex.Node`: characters, classes, assertions, groups, concatenation,
alternation, repetition with its bounds and greediness), numbering the capturing groups as it
goes.

*Compiling.* The tree is translated into a program of eight instructions
({name}`Ideil.Core.Regex.Inst`): `char`, `any` and `cls` read one character; `split x y` forks
with `x` preferred; `jmp`; `save k` records the current column in capture slot `k`; `assert`
checks a zero-width condition; `done` accepts. Greedy and lazy repetition differ only in the order
of a `split`'s two targets. A counted repetition `x{m,n}` is expanded into copies of `x`, which is
why counts are capped at {lean}`Ideil.Core.Regex.maxRepeat` and programs at
{lean}`Ideil.Core.Regex.maxProg` instructions. Here is the program for `a|bc*`:

```lean (name := rxProg)
open Ideil.Core Regex in
def ArchRegex.showInst : Inst → String
  | .char c => s!"char {c}"
  | .any => "any"
  | .cls .. => "class"
  | .split x y => s!"split {x} {y}"
  | .jmp x => s!"jmp {x}"
  | .save k => s!"save {k}"
  | .assert _ => "assert"
  | .done => "done"

open Ideil.Core in
#eval do
  let .ok r := Regex.compile "a|bc*" true | pure ()
  for h : i in [0:r.prog.size] do
    IO.println s!"{i}: {ArchRegex.showInst r.prog[i]}"
```

```leanOutput rxProg
0: save 0
1: split 2 4
2: char a
3: jmp 8
4: char b
5: split 6 8
6: char c
7: jmp 5
8: save 1
9: done
```

*Running.* The VM keeps a list of *threads* — a program counter and its capture slots — and reads
the line once, left to right. At each column, every live thread that reads a character either
dies or moves to the next instruction; the instructions that read nothing (`split`, `jmp`, `save`,
`assert`) are followed at once, in preference order, while a thread is added. A mark per
instruction records whether it already has a thread at this column, so each instruction holds at
most one thread per column: the list never has more threads than the program has instructions.
This is the whole of the complexity argument. One pass over a line of length `n` with a program of
`m` instructions takes at most about `n × m` steps, so patterns such as `(a*)*b` or `(a|aa)*b`,
which take exponential time in a backtracking engine, take linear time here.

The list is ordered by preference, and that order gives JavaScript's answer. When a thread reaches
`done`, the threads after it in the list — all of lower preference — are dropped, while the ones
before it keep running and may still find a preferred (for a greedy loop, longer) match. A new
attempt starts at each column only while no match has been found, so the result is the
*leftmost* match and, among the matches that start there, the one a backtracking engine would
return first. Capture slots hold the column plus one, with 0 for "unset", so a group that did not
take part is told apart from an empty one.

Two refinements keep common searches cheap. {name}`Ideil.Core.Regex.compile` records the longest
run of literal characters that every match must contain (the top-level literals of the pattern);
a line without that run is skipped before the VM starts, which is what most lines of a project
are. And case-insensitive patterns are compiled with folded literals, so the VM compares one
folded character per step.

# Guarantees and Limits
%%%
tag := "arch-regex-limits"
%%%

One pass is linear, but a line can hold many matches, and {name}`Ideil.Core.Regex.scan` runs one
pass per match, starting after the previous one. For most patterns each pass stops soon after its
match, but a pattern such as `a*x|a` on a long run of `a`s makes every pass read to the end of the
line before it settles on a one-character match, which is quadratic over the line. Each line's
search is therefore *time-boxed*: after {lean}`Ideil.Core.Regex.stepBudget` VM steps the search
stops with the matches found so far, and `scan` (and `findAll`) say that it stopped early. On a
ten-thousand-character line that budget is reached in well under two seconds, and the editor stays
responsive. The find bar counts such lines ({name Ideil.UI.FindState.cutLines}`FindState.cutLines`)
and its count then
ends in `+` with *(stopped early)*; Find in Files marks its result as truncated and goes on with
the next files.

The engine matches within one line: the editor searches line by line, so `\n` in a pattern
matches nothing and `$` is always the end of a line. It has no Unicode property classes and folds
case only for the alphabets above. These are choices for a code editor; extending the class
language (an item of {name}`Ideil.Core.Regex.ClassItem`) or the folding function is local to this
module.

# Testing
%%%
tag := "arch-regex-tests"
%%%

{file}`LeanTests/RegexEngine.lean` (run by the scripted-GUI suite, `ideil-gui-test`) holds a table
of
79
patterns with the match columns JavaScript gives for them, nineteen invalid patterns with their
messages, the group and replacement rules, whole-word edges with Lean identifiers, and time
bounds: seven patterns that are catastrophic for backtracking engines must each answer on a
ten-thousand-character line in under 50 ms, `a*x|a` must be cut by the step budget in under two
seconds, and a regular expression over a 50 000-line file must finish within three seconds.

# Modules
%%%
tag := "arch-regex-modules"
%%%

: {api}`Ideil.Core.Regex`

  Parser, compiler and Pike VM; {name}`Ideil.Core.foldCase`; the whole-word edge
  tests; replacement expansion. Callers: the find bar and project search ({api}`Ideil.UI.Find`).
