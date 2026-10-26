import Ideil.Core.Buffer
import Ideil.UI.Theme
import Ideil.Term.Screen
import Ideil.Term.Input

/-!
# Infoview (WP2-P5)

The VS Code Lean infoview, as text: a title row, then the sections **Tactic state** (one
collapsible block per goal: header, hypotheses, `⊢ target`), **Expected type** (term goals),
**Messages** (the diagnostics covering the cursor line, full text) and **All messages** (the
whole file, collapsed by default).

`render` is pure: one row of exactly `width` cells per screen row (row 0 is the title).
`rowToggles` comes from the same builder (`lines`), so its row indexes always agree with
`render`'s. `View.drawInfoview` keeps the title on top and draws body rows from `scroll`.

The goal types are UI mirrors of `Ideil.Engine.Goal`/`Hyp` (this module must not import
`Lean.*`); `EngineBridge.uiGoalsOf` converts. `Diag` and `wrapLine` live here (not in
`State.lean`) because the infoview needs them and `State` imports the infoview.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- A diagnostic over the half-open range `[start, stop)` (0-based line, codepoint col). -/
structure Diag where
  start : Pos
  stop : Pos
  severity : Severity
  message : String
deriving Repr, BEq, Inhabited

/-- Split `cs` into pieces of at most `w` items, preferring to break at `isSpace` items.
Continuation pieces start with 4 `pad`s. The algorithm behind `wrapLine`, generic so the
infoview can wrap styled characters with exactly the same breaks. -/
partial def wrapItems {α : Type} (w : Nat) (pad : α) (isSpace : α → Bool) (cs : List α)
    (indent : Nat := 4) : Array (List α) :=
  let w := max w 8
  let indent := min indent (w / 2)
  let rec go (acc : Array (List α)) (cs : List α) (first : Bool) : Array (List α) :=
    let ind := if first then [] else List.replicate indent pad
    let room := w - ind.length
    if cs.length ≤ room then acc.push (ind ++ cs) else
    let head := cs.take room
    -- last space in the head, but not at its very start
    let cut := match (head.zipIdx.filter fun (c, i) => isSpace c && i > 0).getLast? with
      | some (_, i) => i
      | none => room
    let piece := ind ++ cs.take cut
    let rest := (cs.drop cut).dropWhile isSpace
    if rest.isEmpty then acc.push piece else go (acc.push piece) rest false
  go #[] cs true

/-- Split `line` into pieces of at most `w` codepoints, preferring to break at
spaces. Continuation pieces are indented by 4 spaces (as Lean indents long
hypotheses). -/
def wrapLine (w : Nat) (line : String) : Array String :=
  (wrapItems w ' ' (· == ' ') line.toList).map String.ofList

/-- A hypothesis bundle (`Ideil.Engine.Hyp` without `Lean.*`). -/
structure UIHyp where
  names : Array String
  type : String
  value? : Option String := none
  isInstance : Bool := false
  /-- Not in the previous tactic state (`+`). -/
  isInserted : Bool := false
  /-- Gone in the next tactic state (`-`). -/
  isRemoved : Bool := false
deriving Repr, BEq, Inhabited

/-- One goal (`Ideil.Engine.Goal`). `goalPrefix = ""` marks a plain pseudo-goal from the
external engine's `goalsAt` text: its lines are shown as they are. -/
structure UIGoal where
  userName? : Option String := none
  hyps : Array UIHyp := #[]
  type : String
  goalPrefix : String := "⊢ "
  isInserted : Bool := false
  isRemoved : Bool := false
deriving Repr, BEq, Inhabited

/-- Goals at a position (`Ideil.Engine.StructuredGoals`). `note?` replaces "No goals" when
there is nothing to show for another reason (nothing at the cursor, no engine). -/
structure UIGoals where
  goals : Array UIGoal := #[]
  isTermGoal : Bool := false
  note? : Option String := none
deriving Repr, BEq, Inhabited

