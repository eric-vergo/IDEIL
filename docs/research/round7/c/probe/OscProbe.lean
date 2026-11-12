-- Research probe (agent C, round 7): an OSC string of digits only (`ESC ] 0 BEL`), the one
-- out-of-range `get!` in `Vt.oscDispatch`; and an array read past its end, for comparison.
import Ideil.Term.Vt
def main : IO Unit := do
  let v := (Ideil.Term.Vt.VtScreen.new 20 4).feed (ByteArray.mk #[0x1b, 0x5d, 0x30, 0x07, 0x41])
  IO.println s!"title {v.title.quote} row0 {String.ofList (v.grid[0]!.toList.map (·.ch))}"
  let a : Array Nat := #[1]
  IO.println s!"array past end: {a[(← IO.monoMsNow) % 1 + 5]!}"
