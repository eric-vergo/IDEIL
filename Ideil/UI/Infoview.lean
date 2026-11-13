/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.UI.Theme
import Ideil.Term.Screen
import Ideil.Term.Input
import Ideil.Core.Text
import Ideil.UI.RowScroll

/-!
# Infoview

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

## References

* `docs/plan3/engine.md` §3.2, `docs/decisions/WP3-E2b-goal-hover.md`: the tagged goal text and
  the goal hover.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- A diagnostic over the half-open range `[start, stop)` (0-based line, codepoint col). -/
structure Diag where
  /-- Where it starts. -/
  start : Pos
  /-- Where it ends (exclusive). -/
  stop : Pos
  /-- Error, warning or information. -/
  severity : Severity
  /-- The message, possibly several lines. -/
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

/-! ### Tagged goal text -/

/-- A span of printed goal text (`Ideil.Engine.Span`): `[start, stop)` codepoints on one line
of the part's text; `kind` is `const`, `local`, `keyword`, `sort`, `literal`, `mvar` or `other`,
`name?` the constant of a `const` span. -/
structure UISpan where
  /-- The first codepoint. -/
  start : Nat
  /-- The codepoint after the last. -/
  stop : Nat
  /-- What the span is (`const`, `local`, …). -/
  kind : String
  /-- The constant's full name, for a `const` span. -/
  name? : Option String := none
deriving Repr, BEq, Inhabited

/-- Which part of a goal (`Ideil.Engine.GoalPart`): the target, hypothesis bundle `i`'s type,
or its `let` value. -/
inductive UIGoalPart where
  /-- The goal's target. -/
  | target
  /-- The type of hypothesis bundle `i`. -/
  | hyp (i : Nat)
  /-- The `let` value of hypothesis bundle `i`. -/
  | value (i : Nat)
deriving Repr, BEq, Inhabited

/-- A hoverable span as the infoview shows it: goal, part, and the span's start `(line, col)`
in the part's printed text (what `NavKind.goalHover` sends). -/
structure SpanRef where
  /-- The goal's index. -/
  goal : Nat
  /-- The part of the goal. -/
  part : UIGoalPart
  /-- The span's line in the part's printed text (0-based). -/
  line : Nat
  /-- The span's start column there (codepoints). -/
  col : Nat
  /-- The span's kind (`UISpan.kind`). -/
  kind : String
  /-- The constant's full name, for a `const` span. -/
  name? : Option String := none
deriving Repr, BEq, Inhabited

/-- Kinds a hover can say something about (`other` and `keyword` answer `none`). -/
def UISpan.hoverable (sp : UISpan) : Bool := sp.kind != "other" && sp.kind != "keyword"

/-- A hypothesis bundle (`Ideil.Engine.Hyp` without `Lean.*`). -/
structure UIHyp where
  /-- The names the bundle shares its type with (`a b : Nat`). -/
  names : Array String
  /-- The printed type. -/
  type : String
  /-- The printed `let` value, if it is one. -/
  value? : Option String := none
  /-- The type is a class (an instance hypothesis). -/
  isInstance : Bool := false
  /-- Not in the previous tactic state (`+`). -/
  isInserted : Bool := false
  /-- Gone in the next tactic state (`-`). -/
  isRemoved : Bool := false
  /-- Spans per line of `type` (`#[]`: none, e.g. the external engine). -/
  typeSpans : Array (Array UISpan) := #[]
  /-- Spans per line of `value?`. -/
  valueSpans : Array (Array UISpan) := #[]
deriving Repr, BEq, Inhabited

/-- One goal (`Ideil.Engine.Goal`). `goalPrefix = ""` marks a plain pseudo-goal from the
external engine's `goalsAt` text: its lines are shown as they are. -/
structure UIGoal where
  /-- The goal's case name, if it has one. -/
  userName? : Option String := none
  /-- The hypotheses, in order. -/
  hyps : Array UIHyp := #[]
  /-- The printed target. -/
  type : String
  /-- What precedes the target (`⊢ `; `""` for a plain pseudo-goal). -/
  goalPrefix : String := "⊢ "
  /-- Not in the previous tactic state (`+`). -/
  isInserted : Bool := false
  /-- Gone in the next tactic state (`-`). -/
  isRemoved : Bool := false
  /-- Spans per line of `type`. -/
  typeSpans : Array (Array UISpan) := #[]
deriving Repr, BEq, Inhabited

