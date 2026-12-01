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

{api}`Ideil.Core.Regex` is a regular-expression engine written in Lean. Its only dependency is the
identifier predicate of {api}`Ideil.Core.Ident`. The find bar and the search of the project use
it when the `.*` toggle is on. Its design is for an editor. A person types the
patterns, the engine matches them line by line against source text, and a slow pattern must never
stop the window.

Thus the engine gives a guarantee that the backtracking engines of most languages do not give. The
guarantee is about the time to search a line. *For each pattern, this time is bounded by the length
of the line times the size of the pattern*. The engine also reads the syntax that users of VS Code
type, with the same match preference. Thus a pattern finds in IDEiL what it finds in VS Code.

# Syntax
%%%
tag := "arch-regex-syntax"
%%%

The syntax is the subset of the JavaScript syntax that covers what people type into a search box:

: Literals and `.`

  A character other than `\ . [ ] ( ) | * + ? { ^ $` matches itself. `.` matches any character.

: Classes

  `[abc]`, ranges `[a-z]`, negated classes `[^…]`. `[]` matches nothing and `[^]` matches any
  character, as in JavaScript. In a class, `\d \w \s` and their negations work, `\b` is a
  backspace, and a `-` at the start or at the end is literal.

: Character escapes

  `\d` is `[0-9]`, `\w` is `[A-Za-z0-9_]`, and `\s` is the white space of JavaScript. Also
  `\D \W \S`, `\t \n \r \f \v \0`, `\xHH`, `\uHHHH` and `\u{H…}`. A backslash before punctuation
  is that character.

: Anchors

  `^` and `$` are the start and the end of the line. `\b` is a word boundary (`\w` against a
  character that is not `\w`), and `\B` is its negation.

: Groups and alternation

  `(…)` captures (`$1`, `$2`, … in a replacement), and `(?:…)` does not capture. `a|b` is
  alternation, and the first alternative is preferred.

: Repetition

  `*`, `+`, `?`, `{m}`, `{m,}`, `{m,n}` (counts up to {lean}`Ideil.Core.Regex.maxRepeat`) are
  greedy. When `?` follows them, they are lazy. A `{` that does not start a valid count is a
  literal, as in JavaScript.

The engine reports an error for each item that it does not support. It does not read such an item
incorrectly without a message. These items are backreferences (`\1`), lookahead and lookbehind,
named groups, `\p{…}` and all other letter escapes. The error is a short message for the count area
of the find bar (`missing )`, `nothing to repeat`, `backreferences are not supported`,
`repeat count over 1000`, `pattern too large`, …).

A flag sets if the match is case-sensitive. A case-insensitive match compares Unicode simple case
folds ({name}`Ideil.Core.foldCase`). The folds come from a table in {api}`Ideil.Core.CaseFold`,
which {file}`scripts/gen-casefold.py` generates from the Unicode data of the interpreter that ran
it. The folding is one character to one character, with no `ß` to `ss` and no Turkic folding. A
class compares each case variant of the character ({name}`Ideil.Core.CaseFold.anyCaseVariant`).

{name}`Ideil.Core.Regex.hasUpperLiteral` implements *smart case*. A pattern is case-sensitive when
it names a capital outside an escape. A capital is a character that {name}`Ideil.Core.foldCase`
changes and that is not a lowercase letter ({name}`Ideil.Core.isCapital`).
{name}`Ideil.Core.CaseFold.foldsLowercase` names the 108 lowercase letters with a fold, for example
final sigma and long s.

Thus the search is case-insensitive for each query that the folding can match case-insensitively,
unless the query holds a real capital. `\W` does not count. A character that the folding does not
change (a mathematical capital, `İ`, `ß`) is matched exactly.

*Whole word* is also a compile flag. It puts the pattern between two edge tests that use
{name}`Ideil.Core.isIdentChar`. These are Lean identifier characters, so `_`, `'`, subscripts and
Greek letters continue a word, and `.` does not. A match must not continue an identifier on the
left or on the right side. The exception is a match that itself starts (or ends) with a character
that is not an identifier character. This is the rule of VS Code.

# Using It
%%%
tag := "arch-regex-use"
%%%

{name}`Ideil.Core.Regex.compile` changes a pattern into a {name}`Ideil.Core.Regex`, or gives an
error message. A compiled pattern is plain data, and you can use it again for any number of lines.
The search of the project compiles one time for all files. Columns are codepoint indices, as in
{name}`Ideil.Core.Pos`. {name}`Ideil.Core.Regex.findAll` returns the matches of a line. It also
returns whether the step budget (below) stopped the search before the end of the line:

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

Three more functions use a compiled pattern:

* {name}`Ideil.Core.Regex.allMatches` also returns the text of each group (`none` for a group that
  did not take part).
* {name}`Ideil.Core.Regex.matchAt?` gives the match at a given column and length. Replace uses it
  to get again the groups of each match that it found before.
* {name}`Ideil.Core.Regex.expand` builds a replacement. `$1` … `$99` is a group (two digits when
  that group exists), `$&` or `$0` is the whole match, and `$$` is a dollar sign. Each other `$` is
  literal.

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

