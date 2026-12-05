/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxFrame

/-!
# The input method's composition in the editor

An input method (Japanese, Chinese, a dead key) composes text before the user commits it. macOS
calls this text the marked text. The GUI gets it as `Event.compose`, and the state keeps it
(`State.composition`). This module shows it as VS Code shows it:

* in the line at the editor's caret, in the editor's foreground color, with the rest of the line
  moved to the right (the cells past the right edge of the text area are not shown);
* over the code points before the caret that it takes the place of (`Composition.replaces`: the
  letter that press-and-hold marks, the text that a reconversion marks), which stay in the document
  until the commit;
* with a thin underline under all of it and a thick underline under the part that the input method
  selected (the clause that it converts);
* with the caret at the end of the selected part.

The document does not change. The input method commits the text as typed text (after
`Event.replace` for the code points that it takes the place of), or ends the composition with the
empty text, and the line then shows the document again, with the replaced code points.

`rect?` gives the place of the candidate window of the input method, in window points: at the
editor's caret, at the caret of an input of the pixel chrome, or at the terminal's cursor. `before`
gives the text before the editor's caret, at most `beforeMax` code points of its line. The GUI
sends both to the native view (`Backend.setImeRect`), which gives them to macOS
(`firstRectForCharacterRange:actualRange:`, `attributedSubstringForProposedRange:actualRange:`):
when they change, and after each step with an event that `refreshes` holds for, also when they did
not change. With them goes the number of the view's text messages that the editor took since the
start (`tookText`), less one for each move of the caret, or change of its line, that none of them
made (`movedCaret`, `count`): the view compares it with the number that it sent, so it knows when
the editor dropped text that the view added to its copy, or when a replacement range that the input
method took at the old caret would name other text at the new one. A frame without a place for the
candidate window gives the last place and the empty text, and that counts as a move (`push?`).

The composition is shown only where the editor takes typed text (`State.editorTakesText`: the
predicate that also decides the exact delete of a replacement) and no input of the pixel chrome
(the quick pick, the find widget, the inline name input) has the caret (`beforeShown`).
In those inputs and in the terminal, the candidate window is at their caret, but the composed text
is not shown inline.

The work for a frame is linear in the width of one row and in the length of the composition, and
only when there is a composition.

## Main definitions

* `apply`: the frame with the composition shown at the caret.
* `rect?`: the place of the candidate window.
* `before`: the text before the editor's caret, for the input method.
* `refreshes`: the events after which the view gets that text again.
* `tookText`: whether the editor took the text of one of the view's text messages.
* `movedCaret`: whether the caret moved, or its line changed, between two states (`caretOf`).
* `count`: the count that the GUI sends the view with the text before the caret.
* `push?`: what the GUI gives the view after a frame.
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

/-- The row `row` of `scr` with the composition `c` at the cell `col`, in the color `fg`, over the
`cut` cells before it (cut to `col`): the composition starts at `col - cut`, and those cells are not
shown. The cells from `col` to `right` follow the text. Those that then pass `right` are not shown,
and a wide glyph cut in two at `right` becomes a blank; when the text is shorter than the cells it
covers, blanks fill the row to `right` (or to its end). The text has the background of the caret's
cell. A thin underline is under the text, a thick one under the selected part, and the caret is at
the end of the selected part. -/
def splice (scr : Screen) (row col right : Nat) (c : Composition) (fg : Color) (cut : Nat := 0) :
    Screen :=
  let at0 := col - min cut col
  let room := right - min right at0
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
  -- blanks to `right` (or to the row's end), so the cells after it stay where they are
  let fill := min right old.size - (at0 + moved.size)
  let moved := moved ++ Array.replicate fill { Cell.blank with style }
  let line := old.extract 0 at0 ++ moved ++ old.extract (at0 + moved.size) old.size
  let thick :=
    if b > a then #[Deco.hline row (at0 + a) (b - a) .bottom fg (thick := true)] else #[]
  { scr with cells := scr.cells.set! row line,
             decos := scr.decos ++ #[Deco.hline row at0 n .bottom fg] ++ thick,
             cursor := some (row, at0 + b) }

/-- The cells of the code points before the editor's caret that the composition of `s` takes the
place of (`Composition.replaces`), as the editor draws them: the cells between the two columns in
the display map of the caret's line (`State.lineMap`), so a tab and a concealed formula count as
drawn. It is 0 without such code points. The work is that of the line's map (linear in the drawn
part of the line, at most `Ideil.Core.Text.renderLimit` code points), and only while a composition
replaces text. -/
def cutCells (s : State) : Nat :=
  if s.composition.replaces == 0 then 0 else
  let p := s.buf.cur
  let m := s.lineMap p.line
  m.toDisplay p.col - m.toDisplay (p.col - min s.composition.replaces p.col)

