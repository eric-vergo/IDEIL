/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Interp.Value

/-!
# `Ideil.Rt.Interp.Prim`: the primitive table

The implementations of the `@[extern]` declarations that the corpus reaches. The key of each entry
is the Lean name of the extern declaration (not its C symbol). Each entry is a pure function on
argument values. The evaluator itself handles the few externs that call back into interpreted code
(`dbgTrace`, `Thunk.get`). All other externs give `Error.unsupported`.
-/

namespace Ideil.Rt.Interp

open Lean

/-- A primitive: a pure function on the argument values (erased type arguments included). -/
abbrev PrimFn := Array Value → Except Error Value

namespace Prim

/-- The error for a primitive `n` called with arguments of the wrong shape. -/
def bad (n : String) (args : Array Value) : Except Error Value :=
  .error (.stuck s!"{n}: bad arguments {args.toList.map Value.describe}")

/-- The natural number in a `.num` value. An erased value reads as 0. -/
def num : Value → Option Nat
  | .num n => some n
  | .irr => some 0
  | _ => none

/-- The integer in an `.int` value, or a `.num` read as a non-negative integer. -/
def int : Value → Option Int
  | .int i => some i
  | .num n => some n
  | _ => none

/-- The string in a `.str` value. -/
def str : Value → Option String
  | .str s => some s
  | _ => none

/-- The elements of an `.arr` value. -/
def arr : Value → Option (Array Value)
  | .arr a => some a
  | _ => none

/-- The `.int` value of `i`. -/
def ofInt (i : Int) : Value := .int i

/-- A table entry named `n` (the Lean name of the extern declaration) that runs `f`. -/
def P (n : String) (f : PrimFn) : String × PrimFn := (n, f)

/-- The table entry `n` of a primitive of exactly one natural-number argument. Other arguments give
`bad`. -/
def nat1 (n : String) (f : Nat → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a] => (match num a with | some x => pure (f x) | none => bad n as) | _ => bad n as)

/-- The table entry `n` of a primitive of exactly two natural-number arguments. Other arguments give
`bad`. -/
def nat2 (n : String) (f : Nat → Nat → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a, b] => (match num a, num b with | some x, some y => pure (f x y) | _, _ => bad n as)
    | _ => bad n as)

/-- The table entry `n` of a primitive of exactly one integer argument. Other arguments give `bad`.
-/
def int1 (n : String) (f : Int → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a] => (match int a with | some x => pure (f x) | none => bad n as) | _ => bad n as)

/-- The table entry `n` of a primitive of exactly two integer arguments. Other arguments give `bad`.
-/
def int2 (n : String) (f : Int → Int → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a, b] => (match int a, int b with | some x, some y => pure (f x y) | _, _ => bad n as)
    | _ => bad n as)

/-- The scalar value of a `Bool`. -/
def b (x : Bool) : Value := Value.ofBool x

/-- Fixed-width unsigned operations, `w` bits (`USize` is 64 on the supported targets). -/
def uint (ty : String) (w : Nat) : Array (String × PrimFn) :=
  let m := 2 ^ w
  let wrap (x : Nat) : Value := .num (x % m)
  let sh (y : Nat) := y % w
  #[nat1 s!"{ty}.ofNat" wrap, nat1 s!"{ty}.ofNatLT" wrap,
    nat1 s!"{ty}.ofNatTruncate" fun x => .num (min x (m - 1)),
    nat1 s!"{ty}.toNat" .num, nat1 s!"{ty}.size" fun _ => .num m,
    nat2 s!"{ty}.add" fun x y => wrap (x + y), nat2 s!"{ty}.sub" fun x y => wrap (x + m - y),
    nat2 s!"{ty}.mul" fun x y => wrap (x * y), nat2 s!"{ty}.div" fun x y => .num (x / y),
    nat2 s!"{ty}.mod" fun x y => .num (if y == 0 then x else x % y),
    nat2 s!"{ty}.land" fun x y => .num (x &&& y), nat2 s!"{ty}.lor" fun x y => .num (x ||| y),
    nat2 s!"{ty}.xor" fun x y => .num (x ^^^ y),
    nat2 s!"{ty}.shiftLeft" fun x y => wrap (x <<< sh y),
    nat2 s!"{ty}.shiftRight" fun x y => .num (x >>> sh y),
    nat1 s!"{ty}.complement" fun x => .num (m - 1 - x), nat1 s!"{ty}.neg" fun x => wrap (m - x),
    nat2 s!"{ty}.decEq" fun x y => b (x == y), nat2 s!"{ty}.decLt" fun x y => b (x < y),
    nat2 s!"{ty}.decLe" fun x y => b (x ≤ y), nat2 s!"{ty}.beq" fun x y => b (x == y),
    nat1 s!"{ty}.toUInt8" fun x => .num (x % 2^8), nat1 s!"{ty}.toUInt16" fun x => .num (x % 2^16),
    nat1 s!"{ty}.toUInt32" fun x => .num (x % 2^32),
    nat1 s!"{ty}.toUInt64" fun x => .num (x % 2^64),
    nat1 s!"{ty}.toUSize" fun x => .num (x % 2^64),
    nat1 s!"{ty}.log2" fun x => .num x.log2, nat1 s!"{ty}.toFloat" fun x => .float x.toFloat]