The engine is a Thompson NFA that runs as a *Pike VM*. This is the design of the well-known
articles of Russ Cox and of RE2. The engine has three stages.

*Parsing.* A recursive-descent parser reads the characters of the pattern and builds a small
syntax tree ({name}`Ideil.Core.Regex.Node`). The tree has characters, classes, assertions, groups,
concatenation, alternation, and repetition with its bounds and greediness. The parser gives numbers
to the capturing groups while it reads.

*Compiling.* The compiler translates the tree into a program of eight instructions
({name}`Ideil.Core.Regex.Inst`):

* `char`, `any` and `cls` read one character.
* `split x y` forks, with `x` preferred.
* `jmp` jumps.
* `save k` records the current column in capture slot `k`.
* `assert` checks a zero-width condition.
* `done` accepts.

Greedy and lazy repetition are different only in the order of the two targets of a `split`. The
compiler expands a counted repetition `x{m,n}` into copies of `x`. For this reason, counts have a
cap of {lean}`Ideil.Core.Regex.maxRepeat`, and programs have a cap of
{lean}`Ideil.Core.Regex.maxProg` instructions. This is the program for `a|bc*`:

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

*Running.* The VM keeps a list of *threads*. A thread is a program counter and its capture slots.
The VM reads the line one time, from left to right. At each column, each live thread that reads a
character either stops or goes to the next instruction.

The instructions that read nothing (`split`, `jmp`, `save`, `assert`) are followed immediately, in
preference order, when the VM adds a thread. A mark for each instruction records if the instruction
already has a thread at this column. Thus each instruction holds at most one thread for each column,
and the list never has more threads than the program has instructions.

This is all of the complexity argument. One pass over a line of length `n` with a program of `m`
instructions takes at most about `n × m` steps. Thus patterns such as `(a*)*b` or `(a|aa)*b`, which
take exponential time in a backtracking engine, take linear time here.

The list is in the order of preference, and this order gives the answer of JavaScript. When a thread
gets to `done`, the VM drops the threads after it in the list, which all have lower preference. The
threads before it continue to run, and they can still find a preferred match (for a greedy loop, a
longer match).

The VM starts a new attempt at each column only while it has found no match. Thus the result is the
*leftmost* match. Of the matches that start there, it is the match that a backtracking engine
returns first. Capture slots hold the column plus one, with 0 for "unset". Thus a group that did not
take part is different from an empty group.

Two refinements keep frequent searches cheap:

* {name}`Ideil.Core.Regex.compile` records the longest run of literal characters that each match
  must contain (the top-level literals of the pattern). The engine skips a line without that run
  before the VM starts, and most lines of a project are such lines.
* The compiler compiles case-insensitive patterns with folded literals. Thus the VM compares one
  folded character in each step.

# Guarantees and Limits
%%%
tag := "arch-regex-limits"
%%%

One pass is linear, but a line can hold many matches. {name}`Ideil.Core.Regex.scan` runs one pass
for each match, and each pass starts after the previous match. For most patterns, each pass stops
soon after its match. But take a pattern such as `a*x|a` on a long run of `a`s. Each pass reads to
the end of the line, and only then decides on a match of one character. Over the line, this is
quadratic.

Thus the search of each line has a *time limit*. After {lean}`Ideil.Core.Regex.stepBudget` VM steps,
the search stops with the matches found up to that point. `scan` (and `findAll`) tell that it
stopped early. On a line of ten thousand characters, the search gets to that budget in much less
than two seconds, and the editor continues to respond. The find bar counts such lines
({name Ideil.UI.FindState.cutLines}`FindState.cutLines`), and its count then ends in `+` with
*(stopped early)*. Find in Files marks its result as truncated and continues with the next files.

The engine matches in one line. The editor searches line by line, so `\n` in a pattern matches
nothing, and `$` is always the end of a line. The engine has no Unicode property classes, and it
folds case only for the alphabets above. These are choices for a code editor. A change to the class
language (an item of {name}`Ideil.Core.Regex.ClassItem`) or to the folding function is local to
this module.

# Testing
%%%
tag := "arch-regex-tests"
%%%

{file}`LeanTests/RegexEngine.lean` (which the scripted-GUI suite `ideil-gui-test` runs) holds these
tests:

* a table of 72 patterns with the match columns that JavaScript gives for them
* nineteen patterns that are not valid, with their messages
* the rules for groups and replacements
* whole-word edges with Lean identifiers
* time limits. Seven patterns that are catastrophic for backtracking engines must each answer on a
  line of ten thousand characters in less than 50 ms. The step budget must stop `a*x|a` in less
  than two seconds. A regular expression over a file of 50 000 lines must finish in three seconds.

# Modules
%%%
tag := "arch-regex-modules"
%%%

: {api}`Ideil.Core.Regex`

  Parser, compiler and Pike VM, {name}`Ideil.Core.foldCase`, the whole-word edge tests,
  replacement expansion. Callers: the find bar and the search of the project
  ({api}`Ideil.UI.Find`).