/-- True when the editor takes typed text (`State.editorTakesText`, the same predicate that decides
the exact delete of a replacement), no input of the pixel chrome has the caret and the editor shows
its caret: then `before` gives the text before the caret, and the composition shows in the line. -/
def beforeShown (s : State) (l : Layout) : Bool :=
  s.editorTakesText && (PxChrome.cursor? s l).isNone && (editorCaret? s l).isSome

/-- The caret cell of the editor when the composition shows there: `beforeShown` holds and the
frame's caret is the editor's. -/
def caret? (s : State) (l : Layout) (scr : Screen) : Option (Nat × Nat) := do
  if !beforeShown s l then none
  let rc ← editorCaret? s l
  if scr.cursor != some rc then none
  return rc

/-- The frame `scr` of `s` (the cells of `render`) with the composition of `s` shown at the caret
of the editor. Without a composition, or where it does not show (`caret?`), it is `scr`. -/
def apply (s : State) (l : Layout) (scr : Screen) : Screen :=
  if s.composition.text.isEmpty then scr else
  match caret? s l scr with
  | some (row, col) =>
    splice scr row col (l.text.x + l.text.w) s.composition s.theme.editor.fg
      (min (cutCells s) (col - min col l.text.x))
  | none => scr

/-- Where the candidate window of the input method goes, as `(x, y, w, h)` in window points, in a
frame of the pixel chrome:

* the caret's box of 18 points when an input of the pixel chrome has the caret;
* the terminal's cursor cell when the terminal panel has the focus and shows its cursor;
* else, when the frame `scr` (of `Draw.frame`) has a caret point, one line high: the selected part
  of the composition, or all of it when no part is selected, or the caret's cell without a
  composition.

