/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPrompt
import Ideil.UI.Codicon
import Ideil.UI.VM.Types
import Ideil.Core.Color

/-!
# The restricted-mode banner in pixels

VS Code's banner part (26 points under the title bar, across the window: `PxLayout.banner`) for
IDEiL's workspace trust (`Ideil.UI.Banner`): the `shield` codicon and the notice at the left in 12
point text, a **Trust…** button and the `×` (`close`) at the right. The colours are VS Code's banner
colours, whose defaults follow the list's active selection (`banner.background` is
`list.activeSelectionBackground`, `banner.foreground` is `list.activeSelectionForeground`): the pair
the theme designer's Check page measures for that slot (`colors`). Each control stands for its cells
of the banner row (`Banner.cols`), so the cell rule (`State.trustBannerMouse`) handles a press in
either front end; the rest of the band stands for no control. The controls are named targets:
`banner.trust`, `banner.close`.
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

/-- The cell of the banner row a control stands for. -/
def cellOf (l : Layout) : Target → Nat × Nat
  | .trust => let (tx, _, _) := Banner.cols l.banner; (tx, l.banner.y)
  | .close => let (_, _, cx) := Banner.cols l.banner; (cx, l.banner.y)

/-- An explicit colour's 8-bit value (`none` for the default and the ANSI colours). -/
private def rgb? : Color → Option Core.Color.Rgb
  | .rgb r g b => some ⟨r, g, b⟩
  | _ => none

/-- The contrast the banner's text needs on its background: WCAG's 4.5:1 for text. -/
def minContrast : Float := 4.5

/-- The banner's background and foreground in theme `th`: the list's active selection, as VS
Code's banner (a theme that leaves that background default gets the accent). The foreground is the
selection's own when it reaches `minContrast` on that background, else white or black, whichever
contrasts more, so the text stays readable in any theme. -/
def colors (th : Theme) : Color × Color :=
  let accent := match th.accent.fg with | .default => th.tabUnderline | c => c
  let bg := th.bgOr .listActiveSel accent
  let fg := th.fgOr .listActiveSel th.editor.fg
  match rgb? bg with
  | none => (bg, fg)
  | some b =>
    if (rgb? fg).any (Core.Color.contrast · b ≥ minContrast) then (bg, fg)
    else if Core.Color.contrast Core.Color.Rgb.white b ≥
        Core.Color.contrast Core.Color.Rgb.black b then
      (bg, .rgb 255 255 255)
    else (bg, .rgb 0 0 0)

/-- The **Trust…** button's width in points for metrics `m`. -/
def trustW (m : UiMetrics) : Nat := m.widthPt 12 400 Banner.trustLabel + 16

/-- The controls' boxes (`none` without the banner): (**Trust…**, `×`). -/
def boxes (s : State) (l : Layout := layout s) : Option (PxRect × PxRect) := do
  let p ← l.px
  if p.banner.isEmpty then none
  let b := p.banner
  let r := b.x + b.w
  let close : PxRect := ⟨r - min r 30, b.y + (b.h - min b.h 22) / 2, 22, 22⟩
  let w := trustW s.uiMetrics
  let trust : PxRect := ⟨close.x - min close.x (w + 12), b.y + (b.h - min b.h 20) / 2, w, 20⟩
  return (trust, close)

/-- The banner's hit rectangles. -/
def hits (s : State) (l : Layout := layout s) : VM.Hits Target :=
  match boxes s l with
  | some (t, c) => #[(.trust, t), (.close, c)]
  | none => #[]

/-- The banner's layer of the GUI hit map: a control stands for its cell of the banner row, the
rest of the band for no cell; `none` without the banner. -/
def layer (s : State) (l : Layout := layout s) : Option VM.Layer := do
  let p ← l.px
  if p.banner.isEmpty then none
  return VM.Layer.ofHits .title p.banner (hits s l) fun k => let (c, r) := cellOf l k; .cell c r

/-- The painter of the banner in points; empty without it. -/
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
    out := out.push (.icon cpShield x (b.y + (b.h - min b.h 16) / 2) 16 fg)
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

/-- The named targets in points: `banner.trust`, `banner.close`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := (hits s l).named

end Ideil.UI.PxTrust
