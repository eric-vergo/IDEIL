import IdeilNative.MIR

/-! # IdeilNative.RegAlloc: all-spill allocation (WP-12)

Correctness first: every virtual register gets its own 8-byte stack slot, and the code
generator moves values through fixed scratch registers (`x9`, `x10`, `x11`) around each MIR
instruction, and through `x0`..`x7` for call and block arguments. There is no liveness analysis,
so there is nothing to get wrong about interference, and parallel moves (block arguments,
self tail calls) are trivially safe: all sources are loaded into registers before any
destination slot is written.

The frame (AAPCS64, 16-byte aligned):
```
  [x29 + 8]  saved x30 (lr)        <- frame record written by stp x29, x30, [sp, #-16]!
  [x29 + 0]  saved x29
  [sp + 8*r] slot of virtual register r, r < nregs; sp = x29 - frameBytes
```
Slots are addressed `[sp, #8*r]` (unsigned scaled 12-bit offset, so r ≤ 4095) and the frame is
allocated with one `sub sp, sp, #imm12`, so `frameBytes ≤ 4080`, i.e. at most 510 registers. -/

namespace IdeilNative.RegAlloc
open IdeilNative.MIR

structure Frame where
  /-- Bytes below the frame record, a multiple of 16. -/
  bytes : Nat
  deriving Repr

def maxRegs : Nat := 510

def frameOf (f : Fn) : Except String Frame :=
  if f.nregs > maxRegs then
    throw s!"{f.sym}: {f.nregs} virtual registers; the all-spill frame holds at most {maxRegs}"
  else
    pure { bytes := (f.nregs * 8 + 15) / 16 * 16 }

/-- Byte offset of `r`'s slot from `sp`. -/
def slot (r : Reg) : Nat := 8 * r

end IdeilNative.RegAlloc