/-- The primitives of `Nat` and `Int`. -/
def natPrims : Array (String × PrimFn) := #[
  nat2 "Nat.add" fun x y => .num (x + y), nat2 "Nat.sub" fun x y => .num (x - y),
  nat2 "Nat.mul" fun x y => .num (x * y), nat2 "Nat.div" fun x y => .num (x / y),
  nat2 "Nat.mod" fun x y => .num (x % y), nat2 "Nat.pow" fun x y => .num (x ^ y),
  nat2 "Nat.gcd" fun x y => .num (x.gcd y), nat2 "Nat.lcm" fun x y => .num (x.lcm y),
  nat1 "Nat.log2" fun x => .num x.log2, nat1 "Nat.pred" fun x => .num (x - 1),
  nat1 "Nat.succ" fun x => .num (x + 1),
  nat2 "Nat.decEq" fun x y => b (x == y), nat2 "Nat.decLt" fun x y => b (x < y),
  nat2 "Nat.decLe" fun x y => b (x ≤ y), nat2 "Nat.beq" fun x y => b (x == y),
  nat2 "Nat.ble" fun x y => b (x ≤ y), nat2 "Nat.blt" fun x y => b (x < y),
  nat2 "Nat.land" fun x y => .num (x &&& y), nat2 "Nat.lor" fun x y => .num (x ||| y),
  nat2 "Nat.xor" fun x y => .num (x ^^^ y), nat2 "Nat.shiftLeft" fun x y => .num (x <<< y),
  nat2 "Nat.shiftRight" fun x y => .num (x >>> y), nat2 "Nat.min" fun x y => .num (min x y),
  nat2 "Nat.max" fun x y => .num (max x y),
  nat1 "Nat.repr" fun x => .str (toString x), nat1 "Nat.reprFast" fun x => .str (toString x),
  nat1 "Nat.toFloat" fun x => .float x.toFloat,
  nat1 "Nat.toUInt8" fun x => .num (x % 2^8), nat1 "Nat.toUInt16" fun x => .num (x % 2^16),
  nat1 "Nat.toUInt32" fun x => .num (x % 2^32), nat1 "Nat.toUInt64" fun x => .num (x % 2^64),
  nat1 "Nat.toUSize" fun x => .num (x % 2^64),
  nat1 "Int.ofNat" fun x => .int x, nat1 "Int.negSucc" fun x => .int (Int.negSucc x),
  int1 "Int.neg" fun x => ofInt (-x), int1 "Int.toNat" fun x => .num x.toNat,
  int1 "Int.natAbs" fun x => .num x.natAbs,
  int2 "Int.add" fun x y => ofInt (x + y), int2 "Int.sub" fun x y => ofInt (x - y),
  int2 "Int.mul" fun x y => ofInt (x * y), int2 "Int.div" fun x y => ofInt (x.tdiv y),
  int2 "Int.mod" fun x y => ofInt (x.tmod y), int2 "Int.ediv" fun x y => ofInt (x / y),
  int2 "Int.emod" fun x y => ofInt (x % y), int2 "Int.tdiv" fun x y => ofInt (x.tdiv y),
  int2 "Int.tmod" fun x y => ofInt (x.tmod y), int2 "Int.fdiv" fun x y => ofInt (x.fdiv y),
  int2 "Int.fmod" fun x y => ofInt (x.fmod y),
  int2 "Int.decEq" fun x y => b (x == y), int2 "Int.decLt" fun x y => b (x < y),
  int2 "Int.decLe" fun x y => b (x ≤ y),
  int1 "Int.repr" fun x => .str (toString x)]

