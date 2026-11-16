/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Cmd
import Ideil.UI.State.Record
import Ideil.UI.KeyMap
import Ideil.UI.Codicon
import Ideil.UI.VM.Types

/-!
# The find bar's view model

What the find bar shows, for both painters (`docs/decisions/WP6-B5-view-models.md`): the two fields
(text, cursor, which one is active, a selected query), the match count and whether it is an error,
the buttons with their on state, and the key that opens the replace row. No geometry: the terminal's
bar (`CellFind`: ` Find:` and ` Replace:` rows, `[↑] [↓] [Aa] …` right-aligned, the hint shortened
before the count) and the GUI's widget (`PxFind`: VS Code's 419 point widget with the option toggles
inside the input) place them in their own units.

The two views differ on purpose in three places, and the view model carries both sides:

- each button has a terminal label (`[Aa]`) and a codicon (`case-sensitive`);
- the option buttons (`[Aa] [ab] [.*]`) sit in the button row of the terminal bar and inside the
  find input in the GUI (`ButtonVM.option`);
- an empty query has no count in the terminal and VS Code's `No results` in the GUI (`empty`).
-/

namespace Ideil.UI.VM.Find

open Ideil.Term

/-- What a point of the find bar is. -/
inductive Target
  /-- The bar (the widget's box): no cell of its own. -/
  | box
  /-- The find field. -/
  | input
  /-- The GUI widget's chevron (opens the replace row: a press action, no cell). -/
  | toggle
  /-- The replace field. -/
  | replaceInput
  /-- A button. -/
  | button (b : FindButton)
deriving Repr, BEq, Inhabited

instance : Named Target where
  name
    | .box => "find" | .input => "find.input" | .toggle => "find.toggle"
    | .replaceInput => "find.replaceInput"
    | .button b => "find." ++ match b with
      | .prev => "prev" | .next => "next" | .matchCase => "case" | .close => "close"
      | .replaceOne => "replace" | .replaceAll => "replaceAll" | .wholeWord => "word"
      | .regex => "regex"

/-- One of the bar's text fields. -/
structure FieldVM where
  /-- The field's text. -/
  text : String
  /-- The text cursor (a codepoint index) while this field is the active one, else 0. -/
  cursor : Nat
  /-- The keys go to this field. -/
  active : Bool
  /-- The text is selected (the first typed character replaces it). -/
  selectAll : Bool
deriving Repr, BEq, Inhabited

/-- One of the bar's buttons. -/
structure ButtonVM where
  /-- Which button it is. -/
  button : FindButton
  /-- On the replace row (else the find row). -/
  replaceRow : Bool
  /-- A search option (match case, whole word, regular expression): inside the GUI's find input. -/
  option : Bool
  /-- An option that is on (`[Aa]` also while smart case finds a capital). -/
  on : Bool
  /-- The terminal's label. -/
  label : String
  /-- The GUI's codicon. -/
  icon : Nat
deriving Repr, BEq, Inhabited

/-- The find bar as both painters show it. -/
structure FindVM where
  /-- The find field. -/
  find : FieldVM
  /-- The replace field. -/
  replace : FieldVM
  /-- The replace row is open. -/
  showReplace : Bool
  /-- The bar has the keys (else the editor has them and no field shows a cursor). -/
  focused : Bool
  /-- `3/12`, `?/12`, `No results`, `Error: …`; empty for an empty query. -/
  count : String
  /-- The query is empty (the GUI then shows `No results`). -/
  empty : Bool
  /-- The query matches nothing (the GUI shows the count in the error colour). -/
  countIsError : Bool
  /-- The find row's buttons in the terminal's order, then the replace row's. -/
  buttons : Array ButtonVM
  /-- The key that opens the replace row (the terminal names it in the hint). -/
  replaceKey : String
deriving Repr, Inhabited

/-- The buttons of a find bar (`on` all false): `[↑] [↓] [Aa] [ab] [.*] [×]`, then
`[Replace] [All]`. -/
def buttonTable : Array ButtonVM :=
  let b (button : FindButton) (label icon : String) (option := false) (replaceRow := false) :
      ButtonVM :=
    { button, replaceRow, option, on := false, label, icon := Codicon.cp icon }
  #[b .prev "[↑]" "arrow-up", b .next "[↓]" "arrow-down", b .matchCase "[Aa]" "case-sensitive" true,
    b .wholeWord "[ab]" "whole-word" true, b .regex "[.*]" "regex" true, b .close "[×]" "close",
    b .replaceOne "[Replace]" "replace" (replaceRow := true),
    b .replaceAll "[All]" "replace-all" (replaceRow := true)]

/-- The view model of find state `f` (`replaceKey`: the key named in the terminal's hint). -/
def ofFind (f : FindState) (replaceKey : String := "Ctrl-F") : FindVM :=
  let field (text : String) (active : Bool) : FieldVM :=
    { text, cursor := if active then f.cursor else 0, active, selectAll := active && f.selectAll }
  let on : FindButton → Bool
    | .matchCase => f.caseOn | .wholeWord => f.wholeWord | .regex => f.regex | _ => false
  let buttons := (if f.showReplace then buttonTable else buttonTable.filter (!·.replaceRow)).map
    fun b => { b with on := on b.button }
  { find := field f.query (f.field == .find), replace := field f.replacement (f.field == .replace),
    showReplace := f.showReplace, focused := f.focused, count := f.countText,
    empty := f.query.isEmpty,
    countIsError := f.hits.isEmpty && !f.query.isEmpty, buttons, replaceKey }

/-- The find bar of state `s` (`none`: closed). The GUI names its own replace key. -/
def compute (s : State) : Option FindVM :=
  s.find?.map fun f =>
    -- the terminal's bar opens its replace row with its own Ctrl-F
    ofFind f (if s.isGui then KeyMap.keyName true .findReplace else "Ctrl-F")

/-- The buttons of one row (the find row, or the replace row). -/
def FindVM.row (vm : FindVM) (replaceRow : Bool) : Array ButtonVM :=
  vm.buttons.filter (·.replaceRow == replaceRow)

end Ideil.UI.VM.Find
