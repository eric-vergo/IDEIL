/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.Text
import Ideil.UI.Fuzzy

/-!
# Completion popup

Ctrl-Space, or automatically after `.` or the second identifier character of a word (outside
comments and strings), asks the engine for completions at the cursor (the bridge debounces
150 ms). The answer's items (at most `maxItems`, already ranked by the engine) are filtered on
the client while the user keeps typing: the prefix is the text from `prefixStart` (the start
of the identifier component under the cursor, after the last `.`) to the cursor. Items whose
label starts with the prefix (ignoring case) come first, then the other fuzzy matches, each
group in the engine's order. Up/Down select, Tab/Enter accept, Esc closes; Backspace keeps the
popup while the prefix is not empty. Enter on an untouched popup (no Up/Down yet) whose selected
item is exactly the typed word inserts a newline instead, as in VS Code (`navigated`).

Accepting replaces `[start, cursor)` with the item's `insertText?` (else its label), where
`start` is the item's `replace?` start when it has one on the cursor line, else `prefixStart`.

Drawn as a box of up to `maxRows` × `width` below the cursor row (above when there is no room),
the detail (type) dimmed on the right when it fits. The reducer side is in
`Ideil/UI/RunNav.lean`, the drawing in `Ideil/UI/View/Overlays.lean`.
-/

namespace Ideil.UI

open Ideil.Core

/-- A completion item, UI side (`Ideil.Engine.CompletionItem` converted by the bridge). -/
structure UICompletionItem where
  /-- The text shown (and inserted when there is no `insertText?`). -/
  label : String
  /-- Short kind tag (`function`, `keyword`, `tactic`, ...). -/
  kind : String := ""
  /-- The detail, usually the type (only its first line is shown). -/
  detail? : Option String := none
  /-- The text to insert instead of `label`. -/
  insertText? : Option String := none
  /-- The range the engine says the item replaces; only its start is used, and only on the
  cursor's line. -/
  replace? : Option (Pos × Pos) := none
deriving Repr, BEq, Inhabited

/-- An open completion popup. -/
structure CompletionState where
  /-- The engine's items, in its order (at most `Completion.maxItems`). -/
  items : Array UICompletionItem
  /-- Indexes into `items` that match the current prefix, best first. -/
  filtered : Array Nat := #[]
  /-- The selected row, an index into `filtered`. -/
  sel : Nat := 0
  /-- The first row shown, an index into `filtered`. -/
  scroll : Nat := 0
  /-- (GUI) The points of the first row shown that the wheel scrolled out above the list (below a
  row's height), as VS Code's suggest widget scrolls by pixels; a key or a new filter shows whole
  rows again. -/
  scrollSub : Nat := 0
  /-- Start of the identifier component being completed (the popup's anchor). -/
  prefixStart : Pos
  /-- Up/Down moved the selection (Enter then always accepts). -/
  navigated : Bool := false
deriving Repr, BEq, Inhabited

namespace Completion

/-- The most items a popup keeps. -/
def maxItems : Nat := 200
/-- The most rows the box shows. -/
def maxRows : Nat := 10
/-- The box's width in cells. -/
def width : Nat := 40

/-- Identifier characters of one name component (no `.`). -/
def isIdChar (c : Char) : Bool := Buffer.isWordChar c

/-- Start of the identifier component that ends at the cursor `p` (stops at `.`), at most
`Buffer.wordWindow` codepoints back (as the word under the caret). Only that much is read, back
from the cursor. -/
def prefixStartAt (b : Buffer) (p : Pos) : Pos :=
  let a := p.col - min p.col Buffer.wordWindow
  let before := (Text.window (b.getLine p.line) a (p.col - a) b.hint).toSlice
  ⟨p.line, p.col - (before.takeEndWhile isIdChar).copy.length⟩

/-- The text between `start` and the cursor, when it is a (possibly empty) identifier component
on the cursor's line; `none` when the cursor left it. -/
def prefixOf (b : Buffer) (start : Pos) : Option String :=
  let p := b.cur
  if p.line != start.line || p.col < start.col then none else
  let pre := Text.window (b.getLine p.line) start.col (p.col - start.col) b.hint
  if pre.all isIdChar then some pre else none

/-- Items matching `pre`: label prefix matches (ignoring case) first, then other fuzzy
matches; engine order inside each group. -/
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

/-- A popup over `items` (cut to `Completion.maxItems`) for the component starting at `start`,
filtered with the current prefix; `none` when nothing matches or the cursor left the word. -/
def make (items : Array UICompletionItem) (start : Pos) (b : Buffer) : Option CompletionState :=
  let items := items.extract 0 Completion.maxItems
  match Completion.prefixOf b start with
  | none => none
  | some pre =>
    let filtered := Completion.filter items pre
    if filtered.isEmpty then none else some { items, filtered, prefixStart := start }

/-- Re-filter after the buffer changed; `none` closes the popup. -/
def refilter (c : CompletionState) (b : Buffer) : Option CompletionState :=
  match Completion.prefixOf b c.prefixStart with
  | none => none
  | some pre =>
    let filtered := Completion.filter c.items pre
    if filtered.isEmpty then none
    else if filtered == c.filtered then some c
    else some { c with filtered, sel := 0, scroll := 0, scrollSub := 0, navigated := false }

/-- The selected item; `none` when nothing matches. -/
def selected? (c : CompletionState) : Option UICompletionItem :=
  c.filtered[c.sel]?.bind (c.items[·]?)

/-- Rows the box shows. -/
def rows (c : CompletionState) : Nat := min Completion.maxRows c.filtered.size

/-- Move the selection by `d`, wrapping, and keep it in view. -/
def move (c : CompletionState) (d : Int) : CompletionState :=
  let n := c.filtered.size
  if n == 0 then c else
  let sel := Int.toNat ((Int.ofNat c.sel + d) % Int.ofNat n)
  let r := max c.rows 1
  let scroll := if sel < c.scroll then sel else if sel ≥ c.scroll + r then sel + 1 - r else c.scroll
  { c with sel, scroll, scrollSub := 0, navigated := true }

/-- Accept the selected item: the buffer with the replacement made (cursor after it). -/
def accept (c : CompletionState) (b : Buffer) : Option Buffer :=
  c.selected?.map fun it =>
    let cur := b.cur
    let start := match it.replace? with
      | some (a, _) => if a.line == cur.line && a.col ≤ cur.col then a else c.prefixStart
      | none => c.prefixStart
    (b.deleteRange start cur).insertText (it.insertText?.getD it.label)

/-- Row texts of the box: label on the left, detail on the right when the width allows. Returns
`(text, labelLength)` per visible row. -/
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
