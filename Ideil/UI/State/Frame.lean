/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Layout

/-!
# Frame preparation

The step before each frame and the decoration hooks it serves: the find matches and the current
match, the pending unicode abbreviation, the symbols enclosing the cursor (`enclosingScan`,
`EditorDoc.enclosingSyms`, `EditorDoc.refreshEnc`), and `prepareFrame`, which brings the
highlight data of both editor groups up to date for the next `render`.

## Implementation notes

The views are pure functions of the state and do no lexing: everything expensive that a frame
needs (the lexer cache, the visible rows' spans, the bracket match, the math spans, the enclosing
symbols) is computed once here, before `render`, and cached in the tab. The "layer" numbers in the
docstrings are the decoration layers of `View.decorations`.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-! ### Decoration hooks -/

/-- Find matches to highlight (layer 7): those on the visible rows, while the bar is open and
its matches are for the active document. -/
def findMatches? (s : State) : Option (Array (Pos × Pos)) :=
  s.find?.bind fun f =>
    if f.query.isEmpty || f.forPath != s.doc.path then none
    else some (Find.visible f.hits s.scrollLine (layout s).text.h)

/-- The current find match (layer 7, `findCurrentBg`). -/
def findCurrent? (s : State) : Option (Pos × Pos) :=
  s.find?.bind fun f => if f.forPath != s.doc.path then none else f.currentMatch?

/-- Unicode abbreviations apply in the active tab (enabled, and its language keeps
them: Lean, Markdown). The quick pick's abbreviations stay global. -/
def abbrevOn (s : State) : Bool := s.abbrevEnabled && s.cur.lang.abbrevs

