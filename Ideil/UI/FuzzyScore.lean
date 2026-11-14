/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Regex

/-!
# VS Code's fuzzy score, for the workspace symbols

VS Code scores a workspace symbol's name against the query with its `fuzzyScore` (the scorer of
the suggest widget and the outline, called with `firstMatchCanBeWeak` and `boostFullMatch`, through
`scoreFuzzy2`) and sorts the picker's rows by that score, then by name (`compareSymbols`). This
module ports that scorer, so Go to Symbol in Workspace orders its rows as VS Code does:

* `score? pattern word`: VS Code's `fuzzyScore(pattern, patternLow, 0, word, wordLow, 0,
  { firstMatchCanBeWeak: true, boostFullMatch: true })`'s score, `none` when the pattern does not
  match. A dynamic program over the pattern's and the word's characters: a match scores more at the
  word's start, after a separator or at an upper-case letter, and in a run; a gap costs; each
  skipped character before the match costs one; a full match gains two.
* `Query`, `query`: the query prepared as VS Code's `prepareQuery` does (spaces, quotes, `*` and
  `…` removed; split at spaces into pieces).
* `symbolScore? q name detail`: the picker's score of a row as `doGetSymbolPicks` computes it: the
  whole query against the name; else, for a query of several pieces, the first piece against the
  name plus the others against the row's detail (its file).
* `serverQuery q`: what VS Code asks the language server for: the first piece of a query of
  several, else the query as typed.

## Implementation notes

Positions are codepoints (VS Code's are UTF-16 code units: they differ only after characters
outside the BMP); lower case is `Ideil.Core.foldCase` (ASCII, Latin-1 and Greek letters; VS
Code's `toLowerCase` lowers every letter); an emoji is not a separator here (VS Code treats one as
a separator). The tables are
allocated per call (VS Code reuses module-level tables; it reads only the cells the call wrote).

## References

* VS Code (Code-OSS, MIT): `src/vs/base/common/filters.ts` (`fuzzyScore`, `_doScore`,
  `isPatternInWord`, `_fillInMaxWordMatchPos`, `isSeparatorAtPos`), `src/vs/base/common/
  fuzzyScorer.ts` (`prepareQuery`, `scoreFuzzy2`), `src/vs/workbench/contrib/search/browser/
  symbolsQuickAccess.ts` (`doGetSymbolPicks`, `compareSymbols`); checked against the bundle of the
  pinned VS Code 1.145.3. The logic is ported, not the text.
-/

namespace Ideil.UI.FuzzyScore

/-- VS Code's longest pattern and word: characters after the first 128 are not scored. -/
def maxLen : Nat := 128

/-- VS Code's separators (`isSeparatorAtPos`). -/
def isSepChar (c : Char) : Bool :=
  "_-. /\\'\":$<>()[]{}".contains c

/-- The cells of a pattern position's row of the tables, read with `Int` positions (outside the
word: false). -/
structure Word where
  /-- The word's characters. -/
  cs : Array Char
  /-- Lower-cased. -/
  low : Array Char

namespace Word

/-- An upper-case character at `i` (`isUpperCaseAtPos`). -/
def upper (w : Word) (i : Int) : Bool :=
  i ≥ 0 && i.toNat < w.cs.size && w.cs[i.toNat]! != w.low[i.toNat]!

/-- A separator at `i` (`isSeparatorAtPos`). -/
def sep (w : Word) (i : Int) : Bool := i ≥ 0 && i.toNat < w.low.size && isSepChar w.low[i.toNat]!

/-- A space or a tab at `i` (`isWhitespaceAtPos`). -/
def space (w : Word) (i : Int) : Bool :=
  i ≥ 0 && i.toNat < w.low.size && (w.low[i.toNat]! == ' ' || w.low[i.toNat]! == '\t')

end Word

/-- The score of matching pattern character `pp` with word character `wp` (`_doScore`), and
whether it is a strong first match; `none` when the characters differ. `newMatchStart`: no
match just before it. -/
def doScore (p pLow : Array Char) (w : Word) (pp wp : Nat) (newMatchStart : Bool) :
    Option Int × Bool := Id.run do
  if pLow[pp]! != w.low[wp]! then return (none, false)
  let wpi : Int := wp
  let mut score : Int := 1
  let mut gap := false
  if wp == pp then
    score := if p[pp]! == w.cs[wp]! then 7 else 5
  else if w.upper wpi && (wp == 0 || !w.upper (wpi - 1)) then
    score := if p[pp]! == w.cs[wp]! then 7 else 5
    gap := true
  else if w.sep wpi && (wp == 0 || !w.sep (wpi - 1)) then
    score := 5
  else if w.sep (wpi - 1) || w.space (wpi - 1) then
    score := 5
    gap := true
  let strong := score > 1 && pp == 0
  if !gap then gap := w.upper wpi || w.sep (wpi - 1) || w.space (wpi - 1)
  if pp == 0 then
    if wp > 0 then score := score - (if gap then 3 else 5)
  else if newMatchStart then score := score + (if gap then 2 else 0)
  else score := score + (if gap then 0 else 1)
  if wp + 1 == w.cs.size then score := score - (if gap then 3 else 5)
  return (some score, strong)

/-- VS Code's `fuzzyScore` of `pattern` against `word` from their starts, with
`firstMatchCanBeWeak` and `boostFullMatch` (module docstring); `none`: no match. -/
def score? (pattern word : String) : Option Int := Id.run do
  -- only the first `maxLen` characters are read (a pasted query of any length costs no more)
  let p := (pattern.take maxLen).toString.toList.toArray
  let wcs := (word.take maxLen).toString.toList.toArray
  let w : Word := { cs := wcs, low := wcs.map Ideil.Core.foldCase }
  let pLow := p.map Ideil.Core.foldCase
  let pl := p.size
  let wl := wcs.size
  if pl == 0 || wl == 0 || pl > wl then return none
  -- the pattern's characters in order in the word, each at its first possible position
  let mut minPos := Array.replicate pl 0
  let mut pp := 0
  let mut wp := 0
  while pp < pl && wp < wl do
    if pLow[pp]! == w.low[wp]! then
      minPos := minPos.set! pp wp
      pp := pp + 1
    wp := wp + 1
  if pp != pl then return none
  -- and at its last possible position
  let mut maxPos := Array.replicate pl 0
  let mut pq : Int := pl - 1
  let mut wq : Int := wl - 1
  while pq ≥ 0 && wq ≥ 0 do
    if pLow[pq.toNat]! == w.low[wq.toNat]! then
      maxPos := maxPos.set! pq.toNat wq.toNat
      pq := pq - 1
    wq := wq - 1
  let cols := wl + 1
  let idx (r c : Nat) : Nat := r * cols + c
  let mut table : Array Int := Array.replicate ((pl + 1) * cols) 0
  let mut arrows : Array Nat := Array.replicate ((pl + 1) * cols) 0
  let mut diag : Array Nat := Array.replicate ((pl + 1) * cols) 0
  for row in [1:pl + 1] do
    let ppos := row - 1
    let minW := minPos[ppos]!
    let maxW := maxPos[ppos]!
    let nextMax := if ppos + 1 < pl then maxPos[ppos + 1]! else wl
    for wpos in [minW:nextMax] do
      let column := wpos + 1
      let sc := if wpos ≤ maxW then
          (doScore p pLow w ppos wpos (diag[idx (row - 1) (column - 1)]! == 0)).1
        else none
      let diagScore := sc.map (· + table[idx (row - 1) (column - 1)]!)
      let canLeft := wpos > minW
      let penalty (c : Nat) : Int := if diag[idx row c]! > 0 then -5 else 0
      let leftScore : Int :=
        if canLeft then table[idx row (column - 1)]! + penalty (column - 1) else 0
      let canLL := wpos > minW + 1 && diag[idx row (column - 1)]! > 0
      let llScore : Int := if canLL then table[idx row (column - 2)]! + penalty (column - 2) else 0
      if canLL && (!canLeft || llScore ≥ leftScore) && diagScore.all (llScore ≥ ·) then
        table := table.set! (idx row column) llScore
        arrows := arrows.set! (idx row column) 3
        diag := diag.set! (idx row column) 0
      else if canLeft && diagScore.all (leftScore ≥ ·) then
        table := table.set! (idx row column) leftScore
        arrows := arrows.set! (idx row column) 2
        diag := diag.set! (idx row column) 0
      else
        match diagScore with
        | some d =>
          table := table.set! (idx row column) d
          arrows := arrows.set! (idx row column) 1
          diag := diag.set! (idx row column) (diag[idx (row - 1) (column - 1)]! + 1)
        | none => return none
  -- walk back along the chosen matches
  let mut result : Int := table[idx pl wl]!
  let mut row : Nat := pl
  let mut column : Int := wl
  let mut back : Nat := 0
  let mut maxMatchColumn : Int := 0
  while row ≥ 1 do
    let mut dc : Int := column
    let mut walking := true
    while walking && dc ≥ 1 do
      match arrows[idx row dc.toNat]! with
      | 3 => dc := dc - 2
      | 2 => dc := dc - 1
      | _ => walking := false
    if back > 1 && column ≥ 1 && pLow[row - 1]! == w.low[(column - 1).toNat]! &&
        !w.upper (dc - 1) && back + 1 > diag[idx row dc.toNat]! then
      dc := column
    back := if dc == column then back + 1 else 1
    if maxMatchColumn == 0 then maxMatchColumn := dc
    row := row - 1
    column := dc - 1
  if wl == pl then result := result + 2
  return some (result - (maxMatchColumn - pl))

/-- A query as VS Code's `prepareQuery` prepares it: `normalized` without spaces, quotes, `*` and
`…` (and a trailing `#`), and its pieces (the parts between spaces that are not empty after the
same normalisation) when there are several. -/
structure Query where
  /-- The query as typed. -/
  original : String
  /-- Normalised. -/
  normalized : String
  /-- The pieces, each as typed and normalised (empty for a query of one piece). -/
  pieces : Array (String × String) := #[]
