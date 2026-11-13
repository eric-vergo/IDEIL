/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State
import Ideil.UI.Markdown

/-!
# Rendered math: requests, answers, hovers

Pure; the GUI shell (`IdeilGui.Loop`) calls `mathRequests` before each frame it draws (the
formulas on screen without a bitmap, which it hands to `Backend.mathRender`) and `mathResults`
with what `Backend.mathPoll` returned. A keystroke that changes no formula on screen asks for
nothing; a key already known is never asked again (the backend's cache answers a key it still
holds without rendering).

* `mathRequests`: the editor's visible formulas (both groups) and the Markdown previews'
  (`md.math`).
* `mathResults`: `ready`, `failed`, or forgotten (`lost`).
* `mathSpanAtCell?` / `mathHover?`: the formula under a screen cell, and the hover a resting mouse
  shows over it (its source; KaTeX's message when it failed).
* `mathCounts`: ready / pending / failed (the scripted GUI's `math` probe).

## References

* `docs/decisions/WP6-M2-renderer.md`: the math renderer.
-/

namespace Ideil.UI

open Ideil.Core
open Ideil.Lang.MathScan (MathSpan)

namespace State

/-- At most this many keys are remembered; past it only the formulas on screen are kept. -/
def mathKeep : Nat := 4096

/-- The formulas of the editor rows on screen (this group): every display span, and the one-line
inline spans (revealed ones too, so leaving one shows its bitmap at once). -/
def mathVisible (s : State) : Array (String × Bool) := Id.run do
  if !s.mathActive then return #[]
  let rows := s.viewRows (layout s).text.h
  let mut out := #[]
  for (line, k) in rows.rows do
    if k != 0 then continue
    for sp in s.cur.math.on line do
      if sp.display || sp.singleLine then out := out.push (sp.tex, sp.display)
  return out

/-- The formulas of a Markdown preview tab, when it is the active tab. -/
def mathPreviewTab (s : State) : Array (String × Bool) :=
  if s.mathPreview && s.cur.kind.isMarkdown then s.cur.md.math else #[]

/-- The formulas to render now (marked `pending`), with the state that knows they are asked: those
on screen that LeAnTeX does not draw (none with the engine `lean`) and whose key is unknown. Each
key asked is remembered by its formula (`mathPrev`), so that the bitmap drawn in the old ink is
shown while the one in a new ink is on its way. -/
def mathRequests (s : State) : State × Array MathReq := Id.run do
  if !s.mathBitmaps then return (s, #[])
  let mut want := s.mathVisible ++ s.mathPreviewTab
  if s.isSplit then
    let s2 := s.inactiveLook
    want := want ++ s2.mathVisible ++ s2.mathPreviewTab
  want := if s.mathLeanOn && s.mathEngine == .lean then #[] else
    want.filter fun (t, d) => (s.texDrawn? t d).isNone
  if want.isEmpty then return (s, #[])
  let size := (s.pxGeom.map (·.fontPt)).getD 12
  let mut imgs := s.mathImgs
  let mut prev := s.mathPrev
  if imgs.size > mathKeep then
    let keys := want.map fun (t, d) => s.mathKeyOf t d
    imgs := imgs.filter fun k _ => keys.contains k
    prev := prev.filter fun _ ks => ks.any keys.contains
  let mut reqs : Array MathReq := #[]
  for (tex, display) in want do
    let key := s.mathKeyOf tex display
    if imgs.contains key then continue
    imgs := imgs.insert key (.pending s.nowMs)
    let ak := s.mathKeyAnyInk tex display
    prev := prev.insert ak (#[key] ++ ((prev[ak]?.getD #[]).filter (· != key)).extract 0 3)
    reqs := reqs.push { key, tex, display, sizePt := size, color := s.theme.editor.fg }
  if reqs.isEmpty && imgs.size == s.mathImgs.size then return (s, #[])
  return ({ s with mathImgs := imgs, mathPrev := prev }, reqs)

/-- Take the renderer's answers. -/
def mathResults (s : State) (rs : Array MathResult) : State := Id.run do
  if rs.isEmpty then return s
  let mut imgs := s.mathImgs
  for r in rs do
    imgs := if r.lost then imgs.erase r.key
      else imgs.insert r.key (if r.ok then .ready r.w r.h else .failed r.err)
  let s' := { s with mathImgs := imgs, mathGen := s.mathGen + 1 }
  -- taller blocks above the caret can push it off the screen: keep it there (as `prepareFrame`)
  if !s'.mathActive then return s'
  let p := s'.buf.cur
  let h := (layout s').text.h
  if p.line < s'.scrollLine || p.line ≥ s'.scrollLine + h ||
      ((s'.viewRows h).rowOf? p.line).isSome then s'
  else s'.ensureVisible

/-- The formula under screen cell (`col`, `row`) of the editor: a concealed one, one KaTeX failed
on (its source), or the display block a block row shows. -/
def mathSpanAtCell? (s : State) (col row : Nat) : Option MathSpan := do
  if !s.mathActive then none
  let t := (layout s).text
  if col < t.x || row < t.y || col ≥ t.x + t.w then none
  let (line, k) ← (s.viewRows t.h).rowAt (row - t.y)
  if k > 0 then return (← s.mathBlockAt? line k).1
  let m := s.lineMap line
  let dc := col - t.x
  let mut acc := 0
  for seg in m.segs do
    match seg with
    | .conceal sp n =>
      if dc < acc + n then return sp
      acc := acc + n
    | .text a b =>
      let w := Ideil.Term.listWidth (m.chars.extract a b).toList
      if dc < acc + w then
        let c := m.toBuffer dc 0
        return ← (s.cur.math.on line).find? fun sp =>
          sp.singleLine && sp.start ≤ c && c < sp.stop && (s.mathError? sp).isSome
      acc := acc + w
  none

/-- The source of span `sp` as written (its lines joined). -/
def mathSource (s : State) (sp : MathSpan) : String :=
  if sp.singleLine then
    String.ofList (((s.buf.getLine sp.line).toList.drop sp.start).take (sp.stop - sp.start))
  else
    let first := String.ofList ((s.buf.getLine sp.line).toList.drop sp.start)
    let mid := (List.range (sp.stopLine - sp.line - 1)).map fun i => s.buf.getLine (sp.line + 1 + i)
    let last := String.ofList ((s.buf.getLine sp.stopLine).toList.take sp.stop)
    "\n".intercalate (first :: mid ++ [last])

/-- The hover a resting mouse shows over the formula at (`col`, `row`): its source, and KaTeX's
message when it failed. -/
def mathHover? (s : State) (col row : Nat) : Option HoverState := do
  let sp ← s.mathSpanAtCell? col row
  let doc := match s.mathError? sp with
    | some e => mathErrorText e
    | none => ""
  let h : UIHover := { signature := s.mathSource sp, doc }
  return Hover.ofAnswer h ⟨sp.line, sp.start⟩ (byMouse := true) (layout s).text.w

/-- The Markdown preview's formulas (`Markdown.render`): `none` with the math preview off; else a
formula's (key, cells, rows): at once for one LeAnTeX draws, once its bitmap is drawn for the
others (the approximation until then, and always in the terminal). -/
def mdLook (s : State) : Option Markdown.MathLook :=
  if !s.mathPreview then none else some fun tex display =>
    match s.pxGeom with
    | none => none
    | some g =>
      match s.texDrawn? tex display with
      | some l =>
        let em := s.texEmFor l display
        some (TexMath.key tex display, cellsOfPt100 (l.widthAt em) g.cellW,
          cellsOfPt100 (l.extent em) g.cellH)
      | none =>
        match s.mathImgKeyOf? tex display with
        | some (key, .ready w h) =>
          some (key, MathImg.cellsFor w g.cellW, MathImg.rowsFor h g.cellH)
        | _ => none

/-- The cell rectangles (x, y, w, h) of the drawn formulas of the editor, in screen order:
concealed inline spans, then display blocks (the scripted GUI's `math:<i>` targets). -/
def mathCellRects (s : State) : Array (Nat × Nat × Nat × Nat) := Id.run do
  if !s.mathActive then return #[]
  let t := (layout s).text
  let rows := s.viewRows t.h
  let mut out := #[]
  for h : r in [0:rows.rows.size] do
    let (line, k) := rows.rows[r]
    if k == 0 then
      let mut x := 0
      for seg in (s.lineMap line).segs do
        match seg with
        | .conceal _ n =>
          if n > 0 && x < t.w then out := out.push (t.x + x, t.y + r, min n (t.w - x), 1)
          x := x + n
        | .text a b =>
          x := x + Ideil.Term.listWidth (((s.lineMap line).chars.extract a b).toList)
    else if let some (sp, 0) := s.mathBlockAt? line k then
      let lead := ((s.buf.getLine sp.line).toList.takeWhile (· == ' ')).length + 2
      if lead ≥ s.scrollCol && lead - s.scrollCol < t.w then
        out := out.push
          (t.x + lead - s.scrollCol, t.y + r, t.w - (lead - s.scrollCol), s.mathBlockRows sp)
  return out

/-- Formulas known: ready (bitmaps drawn, and formulas LeAnTeX laid out), pending (bitmaps), failed
(bitmaps, and formulas LeAnTeX rejects with the engine `lean`). -/
def mathCounts (s : State) : Nat × Nat × Nat :=
  let b := s.mathImgs.fold (init := (0, 0, 0)) fun (r, p, f) _ v => match v with
    | .ready .. => (r + 1, p, f)
    | .pending _ => (r, p + 1, f)
    | .failed _ => (r, p, f + 1)
  if !s.mathLeanOn then b else
  s.texCache.fold (init := b) fun (r, p, f) k e =>
    match e, TexMath.ofKey? k with
    | .ok l, _ => if s.mathEngine == .lean || l.exact then (r + 1, p, f) else (r, p, f)
    | .error _, _ => if s.mathEngine == .lean then (r, p, f + 1) else (r, p, f)

end State

end Ideil.UI
