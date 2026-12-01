/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Types
import Ideil.UI.Highlight
import Ideil.UI.State.Nav
import Ideil.UI.Nav

/-!
# Engine data to UI data

The pure conversions from the types of the engine interface (`Ideil.Engine`) to those of the UI
core, which must not import it:

* diagnostics (`convertDiag`);
* goals and their spans (`uiGoalsOf`, `plainGoalsOf`, `uiSpanOf`);
* semantic tokens (`semKindOf`, `semLinesOf`);
* code actions, positions, ranges and completion items;
* `NavKind.tag`, the tag by which IDEiL tracks a navigation request when it is in flight.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- An engine diagnostic for the UI (same positions: 0-based lines, codepoint columns). -/
def convertDiag (d : Engine.Diagnostic) : Diag where
  start := ⟨d.range.start.line, d.range.start.col⟩
  stop := ⟨d.range.stop.line, d.range.stop.col⟩
  severity := match d.severity with
    | .error => .error
    | .warning => .warning
    | .info => .info
  message := d.message

/-! ### Goals -/

/-- Engine span → UI span (`kind` as a word, `name?` for constants). -/
def uiSpanOf (sp : Engine.Span) : UISpan :=
  let (kind, name?) := match sp.kind with
    | .const n => ("const", some (toString n))
    | .local => ("local", none) | .keyword => ("keyword", none) | .sort => ("sort", none)
    | .literal => ("literal", none) | .mvar => ("mvar", none) | .other => ("other", none)
  { start := sp.start, stop := sp.stop, kind, name? }

/-- `uiSpanOf` on every span of every line. -/
def uiSpansOf (ls : Array (Array Engine.Span)) : Array (Array UISpan) := ls.map (·.map uiSpanOf)

/-- The engine's name of a part of a goal (the target, a hypothesis' type or value), for a goal
hover request. -/
def uiGoalPartOf : UIGoalPart → Engine.GoalPart
  | .target => .target
  | .hyp i => .hyp i
  | .value i => .value i

/-- Structured goals → the infoview's UI mirror (no `Lean.*` on the UI side), with the spans and
`accomplished`. -/
def uiGoalsOf (g : Engine.StructuredGoals) : UIGoals where
  goals := g.goals.map fun x => {
    userName? := x.userName?, type := x.type, goalPrefix := x.goalPrefix,
    isInserted := x.isInserted, isRemoved := x.isRemoved, typeSpans := uiSpansOf x.typeSpans,
    hyps := x.hyps.map fun h => {
      names := h.names, type := h.type, value? := h.value?, isInstance := h.isInstance,
      isInserted := h.isInserted, isRemoved := h.isRemoved,
      typeSpans := uiSpansOf h.typeSpans, valueSpans := uiSpansOf h.valueSpans } }
  isTermGoal := g.isTermGoal
  accomplished := g.accomplished

/-- Plain `goalsAt` text (external engine) → one plain pseudo-goal for each goal string
(`hyps := #[]`, `goalPrefix := ""`: the text is shown as it is). `none` → nothing at the cursor. -/
def plainGoalsOf : Option Engine.Goals → UIGoals
  | none => { note? := some "No goals at cursor" }
  | some g => {
      goals := g.goals.map fun t => { type := t, goalPrefix := "" }
      isTermGoal := g.isTermGoal }

/-! ### Semantic tokens, code actions -/

/-- Engine token kind → lexer overlay kind. -/
def semKindOf : Engine.TokenKind → Ideil.Lang.Lex.SemKind
  | .keyword => .keyword
  | .variable => .variable
  | .property => .property
  | .function => .function
  | .sorryLike => .sorryLike
  | .other => .other

/-- Engine tokens grouped per line, paired with the line texts they were computed for. -/
def semLinesOf (t : Engine.Tokens) (lines : Array String) : SemLines := Id.run do
  let mut per : Array (Array Ideil.Lang.Lex.SemTok) := Array.replicate lines.size #[]
  for tk in t.tokens do
    if tk.line < per.size then
      per := per.modify tk.line (·.push ⟨tk.col, tk.len, semKindOf tk.kind⟩)
  return { toks := per, text := lines, version := t.version, complete := t.complete }

/-- An engine code action for the UI (no `Lean.*` there). -/
def uiCodeActionOf (c : Engine.CodeAction) : UICodeAction :=
  { title := c.title, kind? := c.kind?, isPreferred := c.isPreferred, unavailable? := c.unavailable?
    edits := c.edits.map fun e =>
      { start := ⟨e.range.start.line, e.range.start.col⟩, stop := ⟨e.range.stop.line,
        e.range.stop.col⟩,
        newText := e.newText }
    runAt? := c.runAt?.map fun p => ⟨p.line, p.col⟩ }

/-! ### Navigation requests (`State.navReq?`, `Ideil/UI/RunNav.lean`) -/

/-- The kind's tag: `Shared.navBusy` holds the tags of the requests in flight, one per kind.
Fixed numbers, also matched on (`7` is code actions). -/
def _root_.Ideil.UI.NavKind.tag : NavKind → Nat
  | .hover => 0 | .definition => 1 | .completion => 2 | .references => 3 | .symbols => 4
  | .rename _ => 5
  | .audit => 8
  | .goalHover .. => 6
  | .codeActions _ => 7
  | .docs => 9
  | .scratch _ => 10

/-- An engine position for the UI. -/
def uiPos (p : Engine.Pos) : Pos := ⟨p.line, p.col⟩
/-- An engine range for the UI, as (start, stop). -/
def uiRange (r : Engine.Range) : Pos × Pos := (uiPos r.start, uiPos r.stop)

/-- The UI's name of an outline entry's kind (`Engine.SymbolKind.name`). -/
def symbolKindName (k : Engine.SymbolKind) : String := k.name

/-- An engine completion item for the UI (its kind as a word). -/
def uiCompletion (c : Engine.CompletionItem) : UICompletionItem where
  label := c.label
  kind := c.kind.name
  detail? := c.detail?
  insertText? := c.insertText?
  replace? := c.replace?.map uiRange

end EngineBridge

end Ideil.UI
