/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Fuzzy matching

A subsequence match with case ignored and with a score. The palette, quick open and the outline use
it. Each query character must occur in the candidate in order. The score has these parts:

* points for each matched character;
* a bonus for each character that immediately follows the previous match (runs);
* a bonus for matches at a word start. A word starts at position 0, after a character that is not
  alphanumeric, or at a change from lower case to upper case.

The function tries each start position of the first character, and matches the rest greedily. The
best score wins. The caller breaks ties with the shorter candidate (`Fuzzy.rank`).
-/

namespace Ideil.UI.Fuzzy

private def isWordStart (cs : Array Char) (i : Nat) : Bool :=
  if i == 0 then true else
  let p := cs[i - 1]!
  let c := cs[i]!
  !(p.isAlphanum) || (p.isLower && c.isUpper)

/-- The score of a match of `q` (already in lower case) as a subsequence of `cand`, with the first
character at `start`. It is `none` if the rest does not match. -/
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

/-- The score of `query` against `cand`, or `none` when it is not a subsequence. The empty query
matches all candidates with score 0. -/
def score (query cand : String) : Option Nat := Id.run do
  -- more characters than the candidate has cannot be a subsequence of it (a byte holds at most
  -- one character, a character at most four bytes): a pasted query costs no more than the
  -- candidate's own length per candidate
  if query.utf8ByteSize > 4 * cand.utf8ByteSize then return none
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

/-- The score of a quick-open path query. The directories of the query (`Check/`, `Ch/Ba`) match
the path segments `cs` one by one (fuzzy in each), and the last part matches the rest. -/
def pathScoreAt (qs cs : List String) : Option Nat := do
  let dirs := qs.dropLast
  if cs.length < dirs.length + 1 then none
  let mut total := 0
  for (q, c) in dirs.zip cs do
    total := total + (← score q c) + 1
  return total + (← score (qs.getLast?.getD "") ("/".intercalate (cs.drop dirs.length)))

/-- `pathScoreAt` from the first segment of the candidate, else from a later one. For example,
`Blueprint/Partial` finds `blueprint/RokickiBlueprint/PartialSums.lean`, as the quick open of VS
Code does. The earliest start that matches is used, and a match from the first segment has a
higher score. -/
def pathScore (query cand : String) : Option Nat := Id.run do
  -- as `score`: the query's characters other than `/` match the candidate's in order, and each `/`
  -- needs a segment of the candidate, so a longer query cannot match
  if query.utf8ByteSize > 5 * cand.utf8ByteSize then return none
  if !query.contains '/' then return score query cand
  let qs := query.splitOn "/"
  let cs := cand.splitOn "/"
  if let some s := pathScoreAt qs cs then return some (s + 1)
  for k in [1:cs.length] do
    if let some s := pathScoreAt qs (cs.drop k) then return some s
  return none

/-- The indices of the candidates that match, with their scores, best first. For ties, the shorter
candidate comes first, then the original order. The empty query keeps the original order. `path`
means a score with `pathScore` (the files of quick open). -/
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

end Ideil.UI.Fuzzy
