import Ideil.Core.Buffer
import Ideil.Term.Screen
import Ideil.UI.Theme
import Ideil.UI.Layout
import Ideil.Term.Input

/-!
# Find / replace bar (WP2-P4)

The state and the pure pieces of the find bar: literal, single-line, smart-case search
(`Find.search`), the current-match bookkeeping, text-field editing and drawing. The bar sits on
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

/-- Round 4 M1: the bar's buttons: `[↑] [↓] [Aa] [×]` on the find row (previous, next, match
case, close), `[Replace] [All]` on the replace row. -/
inductive FindButton | prev | next | matchCase | close | replaceOne | replaceAll
deriving Repr, BEq, Inhabited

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
deriving Inhabited

namespace Find

/-- At most this many matches are kept; the count then reads `10000+`. -/
def cap : Nat := 10000

/-- Smart case: a query with an uppercase letter matches case-sensitively. -/
def caseSensitive (q : String) : Bool := q.any Char.isUpper

/-- Literal matches of `q` in `lines` (non-overlapping per line, codepoint columns), smart
case, at most `limit`. Returns the matches and whether the limit cut the search. -/
def search (lines : Array String) (q : String) (limit : Nat := cap) (cs? : Option Bool := none) :
    Array (Pos × Pos) × Bool :=
  Id.run do
  if q.isEmpty then return (#[], false)
  let cs := cs?.getD (caseSensitive q)  -- M1: `[Aa]` forces it
  let norm : Char → Char := if cs then id else Char.toLower
  let qa := (q.toList.map norm).toArray
  let qn := qa.size
  let q0 := qa[0]!
  let mut out : Array (Pos × Pos) := #[]
  for li in [0:lines.size] do
    let line := lines[li]!
    if !(line.any fun c => norm c == q0) then continue
    let la := (line.toList.map norm).toArray
    if la.size < qn then continue
    let mut i := 0
    while i + qn ≤ la.size do
      let mut ok := true
      for j in [0:qn] do
        if la[i + j]! != qa[j]! then ok := false; break
      if ok then
        if out.size ≥ limit then return (out, true)
        out := out.push (⟨li, i⟩, ⟨li, i + qn⟩)
        i := i + qn
      else i := i + 1
  return (out, false)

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

/-- Line `line` with every match of `ms` on it replaced by `r` (`ms` sorted, on that line). -/
def replaceInLine (line : String) (ms : Array (Pos × Pos)) (r : String) : String := Id.run do
  let cs := line.toList.toArray
  let mut out := ""
  let mut i := 0
  for (a, b) in ms do
    for k in [i:a.col] do out := out.push cs[k]!
    out := out ++ r
    i := b.col
  for k in [i:cs.size] do out := out.push cs[k]!
  return out

/-- Every match replaced by `r` (one pass over the affected lines). -/
def replaceAll (lines : Array String) (ms : Array (Pos × Pos)) (r : String) : Array String := Id.run do
  let mut lines := lines
  let mut i := 0
  while i < ms.size do
    let l := ms[i]!.1.line
    let same := (ms.extract i ms.size).takeWhile (·.1.line == l)
    lines := lines.set! l (replaceInLine (lines[l]!) same r)
    i := i + same.size
  return lines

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
  if f.hits.isEmpty then "No results" else
  let total := if f.capped then s!"{Find.cap}+" else toString f.hits.size
  match f.current with
  | some i => s!"{i + 1}/{total}"
  | none => s!"?/{total}"

/-- The current match. -/
def currentMatch? (f : FindState) : Option (Pos × Pos) := f.current.bind (f.hits[·]?)

/-- M1: `forQuery` prefix naming the case rule, so a `[Aa]` toggle makes the hits stale. -/
def caseTag (f : FindState) : String := match f.matchCase with | some true => "A" | some false => "a" | none => ""

/-- M1: the effective case rule. -/
def caseOn (f : FindState) : Bool := f.matchCase.getD (Find.caseSensitive f.query)

/-- Recompute `hits` for `lines` (keeps `current` on the match at/after `near`). -/
def recompute (f : FindState) (path : System.FilePath) (lines : Array String) (near : Pos) :
    FindState :=
  let (ms, capped) := Find.search lines f.query (cs? := f.matchCase)
  { f with hits := ms, capped, current := Find.firstAtOrAfter ms near,
           forPath := path, forLines := lines, forQuery := f.caseTag ++ f.query }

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

/-- Label column width (` Replace: `). -/
def labelW : Nat := 10

/-- M1: the buttons of row `r` (0 find, 1 replace) with their labels. -/
def rowButtons (r : Nat) : Array (FindButton × String) :=
  if r == 0 then #[(.prev, "[↑]"), (.next, "[↓]"), (.matchCase, "[Aa]"), (.close, "[×]")]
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
      let bst : Style := if b == .matchCase && f.caseOn then { th.panelSel with bold := true }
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
