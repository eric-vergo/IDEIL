/-!
# `Ideil.Rt.Bignum`: arbitrary-precision naturals in plain Lean (WP-09)

A `Big` is a little-endian `Array UInt64` of limbs with no leading zero limb
(`0` is `#[]`). All arithmetic is on `UInt64`; `Nat` appears only as a type for
sizes, indices and shift amounts, and in `ofNat`/`toNat`, which exist for the
differential test (`LeanTests/Rt.lean`) and are not on any hot path.

* `mul`: schoolbook on 64-bit limbs with a 64x64->128 product built from
  32-bit halves (`mulFull`).
* `divMod`: Knuth's Algorithm D (TAOCP 4.3.1; the variant in Hacker's Delight
  `divmnu`) in base 2^32, so that every two-digit-by-one-digit step is a native
  `UInt64` division. The operands are split into 32-bit digits and joined back.
* Decimal conversion: 19-digit chunks in, 10^9 short divisions out.
-/

namespace Ideil.Rt

structure Big where
  limbs : Array UInt64
  deriving BEq, Inhabited, Repr

namespace Big

private def mask32 : UInt64 := 0xFFFFFFFF

/-- Drop leading zero limbs. -/
def norm (a : Array UInt64) : Big := Id.run do
  let mut a := a
  while a.size > 0 && a.back! == 0 do a := a.pop
  return ⟨a⟩

/-- The representation invariant: no leading zero limb. -/
def isNormalized (a : Big) : Bool := a.limbs.size == 0 || a.limbs.back! != 0

def zero : Big := ⟨#[]⟩
def one : Big := ⟨#[1]⟩
def ofUInt64 (x : UInt64) : Big := if x == 0 then zero else ⟨#[x]⟩
def isZero (a : Big) : Bool := a.limbs.isEmpty

instance : OfNat Big 0 := ⟨zero⟩

/-- Test/boundary helper (uses `Nat` arithmetic). -/
partial def ofNat (n : Nat) : Big :=
  let rec go (n : Nat) (acc : Array UInt64) : Array UInt64 :=
    if n == 0 then acc else go (n / 18446744073709551616) (acc.push (UInt64.ofNat n))
  ⟨go n #[]⟩

/-- Test/boundary helper (uses `Nat` arithmetic). -/
def toNat (a : Big) : Nat :=
  a.limbs.foldr (fun l acc => acc * 18446744073709551616 + l.toNat) 0

private def limb (a : Array UInt64) (i : Nat) : UInt64 := if h : i < a.size then a[i] else 0

/-! ## Comparison -/

def compare (a b : Big) : Ordering := Id.run do
  if a.limbs.size != b.limbs.size then
    return if a.limbs.size < b.limbs.size then .lt else .gt
  let mut i := a.limbs.size
  while i > 0 do
    i := i - 1
    let x := a.limbs[i]!
    let y := b.limbs[i]!
    if x != y then return if x < y then .lt else .gt
  return .eq

instance : Ord Big := ⟨compare⟩

/-! ## Addition and subtraction -/

def add (a b : Big) : Big := Id.run do
  let (x, y) := if a.limbs.size ≥ b.limbs.size then (a.limbs, b.limbs) else (b.limbs, a.limbs)
  let mut r : Array UInt64 := Array.mkEmpty (x.size + 1)
  let mut c : UInt64 := 0
  for i in [0:x.size] do
    let s := x[i]! + limb y i
    let c1 : UInt64 := if s < x[i]! then 1 else 0
    let s2 := s + c
    let c2 : UInt64 := if s2 < s then 1 else 0
    r := r.push s2
    c := c1 + c2
  if c != 0 then r := r.push c
  return ⟨r⟩

/-- `a - b`, or `none` if `b > a`. -/
def sub? (a b : Big) : Option Big := Id.run do
  if compare a b == .lt then return none
  let mut r : Array UInt64 := Array.mkEmpty a.limbs.size
  let mut br : UInt64 := 0
  for i in [0:a.limbs.size] do
    let x := a.limbs[i]!
    let y := limb b.limbs i
    let d := x - y
    let b1 : UInt64 := if x < y then 1 else 0
    let d2 := d - br
    let b2 : UInt64 := if d < br then 1 else 0
    r := r.push d2
    br := b1 + b2
  return some (norm r)

