/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.UI.Layout.Cells
import Ideil.UI.Infoview
import Ideil.UI.Markdown
import Ideil.UI.Nav  -- `UILocation`
import Ideil.UI.Nav

/-!
# Hover peek

`F4` or `Ctrl-K Ctrl-I` asks the engine for the hover at a position. In the GUI, the mouse at rest
on an identifier also asks. IDEiL shows the answer as a box of up to `maxRows` rows × `maxCols`
columns below the row of the anchor. When there is no space below, the box is above that row. The
signature comes first (one row for each line, wrapped), then the docstring (wrapped).

The box closes on each key, edit, movement or mouse press (`Ideil/UI/RunNav.lean`). The wheel
scrolls a box whose text was cut (`HoverState.all`). A `Go to Definition` link row ends the box
when the definition is known.

The completion popup (`Ideil/UI/Completion.lean`) also uses `Hover.place`.
-/

namespace Ideil.UI

open Ideil.Core

/-- The hover answer, UI side (`Ideil.Engine.HoverInfo` converted by the bridge). -/
structure UIHover where
  /-- The signature (code). It can have more than one line. -/
  signature : String
  /-- The docstring, in Markdown. It is `""` when there is none. -/
  doc : String
deriving Repr, BEq, Inhabited

/-- An open hover box. -/
structure HoverState where
  /-- The rows of the box (already wrapped and cut to `Hover.maxRows`). -/
  lines : Array String
  /-- The number of first rows that are the signature (drawn bold). -/
  sigRows : Nat := 0
  /-- The buffer position that the box hangs from. -/
  anchor : Pos
  /-- True if the mouse at rest opened the hover (GUI). Then it closes when the mouse moves. -/
  byMouse : Bool := false
  /-- A goal-term hover hangs from infoview row `r` (`render` indexing), cell column `c` of the
  pane, instead of `anchor`. -/
  infoAt? : Option (Nat × Nat) := none
  /-- The docstring (Markdown) from which the rows below `sigRows` were rendered. `View.drawHover`
  styles them with `Markdown.render`. -/
  doc : String := ""
  /-- Each row (not cut to `Hover.maxRows`). The wheel scrolls `scroll` through them
  (`HoverState.visible`). -/
  all : Array String := #[]
  /-- The first row of `all` shown (0: `lines` as cut). -/
  scroll : Nat := 0
  /-- (GUI) The contents of the pixel hover are scrolled by this number of points. The wheel with
  pixel chrome moves it (`scrollByPt`), as the hover of VS Code scrolls by pixels. It is 0 at rest.
  -/
  scrollPt : Nat := 0
  /-- (GUI) The largest `scrollPt`: the height of the pixel contents minus the height of the view.
  The GUI shell sets it before a wheel event over the box (`PxHover.wheelEvents`). -/
  maxPt : Nat := 0
  /-- The target of the `Go to Definition` link row when it is a known location (goal-term hovers).
  -/
  defOf? : Option UILocation := none
  /-- True if the link row runs the definition request at `anchor` in this file. -/
  gotoAnchor : Bool := false
  /-- The signature as answered (not wrapped). The pixel hover lays it out itself. -/
  sig : String := ""
deriving Repr, BEq, Inhabited

namespace HoverState

/-- True if the link row is shown. -/
def hasLink (h : HoverState) : Bool := h.defOf?.isSome || h.gotoAnchor

/-- The rows shown: `lines` (with its `…`) when not scrolled, else the window of `all` at `scroll`.
-/
def visible (h : HoverState) : Array String :=
  if h.scroll == 0 || h.all.size ≤ h.lines.size then h.lines
  else h.all.extract h.scroll (h.scroll + h.lines.size)

/-- The largest useful scroll. -/
def maxScroll (h : HoverState) : Nat := h.all.size - min h.all.size h.lines.size

/-- Scrolls by `d` rows (the wheel), clamped. -/
def scrollBy (h : HoverState) (d : Int) : HoverState :=
  { h with scroll := min h.maxScroll (Int.toNat (Int.ofNat h.scroll + d)) }

/-- Scrolls the pixel contents by `d` points (the wheel with pixel chrome), clamped to
`[0, maxPt]`. -/
def scrollByPt (h : HoverState) (d : Int) : HoverState :=
  { h with scrollPt := min h.maxPt (Int.toNat (Int.ofNat h.scrollPt + d)) }