It is `none` without the pixel chrome or a caret. -/
def rect? (s : State) (l : Layout) (scr : Screen) : Option (Nat × Nat × Nat × Nat) := do
  let g ← s.pxGeom
  if let some (x, y) := PxChrome.cursor? s l then return (x, y, 1, 18)
  let cw := g.cellW
  let h := g.cellH / 100
  if s.focus == .panel && s.panel.tab == .terminal then
    let (row, col) ← Terminal.cursor? s.term (Terminal.bodyRect l)
    let p ← l.px
    let (x, y) := p.cellPt (PxFrame.placeTiles (PxFrame.tiles s l) g.cellH) col row
    return (x, y, max 1 (cw / 100), h)
  let (x, y) ← scr.cursorPt
  let right := l.text.x + l.text.w
  -- the spans of the composition when `apply` showed it (the frame's caret is then at its end)
  let shown : Option (Nat × Nat × Nat) := do
    if s.composition.text.isEmpty || !beforeShown s l then none
    let (row, col) ← editorCaret? s l
    let at0 := col - min (cutCells s) (col - min col l.text.x)
    let sp := spans s.composition (right - min right at0)
    if scr.cursor != some (row, at0 + sp.2.2) then none
    return sp
  let some (n, a, b) := shown | return (x, y, max 1 (cw / 100), h)
  -- the caret point is at `b` cells; the rectangle starts at `a` (all of the text: at 0)
  let (lo, hi) := if b > a then (a, b) else (0, n)
  return (x - min x ((b - lo) * cw / 100), y, max 1 ((hi - lo) * cw / 100), h)

/-- The most code points before the caret that `before` gives. -/
def beforeMax : Nat := 64

/-- The text of the editor's caret line before the caret, at most `beforeMax` code points, where
`beforeShown` holds; else the empty text. The input method reads it (macOS press-and-hold replaces
the character before the caret). The work is linear in `beforeMax`, and on a line that is not
ASCII also in the walk from the buffer's last cut (`Text.window`); `beforeMemo` spares that walk
from frame to frame. -/
def before (s : State) (l : Layout) : String :=
  if !beforeShown s l then "" else
  let p := s.buf.cur
  let n := min p.col beforeMax
  Ideil.Core.Text.window (s.buf.getLine p.line) (p.col - n) n s.buf.hint

/-- True for an event after which the GUI sends the text before the caret (`before`) to the native
view again, also when the text did not change: typed text (a line break and a tab typed outside a
key event too), a replacement and a composition (also its end). The view adds typed text to its
copy of the text before the caret, also text that the editor does not use (a key that ends a
pending chord without a command). The text from Lean
replaces that copy. The view deletes only text that Lean sent, so it deletes only text that is in
the document. -/
def refreshes : Event → Bool
  | .key (.char _) _ | .replace _ | .compose _ | .typedBreak | .typedTab => true
  | _ => false

/-- True for an event that one of the native view's text messages gives: a typed code point (one
character word), a line break or a tab typed outside a key event (one character word of U+000A or
U+0009) and a replacement (one erase word). The view counts the messages that it sends in the same
unit (`c/ideil_native_doc.m`). -/
def isTextMessage : Event → Bool
  | .key (.char _) _ | .replace _ | .typedBreak | .typedTab => true
  | _ => false

/-- True when the editor took the text of event `e`, which changed the state `s` to `s'`. The
editor takes typed text in `s` (`State.editorTakesText`), the same tab is active in `s'`, and the
caret (`Buffer.cur`, as `State.replaceBefore` reads it) stays on its line:

* for the typed code point `c`, the caret is one code point further, and the line has the bytes of
  `c` more;
* for a replacement of `k` code points, the caret is `k` code points back;
* for a typed line break, without a selection in `s`, the caret is on the next line and the buffer
  has one line more (the new line's indent is the editor's: the view knows it only from Lean's
  next text);
* for a typed tab, without a selection in `s`, the caret is further on its line, and the line has
  one byte more for each column that the caret moved (spaces or a tab character).

