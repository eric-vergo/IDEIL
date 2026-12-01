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

`F4` / `Ctrl-K Ctrl-I` (and, in the GUI, the mouse resting on an identifier) ask the engine for
the hover at a position; the answer is shown as a box of up to `maxRows` rows × `maxCols`
columns below the anchor's row, or above it when there is no room below. The signature comes
first (one row per line, wrapped), then the docstring (wrapped). The box closes on any key,
edit, movement or mouse press (`Ideil/UI/RunNav.lean`). The wheel scrolls a box whose text was
cut (`HoverState.all`); a `Go to Definition` link row ends the box when the definition is known.

`Hover.place` is also used by the completion popup (`Ideil/UI/Completion.lean`).
-/

namespace Ideil.UI

open Ideil.Core

/-- Hover answer, UI side (`Ideil.Engine.HoverInfo` converted by the bridge). -/
structure UIHover where
  /-- The signature (code), possibly several lines. -/
  signature : String
  /-- The docstring, Markdown; `""` when there is none. -/
  doc : String
deriving Repr, BEq, Inhabited

/-- An open hover box. -/
structure HoverState where
  /-- Rows of the box (already wrapped and cut to `Hover.maxRows`). -/
  lines : Array String
  /-- How many of the first rows are the signature (drawn bold). -/
  sigRows : Nat := 0
  /-- Buffer position the box hangs from. -/
  anchor : Pos
  /-- Opened by the mouse resting (GUI): closes when the mouse moves. -/
  byMouse : Bool := false
  /-- A goal-term hover hangs from infoview row `r` (`render` indexing), cell column `c`
  of the pane, instead of `anchor`. -/
  infoAt? : Option (Nat × Nat) := none
  /-- The docstring (Markdown) the rows below `sigRows` were rendered from;
  `View.drawHover` styles them with `Markdown.render`. -/
  doc : String := ""
  /-- Every row (not cut to `Hover.maxRows`); the wheel scrolls `scroll` through them
  (`HoverState.visible`). -/
  all : Array String := #[]
  /-- The first row of `all` shown (0: `lines` as cut). -/
  scroll : Nat := 0
  /-- (GUI) The pixel hover's contents scrolled by this many points: the wheel with pixel chrome
  moves it (`scrollByPt`), as VS Code's hover scrolls by pixels; 0 at rest. -/
  scrollPt : Nat := 0
  /-- (GUI) The largest `scrollPt`: the pixel contents' height less the view's, set by the GUI
  shell before a wheel event over the box (`PxHover.wheelEvents`). -/
  maxPt : Nat := 0
  /-- The `Go to Definition` link row's target when it is a known location (goal-term
  hovers). -/
  defOf? : Option UILocation := none
  /-- The link row runs the definition request at `anchor` in this file. -/
  gotoAnchor : Bool := false
  /-- The signature as answered (unwrapped): the pixel hover lays it out itself. -/
  sig : String := ""
deriving Repr, BEq, Inhabited

namespace HoverState

/-- Whether the link row is shown. -/
def hasLink (h : HoverState) : Bool := h.defOf?.isSome || h.gotoAnchor

/-- The rows shown: `lines` (with its `…`) unscrolled, else the window of `all` at `scroll`. -/
def visible (h : HoverState) : Array String :=
  if h.scroll == 0 || h.all.size ≤ h.lines.size then h.lines
  else h.all.extract h.scroll (h.scroll + h.lines.size)

/-- The largest useful scroll. -/
def maxScroll (h : HoverState) : Nat := h.all.size - min h.all.size h.lines.size

/-- Scroll by `d` rows (the wheel), clamped. -/
def scrollBy (h : HoverState) (d : Int) : HoverState :=
  { h with scroll := min h.maxScroll (Int.toNat (Int.ofNat h.scroll + d)) }

/-- Scroll the pixel contents by `d` points (the wheel with pixel chrome), clamped to
`[0, maxPt]`. -/
def scrollByPt (h : HoverState) (d : Int) : HoverState :=
  { h with scrollPt := min h.maxPt (Int.toNat (Int.ofNat h.scrollPt + d)) }

/-- The text of the link row. -/
def linkText : String := "Go to Definition"

end HoverState

namespace Hover

/-- The most rows a box shows at once. -/
def maxRows : Nat := 8
/-- The widest a box gets, in cells (the text is 2 narrower). -/
def maxCols : Nat := 60

/-- The box rows for `h`, text at most `w` columns wide: the signature lines, then the
docstring's paragraphs, each wrapped; at most `maxRows` rows (the last one ends in `…` when
something was cut). A line longer than the editor draws is cut there with `…`
(`Ideil.Core.Text.cutLongLines`), so a hover quoting a very long line lays out what one of
`Ideil.Core.Text.renderLimit` codepoints lays out. Returns the rows and how many belong to the
signature. -/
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

/-- `layoutAll` cut to `maxRows` rows, the last one ending in `…` when rows were cut; the rows and
how many of them belong to the signature. -/
def layoutLines (h : UIHover) (w : Nat := maxCols - 2) : Array String × Nat :=
  let w := max w 4
  let (all, nsig) := layoutAll h w
  if all.size ≤ maxRows then (all, nsig) else
  let cut := all.extract 0 maxRows
  let last := cut[maxRows - 1]!
  let last := if last.length + 1 > w then String.ofList (last.toList.take (w - 1)) else last
  (cut.set! (maxRows - 1) (last ++ "…"), min nsig maxRows)

/-- The box for the answer `h` hanging from `anchor`. `paneW` is the width of the pane the box
goes in (the text area): the rows wrap so the box fits in it instead of being cut at its edge. -/
def ofAnswer (h : UIHover) (anchor : Pos) (byMouse : Bool := false) (paneW : Nat := maxCols) :
    HoverState :=
  let (lines, sigRows) := layoutLines h (min maxCols paneW - 2)
  let (all, _) := layoutAll h (min maxCols paneW - 2)  -- the wheel scrolls through them
  { lines, sigRows, anchor, byMouse, doc := h.doc.trimAscii.toString, all,
    sig := h.signature.trimAscii.toString }

/-- Where a `w × h` box anchored at screen cell (`ax`, `ay`) goes inside the text area `t`:
below the anchor's row when it fits there, else above it when that has more room, else below
(cut). The box is moved left so it stays inside `t`. -/
def place (t : Rect) (ax ay w h : Nat) : Rect :=
  if t.isEmpty || ay < t.y || ay ≥ t.y + t.h then {} else
  let w := min (max w 1) t.w
  let x := min (max ax t.x) (t.x + t.w - w)
  let below := t.y + t.h - (ay + 1)
  let above := ay - t.y
  if h ≤ below || below ≥ above then ⟨x, ay + 1, w, min h below⟩
  else ⟨x, ay - min h above, w, min h above⟩

/-- Box width for the rows: the longest row plus one column of padding on each side. -/
def boxWidth (lines : Array String) : Nat :=
  min maxCols (lines.foldl (fun m l => max m (Ideil.Term.listWidth l.toList)) 0 + 2)

end Hover

end Ideil.UI