/-- The table entry `n` of a primitive of exactly one string argument. Other arguments give `bad`.
-/
def str1 (n : String) (f : String → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a] => (match str a with | some x => pure (f x) | none => bad n as) | _ => bad n as)

/-- The table entry `n` of a primitive of exactly two string arguments. Other arguments give `bad`.
-/
def str2 (n : String) (f : String → String → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a, c] => (match str a, str c with | some x, some y => pure (f x y) | _, _ => bad n as)
    | _ => bad n as)

/-- The table entry `n` of a primitive of exactly a string argument and a natural-number argument.
Other arguments give `bad`. -/
def strNat (n : String) (f : String → Nat → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a, c] => (match str a, num c with | some x, some y => pure (f x y) | _, _ => bad n as)
    | _ => bad n as)

/-- The character with code point `n`. -/
def charOf (n : Nat) : Char := Char.ofNat n

/-- The characters of a `List Char` value, the only argument of the primitive `n`. -/
def listChars (n : String) (as : Array Value) : Except Error (List Char) :=
  match as with
  | #[l] => match l.toList? with
    | some vs => vs.toList.mapM fun v => match v with
      | .num c => pure (charOf c)
      | _ => .error (.stuck s!"{n}: not a char")
    | none => .error (.stuck s!"{n}: not a list")
  | _ => .error (.stuck s!"{n}: arity")

/-- The primitives of `String` and `Char`. -/
def stringPrims : Array (String × PrimFn) := #[
  str2 "String.append" fun x y => .str (x ++ y),
  str2 "String.Internal.append" fun x y => .str (x ++ y),
  str2 "String.Internal.isPrefixOf" fun x y => b (x.isPrefixOf y),
  str2 "String.isPrefixOf" fun x y => b (x.isPrefixOf y),
  P "String.Pos.set" (fun as => match as with
    | #[.str s, .num p, .num c, _] => pure (.str (String.Pos.Raw.set s ⟨p⟩ (charOf c)))
    | _ => bad "String.Pos.set" as),
  P "String.Pos.Raw.set" (fun as => match as with
    | #[.str s, .num p, .num c] => pure (.str (String.Pos.Raw.set s ⟨p⟩ (charOf c)))
    | _ => bad "String.Pos.Raw.set" as),
  strNat "String.Internal.contains" fun x c => b (x.contains (charOf c)),
  str2 "String.decidableLT" fun x y => b (decide (x < y)),
  nat1 "USize.repr" fun x => .str (toString x),
  P "String.decodeChar" (fun as => match as with
    | #[.str s, .num p, _] => pure (.num (String.Pos.Raw.get s ⟨p⟩).toNat)
      | _ => bad "String.decodeChar" as),
  str1 "String.length" fun x => .num x.length,
  str1 "String.utf8ByteSize" fun x => .num x.utf8ByteSize,
  str1 "String.toList" fun x => Value.ofList (x.toList.map fun c => .num c.toNat),
  str1 "String.data" fun x => Value.ofList (x.toList.map fun c => .num c.toNat),
  str2 "String.decEq" fun x y => b (x == y), str2 "String.decLt" fun x y => b (x < y),
  str2 "String.beq" fun x y => b (x == y),
  str1 "String.hash" fun x => .num x.hash.toNat,
  strNat "String.push" fun x c => .str (x.push (charOf c)),
  P "String.mk" (fun as => do return .str (String.ofList (← listChars "String.mk" as))),
  P "String.ofList" (fun as => do return .str (String.ofList (← listChars "String.ofList" as))),
  strNat "String.Pos.Raw.get" fun x p => .num (String.Pos.Raw.get x ⟨p⟩).toNat,
  strNat "String.Pos.Raw.get!" fun x p => .num (String.Pos.Raw.get! x ⟨p⟩).toNat,
  strNat "String.Pos.Raw.next" fun x p => .num (String.Pos.Raw.next x ⟨p⟩).byteIdx,
  strNat "String.Pos.Raw.prev" fun x p => .num (String.Pos.Raw.prev x ⟨p⟩).byteIdx,
  strNat "String.Pos.Raw.atEnd" fun x p => b (String.Pos.Raw.atEnd x ⟨p⟩),
  strNat "String.get" fun x p => .num (String.Pos.Raw.get x ⟨p⟩).toNat,
  strNat "String.next" fun x p => .num (String.Pos.Raw.next x ⟨p⟩).byteIdx,
  strNat "String.atEnd" fun x p => b (String.Pos.Raw.atEnd x ⟨p⟩),
  nat1 "String.singleton" fun c => .str (String.singleton (charOf c)),
  nat1 "Char.ofNat" fun c => .num (charOf c).toNat,
  nat1 "Char.toNat" fun c => .num c,
  nat1 "Char.isWhitespace" fun c => b (charOf c).isWhitespace,
  nat1 "Char.toUpper" fun c => .num (charOf c).toUpper.toNat,
  nat1 "Char.toLower" fun c => .num (charOf c).toLower.toNat]

