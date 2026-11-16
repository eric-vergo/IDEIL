/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.MathRendered
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Comments inside attributes

Run from `LeanTests/Gui.lean`'s `main`. A docstring can sit inside an attribute, as in
LeanArchitect's `@[blueprint (statement := /-- … -/)]`; the lexer gives it its own `docComment`
span, so it is coloured as a comment and the math preview renders its formulas:

1. the lexer: the spans of one-line and multi-line attributes with a docstring inside, a block
   comment, a line comment, a string holding brackets or a comment opener, comments that nest, a
   comment opened right after `@[`, the state a multi-line docstring carries (the attribute's
   bracket depth to go back to) and the lexer cache across it;
2. the math scanner on `docs/research/round7/s1/math_attr_repro.txt` (the text is copied below): all
   four docstrings give their formula, the attributes without a docstring none;
3. the stub GUI on the same text: one render request per formula, four images drawn;
4. the lexer's properties over random lines from every kind of start state: spans in bounds,
   non-empty, ordered and disjoint (so they and the gaps between them partition the line), and an
   edited line re-lexed through the cache gives the states of a fresh build.
-/

namespace AttrMath

open Ideil.Core Ideil.UI Ideil.Lang
open Ideil.Lang.Lex (Kind Span scanLine LexCache)
open LeanTests.Support (Check)

/-- The scale test's reproduction (`docs/research/round7/s1/math_attr_repro.txt`). -/
def repro : String :=
  "/-- Plain docstring $x^2 + y^2$. -/\n" ++
  "theorem a : True := trivial\n\n" ++
  "@[simp]\n" ++
  "theorem b : True := trivial\n\n" ++
  "/-- before an attribute $\\alpha + \\beta$ -/\n" ++
  "@[simp] theorem c : True := trivial\n\n" ++
  "@[blueprint\n" ++
  "  (title := \"t\")\n" ++
  "  (statement := /--\n" ++
  "    Let $f : \\mathbb{C} \\to \\mathbb{C}$ be a function. -/)]\n" ++
  "theorem d : True := trivial\n\n" ++
  "@[blueprint (statement := /-- one line $z \\in \\mathbb{C}$ -/)]\n" ++
  "theorem e : True := trivial\n"

/-- The `(start, stop, kind)` triples of a line's spans from state `st`. -/
def spansOf (line : String) (st : Lex.State := .normal) : List (Nat × Nat × Kind) :=
  (scanLine st line).1.toList.map fun s => (s.start, s.stop, s.kind)

/-- The state after a line. -/
def endOf (line : String) (st : Lex.State := .normal) : Lex.State := (scanLine st line).2