deriving Repr, Inhabited

/-- `q` without the characters VS Code's `normalizeQuery` removes, and without a trailing `#`
after other characters. -/
def normalize (q : String) : String :=
  let s := String.ofList (q.toList.filter fun c => !(c.isWhitespace || c == '"' || c == '*' ||
    c == '…'))
  if s.length > 1 && s.endsWith "#" then (s.dropEnd 1).toString else s

/-- `q` prepared (`Query`). -/
def query (q : String) : Query :=
  let parts := q.splitOn " "
  let pieces := if parts.length > 1 then
      (parts.filterMap fun p =>
        let n := normalize p
        if n.isEmpty then none else some (p, n)).toArray
    else #[]
  { original := q, normalized := normalize q, pieces }

/-- `scoreFuzzy2`: the score of `target` for a prepared query: one piece's score, or the sum over
several pieces (each must match). -/
def scoreQuery? (target : String) (q : Query) : Option Int :=
  if q.pieces.size > 1 then
    q.pieces.foldl (init := some 0) fun acc (_, n) => do
      return (← acc) + (← score? n target)
  else score? q.normalized target

/-- The longest query the workspace-symbol picker scores, in characters: the rest of a longer one
(a large paste) is not read. Each piece is scored on its first `maxLen` characters anyway, so only
a query of more than eight pieces of `maxLen` could rank differently. -/
def maxQueryLen : Nat := 8 * maxLen

