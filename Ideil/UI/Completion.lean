/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Document
import Ideil.Core.Text
import Ideil.UI.Fuzzy

/-!
# Completion popup

These actions ask the engine for completions at the cursor (the bridge debounces 150 ms):

* Ctrl-Space;
* automatically, `.` or the second identifier character of a word (outside comments and strings).

The client filters the items of the answer while the user continues to type. The engine already
ranked the items, and there are at most `maxItems`. The prefix is the text from `prefixStart` to
the cursor. `prefixStart` is the start of the identifier component under the cursor, after the last
`.`. Items whose label starts with the prefix (with case ignored) come first, then the other fuzzy
matches. Each group is in the order of the engine.

Up and Down select, Tab and Enter accept, and Esc closes. Backspace keeps the popup while the prefix
is not empty. Enter inserts a newline instead in one case, as in VS Code (`navigated`). This occurs
when the popup has no Up or Down yet and its selected item is exactly the typed word.

An accept replaces `[start, cursor)` with the `insertText?` of the item (else its label). `start` is
the `replace?` start of the item when it has one on the cursor line, else `prefixStart`.

The popup is a box of up to `maxRows` × `width` below the cursor row (above when there is no
space). The detail (type) is dimmed on the right when it fits. The reducer side is in
`Ideil/UI/RunNav.lean`, and the drawing is in `Ideil/UI/View/Overlays.lean`.
-/

namespace Ideil.UI

open Ideil.Core

/-- A completion item, UI side (`Ideil.Engine.CompletionItem` converted by the bridge). -/
structure UICompletionItem where
  /-- The text shown (and inserted when there is no `insertText?`). -/
  label : String
  /-- A short kind tag (`function`, `keyword`, `tactic`, ...). -/
  kind : String := ""
  /-- The detail, usually the type (only its first line is shown). -/
  detail? : Option String := none
  /-- The text to insert instead of `label`. -/
  insertText? : Option String := none
  /-- The range that the engine says the item replaces. IDEiL uses only its start, and only on the
  line of the cursor. -/
  replace? : Option (Pos × Pos) := none
deriving Repr, BEq, Inhabited

/-- An open completion popup. -/
structure CompletionState where
  /-- The items of the engine, in its order (at most `Completion.maxItems`). -/
  items : Array UICompletionItem
  /-- The indexes into `items` that match the current prefix, best first. -/
  filtered : Array Nat := #[]
  /-- The selected row, an index into `filtered`. -/
  sel : Nat := 0
  /-- The first row shown, an index into `filtered`. -/
  scroll : Nat := 0
  /-- (GUI) The points of the first row shown that the wheel scrolled out above the list. The value
  is less than the height of a row, because the suggest widget of VS Code scrolls by pixels. A key
  or a new filter shows full rows again. -/
  scrollSub : Nat := 0
  /-- The start of the identifier component that the popup completes (the anchor of the popup). -/
  prefixStart : Pos
  /-- True if Up or Down moved the selection. Then Enter always accepts. -/
  navigated : Bool := false
deriving Repr, BEq, Inhabited

namespace Completion

/-- The maximum number of items that a popup keeps. -/
def maxItems : Nat := 200
/-- The maximum number of rows that the box shows. -/
def maxRows : Nat := 10
/-- The width of the box in cells. -/
def width : Nat := 40

/-- True if `c` is an identifier character of one name component (not `.`). -/
def isIdChar (c : Char) : Bool := Buffer.isWordChar c

/-- The start of the identifier component that ends at the cursor `p` (it stops at `.`). It is at
most `Buffer.wordWindow` codepoints back (as for the word under the caret). The function reads only
that much, back from the cursor. -/
def prefixStartAt (b : Buffer) (p : Pos) : Pos :=
  let a := p.col - min p.col Buffer.wordWindow
  let before := (Text.window (b.getLine p.line) a (p.col - a) b.hint).toSlice
  ⟨p.line, p.col - (before.takeEndWhile isIdChar).copy.length⟩