/-- Saturating subtraction (`0` if `b > a`), like `Nat.sub`. -/
def sub (a b : Big) : Big := (sub? a b).getD zero

/-! ## Multiplication -/

/-- Full 128-bit product as `(hi, lo)`. -/
@[inline] def mulFull (a b : UInt64) : UInt64 × UInt64 :=
  let al := a &&& mask32
  let ah := a >>> 32
  let bl := b &&& mask32
  let bh := b >>> 32
  let ll := al * bl
  let lh := al * bh
  let hl := ah * bl
  let hh := ah * bh
  let mid := (ll >>> 32) + (lh &&& mask32) + (hl &&& mask32)
  let lo := (mid <<< 32) ||| (ll &&& mask32)
  let hi := hh + (lh >>> 32) + (hl >>> 32) + (mid >>> 32)
  (hi, lo)

/-- Schoolbook product. -/
def mul (a b : Big) : Big := Id.run do
  let x := a.limbs
  let y := b.limbs
  if x.isEmpty || y.isEmpty then return zero
  let mut r : Array UInt64 := Array.replicate (x.size + y.size) 0
  for i in [0:x.size] do
    let xi := x[i]!
    if xi == 0 then continue
    let mut c : UInt64 := 0
    for j in [0:y.size] do
      let (hi, lo) := mulFull xi y[j]!
      let t := lo + r[i + j]!
      let c1 : UInt64 := if t < lo then 1 else 0
      let t2 := t + c
      let c2 : UInt64 := if t2 < t then 1 else 0
      r := r.set! (i + j) t2
      c := hi + c1 + c2
    r := r.set! (i + y.size) c
  return norm r

/-- `a * m + c` for single limbs. -/
def mulSmallAdd (a : Big) (m c : UInt64) : Big := Id.run do
  let mut r : Array UInt64 := Array.mkEmpty (a.limbs.size + 1)
  let mut carry := c
  for l in a.limbs do
    let (hi, lo) := mulFull l m
    let t := lo + carry
    r := r.push t
    carry := hi + (if t < lo then 1 else 0)
  if carry != 0 then r := r.push carry
  return norm r

/-! ## Shifts and bitwise operations -/

def shiftLeft (a : Big) (n : Nat) : Big := Id.run do
  if a.isZero then return zero
  let w := n / 64
  let s := (n % 64).toUInt64
  let mut r : Array UInt64 := Array.replicate w 0
  if s == 0 then return ⟨r ++ a.limbs⟩
  let mut c : UInt64 := 0
  for l in a.limbs do
    r := r.push ((l <<< s) ||| c)
    c := l >>> (64 - s)
  if c != 0 then r := r.push c
  return ⟨r⟩

def shiftRight (a : Big) (n : Nat) : Big := Id.run do
  let w := n / 64
  if w ≥ a.limbs.size then return zero
  let s := (n % 64).toUInt64
  let x := a.limbs.extract w a.limbs.size
  if s == 0 then return ⟨x⟩
  let mut r : Array UInt64 := Array.mkEmpty x.size
  for i in [0:x.size] do
    r := r.push ((x[i]! >>> s) ||| (limb x (i + 1) <<< (64 - s)))
  return norm r

private def zipLimbs (f : UInt64 → UInt64 → UInt64) (a b : Big) : Big := Id.run do
  let n := max a.limbs.size b.limbs.size
  let mut r : Array UInt64 := Array.mkEmpty n
  for i in [0:n] do r := r.push (f (limb a.limbs i) (limb b.limbs i))
  return norm r

def land (a b : Big) : Big := zipLimbs (· &&& ·) a b
def lor (a b : Big) : Big := zipLimbs (· ||| ·) a b
def xor (a b : Big) : Big := zipLimbs (· ^^^ ·) a b

/-- Number of significant bits. -/
def bitLength (a : Big) : Nat := Id.run do
  if a.isZero then return 0
  let mut top := a.limbs.back!
  let mut n := 0
  while top != 0 do
    top := top >>> 1
    n := n + 1
  return (a.limbs.size - 1) * 64 + n