/-- A workspace-symbol query prepared once for all the rows it ranks (`symbolQuery`). -/
structure SymbolQuery where
  /-- Nothing typed. -/
  empty : Bool
  /-- The whole query (at most `maxQueryLen` characters). -/
  whole : Query
  /-- With several pieces: the first, normalised (scored on the name). -/
  first? : Option String := none
  /-- With several pieces: the others (scored on the file). -/
  rest : Query
deriving Repr, Inhabited

/-- `q` prepared for `symbolScoreIn?`: cut to `maxQueryLen`, normalised and split once. -/
def symbolQuery (q : String) : SymbolQuery :=
  let q := (q.take maxQueryLen).toString
  let pq := query q
  if pq.pieces.size ≤ 1 then { empty := q.isEmpty, whole := pq, rest := query "" } else
  { empty := q.isEmpty, whole := pq, first? := pq.pieces[0]?.map (·.2),
    rest := query (" ".intercalate (pq.pieces.extract 1 pq.pieces.size |>.map (·.1)).toList) }

/-- The score of a workspace symbol named `name` whose row shows `detail` (its file), for the
prepared query `sq`, as VS Code's picker computes it (module docstring); `none`: the row is not
shown. The empty query shows every row the server answered, with no score (`some 0`). -/
def symbolScoreIn? (sq : SymbolQuery) (name detail : String) : Option Int :=
  if sq.empty then some 0 else
  match sq.first? with
  | none => score? sq.whole.normalized name
  | some first =>
    -- the whole query on the name first; else the first piece on the name, the rest on the file
    match score? sq.whole.normalized name with
    | some s => some s
    | none => do
      let s ← score? first name
      let r ← scoreQuery? detail sq.rest
      return s + r

/-- `symbolScoreIn?` of query `q` as typed (prepared here: a caller ranking many rows prepares it
once with `symbolQuery`). -/
def symbolScore? (q : String) (name detail : String) : Option Int :=
  symbolScoreIn? (symbolQuery q) name detail

/-- What VS Code asks the language server for: the first piece of a query of several, else the
query as typed. -/
def serverQuery (q : String) : String :=
  let pq := query q
  if pq.pieces.size > 1 then (pq.pieces[0]?.map (·.1)).getD q else q

end Ideil.UI.FuzzyScore
