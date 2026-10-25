# WP-12: IR subset, allocation and calling-convention shortcuts

## IR subset

`IdeilNative.Lower` accepts only what scalar code produces after Lean's IR pipeline:
`vdecl` of `lit` (numeric) and `fap`, `jdecl`/`jmp`, `case`, `ret`. Everything else
(`ctor`, `proj`/`uproj`/`sproj`, `pap`/`ap`, `box`/`unbox`, `reset`/`reuse`, `isShared`,
string literals, `set`/`uset`/`sset`/`setTag`, `inc`/`dec`/`del`, `unreachable`, `ret` of an
erased value) and every non-scalar type (`object`, `tobject`, `tagged`, `erased`, `void`,
`float`, `float32`, `struct`, `union`) is a typed `LowerError` that names the construct, the
function and the variable. `ideil-native` prints two of them on every run, for `f1._boxed` and
`f14._boxed`, which are outside the subset by construction.

A `fap` is lowered only if its callee is a primitive in the table in `Lower.primOp`, or a
function of the same module that is itself being lowered. Calls to any other function (for
example a runtime `lean_*` symbol or another module's function) are rejected, although the
object writer already handles undefined symbols. `Nat`-typed code never reaches the backend:
in the IR it is `tobject`, so it is rejected by type, not silently truncated.

`case` alternatives compare the scrutinee with `CtorInfo.cidx`. That is right for `Bool` and
`Decidable` (`u8`), the only scalar `case`s the compiler emits. A `case` on an enum-like
inductive also has a `u8` scrutinee and works the same way, but the corpus does not test it.

## Allocation: all-spill

Every virtual register has its own stack slot, and each MIR instruction loads its operands into
`x9`/`x10` and stores `x11`. There is no liveness analysis, so there are no interference bugs
to have, and block-argument parallel moves are safe because all sources are loaded before any
destination is written. The cost is code size and speed: 1517 instructions for 27 functions,
several times what a register allocator would emit (not measured). Linear scan over `x9`..`x15` with these slots
as the spill area is the obvious next step. Its correctness can be checked by the same oracle
and driver, unchanged.

## Calling convention shortcuts

- At most 8 parameters, and at most 8 arguments per call or jump, all in `x0`..`x7`. No stack
  arguments. More is a typed error.
- Narrow (`u8`/`u16`/`u32`) parameters are zero-extended at the top of block 0, because Apple's
  arm64 ABI leaves their high bits unspecified. Narrow results are returned zero-extended to 64
  bits, which satisfies both Apple's ABI (the caller extends) and the C backend's callers. Call
  results are masked again after each `bl`.
- Only caller-saved registers (`x0`..`x11`) are used, so the prologue saves just `x29`/`x30`.
- A self call in tail position becomes a jump to block 0, as the C backend turns it into a loop,
  so deep recursion such as gcd or Collatz cannot overflow the stack. Other calls, including
  mutual tail calls, are real `bl`s.
- A call to a symbol defined in the same object is resolved at assembly time, with no
  relocation. That is what llvm-mc does without `.subsections_via_symbols`, so the bytes and
  the (empty) relocation table match the oracle. Calls to undefined symbols carry
  `ARM64_RELOC_BRANCH26`, and `run.sh` exercises them by linking a two-object split (`roots.o`
  plus `helpers.o`). We do not emit `.subsections_via_symbols`
  (`MH_SUBSECTIONS_VIA_SYMBOLS`), so `ld -dead_strip` treats the section as a single atom.
- Lean's `x / 0 = 0` and `x % 0 = x` need no branch. A64 `udiv` returns 0 for a zero divisor,
  and `msub` then gives `x - 0*0 = x`. `f11` tests both.
- Shift amounts are masked to `bits - 1` before `lsl`/`lsr`. That is Lean's `UIntN.shiftLeft`
  semantics, `a <<< (b % N)`. A64 itself would reduce the amount mod 64, which is wrong for
  narrow types.