/-- The text between `start` and the cursor, when it is an identifier component on the line of the
cursor (it can be empty). It is `none` when the cursor left the component. -/
def prefixOf (b : Buffer) (start : Pos) : Option String :=
  let p := b.cur
  if p.line != start.line || p.col < start.col then none else
  let pre := Text.window (b.getLine p.line) start.col (p.col - start.col) b.hint
  if pre.all isIdChar then some pre else none

/-- The items that match `pre`. Label prefix matches (with case ignored) come first, then other
fuzzy matches. In each group, the items are in the order of the engine. -/
def filter (items : Array UICompletionItem) (pre : String) : Array Nat := Id.run do
  if pre.isEmpty then return (Array.range items.size)
  let lp := pre.toLower
  let mut first := #[]
  let mut rest := #[]
  for h : i in [0:items.size] do
    let l := items[i].label
    if l.toLower.startsWith lp then first := first.push i
    else if (Fuzzy.score pre l).isSome then rest := rest.push i
  return first ++ rest

end Completion

namespace CompletionState

/-- A popup over `items` (cut to `Completion.maxItems`) for the component that starts at `start`,
filtered with the current prefix. It is `none` when nothing matches or the cursor left the word. -/
def make (items : Array UICompletionItem) (start : Pos) (b : Buffer) : Option CompletionState :=
  let items := items.extract 0 Completion.maxItems
  match Completion.prefixOf b start with
  | none => none
  | some pre =>
    let filtered := Completion.filter items pre
    if filtered.isEmpty then none else some { items, filtered, prefixStart := start }

/-- Filters again after the buffer changed. `none` closes the popup. -/
def refilter (c : CompletionState) (b : Buffer) : Option CompletionState :=
  match Completion.prefixOf b c.prefixStart with
  | none => none
  | some pre =>
    let filtered := Completion.filter c.items pre
    if filtered.isEmpty then none
    else if filtered == c.filtered then some c
    else some { c with filtered, sel := 0, scroll := 0, scrollSub := 0, navigated := false }

/-- The selected item, or `none` when nothing matches. -/
def selected? (c : CompletionState) : Option UICompletionItem :=
  c.filtered[c.sel]?.bind (c.items[·]?)

/-- The rows that the box shows. -/
def rows (c : CompletionState) : Nat := min Completion.maxRows c.filtered.size

/-- Moves the selection by `d`, with wraparound, and keeps it in view. -/
def move (c : CompletionState) (d : Int) : CompletionState :=
  let n := c.filtered.size
  if n == 0 then c else
  let sel := Int.toNat ((Int.ofNat c.sel + d) % Int.ofNat n)
  let r := max c.rows 1
  let scroll := if sel < c.scroll then sel else if sel ≥ c.scroll + r then sel + 1 - r else c.scroll
  { c with sel, scroll, scrollSub := 0, navigated := true }

/-- Accepts the selected item. It gives the buffer with the replacement made (cursor after it). -/
def accept (c : CompletionState) (b : Buffer) : Option Buffer :=
  c.selected?.map fun it =>
    let cur := b.cur
    let start := match it.replace? with
      | some (a, _) => if a.line == cur.line && a.col ≤ cur.col then a else c.prefixStart
      | none => c.prefixStart
    (b.deleteRange start cur).insertText (Document.toLf (it.insertText?.getD it.label))

/-- The row texts of the box: the label on the left, and the detail on the right when the width
permits. It returns `(text, labelLength)` for each visible row. -/
def rowTexts (c : CompletionState) (w : Nat) : Array (String × Nat) := Id.run do
  let inner := w - min w 2
  let mut out := #[]
  for r in [0:c.rows] do
    match c.filtered[c.scroll + r]? >>= (c.items[·]?) with
    | none => pure ()
    | some it =>
      let label := String.ofList (it.label.toList.take inner)
      let det := ((it.detail?.getD "").splitOn "\n").headD ""
      let room := inner - min inner (label.length + 2)
      let text := if det.isEmpty || room < 4 then label
        else
          let det :=
            if det.length > room then String.ofList (det.toList.take (room - 1)) ++ "…" else det
          label ++ String.ofList (List.replicate (inner - label.length - det.length) ' ') ++ det
      out := out.push (text, label.length)
  return out

end CompletionState

end Ideil.UI