/-! ## Division (Knuth D, base 2^32) -/

private def toDigits (a : Array UInt64) : Array UInt64 := Id.run do
  let mut d : Array UInt64 := Array.mkEmpty (2 * a.size)
  for l in a do d := (d.push (l &&& mask32)).push (l >>> 32)
  while d.size > 0 && d.back! == 0 do d := d.pop
  return d

private def ofDigits (d : Array UInt64) : Big := Id.run do
  let mut r : Array UInt64 := Array.mkEmpty ((d.size + 1) / 2)
  let mut i := 0
  while i < d.size do
    r := r.push (d[i]! ||| (limb d (i + 1) <<< 32))
    i := i + 2
  return norm r

private def clz32 (x : UInt64) : UInt64 := Id.run do
  let mut n : UInt64 := 0
  let mut x := x
  while x &&& 0x80000000 == 0 do
    x := x <<< 1
    n := n + 1
  return n

/-- Quotient and remainder of base-2^32 digits by one digit `v` (`0 < v < 2^32`). -/
private def divDigit (u : Array UInt64) (v : UInt64) : Array UInt64 × UInt64 := Id.run do
  let mut q : Array UInt64 := Array.replicate u.size 0
  let mut r : UInt64 := 0
  let mut i := u.size
  while i > 0 do
    i := i - 1
    let num := (r <<< 32) ||| u[i]!
    q := q.set! i (num / v)
    r := num % v
  return (q, r)

/-- Algorithm D on base-2^32 digit arrays; `v.size ≥ 2`, `v.back! ≠ 0`,
`u.size ≥ v.size`. -/
private def divDigits (u v : Array UInt64) : Array UInt64 × Array UInt64 := Id.run do
  let n := v.size
  let m := u.size - n
  let b : UInt64 := 0x100000000
  let s := clz32 v[n - 1]!
  -- normalise: shift both left by s bits so the top divisor digit has its high bit set
  let mut vn : Array UInt64 := Array.replicate n 0
  for i in [0:n] do
    let lo := if i == 0 || s == 0 then 0 else v[i - 1]! >>> (32 - s)
    vn := vn.set! i (((v[i]! <<< s) &&& mask32) ||| lo)
  let mut un : Array UInt64 := Array.replicate (u.size + 1) 0
  un := un.set! u.size (if s == 0 then 0 else u[u.size - 1]! >>> (32 - s))
  for i in [0:u.size] do
    let lo := if i == 0 || s == 0 then 0 else u[i - 1]! >>> (32 - s)
    un := un.set! i (((u[i]! <<< s) &&& mask32) ||| lo)
  let mut q : Array UInt64 := Array.replicate (m + 1) 0
  let vTop := vn[n - 1]!
  let vNext := vn[n - 2]!
  let mut j := m + 1
  while j > 0 do
    j := j - 1
    -- estimate qhat from the top two digits
    let num := (un[j + n]! <<< 32) ||| un[j + n - 1]!
    let mut qhat := num / vTop
    let mut rhat := num - qhat * vTop
    while rhat < b && (qhat ≥ b || qhat * vNext > ((rhat <<< 32) ||| un[j + n - 2]!)) do
      qhat := qhat - 1
      rhat := rhat + vTop
    -- multiply and subtract
    let mut k : UInt64 := 0
    for i in [0:n] do
      let p := qhat * vn[i]!
      let sub := (p &&& mask32) + k
      let cur := un[i + j]!
      let subLo := sub &&& mask32
      un := un.set! (i + j) ((cur - subLo) &&& mask32)
      k := (p >>> 32) + (sub >>> 32) + (if cur < subLo then 1 else 0)
    let top := un[j + n]!
    un := un.set! (j + n) ((top - k) &&& mask32)
    if top < k then
      -- qhat was one too large: add the divisor back
      qhat := qhat - 1
      let mut c : UInt64 := 0
      for i in [0:n] do
        let t := un[i + j]! + vn[i]! + c
        un := un.set! (i + j) (t &&& mask32)
        c := t >>> 32
      un := un.set! (j + n) ((un[j + n]! + c) &&& mask32)
    q := q.set! j qhat
  -- unnormalise the remainder
  let mut r : Array UInt64 := Array.replicate n 0
  for i in [0:n] do
    let hi := if s == 0 then 0 else (un[i + 1]! <<< (32 - s)) &&& mask32
    r := r.set! i ((un[i]! >>> s) ||| hi)
  return (q, r)

