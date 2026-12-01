/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Wheel

/-!
# Smooth scroll: the ease of a scroll to its target

The setting `smoothScrolling` is the `editor.smoothScrolling` of VS Code, off by default. When it is
on, these move the view to its target over 125 ms, not at once:

* a mouse-wheel notch;
* in the editor, a key or a jump that scrolls. Examples are Page Up, Page Down, a caret moved off
  the view, Go to Line and a search hit.

This is what the `Scrollable` of VS Code does with `smoothScrollDuration` 125. IDEiL does not ease
the precise deltas of a trackpad, a press on the scroll bar, a thumb drag and a resize. The figures
were observed in VS Code at a fixed revision (`docs/design/scrolling.md`).

**The curve** is the `easeOutCubic` of VS Code. At a fraction `f` of the duration, the view went
`1 - (1 - f)³` of the way, so it starts fast and settles.

A distance of more than two and a half views (a jump) is made of two such eases (`createComposed`).
The first third of the time covers three quarters of a view from the start. The rest covers the last
three quarters of a view into the target. The middle is skipped.

The positions are whole points (the integer scroll positions of VS Code), cut toward the start. The
end is exactly the target (proved: `IdeilProofs.UI.SmoothScroll.pos_done`).

**A second notch during an ease** starts a new ease, from where the view is to the old target plus
the notch. It again takes 125 ms. This is the `combine` of VS Code: the wheel adds to the future
position.

The positions here are plain integers in any unit. The positions of the editor are hundredths of a
point, rounded to whole points by `step`. The reducer keeps the eases (`SmoothState`), and the tick
of the shell advances them (`Ideil.UI.RunSmooth`).

## Main definitions

* `durationMs`, `composeViews`, `cutPct`: the constants.
* `outCubic`: the curve as a fraction, in parts of `den`.
* `Ease`, `Ease.pos`, `Ease.over`, `Ease.retarget`: an ease and its position at a time.
* `WheelRun`, `SmoothState`: what the reducer keeps of the eases in progress.

## References

The duration, the curve and the composition are ported (the logic, not the text) from Code-OSS:
`src/vs/base/common/scrollable.ts` (`SmoothScrollingOperation`, `createEaseOutCubic`,
`createComposed`) and `src/vs/base/browser/ui/scrollbar/scrollableElement.ts`
(`mouseWheelSmoothScroll`, `isPhysicalMouseWheel`). Copyright (c) 2015 - present Microsoft
Corporation, MIT license (`docs/THIRD-PARTY.md`, "VS Code layout and scrolling logic (ported)").
-/

namespace Ideil.UI.SmoothScroll

open Ideil.Term

/-- The duration of an ease in milliseconds: the `smoothScrollDuration` of VS Code with smooth
scroll on. -/
def durationMs : Nat := 125

/-- A distance of more than this many views, in tenths, eases as two parts (VS Code: 2.5). -/
def composeViews : Nat := 25

/-- The share of the time that the first part of a composed ease takes, in hundredths (VS Code:
0.33). -/
def cutPct : Nat := 33

/-- The cubic ease-out at `t` of `d` (clamped to `d`), as a fraction in parts of `d³`:
`d³ - (d - t)³`. -/
def outCubic (t d : Nat) : Nat :=
  let t := min t d
  d ^ 3 - (d - t) ^ 3

/-- `a + (b - a) × num / den`, cut toward `a`. -/
def lerp (a b : Int) (num den : Nat) : Int :=
  let dv : Int := b - a
  let q := (dv.natAbs * num) / max den 1
  if dv ≥ 0 then a + q else a - q

/-- One ease of a scroll position from `start` to `target`. -/
structure Ease where
  /-- Where the ease starts. -/
  start : Int
  /-- Where it ends. -/
  target : Int
  /-- When it started (ms). -/
  t0 : Nat
  /-- How long it takes (ms). -/
  dur : Nat := durationMs
  /-- The height of the view in the unit of the positions (0: never composed). -/
  view : Nat := 0
deriving Repr, BEq, Inhabited

namespace Ease

/-- True if the ease is over at `now`. -/
def over (e : Ease) (now : Nat) : Bool := now ≥ e.t0 + e.dur

