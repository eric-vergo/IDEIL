/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Compiler.IR.Basic

/-!
# `Ideil.Rt.Interp.Value`: run-time values of the IR interpreter

The representation (`docs/design/engine-worker.md`):

* Each unsigned scalar, each scalar ("tagged") constructor and each `Nat` is `.num n`. The unsigned
  scalars are `u8`, `u16`, `u32`, `u64`, `usize`, `Bool`, `Char` and enum tags. The primitive that
  made a scalar keeps it in range (with the wrap of its type). Thus, `box` and `unbox` are the
  identity.
* Constructor objects are `.ctor tag objs scalars`. The scalar area is a list of
  `(byteOffset, value)` pairs. A `usize` field `i` is at `8 * i`, and an `sset x[n, o]` field is at
  `8 * n + o` (the same layout arithmetic as `lean.h` on a 64-bit target).
* Closures and partial applications are `.pap f arity args`.
* `Nat` is the `Nat` of the toolchain (backed by GMP in the runtime).
-/

namespace Ideil.Rt.Interp

/-- A run-time value of the interpreted program. The module documentation describes the
representation. -/
inductive Value where
  /-- `box(0)`: erased arguments, `Unit`, irrelevant values. -/
  | irr
  /-- A scalar or a `Nat`: unsigned integers, `Bool`, `Char`, enum tags, scalar constructors. -/
  | num (n : Nat)
  /-- An `Int`. -/
  | int (i : Int)
  /-- A `Float`. -/
  | float (f : Float)
  /-- A `String`. -/
  | str (s : String)
  /-- A constructor object: its tag, its object fields and its scalar area as `(byteOffset, value)`
  pairs. -/
  | ctor (tag : Nat) (objs : Array Value) (scalars : Array (Nat × Value))
  /-- An `Array` of values. -/
  | arr (a : Array Value)
  /-- A `ByteArray`. -/
  | barr (a : ByteArray)
  /-- A closure or partial application of the function `f`, which takes `arity` arguments, with the
  `args` given so far. -/
  | pap (f : Lean.Name) (arity : Nat) (args : Array Value)
  /-- `Thunk` already forced, or created with `Thunk.pure`. -/
  | thunk (v : Value)
  deriving Inhabited

namespace Value

/-- A short readable rendering of a value, for error messages. -/
partial def describe : Value → String
  | .irr => "◾"
  | .num n => toString n
  | .int i => s!"int {i}"
  | .float f => toString f
  | .str s => s.quote
  | .ctor t os _ => s!"ctor_{t}[{", ".intercalate (os.toList.map describe)}]"
  | .arr a => s!"#[{", ".intercalate (a.toList.map describe)}]"
  | .barr a => s!"bytes({a.size})"
  | .pap f n as => s!"pap {f}/{n} ({as.size} args)"
  | .thunk v => s!"thunk {describe v}"

/-- The scalar value of a `Bool`: 1 for `true`, 0 for `false`. -/
def ofBool (b : Bool) : Value := .num (if b then 1 else 0)

/-- `List` values: `nil` is the scalar constructor 0, `cons` is constructor 1. -/
def ofList (xs : List Value) : Value :=
  xs.foldr (fun x acc => .ctor 1 #[x, acc] #[]) (.num 0)

/-- The elements of a `List` value (`nil` or `cons` cells), `none` when `v` is not a list. -/
partial def toList? (v : Value) (acc : Array Value := #[]) : Option (Array Value) :=
  match v with
  | .num 0 | .irr => some acc
  | .ctor 0 #[] _ => some acc
  | .ctor 1 #[h, t] _ => toList? t (acc.push h)
  | _ => none

/-- `Option`: `none` is the scalar 0, `some x` is constructor 1 with one field. -/
def ofOption : Option Value → Value
  | none => .num 0
  | some v => .ctor 1 #[v] #[]

end Value

/-- Why the interpreter stopped. -/
inductive Error where
  /-- An IR form, an extern or a value shape the interpreter does not support. -/
  | unsupported (what : String)
  /-- The fuel (steps) or the call-depth budget ran out. -/
  | outOfFuel
  /-- The program reached `unreachable`, or a value had the wrong shape for an operation. -/
  | stuck (msg : String)
  deriving Inhabited, BEq

instance : ToString Error where
  toString
    | .unsupported w => s!"unsupported: {w}"
    | .outOfFuel => "out of fuel"
    | .stuck m => s!"stuck: {m}"

end Ideil.Rt.Interp
