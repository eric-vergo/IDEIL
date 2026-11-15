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

* `edit-caches`: a Lean document (with lines longer than the lexer reads, ASCII and not), then a
  stream of operations through the reducer (text typed at
  a position, a line break, a deleted range, undo and redo, a frame at a scroll position, several
  edits between two frames); after each frame the lexer states of the valid lines equal
  `Scan.Cache.build`'s, the math spans and display lines of the scanned lines equal a fresh math
  cache's, and the invisible-character summary equals `Invisible.Scan.ofLines`'s. Each case runs
  twice: with the editor's line budget, and with a budget of a few lines, so that frames show
  lines from the guessed windows and the lexer's catch-up runs (asked for after a frame, answered
  after further edits, rebased): the guessed windows are lex chains of the current text, and once
  the catch-up has run to the end every line's state, every visible line's frame spans and every
  line's math spans equal a scan from nothing. With the small budget the tab is also closed and
  its file opened again (more than one document of the path in a case, each counting its text
  versions from 0) while catch-ups asked for by the closed one are still to be answered: none of
  them may be taken by the new document.
-/

namespace LeanTests.Fuzz.EditCaches

open Ideil.Core Ideil.Lang Ideil.UI
open LeanTests.Fuzz

/-- Texts typed by the operations and the document's first lines: comments, strings, math,
invisible and bidirectional characters, line breaks, and runs longer than the lexer reads
(`Text.tokenLimit`), ASCII and not, so that lines are cut by both of the buffer's paths
(`Text.splitAtCol`). -/
private def toks : Array String :=
  chars "$\\()[]`-/!*\"' a{}" ++
    #["\n", "\n", "$$", "\\[", "\\]", "/--", "/-", "-/", "--", "```", "def x := 1", "​",
      "‮", "theorem", "-- $x^2$ ", "/-- $$\\sum$$ -/",
      String.ofList (List.replicate 21000 'a'), String.ofList (List.replicate 10500 'α') ++ "∀ ‮x"]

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
  -- the guessed windows: lex chains of the current text (never states of an earlier one)
  if d.hl.snap.size == lines.size then
    for i in [0:d.hl.prov.size - min d.hl.prov.size 1] do
      let l := d.hl.provFrom + i
      if (Scan.scanLine d.lang d.hl.prov[i]! (lines.getD l "")).2 != d.hl.prov[i + 1]! then
        return some s!"lexer window at line {l} is not a chain of the current text"
  if d.math.provGen == d.math.gen && d.hl.gen == d.math.gen then
    for i in [0:d.math.provSpans.size] do
      let l := d.math.provFrom + i
      if l < d.math.valid then continue  -- (read from the exact spans)
      let (sp, st) := MathScan.scanLine kind (d.hl.startState l) d.math.provStarts[i]! l
        (lines.getD l "")
      if sp != d.math.provSpans[i]! || some st != d.math.provStarts[i + 1]? then
        return some s!"math window at line {l} is not a scan of the current text"
  return none

/-- After the catch-up ran to the end: every line's state, the visible lines' frame spans and
every line's math spans equal a scan from nothing. -/
private def caughtUpBad (s : State) : Option String := Id.run do
  let d := s.cur
  let lines := d.buf.lines
  -- (the start state of every line exact: `valid` at least the last line)
  if d.hl.valid + 1 < lines.size then return some s!"valid {d.hl.valid} of {lines.size} lines"
  if let some e := cachesBad s then return some e
  let built := Scan.Cache.build d.lang lines
  for r in [0:d.hl.vis.size] do
    let l := d.hl.visFrom + r
    let want := (Scan.scanLine d.lang (built.starts.getD l default) lines[l]!).1
    if d.hl.spansFor? l != some want then return some s!"frame spans of line {l}"
  let kind := MathScan.DocLang.ofLang d.lang
  if d.math.kind != .none && d.math.valid < lines.size then
    return some s!"math valid {d.math.valid} of {lines.size} lines"
  let fresh := ({} : MathScan.Cache).ensure kind d.hl.gen lines
    (fun l => built.starts.getD l (Scan.initState d.lang)) lines.size
  for l in [0:lines.size] do
    if d.math.kind != .none && d.math.on l != fresh.on l then
      return some s!"math spans of line {l} after the catch-up"
  return none

/-- The catch-up tasks asked for and not answered yet. -/
private abbrev Pending := Array (System.FilePath × LexAhead.Seed)

