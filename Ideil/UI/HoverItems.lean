/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TexMath
import Ideil.UI.Theme
import Ideil.UI.UiText
import Ideil.Core.LineDiff

/-!
# The pixel hover's laid-out contents

The elements of the pixel hover's contents (`Item`) and the flow that places them (`Flow`), in
content coordinates (x from the left padding, y from the top padding, points), and the key of the
laid-out contents the state keeps (`FlowKey`, `State.hoverFlow`): the hover is laid out when it
opens or its contents, width, theme, fonts or formulas' drawing change, not on every frame.
`Ideil.UI.HoverFlow` lays the contents out, `Ideil.UI.PxHover` draws them.
-/

namespace Ideil.UI.PxHover

open Ideil.Term

/-- One painted element of the hover's contents, in content coordinates (points). -/
inductive Item where
  /-- Text at its line's top-left; `weight` ≥ `PxHover.mono`: the editor font. -/
  | text (x y : Nat) (t : String) (size : Nat) (color : Color) (weight : Nat := 400)
  /-- A filled rectangle at (`x`, `y`) of size `w × h` with the corner `radius` (points). -/
  | rect (x y w h : Nat) (color : Color) (radius : Nat := 0)
  /-- A separator across the widget at `y`. -/
  | rule (y : Nat)
  /-- A formula LeAnTeX laid out (`z`), its baseline origin at (`x`, `y`) hundredths of a point;
  `center`: a display formula, centred in the contents' width when drawn. -/
  | formula (x y : Nat) (z : TexMath.Sized) (center : Bool := false)
  /-- A formula's bitmap (KaTeX's), its top-left at (`x`, `y`), `w × h` points. -/
  | image (x y : Nat) (key : String) (w h : Nat) (center : Bool := false)
deriving Inhabited

/-- The contents laid out so far: the items, the next block's top and the widest line. -/
structure Flow where
  /-- The placed items. -/
  items : Array Item := #[]
  /-- Where the next block starts. -/
  y : Nat := 0
  /-- The widest line placed. -/
  w : Nat := 0
  /-- A block has been placed (the next one gets `blockGap` above it). -/
  any : Bool := false
  /-- The formulas of the contents (TeX, display), as the shell asks for their bitmaps. -/
  formulas : Array (String × Bool) := #[]
deriving Inhabited

/-- What the hover's laid-out contents depend on: the answer and its rows, the width, the theme
and the UI fonts (the very objects: a change makes new ones), the editor font's geometry and the
formulas' drawing (`State.mathSig`). -/
structure FlowKey where
  /-- The signature as answered. -/
  sig : String
  /-- The docstring. -/
  doc : String
  /-- The box's rows. -/
  all : Array String
  /-- How many of `all` are the signature's. -/
  sigRows : Nat
  /-- The contents' width (points). -/
  width : Nat
  /-- The theme. -/
  theme : Theme
  /-- The UI fonts' metrics. -/
  metrics : UiMetrics
  /-- The editor font's size, cell width and height, the backing scale. -/
  geom : Nat × Nat × Nat × Nat
  /-- The formulas' drawing. -/
  mathSig : UInt64
deriving Inhabited

/-- Whether two keys describe the same contents. -/
def FlowKey.fits (a b : FlowKey) : Bool :=
  a.width == b.width && a.sigRows == b.sigRows && a.geom == b.geom && a.mathSig == b.mathSig &&
    Ideil.Core.samePtr a.theme b.theme && Ideil.Core.samePtr a.metrics b.metrics &&
    a.sig == b.sig && a.doc == b.doc && Ideil.Core.sameOrEq a.all b.all

end Ideil.UI.PxHover
