/-! WP-12 native-backend corpus: 20 scalar-only functions.

Every `fN` is `@[export c_fN]`, so Lean's C backend compiles it to a C function the test driver
can call by that name. `ideil-native` lowers the same functions from their `Lean.IR` decls to
arm64 and names them `_n_fN`. Loops are `partial` tail recursion (the IR keeps them as self
calls) or helper `partial def`s (separate decls, lowered too). Every loop is bounded so that no
argument tuple can make the driver hang. -/

namespace Corpus

/-- gcd (Euclid, self tail recursion). -/
@[export c_f1] partial def f1 (a b : UInt64) : UInt64 :=
  if b == 0 then a else f1 b (a % b)

partial def f2_go (x acc : UInt64) : UInt64 :=
  if x == 0 then acc else f2_go (x &&& (x - 1)) (acc + 1)

/-- popcount through a helper loop. -/
@[export c_f2] def f2 (x : UInt64) : UInt64 := f2_go x 0

partial def f3_go (n a b : UInt64) : UInt64 :=
  if n == 0 then a else f3_go (n - 1) b (a + b)

/-- Iterative Fibonacci (wrapping), at most 255 steps. -/
@[export c_f3] def f3 (n : UInt64) : UInt64 := f3_go (n &&& 0xFF) 0 1

partial def f4_start (n bit : UInt64) : UInt64 := if bit > n && bit != 0 then f4_start n (bit >>> 2) else bit
partial def f4_go (n res bit : UInt64) : UInt64 :=
  if bit == 0 then res
  else if n >= res + bit then f4_go (n - (res + bit)) ((res >>> 1) + bit) (bit >>> 2)
  else f4_go n (res >>> 1) (bit >>> 2)

/-- Integer square root, digit by digit. -/
@[export c_f4] def f4 (n : UInt64) : UInt64 := f4_go n 0 (f4_start n 0x4000000000000000)

/-- Collatz steps, capped at 1000. -/
@[export c_f5] partial def f5 (n steps : UInt64) : UInt64 :=
  if n <= 1 || steps >= 1000 then steps
  else if n % 2 == 0 then f5 (n / 2) (steps + 1)
  else f5 (3 * n + 1) (steps + 1)

/-- Bit tricks: clear lowest set bit, mix with shifts (shift amounts are taken mod 64). -/
@[export c_f6] def f6 (x s : UInt64) : UInt64 :=
  let a : UInt64 := (x &&& (x - (1 : UInt64))) ^^^ (x >>> (3 : UInt64))
  let b : UInt64 := a ||| (x <<< (7 : UInt64))
  b ^^^ ((x <<< s) ^^^ (~~~x))

partial def f7_go (b e m r : UInt64) : UInt64 :=
  if e == 0 then r
  else
    let r := if e &&& 1 == 1 then r * b % m else r
    f7_go (b * b % m) (e >>> 1) m r

/-- Modular exponentiation; the modulus is forced into 1..2^32-1 so products do not overflow. -/
@[export c_f7] def f7 (b e m : UInt64) : UInt64 :=
  let m := (m &&& 0xFFFFFFFF) ||| 1
  f7_go (b % m) e m (1 % m)

/-- clamp. -/
@[export c_f8] def f8 (x lo hi : UInt64) : UInt64 :=
  if x < lo then lo else if x > hi then hi else x

/-- Absolute difference. -/
@[export c_f9] def f9 (a b : UInt64) : UInt64 :=
  if a < b then b - a else a - b

partial def f10_go (n acc : UInt64) : UInt64 := if n == 0 then acc else f10_go (n - 1) (acc + n)

/-- Sum 1..n (wrapping), n capped at 65535. -/
@[export c_f10] def f10 (n : UInt64) : UInt64 := f10_go (n &&& 0xFFFF) 0

/-- Division and remainder edge cases: Lean defines `x / 0 = 0` and `x % 0 = x`. -/
@[export c_f11] def f11 (a b : UInt64) : UInt64 :=
  a / b + (a % b) * 3 + (b / a) ^^^ (b % a)

/-- UInt32 wraparound. -/
@[export c_f12] def f12 (a b : UInt32) : UInt32 :=
  a * b + a - b * 7 + (a / (b ||| 1)) - 0xFFFFFFF0

/-- UInt8 wraparound. -/
@[export c_f13] def f13 (a b : UInt8) : UInt8 :=
  a * 3 + b - 200 + (a <<< b) + (b >>> a) + a % (b + 1)

/-- Bool logic. -/
@[export c_f14] def f14 (a b c : Bool) : Bool :=
  (a && !b) || (b != c) || (a && c && b)

/-- Calls other corpus functions. -/
@[export c_f15] def f15 (a b : UInt64) : UInt64 :=
  f1 a b + f9 a b * 2 + f8 a b (b + 100)

/-- max of three. -/
@[export c_f16] def f16 (a b c : UInt64) : UInt64 :=
  let m := if a > b then a else b
  if m > c then m else c

/-- UInt32 rotate left (shift amounts are taken mod 32). -/
@[export c_f17] def f17 (x s : UInt32) : UInt32 :=
  (x <<< s) ||| (x >>> (32 - s))

/-- USize arithmetic. -/
@[export c_f18] def f18 (a b : USize) : USize :=
  a * 31 + b - (a ^^^ b) / 3

/-- Width conversions. -/
@[export c_f19] def f19 (x : UInt8) (y : UInt64) : UInt64 :=
  let a : UInt64 := x.toUInt64
  let b : UInt64 := y.toUInt8.toUInt64 * (256 : UInt64)
  let c : UInt64 := y.toUInt32.toUInt64 * (3 : UInt64)
  let d : UInt64 := y.toUInt16.toUInt64 <<< (40 : UInt64)
  a + b + c + d

partial def f20_go (n acc : UInt64) : UInt64 := if n == 0 then acc else f20_go (n / 10) (acc + n % 10)

/-- Decimal digit sum (loop) compared against a parity test; returns Bool. -/
@[export c_f20] def f20 (n : UInt64) : Bool :=
  f20_go n 0 % 2 == f2 n % 2 && n != 7

end Corpus
