/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxChrome

/-!
# The input method's composition in the editor

An input method (Japanese, Chinese, a dead key) composes text before the user commits it. macOS
calls this text the marked text. The GUI gets it as `Event.compose`, and the state keeps it
(`State.composition`). This module shows it the way VS Code shows it:

* in the line at the editor's caret, in the editor's foreground color, with the rest of the line
  moved to the right (the cells past the right edge of the text area are not shown);
* with a thin underline under all of it and a thick underline under the part that the input method
  selected (the clause that it converts);
* with the caret at the end of the selected part.

The document does not change. The input method commits the text as typed text, or ends the
composition with the empty text, and the line then shows the document again.

`rect?` gives the place of the candidate window of the input method, in window points. The GUI
sends it to the native view (`Backend.setImeRect`), which gives it to macOS
(`firstRectForCharacterRange:actualRange:`).

The composition is shown only in the editor that has the focus, when no overlay is open and no
input of the pixel chrome (the quick pick, the find widget, the inline name input) has the caret.

The work for a frame is linear in the width of one row and in the length of the composition, and
only when there is a composition.

## Main definitions

* `apply`: the frame with the composition shown at the caret.
* `rect?`: the place of the candidate window.
-/

namespace Ideil.UI.Composition

open Ideil.Term

/-- The cells that `t` takes when `Screen.putStr` writes it. -/
def width (t : List Char) : Nat := t.foldl (fun n c => n + charWidth (Screen.safeChar c)) 0

/-- The cells of a composition `c` in a row with `room` cells from the caret to the right edge, all
counted from the caret's cell and cut at `room`: the cells of its text, the start and the end of
its selected part. The start and the length of the selected part are cut to the text. -/
def spans (c : Composition) (room : Nat) : Nat × Nat × Nat :=
  let cs := c.text.toList
  let a := min c.start cs.length
  let b := a + min c.len (cs.length - a)
  (min (width cs) room, min (width (cs.take a)) room, min (width (cs.take b)) room)

/-- The row `row` of `scr` with the composition `c` at the cell `col`, in the color `fg`. The
cells from `col` to `right` move to the right by the cells of the text. Those that then pass
`right` are not shown, and a wide glyph cut in two at `right` becomes a blank. The text has the
background of the caret's cell. A thin underline is under the text, a thick one under the selected
part, and the caret is at the end of the selected part. -/
def splice (scr : Screen) (row col right : Nat) (c : Composition) (fg : Color) : Screen :=
  let room := right - min right col
  let (n, a, b) := spans c room
  if n == 0 then scr else
  let old := scr.cells.getD row #[]
  let style : Style := { (old.getD col Cell.blank).style with
    fg, bold := false, italic := false, underline := false, reverse := false }
  let text := ((Screen.blank room 1).putStr 0 0 c.text style room).cells.getD 0 #[]
  let moved := (text.extract 0 n ++ old.extract col right).extract 0 room
  -- a wide glyph whose second cell passes the edge is a blank
  let moved := match moved.back? with
    | some last => if moved.size == room && !last.cont && charWidth last.ch == 2 then
        moved.pop.push { last with ch := ' ' } else moved
    | none => moved
  let line := old.extract 0 col ++ moved ++ old.extract (col + moved.size) old.size
  let thick := if b > a then #[Deco.hline row (col + a) (b - a) .bottom fg (thick := true)] else #[]
  { scr with cells := scr.cells.set! row line,
             decos := scr.decos ++ #[Deco.hline row col n .bottom fg] ++ thick,
             cursor := some (row, col + b) }

/-- The caret cell of the editor when the composition shows there: the editor has the focus, no
overlay is open, no input of the pixel chrome has the caret, and the frame's caret is the editor's.
-/
def caret? (s : State) (l : Layout) (scr : Screen) : Option (Nat × Nat) := do
  if s.focus != .editor || s.overlay.isSome || (PxChrome.cursor? s l).isSome then none
  let rc ← editorCaret? s l
  if scr.cursor != some rc then none
  return rc

/-- The frame `scr` of `s` (the cells of `render`) with the composition of `s` shown at the caret
of the editor. Without a composition, or where it does not show (`caret?`), it is `scr`. -/
def apply (s : State) (l : Layout) (scr : Screen) : Screen :=
  if s.composition.text.isEmpty then scr else
  match caret? s l scr with
  | some (row, col) => splice scr row col (l.text.x + l.text.w) s.composition s.theme.editor.fg
  | none => scr

/-- Where the candidate window of the input method goes, as `(x, y, w, h)` in window points, in a
frame of the pixel chrome:

* the caret's box of 18 points when an input of the pixel chrome has the caret;
* else, when the frame `scr` (of `Draw.frame`) has a caret point, one line high: the selected part
  of the composition, or all of it when no part is selected, or the caret's cell without a
  composition.

It is `none` without the pixel chrome or a caret. -/
def rect? (s : State) (l : Layout) (scr : Screen) : Option (Nat × Nat × Nat × Nat) := do
  let g ← s.pxGeom
  if let some (x, y) := PxChrome.cursor? s l then return (x, y, 1, 18)
  let (x, y) ← scr.cursorPt
  let cw := g.cellW
  let h := g.cellH / 100
  let right := l.text.x + l.text.w
  -- the spans of the composition when `apply` showed it (the frame's caret is then at its end)
  let shown : Option (Nat × Nat × Nat) := do
    if s.composition.text.isEmpty || s.focus != .editor || s.overlay.isSome then none
    let (row, col) ← editorCaret? s l
    let sp := spans s.composition (right - min right col)
    if scr.cursor != some (row, col + sp.2.2) then none
    return sp
  let some (n, a, b) := shown | return (x, y, max 1 (cw / 100), h)
  -- the caret point is at `b` cells; the rectangle starts at `a` (all of the text: at 0)
  let (lo, hi) := if b > a then (a, b) else (0, n)
  return (x - min x ((b - lo) * cw / 100), y, max 1 ((hi - lo) * cw / 100), h)

end Ideil.UI.Composition
