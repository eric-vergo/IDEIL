/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Wheel
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the wheel

Every scrollable surface turns wheel events into rows through `WheelState.take`; a stream of
notches and trackpad deltas of any sizes, directions, modifiers and surfaces must neither lose
distance nor scroll backwards.

* `wheel-rows`: over any stream of events, for each run of events on one surface, the rows moved
  times the row height plus the remainder carried equals the distance of the run's events; the
  remainder stays under one row; an event never moves the surface against its direction.
* `wheel-notches`: a stream of plain notches (no other axis, whole steps) is classified as a
  physical wheel from its second event on, and a notch then scrolls 50 points (250 with Option).
-/

namespace LeanTests.Fuzz.Wheel

open Ideil.Term Ideil.UI
open LeanTests.Fuzz

/-- One wheel event of an input: four bytes (direction and Option, size, other axis, surface
and row height). -/
private def eventOf (b0 b1 b2 b3 : Nat) : Mouse × Wheel.Surface × Nat :=
  let kind := #[MouseKind.wheelUp, .wheelDown, .wheelLeft, .wheelRight][b0 % 4]!
  -- sizes: unknown (0), whole notches, precise deltas, momentum tails
  let amount := #[0, 100, 200, 300, 10, 1, 7, 33, 150, 1000][b1 % 10]! * (1 + b1 / 160)
  let cross := if b2 % 3 == 0 then b2 else 0
  let sf := #[Wheel.Surface.editor 0, .editor 1, .terminal, .pick, .infoview][b3 % 5]!
  let lineU := #[Wheel.cellRowU, Wheel.cellColU, 22 * Wheel.unitsPerPt, 1, 0, 7][b3 / 5 % 6]!
  ({ kind, col := 0, row := 0, amount, cross, mods := { alt := b0 / 4 % 2 == 1 } }, sf, lineU)

/-- The events of an input. -/
private def eventsOf (b : ByteArray) : Array (Mouse × Wheel.Surface × Nat) := Id.run do
  let mut out := #[]
  let mut i := 0
  while i + 3 < b.size do
    out := out.push (eventOf b[i]!.toNat b[i + 1]!.toNat b[i + 2]!.toNat b[i + 3]!.toNat)
    i := i + 4
  return out

/-- Rows, remainder and direction over a stream. A surface keeps one row height (the first its
events give), as a real surface does between two layouts. -/
private def wheelRows : Target := .pure "wheel-rows"
  "WheelState.take: rows × height + remainder = distance per run; |remainder| < row; no reversal"
  (Gen.bytesOver allBytes 120) fun b => Id.run do
    let mut w : WheelState := {}
    let mut heights : List (Wheel.Surface × Nat) := []
    -- the current run: its surface, the remainder before it, its rows and its distance
    let mut runAt : Option Wheel.Surface := none
    let mut runRows : Int := 0
    let mut runDist : Int := 0
    for (m, sf, lineU0) in eventsOf b do
      let lineU := (heights.lookup sf).getD lineU0
      if (heights.lookup sf).isNone then heights := (sf, lineU) :: heights
      let l : Int := max lineU 1
      w := w.accept m
      let d := w.distance m
      if runAt != some sf then
        runAt := some sf
        runRows := 0
        runDist := 0
      let (n, w') := w.take sf m lineU
      w := w'
      runRows := runRows + n
      runDist := runDist + d
      if runRows * l + w.acc != runDist then
        return some s!"run on {repr sf}: {runRows} rows × {l} + {w.acc} ≠ {runDist}"
      if w.acc.natAbs ≥ l.toNat then
        return some s!"remainder {w.acc} of a row of {l}"
      if n * d < 0 then
        return some s!"{n} rows for a distance of {d}"
    return none

/-- Plain notches: a physical wheel from the second on, 50 points each. -/
private def wheelNotches : Target := .pure "wheel-notches"
  "WheelState: plain notches are a physical wheel from the second on; 50 points (× 5 with Option)"
  (Gen.bytesOver allBytes 40) fun b => Id.run do
    let mut w : WheelState := {}
    let mut k := 0
    for x in b.toList do
      let x := x.toNat
      let kind := if x % 2 == 0 then MouseKind.wheelDown else .wheelUp
      let m : Mouse :=
        { kind, col := 0, row := 0, amount := #[0, 100][x / 2 % 2]!,
          mods := { alt := x / 4 % 2 == 1 } }
      w := w.accept m
      k := k + 1
      if k ≥ 2 && !w.physical then
        return some s!"notch {k} not classified as a physical wheel"
      let want : Int := Wheel.notchU * (if m.mods.alt then Wheel.fastFactor else 1)
      if k ≥ 2 && (w.distance m).natAbs != want.natAbs then
        return some s!"notch {k}: distance {w.distance m}, not {want}"
    return none

/-- This module's targets. -/
def targets : List Target := [wheelRows, wheelNotches]

end LeanTests.Fuzz.Wheel