/-- Plain-text projection (`EditorDoc.goalsText`): goals separated by a blank line. -/
def UIGoals.toLines (g : UIGoals) : Array String :=
  if g.goals.isEmpty then #[g.note?.getD "No goals"] else
  let one (x : UIGoal) : Array String :=
    let hs := x.hyps.foldl (fun acc h =>
      acc.push (" ".intercalate h.names.toList ++ " : " ++ h.type ++
        ((h.value?.map (" := " ++ ·)).getD ""))) #[]
    hs ++ ((x.goalPrefix ++ x.type).splitOn "\n").toArray
  let body := g.goals.foldl (init := #[]) fun acc x =>
    (if acc.isEmpty then acc else acc.push "") ++ one x
  if g.isTermGoal then #["expected type:"] ++ body else body

namespace Infoview

inductive Section | tacticState | expectedType | messages | allMessages
deriving BEq, Repr, Inhabited

inductive Toggle where
  | section (s : Section)
  /-- Collapses a goal's hypotheses. -/
  | goal (i : Nat)
deriving BEq, Repr, Inhabited

structure InfoviewState where
  goals : UIGoals := {}
  /-- The position the goals are for (cursor, or pinned). -/
  pos : Pos := ⟨0, 0⟩
  pinned : Option Pos := none
  /-- Diagnostics whose range covers the cursor (or pinned) line. -/
  messagesAt : Array Diag := #[]
  /-- The whole file. -/
  allMessages : Array Diag := #[]
  collapsed : Array Toggle := #[.section .allMessages]
  /-- First body row shown (the title row stays on top). -/
  scroll : Nat := 0
  /-- Selected row (`render` indexing, ≥ 1 once focused), for Enter. -/
  sel : Nat := 0
  focused : Bool := false
  /-- The engine went busy since the goals arrived. -/
  stale : Bool := false
  /-- Auto-show fired (or the user toggled the pane) for this document. -/
  autoShown : Bool := false
deriving Inhabited

/-! ## Styles (local, so `Theme` needs no new fields) -/

/-- `⊢ target` rows: bold cyan. -/
def targetStyle : Style := { fg := Color.cyan, bold := true }
def insertedStyle : Style := { fg := Color.green, bold := true }
def removedStyle : Style := { fg := .bright 1, bold := true }

/-- Severity colour for the `error:` heads of messages (never plain red: the pty tests read
a red fg as an editor diagnostic). -/
def severityStyle (th : Theme) (s : Severity) : Style := { fg := th.messageFg s, bold := true }

def severityWord : Severity → String
  | .error => "error" | .warning => "warning" | .info => "info"

/-! ## The row builder -/

/-- One logical line before wrapping: styled segments, the fill style for the rest of the
row, the toggle on its first row, and (U11) the diagnostic start a click or Enter on any of
its rows jumps to (the rows of `Messages` and `All messages`). -/
structure Line where
  segs : Array (String × Style)
  fill : Style := {}
  toggle : Option Toggle := none
  target : Option Pos := none
  /-- F-1 (QA6-116): the indent of continuation rows (a goal's target wraps under its text,
  right of `⊢ `). -/
  indent : Nat := 4
deriving Inhabited

private def ln (segs : Array (String × Style)) (fill : Style := {}) (toggle : Option Toggle := none) :
    Line := { segs, fill, toggle }

def isCollapsed (st : InfoviewState) (t : Toggle) : Bool := st.collapsed.contains t

private def arrow (st : InfoviewState) (t : Toggle) : String :=
  if isCollapsed st t then "▸ " else "▾ "

private def plural (n : Nat) (one : String) : String :=
  s!"{n} {one}{if n == 1 then "" else "s"}"

/-- The title row: ` Infoview  Ln L, Col C  [pinned]  (updating…)`. -/
def titleLine (st : InfoviewState) (th : Theme) : Line :=
  let base := s!" Infoview  Ln {st.pos.line + 1}, Col {st.pos.col + 1}"
  let pin := if st.pinned.isSome then #[("  [pinned]", th.header)] else #[]
  let stale := if st.stale then #[("  (updating…)", th.dim)] else #[]
  ln (#[(base, th.header)] ++ pin ++ stale)

/-- A goal's lines at indent 3 (header), hyps and target at indent 5. -/
def goalLines (st : InfoviewState) (th : Theme) (i : Nat) (g : UIGoal) (single : Bool) : Array Line :=
  Id.run do
  let t := Toggle.goal i
  let name := match g.userName? with | some n => s!"case {n}" | none => s!"goal {i + 1}"
  let mut out := #[]
  -- a lone unnamed plain goal needs no header (external engine text)
  if !(single && g.userName?.isNone && g.goalPrefix.isEmpty) then
    out := out.push (ln #[("   " ++ arrow st t, {}), (name, th.header)] {} (some t))
  let mark (ins rem : Bool) : String × Style :=
    if ins then ("   + ", insertedStyle) else if rem then ("   - ", removedStyle) else ("     ", {})
  if !isCollapsed st t then
    for h in g.hyps do
      let st' := if h.isInstance then th.dim else {}
      let names := " ".intercalate h.names.toList
      let rows := (h.type.splitOn "\n").toArray
      let val := (h.value?.map fun v => " := " ++ v).getD ""
      let rows := if rows.size == 1 then #[rows[0]! ++ val] else rows.modify (rows.size - 1) (· ++ val)
      out := out.push (ln #[mark h.isInserted h.isRemoved, (names ++ " : " ++ rows[0]!, st')])
      for r in rows.extract 1 rows.size do
        out := out.push (ln #[("     ", {}), (String.ofList (List.replicate (names.length + 3) ' ') ++ r, st')])
  let tl := (g.type.splitOn "\n").toArray
  if g.goalPrefix.isEmpty then
    for r in tl do
      let sty := if r.startsWith "⊢" then targetStyle else {}
      out := out.push { ln #[("     ", {}), (r, sty)] with indent := if r.startsWith "⊢ " then 7 else 4 }
  else
    let pad := String.ofList (List.replicate g.goalPrefix.length ' ')
    for j in [0:tl.size] do
      let m := if j == 0 then mark g.isInserted g.isRemoved else ("     ", {})
      out := out.push { ln #[m, ((if j == 0 then g.goalPrefix else pad) ++ tl[j]!, targetStyle)] with
                        indent := 5 + g.goalPrefix.length }
  return out

/-- A message: `   error: first line` (head coloured), the further lines at indent 5. Every
line jumps to the diagnostic's start (U11). -/
def messageLines (th : Theme) (d : Diag) : Array Line :=
  let ls := (d.message.splitOn "\n").toArray
  (#[ln #[("   " ++ severityWord d.severity ++ ":", severityStyle th d.severity),
         (" " ++ ls.getD 0 "", {})]] ++
    (ls.extract 1 ls.size).map fun l => ln #[("     " ++ l, {})]).map
    fun l => { l with target := some d.start }

/-- Every logical line, title first. -/
def lines (st : InfoviewState) (th : Theme) : Array Line := Id.run do
  let mut out := #[titleLine st th]
  let gs := st.goals.goals
  let sec := if st.goals.isTermGoal then Section.expectedType else .tacticState
  let t := Toggle.section sec
  let head := match sec with
    | .expectedType => "Expected type"
    | _ => if gs.isEmpty then "Tactic state" else s!"Tactic state ({plural gs.size "goal"})"
  out := out.push (ln #[(" " ++ arrow st t, {}), (head, th.header)] {} (some t))
  if !isCollapsed st t then
    if gs.isEmpty then
      out := out.push (ln #[("   " ++ st.goals.note?.getD "No goals", th.dim)])
    else
      for i in [0:gs.size] do
        out := out ++ goalLines st th i gs[i]! (gs.size == 1)
  if !st.messagesAt.isEmpty then
    let t := Toggle.section .messages
    out := out.push (ln #[(" " ++ arrow st t, {}), (s!"Messages ({st.messagesAt.size})", th.header)] {} (some t))
    if !isCollapsed st t then
      for d in st.messagesAt do out := out ++ messageLines th d
  if !st.allMessages.isEmpty then
    let t := Toggle.section .allMessages
    out := out.push (ln #[(" " ++ arrow st t, {}), (s!"All messages ({st.allMessages.size})", th.header)] {} (some t))
    if !isCollapsed st t then
      for d in st.allMessages do
        let first := (d.message.splitOn "\n").headD ""
        out := out.push { ln #[(s!"   L{d.start.line + 1}:C{d.start.col + 1} ", {}),
          (severityWord d.severity ++ ":", severityStyle th d.severity), (" " ++ first, {})] with
          target := some d.start }
  return out

/-- Exactly `width` cells from styled characters: wide glyphs take a continuation cell (or a
blank when they would not fit), zero-width ones are dropped, the rest is filled. -/
def cellsOf (cs : List (Char × Style)) (fill : Style) (width : Nat) : Array Cell := Id.run do
  let mut row : Array Cell := #[]
  for (c, sty) in cs do
    let w := charWidth c
    if w == 0 then continue
    if row.size + w > width then
      if row.size < width then row := row.push { style := sty }
      break
    row := row.push { ch := c, style := sty }
    if w == 2 then row := row.push { style := sty, cont := true }
  while row.size < width do row := row.push { style := fill }
  return row

/-- Screen rows of one logical line, wrapped with `wrapLine`'s algorithm. -/
def wrapLineCells (l : Line) (width : Nat) : Array (Array Cell) :=
  let cs := l.segs.foldl (fun acc (s, sty) => acc ++ s.toList.map (·, sty)) ([] : List (Char × Style))
  (wrapItems width (' ', l.fill) (·.1 == ' ') cs l.indent).map (cellsOf · l.fill width)

/-- The outputs of the builder: rows, the toggle of each row (first row of its line) and the
jump target of each row (every row of its line, U11). -/
def build (st : InfoviewState) (th : Theme) (width : Nat) :
    Array (Array Cell) × Array (Option Toggle) × Array (Option Pos) :=
  (lines st th).foldl (init := (#[], #[], #[])) fun (rs, ts, ps) l =>
    let rows := wrapLineCells l width
    (rs ++ rows, ts ++ (Array.range rows.size).map (fun j => if j == 0 then l.toggle else none),
      ps ++ Array.replicate rows.size l.target)

/-- Pure. One `Array Cell` per row, each exactly `width` cells (wrapped with `wrapLine`,
continuation indent 4). Row 0 is the title. Callers clip with `scroll`. The selected row is
drawn reversed while the pane has the focus. -/
def render (st : InfoviewState) (theme : Theme) (width : Nat) : Array (Array Cell) :=
  let rows := (build st theme width).1
  if st.focused && st.sel > 0 && st.sel < rows.size then
    rows.modify st.sel fun r => r.map fun c => { c with style := { c.style with reverse := true } }
  else rows

/-- Which rows are toggles (same row indexing as `render`), for Enter/click. -/
def rowToggles (st : InfoviewState) (width : Nat) : Array (Option Toggle) :=
  (build st {} width).2.1

/-- U11: the diagnostic start each row jumps to (rows of `Messages` / `All messages`), same
row indexing as `render`. -/
def rowTargets (st : InfoviewState) (width : Nat) : Array (Option Pos) :=
  (build st {} width).2.2

/-- Rows as plain strings (tests, the golden render). -/
def rowStrings (rows : Array (Array Cell)) : Array String :=
  rows.map fun r => (String.ofList (r.toList.filterMap fun c => if c.cont then none else some c.ch)).trimAsciiEnd.toString

/-- Largest useful `scroll` for a body of `height` rows. -/
def maxScroll (st : InfoviewState) (width height : Nat) : Nat :=
  let body := (rowToggles st width).size - 1
  body - min body height

def toggle (st : InfoviewState) (t : Toggle) : InfoviewState :=
  { st with collapsed := if st.collapsed.contains t then st.collapsed.filter (· != t)
                         else st.collapsed.push t }

/-- Clamp `sel` to the body rows and scroll so it is visible. -/
def clampSel (st : InfoviewState) (width height : Nat) : InfoviewState :=
  let n := (rowToggles st width).size
  let sel := max 1 (min st.sel (n - 1))
  let h := max height 1
  let scroll := min st.scroll (maxScroll st width height)
  let scroll := if sel < scroll + 1 then sel - 1 else if sel ≥ scroll + 1 + h then sel - h else scroll
  { st with sel, scroll }

/-- Keys while the pane has the focus: Up/Down/PgUp/PgDn/Home/End move the selected row (the
view scrolls with it), Enter toggles the section or goal on it, Left collapses it and Right
expands it (U11; no-op when it already is, or on rows without a toggle). `height` is the body
height. Enter on a message row is `RunInfoview.key`'s (it moves the editor cursor). -/
def update (st : InfoviewState) (k : Key) (width height : Nat) : InfoviewState :=
  let n := (rowToggles st width).size
  let pg := max 1 (height - 1)
  let st := { st with sel := max 1 st.sel }
  let st := match k with
    | .up => { st with sel := st.sel - 1 }
    | .down => { st with sel := st.sel + 1 }
    | .pageUp => { st with sel := st.sel - pg }
    | .pageDown => { st with sel := st.sel + pg }
    | .home | .ctrlHome => { st with sel := 1 }
    | .endKey | .ctrlEnd => { st with sel := n }
    | .enter =>
      match (rowToggles st width).getD st.sel none with
      | some t => toggle st t
      | none => st
    | .left | .right =>
      match (rowToggles st width).getD st.sel none with
      | some t => if isCollapsed st t == (k == .right) then toggle st t else st
      | none => st
    | _ => st
  clampSel st width height

/-- U11: the body row index (`render` indexing) shown at body screen row `r` (0 = the row
under the title), as `View.drawInfoview` draws it. -/
def rowAt (st : InfoviewState) (width height r : Nat) : Nat :=
  1 + min st.scroll (maxScroll st width height) + r

/-- U11: `sel` and `scroll` back inside the rows after some disappeared (goals refresh, a
collapse), without scrolling to `sel` (a wheel position survives). -/
def clampRows (st : InfoviewState) (width height : Nat) : InfoviewState :=
  let n := (rowToggles st width).size
  { st with sel := min st.sel (n - 1), scroll := min st.scroll (maxScroll st width height) }

/-- U11: a left press on row `i` (`render` indexing; 0 is the title, which only focuses):
select it and toggle its section or goal, as Enter does. The jump target of a message row is
returned for the caller (`RunInfoview.press`), which moves the editor cursor. -/
def press (st : InfoviewState) (i width height : Nat) : InfoviewState × Option Pos :=
  let n := (rowToggles st width).size
  if i == 0 || i ≥ n then (st, none) else
  let target := (rowTargets st width).getD i none
  let st := { st with sel := i }
  let st := match (rowToggles st width).getD i none with
    | some t => toggle st t
    | none => st
  (clampRows st width height, target)


/-- Scroll by `f cur max` (mouse wheel), keeping `sel` alone. -/
def scrollBy (st : InfoviewState) (width height : Nat) (f : Nat → Nat → Nat) : InfoviewState :=
  { st with scroll := f st.scroll (maxScroll st width height) }

/-- Diagnostics covering line `l`. -/
def messagesOn (diags : Array Diag) (l : Nat) : Array Diag :=
  diags.filter fun d =>
    let last := if d.stop.col == 0 && d.stop.line > d.start.line then d.stop.line - 1 else d.stop.line
    d.start.line ≤ l && l ≤ last

/-- The message sections for `diags` at line `l` (cursor or pinned). -/
def withDiags (st : InfoviewState) (diags : Array Diag) (l : Nat) : InfoviewState :=
  let sorted := diags.qsort fun a b => decide (a.start < b.start)
  { st with messagesAt := messagesOn sorted l, allMessages := sorted }

/-- New goals for `pos`. A goal collapsed before keeps its toggle only when the goal count is
the same; the selection and scroll survive (clamped on the next key). -/
def apply (st : InfoviewState) (g : UIGoals) (pos : Pos) (diags : Array Diag) : InfoviewState :=
  let collapsed := if g.goals.size == st.goals.goals.size then st.collapsed
    else st.collapsed.filter fun | .goal _ => false | _ => true
  let st := { st with goals := g, pos, stale := false, collapsed }
  withDiags st diags pos.line

/-- Ctrl-K Ctrl-P: pin at `cur`, or unpin. -/
def togglePin (st : InfoviewState) (cur : Pos) : InfoviewState :=
  match st.pinned with
  | some _ => { st with pinned := none }
  | none => { st with pinned := some cur }

/-! Dot-notation aliases (`st.render`, `s.infoState.update ...`). -/
namespace InfoviewState
export Infoview (render rowToggles rowTargets update toggle apply withDiags maxScroll scrollBy
  togglePin clampSel clampRows isCollapsed rowAt press)
end InfoviewState

end Infoview

end Ideil.UI
