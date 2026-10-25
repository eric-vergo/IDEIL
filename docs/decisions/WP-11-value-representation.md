# WP-11: value representation and evaluation shortcuts in `Ideil.Rt.Interp`

## What
* **One numeric shape.** Every unsigned scalar (`u8`, `u16`, `u32`, `u64`, `usize`), `Bool`,
  `Char`, enum tags, scalar ("tagged") constructors such as `List.nil` / `Option.none`, and every
  `Nat` is `Value.num n` with `n : Nat`. The primitive that produces a fixed-width value keeps it
  in range (`UInt64.add` wraps mod 2^64, etc.), so the IR's type annotations are not needed at
  run time.
* **Boxing is the identity.** `box`/`unbox` return their argument. A call to `f._boxed` uses
  `f._boxed`'s own IR when present and falls back to `f` otherwise.
* **`Nat` is the toolchain's `Nat`** (GMP in the runtime), not `Ideil.Rt.Bignum`. Bignum is
  differentially tested in WP-09 and could replace it, but every Nat primitive would then go
  through `Big.ofNat`/`toNat` at the boundary (literals, `Nat.repr`, comparisons with
  `Array.size`) for no gain in this WP. Switching is local to `Prim.natPrims`.
* **Constructor objects** are `Value.ctor tag objs scalars`. The scalar area is a list of
  `(byteOffset, value)`: `uset x[i]`/`uproj[i]` use offset `8 * i`, `sset x[n, o]`/`sproj[n, o]`
  use `8 * n + o`, the same arithmetic as `lean.h` on a 64-bit target. Reads and writes always
  use the same `(n, o)` pair, so no byte-level packing is needed.
* **Other objects:** `Value.int` (`Int`), `Value.float`, `Value.str`, `Value.arr`, `Value.barr`
  (`ByteArray`, only produced by `String.toUTF8`), `Value.pap f arity args` (closures and partial
  applications; over-application calls with `arity` arguments and applies the result to the
  rest), `Value.thunk` (forced eagerly), `Value.irr` (`box(0)` / erased).
* **Memory operations.** `inc`/`dec`/`del` are no-ops; `isShared` is always `false`; `reset`
  yields `◾` and `reuse` allocates a fresh constructor. Values are immutable, so a destructive
  `set`/`setTag`/`uset`/`sset` rebinds the variable to an updated copy; the IR only emits these on
  unshared objects, so nothing else can observe the old value.
* **Tail calls.** `let x := f ys; ret x` returns `Res.tail f args` to the caller's loop instead of
  recursing, so `for`/`while` loops (compiled to tail-recursive functions) run in constant native
  stack. Other calls count against `Config.maxDepth` (default 4000; the IDE uses 2000) and fail
  with `Error.outOfFuel` past it. Every `let`, call and `jmp` costs one unit of `Config.fuel`
  (default 10^7; the IDE uses 2·10^6).
* **Constants.** Zero-parameter declarations (`def p : String := ...`, `_closed_N` terms,
  instances) are evaluated once per `evalConst` and cached. Initializers (`[init]`) are not run.
* **Primitive table first.** `Prim.table` is consulted before a declaration's own IR, so it can
  stand in for Lean-implemented functions too (`Nat.reprFast`, `Nat.repr`); everything else that
  is an `extern` in the IR and not in the table is `Error.unsupported "extern NAME"`, and an
  imported definition without exported IR (`ExternEntry.opaque`) is
  `Error.unsupported "no exported IR for NAME"`.
* **IR source.** `Lean.IR.findEnvDecl` on the elaborated environment; it returns bodies for the
  file's own declarations and for imported `Init`/`Std`/`Lean` declarations (the frontend loads
  their IR), which is how `List.map`, `Array.foldl`, `toString`, `repr`, `Format.pretty`, etc. are
  interpreted rather than reimplemented.

## Primitive table (Ideil/Rt/Interp/Prim.lean)
* `Nat`: add sub mul div mod pow gcd lcm log2 pred succ decEq decLt decLe beq ble blt land lor xor
  shiftLeft shiftRight min max repr reprFast toFloat toUInt8/16/32/64 toUSize.
* `Int`: ofNat negSucc neg toNat natAbs add sub mul div mod ediv emod tdiv tmod fdiv fmod decEq
  decLt decLe repr.
* `UInt8/16/32/64`, `USize` (64 bit): ofNat ofNatLT ofNatTruncate toNat size add sub mul div mod
  land lor xor shiftLeft shiftRight complement neg decEq decLt decLe beq toUIntN toUSize log2
  toFloat; `USize.repr`.
* `Float`: ofBits toBits ofNat ofScientific add sub mul div neg sqrt floor ceil round abs decLt
  decLe beq toUIntN toString sin cos tan exp log pow atan atan2 isNaN isInf.
* `String`: append decEq decLt beq decidableLT hash length utf8ByteSize toList data push mk ofList
  singleton isEmpty isPrefixOf toUTF8 getUTF8Byte decodeChar, `String.Pos.Raw.{get,get!,next,prev,
  atEnd,set}`, `String.Pos.set`, all of 4.35's bootstrap `String.Internal.*` (posOf offsetOfPos
  extract length pushn append next isEmpty get capitalize atEnd trim intercalate front drop
  dropRight getUTF8Byte ugetUTF8Byte contains isPrefixOf; `any`, `foldl`, `nextWhile` call back
  into the evaluator), `Substring.Raw.Internal.{toString,drop,front,extract,beq,isEmpty,get,prev}`,
  `String.Pos.Raw.Internal.{sub,min}`.
* `Char`: ofNat toNat isWhitespace toUpper toLower (the rest is `UInt32` code in the IR).
* `Array`: mkEmpty emptyWithCapacity empty mk toList(Impl) List.toArray(Impl) size usize push pop
  uget ugetBorrowed getInternal getInternalBorrowed get!Internal get!InternalBorrowed get?Internal
  getD fget uset setInternal fset set!Internal set! setD swap swapIfInBounds replicate mkArray
  extract append.
* Misc: `panicCore`/`panic` (return the `Inhabited` default, no message), `dbgTrace` (identity:
  runs the continuation, prints nothing), `dbgTraceIfShared`, `Thunk.pure/mk/get`, `strictOr`,
  `strictAnd`.

## Not covered (→ `Error.unsupported`)
IO and `ST` (`IO.println`, refs, `EIO`), `Task`, `ByteArray`/`FloatArray` beyond `toUTF8`,
`Substring.Raw.Internal.takeWhile/all`, `String.Internal.foldl` over non-`String` accumulators
(4.35's signature is `String`-only anyway), `UIntN.toIntN` and signed `IntN`, `Float32`, `Float`
printing variants other than `toString`, `[init]` declarations, `IRType.struct/union` values
(not produced for these programs), `@[export]`-only externs, unsafe pointer tricks
(`ptrAddrUnsafe`, `withPtrEq`).

## Why
The aim is a readable interpreter that agrees with Lean on pure programs. Typed scalars would
only duplicate what the primitive already knows; a byte-exact object layout would only matter for
code that reinterprets memory, which the IR of safe Lean does not do.
