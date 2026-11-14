/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input

/-!
# The wheel: one path from a scroll event to a scroll distance

Every scrollable surface (the editor in both axes and both groups, the infoview, the panel's
lists and build output, the Explorer tree, the terminal, Welcome, the popups, the pickers, the
tab strip, the key reference, the theme editor's list) turns a wheel event into rows with
`WheelState.take`, so a notch scrolls the same distance everywhere and nothing is dropped.

**Distance**, as VS Code's scrollable element computes it: a mouse notch is 50 points
(`notchU`), a precise (trackpad) delta scrolls 1.25 points a point (`trackpadPct`), Option (Alt)
multiplies by 5 (in the terminal too), and only the event's predominant axis scrolls (the C
layer delivers both axes of one OS event, `IdeilGui.Mouse.decode` keeps the larger and records
the other as `Mouse.cross`). Smooth scrolling is off, as in VS Code's editor by default.

**Rows.** Until the surfaces scroll by points, the distance is applied in whole rows of the
surface's row height (`lineU`): the remainder is carried to the next event of the same surface
and axis (`advance`), so N notches travel N × 50 points to within one row, whatever the row
height. A small event in the direction of travel that would move nothing rounds to one row
away from zero (VS Code: "otherwise low speed scrolling will never scroll") and the overshoot is
carried as a negative remainder, so a slow stream still travels exactly its distance.
`advance_total` states the bookkeeping: rows × row height + remainder = the remainder before +
the event's distance.

**Notch or precise.** GLFW passes only the delta: it multiplies a precise delta by 0.1 and drops
the event's precise and phase flags. Without new native code the kind is inferred from the
deltas' shape by a port of VS Code's `MouseWheelClassifier` (`accept`, `isPhysical`): the last
five events, each scored (both axes: a trackpad; a non-integer delta: likelier a trackpad; a
multiple of the previous delta: likelier a wheel), averaged with weights ½, ¼, …; a score of at
most ½ is a physical wheel. A delta of unknown size (`Mouse.amount` 0: a terminal's SGR report, a
scripted `wheel` step) is one notch.

Units: distances in wheel units of 1/600 point (`unitsPerPt`: a notch, three terminal rows,
four terminal columns and a trackpad's tenth of a point at 1.25 are all whole numbers of them, so
nothing drifts); event sizes in hundredths of a GLFW step (`Mouse.amount`: a notch 100, a precise
delta of p points 10 × p).

## Main definitions

* `unitsPerPt`, `notchU`, `trackpadPct`, `preciseU`, `fastFactor`, `cellRowU`, `cellColU`: the
  constants; the pixel surfaces' row heights (`pickRowPt` …).
* `Surface`: the scrollable surfaces, the key of the carried remainder.
* `Item`, `scoreOf`, `weighted`, `isPhysical`: the classifier.
* `distanceU`, `advance`: an event's distance and its rows with the remainder.
* `WheelState`, `WheelState.accept`, `WheelState.take`: the state the reducer keeps.

## References

The constants and the classifier are ported (logic, not text) from Code-OSS,
`src/vs/base/browser/ui/scrollbar/scrollableElement.ts` (`MouseWheelClassifier`,
`SCROLL_WHEEL_SENSITIVITY`, `_onMouseWheel`) and `src/vs/base/browser/mouseEvent.ts`, commit
`ba311972`; Copyright (c) 2015 - present Microsoft Corporation, MIT licence (`docs/THIRD-PARTY.md`,
"VS Code layout and scrolling logic (ported)"). The decision: `docs/decisions/WP7-FE5-wheel.md`.
-/

namespace Ideil.UI

open Ideil.Term

namespace Wheel

/-- Wheel units in a point: 600, so that a notch, a third and a quarter of it and a trackpad's
tenth of a point at `trackpadPct` are whole numbers. -/
def unitsPerPt : Nat := 600