/-- Goals at a position (`Ideil.Engine.StructuredGoals`). `note?` replaces "No goals" when
there is nothing to show for another reason (nothing at the cursor, no engine). -/
structure UIGoals where
  /-- The goals. -/
  goals : Array UIGoal := #[]
  /-- The expected type of a term, not a tactic state. -/
  isTermGoal : Bool := false
  /-- Shown instead of "No goals" (nothing at the cursor, no engine). -/
  note? : Option String := none
  /-- No goals and the enclosing declaration is done (`Goals accomplished ✓`). -/
  accomplished : Bool := false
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

/-- A collapsible section of the infoview. -/
inductive Section
  /-- The tactic state (the goals). -/
  | tacticState
  /-- The expected type of a term. -/
  | expectedType
  /-- The messages of the cursor (or pinned) line. -/
  | messages
  /-- Every message of the file (collapsed by default). -/
  | allMessages
deriving BEq, Repr, Inhabited

/-- Something a click or Enter on a row toggles (or presses). -/
inductive Toggle where
  /-- Collapse or expand a section. -/
  | section (s : Section)
  /-- Collapses a goal's hypotheses. -/
  | goal (i : Nat)
  /-- The title's `⌖` (pin) button (`prefs.chrome.infoButtons`, `titleButtonAt`). -/
  | pin
  /-- The title's `‖` (pause) button. -/
  | pause
  /-- The bottom `[ Restart File ]` row. -/
  | restart
  /-- A Markdown preview heading (block index `i`; `Ideil.UI.Markdown.render`). -/
  | mdHeading (i : Nat)
deriving BEq, Repr, Inhabited

/-- One document's infoview: its goals and messages, what is pinned, collapsed, scrolled and
selected. Kept per tab (`EditorDoc.info`); `State.infoState` adds the per-frame fields. -/
structure InfoviewState where
  /-- The goals last received. -/
  goals : UIGoals := {}
  /-- The position the goals are for (cursor, or pinned). -/
  pos : Pos := ⟨0, 0⟩
  /-- The pinned position (`⌖`): the infoview shows it instead of the cursor's. -/
  pinned : Option Pos := none
  /-- Diagnostics whose range covers the cursor (or pinned) line. -/
  messagesAt : Array Diag := #[]
  /-- The whole file. -/
  allMessages : Array Diag := #[]
  /-- The collapsed sections and goals. -/
  collapsed : Array Toggle := #[.section .allMessages]
  /-- First body row shown (the title row stays on top). -/
  scroll : Nat := 0
  /-- (GUI) The hundredths of a point of the first body row shown that the wheel scrolled out
  above the body (below the cell height), for the first row `subAt`: any other change of `scroll`
  shows whole rows again (`subShown`). -/
  scrollSub : Nat := 0
  /-- The first body row `scrollSub` belongs to. -/
  subAt : Nat := 0
  /-- Selected row (`render` indexing, ≥ 1 once focused), for Enter. -/
  sel : Nat := 0
  /-- The pane has the keyboard focus (set per frame by `State.infoState`). -/
  focused : Bool := false
  /-- The engine went busy since the goals arrived. -/
  stale : Bool := false
  /-- Auto-show fired (or the user toggled the pane) for this document. -/
  autoShown : Bool := false
  /-- The span cursor on the selected row (index into its hoverable spans, `rowSpans`). -/
  spanSel : Option Nat := none
  /-- The chrome's buttons are shown (`State.infoState` copies
  `prefs.chrome.infoButtons`), the file name for the title. -/
  buttons : Bool := false
  /-- The `[ Restart File ]` row (not on a read-only tab: no engine there). -/
  restart : Bool := true
  /-- The file name for the title. -/
  file : String := ""
  /-- `‖`: no goal requests while paused (the shown goals stay). -/
  paused : Bool := false
  /-- Drawn by the pixel GUI (`PxInfoBody`): hypothesis names, the turnstile and case
  labels in the theme's infoview slots (the Lean 4 extension's `lean4.infoView.*` colours), the
  goal text in `infoview.goal`; the terminal keeps its styles (`false`). -/
  gui : Bool := false
deriving Inhabited

/-! ## Styles (local, so `Theme` needs no fields of its own for them) -/

/-- `⊢ target` rows: bold cyan. -/
def targetStyle : Style := { fg := Color.cyan, bold := true }
/-- Inserted hypotheses and goals (`+`): bold green. -/
def insertedStyle : Style := { fg := Color.green, bold := true }
/-- Removed hypotheses and goals (`-`): bold bright red. -/
def removedStyle : Style := { fg := .bright 1, bold := true }

/-- Severity colour for the `error:` heads of messages (never plain red: the pty tests read
a red fg as an editor diagnostic). -/
def severityStyle (th : Theme) (s : Severity) : Style := { fg := th.messageFg s, bold := true }

