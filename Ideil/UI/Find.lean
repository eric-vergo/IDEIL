import Ideil.Core.Buffer
import Ideil.Core.Regex
import Ideil.Term.Screen
import Ideil.UI.Theme
import Ideil.UI.Layout
import Ideil.Term.Input

/-!
# Find / replace bar (WP2-P4)

The state and the pure pieces of the find bar: single-line, smart-case search (`Find.search`:
literal, or a regular expression from `Ideil/Core/Regex.lean`, optionally whole word), the current-match bookkeeping, text-field editing and drawing. The bar sits on
the row(s) right above the message line (`Layout.find`); the editor shrinks by one row, two with
the replace row. The reducer side (keys, replace, keeping the matches current) is in
`Ideil/UI/RunPanel.lean`, which can see `State`; `State.findMatches?`/`findCurrent?` hand the
visible matches to `drawEditorRow`'s layer 7.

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

inductive FindField | find | replace
deriving Repr, BEq, Inhabited

/-- Round 4 M1: the bar's buttons: `[↑] [↓] [Aa] [ab] [.*] [×]` on the find row (previous, next,
match case, whole word, regular expression, close), `[Replace] [All]` on the replace row. -/
inductive FindButton | prev | next | matchCase | close | replaceOne | replaceAll
  | wholeWord | regex
deriving Repr, BEq, Inhabited

-- A3 begin: the query shared by the find bar and project search

/-- What to search for: the text, the case rule (`none`: smart case, a capital letter matches
case), whole word (Lean identifier edges), and whether the text is a regular expression. -/
structure SearchQuery where
  text : String := ""
  matchCase : Option Bool := none
  wholeWord : Bool := false
  regex : Bool := false
deriving Repr, BEq, Inhabited

instance : Coe String SearchQuery := ⟨fun t => { text := t }⟩

namespace SearchQuery

/-- The effective case rule: forced, else smart case (for a pattern, capitals outside escapes). -/
def caseOn (q : SearchQuery) : Bool :=
  q.matchCase.getD (if q.regex then Ideil.Core.Regex.hasUpperLiteral q.text else q.text.any Char.isUpper)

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

-- A3 end

structure FindState where
  query : String := ""
  replacement : String := ""
  /-- The replace row is shown (second Ctrl-F, GUI Ctrl-H). -/
  showReplace : Bool := false
  field : FindField := .find
  /-- Codepoint index into the active field. -/
  cursor : Nat := 0
  /-- F-A: the query is selected (the bar reopened on the last query or the selection): the
  first typed character replaces it, as in VS Code. Any field key clears it. -/
  selectAll : Bool := false
  /-- The bar takes the keys; `false` after a click in the text (the bar stays open). -/
  focused : Bool := true
  /-- Every match, in document order (capped at `Find.cap`). -/
  hits : Array (Pos × Pos) := #[]
  /-- More than `Find.cap` matches exist. -/
  capped : Bool := false
  current : Option Nat := none
  /-- Cursor and scroll when the bar opened: Esc goes back there unless Enter was pressed. -/
  origin : Pos := ⟨0, 0⟩
  originScroll : Nat × Nat := (0, 0)
  /-- Enter / F3 / a replace was used: Esc keeps the cursor where it is. -/
  navigated : Bool := false
  /-- What `hits` was computed for (path, buffer lines, query). -/
  forPath : System.FilePath := ""
  forLines : Array String := #[]
  forQuery : String := ""
  -- M1 begin
  /-- Round 4 M1: match case forced on / off (`[Aa]`, Alt-C in the bar); `none`: smart case. -/
  matchCase : Option Bool := none
  -- M1 end
  -- A3 begin
  /-- Whole word (`[ab]`, Alt-W in the bar, Alt-Cmd-W in the GUI). -/
  wholeWord : Bool := false
  /-- The query is a regular expression (`[.*]`, Alt-R, Alt-Cmd-R). -/
  regex : Bool := false
  /-- The query's error when it is an invalid regular expression (it then matches nothing). -/
  error : Option String := none
  -- A3 end
deriving Inhabited

namespace Find

/-- At most this many matches are kept; the count then reads `10000+`. -/
def cap : Nat := 10000