/-- A pending unicode abbreviation: start of the `\` and its length in codepoints (layer 9), from
`EditorDoc.abbrev?`. -/
def pendingAbbrev? (s : State) : Option (Pos × Nat) :=
  match s.cur.abbrev? with
  | some p => if s.abbrevOn && p.valid s.buf then some (p.start, p.len) else none
  | none => none

/-! ### Enclosing symbols -/

/-- A cheap fingerprint of a symbol array (its size and five spread rows). -/
def symbolsFp (ss : Array UISymbol) : UInt64 := Id.run do
  let n := ss.size
  let mut h : UInt64 := hash n
  for i in [0, n / 4, n / 2, 3 * n / 4, n - min n 1] do
    if let some x := ss[i]? then
      h := mixHash h (mixHash (hash x.name)
        (mixHash (hash x.range.1.line) (mixHash (hash x.range.2.line) (hash x.depth))))
  return h

/-- The symbols around `p`, outermost first: the innermost symbol (preorder: the last one)
whose range contains `p`, and its ancestors (earlier symbols of smaller depth containing it).
The symbols are in preorder, so sorted by their start: a binary search finds the
last one starting at or before `p`, the walk goes back from there and stops at a top-level
symbol that ends before `p` (no earlier symbol can contain it then). -/
def enclosingScan (ss : Array UISymbol) (p : Pos) : Array UISymbol := Id.run do
  let mut out : Array UISymbol := #[]
  let mut depth : Option Nat := none
  let mut lo := 0
  let mut hi := ss.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if decide (ss[mid]!.range.1 ≤ p) then lo := mid + 1 else hi := mid
  let mut i := lo
  while i > 0 do
    i := i - 1
    let x := ss[i]!
    if !(decide (x.range.1 ≤ p) && decide (p < x.range.2)) then
      if x.depth == 0 && decide (x.range.2 ≤ p) then break
      continue
    match depth with
    | none => out := out.push x; depth := some x.depth
    | some d => if x.depth < d then out := out.push x; depth := some x.depth
    if depth == some 0 then break
  return out.reverse

/-- `enclosingScan` of the cursor, from the frame's cache when it is current. -/
def _root_.Ideil.UI.EditorDoc.enclosingSyms (d : EditorDoc) : Array UISymbol :=
  match d.encCache with
  | some (p, fp, xs) =>
    if p == d.buf.cur && fp == symbolsFp d.symbols then xs else enclosingScan d.symbols d.buf.cur
  | none => enclosingScan d.symbols d.buf.cur

/-- Recompute the cache when the cursor or the symbols changed. -/
def _root_.Ideil.UI.EditorDoc.refreshEnc (d : EditorDoc) : EditorDoc :=
  let fp := symbolsFp d.symbols
  match d.encCache with
  | some (p, f, _) =>
    if p == d.buf.cur && f == fp then d
    else { d with encCache := some (d.buf.cur, fp, enclosingScan d.symbols d.buf.cur) }
  | none => { d with encCache := some (d.buf.cur, fp, enclosingScan d.symbols d.buf.cur) }

/-! ### The frame step -/

/-- Bring the active document's highlight data up to date for the next `render`: lex the
lines up to the last visible row (and the cursor line), compute the visible rows' spans with
the semantic overlay, and the matching bracket pair at the cursor. The only place that lexes;
both shells call it right before `render` (`App.tickOnce`). -/
def prepareFrameGroup (s : State) : State :=
  (s.modifyDoc fun d =>
    let d := d.refreshEnc
    -- a language change starts the cache over
    let d := if d.hl.lang != d.lang then { d with hl := d.hl.reset d.lang } else d
    let lines := d.buf.lines
    let n := lines.size
    -- scrolled by part of a row: the row after the text area shows too
    let h := (layout s).text.h + (if d.scrollSub > 0 then 1 else 0)
    let first := min d.scrollLine n
    let stop := min (d.scrollLine + h) n
    let cur := d.buf.cur
    -- the caches taken out of the tab first, so that each is unshared while it is brought up to
    -- date
    let (hl, math0) := (d.hl, d.math)
    let d := { d with hl := {}, math := {} }
    -- at most `far.budget` lines lexed here; visible lines farther down from the guessed window
    let need := max (stop - 1) cur.line
    let hl := (hl.ensure lines need hl.far.budget).view lines first stop
    let vis := (Array.range (stop - first)).map fun r =>
      let l := first + r
      let text := lines[l]!
      let sp := (Ideil.Lang.Scan.scanLine d.lang (hl.startState l) text).1
      match d.semTokens with
      | some t => if d.lang.hasEngine then Ideil.Lang.Lex.overlay sp (t.forLine n l text) else sp
      | none => sp
    let key := some (hl.gen, cur)
    let (bracket?, bracketKey) := if hl.bracketKey == key then (hl.bracket?, key)
      else (Ideil.Edit.Brackets.matchAt lines hl.startOfLean cur, key)
    -- math preview: the spans of the lines lexed above
    let kind := if s.mathPreview && d.kind == .text then
        Ideil.Lang.MathScan.DocLang.ofLang d.lang
      else .none
    let math := if kind == .none && math0.kind == .none then math0
      else math0.ensure kind hl.gen lines hl.startState (min need hl.valid)
        (hl.diffSince math0.gen) hl.far.budget
    -- (the math window starts in the lexer's: its lexer states are known from there)
    let (math, _) := math.view kind hl.gen lines hl.startState first stop hl.far.mathLookback
      (if hl.prov.isEmpty then 0 else hl.provFrom) hl.far.windowMax (hl.valid, hl.provFrom)
    -- lines shown from a guess: the shell asks for the catch-up (`LexAhead`)
    let wants := (stop > 0 && stop - 1 > hl.valid) || (kind != .none && stop > math.valid)
    { d with hl := { hl with visFrom := first, vis, visGen := hl.gen, bracket?, bracketKey, wants },
             math })
  |> fun s' =>
    -- math preview: an edit can change the block rows above the caret; keep the caret on screen
    if !s'.mathActive || s'.cur.math.gen == s.cur.math.gen then s' else
    let p := s'.buf.cur
    let h := (layout s').text.h
    if p.line < s'.scrollLine || p.line ≥ s'.scrollLine + h ||
        ((s'.viewRows h).rowOf? p.line).isSome then s'
    else s'.ensureVisible

/-- Every text tab's scan of bidirectional and invisible characters brought up to its text
(only lines that changed since the last frame are read again). -/
def refreshInvisible (s : State) : State :=
  s.mapAllDocs fun d =>
    if d.kind != .text then d else
    -- the highlight cache describes this text (always, once `prepareFrame` saw the tab): the change
    -- since the scan's own version comes from its log
    let known := Ideil.Core.sameLines d.hl.snap d.buf.lines
    let diff? := if known then d.invisible.tag.bind d.hl.diffSince else none
    let inv := d.invisible
    let d := { d with invisible := {} }
    { d with invisible := { inv.update d.buf.lines diff? with
                            tag := if known then some d.hl.gen else none } }

/-- `prepareFrameGroup` for the focused group and the other group's visible tab, and every text
tab's `refreshInvisible`. -/
def prepareFrame (s : State) : State :=
  let s := s.prepareFrameGroup
  let s := if s.isSplit then s.swapped.prepareFrameGroup.swapped else s
  s.refreshInvisible

end State

end Ideil.UI
