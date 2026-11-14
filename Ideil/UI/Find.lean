/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.Regex
import Ideil.Term.Input

/-!
# Find / replace bar

The state and the pure pieces of the find bar: single-line, smart-case search (`Find.search`:
literal, or a regular expression from `Ideil/Core/Regex.lean`, optionally whole word), the
current-match bookkeeping and text-field editing. The bar sits on the row(s) right above the
message line (`Layout.find`); the editor shrinks by one row, two with the replace row. What it
shows is its view model (`Ideil/UI/VM/Find.lean`), drawn in cells by `CellFind` and in pixels by
`PxFind`. The reducer side (keys, replace, keeping the matches current) is in
`Ideil/UI/RunPanel.lean`, which can see `State`; `State.findMatches?`/`findCurrent?` hand the
visible matches to `drawEditorRow`'s layer 7.

`SearchQuery` is shared with the project-wide search (`Ideil/UI/Search.lean`), so both match the
same way.

```
| editor ...                                                           |
| Find:    query                                 3/12  Enter next, Esc |
| Replace: text                         Enter replace, Alt-Enter all   |
| message line                                                         |
| status bar                                                           |
```
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- The bar's text field that has the cursor. -/
inductive FindField
  /-- The query. -/
  | find
  /-- The replacement. -/
  | replace
deriving Repr, BEq, Inhabited

/-- The bar's buttons: `[↑] [↓] [Aa] [ab] [.*] [×]` on the find row, `[Replace] [All]` on the
replace row. -/
inductive FindButton
  /-- `[↑]`: the previous match. -/
  | prev
  /-- `[↓]`: the next match. -/
  | next
  /-- `[Aa]`: match case. -/
  | matchCase
  /-- `[×]`: close the bar. -/
  | close
  /-- `[Replace]`: replace the current match. -/
  | replaceOne
  /-- `[All]`: replace every match. -/
  | replaceAll
  /-- `[ab]`: whole word. -/
  | wholeWord
  /-- `[.*]`: regular expression. -/
  | regex
deriving Repr, BEq, Inhabited

/-! ### The query shared by the find bar and project search -/

/-- What to search for: the text, the case rule (`none`: smart case, a capital letter matches
case), whole word (Lean identifier edges), and whether the text is a regular expression. -/
structure SearchQuery where
  /-- The text or pattern. -/
  text : String := ""
  /-- Match case forced on / off; `none`: smart case. -/
  matchCase : Option Bool := none
  /-- Matches must start and end at identifier edges. -/
  wholeWord : Bool := false
  /-- `text` is a regular expression. -/
  regex : Bool := false
deriving Repr, BEq, Inhabited

instance : Coe String SearchQuery := ⟨fun t => { text := t }⟩

namespace SearchQuery

/-- The effective case rule: forced, else smart case: the query holds a capital as the matcher's
folding sees it (`Ideil.Core.isCapital`; for a pattern, outside escapes). -/
def caseOn (q : SearchQuery) : Bool :=
  q.matchCase.getD
    (if q.regex then Ideil.Core.Regex.hasUpperLiteral q.text else q.text.any Ideil.Core.isCapital)

/-- The compiled pattern (regex mode only). -/
def compiled? (q : SearchQuery) : Option (Except String Ideil.Core.Regex) :=
  if q.regex && !q.text.isEmpty then some (Ideil.Core.Regex.compile q.text q.caseOn q.wholeWord)
  else none

/-- The pattern's error, if it is an invalid regular expression. -/
def error? (q : SearchQuery) : Option String :=
  match q.compiled? with | some (.error e) => some e | _ => none