/-- The matches of `q` in `lines` (non-overlapping per line, codepoint columns), at most
`limit`. Returns the matches and whether the limit cut the search. A literal query is searched
directly (whole word: identifier edges, `Regex.wordEdgeL` / `wordEdgeR`); a regular expression
through `Ideil.Core.Regex` (an invalid one matches nothing, see `SearchQuery.error?`). `compiled`
is `q.compiled?`; a caller searching many files with one query passes it, compiled once. -/
def search (lines : Array String) (q : SearchQuery) (limit : Nat := cap)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) : Array (Pos × Pos) × Bool :=
  Id.run do
  if q.text.isEmpty then return (#[], false)
  if q.regex then
    let some (.ok r) := compiled | return (#[], false)
    let mut out : Array (Pos × Pos) := #[]
    for li in [0:lines.size] do
      for (a, b) in r.findAll lines[li]! do
        if out.size ≥ limit then return (out, true)
        out := out.push (⟨li, a⟩, ⟨li, b⟩)
    return (out, false)
  let cs := q.caseOn  -- M1: `[Aa]` forces it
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

def setText (f : FindState) (t : String) : FindState :=
  if f.field == .find then { f with query := t } else { f with replacement := t }

/-- `3/12`, `?/12` (no current), `No results`, with `10000+` past the cap. -/
def countText (f : FindState) : String :=
  if f.query.isEmpty then "" else
  if let some e := f.error then s!"Error: {e}" else  -- A3
  if f.hits.isEmpty then "No results" else
  let total := if f.capped then s!"{Find.cap}+" else toString f.hits.size
  match f.current with
  | some i => s!"{i + 1}/{total}"
  | none => s!"?/{total}"

/-- The current match. -/
def currentMatch? (f : FindState) : Option (Pos × Pos) := f.current.bind (f.hits[·]?)

/-- A3: the bar's query with its options. -/
def toQuery (f : FindState) : SearchQuery :=
  { text := f.query, matchCase := f.matchCase, wholeWord := f.wholeWord, regex := f.regex }

/-- M1: `forQuery` prefix naming the options (A3: whole word, regex too), so a toggle makes the
hits stale. -/
def caseTag (f : FindState) : String := f.toQuery.tag ++ "|"

/-- M1: the effective case rule. -/
def caseOn (f : FindState) : Bool := f.toQuery.caseOn

/-- Recompute `hits` for `lines` (keeps `current` on the match at/after `near`). -/
def recompute (f : FindState) (path : System.FilePath) (lines : Array String) (near : Pos) :
    FindState :=
  let q := f.toQuery
  let (ms, capped) := Find.search lines q
  { f with hits := ms, capped, current := Find.firstAtOrAfter ms near, error := q.error?,
           forPath := path, forLines := lines, forQuery := f.caseTag ++ f.query }

/-- A3: the replacement text of each of `ms` (`$1`, `$&` expanded when regex is on). -/
def replacementsFor (f : FindState) (lines : Array String) (ms : Array (Pos × Pos)) :
    Array String :=
  Find.replacements lines ms f.toQuery f.replacement

/-- Whether `hits` is stale for this document. -/
def stale (f : FindState) (path : System.FilePath) (lines : Array String) : Bool :=
  f.forQuery != f.caseTag ++ f.query || f.forPath != path || f.forLines != lines

/-- Text-field editing on the active field: `none` when `k` is not a field key. -/
def editKey (f : FindState) (k : Key) : Option FindState :=
  -- F-A: typing, a paste or a delete replaces a selected query; movement keys deselect
  let f := if !f.selectAll then f else
    match k with
    | .char _ | .paste _ | .backspace | .delete =>
      { f.setText "" with cursor := 0, selectAll := false }
    | _ => { f with selectAll := false }
  let cs := f.text.toList
  let cur := min f.cursor cs.length
  let put (cs' : List Char) (c : Nat) : FindState := { f.setText (String.ofList cs') with cursor := c }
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

-- F2 begin
/-- Round 6 F-2: the macOS text-field keys on the active field, as in every Mac text field (and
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
    { f.setText (String.ofList (cs.toList.take a ++ cs.toList.drop b)) with cursor := a, selectAll := false }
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
-- F2 end

/-- Label column width (` Replace: `). -/
def labelW : Nat := 10

/-- M1: the buttons of row `r` (0 find, 1 replace) with their labels. -/
def rowButtons (r : Nat) : Array (FindButton × String) :=
  if r == 0 then #[(.prev, "[↑]"), (.next, "[↓]"), (.matchCase, "[Aa]"), (.wholeWord, "[ab]"),
    (.regex, "[.*]"), (.close, "[×]")]
  else #[(.replaceOne, "[Replace]"), (.replaceAll, "[All]")]

/-- M1: width of row `r`'s buttons (one space between them). -/
def buttonsW (r : Nat) : Nat :=
  let bs := rowButtons r
  bs.foldl (fun n (_, l) => n + listWidth l.toList) 0 + (bs.size - min bs.size 1)

/-- M1: the buttons of a bar `w` cells wide, right-aligned one cell from the edge:
`(button, row offset, x offset, width)`; none when the bar is too narrow. -/
def buttonCells (f : FindState) (w : Nat) : Array (FindButton × Nat × Nat × Nat) := Id.run do
  let mut out := #[]
  for r in [0:f.rows] do
    let bw := buttonsW r
    if labelW + 8 + bw + 2 > w then continue
    let mut x := w - 1 - bw
    for (b, l) in rowButtons r do
      let bl := listWidth l.toList
      out := out.push (b, r, x, bl)
      x := x + bl + 1
  return out

/-- M1: the button under (`col`, `row`) of a bar drawn in `rc`. -/
def buttonAt (f : FindState) (rc : Rect) (col row : Nat) : Option FindButton :=
  if !rc.contains col row then none else
  (f.buttonCells rc.w).findSome? fun (b, r, x, bw) =>
    if row == rc.y + r && rc.x + x ≤ col && col < rc.x + x + bw then some b else none

/-- F1b (QA5-13): whether a bar `w` cells wide shows the match count (the reducer then leaves
it off the message line). -/
def barShowsCount (f : FindState) (w : Nat) : Bool :=
  let bw := if labelW + 8 + buttonsW 0 + 2 > w then 0 else buttonsW 0 + 1
  f.countText.length + 12 + bw ≤ w - min w labelW

/-- Draw the bar into `rc` (one or two rows); returns the cursor cell when focused.
`replaceKey` names the key that opens the replace row (F1b, QA5-13: the GUI's own key).
M1: the buttons sit at the right edge (`buttonCells`); the hint and the count go before them,
the hint shrinking first. -/
def draw (scr : Screen) (f : FindState) (rc : Rect) (th : Theme) (replaceKey : String := "Ctrl-F") :
    Screen × Option (Nat × Nat) :=
  Id.run do
  if rc.isEmpty then return (scr, none)
  let mut scr := scr
  let cells := f.buttonCells rc.w
  -- M1: with the buttons shown the hints only name what the buttons do not (the replace key)
  let hint1 := if !cells.isEmpty then (if f.showReplace then "" else s!"{replaceKey} replace")
    else if f.showReplace then "Enter next, Up prev, Esc closes"
    else s!"Enter next, Up prev, {replaceKey} replace, Esc closes"
  let hint2 := if !cells.isEmpty then "Alt-Enter all" else "Enter replace, Alt-Enter all"
  let count := f.countText
  let row (scr : Screen) (r : Nat) (label text right : String) (active : Bool) :
      Screen × Option (Nat × Nat) := Id.run do
    let y := rc.y + r
    let mut scr := scr.fill y rc.x rc.w { ch := ' ', style := th.tabBar }
    scr := scr.putStr y rc.x label th.panelHeader labelW
    let btns := cells.filter (·.2.1 == r)
    let bw := if btns.isEmpty then 0 else buttonsW r + 1
    -- the right part shrinks first: hint, then the count
    let room := rc.w - min rc.w (labelW + bw)
    let right := if right.length + 12 ≤ room then right else if count.length + 12 ≤ room then count else ""
    let rx := rc.x + rc.w - bw - right.length - (if right.isEmpty then 0 else 1)
    let fieldW := rx - (rc.x + labelW) - (if right.isEmpty then 0 else 1)
    let cs := text.toList
    let cur := if active then min f.cursor cs.length else 0
    let off := if cur + 1 > fieldW then cur + 1 - fieldW else 0
    let shown := String.ofList ((cs.drop off).take fieldW)
    scr := scr.fill y (rc.x + labelW) fieldW { ch := ' ', style := {} }
    -- F-A: a selected query is drawn as a selection
    let st : Style := if active && f.selectAll then th.selection else {}
    scr := scr.putStr y (rc.x + labelW) shown st fieldW
    if !right.isEmpty then scr := scr.putStr y rx right th.tabBar right.length
    -- M1: the buttons (`[Aa]` highlighted while the case rule is on)
    for (b, _, x, w) in btns do
      let label := ((rowButtons r).find? (·.1 == b)).map (·.2) |>.getD ""
      let on := (b == .matchCase && f.caseOn) || (b == .wholeWord && f.wholeWord) ||
        (b == .regex && f.regex)  -- A3
      let bst : Style := if on then { th.panelSel with bold := true }
        else { th.accent with bg := th.tabBar.bg, bold := true }
      scr := scr.putStr y (rc.x + x) label bst w
    let c := if active && f.focused then some (y, rc.x + labelW + listWidth ((cs.drop off).take (cur - off)))
      else none
    return (scr, c)
  let r1 := if count.isEmpty then hint1 else if hint1.isEmpty then count else s!"{count}  {hint1}"
  let (scr1, c1) := row scr 0 " Find:" f.query r1 (f.field == .find)
  scr := scr1
  let mut cursor := c1
  if f.showReplace && rc.h ≥ 2 then
    let (scr2, c2) := row scr 1 " Replace:" f.replacement hint2 (f.field == .replace)
    scr := scr2
    if c2.isSome then cursor := c2
  return (scr, cursor)

end FindState

end Ideil.UI