/-- Ask for the catch-up the last frame wants (`RunLexAhead.kick`), queued. -/
private def kickInto (s : State) (q : Pending) : State × Pending :=
  let (s, jobs) := RunLexAhead.kick s
  (s, q ++ jobs.filterMap fun | .lexAhead p sd => some (p, sd) | _ => none)

/-- Run the oldest queued catch-up and hand its answer to the reducer (a rebase is queued). -/
private def deliver (s : State) (q : Pending) : State × Pending :=
  match q[0]? with
  | none => (s, q)
  | some (p, sd) =>
    let (s, cs) := RunLexAhead.answer s p (LexAhead.run sd)
    (s, q.extract 1 q.size ++ cs.filterMap fun | .io (.lexAhead p sd) => some (p, sd) | _ => none)

/-- The view at the last line (so that a frame wants the lines to the end), then frames and
catch-ups until none is wanted (bounded). -/
private def settle (s : State) (q : Pending) : State := Id.run do
  let s := s.setScrollLine (s.buf.lines.size - 1)
  let mut (s, q) := (s.prepareFrame, q)
  for _ in [0:12] do
    let (s', q') := kickInto s q
    if q'.isEmpty then return s'
    (s, q) := deliver s' q'
    s := s.prepareFrame
  return s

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

/-- The tab closed and its file opened again with other text (its lines, the first behind an
opened comment) while a catch-up asked for the closed one is still to be answered (asked for here
when the frame wants one), the view at line `c` (modulo the length): a new document of the same
path counts its versions from 0, so it can ask at the very version the closed one asked at (here
it does, the worst case: its first frame takes its text as that version). The closed document's
tasks then answer first; none may be taken by the new document. -/
private def reopen (s : State) (q : Pending) (c : Nat) : State × Pending := Id.run do
  let (s, q) := kickInto s.prepareFrame q
  -- (the version of the closed one's latest task still to be answered)
  let g := (q.back?.map (·.2.gen)).getD s.cur.hl.gen
  let closed := q.size
  let d := s.cur
  let buf := Buffer.ofLines (d.buf.lines.modify 0 ("/-" ++ ·))
  let fresh : EditorDoc := ({ buf, doc := d.doc } : EditorDoc).withLang
  let fresh :=
    { fresh with hl := { HighlightCache.forLang fresh.lang with far := d.hl.far, gen := g - 1 } }
  let s := (s.modifyDoc fun _ => fresh).setScrollLine (c % fresh.buf.lines.size)
  let (s, q) := kickInto s.prepareFrame q
  let mut (s, q) := (s, q)
  for _ in [0:closed] do
    (s, q) := deliver s q
  return (s.prepareFrame, q)

/-- A line budget of a few lines: frames show guessed lines and ask for the catch-up. -/
private def smallFar : FarLex := { budget := 2, lookback := 1, mathLookback := 1, windowMax := 6 }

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
    -- the editor's budget, then a budget of a few lines (guessed windows and catch-ups)
    for small in [false, true] do
      let far : FarLex := if small then smallFar else {}
      let d := { d with hl := { d.hl with far } }
      let mut s := { State.ofDoc d 80 12 with mathPreview := true }.prepareFrame
      let mut q : Pending := #[]
      for i in [0:nOps] do
        let a := (opsText.getD (2 * i) 'a').toNat
        let c := (opsText.getD (2 * i + 1) 'b').toNat
        s := op s a c (toks.getD ((a + c) % toks.size) "x")
        if a % 8 == 7 then
          -- with the small budget: ask for the catch-up, answer the oldest one asked for, or
          -- close the tab and open the file again while a catch-up is still to be answered
          if small then
            match a / 8 % 3, c % 5 with
            | 1, 0 => (s, q) := reopen s q c
            | 1, _ => (s, q) := kickInto s q
            | 2, _ => (s, q) := deliver s q; s := s.prepareFrame
            | _, _ => pure ()
          if let some e := cachesBad s then return some s!"after op {i} (small budget {small}): {e}"
      if let some e := cachesBad s.prepareFrame then
        return some s!"at the end (small budget {small}): {e}"
      if small then
        if let some e := caughtUpBad (settle s q) then return some s!"after the catch-up: {e}"
    return none

/-- The targets of this module. -/
def targets : List Target := [editCaches]

end LeanTests.Fuzz.EditCaches
