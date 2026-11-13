/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.Scan
import Ideil.Lang.MathScan
import Ideil.Lang.TexUnicode
import Ideil.UI.Markdown
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: lexers, math, Markdown

The text of an opened file reaches these on every keystroke, so a panic here is a panic while
typing, and a wrong span is a wrong colour.

* `lexers`: every language's line scanner (`Scan.scanLine`, the state carried from line to
  line) gives spans inside the line, in order and not overlapping.
* `lean-rescan`: the Lean lexer's per-line cache after an edit (a line replaced, lines inserted
  or deleted, then `LexCache.rescanN`) equals the cache built from scratch.
* `math-scan`: the math scanner's spans, for Lean, Verso and Markdown documents, sit in the
  array of their last line and inside their lines, delimiters around the body, in order.
* `tex-unicode`: the TeX-to-Unicode approximation is total.
* `markdown`: the block parser is total and makes at most one block per line; decoding entities
  never lengthens a text.
-/

namespace LeanTests.Fuzz.Text

open Ideil.Lang
open LeanTests.Fuzz

/-- The tokens of Lean, Markdown, TOML, JSON, YAML, shell and Python lines that open or close a
state: comments, strings, raw strings, fences, brackets, escapes, guillemets, keys. -/
private def lexToks : Array String :=
  chars "/-!\"'`#[]{}()$:=. a1\\\t«»%@" ++
    #["\n", "\n", "/-", "-/", "--", "r#\"", "\"#", "```", "```lean\n", "~~~", "'''", "\"\"\"",
      "s!\"", "{", "}", "#[", "@[", "theorem", "def ", "sorry", "0x1F", "1.5e3", "'\\n'", "$$",
      "\\(", "\\)", "key = ", "- ", "# ", "<!--", "-->", "$(", "${", "λ", "∀", "x₁"]

/-- Every language the scanner knows, `text` aside. -/
private def langs : List Lang := [.lean, .markdown, .toml, .json, .yaml, .shell, .python]

/-- The lines of an input's text. -/
private def linesOf (b : ByteArray) : Array String := ((text b).splitOn "\n").toArray

/-- The first span of `spans` that leaves `line` (`stop` past its end, `stop < start`) or starts
before the previous one stopped. -/
private def badSpan (line : String) (spans : Array Lex.Span) : Option Lex.Span := Id.run do
  let mut last := 0
  for sp in spans do
    if sp.start < last || sp.stop < sp.start || sp.stop > line.length then return some sp
    last := sp.stop
  return none

/-- Spans in bounds and ordered, in every language, over the whole document. -/
private def lexers : Target := .pure "lexers"
  "every language's line scanner: spans inside the line, ordered, not overlapping"
  (Gen.tokens lexToks 120) fun b => Id.run do
    let lines := linesOf b
    for lang in langs do
      let mut st := Scan.initState lang
      for h : i in [0:lines.size] do
        let line := lines[i]
        let (spans, st') := Scan.scanLine lang st line
        st := st'
        if let some sp := badSpan line spans then
          return some s!"{repr lang} line {i}: span {sp.start}-{sp.stop} of a line of \
            {line.length} after {repr (spans.map fun s => (s.start, s.stop))}"
    return none

/-- `lines` with `k` copies of `l` inserted after line `ln`. -/
private def insertAfter (lines : Array String) (ln k : Nat) (l : String) : Array String :=
  lines.extract 0 (ln + 1) ++ Array.replicate k l ++ lines.extract (ln + 1) lines.size

/-- The Lean lexer's cache after an edit equals the cache built from scratch. The input's first
three bytes choose the edit (replace, insert or delete; the line; the count, the copied line). -/
private def leanRescan : Target := .pure "lean-rescan"
  "the Lean lexer's cache after an edit and rescanN equals the cache built from scratch"
  (Gen.withParams 4 (Gen.tokens lexToks 120)) fun b => Reader.run b do
    let kind ← Reader.below 3
    let at_ ← Reader.byte
    let k := (← Reader.below 3) + 1
    let src ← Reader.byte
    let lines := linesOf (← Reader.rest)
    let n := lines.size
    let ln := at_ % n
    let copy := lines[src % n]!
    let c := Lex.LexCache.build lines
    let (lines2, c2, what) := match kind with
      | 0 =>
        let l2 := lines.set! ln (copy ++ "\"")
        (l2, (c.rescanN l2 ln).1, s!"replace line {ln}")
      | 1 =>
        let l2 := insertAfter lines ln k copy
        (l2, ((c.insertLines ln k).rescanN l2 ln (ln + k)).1, s!"insert {k} after {ln}")
      | _ =>
        let k := min k (n - ln)
        if n ≤ k then (lines, c, "nothing")
        else
          let l2 := lines.extract 0 ln ++ lines.extract (ln + k) n
          (l2, ((c.deleteLines ln k).rescanN l2 ln).1, s!"delete {k} at {ln}")
    return expect (c2 == Lex.LexCache.build lines2) fun _ =>
      s!"{what}: rescanned {repr c2.starts} vs built {repr (Lex.LexCache.build lines2).starts}"

/-- The first bad span of one line's math spans (`i` the line, every span's `stopLine`). -/
private def badMath (lines : Array String) (i : Nat) (sps : Array MathScan.MathSpan) :
    Option String := Id.run do
  let len (l : Nat) := (lines.getD l "").length
  let mut last := 0
  for sp in sps do
    let ok :=
      sp.stopLine == i && sp.line ≤ sp.stopLine && sp.start ≤ sp.srcStart &&
        sp.srcStart ≤ len sp.line && sp.srcStop ≤ sp.stop && sp.stop ≤ len sp.stopLine &&
        (!sp.singleLine || (sp.srcStart ≤ sp.srcStop && sp.start ≥ last))
    if !ok then
      return some s!"line {i}: {repr sp}"
    last := sp.stop
  return none