/-- One cubic ease-out from `a` to `b` at `t` of `d`. -/
def part (a b : Int) (t d : Nat) : Int := lerp a b (outCubic t d) (max d 1 ^ 3)

/-- The position at `now`. When the ease is over, this is the target. Before that, it is the cubic
ease-out of the time gone. Over more than `composeViews` tenths of a view, it is the composed ease.
This is three quarters of a view from the start in the first `cutPct` of the time. Then it is from
three quarters of a view before the target to the target. -/
def pos (e : Ease) (now : Nat) : Int :=
  if e.over now then e.target else
  let t := now - min now e.t0
  let dist := (e.target - e.start).natAbs
  if e.view == 0 || dist * 10 ≤ e.view * composeViews then part e.start e.target t e.dur else
  let q : Int := e.view * 3 / 4
  let up := e.target < e.start
  let stop1 := if up then e.start - q else e.start + q
  let stop2 := if up then e.target + q else e.target - q
  -- the first part's time: `cutPct` of the duration
  let cut := e.dur * cutPct / 100
  if t < cut then part e.start stop1 t cut
  else part stop2 e.target (t - cut) (e.dur - min e.dur cut)

/-- A new ease from the position `cur` to `target`, which starts at `now` with the same duration and
view. This is the `combine` of VS Code: a notch during an ease adds to its target, and starts again
from where the view is. -/
def retarget (e : Ease) (cur target : Int) (now : Nat) : Ease :=
  { e with start := cur, target, t0 := now }

end Ease

/-- An eased wheel scroll of a surface other than the focused editor. The shell posts its distance
frame by frame, as wheel events of `easedPt` points. They go through the own wheel arm of the
surface (`m`, the notch that started it). Thus each surface keeps its own clamp and row rules. -/
structure WheelRun where
  /-- The surface that took the notch. -/
  sf : Wheel.Surface
  /-- The event of the notch (its point, its modifiers): the template of the posted events. -/
  m : Mouse
  /-- The ease of the distance from 0 to the whole distance of the run, in points. -/
  ease : Ease
  /-- The points posted so far. -/
  posted : Int := 0
  /-- What the surface showed when the notch came (`State.surfaceOwner`: the document of an editor
  or of the infoview, or the tab of the panel). The run ends when the surface shows something else.
  -/
  owner : String := ""
deriving Repr, Inhabited

/-- The ease of the focused editor: its scroll position in hundredths of a point, set frame by
frame.

* `group` and `path` name the document to which it belongs. A tab closed before it moves the index
  of the tab, not the ease.
* `last` is the position that the ease set last. Another change of the position, a press or a
  resize, ends the ease. -/
structure EditorRun where
  /-- The ease of the scroll position (hundredths of a point, with whole points between the ends).
  -/
  ease : Ease
  /-- The editor group. -/
  group : Nat
  /-- The path of the document (one tab for each path in a group). -/
  path : System.FilePath
  /-- The position the ease set last. -/
  last : Nat
deriving Repr, Inhabited

/-- The eases in progress: the ease of the focused editor, and the wheel runs of the other surfaces.
-/
structure SmoothState where
  /-- The ease of the focused editor. -/
  editor? : Option EditorRun := none
  /-- The wheel runs of the other surfaces, one for each surface. -/
  runs : Array WheelRun := #[]
  /-- The clock of the tick that began the batch of events of the shell, when the eases wait to be
  advanced after the batch (`State.easeFrame`). Thus the presses of the batch meet what was drawn.
  -/
  due : Option Nat := none
deriving Repr, Inhabited

/-- True if an ease is in progress (then the shell draws each refresh). -/
def SmoothState.active (st : SmoothState) : Bool := st.editor?.isSome || !st.runs.isEmpty

/-- The position of the editor at `now` from an ease, in hundredths of a point. When the ease is
over, this is the target. Otherwise, it is the eased distance cut to whole points from the start. -/
def step (e : Ease) (now : Nat) : Int :=
  if e.over now then e.target else
  let p := e.pos now
  let d := p - e.start
  e.start + (if d ≥ 0 then (d / 100) * 100 else -((-d) / 100 * 100))

end Ideil.UI.SmoothScroll