/-- The Lean 4 extension's infoview colours from the
theme's slots: `.goal-hyp` names, `.goal-vdash` (bold, `<strong>`), `.goal-case`, the goal text in
the editor's foreground. -/
def slotFg (th : Theme) (sl : ThemeSlot) (d : Style) : Style :=
  match (th.get sl).fg with | .default => d | c => { fg := c }
/-- Hypothesis names (`.goal-hyp`). -/
def hypStyle (th : Theme) : Style := slotFg th .infoHyp {}
/-- The turnstile (`.goal-vdash`, bold). -/
def turnstileStyle (th : Theme) : Style :=
  { slotFg th .infoTurnstile targetStyle with bold := true }
/-- Case labels (`.goal-case`, bold). -/
def caseStyle (th : Theme) : Style := { slotFg th .infoCase th.header with bold := true }
/-- The goal text. -/
def goalStyle (th : Theme) : Style := slotFg th .infoGoal {}

/-! ## The row builder -/

/-- A line's part in the infoview (the pixel GUI draws section heads in the UI font with a
twistie, goal heads with a twistie, message heads with their severity icon, the restart row as a
button). -/
inductive LineRole
  /-- An ordinary row. -/
  | plain
  /-- A section head. -/
  | section
  /-- A goal's head (its case name). -/
  | goalHead
  /-- A message's head, with its severity. -/
  | message (sev : Severity)
  /-- The restart button row. -/
  | restart
deriving BEq, Repr, Inhabited