/-- Math spans of every document kind: one array per line, each span where it says it is. -/
private def mathScan : Target := .pure "math-scan"
  "the math scanner: one array per line, spans inside their lines, body inside delimiters"
  (Gen.withParams 1 (Gen.tokens (chars "$\\()[]`-/!* a{}\n" ++
    #["$$", "\\[", "\\]", "\\(", "\\)", "/--", "-/", "--", "```", "```math\n", "{name}`", "\n"])
    100)) fun b => Reader.run b do
    let kind := #[MathScan.DocLang.lean, .markdown, .verso][← Reader.below 3]!
    let lines := linesOf (← Reader.rest)
    let out := MathScan.scanLines kind lines
    if out.size != lines.size then
      return some s!"{out.size} arrays for {lines.size} lines"
    for h : i in [0:out.size] do
      if let some m := badMath lines i out[i] then return some s!"{repr kind}: {m}"
    return none

/-- The TeX approximation runs on any text (deep braces, stray commands, half-open groups). -/
private def texUnicode : Target := .pure "tex-unicode"
  "the TeX-to-Unicode approximation is total"
  (Gen.tokens (chars "{}^_ab1\\ " ++ #["\\alpha", "\\frac", "\\mathbb{R}", "\\sqrt[3]", "\\left(",
    "\\right)", "\\text{", "\\mathrm", "\\{", "\\}", "\\\\", "^{", "_{", "\\x"]) 60) fun b =>
    expect ((TexUnicode.approx (text b)).length < 1000000) fun _ => "unbounded output"

/-- Markdown: total, at most one block per line; entities never lengthen a text. -/
private def markdown : Target := .pure "markdown"
  "the Markdown block parser: at most one block per line; decodeEntities never lengthens"
  (Gen.tokens (chars "#*_-+>`~[]()!|:\\<>&; x1.\t$" ++ #["\n", "\n\n", "```", "> ", "- ", "1. ",
    "| a | b |\n|---|:-:|\n", "&amp;", "&#x41;", "&#1114111;", "&#xD800;", "&lt", "![a](b)",
    "    ", "***", "---\n"]) 80) fun b =>
    let lines := linesOf b
    let s := text b
    firstFail [
      fun _ => let n := (Ideil.UI.Markdown.parse lines).size
        expect (n ≤ lines.size) fun _ => s!"{n} blocks from {lines.size} lines",
      fun _ => let d := Ideil.UI.Markdown.decodeEntities s
        expect (d.length ≤ s.length) fun _ => s!"decoded {d.quote} is longer"]

/-- This module's targets. -/
def targets : List Target := [lexers, leanRescan, mathScan, texUnicode, markdown]

end LeanTests.Fuzz.Text