/-- A short tag naming the options (part of the find bar's staleness key). -/
def tag (q : SearchQuery) : String :=
  (match q.matchCase with | some true => "A" | some false => "a" | none => "") ++
  (if q.wholeWord then "w" else "") ++ (if q.regex then "r" else "")

end SearchQuery

/-! ### The find bar -/

/-- The find bar's state. -/
structure FindState where
  /-- The query. -/
  query : String := ""
  /-- The replacement. -/
  replacement : String := ""
  /-- The replace row is shown (second Ctrl-F, GUI Ctrl-H). -/
  showReplace : Bool := false
  /-- The field with the cursor. -/
  field : FindField := .find
  /-- Codepoint index into the active field. -/
  cursor : Nat := 0
  /-- The query is selected (the bar reopened on the last query or the selection): the
  first typed character replaces it, as in VS Code. Any field key clears it. -/
  selectAll : Bool := false
  /-- The bar takes the keys; `false` after a click in the text (the bar stays open). -/
  focused : Bool := true
  /-- Every match, in document order (capped at `Find.cap`). -/
  hits : Array (Pos × Pos) := #[]
  /-- More than `Find.cap` matches exist. -/
  capped : Bool := false
  /-- The current match, an index into `hits`. -/
  current : Option Nat := none
  /-- Cursor and scroll when the bar opened: Esc goes back there unless Enter was pressed. -/
  origin : Pos := ⟨0, 0⟩
  /-- The scroll (line, column) when the bar opened. -/
  originScroll : Nat × Nat := (0, 0)
  /-- Enter / F3 / a replace was used: Esc keeps the cursor where it is. -/
  navigated : Bool := false
  /-- The document `hits` was computed for. -/
  forPath : System.FilePath := ""
  /-- The buffer lines `hits` was computed for. -/
  forLines : Array String := #[]
  /-- The query `hits` was computed for, after its options' tag (`caseTag`). -/
  forQuery : String := ""
  /-- Match case forced on / off (`[Aa]`, Alt-C in the bar); `none`: smart case. -/
  matchCase : Option Bool := none
  /-- Whole word (`[ab]`, Alt-W in the bar, Alt-Cmd-W in the GUI). -/
  wholeWord : Bool := false
  /-- The query is a regular expression (`[.*]`, Alt-R, Alt-Cmd-R). -/
  regex : Bool := false
  /-- The query's error when it is an invalid regular expression (it then matches nothing). -/
  error : Option String := none
  /-- Lines whose regular-expression search the step budget stopped early (`Find.searchCut`):
  the count then reads `n+`, with a note that the search stopped early. -/
  cutLines : Nat := 0
deriving Inhabited

namespace Find

/-- At most this many matches are kept; the count then reads `10000+`. -/
def cap : Nat := 10000

/-- A literal query's matches in `lines` and whether `limit` cut them (`searchCut`'s literal
case). -/
def searchLiteral (lines : Array String) (q : SearchQuery) (limit : Nat) :
    Array (Pos × Pos) × Bool := Id.run do
  let cs := q.caseOn  -- `[Aa]` forces it
  let norm : Char → Char := if cs then id else Ideil.Core.foldCase
  let qa := (q.text.toList.map norm).toArray
  let qn := qa.size
  let q0 := qa[0]!
  let mut out : Array (Pos × Pos) := #[]
  for li in [0:lines.size] do
    let line := lines[li]!
    if !(line.any fun c => norm c == q0) then continue
    let raw := line.toList.toArray
    let la := raw.map norm
    if la.size < qn then continue
    let mut i := 0
    while i + qn ≤ la.size do
      let mut ok := true
      for j in [0:qn] do
        if la[i + j]! != qa[j]! then ok := false; break
      if ok && q.wholeWord then
        ok := Ideil.Core.Regex.wordEdgeL raw i && Ideil.Core.Regex.wordEdgeR raw (i + qn)
      if ok then
        if out.size ≥ limit then return (out, true)
        out := out.push (⟨li, i⟩, ⟨li, i + qn⟩)
        i := i + qn
      else i := i + 1
  return (out, false)

/-- What `searchCut` found: the matches, whether `limit` cut them, and how many lines a regular
expression's step budget (`Regex.stepBudget`) stopped before their end. -/
structure Found where
  /-- The matches, in document order. -/
  hits : Array (Pos × Pos) := #[]
  /-- The limit was reached. -/
  capped : Bool := false
  /-- Lines whose search the step budget stopped early (matches there may be missing). -/
  cutLines : Nat := 0

/-- The matches of `q` in `lines` (non-overlapping per line, codepoint columns), at most
`limit`, with whether the limit cut them and how many lines the regular expression's step budget
cut short (`Found`). A literal query is searched
directly (whole word: identifier edges, `Regex.wordEdgeL` / `wordEdgeR`); a regular expression
through `Ideil.Core.Regex` (an invalid one matches nothing, see `SearchQuery.error?`). `compiled`
is `q.compiled?`; a caller searching many files with one query passes it, compiled once. -/
def searchCut (lines : Array String) (q : SearchQuery) (limit : Nat := cap)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) : Found := Id.run do
  if q.text.isEmpty then return {}
  if q.regex then
    let some (.ok r) := compiled | return {}
    let mut out : Array (Pos × Pos) := #[]
    let mut cut := 0
    for li in [0:lines.size] do
      let (ms, short) := r.findAll lines[li]!
      if short then cut := cut + 1
      for (a, b) in ms do
        if out.size ≥ limit then return { hits := out, capped := true, cutLines := cut }
        out := out.push (⟨li, a⟩, ⟨li, b⟩)
    return { hits := out, cutLines := cut }
  let (ms, capped) := searchLiteral lines q limit
  return { hits := ms, capped }
