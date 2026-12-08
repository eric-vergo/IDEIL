/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# Digests for the proofs check's closed lists

The proofs check pins declarations and source files by digest: a closed list holds the digest of
what it allows, so a change needs a deliberate edit of the list. A digest here is SHA-256 (FIPS
180-4), so a second declaration or file with the digest of a listed one cannot be made on purpose,
over an encoding that keeps every part of what it pins apart.

## Main definitions

* `sha256`: the SHA-256 digest of bytes, as 64 hexadecimal digits.
* `exprBytes`: an expression as bytes, every node tagged, every name and level in full.
* `declDigest`: the digest of a declaration: its kind, safety, level parameters, type and value.
-/

namespace ProofsCheck.Digest

open Lean

/-- The round constants of SHA-256. -/
def roundK : Array UInt32 := #[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2]

/-- `x` rotated right by `n` bits (`0 < n < 32`). -/
@[inline] def rotr (x : UInt32) (n : UInt32) : UInt32 := (x >>> n) ||| (x <<< (32 - n))

/-- The big-endian word of `b` at byte `i`. -/
@[inline] def wordAt (b : ByteArray) (i : Nat) : UInt32 :=
  (b.get! i).toUInt32 <<< 24 ||| (b.get! (i + 1)).toUInt32 <<< 16 |||
    (b.get! (i + 2)).toUInt32 <<< 8 ||| (b.get! (i + 3)).toUInt32

/-- The state `h` after the 64-byte block of `b` at byte `off`. -/
def block (h : Array UInt32) (b : ByteArray) (off : Nat) : Array UInt32 := Id.run do
  let mut w : Array UInt32 := Array.mkEmpty 64
  for t in [0:16] do
    w := w.push (wordAt b (off + 4 * t))
  for t in [16:64] do
    let x := w[t - 15]!
    let y := w[t - 2]!
    let s0 := rotr x 7 ^^^ rotr x 18 ^^^ (x >>> 3)
    let s1 := rotr y 17 ^^^ rotr y 19 ^^^ (y >>> 10)
    w := w.push (w[t - 16]! + s0 + w[t - 7]! + s1)
  let mut a := h[0]!
  let mut bb := h[1]!
  let mut c := h[2]!
  let mut d := h[3]!
  let mut e := h[4]!
  let mut f := h[5]!
  let mut g := h[6]!
  let mut hh := h[7]!
  for t in [0:64] do
    let t1 := hh + (rotr e 6 ^^^ rotr e 11 ^^^ rotr e 25) + ((e &&& f) ^^^ ((~~~ e) &&& g)) +
      roundK[t]! + w[t]!
    let t2 := (rotr a 2 ^^^ rotr a 13 ^^^ rotr a 22) + ((a &&& bb) ^^^ (a &&& c) ^^^ (bb &&& c))
    hh := g
    g := f
    f := e
    e := d + t1
    d := c
    c := bb
    bb := a
    a := t1 + t2
  return #[h[0]! + a, h[1]! + bb, h[2]! + c, h[3]! + d, h[4]! + e, h[5]! + f, h[6]! + g,
    h[7]! + hh]

/-- `n` as eight hexadecimal digits. -/
def hex8 (n : UInt32) : String :=
  let d := Nat.toDigits 16 n.toNat
  String.ofList (List.replicate (8 - d.length) '0' ++ d)

/-- The SHA-256 digest of `msg`, as 64 lowercase hexadecimal digits (FIPS 180-4). -/
def sha256 (msg : ByteArray) : String := Id.run do
  let len := msg.size
  let mut b := msg.push 0x80
  while b.size % 64 != 56 do
    b := b.push 0
  let bits := len * 8
  for i in [0:8] do
    b := b.push (bits >>> (8 * (7 - i))).toUInt8
  let mut h : Array UInt32 :=
    #[0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
      0x5be0cd19]
  for i in [0:b.size / 64] do
    h := block h b (64 * i)
  return String.join (h.toList.map hex8)

/-- `s` appended to `out`, after its length in bytes, so that no two strings run together. -/
def putStr (out : ByteArray) (s : String) : ByteArray :=
  let u := s.toUTF8
  (out.append (toString u.size).toUTF8 |>.push 0x3a).append u

/-- `n` appended to `out`: each component tagged (string, number), the anonymous name ending it. -/
def putName (out : ByteArray) : Name → ByteArray
  | .anonymous => out.push 0x2e
  | .str p s => putStr (putName out p |>.push 0x73) s
  | .num p k => putStr (putName out p |>.push 0x6e) (toString k)

/-- `l` appended to `out`, every node tagged. -/
def putLevel (out : ByteArray) : Level → ByteArray
  | .zero => out.push 0x30
  | .succ l => putLevel (out.push 0x2b) l
  | .max a b => putLevel (putLevel (out.push 0x4d) a) b
  | .imax a b => putLevel (putLevel (out.push 0x49) a) b
  | .param n => putName (out.push 0x70) n
  | .mvar m => putName (out.push 0x3f) m.name

/-- `e` appended to `out`: every node tagged, names, levels, binder kinds and literals in full,
metadata dropped (it changes no value). -/
def putExpr (out : ByteArray) : Expr → ByteArray
  | .bvar i => putStr (out.push 0x62) (toString i)
  | .fvar f => putName (out.push 0x66) f.name
  | .mvar m => putName (out.push 0x6d) m.name
  | .sort l => putLevel (out.push 0x53) l
  | .const n us => us.foldl putLevel (putStr (putName (out.push 0x63) n) (toString us.length))
  | .app f a => putExpr (putExpr (out.push 0x41) f) a
  | .lam n t b bi => putExpr (putExpr (putStr (putName (out.push 0x4c) n) (repr bi).pretty) t) b
  | .forallE n t b bi =>
    putExpr (putExpr (putStr (putName (out.push 0x50) n) (repr bi).pretty) t) b
  | .letE n t v b nd =>
    putExpr (putExpr (putExpr (putStr (putName (out.push 0x45) n) (toString nd)) t) v) b
  | .lit (.natVal k) => putStr (out.push 0x4e) (toString k)
  | .lit (.strVal s) => putStr (out.push 0x22) s
  | .mdata _ e => putExpr out e
  | .proj s i e => putExpr (putStr (putName (out.push 0x4a) s) (toString i)) e

/-- `e` as bytes (`putExpr`). -/
def exprBytes (e : Expr) : ByteArray := putExpr .empty e

/-- The digest of declaration `ci`: its kind, its safety, its level parameters, its type and, for
a definition, a theorem or an opaque, its value. Two declarations with one digest are the same
declaration but for their names and metadata. -/
def declDigest (ci : ConstantInfo) : String :=
  let kind := match ci with
    | .axiomInfo _ => "axiom" | .defnInfo _ => "def" | .thmInfo _ => "theorem"
    | .opaqueInfo _ => "opaque" | .quotInfo _ => "quot" | .inductInfo _ => "inductive"
    | .ctorInfo _ => "ctor" | .recInfo _ => "rec"
  let safety := match ci with
    | .defnInfo d => (repr d.safety).pretty
    | _ => if ci.isUnsafe then "unsafe" else "safe"
  let out := putStr (putStr .empty kind) safety
  let out := ci.levelParams.foldl putName (putStr out (toString ci.levelParams.length))
  let out := putExpr out ci.type
  let out := match ci.value? (allowOpaque := true) with
    | some v => putExpr (out.push 0x56) v
    | none => out.push 0x58
  sha256 out

end ProofsCheck.Digest