/-- `(a / b, a % b)`; division by zero gives `(0, a)` like `Nat`. -/
def divMod (a b : Big) : Big × Big :=
  if b.isZero then (zero, a)
  else if compare a b == .lt then (zero, a)
  else
    let u := toDigits a.limbs
    let v := toDigits b.limbs
    if v.size == 1 then
      let (q, r) := divDigit u v[0]!
      (ofDigits q, ofUInt64 r)
    else
      let (q, r) := divDigits u v
      (ofDigits q, ofDigits r)

def div (a b : Big) : Big := (divMod a b).1
def mod (a b : Big) : Big := (divMod a b).2

/-- Euclid's algorithm. -/
partial def gcd (a b : Big) : Big :=
  if b.isZero then a else gcd b (mod a b)

/-- `a ^ e` by square-and-multiply. -/
def pow (a : Big) (e : Nat) : Big := Id.run do
  let mut r := one
  let mut base := a
  let mut e := e
  while e > 0 do
    if e % 2 == 1 then r := mul r base
    e := e / 2
    if e > 0 then base := mul base base
  return r

/-! ## Decimal -/

/-- Decimal digits only (no sign, no `_`); `none` for an empty or bad string. -/
def ofDecimalString? (s : String) : Option Big := Id.run do
  if s.isEmpty then return none
  let mut acc := zero
  let mut chunk : UInt64 := 0
  let mut mult : UInt64 := 1
  for c in s.toList do
    if !c.isDigit then return none
    chunk := chunk * 10 + (c.toNat - '0'.toNat).toUInt64
    mult := mult * 10
    if mult == 10000000000000000000 then
      acc := mulSmallAdd acc mult chunk
      chunk := 0
      mult := 1
  if mult != 1 then acc := mulSmallAdd acc mult chunk
  return some acc

/-- `a / d, a % d` for `0 < d < 2^32`, on 64-bit limbs. -/
def divSmall (a : Big) (d : UInt64) : Big × UInt64 := Id.run do
  let mut q : Array UInt64 := Array.replicate a.limbs.size 0
  let mut r : UInt64 := 0
  let mut i := a.limbs.size
  while i > 0 do
    i := i - 1
    let l := a.limbs[i]!
    let n1 := (r <<< 32) ||| (l >>> 32)
    let q1 := n1 / d
    r := n1 % d
    let n2 := (r <<< 32) ||| (l &&& mask32)
    let q2 := n2 / d
    r := n2 % d
    q := q.set! i ((q1 <<< 32) ||| q2)
  return (norm q, r)

private def digits9 (x : UInt64) (pad : Bool) : String := Id.run do
  let mut s : List Char := []
  let mut x := x
  for _ in [0:9] do
    if !pad && x == 0 && !s.isEmpty then break
    s := Char.ofNat (48 + (x % 10).toNat) :: s
    x := x / 10
  return String.ofList s

def toDecimalString (a : Big) : String := Id.run do
  if a.isZero then return "0"
  let mut chunks : Array UInt64 := #[]
  let mut x := a
  while !x.isZero do
    let (q, r) := divSmall x 1000000000
    chunks := chunks.push r
    x := q
  let mut out := digits9 chunks.back! false
  let mut i := chunks.size - 1
  while i > 0 do
    i := i - 1
    out := out ++ digits9 chunks[i]! true
  return out

instance : ToString Big := ⟨toDecimalString⟩
instance : Add Big := ⟨add⟩
instance : Sub Big := ⟨sub⟩
instance : Mul Big := ⟨mul⟩
instance : Div Big := ⟨div⟩
instance : Mod Big := ⟨mod⟩

end Big

end Ideil.Rt
