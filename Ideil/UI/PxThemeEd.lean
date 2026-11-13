/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon

/-!
# The theme designer on the pixel layer

The theme designer is drawn in cells (`Ideil/UI/ThemeEditor.lean`) in every front end; this
painter adds nothing over it yet, so presses, the wheel and the pointing hand follow the cell rules
(`ThemeEditor.clickable`). What it keeps is the button style the other pixel painters share
(`button`: VS Code's primary and secondary buttons), used by the colour picker and the infoview.
-/

namespace Ideil.UI.PxThemeEd

open Ideil.Term

/-- The height of a list row of the designer in points (the wheel's unit over its list). -/
def rowH : Nat := 22

/-- The designer's geometry in points (none yet: the designer is its cells). -/
structure Geo where
  /-- The list's rectangle in points. -/
  box : PxRect
deriving Inhabited

/-- The designer's geometry in points; `none`: the designer is drawn in cells. -/
def geo? (_s : State) (_l : Layout := layout _s) : Option Geo := none

/-- The ops of a button in `r` labelled `t` in points: `primary` the primary style, else
secondary; `dim` greys it, `on` marks a set flag, `size` is the text size. -/
def button (s : State) (r : PxRect) (t : String) (primary : Bool) (size : Nat := 13)
    (dim : Bool := false) (on : Bool := false) : Array ChromeOp :=
  let th := s.theme
  let m := s.uiMetrics
  let hov := s.hoverPt.any fun (x, y) => r.contains x y
  let (bg, fg) := if primary then
    (if hov then
      s.theme.bgOr .buttonHoverBg (s.theme.bgOr .button th.accent.fg) else
        s.theme.bgOr .button th.accent.fg, s.theme.fgOr .button (.rgb 255 255 255))
    else
      (if hov then
        s.theme.bgOr .toolbarHoverBg th.editor.bg else
          s.theme.bgOr .buttonSecondary th.editor.bg,
            if dim then th.dim.fg else s.theme.fgOr .buttonSecondary th.editor.fg)
  let border := if primary then
    s.theme.bgOr .button th.accent.fg else if on then
      s.theme.fgOr .focusBorder th.accent.fg else s.theme.fgOr .buttonBorder th.borderLine
  #[.rect r.x r.y r.w r.h bg 4, .stroke r.x r.y r.w r.h border 1 4,
    .text
      (r.x +
        (r.w -
          min r.w
          (m.widthPt size
            (if on then
              700 else
                400) t)) / 2) (r.y + (r.h - min r.h (m.lineBox size)) / 2) t size fg
                  (if on then 700 else 400)]

/-- The designer's ops in points: none (the designer is its cells). -/
def ops (_s : State) (_l : Layout := layout _s) : Array ChromeOp := #[]

/-- The cell a point on the designer stands for: none (its cells take the presses). -/
def cellAt? (_s : State) (_x _y : Nat) (_l : Layout := layout _s) (_G? : Option Geo := none) :
    Option (Nat × Nat) := none

/-- The designer's named targets in points: none yet. -/
def targets (_s : State) (_l : Layout := layout _s) : Array (String × PxRect) := #[]

end Ideil.UI.PxThemeEd
