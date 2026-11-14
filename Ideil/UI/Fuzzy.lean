/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Fuzzy matching

Case-insensitive subsequence match with a score, shared by the palette, quick open and the
outline: every query character must appear in the candidate in order. Points per matched
character, a bonus for each character that directly follows the previous match (runs), and a
bonus for matches at a word start (position 0, after a non-alphanumeric character, or a
lower → upper case change). Every start position of the first character is tried, the rest
matched greedily; the best score wins. Ties are broken by the caller with the shorter
candidate (`Fuzzy.rank`).
-/

namespace Ideil.UI.Fuzzy

private def isWordStart (cs : Array Char) (i : Nat) : Bool :=
  if i == 0 then true else
  let p := cs[i - 1]!
  let c := cs[i]!
  !(p.isAlphanum) || (p.isLower && c.isUpper)

/-- Score of matching `q` (already lower-cased) as a subsequence of `cand` starting the
first character at `start`; `none` if the rest does not match. -/
private def scoreFrom (q : Array Char) (cs lc : Array Char) (start : Nat) : Option Nat := Id.run do
  let mut score := 0
  let mut j := start
  let mut prev : Option Nat := none
  for qc in q do
    -- find qc at or after j
    let mut found : Option Nat := none
    let mut k := j
    while k < lc.size && found.isNone do
      if lc[k]! == qc then found := some k
      k := k + 1
    match found with
    | none => return none
    | some i =>
      score := score + 1
      if prev == some (i - 1) && i > 0 then score := score + 5
      if isWordStart cs i then score := score + 3
      prev := some i
      j := i + 1
  return some score

/-- Score of `query` against `cand`, `none` when it is not a subsequence. The empty query
matches everything with score 0. -/
def score (query cand : String) : Option Nat := Id.run do
  let q := (query.toList.map Char.toLower).toArray
  if q.isEmpty then return some 0
  let cs := cand.toList.toArray
  let lc := cs.map Char.toLower
  let mut best : Option Nat := none
  for i in [0:lc.size] do
    if lc[i]! == q[0]! then
      match scoreFrom q cs lc i with
      | some s => if best.all (· < s) then best := some s
      | none => pure ()
  return best

/-- The score of a quick-open path query. The query's directories (`Check/`, `Ch/Ba`) match
the path segments `cs` one by one (fuzzy inside each), and the last part matches the rest. -/
def pathScoreAt (qs cs : List String) : Option Nat := do
  let dirs := qs.dropLast
  if cs.length < dirs.length + 1 then none
  let mut total := 0
  for (q, c) in dirs.zip cs do
    total := total + (← score q c) + 1
  return total + (← score (qs.getLast?.getD "") ("/".intercalate (cs.drop dirs.length)))

/-- `pathScoreAt` from the candidate's first segment, else from a later one (`Blueprint/Partial`
finds `blueprint/RokickiBlueprint/PartialSums.lean`, as VS Code's quick open does), the earliest
start that matches; a match from the first segment scores higher. -/
def pathScore (query cand : String) : Option Nat := Id.run do
  if !query.contains '/' then return score query cand
  let qs := query.splitOn "/"
  let cs := cand.splitOn "/"
  if let some s := pathScoreAt qs cs then return some (s + 1)
  for k in [1:cs.length] do
    if let some s := pathScoreAt qs (cs.drop k) then return some s
  return none

/-- Indices of the matching candidates with their scores, best first; ties: shorter
candidate first, then the original order. The empty query keeps the original order.
`path`: score with `pathScore` (quick open's files). -/
def rank (query : String) (cands : Array String) (path : Bool := false) : Array (Nat × Nat) :=
  -- nothing typed: everything, in the given order
  if query.isEmpty then cands.zipIdx.map fun (_, i) => (i, 0) else
  let ms := (cands.zipIdx.filterMap fun (c, i) =>
    (if path then pathScore query c else score query c).map fun s => (i, s))
  ms.qsort fun (i, a) (j, b) =>
    if a != b then a > b else
    let li := (cands.getD i "").length
    let lj := (cands.getD j "").length
    if li != lj then li < lj else i < j

/-- Indices of the matching candidates with their scores, best first; ties: the name in lower
case, then the original order (VS Code's order of workspace symbols: score, then name). The empty
query keeps the original order. -/
def rankByName (query : String) (cands : Array String) : Array (Nat × Nat) :=
  if query.isEmpty then cands.zipIdx.map fun (_, i) => (i, 0) else
  let lower := cands.map (·.toLower)
  let ms := cands.zipIdx.filterMap fun (c, i) => (score query c).map fun s => (i, s)
  ms.qsort fun (i, a) (j, b) =>
    if a != b then a > b else
    let li := lower.getD i ""
    let lj := lower.getD j ""
    if li != lj then li < lj else i < j

end Ideil.UI.Fuzzy
