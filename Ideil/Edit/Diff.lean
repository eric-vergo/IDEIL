/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Line diff

`Diff.diffWith a b` aligns two arrays of lines for the side-by-side diff view. `diffLines` gives
only the rows, for tests. The alignment has these steps:

1. It removes the common prefix and the common suffix.
2. If `n * m ≤ cap`, it aligns the middle with a longest common subsequence (LCS). The direction
   table is a `ByteArray` of `n * m` bytes, with one rolling row of lengths. Thus, the default cap
   of 4 000 000 keeps the table at 4 MB.
3. If not, it aligns the middle by position (line `i` against line `i`) and sets the flag
   `truncated` in the result.
4. In each run of rows that are not equal, it pairs the removed and the added lines in order into
   `changed` rows. The other rows stay `removed` or `added`.

The module is pure: it uses no `Lean.*` and no IO.
-/

namespace Ideil.Edit

/-- How the two sides of a diff row relate. -/
inductive RowKind
  /-- The same line on both sides. -/
  | equal
  /-- A line only on the right side. -/
  | added
  /-- A line only on the left side. -/
  | removed
  /-- A removed line paired with an added one. -/
  | changed
deriving Repr, BEq, Inhabited

/-- One row of a side-by-side diff. It has the 0-based line on each side (`none` if there is no line
on that side). -/
structure DiffRow where
  /-- The 0-based line on the left (`a`) side, or `none` when the row has no line on that side. -/
  left : Option Nat
  /-- The 0-based line on the right (`b`) side, or `none` when the row has no line on that side. -/
  right : Option Nat
  /-- How the two sides relate. -/
  kind : RowKind
deriving Repr, BEq, Inhabited

namespace Diff

/-- A diff, and a flag that is true if the middle was aligned by position (because it was too large
for the LCS). -/
structure DiffResult where
  /-- The aligned rows. -/
  rows : Array DiffRow := #[]
  /-- True if the middle was aligned by position because it was too large for the LCS. -/
  truncated : Bool := false
deriving Repr, BEq, Inhabited

/-- A maximal run `[start, stop)` of rows that are not equal (row indices). -/
structure Hunk where
  /-- The index of the first row of the run. -/
  start : Nat
  /-- The index directly after the last row of the run (exclusive). -/
  stop : Nat
deriving Repr, BEq, Inhabited

/-- Pairs the removed and the added rows of each run of rows that are not equal into `changed` rows
(in order). The rows without a pair stay as they are. -/
def pairChanged (rows : Array DiffRow) : Array DiffRow := Id.run do
  let mut out : Array DiffRow := #[]
  let mut rem : Array Nat := #[]
  let mut add : Array Nat := #[]
  let flush (out : Array DiffRow) (rem add : Array Nat) : Array DiffRow := Id.run do
    let mut out := out
    let k := min rem.size add.size
    for i in [0:k] do out := out.push ⟨some rem[i]!, some add[i]!, .changed⟩
    for i in [k:rem.size] do out := out.push ⟨some rem[i]!, none, .removed⟩
    for i in [k:add.size] do out := out.push ⟨none, some add[i]!, .added⟩
    return out
  for r in rows do
    match r.kind with
    | .removed => rem := rem.push (r.left.getD 0)
    | .added => add := add.push (r.right.getD 0)
    | _ =>
      out := flush out rem add
      rem := #[]; add := #[]
      out := out.push r
  return flush out rem add

