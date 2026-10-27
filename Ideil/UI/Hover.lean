import Ideil.Core.Buffer
import Ideil.UI.Layout
import Ideil.UI.Infoview
import Ideil.UI.Markdown

/-!
# Hover peek (WP2-P7)

`F4` / `Ctrl-K Ctrl-I` (and, in the GUI, the mouse resting on an identifier) ask the engine for
the hover at a position; the answer is shown as a box of up to `maxRows` rows × `maxCols`
columns below the anchor's row, or above it when there is no room below. The signature comes
first (one row per line, wrapped), then the docstring (wrapped). The box closes on any key,
edit, movement or mouse press (`Ideil/UI/RunNav.lean`).

`Hover.place` is also used by the completion popup (`Ideil/UI/Completion.lean`).
-/

namespace Ideil.UI

open Ideil.Core

/-- Hover answer, UI side (`Ideil.Engine.HoverInfo` converted by the bridge). -/
structure UIHover where
  signature : String
  doc : String
deriving Repr, BEq, Inhabited

structure HoverState where
  /-- Rows of the box (already wrapped and cut to `Hover.maxRows`). -/
  lines : Array String
  /-- How many of the first rows are the signature (drawn bold). -/
  sigRows : Nat := 0
  /-- Buffer position the box hangs from. -/
  anchor : Pos
  /-- Opened by the mouse resting (GUI): closes when the mouse moves. -/
  byMouse : Bool := false
  /-- E2b: a goal-term hover hangs from infoview row `r` (`render` indexing), cell column `c`
  of the pane, instead of `anchor`. -/
  infoAt? : Option (Nat × Nat) := none
  /-- Round 4 C2: the docstring (Markdown) the rows below `sigRows` were rendered from;
  `View.drawHover` styles them with `Markdown.render`. -/
  doc : String := ""
deriving Repr, BEq, Inhabited

namespace Hover

def maxRows : Nat := 8
def maxCols : Nat := 60

/-- F-V (QA6-523): markdown backslash escapes in a docstring (`\(`, `\)`, `\[`, `\]`, `\*`, …,
which Lean adds to Verso docstrings) shown as the character itself; inside a code span
(between backticks) they stay, as markdown keeps them there. -/
def unescapeMd (t : String) : String := Id.run do
  let cs := t.toList.toArray
  let mut out : Array Char := #[]
  let mut code := false
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '`' then
      code := !code
      out := out.push c
      i := i + 1
    else if c == '\\' && !code && i + 1 < cs.size &&
        "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~".toList.contains cs[i+1]! then
      out := out.push cs[i+1]!
      i := i + 2
    else
      out := out.push c
      i := i + 1
  return String.ofList out.toList

/-- The box rows for `h`, text at most `w` columns wide: the signature lines, then the
docstring's paragraphs, each wrapped; at most `maxRows` rows (the last one ends in `…` when
something was cut). Returns the rows and how many belong to the signature. -/
def layoutLines (h : UIHover) (w : Nat := maxCols - 2) : Array String × Nat :=
  let w := max w 4
  let wrap (t : String) : Array String :=
    (t.splitOn "\n").toArray.foldl (init := #[]) fun acc l =>
      acc ++ (if l.isEmpty then #[""] else wrapLine w l)
  let sig := if h.signature.trimAscii.isEmpty then #[] else wrap h.signature.trimAscii.toString
  -- round 4 C2: the docstring as rendered Markdown (code spans without backticks, `**`/`*`
  -- dropped, bullets, blank rows between blocks); the tokenizer drops backslash escapes
  let doc := if h.doc.trimAscii.isEmpty then #[] else Markdown.renderPlain h.doc.trimAscii.toString w
  let all := sig ++ doc
  if all.size ≤ maxRows then (all, sig.size) else
  let cut := all.extract 0 maxRows
  let last := cut[maxRows - 1]!
  let last := if last.length + 1 > w then String.ofList (last.toList.take (w - 1)) else last
  (cut.set! (maxRows - 1) (last ++ "…"), min sig.size maxRows)

/-- F-4 (QA6-417): `paneW` is the width of the pane the box goes in (the text area): the rows
wrap so the box fits in it instead of being cut at its edge. -/
def ofAnswer (h : UIHover) (anchor : Pos) (byMouse : Bool := false) (paneW : Nat := maxCols) : HoverState :=
  let (lines, sigRows) := layoutLines h (min maxCols paneW - 2)
  { lines, sigRows, anchor, byMouse, doc := h.doc.trimAscii.toString }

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
