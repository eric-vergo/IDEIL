/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Update
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the editor's per-line caches after edits

The caches a frame brings up to the text after an edit, by the change since their own version
(the highlight cache's lexer states, the math spans, the scan for invisible characters;
`Ideil.Core.LineLog`), must hold what a scan of the whole text from nothing gives.

* `edit-caches`: a Lean document, then a stream of operations through the reducer (text typed at
  a position, a line break, a deleted range, undo and redo, a frame at a scroll position, several
  edits between two frames); after each frame the lexer states of the valid lines equal
  `Scan.Cache.build`'s, the math spans and display lines of the scanned lines equal a fresh math
  cache's, and the invisible-character summary equals `Invisible.Scan.ofLines`'s.
-/

namespace LeanTests.Fuzz.EditCaches

open Ideil.Core Ideil.Lang Ideil.UI
open LeanTests.Fuzz

/-- Texts typed by the operations and the document's first lines: comments, strings, math,
invisible and bidirectional characters, line breaks. -/
private def toks : Array String :=
  chars "$\\()[]`-/!*\"' a{}" ++
    #["\n", "\n", "$$", "\\[", "\\]", "/--", "/-", "-/", "--", "```", "def x := 1", "​",
      "‮", "theorem", "-- $x^2$ ", "/-- $$\\sum$$ -/"]

/-- The first failed comparison of the caches of `s`'s active tab with fresh ones. -/
private def cachesBad (s : State) : Option String := Id.run do
  let d := s.cur
  let lines := d.buf.lines
  let built := Scan.Cache.build d.lang lines
  for l in [0:min (d.hl.valid + 1) built.starts.size] do
    if d.hl.lex.starts[l]? != built.starts[l]? then
      return some s!"lexer state of line {l}: {repr d.hl.lex.starts[l]?} vs {repr built.starts[l]?}"
  let kind := MathScan.DocLang.ofLang d.lang
  let start (l : Nat) : Scan.LineState := built.starts.getD l (Scan.initState d.lang)
  let fresh := ({} : MathScan.Cache).ensure kind d.hl.gen lines start
    (d.math.valid - min d.math.valid 1)
  for l in [0:d.math.valid] do
    if d.math.on l != fresh.on l then
      return some s!"math spans of line {l}: {repr (d.math.on l)} vs {repr (fresh.on l)}"
  let disp := d.math.display.filter (· < d.math.valid)
  if disp != fresh.display.filter (· < d.math.valid) then
    return some s!"display lines {disp} vs {fresh.display}"
  let inv := (Invisible.Scan.ofLines lines).found
  if d.invisible.found != inv then
    return some s!"invisible summary {repr d.invisible.found} vs {repr inv}"
  return none

/-- One operation from two bytes, applied to `s` (`tok` the text it types). -/
private def op (s : State) (a b : Nat) (tok : String) : State :=
  let n := s.buf.lines.size
  let line := b % n
  let col := (b / 7) % ((s.buf.getLine line).length + 1)
  let at_ := s.setBuf (s.buf.setCursor ⟨line, col⟩)
  match a % 8 with
  | 0 | 1 => (at_.edit (·.insertText tok)).1
  | 2 => (at_.edit (·.insertNewline)).1
  | 3 => (at_.edit (·.backspace)).1
  | 4 =>
    let l2 := min (n - 1) (line + a / 8 % 3)
    (at_.edit (·.deleteRange ⟨line, 0⟩ ⟨l2, (s.buf.getLine l2).length⟩)).1
  | 5 => s.doUndo.1
  | 6 => s.doRedo.1
  | _ => (at_.setScrollLine (line - min line 3)).prepareFrame

/-- The caches after any edits equal fresh ones. -/
private def editCaches : Target := .pure "edit-caches"
  "after edits through the reducer, the lexer states, math spans and invisible scan of a frame \
    equal a scan from nothing"
  (Gen.withParams 1 (Gen.tokens toks 60)) fun b => Reader.run b do
    let nOps := (← Reader.below 24) + 1
    let body := text (← Reader.rest)
    -- the first half of the body is the document, the rest drives the operations
    let cut := body.length / 2
    let doc := (body.take cut).toString
    let opsText := (body.drop cut).toString.toList.toArray
    let d : EditorDoc :=
      ({ buf := Buffer.ofString doc, doc := { path := "/w/F.lean" } } : EditorDoc).withLang
    let mut s := { State.ofDoc d 80 12 with mathPreview := true }.prepareFrame
    for i in [0:nOps] do
      let a := (opsText.getD (2 * i) 'a').toNat
      let c := (opsText.getD (2 * i + 1) 'b').toNat
      s := op s a c (toks.getD ((a + c) % toks.size) "x")
      if a % 8 == 7 then
        if let some e := cachesBad s then return some s!"after op {i}: {e}"
    return (cachesBad s.prepareFrame).map (s!"at the end: " ++ ·)

/-- The targets of this module. -/
def targets : List Target := [editCaches]

end LeanTests.Fuzz.EditCaches