/-- `searchCut`'s matches and whether `limit` cut them (the step budget's cut lines dropped: the
callers that show a count use `searchCut`). -/
def search (lines : Array String) (q : SearchQuery) (limit : Nat := cap)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) :
    Array (Pos × Pos) × Bool :=
  let f := searchCut lines q limit compiled
  (f.hits, f.capped)

/-- The replacement text of each match of `ms` (`q`'s matches in `lines`): `r` itself, or for a
regular expression `r` with `$1` / `$&` expanded (`Regex.expand`). -/
def replacements (lines : Array String) (ms : Array (Pos × Pos)) (q : SearchQuery) (r : String) :
    Array String :=
  match q.compiled? with
  | some (.ok rx) =>
    ms.map fun (a, b) =>
      match rx.matchAt? (lines.getD a.line "") a.col (b.col - a.col) with
      | some m => rx.expand m r
      | none => r
  | _ => ms.map fun _ => r

/-- Index of the first match starting at or after `p`, wrapping to the first. -/
def firstAtOrAfter (ms : Array (Pos × Pos)) (p : Pos) : Option Nat :=
  if ms.isEmpty then none else
  some ((ms.findIdx? fun (a, _) => decide (p ≤ a)).getD 0)

/-- Index of the first match with `line ≥ l` (binary search; `ms.size` if none). -/
def lowerLine (ms : Array (Pos × Pos)) (l : Nat) : Nat := Id.run do
  let mut lo := 0
  let mut hi := ms.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if ms[mid]!.1.line < l then lo := mid + 1 else hi := mid
  return lo

/-- Matches touching lines `[first, first + n)`. -/
def visible (ms : Array (Pos × Pos)) (first n : Nat) : Array (Pos × Pos) :=
  let i := lowerLine ms first
  (ms.extract i ms.size).takeWhile fun (a, _) => a.line < first + n

/-- Line `line` with each match of `ms` replaced by its own text (`ms` sorted, on that line). -/
def replaceInLineWith (line : String) (ms : Array ((Pos × Pos) × String)) : String := Id.run do
  let cs := line.toList.toArray
  let mut out := ""
  let mut i := 0
  for ((a, b), r) in ms do
    for k in [i:a.col] do out := out.push cs[k]!
    out := out ++ r
    i := b.col
  for k in [i:cs.size] do out := out.push cs[k]!
  return out

/-- Line `line` with every match of `ms` on it replaced by `r` (`ms` sorted, on that line). -/
def replaceInLine (line : String) (ms : Array (Pos × Pos)) (r : String) : String :=
  replaceInLineWith line (ms.map (·, r))

/-- Every match replaced by its own text (one pass over the affected lines). -/
def replaceAllWith (lines : Array String) (ms : Array ((Pos × Pos) × String)) : Array String :=
  Id.run do
  let mut lines := lines
  let mut i := 0
  while i < ms.size do
    let l := ms[i]!.1.1.line
    let same := (ms.extract i ms.size).takeWhile (·.1.1.line == l)
    lines := lines.set! l (replaceInLineWith (lines[l]!) same)
    i := i + same.size
  return lines

/-- Every match replaced by `r` (one pass over the affected lines). -/
def replaceAll (lines : Array String) (ms : Array (Pos × Pos)) (r : String) : Array String :=
  replaceAllWith lines (ms.map (·, r))

end Find

namespace FindState

/-- Rows the bar takes (1, 2 with the replace row). -/
def rows (f : FindState) : Nat := if f.showReplace then 2 else 1

/-- The active field's text. -/
def text (f : FindState) : String := if f.field == .find then f.query else f.replacement

/-- `f` with the active field's text set to `t` (the cursor unchanged). -/
def setText (f : FindState) (t : String) : FindState :=
  if f.field == .find then { f with query := t } else { f with replacement := t }

/-- `3/12`, `?/12` (no current), `No results`, with `10000+` past the cap; when the step budget
stopped a long line's regular-expression search early, `n+` and `(stopped early)`. -/
def countText (f : FindState) : String :=
  if f.query.isEmpty then "" else
  if let some e := f.error then s!"Error: {e}" else
  let early := if f.cutLines > 0 then " (stopped early)" else ""
  if f.hits.isEmpty then (if f.cutLines > 0 then "No results" ++ early else "No results") else
  let total := if f.capped then s!"{Find.cap}+"
    else if f.cutLines > 0 then s!"{f.hits.size}+" else toString f.hits.size
  match f.current with
  | some i => s!"{i + 1}/{total}{early}"
  | none => s!"?/{total}{early}"

/-- The current match. -/
def currentMatch? (f : FindState) : Option (Pos × Pos) := f.current.bind (f.hits[·]?)

/-- The bar's query with its options. -/
def toQuery (f : FindState) : SearchQuery :=
  { text := f.query, matchCase := f.matchCase, wholeWord := f.wholeWord, regex := f.regex }

/-- `forQuery`'s prefix naming the options (match case, whole word, regex), so a toggle makes the
hits stale. -/
def caseTag (f : FindState) : String := f.toQuery.tag ++ "|"

/-- The effective case rule. -/
def caseOn (f : FindState) : Bool := f.toQuery.caseOn

/-- Recompute `hits` for `lines` (keeps `current` on the match at/after `near`). -/
def recompute (f : FindState) (path : System.FilePath) (lines : Array String) (near : Pos) :
    FindState :=
  let q := f.toQuery
  let r := Find.searchCut lines q
  let ms := r.hits
  { f with hits := ms, capped := r.capped, cutLines := r.cutLines,
           current := Find.firstAtOrAfter ms near, error := q.error?,
           forPath := path, forLines := lines, forQuery := f.caseTag ++ f.query }

/-- The replacement text of each of `ms` (`$1`, `$&` expanded when regex is on). -/
def replacementsFor (f : FindState) (lines : Array String) (ms : Array (Pos × Pos)) :
    Array String :=
  Find.replacements lines ms f.toQuery f.replacement

/-- Whether `hits` is stale for this document. -/
def stale (f : FindState) (path : System.FilePath) (lines : Array String) : Bool :=
  f.forQuery != f.caseTag ++ f.query || f.forPath != path || f.forLines != lines

/-- Text-field editing on the active field: `none` when `k` is not a field key. -/
def editKey (f : FindState) (k : Key) : Option FindState :=
  -- typing, a paste or a delete replaces a selected query; movement keys deselect
  let f := if !f.selectAll then f else
    match k with
    | .char _ | .paste _ | .backspace | .delete =>
      { f.setText "" with cursor := 0, selectAll := false }
    | _ => { f with selectAll := false }
  let cs := f.text.toList
  let cur := min f.cursor cs.length
  let put (cs' : List Char) (c : Nat) : FindState :=
    { f.setText (String.ofList cs') with cursor := c }
  match k with
  | .char c => some (put (cs.take cur ++ [c] ++ cs.drop cur) (cur + 1))
  | .paste t =>
    -- single-line: line breaks and tabs become spaces
    let ins := t.toList.map fun c => if c == '\n' || c == '\r' || c == '\t' then ' ' else c
    some (put (cs.take cur ++ ins ++ cs.drop cur) (cur + ins.length))
  | .backspace => some (if cur == 0 then f else put (cs.take (cur - 1) ++ cs.drop cur) (cur - 1))
  | .delete => some (if cur ≥ cs.length then f else put (cs.take cur ++ cs.drop (cur + 1)) cur)
  | .left => some { f with cursor := cur - 1 }
  | .right => some { f with cursor := min (cur + 1) cs.length }
  | .home => some { f with cursor := 0 }
  | .endKey => some { f with cursor := cs.length }
  | _ => none

/-- The macOS text-field keys on the active field, as in every Mac text field (and
VS Code's find input): Cmd-Left / Right the start / end, Option-Left / Right by word,
Cmd-Backspace / Cmd-Delete delete to the start / end, Option-Backspace / Option-Delete a word.
A selected query (`selectAll`) is deleted whole, a move deselects it. `none`: not one of them. -/
def macFieldKey (f : FindState) (k : Key) (m : Mods) : Option FindState :=
  let cs := f.text.toList.toArray
  let cur := min f.cursor cs.size
  let isW (c : Char) : Bool := c.isAlphanum || c == '_' || c == '\'' || c.toNat > 127
  let wordL : Nat := Id.run do
    let mut i := cur
    while i > 0 && !isW cs[i - 1]! do i := i - 1
    while i > 0 && isW cs[i - 1]! do i := i - 1
    return i
  let wordR : Nat := Id.run do
    let mut i := cur
    while i < cs.size && !isW cs[i]! do i := i + 1
    while i < cs.size && isW cs[i]! do i := i + 1
    return i
  let cut (a b : Nat) : FindState :=
    { f.setText (String.ofList (cs.toList.take a ++ cs.toList.drop b)) with
      cursor := a, selectAll := false }
  let move (c : Nat) : FindState := { f with cursor := c, selectAll := false }
  let del (a b : Nat) : FindState := if f.selectAll then cut 0 cs.size else cut a b
  if m.cmd && !m.alt && !m.shift then
    match k with
    | .left => some (move 0) | .right => some (move cs.size)
    | .backspace => some (del 0 cur) | .delete => some (del cur cs.size)
    | _ => none
  else if m.alt && !m.ctrl && !m.shift then
    match k with
    | .left => some (move wordL) | .right => some (move wordR)
    | .backspace => some (del wordL cur) | .delete => some (del cur wordR)
    | _ => none
  else none

end FindState

end Ideil.UI