private def lexChecks (check : Check) : IO Unit := do
  let one := "@[blueprint (statement := /-- one line $z$ -/)]"
  check "attribute lexer: a docstring inside one-line brackets is a docComment span"
    (spansOf one == [(0, 26, .attribute), (26, 45, .docComment), (45, 47, .attribute)] &&
      endOf one == .normal) s!"{repr (spansOf one)} {repr (endOf one)}"
  let l1 := "  (statement := /--"
  check "attribute lexer: a docstring opened inside brackets carries the attribute's depth"
    (spansOf l1 (.attribute 1) == [(2, 16, .attribute), (16, 19, .docComment)] &&
      endOf l1 (.attribute 1) == .blockComment 1 true 1)
    s!"{repr (spansOf l1 (.attribute 1))} {repr (endOf l1 (.attribute 1))}"
  let l2 := "    Let $f$ be. -/)]"
  check "attribute lexer: the docstring's end goes back into the attribute, which closes"
    (spansOf l2 (.blockComment 1 true 1) == [(0, 18, .docComment), (18, 20, .attribute)] &&
      endOf l2 (.blockComment 1 true 1) == .normal) s!"{repr (spansOf l2 (.blockComment 1 true 1))}"
  let l3 := "    more -/) (proof := /-- p -/)"
  check "attribute lexer: an attribute left open after the docstring goes on to the next line"
    (spansOf l3 (.blockComment 1 true 1) ==
        [(0, 11, .docComment), (11, 23, .attribute), (23, 31, .docComment),
          (31, 32, .attribute)] &&
      endOf l3 (.blockComment 1 true 1) == .attribute 1)
    s!"{repr (spansOf l3 (.blockComment 1 true 1))} {repr (endOf l3 (.blockComment 1 true 1))}"
  let nest := "@[a (s := /-- x /- y -/ z -/)] def"
  check "attribute lexer: a nested block comment stays inside the docstring"
    (spansOf nest == [(0, 10, .attribute), (10, 28, .docComment), (28, 30, .attribute),
      (31, 34, .keyword)]) s!"{repr (spansOf nest)}"
  let blk := "@[simp /- why -/, norm_cast] theorem"
  check "attribute lexer: a plain block comment inside brackets is a comment span"
    (spansOf blk == [(0, 7, .attribute), (7, 16, .comment), (16, 28, .attribute),
      (29, 36, .keyword)]) s!"{repr (spansOf blk)}"
  let lc := "@[simp, -- the reason"
  check "attribute lexer: a line comment inside brackets runs to the end; the attribute goes on"
    (spansOf lc == [(0, 8, .attribute), (8, 21, .comment)] && endOf lc == .attribute 1)
    s!"{repr (spansOf lc)} {repr (endOf lc)}"
  let str := "@[deprecated \"use [x] /- or -- y\" (since := \"1\")] def"
  check "attribute lexer: brackets and comment openers in a string do not end the attribute"
    (spansOf str == [(0, 49, .attribute), (50, 53, .keyword)]) s!"{repr (spansOf str)}"
  let first := "@[/-- d -/ simp] def"
  check "attribute lexer: a comment right after the opening bracket"
    (spansOf first == [(0, 2, .attribute), (2, 10, .docComment), (11, 16, .attribute),
      (17, 20, .keyword)]) s!"{repr (spansOf first)}"
  let plain := "@[simp, norm_cast] theorem"
  check "attribute lexer: an attribute without a comment is one span, as before"
    (spansOf plain == [(0, 18, .attribute), (19, 26, .keyword)]) s!"{repr (spansOf plain)}"
  let math := "@[blueprint (statement := /-- $[a, b]$ -/)] theorem"
  check "attribute lexer: brackets inside the docstring do not count for the attribute"
    (spansOf math == [(0, 26, .attribute), (26, 41, .docComment), (41, 43, .attribute),
      (44, 51, .keyword)]) s!"{repr (spansOf math)}"
  let lines := repro.splitOn "\n" |>.toArray
  let c := LexCache.build lines
  check "attribute lexer: the cache carries the docstring through the multi-line attribute"
    (c.starts[10]! == .attribute 1 && c.starts[12]! == .blockComment 1 true 1 &&
      c.starts[13]! == .normal) s!"{repr (c.starts.extract 9 14)}"
  let edited := lines.set! 12 "    Let $f$ -/"
  let (c', _) := c.rescanN edited 12
  check "attribute lexer: an edit that leaves the attribute open re-lexes the lines after it"
    (c'.starts[13]! == .attribute 1 && c' == LexCache.build edited) s!"{repr (c'.starts[13]!)}"

private def mathChecks (check : Check) : IO Unit := do
  let lines := repro.splitOn "\n" |>.toArray
  let sp := MathScan.scanLines .lean lines
  let texOn (i : Nat) : List String := (sp.getD i #[]).toList.map (·.tex)
  check "attribute math: every docstring of the reproduction gives its formula"
    (texOn 0 == ["x^2 + y^2"] && texOn 6 == ["\\alpha + \\beta"] &&
      texOn 12 == ["f : \\mathbb{C} \\to \\mathbb{C}"] && texOn 15 == ["z \\in \\mathbb{C}"] &&
      (sp.toList.map (·.size)).foldl (· + ·) 0 == 4)
    s!"{sp.toList.map fun a => a.toList.map (·.tex)}"
  let open1 := #["@[blueprint (statement := /--", "  $$", "  \\sum_i i", "  $$ -/)]", "def"]
  let so := MathScan.scanLines .lean open1
  check "attribute math: a display block over lines of a docstring inside an attribute"
    ((so.getD 3 #[]).toList.map (fun m => (m.tex.trimAscii.toString, m.display, m.line)) ==
      [("\\sum_i i", true, 1)]) s!"{so.toList.map fun a => a.toList.map (·.tex)}"
  let after := #["@[blueprint (statement := /-- a -/)", "  (proof := /-- $p$ -/)]"]
  let sa := MathScan.scanLines .lean after
  check "attribute math: a later docstring in the same attribute, on the next line"
    ((sa.getD 1 #[]).toList.map (·.tex) == ["p"]) s!"{sa.toList.map fun a => a.toList.map (·.tex)}"

private def guiChecks (check : Check) : IO Unit := do
  let s := MathRendered.gui repro
  let texs := s.texCache.toList.filterMap fun (k, _) => (TexMath.ofKey? k).map (·.1)
  check "attribute math in the GUI: each of the four docstrings' formulas laid out"
    (texs.length == 4 && texs.contains "f : \\mathbb{C} \\to \\mathbb{C}" &&
      texs.contains "z \\in \\mathbb{C}") s!"{texs}"
  let ims := (MathRendered.frame s).formulas
  check "attribute math in the GUI: the four formulas are drawn" (ims.size == 4) s!"{ims.size}"

/-! ## Properties over random lines -/

/-- A linear congruential step (the C library's constants), reproducible. -/
private def next (x : Nat) : Nat := (x * 1103515245 + 12345) % 2147483648

/-- The characters random lines are made of: everything the lexer treats specially. -/
private def alphabet : Array Char :=
  #['@', '[', ']', '/', '-', '"', '\'', '(', ')', '{', '}', '!', '#', 'r', 's', 'a', 'x', '1',
    '$', '\\', ' ', '\t', '«', '»', 'λ', '.', ':', '=', '_', 'ℂ']

/-- A random line of length below 40 and the next seed. -/
private def randomLine (seed : Nat) : String × Nat := Id.run do
  let mut x := next seed
  let len := x % 40
  let mut out := ""
  for _ in [0:len] do
    x := next x
    out := out.push alphabet[(x / 7) % alphabet.size]!
  return (out, x)

/-- The start states tried: every constructor, depths 0 to 2. -/
private def startStates : Array Lex.State := Id.run do
  let mut out : Array Lex.State := #[.normal]
  for d in [0:3] do
    out := out.push (.attribute d) |>.push (.rawString d) |>.push (.string false d)
      |>.push (.string true d)
    for r in [0:3] do
      out := out.push (.blockComment d true r) |>.push (.blockComment d false r)
  return out

/-- Spans in bounds, non-empty, ordered and disjoint. -/
def wellFormed (n : Nat) (sp : Array Span) : Bool := Id.run do
  let mut prev := 0
  for s in sp do
    if s.start < prev || s.stop ≤ s.start || s.stop > n then return false
    prev := s.stop
  return true

private def propertyChecks (check : Check) : IO Unit := do
  let mut seed := 20261112
  let mut bad : Option (String × String) := none
  let mut stale : Option (Array String) := none
  let mut count := 0
  for _ in [0:600] do
    let (l, s1) := randomLine seed
    let (l2, s2) := randomLine s1
    let (l3, s3) := randomLine s2
    seed := s3
    for st in startStates do
      count := count + 1
      if bad.isNone && !wellFormed l.length (scanLine st l).1 then bad := some (l, reprStr st)
    -- an edit of the middle line, re-lexed through the cache, ends where a fresh build does
    let before := #[l, l2, l3, l2]
    let after := before.set! 1 l3
    let (c, _) := (LexCache.build before).rescanN after 1
    if stale.isNone && c != LexCache.build after then stale := some after
  check s!"lexer property: spans in bounds, non-empty, ordered, disjoint ({count} lines)"
    bad.isNone s!"{bad}"
  check "lexer property: a line edited and re-lexed through the cache gives the fresh states"
    stale.isNone s!"{stale}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  lexChecks check
  mathChecks check
  guiChecks check
  propertyChecks check

end AttrMath
