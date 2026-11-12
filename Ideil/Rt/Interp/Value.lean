/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Compiler.IR.Basic

/-!
# `Ideil.Rt.Interp.Value`: run-time values of the IR interpreter (WP-11)

Representation (docs/decisions/WP-11-value-representation.md):

* Every unsigned scalar (`u8`/`u16`/`u32`/`u64`/`usize`, `Bool`, `Char`, enum tags), every
  scalar ("tagged") constructor and every `Nat` is `.num n`. The primitive that produced a
  scalar keeps it in range (wrapping per type), so `box`/`unbox` are the identity.
* Constructor objects are `.ctor tag objs scalars`; the scalar area is a list of
  `(byteOffset, value)` pairs, where a `usize` field `i` lives at `8 * i` and an `sset x[n, o]`
  field at `8 * n + o` (the same layout arithmetic as `lean.h` on a 64-bit target).
* Closures and partial applications are `.pap f arity args`.
* `Nat` is the toolchain's `Nat` (GMP-backed in the runtime).
-/

namespace Ideil.Rt.Interp

inductive Value where
  /-- `box(0)`: erased arguments, `Unit`, irrelevant values. -/
  | irr
  | num (n : Nat)
  | int (i : Int)
  | float (f : Float)
  | str (s : String)
  | ctor (tag : Nat) (objs : Array Value) (scalars : Array (Nat × Value))
  | arr (a : Array Value)
  | barr (a : ByteArray)
  | pap (f : Lean.Name) (arity : Nat) (args : Array Value)
  /-- `Thunk` already forced, or created with `Thunk.pure`. -/
  | thunk (v : Value)
  deriving Inhabited

namespace Value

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

def ofBool (b : Bool) : Value := .num (if b then 1 else 0)

/-- `List` values: `nil` is the scalar constructor 0, `cons` is constructor 1. -/
def ofList (xs : List Value) : Value :=
  xs.foldr (fun x acc => .ctor 1 #[x, acc] #[]) (.num 0)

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
