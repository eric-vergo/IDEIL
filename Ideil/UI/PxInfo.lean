/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxTabs
import Ideil.UI.PxIcons

/-!
# The infoview's header in pixels

In VS Code the Lean infoview is a webview in an editor group of its own: a tab strip with one tab
(`Lean InfoView`). IDEiL's infoview (`docs/decisions/WP5-V3-chrome.md`, "Infoview") gets the same
32 point strip over its columns, its one active tab, the title's position (`File.lean:L:C`, dim)
after it, `(updating…)` while stale, and the title's pin / pause buttons as icon actions at the
right (`pin` / `pinned`, `debug-pause`; on while set). The body keeps its cells (the tile under the
strip); the buttons stand for their title cells (`Infoview.titleButtonAt`).
-/

namespace Ideil.UI.PxInfo

open Ideil.Term

/-- The code point of the `pin` codicon (the pin button while unpinned). -/
def cpPin : Nat := Codicon.cp "pin"
/-- The code point of the `pinned` codicon (the pin button while pinned). -/
def cpPinned : Nat := Codicon.cp "pinned"
/-- The code point of the `debug-pause` codicon (the pause button). -/
def cpPause : Nat := Codicon.cp "debug-pause"

/-- The infoview tab's label. -/
def label : String := "Lean InfoView"

/-- The strip over the infoview, its tab, and the buttons (icon, box, title cell). -/
def geo? (s : State) (l : Layout := layout s) :
    Option (PxRect × PxRect × Array (Nat × PxRect × Nat × Nat)) := do
  let p ← l.px
  let inf := l.infoview
  if inf.isEmpty then none
  let (y, h) := p.rowBand l.tabBar.y
  if h == 0 then none
  -- from the infoview tile's left (point-exact) to the editor card's right border
  let tx := ((p.tiles.find? (·.name == "infoview")).map (·.x)).getD (p.colX inf.x)
  let x0 := tx + 1
  let ed1 := p.editor.x + p.editor.w - min (p.editor.x + p.editor.w) 1
  let w := if l.infoPt > 0 then
    ed1 - min ed1 x0 else (inf.x + inf.w - min (inf.x + inf.w) (inf.x + 1)) * p.geom.cellW / 100
  let strip : PxRect := ⟨x0, y, w, h⟩
  let tw := 8 + 16 + 6 + s.uiMetrics.widthPt 13 400 label + 12
  let tab : PxRect := ⟨x0, y, tw, h⟩
  let st := s.infoState
  let mut bs := #[]
  if st.buttons then
    let bx := Ideil.Term.listWidth (Infoview.titleBase st).toList + 2
    let by0 := y + (h - min h 22) / 2
    let r := x0 + w
    bs :=
      #[((if st.pinned.isSome then
        cpPinned else cpPin), (⟨r - min r 56, by0, 22, 22⟩ : PxRect), inf.x + 1 + bx, inf.y),
            (cpPause, (⟨r - min r 30, by0, 22, 22⟩ : PxRect), inf.x + 1 + bx + 2, inf.y)]
  return (strip, tab, bs)

/-- The painter of the infoview's header in points: the strip, the active tab with its label, the
position and the update state, and the pin and pause buttons; empty without an infoview. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some (strip, tab, bs) := geo? s l | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let line := s.theme.fgOr .tabBorder th.borderLine
  let st := s.infoState
  let focused := s.focus == .infoview
  let mut out : Array ChromeOp :=
    #[.rect strip.x strip.y strip.w strip.h (s.theme.bgOr .widget th.tabInactiveBg),
    .rect strip.x (strip.y + strip.h - 1) strip.w 1 line,
    .rect tab.x tab.y tab.w tab.h th.editor.bg, .rect (tab.x + tab.w - 1) tab.y 1 tab.h line]
  let iy := strip.y + (strip.h - 16) / 2
  if m.icons then out := out.push (.icon PxIcons.cpPreview (tab.x + 8) iy 16 PxIcons.blue)
  let ty := strip.y + (strip.h - min strip.h (m.lineBox 13)) / 2
  let fg := if focused then
    s.theme.fgOr .tabActive th.editor.fg else s.theme.fgOr .tabUnfocusedActiveFg th.editor.fg
  out := out.push (.text (tab.x + 30) ty label 13 fg)
  let info :=
    (Infoview.titleBase st).trimAscii.toString ++ (if st.stale then "  (updating…)" else "")
  let room := strip.w - min strip.w (tab.w + 12 + 64)
  out := out.push
    (.text (tab.x + tab.w + 10) (strip.y + (strip.h - min strip.h (m.lineBox 12)) / 2)
      (m.ellipsize 12 400 info room) 12 th.dim.fg)
  if m.icons then
    for (cp, b, _, _) in bs do
      let on := (cp == cpPinned) || (cp == cpPause && st.paused)
      if on then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .activityBarActiveBg th.tabActiveBg) VsM.radiusSmall)
      else if PxIcons.hovered s b then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (s.theme.fgOr .iconFg th.dim.fg))
  return out

/-- The cell a point on the strip stands for: a button's title cell; elsewhere the title row's
first cell (a press focuses the infoview). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s)
    (G? : Option (PxRect × PxRect × Array (Nat × PxRect × Nat × Nat)) := geo? s l) : Option
      (Nat × Nat) := do
  let (strip, _, bs) ← G?
  if !strip.contains x y then none
  if let some (_, _, c, r) := bs.find? (·.2.1.contains x y) then return (c, r)
  return (l.infoview.x + 1, l.infoview.y)

/-- The named targets in points: `infoview.strip`, `infoview.tab`, and `infoview.pin` and
`infoview.pause` for the buttons. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some (strip, tab, bs) := geo? s l | return #[]
  let mut out := #[("infoview.strip", strip), ("infoview.tab", tab)]
  for (cp, b, _, _) in bs do
    out := out.push ((if cp == cpPause then "infoview.pause" else "infoview.pin"), b)
  return out

end Ideil.UI.PxInfo
