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

This view model gives what the find bar shows, for the two painters (`docs/design/view-models.md`):

* the two fields (text, cursor, which field is active, a selected query);
* the match count, and if it is an error;
* the buttons with their on state;
* the key that opens the replace row.

The view model has no geometry. Each view puts the items in its own units:

* the bar of the terminal (`CellFind`): ` Find:` and ` Replace:` rows, `[↑] [↓] [Aa] …` aligned on
  the right, the hint made shorter before the count;
* the widget of the GUI (`PxFind`): the 419-point widget of VS Code, with the option toggles in the
  input.

The two views are different on purpose in three places, and the view model carries the two sides:

- each button has a terminal label (`[Aa]`) and a codicon (`case-sensitive`);
- the option buttons (`[Aa] [ab] [.*]`) are in the button row of the terminal bar, and in the find
  input in the GUI (`ButtonVM.option`);
- an empty query has no count in the terminal, and the `No results` of VS Code in the GUI (`empty`).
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
  /-- The text cursor (a codepoint index) when this field is the active field, else 0. -/
  cursor : Nat
  /-- The keys go to this field. -/
  active : Bool
  /-- True if the text is selected (the first typed character replaces it). -/
  selectAll : Bool
deriving Repr, BEq, Inhabited

/-- One of the bar's buttons. -/
structure ButtonVM where
  /-- Which button it is. -/
  button : FindButton
  /-- On the replace row (else the find row). -/
  replaceRow : Bool
  /-- True if the toggle is a search option (match case, whole word, regular expression): inside the
  GUI's find input. -/
  option : Bool
  /-- An option that is on (`[Aa]` also when smart case finds a capital). -/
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
  /-- True if the replace row is open. -/
  showReplace : Bool
  /-- True if the bar has the keys (else the editor has them and no field shows a cursor). -/
  focused : Bool
  /-- `3/12`, `?/12`, `No results`, `Error: …`. It is empty for an empty query. -/
  count : String
  /-- True if the query is empty (the GUI then shows `No results`). -/
  empty : Bool
  /-- True if the query matches nothing (the GUI shows the count in the error color). -/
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
