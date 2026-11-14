/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Wheel

/-!
# Smooth scrolling: the ease of a scroll to its target

With the `smoothScrolling` setting on (VS Code's `editor.smoothScrolling`; off by default), a
mouse-wheel notch, and in the editor a key or a jump that scrolls (Page Up / Page Down, a caret
moved off the view, Go to Line, a search hit), move the view to its target over 125 ms instead of
at once, as VS Code's `Scrollable` with `smoothScrollDuration` 125 does; a trackpad's precise
deltas, a press on the scroll bar, a thumb drag and a resize are not eased. The figures were
observed in the pinned VS Code (`docs/decisions/WP7-FE17-smooth-scrolling.md`).

**The curve** is VS Code's `easeOutCubic`: at a fraction `f` of the duration the view has gone
`1 - (1 - f)³` of the way, so it starts fast and settles. A distance of more than two and a half
views (a jump) is composed of two such eases (`createComposed`): the first third of the time
covers three quarters of a view from the start, the rest the last three quarters of a view into
the target, and the middle is skipped. The positions are whole points (VS Code's integer scroll
positions), cut toward the start; the end is the target exactly (`Ease.pos_done`).

**A second notch during an ease** starts a new ease from where the view is to the old target plus
the notch, again over 125 ms (VS Code's `combine`: the wheel adds to the future position).

The positions here are plain integers in any unit (the editor's are hundredths of a point, rounded
to whole points by `step`); the reducer keeps the eases (`SmoothState`) and the shell's tick
advances them (`Ideil.UI.RunSmooth`).

## Main definitions

* `durationMs`, `composeViews`, `cutPct`: the constants.
* `outCubic`: the curve as a fraction, in parts of `den`.
* `Ease`, `Ease.pos`, `Ease.over`, `Ease.retarget`: an ease and its position at a time.
* `WheelRun`, `SmoothState`: what the reducer keeps of the eases in progress.

## References

The duration, the curve and the composition are ported (logic, not text) from Code-OSS,
`src/vs/base/common/scrollable.ts` (`SmoothScrollingOperation`, `createEaseOutCubic`,
`createComposed`) and `src/vs/base/browser/ui/scrollbar/scrollableElement.ts`
(`mouseWheelSmoothScroll`, `isPhysicalMouseWheel`); Copyright (c) 2015 - present Microsoft
Corporation, MIT licence (`docs/THIRD-PARTY.md`, "VS Code layout and scrolling logic (ported)").
-/

namespace Ideil.UI.SmoothScroll

open Ideil.Term

/-- An ease's duration in milliseconds: VS Code's `smoothScrollDuration` with smooth scrolling
on. -/
def durationMs : Nat := 125

/-- A distance of more than this many views, in tenths, eases as two parts (VS Code: 2.5). -/
def composeViews : Nat := 25

/-- The share of the time the first part of a composed ease takes, in hundredths (VS Code: 0.33). -/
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
  /-- The view's height in the positions' unit (0: never composed). -/
  view : Nat := 0
deriving Repr, BEq, Inhabited

namespace Ease

/-- Whether the ease is over at `now`. -/
def over (e : Ease) (now : Nat) : Bool := now ≥ e.t0 + e.dur

/-- One cubic ease-out from `a` to `b` at `t` of `d`. -/
def part (a b : Int) (t d : Nat) : Int := lerp a b (outCubic t d) (max d 1 ^ 3)

/-- The position at `now`: the target once the ease is over; before, the cubic ease-out of the
time gone, or, over more than `composeViews` tenths of a view, the composed ease (three quarters
of a view from the start in the first `cutPct` of the time, then from three quarters of a view
before the target to it). -/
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

/-- A new ease from the position `cur` to `target`, starting at `now` with the same duration and
view (VS Code's `combine`: a notch during an ease adds to its target and starts again from where
the view is). -/
def retarget (e : Ease) (cur target : Int) (now : Nat) : Ease :=
  { e with start := cur, target, t0 := now }

/-- Over, an ease is at its target. -/
theorem pos_done (e : Ease) (now : Nat) (h : e.over now = true) : e.pos now = e.target := by
  simp [pos, h]

/-- At its start time an ease that is not composed is where it starts. -/
theorem pos_start (a b : Int) (t0 d : Nat) (hd : 0 < d) :
    ({ start := a, target := b, t0, dur := d } : Ease).pos t0 = a := by
  have : ¬ (t0 + d ≤ t0) := by omega
  simp [pos, over, part, lerp, outCubic, this]

end Ease

/-- An eased wheel scroll of a surface other than the focused editor: the shell posts its distance
frame by frame as wheel events of `easedPt` points through the surface's own wheel arm (`m`, the
notch that started it), so every surface keeps its own clamp and row rules. -/
structure WheelRun where
  /-- The surface that took the notch. -/
  sf : Wheel.Surface
  /-- The notch's event (its point, its modifiers): the template of the posted events. -/
  m : Mouse
  /-- The ease of the distance from 0 to the run's whole distance, in points. -/
  ease : Ease
  /-- The points posted so far. -/
  posted : Int := 0
  /-- What the surface showed when the notch came (`State.surfaceOwner`: the document of an
  editor or of the infoview, the panel's tab): the run ends when the surface shows another. -/
  owner : String := ""
deriving Repr, Inhabited

/-- The focused editor's ease: its scroll position in hundredths of a point, set frame by frame;
`group` and `path` name the document it belongs to (a tab closed before it moves the tab's index,
not the ease), `last` the position the ease set last (another change of the position, a press or a
resize, ends the ease). -/
structure EditorRun where
  /-- The ease of the scroll position (hundredths of a point; whole points between the ends). -/
  ease : Ease
  /-- The editor group. -/
  group : Nat
  /-- The document's path (one tab per path in a group). -/
  path : System.FilePath
  /-- The position the ease set last. -/
  last : Nat
deriving Repr, Inhabited

/-- The eases in progress: the focused editor's, and the wheel runs of the other surfaces. -/
structure SmoothState where
  /-- The focused editor's ease. -/
  editor? : Option EditorRun := none
  /-- The other surfaces' wheel runs, one per surface. -/
  runs : Array WheelRun := #[]
  /-- The clock of the tick that began the shell's batch of events, while the eases wait to be
  advanced after the batch (`State.easeFrame`): the batch's presses meet what was drawn. -/
  due : Option Nat := none
deriving Repr, Inhabited

/-- Whether an ease is in progress (the shell then draws every refresh). -/
def SmoothState.active (st : SmoothState) : Bool := st.editor?.isSome || !st.runs.isEmpty

/-- The editor's position at `now` from an ease in hundredths of a point: the target once over,
else the eased distance cut to whole points from the start. -/
def step (e : Ease) (now : Nat) : Int :=
  if e.over now then e.target else
  let p := e.pos now
  let d := p - e.start
  e.start + (if d ≥ 0 then (d / 100) * 100 else -((-d) / 100 * 100))

end Ideil.UI.SmoothScroll
