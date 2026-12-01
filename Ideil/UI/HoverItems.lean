/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TexMath
import Ideil.UI.Theme
import Ideil.UI.UiText
import Ideil.Core.LineDiff

/-!
# The laid-out contents of the pixel hover

This module holds these parts:

* the elements of the contents of the pixel hover (`Item`);
* the flow that places them (`Flow`), in content coordinates (x from the left padding, y from the
  top padding, points);
* the key of the laid-out contents that the state keeps (`FlowKey`, `State.hoverFlow`).

The hover is laid out when it opens, or when its contents, width, theme, fonts or the drawing of
its formulas change. It is not laid out on each frame. `Ideil.UI.HoverFlow` lays the contents out,
and `Ideil.UI.PxHover` draws them.
-/

namespace Ideil.UI.PxHover

open Ideil.Term

/-- One painted element of the contents of the hover, in content coordinates (points). -/
inductive Item where
  /-- Text at the top-left of its line. A `weight` ≥ `PxHover.mono` means the editor font. -/
  | text (x y : Nat) (t : String) (size : Nat) (color : Color) (weight : Nat := 400)
  /-- A filled rectangle at (`x`, `y`) of size `w × h` with the corner `radius` (points). -/
  | rect (x y w h : Nat) (color : Color) (radius : Nat := 0)
  /-- A separator across the widget at `y`. -/
  | rule (y : Nat)
  /-- A formula that LeAnTeX laid out (`z`), with its baseline origin at (`x`, `y`) hundredths of a
  point. `center` means a display formula, centered in the width of the contents when drawn. -/
  | formula (x y : Nat) (z : TexMath.Sized) (center : Bool := false)
deriving Inhabited

/-- The contents laid out until now: the items, the top of the next block and the widest line. -/
structure Flow where
  /-- The placed items. -/
  items : Array Item := #[]
  /-- Where the next block starts. -/
  y : Nat := 0
  /-- The widest line placed. -/
  w : Nat := 0
  /-- True if a block was placed (the next block gets `blockGap` above it). -/
  any : Bool := false
deriving Inhabited

/-- What the laid-out contents of the hover depend on:

* the answer and its rows;
* the width;
* the theme and the UI fonts (the objects themselves: a change makes new ones);
* the geometry of the editor font;
* the drawing of the formulas (`State.mathSig`). -/
structure FlowKey where
  /-- The signature as answered. -/
  sig : String
  /-- The docstring. -/
  doc : String
  /-- The rows of the box. -/
  all : Array String
  /-- The number of rows in `all` that are of the signature. -/
  sigRows : Nat
  /-- The width of the contents (points). -/
  width : Nat
  /-- The theme. -/
  theme : Theme
  /-- The metrics of the UI fonts. -/
  metrics : UiMetrics
  /-- The size, cell width and cell height of the editor font, and the backing scale. -/
  geom : Nat × Nat × Nat × Nat
  /-- The drawing of the formulas. -/
  mathSig : UInt64
deriving Inhabited

/-- True if the two keys describe the same contents. -/
def FlowKey.fits (a b : FlowKey) : Bool :=
  a.width == b.width && a.sigRows == b.sigRows && a.geom == b.geom && a.mathSig == b.mathSig &&
    Ideil.Core.samePtr a.theme b.theme && Ideil.Core.samePtr a.metrics b.metrics &&
    a.sig == b.sig && a.doc == b.doc && Ideil.Core.sameOrEq a.all b.all

end Ideil.UI.PxHover