/-- The LCS alignment of `a[a0:a0+n]` against `b[b0:b0+m]` (raw rows: equal, removed or added). -/
def lcsRows (a b : Array String) (a0 b0 n m : Nat) : Array DiffRow := Id.run do
  let ha := (Array.range n).map fun i => hash a[a0 + i]!
  let hb := (Array.range m).map fun j => hash b[b0 + j]!
  let same (i j : Nat) : Bool := ha[i]! == hb[j]! && a[a0 + i]! == b[b0 + j]!
  -- dir[i*m+j]: 0 = match (diagonal), 1 = skip a[i] (removed), 2 = skip b[j] (added);
  -- lengths of the suffix problem a[i:], b[j:], one row at a time from the bottom
  let mut dir := ByteArray.emptyWithCapacity (n * m)
  for _ in [0:n * m] do dir := dir.push 0
  let mut next : Array Nat := Array.replicate (m + 1) 0
  let mut i := n
  while i > 0 do
    i := i - 1
    let mut cur : Array Nat := Array.replicate (m + 1) 0
    let mut j := m
    while j > 0 do
      j := j - 1
      if same i j then
        cur := cur.set! j (next[j + 1]! + 1)
        dir := dir.set! (i * m + j) 0
      else if next[j]! ≥ cur[j + 1]! then
        cur := cur.set! j next[j]!
        dir := dir.set! (i * m + j) 1
      else
        cur := cur.set! j cur[j + 1]!
        dir := dir.set! (i * m + j) 2
    next := cur
  let mut out : Array DiffRow := #[]
  let mut x := 0
  let mut y := 0
  while x < n || y < m do
    if x == n then
      out := out.push ⟨none, some (b0 + y), .added⟩; y := y + 1
    else if y == m then
      out := out.push ⟨some (a0 + x), none, .removed⟩; x := x + 1
    else
      match dir.get! (x * m + y) with
      | 0 => out := out.push ⟨some (a0 + x), some (b0 + y), .equal⟩; x := x + 1; y := y + 1
      | 1 => out := out.push ⟨some (a0 + x), none, .removed⟩; x := x + 1
      | _ => out := out.push ⟨none, some (b0 + y), .added⟩; y := y + 1
  return out

/-- The alignment by position (line `i` against line `i`) for a middle that is too large for the
LCS. -/
def positionalRows (a b : Array String) (a0 b0 n m : Nat) : Array DiffRow := Id.run do
  let mut out : Array DiffRow := #[]
  for i in [0:max n m] do
    if i < n && i < m then
      let k := if a[a0 + i]! == b[b0 + i]! then RowKind.equal else .changed
      out := out.push ⟨some (a0 + i), some (b0 + i), k⟩
    else if i < n then out := out.push ⟨some (a0 + i), none, .removed⟩
    else out := out.push ⟨none, some (b0 + i), .added⟩
  return out

/-- The side-by-side alignment of `a` (left) and `b` (right), with the `truncated` flag. -/
def diffWith (a b : Array String) (cap : Nat := 4_000_000) : DiffResult := Id.run do
  let na := a.size
  let nb := b.size
  let mut p := 0
  while p < na && p < nb && a[p]! == b[p]! do p := p + 1
  let mut q := 0
  while q < na - p && q < nb - p && a[na - 1 - q]! == b[nb - 1 - q]! do q := q + 1
  let n := na - p - q
  let m := nb - p - q
  let pre := (Array.range p).map fun i => (⟨some i, some i, .equal⟩ : DiffRow)
  let post := (Array.range q).map fun k =>
    (⟨some (na - q + k), some (nb - q + k), .equal⟩ : DiffRow)
  let (mid, truncated) :=
    if n * m ≤ cap then (lcsRows a b p p n m, false)
    else (positionalRows a b p p n m, true)
  return { rows := pairChanged (pre ++ mid ++ post), truncated }

/-- The side-by-side rows of `a` (left) against `b` (right). `diffWith` also tells if the alignment
changed to the alignment by position. -/
def diffLines (a b : Array String) (cap : Nat := 4_000_000) : Array DiffRow :=
  (diffWith a b cap).rows

/-- The runs of non-equal rows. -/
def hunks (rows : Array DiffRow) : Array Hunk := Id.run do
  let mut out : Array Hunk := #[]
  let mut start? : Option Nat := none
  for i in [0:rows.size] do
    let eq := rows[i]!.kind == .equal
    match start?, eq with
    | none, false => start? := some i
    | some s, true => out := out.push ⟨s, i⟩; start? := none
    | _, _ => pure ()
  if let some s := start? then out := out.push ⟨s, rows.size⟩
  return out

end Diff

end Ideil.Edit