/-- One logical line before wrapping: styled segments, the fill style for the rest of the
row, the toggle on its first row, and the diagnostic start a click or Enter on any of
its rows jumps to (the rows of `Messages` and `All messages`). -/
structure Line where
  /-- The styled text. -/
  segs : Array (String × Style)
  /-- The style of the row's cells after the text. -/
  fill : Style := {}
  /-- What a click or Enter on its first row toggles. -/
  toggle : Option Toggle := none
  /-- Where a click or Enter on any of its rows jumps (a message's start). -/
  target : Option Pos := none
  /-- The indent of continuation rows (a goal's target wraps under its text,
  right of `⊢ `). -/
  indent : Nat := 4
  /-- Hoverable spans as `[start, stop)` codepoint offsets into the concatenated `segs`. -/
  spans : Array (Nat × Nat × SpanRef) := #[]
  /-- What the line is, for the pixel GUI's drawing of it (`PxInfoBody`). -/
  role : LineRole := .plain
deriving Inhabited

private def ln (segs : Array (String × Style)) (fill : Style := {})
    (toggle : Option Toggle := none) : Line := { segs, fill, toggle }

/-- Whether `t` is collapsed. -/
def isCollapsed (st : InfoviewState) (t : Toggle) : Bool := st.collapsed.contains t

private def arrow (st : InfoviewState) (t : Toggle) : String :=
  if isCollapsed st t then "▸ " else "▾ "

open Ideil.Core.Text (plural)

/-- ` File.lean:69:83` (1-based line and column). -/
def titleBase (st : InfoviewState) : String :=
  let f := if st.file.isEmpty then "Infoview" else st.file
  s!" {f}:{st.pos.line + 1}:{st.pos.col + 1}"

/-- The title row: ` Infoview  Ln L, Col C  [pinned]  (updating…)`. -/
def titleLine (st : InfoviewState) (th : Theme) : Line :=
  if st.buttons then
    -- ` File.lean:69:83  ⌖ ‖`, a button in `accent` while it is on
    let on (b : Bool) : Style := if b then { th.accent with bold := true } else th.header
    let stale := if st.stale then #[("  (updating…)", th.dim)] else #[]
    ln (#[(titleBase st, th.header), ("  ", th.header), ("⌖", on st.pinned.isSome),
      (" ", th.header),
      ("‖", on st.paused)] ++ stale)
  else
  let base := s!" Infoview  Ln {st.pos.line + 1}, Col {st.pos.col + 1}"
  let pin := if st.pinned.isSome then #[("  [pinned]", th.header)] else #[]
  let stale := if st.stale then #[("  (updating…)", th.dim)] else #[]
  ln (#[(base, th.header)] ++ pin ++ stale)

/-- The button under cell column `c` of the title row (`⌖` pin, `‖` pause; each takes
its cell and the one after it). -/
def titleButtonAt (st : InfoviewState) (c : Nat) : Option Toggle :=
  if !st.buttons then none else
  let x := Ideil.Term.listWidth (titleBase st).toList + 2
  if c + 1 ≥ x && c ≤ x then some .pin
  else if c == x + 2 || c == x + 3 then some .pause
  else none

/-- The style of a span of kind `kind` on a row whose default style is `base`: `const` the
semantic function colour, `local` the semantic variable colour, `keyword`/`sort` the keyword
token, `literal` the number token, `mvar` `infoStale`, `other` the row's own style. Bold stays
when the row is bold (targets). -/
def spanStyle (th : Theme) (base : Style) (kind : String) : Style :=
  let tok (k : Ideil.Lang.Lex.Kind) : Style :=
    let t := th.token k
    { base with fg := t.fg, bold := base.bold || t.bold, italic := t.italic }
  match kind with
  | "const" => tok .function
  | "local" => tok .variable
  | "keyword" | "sort" => tok .keyword
  | "literal" => tok .number
  | "mvar" => { base with fg := th.infoStale.fg }
  | _ => base

/-- `text` (lines separated by `\n`, `spans` per line) as styled segments, and its
hoverable spans as codepoint offsets into `text` shifted by `off`. Without spans: one segment. -/
def spanSegs (th : Theme) (base : Style) (text : String) (spans : Array (Array UISpan))
    (goal : Nat) (part : UIGoalPart) (off : Nat) :
    Array (String × Style) × Array (Nat × Nat × SpanRef) := Id.run do
  if spans.isEmpty then return (#[(text, base)], #[])
  let lines := (text.splitOn "\n").toArray
  let mut segs : Array (String × Style) := #[]
  let mut refs : Array (Nat × Nat × SpanRef) := #[]
  let mut lineStart := off
  for li in [0:lines.size] do
    let line := lines[li]!
    let cs := line.toList
    let mut col := 0
    for sp in spans.getD li #[] do
      if sp.start < col || sp.stop > cs.length || sp.start ≥ sp.stop then continue
      if sp.start > col then
        segs :=
          segs.push (String.ofList ((cs.drop col).take (sp.start - col)), base)
      segs :=
        segs.push (String.ofList ((cs.drop sp.start).take (sp.stop - sp.start)),
        spanStyle th base sp.kind)
      if sp.hoverable then
        refs := refs.push (lineStart + sp.start, lineStart + sp.stop,
          { goal, part, line := li, col := sp.start, kind := sp.kind, name? := sp.name? })
      col := sp.stop
    if col < cs.length then segs := segs.push (String.ofList (cs.drop col), base)
    if li + 1 < lines.size then segs := segs.push ("\n", base)
    lineStart := lineStart + cs.length + 1
  return (segs.filter (!·.1.isEmpty), refs)

/-- Total codepoints of segments. -/
def segsLen (segs : Array (String × Style)) : Nat := segs.foldl (· + ·.1.length) 0

/-- Line `j` of `text` with its spans, as segments and refs offset by `off`. -/
def lineSegs (th : Theme) (base : Style) (text : String) (spans : Array (Array UISpan))
    (j : Nat) (goal : Nat) (part : UIGoalPart) (off : Nat) :
    Array (String × Style) × Array (Nat × Nat × SpanRef) :=
  let line := ((text.splitOn "\n").toArray).getD j ""
  let (segs, refs) :=
    spanSegs th base line (if spans.isEmpty then #[] else #[spans.getD j #[]]) goal part off
  (segs, refs.map fun (a, b, r) => (a, b, { r with line := j }))

/-- A goal's lines at indent 3 (header), hyps and target at indent 5. Hypothesis types,
`let` values and targets are coloured by their spans and carry hoverable `spans`; the text is
exactly what it was without spans. -/
def goalLines (st : InfoviewState) (th : Theme) (i : Nat) (g : UIGoal) (single : Bool) : Array
    Line :=
  Id.run do
  let t := Toggle.goal i
  let name := match g.userName? with | some n => s!"case {n}" | none => s!"goal {i + 1}"
  let mut out := #[]
  -- a lone unnamed plain goal needs no header (external engine text)
  if !(single && g.userName?.isNone && g.goalPrefix.isEmpty) then
    out :=
      out.push { ln #[("   " ++ arrow st t, {}),
      (name, if st.gui then caseStyle th else th.header)] {} (some t) with role := .goalHead }
  let mark (ins rem : Bool) : String × Style :=
    if ins then ("   + ", insertedStyle) else if rem then ("   - ", removedStyle) else ("     ", {})
  if !isCollapsed st t then
    for hi in [0:g.hyps.size] do
      let h := g.hyps[hi]!
      let st' := if h.isInstance then th.dim else {}
      -- the names in `infoview.hyp` (the infoview's `.goal-hyp`) in the pixel GUI
      let nameSt := if st.gui && !h.isInstance then hypStyle th else st'
      let names := " ".intercalate h.names.toList
      let tl := (h.type.splitOn "\n").toArray
      for j in [0:tl.size] do
        let lead : Array (String × Style) :=
          if j == 0 then #[mark h.isInserted h.isRemoved, (names, nameSt), (" : ", st')]
          else #[("     ", {}), (String.ofList (List.replicate (names.length + 3) ' '), st')]
        let (ts, trefs) := lineSegs th st' h.type h.typeSpans j i (.hyp hi) (segsLen lead)
        let mut segs := lead ++ ts
        let mut refs := trefs
        -- the value goes after the type's last line (as one piece, newlines and all)
        if j + 1 == tl.size then
          if let some v := h.value? then
            let lead2 := segs.push (" := ", st')
            let (vs, vrefs) := spanSegs th st' v h.valueSpans i (.value hi) (segsLen lead2)
            segs := lead2 ++ vs
            refs := refs ++ vrefs
        out := out.push { ln segs with spans := refs }
  let tl := (g.type.splitOn "\n").toArray
  let tgt := if st.gui then goalStyle th else targetStyle
  if g.goalPrefix.isEmpty then
    for r in tl do
      let sty := if r.startsWith "⊢" then tgt else {}
      let segs := if st.gui && r.startsWith "⊢" then
        #[("     ", {}), ("⊢", turnstileStyle th), ((r.drop 1).toString, tgt)]
        else #[("     ", {}), (r, sty)]
      out := out.push { ln segs with indent := if r.startsWith "⊢ " then 7 else 4 }
  else
    let pad := Ideil.Core.Text.spaces g.goalPrefix.length
    for j in [0:tl.size] do
      let m := if j == 0 then mark g.isInserted g.isRemoved else ("     ", {})
      let lead :=
        #[m,
        ((if j == 0 then g.goalPrefix else pad), if st.gui then turnstileStyle th else targetStyle)]
      let (ts, refs) := lineSegs th tgt g.type g.typeSpans j i .target (segsLen lead)
      out := out.push { ln (lead ++ ts) with indent := 5 + g.goalPrefix.length, spans := refs }
  return out

/-- A message: `   error: first line` (head coloured), the further lines at indent 5. Every
line jumps to the diagnostic's start. -/
def messageLines (th : Theme) (d : Diag) : Array Line :=
  let ls := (d.message.splitOn "\n").toArray
  (#[{ ln #[("   " ++ d.severity.word ++ ":", severityStyle th d.severity),
         (" " ++ ls.getD 0 "", {})] with role := .message d.severity }] ++
    (ls.extract 1 ls.size).map fun l => ln #[("     " ++ l, {})]).map
    fun (l : Line) => { l with target := some d.start }

/-- Every logical line, title first. -/
def lines (st : InfoviewState) (th : Theme) : Array Line := Id.run do
  let mut out := #[titleLine st th]
  let gs := st.goals.goals
  let sec := if st.goals.isTermGoal then Section.expectedType else .tacticState
  let t := Toggle.section sec
  let head := match sec with
    | .expectedType => "Expected type"
    | _ => if gs.isEmpty || st.buttons then "Tactic state" else
      s!"Tactic state ({plural gs.size "goal"})"
  -- `▾ Tactic state  2 goals` with the count in `accent`
  let count := if st.buttons && !gs.isEmpty && sec != .expectedType then
    #[("  " ++ plural gs.size "goal", th.accent)] else #[]
  out :=
    out.push
      { ln (#[(" " ++ arrow st t, {}), (head, th.header)] ++ count) {} (some t) with
        role := .section }
  if !isCollapsed st t then
    if gs.isEmpty && st.goals.accomplished && st.goals.note?.isNone then
      out := out.push (ln #[("   Goals accomplished ✓", th.success)])
    else if gs.isEmpty then
      out := out.push (ln #[("   " ++ st.goals.note?.getD "No goals", th.dim)])
    else
      for i in [0:gs.size] do
        out := out ++ goalLines st th i gs[i]! (gs.size == 1)
  if !st.messagesAt.isEmpty then
    let t := Toggle.section .messages
    out :=
      out.push { ln #[(" " ++ arrow st t, {}),
      (s!"Messages ({st.messagesAt.size})", th.header)] {} (some t) with role := .section }
    if !isCollapsed st t then
      for d in st.messagesAt do out := out ++ messageLines th d
  if !st.allMessages.isEmpty then
    let t := Toggle.section .allMessages
    out :=
      out.push { ln #[(" " ++ arrow st t, {}),
      (s!"All messages ({st.allMessages.size})", th.header)] {} (some t) with role := .section }
    if !isCollapsed st t then
      for d in st.allMessages do
        let first := (d.message.splitOn "\n").headD ""
        out := out.push { ln #[(s!"   L{d.start.line + 1}:C{d.start.col + 1} ", {}),
          (d.severity.word ++ ":", severityStyle th d.severity), (" " ++ first, {})] with
          target := some d.start, role := .message d.severity }
  -- the restart button
  if st.buttons && st.restart then
    out := out.push (ln #[("", {})])
    out :=
      out.push
        { ln #[(" ", {}), ("[ Restart File ]", th.accent)] {} (some .restart) with
          role := .restart }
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

/-- Screen rows of one logical line, wrapped with `wrapLine`'s algorithm, and the
hoverable spans of each row as `[c0, c1)` cell columns (a span that wraps is on both rows). -/
def wrapLineCellsSpans (l : Line) (width : Nat) :
    Array (Array Cell) × Array (Array (Nat × Nat × SpanRef)) := Id.run do
  let cs :=
    (l.segs.foldl (fun acc (s, sty) => acc ++ s.toList.map (·, sty)) ([] : List (Char × Style)))
  let items : List (Char × Style × Option Nat) := cs.zipIdx.map fun ((c, sty), i) =>
    (c, sty, some i)
  let pieces := wrapItems width (' ', l.fill, none) (·.1 == ' ') items l.indent
  let mut rows : Array (Array Cell) := #[]
  let mut spans : Array (Array (Nat × Nat × SpanRef)) := #[]
  for p in pieces do
    rows := rows.push (cellsOf (p.map fun (c, sty, _) => (c, sty)) l.fill width)
    if l.spans.isEmpty then
      spans := spans.push #[]
      continue
    -- the cell column of each character (as `cellsOf` places them)
    let mut x := 0
    let mut here : Array (Nat × Nat × SpanRef) := #[]
    for (c, _, i?) in p do
      let w := charWidth c
      if w == 0 then continue
      if x + w > width then break
      if let some i := i? then
        if let some k := l.spans.findIdx? (fun (a, b, _) => a ≤ i && i < b) then
          let (_, _, r) := l.spans[k]!
          here := match here.back? with
            | some (c0, _, r') => if r' == r then here.pop.push (c0, x + w, r) else
              here.push (x, x + w, r)
            | none => here.push (x, x + w, r)
      x := x + w
    spans := spans.push here
  return (rows, spans)

/-- Everything `render` and the pane's keys need, one entry per row. -/
structure Built where
  /-- The rows' cells. -/
  rows : Array (Array Cell) := #[]
  /-- Each row's toggle (the first row of its line). -/
  toggles : Array (Option Toggle) := #[]
  /-- Each row's jump target (every row of its line). -/
  targets : Array (Option Pos) := #[]
  /-- Hoverable spans per row, `[c0, c1)` cell columns. -/
  spans : Array (Array (Nat × Nat × SpanRef)) := #[]
  /-- Each row's line role (`LineRole`; every row of the line). -/
  roles : Array LineRole := #[]

/-- The rows of logical lines `ls` wrapped at `width` (the body of `buildAll`;
the Markdown preview and the hover box lay out `Markdown.render`'s lines with it). -/
def layoutLines (ls : Array Line) (width : Nat) : Built :=
  ls.foldl (init := {}) fun b l =>
    let (rows, sps) := wrapLineCellsSpans l width
    { rows := b.rows ++ rows
      toggles := b.toggles ++
        (Array.range rows.size).map (fun j => if j == 0 then l.toggle else none)
      targets := b.targets ++ Array.replicate rows.size l.target
      spans := b.spans ++ sps
      roles := b.roles ++ Array.replicate rows.size l.role }

/-- Every row of the infoview `st` at `width` cells, with its toggle, target, spans and role. -/
def buildAll (st : InfoviewState) (th : Theme) (width : Nat) : Built :=
  layoutLines (lines st th) width

/-- The outputs of the builder: rows, the toggle of each row (first row of its line) and the
jump target of each row (every row of its line). -/
def build (st : InfoviewState) (th : Theme) (width : Nat) :
    Array (Array Cell) × Array (Option Toggle) × Array (Option Pos) :=
  let b := buildAll st th width
  (b.rows, b.toggles, b.targets)

/-- The hoverable spans of each row (`render` indexing), as cell column ranges. -/
def rowSpans (st : InfoviewState) (width : Nat) : Array (Array (Nat × Nat × SpanRef)) :=
  (buildAll st {} width).spans

/-- The span under the span cursor (`sel`, `spanSel`). -/
def selectedSpan? (st : InfoviewState) (width : Nat) : Option (Nat × Nat × SpanRef) := do
  let j ← st.spanSel
  ((rowSpans st width).getD st.sel #[])[j]?

/-- The span at cell column `c` of row `i`. -/
def spanAtCell? (st : InfoviewState) (width i c : Nat) : Option (Nat × Nat × SpanRef) :=
  ((rowSpans st width).getD i #[]).find? fun (a, b, _) => a ≤ c && c < b

/-- Pure. One `Array Cell` per row, each exactly `width` cells (wrapped with `wrapLine`,
continuation indent 4). Row 0 is the title. Callers clip with `scroll`. The selected row is
drawn in the selection colour while the pane has the focus (one background across the row); the
span under the span cursor is drawn in `popupSel` (underlined, not reversed when `popupSel` is
the reverse video). -/
def render (st : InfoviewState) (theme : Theme) (width : Nat) : Array (Array Cell) :=
  let b := buildAll st theme width
  let rows := b.rows
  if st.focused && st.sel > 0 && st.sel < rows.size then
    let span? := st.spanSel.bind fun j => (b.spans.getD st.sel #[])[j]?
    let hl (c : Cell) : Cell :=
      let ps := theme.popupSel
      { c with style := if ps.reverse then { c.style with underline := true, bold := true }
                        else { ps with underline := true } }
    -- one selection background across the row; coloured spans keep their fg
    -- (a reverse-video selection reverses the default colours, not each span's)
    let selCell (c : Cell) : Cell :=
      let sel := theme.selection
      if sel.reverse then
        { c with style := { c.style with fg := .default, bg := .default, reverse := true } }
      else { c with style := { c.style with bg := sel.bg, reverse := false } }
    rows.modify st.sel fun r => (r.zipIdx.map fun (c, x) =>
      match span? with
      | some (c0, c1, _) => if c0 ≤ x && x < c1 then hl c else selCell c
      | none => selCell c)
  else rows

/-- Which rows are toggles (same row indexing as `render`), for Enter/click. -/
def rowToggles (st : InfoviewState) (width : Nat) : Array (Option Toggle) :=
  (build st {} width).2.1

/-- The diagnostic start each row jumps to (rows of `Messages` / `All messages`), same
row indexing as `render`. -/
def rowTargets (st : InfoviewState) (width : Nat) : Array (Option Pos) :=
  (build st {} width).2.2

/-- Rows as plain strings (tests, the golden render). -/
def rowStrings (rows : Array (Array Cell)) : Array String :=
  rows.map fun r =>
    (String.ofList (r.toList.filterMap fun c => if c.cont then none else
    some c.ch)).trimAsciiEnd.toString

/-- Largest useful `scroll` for a body of `height` rows. -/
def maxScroll (st : InfoviewState) (width height : Nat) : Nat :=
  let body := (rowToggles st width).size - 1
  body - min body height

/-- `st` with `t` collapsed if it was expanded, expanded if it was collapsed. -/
def toggle (st : InfoviewState) (t : Toggle) : InfoviewState :=
  { st with collapsed := if st.collapsed.contains t then st.collapsed.filter (· != t)
                         else st.collapsed.push t }

/-- Clamp `sel` to the body rows and scroll so it is visible. -/
def clampSel (st : InfoviewState) (width height : Nat) : InfoviewState :=
  let n := (rowToggles st width).size
  let sel := max 1 (min st.sel (n - 1))
  let h := max height 1
  let scroll := min st.scroll (maxScroll st width height)
  let scroll := if sel < scroll + 1 then sel - 1 else if sel ≥ scroll + 1 + h then sel - h else
    scroll
  -- the selection on the first row shown, scrolled in part out of view: shown whole
  { st with sel, scroll, scrollSub := if sel == scroll + 1 then 0 else st.scrollSub }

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
      | none =>
        -- on a goal / hypothesis row, move the span cursor
        let n := ((rowSpans st width).getD st.sel #[]).size
        if n == 0 then st else
        let spanSel := if k == .right then
          some (match st.spanSel with | none => 0 | some j => min (j + 1) (n - 1))
          else match st.spanSel with | none | some 0 => none | some j => some (j - 1)
        { st with spanSel }
    | _ => st
  let st := if k == .left || k == .right then st else { st with spanSel := none }
  clampSel st width height

/-- The body row index (`render` indexing) shown at body screen row `r` (0 = the row
under the title), as `View.drawInfoview` draws it. -/
def rowAt (st : InfoviewState) (width height r : Nat) : Nat :=
  1 + min st.scroll (maxScroll st width height) + r

/-- `sel` and `scroll` back inside the rows after some disappeared (goals refresh, a
collapse), without scrolling to `sel` (a wheel position survives). With `rowHund` (pixel chrome:
rows of that many hundredths of a point, `tail` under the body's whole rows) the position in
points is kept, the part of a row too, and only clamped to the deepest one (the last row at the
body's bottom), as VS Code's infoview page keeps its scroll position. -/
def clampRows (st : InfoviewState) (width height : Nat) (rowHund : Nat := 0) (tail : Nat := 0) :
    InfoviewState :=
  let n := (rowToggles st width).size
  let st := { st with sel := min st.sel (n - 1) }
  if rowHund == 0 then { st with scroll := min st.scroll (maxScroll st width height) } else
  let body := n - min n 1
  let (mx, mxSub) := RowScroll.maxOf (fun _ => rowHund) body (height * rowHund + tail)
  let sub := if st.subAt == st.scroll then st.scrollSub else 0
  if st.scroll > mx || (st.scroll == mx && sub > mxSub) then
    { st with scroll := mx, scrollSub := mxSub, subAt := mx }
  else { st with scrollSub := sub, subAt := st.scroll }

/-- A left press on row `i` (`render` indexing; 0 is the title, which only focuses):
select it and toggle its section or goal, as Enter does. The jump target of a message row is
returned for the caller (`RunInfoview.press`), which moves the editor cursor. -/
def press (st : InfoviewState) (i width height : Nat) : InfoviewState × Option Pos :=
  let n := (rowToggles st width).size
  if i == 0 || i ≥ n then (st, none) else
  let target := (rowTargets st width).getD i none
  let st := { st with sel := i, spanSel := none }
  let st := match (rowToggles st width).getD i none with
    | some t => toggle st t
    | none => st
  (clampRows st width height, target)

/-- The hundredths of a point the first body row shown is scrolled out by (`scrollSub` while the
first row is still `subAt`; 0 otherwise). -/
def subShown (st : InfoviewState) : Nat := if st.subAt == st.scroll then st.scrollSub else 0

/-- The wheel with pixel chrome: the body moved by `d` points over rows of `rowHund` hundredths of
a point (`RowScroll.move`), between the top and the deepest position: `maxScroll`, or with `tail`
(the hundredths of a point under the body's `height` whole rows) the last row at the body's
bottom (VS Code's infoview is a page that ends there); `sel` stays. -/
def scrollByPt (st : InfoviewState) (width height rowHund : Nat) (d : Int) (tail : Nat := 0) :
    InfoviewState :=
  let body := (rowToggles st width).size - 1
  let (mx, mxSub) := if tail == 0 then (maxScroll st width height, 0) else
    RowScroll.maxOf (fun _ => rowHund) body (height * rowHund + tail)
  let (scroll, scrollSub) :=
    RowScroll.move (fun _ => rowHund) mx st.scroll (subShown st) (d * 100) mxSub
  { st with scroll, scrollSub, subAt := scroll }

/-- Scroll by `f cur max` (mouse wheel), keeping `sel` alone. -/
def scrollBy (st : InfoviewState) (width height : Nat) (f : Nat → Nat → Nat) : InfoviewState :=
  { st with scroll := f st.scroll (maxScroll st width height) }

/-- Diagnostics covering line `l`. -/
def messagesOn (diags : Array Diag) (l : Nat) : Array Diag :=
  diags.filter fun d =>
    let last := if d.stop.col == 0 && d.stop.line > d.start.line then d.stop.line - 1 else
      d.stop.line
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
  let st := { st with goals := g, pos, stale := false, collapsed, spanSel := none }
  withDiags st diags pos.line

/-- Ctrl-K Ctrl-P: pin at `cur`, or unpin. -/
def togglePin (st : InfoviewState) (cur : Pos) : InfoviewState :=
  match st.pinned with
  | some _ => { st with pinned := none }
  | none => { st with pinned := some cur }

/-! Dot-notation aliases (`st.render`, `s.infoState.update ...`). -/
namespace InfoviewState
export Infoview (render rowToggles rowTargets update toggle apply withDiags maxScroll scrollBy
  subShown scrollByPt togglePin clampSel clampRows isCollapsed rowAt press rowSpans selectedSpan?
  spanAtCell?)
end InfoviewState

end Infoview

end Ideil.UI