/-- The text of the link row. -/
def linkText : String := "Go to Definition"

end HoverState

namespace Hover

/-- The maximum number of rows that a box shows at one time. -/
def maxRows : Nat := 8
/-- The maximum width of a box, in cells (the text is 2 narrower). -/
def maxCols : Nat := 60

/-- The box rows for `h`, with text at most `w` columns wide. They are the signature lines, then
the paragraphs of the docstring, each wrapped. There are at most `maxRows` rows, and the last one
ends in `…` when something was cut. A line longer than the editor draws is cut there with `…`
(`Ideil.Core.Text.cutLongLines`). Thus a hover that quotes a very long line lays out what a line of
`Ideil.Core.Text.renderLimit` codepoints lays out. It returns the rows and the number of rows of
the signature. -/
def layoutAll (h : UIHover) (w : Nat := maxCols - 2) : Array String × Nat :=
  let w := max w 4
  -- a line longer than the editor draws is cut there (`Ideil.Core.Text.cutLongLines`)
  let h := { h with signature := Ideil.Core.Text.cutLongLines h.signature,
                    doc := Ideil.Core.Text.cutLongLines h.doc }
  let wrap (t : String) : Array String :=
    (t.splitOn "\n").toArray.foldl (init := #[]) fun acc l =>
      acc ++ (if l.isEmpty then #[""] else wrapLine w l)
  let sig := if h.signature.trimAscii.isEmpty then #[] else wrap h.signature.trimAscii.toString
  -- the docstring as rendered Markdown (code spans without backticks, `**`/`*`
  -- dropped, bullets, blank rows between blocks); the tokenizer drops backslash escapes
  let doc :=
    if h.doc.trimAscii.isEmpty then #[] else Markdown.renderPlain h.doc.trimAscii.toString w
  (sig ++ doc, sig.size)

/-- `layoutAll` cut to `maxRows` rows, with the last row that ends in `…` when rows were cut. It
gives the rows and the number of rows of the signature. -/
def layoutLines (h : UIHover) (w : Nat := maxCols - 2) : Array String × Nat :=
  let w := max w 4
  let (all, nsig) := layoutAll h w
  if all.size ≤ maxRows then (all, nsig) else
  let cut := all.extract 0 maxRows
  let last := cut[maxRows - 1]!
  let last := if last.length + 1 > w then String.ofList (last.toList.take (w - 1)) else last
  (cut.set! (maxRows - 1) (last ++ "…"), min nsig maxRows)

/-- The box for the answer `h` that hangs from `anchor`. `paneW` is the width of the pane that the
box goes in (the text area). The rows wrap so that the box fits in it, instead of a cut at its
edge. -/
def ofAnswer (h : UIHover) (anchor : Pos) (byMouse : Bool := false) (paneW : Nat := maxCols) :
    HoverState :=
  let (lines, sigRows) := layoutLines h (min maxCols paneW - 2)
  let (all, _) := layoutAll h (min maxCols paneW - 2)  -- the wheel scrolls through them
  { lines, sigRows, anchor, byMouse, doc := h.doc.trimAscii.toString, all,
    sig := h.signature.trimAscii.toString }

/-- Where a `w × h` box anchored at screen cell (`ax`, `ay`) goes in the text area `t`. It goes
below the row of the anchor when it fits there. Else it goes above, when that has more space. Else
it goes below (cut). The box moves left so that it stays in `t`. -/
def place (t : Rect) (ax ay w h : Nat) : Rect :=
  if t.isEmpty || ay < t.y || ay ≥ t.y + t.h then {} else
  let w := min (max w 1) t.w
  let x := min (max ax t.x) (t.x + t.w - w)
  let below := t.y + t.h - (ay + 1)
  let above := ay - t.y
  if h ≤ below || below ≥ above then ⟨x, ay + 1, w, min h below⟩
  else ⟨x, ay - min h above, w, min h above⟩

/-- The box width for the rows: the longest row plus one column of padding on each side. -/
def boxWidth (lines : Array String) : Nat :=
  min maxCols (lines.foldl (fun m l => max m (Ideil.Term.listWidth l.toList)) 0 + 2)

end Hover

end Ideil.UI
