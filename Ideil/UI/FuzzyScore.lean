/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Regex

/-!
# The fuzzy score of VS Code, for the workspace symbols

VS Code scores the name of a workspace symbol against the query with its `fuzzyScore`. This is the
scorer of the suggest widget and of the outline, called with `firstMatchCanBeWeak` and
`boostFullMatch`, through `scoreFuzzy2`. VS Code sorts the rows of the picker by that score, then
by name (`compareSymbols`). This module ports that scorer, so Go to Symbol in Workspace orders its
rows as VS Code does:

* `score? pattern word`: the score of the VS Code call `fuzzyScore(pattern, patternLow, 0, word,
  wordLow, 0, { firstMatchCanBeWeak: true, boostFullMatch: true })`. It is `none` when the pattern
  does not match. It is a dynamic program over the characters of the pattern and of the word:
  * a match scores more at the start of the word, after a separator, at an upper-case letter, and
    in a run;
  * a gap costs;
  * each skipped character before the match costs one;
  * a full match gets two.
* `Query`, `query`: the query prepared as the `prepareQuery` of VS Code does it. It removes
  spaces, quotes, `*` and `…`, and splits the query at spaces into pieces.
* `symbolScore? q name detail`: the score of a row in the picker, as `doGetSymbolPicks` calculates
  it. It is the full query against the name. Else, for a query of more than one piece, it is the
  first piece against the name plus the others against the detail (its file).
* `serverQuery q`: what VS Code asks the language server for. It is the first piece of a query of
  more than one piece, else the query as typed.

## Implementation notes

* Positions are codepoints. Those of VS Code are UTF-16 code units, and they are different only
  after characters outside the BMP.
* Lower case is `Ideil.Core.foldCase` (Unicode simple case folding). The `toLowerCase` of VS Code
  is the full lower case.
* An emoji is not a separator here (VS Code treats one as a separator).
* The tables are allocated for each call. VS Code uses module-level tables again, and reads only
  the cells that the call wrote.

## References

* VS Code (Code-OSS, MIT): `src/vs/base/common/filters.ts` (`fuzzyScore`, `_doScore`,
  `isPatternInWord`, `_fillInMaxWordMatchPos`, `isSeparatorAtPos`), `src/vs/base/common/
  fuzzyScorer.ts` (`prepareQuery`, `scoreFuzzy2`), `src/vs/workbench/contrib/search/browser/
  symbolsQuickAccess.ts` (`doGetSymbolPicks`, `compareSymbols`). These were checked against the
  bundle of VS Code 1.145.3, the version that IDEiL follows. The logic is ported, not the text.
-/

namespace Ideil.UI.FuzzyScore

/-- The longest pattern and word of VS Code. Characters after the first 128 are not scored. -/
def maxLen : Nat := 128

/-- True if `c` is a separator of VS Code (`isSeparatorAtPos`). -/
def isSepChar (c : Char) : Bool :=
  "_-. /\\'\":$<>()[]{}".contains c

/-- The cells of the row of a pattern position in the tables, read with `Int` positions (outside
the word: false). -/
structure Word where
  /-- The characters of the word. -/
  cs : Array Char
  /-- In lower case. -/
  low : Array Char

namespace Word

/-- True if the character at `i` is upper case (`isUpperCaseAtPos`). -/
def upper (w : Word) (i : Int) : Bool :=
  i ≥ 0 && i.toNat < w.cs.size && w.cs[i.toNat]! != w.low[i.toNat]!

/-- True if the character at `i` is a separator (`isSeparatorAtPos`). -/
def sep (w : Word) (i : Int) : Bool := i ≥ 0 && i.toNat < w.low.size && isSepChar w.low[i.toNat]!

/-- True if the character at `i` is a space or a tab (`isWhitespaceAtPos`). -/
def space (w : Word) (i : Int) : Bool :=
  i ≥ 0 && i.toNat < w.low.size && (w.low[i.toNat]! == ' ' || w.low[i.toNat]! == '\t')

end Word

/-- The score of a match of pattern character `pp` with word character `wp` (`_doScore`), and if
it is a strong first match. It is `none` when the characters are different. `newMatchStart` means
that there is no match immediately before it. -/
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

/-- The `fuzzyScore` of VS Code for `pattern` against `word` from their starts, with
`firstMatchCanBeWeak` and `boostFullMatch` (see the module docstring). `none`: no match. -/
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

/-- A query as the `prepareQuery` of VS Code prepares it. `normalized` is without spaces, quotes,
`*` and `…` (and a trailing `#`). Its pieces are the parts between spaces that are not empty after
the same normalization, when there is more than one. -/
structure Query where
  /-- The query as typed. -/
  original : String
  /-- Normalized. -/
  normalized : String
  /-- The pieces, each as typed and normalized (empty for a query of one piece). -/
  pieces : Array (String × String) := #[]
deriving Repr, Inhabited

/-- `q` without the characters that the `normalizeQuery` of VS Code removes, and without a
trailing `#` after other characters. -/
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

/-- `scoreFuzzy2`: the score of `target` for a prepared query. It is the score of one piece, or
the sum over more than one piece (each must match). -/
def scoreQuery? (target : String) (q : Query) : Option Int :=
  if q.pieces.size > 1 then
    q.pieces.foldl (init := some 0) fun acc (_, n) => do
      return (← acc) + (← score? n target)
  else score? q.normalized target

/-- The longest query that the workspace-symbol picker scores, in characters. The function does not
read the rest of a longer query (a large paste). Each piece is scored on its first `maxLen`
characters in all cases. Thus only a query of more than eight pieces of `maxLen` can rank
differently. -/
def maxQueryLen : Nat := 8 * maxLen

/-- A workspace-symbol query prepared one time for all the rows that it ranks (`symbolQuery`). -/
structure SymbolQuery where
  /-- True if nothing is typed. -/
  empty : Bool
  /-- The full query (at most `maxQueryLen` characters). -/
  whole : Query
  /-- With more than one piece: the first piece, normalized (scored on the name). -/
  first? : Option String := none
  /-- With more than one piece: the other pieces (scored on the file). -/
  rest : Query
deriving Repr, Inhabited

/-- `q` prepared for `symbolScoreIn?`: cut to `maxQueryLen`, normalized and split one time. -/
def symbolQuery (q : String) : SymbolQuery :=
  let q := (q.take maxQueryLen).toString
  let pq := query q
  if pq.pieces.size ≤ 1 then { empty := q.isEmpty, whole := pq, rest := query "" } else
  { empty := q.isEmpty, whole := pq, first? := pq.pieces[0]?.map (·.2),
    rest := query (" ".intercalate (pq.pieces.extract 1 pq.pieces.size |>.map (·.1)).toList) }

/-- The score of a workspace symbol named `name` whose row shows `detail` (its file), for the
prepared query `sq`. The picker of VS Code calculates it in the same way (see the module docstring).
`none` means that the row is not shown. The empty query shows each row that the server answered,
with no score (`some 0`). -/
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

/-- `symbolScoreIn?` of query `q` as typed, prepared here. A caller that ranks many rows prepares
it one time with `symbolQuery`. -/
def symbolScore? (q : String) (name detail : String) : Option Int :=
  symbolScoreIn? (symbolQuery q) name detail

/-- What VS Code asks the language server for: the first piece of a query of more than one piece,
else the query as typed. -/
def serverQuery (q : String) : String :=
  let pq := query q
  if pq.pieces.size > 1 then (pq.pieces[0]?.map (·.1)).getD q else q

end Ideil.UI.FuzzyScore
