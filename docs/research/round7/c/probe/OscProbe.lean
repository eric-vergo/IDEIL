/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Vt

/-!
# OSC probe

An OSC string of digits only (`ESC ] 0 BEL`), which reached the one out-of-range `get!` in
`Vt.oscDispatch` when the probe was written; and an array read past its end, for comparison.
-/

def main : IO Unit := do
  let v := (Ideil.Term.Vt.VtScreen.new 20 4).feed (ByteArray.mk #[0x1b, 0x5d, 0x30, 0x07, 0x41])
  IO.println s!"title {v.title.quote} row0 {String.ofList (v.grid[0]!.toList.map (·.ch))}"
  let a : Array Nat := #[1]
  IO.println s!"array past end: {a[(← IO.monoMsNow) % 1 + 5]!}"