/-- The primitives of `Array` (and the `List` to `Array` conversions). -/
def arrPrims : Array (String × PrimFn) := #[
  P "Array.mkEmpty" (fun _ => pure (.arr #[])),
  P "Array.ugetBorrowed" (fun as => match as with
    | #[_, .arr a, .num i, _] =>
      (match a[i]? with | some v => pure v | none => bad "Array.ugetBorrowed" as)
    | _ => bad "Array.ugetBorrowed" as),
  P "Array.getInternalBorrowed" (fun as => match as with
    | #[_, .arr a, .num i, _] =>
      (match a[i]? with | some v => pure v | none => bad "Array.getInternalBorrowed" as)
    | _ => bad "Array.getInternalBorrowed" as),
  P "Array.get!InternalBorrowed" (fun as => match as with
    | #[_, dflt, .arr a, .num i] => pure (a[i]?.getD dflt)
    | _ => bad "Array.get!InternalBorrowed" as),
  P "Array.emptyWithCapacity" (fun _ => pure (.arr #[])),
  P "Array.empty" (fun _ => pure (.arr #[])),
  P "Array.mk" (fun as => match as with
    | #[_, l] => match l.toList? with | some vs => pure (.arr vs) | none => bad "Array.mk" as
    | _ => bad "Array.mk" as),
  P "List.toArray" (fun as => match as with
    | #[_, l] => match l.toList? with | some vs => pure (.arr vs) | none => bad "List.toArray" as
    | _ => bad "List.toArray" as),
  P "List.toArrayImpl" (fun as => match as with
    | #[_, l] =>
      match l.toList? with
      | some vs => pure (.arr vs)
      | none => bad "List.toArrayImpl" as
    | _ => bad "List.toArrayImpl" as),
  P "Array.toList" (fun as => match as with
    | #[_, .arr a] => pure (Value.ofList a.toList) | _ => bad "Array.toList" as),
  P "Array.toListImpl" (fun as => match as with
    | #[_, .arr a] => pure (Value.ofList a.toList) | _ => bad "Array.toListImpl" as),
  P "Array.size" (fun as => match as with
    | #[_, .arr a] => pure (.num a.size) | _ => bad "Array.size" as),
  P "Array.usize" (fun as => match as with
    | #[_, .arr a] => pure (.num a.size) | _ => bad "Array.usize" as),
  P "Array.push" (fun as => match as with
    | #[_, .arr a, v] => pure (.arr (a.push v)) | _ => bad "Array.push" as),
  P "Array.pop" (fun as => match as with
    | #[_, .arr a] => pure (.arr a.pop) | _ => bad "Array.pop" as),
  P "Array.uget" (fun as => match as with
    | #[_, .arr a, .num i, _] => (match a[i]? with | some v => pure v | none => bad "Array.uget" as)
    | _ => bad "Array.uget" as),
  P "Array.getInternal" (fun as => match as with
    | #[_, .arr a, .num i, _] =>
      (match a[i]? with | some v => pure v | none => bad "Array.getInternal" as)
    | _ => bad "Array.getInternal" as),
  P "Array.fget" (fun as => match as with
    | #[_, .arr a, .num i] => (match a[i]? with | some v => pure v | none => bad "Array.fget" as)
    | _ => bad "Array.fget" as),
  P "Array.get!Internal" (fun as => match as with
    | #[_, dflt, .arr a, .num i] => pure (a[i]?.getD dflt)
    | _ => bad "Array.get!Internal" as),
  P "Array.getD" (fun as => match as with
    | #[_, .arr a, .num i, dflt] => pure (a[i]?.getD dflt)
    | _ => bad "Array.getD" as),
  P "Array.get?Internal" (fun as => match as with
    | #[_, .arr a, .num i] => pure (Value.ofOption a[i]?)
    | _ => bad "Array.get?Internal" as),
  P "Array.uset" (fun as => match as with
    | #[_, .arr a, .num i, v, _] => pure (.arr (a.set! i v)) | _ => bad "Array.uset" as),
  P "Array.setInternal" (fun as => match as with
    | #[_, .arr a, .num i, v, _] => pure (.arr (a.set! i v)) | _ => bad "Array.setInternal" as),
  P "Array.fset" (fun as => match as with
    | #[_, .arr a, .num i, v] => pure (.arr (a.set! i v)) | _ => bad "Array.fset" as),
  P "Array.set!Internal" (fun as => match as with
    | #[_, .arr a, .num i, v] => pure (.arr (a.set! i v)) | _ => bad "Array.set!Internal" as),
  P "Array.set!" (fun as => match as with
    | #[_, .arr a, .num i, v] => pure (.arr (a.set! i v)) | _ => bad "Array.set!" as),
  P "Array.setD" (fun as => match as with
    | #[_, .arr a, .num i, v] => pure (.arr (a.set! i v)) | _ => bad "Array.setD" as),
  P "Array.swap" (fun as => match as with
    | #[_, .arr a, .num i, .num j, _, _] =>
      (match a[i]?, a[j]? with
       | some x, some y => pure (.arr ((a.set! i y).set! j x)) | _, _ => bad "Array.swap" as)
    | _ => bad "Array.swap" as),
  P "Array.swapIfInBounds" (fun as => match as with
    | #[_, .arr a, .num i, .num j] =>
      (match a[i]?, a[j]? with
       | some x, some y => pure (.arr ((a.set! i y).set! j x)) | _, _ => pure (.arr a))
    | _ => bad "Array.swapIfInBounds" as),
  P "Array.replicate" (fun as => match as with
    | #[_, .num n, v] => pure (.arr (Array.replicate n v)) | _ => bad "Array.replicate" as),
  P "Array.mkArray" (fun as => match as with
    | #[_, .num n, v] => pure (.arr (Array.replicate n v)) | _ => bad "Array.mkArray" as),
  P "Array.extract" (fun as => match as with
    | #[_, .arr a, .num i, .num j] => pure (.arr (a.extract i j)) | _ => bad "Array.extract" as),
  P "Array.append" (fun as => match as with
    | #[_, .arr a, .arr c] => pure (.arr (a ++ c)) | _ => bad "Array.append" as)]

/-- The float in a `.float` value. -/
def flt : Value → Option Float
  | .float f => some f
  | _ => none

/-- The table entry `n` of a primitive of exactly one float argument. Other arguments give `bad`. -/
def f1 (n : String) (f : Float → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a] => (match flt a with | some x => pure (f x) | none => bad n as) | _ => bad n as)

/-- The table entry `n` of a primitive of exactly two float arguments. Other arguments give `bad`.
-/
def f2 (n : String) (f : Float → Float → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a, c] => (match flt a, flt c with | some x, some y => pure (f x y) | _, _ => bad n as)
    | _ => bad n as)

/-- The byte position `n`. -/
def pos (n : Nat) : String.Pos.Raw := ⟨n⟩

/-- The `Substring.Raw` in a substring value (a constructor of string and two byte positions). -/
def sub? : Value → Option Substring.Raw
  | .ctor 0 #[.str s, .num a, .num c] _ => some ⟨s, pos a, pos c⟩
  | _ => none

/-- The value of a `Substring.Raw`. -/
def ofSub (x : Substring.Raw) : Value :=
  .ctor 0 #[.str x.str, .num x.startPos.byteIdx, .num x.stopPos.byteIdx] #[]

/-- The table entry `n` of a primitive of exactly one substring argument. Other arguments give
`bad`. -/
def sub1 (n : String) (f : Substring.Raw → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a] => (match sub? a with | some x => pure (f x) | none => bad n as) | _ => bad n as)

/-- The table entry `n` of a primitive of exactly a substring argument and a natural-number
argument. Other arguments give `bad`. -/
def subNat (n : String) (f : Substring.Raw → Nat → Value) : String × PrimFn :=
  (n, fun as => match as with
    | #[a, c] => (match sub? a, num c with | some x, some y => pure (f x y) | _, _ => bad n as)
    | _ => bad n as)

/-- `String.Internal`, `Substring.Raw.Internal` and `String.Pos.Raw.Internal` (4.36's
bootstrap string API): delegated to the same toolchain functions. -/
def stringInternalPrims : Array (String × PrimFn) := #[
  strNat "String.Internal.posOf" fun x c => .num (String.Internal.posOf x (charOf c)).byteIdx,
  strNat "String.Internal.offsetOfPos" fun x p => .num (String.Internal.offsetOfPos x (pos p)),
  P "String.Internal.extract" (fun as => match as with
    | #[.str x, .num a, .num c] => pure (.str (String.Internal.extract x (pos a) (pos c)))
    | _ => bad "String.Internal.extract" as),
  str1 "String.Internal.length" fun x => .num (String.Internal.length x),
  P "String.Internal.pushn" (fun as => match as with
    | #[.str x, .num c, .num k] => pure (.str (String.Internal.pushn x (charOf c) k))
    | _ => bad "String.Internal.pushn" as),
  strNat "String.Internal.next" fun x p => .num (String.Internal.next x (pos p)).byteIdx,
  str1 "String.Internal.isEmpty" fun x => b (String.Internal.isEmpty x),
  strNat "String.Internal.get" fun x p => .num (String.Internal.get x (pos p)).toNat,
  str1 "String.Internal.capitalize" fun x => .str (String.Internal.capitalize x),
  strNat "String.Internal.atEnd" fun x p => b (String.Internal.atEnd x (pos p)),
  str1 "String.Internal.trim" fun x => .str (String.Internal.trim x),
  P "String.Internal.intercalate" (fun as => match as with
    | #[.str x, l] => match l.toList? with
      | some vs => (vs.toList.mapM fun v => match v with
          | .str t => pure t
            | _ => .error (.stuck "intercalate")) >>= fun ts => pure (.str (x.intercalate ts))
      | none => bad "String.Internal.intercalate" as
    | _ => bad "String.Internal.intercalate" as),
  str1 "String.Internal.front" fun x => .num (String.Internal.front x).toNat,
  strNat "String.Internal.drop" fun x k => .str (String.Internal.drop x k),
  strNat "String.Internal.dropRight" fun x k => .str (String.Internal.dropRight x k),
  P "String.Internal.getUTF8Byte" (fun as => match as with
    | #[.str x, .num k, _] => pure (.num (x.toUTF8.get! k).toNat)
      | _ => bad "String.Internal.getUTF8Byte" as),
  P "String.Internal.ugetUTF8Byte" (fun as => match as with
    | #[.str x, .num k, _] => pure (.num (x.toUTF8.get! k).toNat)
      | _ => bad "String.Internal.ugetUTF8Byte" as),
  P "String.getUTF8Byte" (fun as => match as with
    | #[.str x, .num k, _] => pure (.num (x.toUTF8.get! k).toNat)
      | _ => bad "String.getUTF8Byte" as),
  sub1 "Substring.Raw.Internal.toString" fun x => .str (Substring.Raw.Internal.toString x),
  subNat "Substring.Raw.Internal.drop" fun x k => ofSub (Substring.Raw.Internal.drop x k),
  sub1 "Substring.Raw.Internal.front" fun x => .num (Substring.Raw.Internal.front x).toNat,
  P "Substring.Raw.Internal.extract" (fun as => match as with
    | #[x, .num a, .num c] => (match sub? x with
      | some x => pure (ofSub (Substring.Raw.Internal.extract x (pos a) (pos c)))
      | none => bad "Substring.Raw.Internal.extract" as)
    | _ => bad "Substring.Raw.Internal.extract" as),
  P "Substring.Raw.Internal.beq" (fun as => match as with
    | #[x, y] => (match sub? x, sub? y with
      | some x, some y => pure (b (Substring.Raw.Internal.beq x y))
      | _, _ => bad "Substring.Raw.Internal.beq" as)
    | _ => bad "Substring.Raw.Internal.beq" as),
  sub1 "Substring.Raw.Internal.isEmpty" fun x => b (Substring.Raw.Internal.isEmpty x),
  subNat "Substring.Raw.Internal.get" fun x p => .num (Substring.Raw.Internal.get x (pos p)).toNat,
  subNat "Substring.Raw.Internal.prev" fun x p =>
    .num (Substring.Raw.Internal.prev x (pos p)).byteIdx,
  nat2 "String.Pos.Raw.Internal.sub" fun x y => .num (x - y),
  nat2 "String.Pos.Raw.Internal.min" fun x y => .num (min x y),
  str1 "String.toUTF8" fun x => .barr x.toUTF8,
  str1 "String.isEmpty" fun x => b x.isEmpty]

/-- The primitives of `Float`. -/
def floatPrims : Array (String × PrimFn) := #[
  nat1 "Float.ofBits" fun x => .float (Float.ofBits x.toUInt64),
  f1 "Float.toBits" fun x => .num x.toBits.toNat,
  nat1 "Float.ofNat" fun x => .float x.toFloat,
  P "Float.ofScientific" (fun as => match as with
    | #[.num m, .num s, .num e] => pure (.float (Float.ofScientific m (s != 0) e))
    | _ => bad "Float.ofScientific" as),
  f2 "Float.add" fun x y => .float (x + y), f2 "Float.sub" fun x y => .float (x - y),
  f2 "Float.mul" fun x y => .float (x * y), f2 "Float.div" fun x y => .float (x / y),
  f1 "Float.neg" fun x => .float (-x), f1 "Float.sqrt" fun x => .float x.sqrt,
  f1 "Float.floor" fun x => .float x.floor, f1 "Float.ceil" fun x => .float x.ceil,
  f1 "Float.round" fun x => .float x.round, f1 "Float.abs" fun x => .float x.abs,
  f2 "Float.decLt" fun x y => b (x < y), f2 "Float.decLe" fun x y => b (x ≤ y),
  f2 "Float.beq" fun x y => b (x == y),
  f1 "Float.toUInt8" fun x => .num x.toUInt8.toNat,
  f1 "Float.toUInt16" fun x => .num x.toUInt16.toNat,
  f1 "Float.toUInt32" fun x => .num x.toUInt32.toNat,
  f1 "Float.toUInt64" fun x => .num x.toUInt64.toNat,
  f1 "Float.toUSize" fun x => .num x.toUSize.toNat,
  f1 "Float.toString" fun x => .str x.toString,
  f1 "Float.sin" fun x => .float x.sin, f1 "Float.cos" fun x => .float x.cos,
  f1 "Float.tan" fun x => .float x.tan, f1 "Float.exp" fun x => .float x.exp,
  f1 "Float.log" fun x => .float x.log, f2 "Float.pow" fun x y => .float (x.pow y),
  f1 "Float.isNaN" fun x => b x.isNaN, f1 "Float.isInf" fun x => b x.isInf,
  f1 "Float.atan" fun x => .float x.atan, f2 "Float.atan2" fun x y => .float (x.atan2 y)]

/-- The other primitives: `panic`, `Thunk.pure` and the strict Boolean operators. `panic` answers
the `Inhabited` default and drops the message (the evaluator of Lean prints it to stderr). -/
def miscPrims : Array (String × PrimFn) := #[
  P "panicCore" (fun as => match as with | #[_, d, _] => pure d | _ => bad "panicCore" as),
  P "panic" (fun as => match as with | #[_, d, _] => pure d | _ => bad "panic" as),
  P "Thunk.pure" (fun as => match as with | #[_, v] => pure (.thunk v) | _ => bad "Thunk.pure" as),
  P "strictOr" (fun as => match as with
    | #[.num x, .num y] => pure (b (x != 0 || y != 0)) | _ => bad "strictOr" as),
  P "strictAnd" (fun as => match as with
    | #[.num x, .num y] => pure (b (x != 0 && y != 0)) | _ => bad "strictAnd" as)]

/-- The primitive table, keyed by the Lean name of the extern declaration. -/
def table : Std.HashMap Name PrimFn := Id.run do
  let mut t : Std.HashMap Name PrimFn := {}
  let all :=
    natPrims ++ floatPrims ++ stringInternalPrims ++ stringPrims ++ arrPrims ++ miscPrims ++
    uint "UInt8" 8 ++ uint "UInt16" 16 ++ uint "UInt32" 32 ++ uint "UInt64" 64 ++ uint "USize" 64
  for (n, f) in all do
    t := t.insert n.toName f
  return t

end Prim

end Ideil.Rt.Interp