A key that ends a pending chord without a command, and text that goes to the find widget, to an
input of the pixel chrome or to the terminal, give false. So do typed text over a selection (more
than its own code point changes) and a replacement that also removes a selection. After a false
result the view takes no replacement range until the next plain commit (`c/ideil_native_doc.m`): a
false result for text that went in costs only that refusal. The work is constant: it reads the
caret and the byte size of one line. -/
def tookText (s s' : State) : Event → Bool
  | .key (.char c) _ =>
    let p := s.buf.cur
    let q := s'.buf.cur
    s.editorTakesText && s'.active == s.active && q.line == p.line && q.col == p.col + 1 &&
      (s'.buf.getLine p.line).utf8ByteSize == (s.buf.getLine p.line).utf8ByteSize + c.utf8Size
  | .replace k =>
    let p := s.buf.cur
    let q := s'.buf.cur
    s.editorTakesText && s'.active == s.active && q.line == p.line && q.col + k == p.col
  | .typedBreak =>
    let p := s.buf.cur
    let q := s'.buf.cur
    s.editorTakesText && s'.active == s.active && s.selection?.isNone && q.line == p.line + 1 &&
      s'.buf.lineCount == s.buf.lineCount + 1
  | .typedTab =>
    let p := s.buf.cur
    let q := s'.buf.cur
    s.editorTakesText && s'.active == s.active && s.selection?.isNone && q.line == p.line &&
      p.col < q.col &&
      (s'.buf.getLine p.line).utf8ByteSize == (s.buf.getLine p.line).utf8ByteSize + (q.col - p.col)
  | _ => false

/-- The caret as the native view's count sees it: the active tab, the cursor (`Buffer.cursor`, not
clamped) and the cursor's line. -/
abbrev Caret := Nat × Ideil.Core.Pos × String

/-- The caret of `s` (`Caret`). The work is constant. -/
def caretOf (s : State) : Caret :=
  let p := s.buf.cursor
  (s.active, p, s.buf.getLine p.line)

/-- True when the caret `c'` is not the caret `c`: another active tab, another cursor, or the
cursor's line is not the same object (`Ideil.Core.samePtr`: an edit of that line, a reload, another
editor group; a copy of the same text counts as another line). A false result says that the text
before the caret did not change; a true result where it did not costs only a refused range. The
work is constant. -/
def movedCaret (c c' : Caret) : Bool :=
  c'.1 != c.1 || c'.2.1 != c.2.1 || !Ideil.Core.samePtr c.2.2 c'.2.2

/-- The count that the GUI sends the native view with the text before the caret: the view's text
messages that the editor took (`taken`, `Shell.imeTaken`) less the moves of the caret, or changes of
its line, that no such message made (`moved`, `Shell.imeMoved`), modulo 2³². The view takes the
difference of its own count and this one; when it grew since Lean's last text, the view takes no
replacement range until a plain commit (`c/ideil_native_doc.m`). So a range that the input method
took at one caret erases nothing at another. -/
def count (taken moved : Nat) : Nat := (taken.toUInt32 - moved.toUInt32).toNat

/-- What the GUI gives the native view after a frame, from the candidate window's place `rect`
(`rect?`), the text before the caret `before`, whether the editor has that text `shown`
(`beforeShown`), what it gave last `last` (`Shell.shownIme`) and whether a push is due `due`
(`Shell.imeDue`): the place and the text to give, and whether this counts as a move of the caret
(`Shell.imeMoved`). It is `none` when the GUI gives nothing.

* With a place: the place and `before`, when they changed or a push is due. Where the editor does
  not have the caret (`shown` false, so `before` is empty), it counts as a move.
* Without a place (the caret out of the view, on a row shown in part, under a menu): when a push
  is due, the last place and the empty text, counted as a move. Thus the view gets the count at
  once, and its copy names no text, so a range erases nothing.

So the view's copy is either Lean's text before the caret, with the caret moved since the last
plain commit by the view's own taken messages alone, or the empty text. A copy that comes back from
the empty text grows at its start; the move counted with the empty text makes the view refuse
ranges until a plain commit, so a range that the input method took before covers less, never more.
The work is constant. -/
def push? (rect : Option (Nat × Nat × Nat × Nat)) (before : String) (shown : Bool)
    (last : Option (Nat × Nat × Nat × Nat × String)) (due : Bool) :
    Option ((Nat × Nat × Nat × Nat × String) × Bool) :=
  match rect with
  | some (x, y, w, h) =>
    let v := (x, y, w, h, before)
    if some v != last || due then some (v, !shown) else none
  | none =>
    if !due then none else
    let (x, y, w, h, _) := last.getD (0, 0, 1, 1, "")
    some ((x, y, w, h, ""), true)

/-- `before`, with the memo `memo` of an earlier call: the caret's line and column, the text of
that line, and the text before the caret. Where `beforeShown` holds, the caret is at the memo's
place and its line is the memo's object (`Ideil.Core.samePtr`), the result is the memo's text; else
it is `before`. The result is the same as `before` in each case, and the memo for the next call
comes with it. Thus the frames after the first cost no walk along a long line while the caret and
its line do not change. -/
def beforeMemo (s : State) (l : Layout) (memo : Option (Nat × Nat × String × String)) :
    String × Option (Nat × Nat × String × String) :=
  if !beforeShown s l then ("", memo) else
  let p := s.buf.cur
  let line := s.buf.getLine p.line
  let fresh := fun (_ : Unit) => let b := before s l; (b, some (p.line, p.col, line, b))
  match memo with
  | some (r, c, t, b) =>
    if r == p.line && c == p.col && Ideil.Core.samePtr t line then (b, memo)
    else fresh ()
  | none => fresh ()

end Ideil.UI.Composition