/-- One mouse notch: 50 points (VS Code's `SCROLL_WHEEL_SENSITIVITY`), in wheel units. -/
def notchU : Nat := 50 * unitsPerPt

/-- Points scrolled per point of a precise (trackpad) delta, in percent: 125, VS Code's apparent
speed. The figure is inferred, not measured: Chromium reports a trackpad's pixels and VS Code's
scrollable element divides them by 40 (`deltaY / 40`) and scrolls 50 pixels a unit, so 1.25 pixels
a pixel; no trackpad was measured against VS Code (its harness posts notches only). -/
def trackpadPct : Nat := 125

/-- Wheel units per hundredth of a GLFW step of a precise delta: GLFW multiplies a precise
delta of p points by 0.1, so p points arrive as 10 × p hundredths of a step, each a tenth of a
point times `trackpadPct`. -/
def preciseU : Nat := unitsPerPt * trackpadPct / 1000

/-- Option (Alt) multiplies the distance (VS Code's `fastScrollSensitivity`). -/
def fastFactor : Nat := 5

/-- A terminal cell row (no point size): three rows a notch, as the terminal UI always had. -/
def cellRowU : Nat := notchU / 3

/-- A terminal cell column: four columns a notch (the horizontal wheel). -/
def cellColU : Nat := notchU / 4

/-- The pixel quick pick's row height in points (`PxPick.rowH`; the wheel's module sits below the
painters, a test keeps the two equal). -/
def pickRowPt : Nat := 22

/-- The pixel context menu's row height in points (`PxMenu.rowH`). -/
def menuRowPt : Nat := 24

/-- The pixel key reference's row height in points (`PxHelp.rowH`). -/
def helpRowPt : Nat := 22

/-- The pixel theme editor's list row height in points (`PxThemeEd.rowH`). -/
def themeRowPt : Nat := 22

/-- The pixel Welcome page's item row height in points (`PxWelcome.rowH`). -/
def welcomeRowPt : Nat := 24

/-- The classifier's memory (VS Code keeps five events). -/
def ringSize : Nat := 5

/-- A scrollable surface: the key of the carried remainder (an event on another surface, or
the other axis, starts from zero). -/
inductive Surface
  /-- The editor of group `g`, vertically. -/
  | editor (g : Nat)
  /-- The editor of group `g`, sideways (the horizontal wheel, Shift-wheel). -/
  | editorCols (g : Nat)
  /-- The infoview. -/
  | infoview
  /-- The build panel's output. -/
  | panelBuild
  /-- A panel list (Problems, References, Search results, Audit, Sorries). -/
  | panelList
  /-- The Explorer tree. -/
  | tree
  /-- The OUTLINE section. -/
  | outline
  /-- The terminal's scrollback (or the keys it sends in the alternate screen). -/
  | terminal
  /-- The scratchpad's rows. -/
  | scratch
  /-- The Welcome page. -/
  | welcome
  /-- The quick pick and the other pickers. -/
  | pick
  /-- The completion popup. -/
  | completion
  /-- The hover box. -/
  | hover
  /-- A context menu taller than its box. -/
  | menu
  /-- The key reference. -/
  | help
  /-- The theme editor's slot list. -/
  | themeList
  /-- The theme editor's colour picker (a spinner: steps of value, not rows). -/
  | picker
  /-- An image tab (zoom steps). -/
  | image
  /-- The tab strip (points). -/
  | tabStrip
  /-- The Library page. -/
  | library
  /-- A dialog's body taller than its box (`PxDialog.scrollMax`). -/
  | dialog
deriving BEq, Repr, Inhabited

/-! ### The classifier -/

/-- One event as the classifier remembers it: the sizes of both axes (hundredths of a step) and
its score in quarters (0: a physical wheel … 4: a trackpad). -/
structure Item where
  /-- The horizontal size. -/
  x : Nat
  /-- The vertical size. -/
  y : Nat
  /-- The score in quarters, 0 … 4. -/
  score : Nat := 0
deriving BEq, Repr, Inhabited

/-- A size is an integer number of steps (VS Code's `_isAlmostInt`: within 0.01). -/
def whole (a : Nat) : Bool := a % 100 == 0

/-- VS Code's `_computeScore`, in quarters: both axes → 4 (a trackpad); else 2, plus 1 for a
non-integer size, minus 2 when both axes are multiples of the previous event's (each at least one
step), clamped to 0 … 4. One deviation: the multiple rule counts only between two events of whole
steps (a wheel's deltas are whole). VS Code only picks smooth or immediate scrolling by the
verdict; here it picks the distance (a step is 50 points or 10), and with the rule as written a
trackpad delta of a multiple of 10 points after a small one (3.0 steps after 0.1), or a small one
after it (0.9 after 1.0), would count as a wheel and move five times too far. -/
def scoreOf (it : Item) (prev? : Option Item) : Nat :=
  if it.x > 0 && it.y > 0 then 4 else
  let s := 2 + (if whole it.x && whole it.y then 0 else 1)
  match prev? with
  | none => s
  | some p =>
    if !(whole p.x && whole p.y && whole it.x && whole it.y) then s else
    let mnx := max (min it.x p.x) 100
    let mny := max (min it.y p.y) 100
    if (max it.x p.x) % mnx == 0 && (max it.y p.y) % mny == 0 then s - min s 2 else s

/-- The weighted score in sixteenths: the newest event (the list's head) weighs ½, the next ¼, …,
the oldest the weight that is left (VS Code's `isPhysicalMouseWheel` loop). `k` is the newest
event's index. -/
def weighted : List Item → Nat → Nat
  | [], _ => 0
  | [i], k => i.score * (16 / 2 ^ k)
  | i :: rest, k => i.score * (16 / 2 ^ (k + 1)) + weighted rest (k + 1)

/-- A physical wheel: the weighted score is at most ½ (8 sixteenths × 4 quarters = 32). No events
yet: not physical, as VS Code. -/
def isPhysical (ring : List Item) : Bool :=
  !ring.isEmpty && weighted ring 0 ≤ 32

/-! ### Distance and rows -/

/-- The distance of one event of `amount` hundredths of a step (0: one notch), in wheel units: a
notch is `notchU` a step, a precise delta 1.25 points a point (`preciseU`); `fast` (Option) × 5. -/
def distanceU (amount : Nat) (physical fast : Bool) : Nat :=
  let d := if amount == 0 then notchU else
    if physical then amount * notchU / 100 else amount * preciseU
  if fast then d * fastFactor else d

/-- The rows a signed distance `d` moves a surface whose rows are `lineU` high, given the
remainder `acc` carried so far, and the new remainder. Whole rows of `acc + d`, toward zero; when
that is none but the total points the way `d` does, one row (rounded away from zero) and the
overshoot carried. -/
def advance (acc d : Int) (lineU : Nat) : Int × Int :=
  let l : Int := max lineU 1
  let t := acc + d
  let n := t.tdiv l
  let n := if n == 0 && t * d > 0 then (if d > 0 then 1 else -1) else n
  (n, t - n * l)

/-- The rows and the remainder account for the whole distance. -/
theorem advance_total (acc d : Int) (lineU : Nat) :
    (advance acc d lineU).1 * max (lineU : Int) 1 + (advance acc d lineU).2 = acc + d := by
  simp only [advance]
  omega

end Wheel

/-- What the reducer keeps of the wheel: the classifier's last events and verdict, and the
remainder carried for the surface and axis that took the last event. -/
structure WheelState where
  /-- The last events, newest first (at most `Wheel.ringSize`). -/
  ring : List Wheel.Item := []
  /-- The last event came from a physical wheel (`Wheel.isPhysical` after it). -/
  physical : Bool := true
  /-- The remainder in wheel units (signed: + down / right). -/
  acc : Int := 0
  /-- The surface the remainder belongs to. -/
  at? : Option Wheel.Surface := none
deriving Repr, Inhabited

namespace WheelState

/-- Whether `m` is a wheel event. -/
def isWheel (m : Mouse) : Bool :=
  m.kind == .wheelUp || m.kind == .wheelDown || m.kind == .wheelLeft || m.kind == .wheelRight

/-- The classifier takes one OS event (`m`, its predominant axis, with `Mouse.cross` the other
axis); called once per event, before any surface takes it (`State.update`). Other events leave
the state unchanged. -/
def accept (w : WheelState) (m : Mouse) : WheelState :=
  if !isWheel m then w else
  let a := if m.amount == 0 then 100 else m.amount
  let vertical := m.kind == .wheelUp || m.kind == .wheelDown
  let it : Wheel.Item := if vertical then { x := m.cross, y := a } else { x := a, y := m.cross }
  let it := { it with score := Wheel.scoreOf it w.ring.head? }
  let ring := (it :: w.ring).take Wheel.ringSize
  { w with ring, physical := Wheel.isPhysical ring }

/-- The event's signed distance in wheel units (+ down / right); `fast` lets Option
multiply it. -/
def distance (w : WheelState) (m : Mouse) (fast : Bool := true) : Int :=
  -- an eased notch's frame (`Mouse.easedPt`): its points as they are
  let d : Int := if m.easedPt > 0 then m.easedPt * Wheel.unitsPerPt else
    Wheel.distanceU m.amount (m.amount == 0 || w.physical) (fast && m.mods.alt)
  if m.kind == .wheelUp || m.kind == .wheelLeft then -d else d

/-- Surface `sf`, whose rows are `lineU` wheel units high, takes wheel event `m`: the
rows to move (signed: + down / right) and the state with the new remainder. `fast := false` for
a surface where Option keeps its own meaning. -/
def take (w : WheelState) (sf : Wheel.Surface) (m : Mouse) (lineU : Nat) (fast : Bool := true) :
    Int × WheelState :=
  let acc := if w.at? == some sf then w.acc else 0
  let (n, rem) := Wheel.advance acc (w.distance m fast) lineU
  (n, { w with acc := rem, at? := some sf })

end WheelState

end Ideil.UI
