/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPrompt
import Ideil.UI.Codicon
import Ideil.UI.VM.Types
import Ideil.Core.Color
import Ideil.UI.State.Layout

/-!
# The restricted-mode banner in pixels

The banner part of VS Code (26 points under the title bar, across the window: `PxLayout.banner`),
for the workspace trust of IDEiL (`Ideil.UI.Banner`):

* at the left, the `shield` codicon and the notice in 12 point text;
* at the right, a **Trust…** button and the `×` (`close`).

The colors are the banner colors of VS Code, the `banner` and `bannerIcon` slots of the theme
(`banner.background`, `banner.foreground`, `banner.iconForeground`). Their defaults follow the
active selection of the list (`list.activeSelectionBackground`, `list.activeSelectionForeground`).
This is the pair that the Check page of the theme designer measures for that slot (`colors`).

Each control stands for its cells of the banner row (`Banner.cols`). Thus the cell rule
(`State.trustBannerMouse`) handles a press in both front ends. The rest of the band stands for no
control. The controls are named targets: `banner.trust` and `banner.close`.
-/

namespace Ideil.UI.PxTrust

open Ideil.Term

/-- The code point of the `shield` codicon. -/
def cpShield : Nat := Codicon.cp "shield"
/-- The code point of the `close` codicon. -/
def cpClose : Nat := Codicon.cp "close"

/-- A banner control. -/
abbrev Target := Banner.Hit

instance : VM.Named Target where
  name
    | .trust => "banner.trust" | .close => "banner.close"

/-- The cell of the banner row that a control stands for. -/
def cellOf (l : Layout) : Target → Nat × Nat
  | .trust => let (tx, _, _) := Banner.cols l.banner; (tx, l.banner.y)
  | .close => let (_, _, cx) := Banner.cols l.banner; (cx, l.banner.y)

/-- The background and foreground of the banner in theme `th` (`Banner.colors`). This is the
`banner` slot, whose defaults are the colors of the active selection of the list, with the readable
fallback. -/
def colors (th : Theme) : Color × Color := Banner.colors th

/-- The width of the **Trust…** button in points, for metrics `m`. -/
def trustW (m : UiMetrics) : Nat := m.widthPt 12 400 Banner.trustLabel + 16

/-- The boxes of the controls (`none` without the banner): (**Trust…**, `×`). -/
def boxes (s : State) (l : Layout := layout s) : Option (PxRect × PxRect) := do
  let p ← l.px
  if p.banner.isEmpty then none
  let b := p.banner
  let r := b.x + b.w
  let close : PxRect := ⟨r - min r 30, b.y + (b.h - min b.h 22) / 2, 22, 22⟩
  let w := trustW s.uiMetrics
  let trust : PxRect := ⟨close.x - min close.x (w + 12), b.y + (b.h - min b.h 20) / 2, w, 20⟩
  return (trust, close)

/-- The hit rectangles of the banner. -/
def hits (s : State) (l : Layout := layout s) : VM.Hits Target :=
  match boxes s l with
  | some (t, c) => #[(.trust, t), (.close, c)]
  | none => #[]

/-- The layer of the banner in the GUI hit map. A control stands for its cell of the banner row, and
the rest of the band stands for no cell. The value is `none` without the banner. -/
def layer (s : State) (l : Layout := layout s) : Option VM.Layer := do
  let p ← l.px
  if p.banner.isEmpty then none
  return VM.Layer.ofHits .title p.banner (hits s l) fun k => let (c, r) := cellOf l k; .cell c r

/-- The painter of the banner, in points. Empty without the banner. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  let some (tb, cb) := boxes s l | return #[]
  let b := p.banner
  let m := s.uiMetrics
  let th := s.theme
  let (bg, fg) := colors th
  let mut out : Array ChromeOp := #[.rect b.x b.y b.w b.h bg]
  let ty := b.y + (b.h - min b.h (m.lineBox 12)) / 2
  let mut x := b.x + 12
  if m.icons then
    out := out.push (.icon cpShield x (b.y + (b.h - min b.h 16) / 2) 16 (Banner.iconColor th))
    x := x + 22
  let room := tb.x - min tb.x (x + 12)
  let txt := m.ellipsize 12 400 (Banner.text s.trust.bannerSubjects) room
  out := out.push (.text x ty txt 12 fg)
  let hov (r : PxRect) := s.hoverPt.any fun (hx, hy) => r.contains hx hy
  out := out.push (.stroke tb.x tb.y tb.w tb.h fg 1 VsM.radiusSmall)
  if hov tb then out := out.push (.rect tb.x tb.y tb.w tb.h fg VsM.radiusSmall 40)
  out := out.push
    (.text (tb.x + (tb.w - min tb.w (m.widthPt 12 400 Banner.trustLabel)) / 2)
      (tb.y + (tb.h - min tb.h (m.lineBox 12)) / 2) Banner.trustLabel 12 fg)
  if hov cb then out := out.push (.rect cb.x cb.y cb.w cb.h fg VsM.radiusSmall 40)
  if m.icons then out := out.push (.icon cpClose (cb.x + 3) (cb.y + 3) 16 fg)
  else out := out.push (.text (cb.x + 6) (cb.y + 3) "×" 12 fg)
  return out

/-- The named targets in points: `banner.trust` and `banner.close`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := (hits s l).named

end Ideil.UI.PxTrust
