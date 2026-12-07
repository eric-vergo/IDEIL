/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.PxIcons

/-!
# The toolbar of the web tab in pixels

The toolbar row of a docked web tab. Its cells come from `RunWebTab.draw`: `◀ ▶ ⟳`, the URL, `Lean`,
`Open in Browser` and `⧉ Detach`. On the own sites of IDEiL, the row is the slim row `◀ ▶ ⟳ … Lean`
(`State.webSlim`).

This module draws the row as the Simple Browser of VS Code draws its bar:

* Codicon buttons (`arrow-left`, `arrow-right`, `refresh`);
* the URL in an input box (`input.background`, its border, radius 4, 12 points). For a failed page,
  it shows `⚠` and the URL in the error color.
* the actions as 12 point labels with their codicons.

Each item is drawn inside its own cells. Thus a press goes to the cell rules (`RunWebTab.buttonAt`)
through the tile mapping. ◀ and ▶ are dimmed without history (`WebTab.canBack`, `canForward`).

On a page of the release's Proved Properties chapter (`State.chapterShown`: only in a release, only
its chapter pages), the slim row shows the fixed mark `verified-filled` and the words `chapterNote`
("Written by this build from its proof check") between the history buttons and `Lean`, drawn by
the app itself; on every other page, and in every other build, it shows neither. A page can draw a
look-alike check mark in its own content; only this mark, in the tab's toolbar row, is the app's.

Each item is a named target (`targets`): `web:back`, `web:forward`, `web:reload`, `web:url`,
`web:lean`, `web:browser`, `web:detach` and the chapter's mark `web:chapter`. The targets of the
other group have a `2:` prefix
(`web:2:back` and others), as `tab:2:<name>` for its tabs. With the editor split, the bar of each
group ends at the border between the groups, so no bar covers the other.
-/

namespace Ideil.UI.PxWeb

open Ideil.Term

/-- The toolbar of one group. `s` is the state that draws it (for the other group, `inactiveLook`).
-/
def groupOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some w := s.curWeb? | return #[]
  if s.mode != .normal then return #[]
  let some p := l.px | return #[]
  let a := RunWebTab.area l
  if a.w < 12 || a.h == 0 then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let ts := p.tiles
  let (x0, y0) := p.cellPt ts a.x a.y
  let cw := p.geom.cellW
  let h := p.geom.cellH / 100
  let colX (c : Nat) : Nat := x0 + c * cw / 100
  -- the bar runs to the editor card's edge, or to the split border when that is on its right
  let edge := p.editor.x + p.editor.w - min (p.editor.x + p.editor.w) 1
  let right := if !l.splitBorder.isEmpty && l.splitBorder.x > a.x then
    min edge (p.cellPt ts l.splitBorder.x a.y).1 else edge
  let bar := th.editor.bg
  let fg := th.editor.fg
  let iconFg := s.theme.fgOr .iconFg th.dim.fg
  let mut out : Array ChromeOp := #[.rect x0 y0 (right - min right x0) h bar]
  let ty (size : Nat) := y0 + (h - min h (m.lineBox size)) / 2
  for (bx, label, act) in RunWebTab.toolbar a.w (s.webSlim w) do
    let cx := colX bx
    match act with
    | .back | .forward | .reload =>
      let cp := Codicon.cp
        (match act with | .back => "arrow-left" | .forward => "arrow-right" | _ => "refresh")
      let bw := 2 * cw / 100
      -- no history → the disabled foreground (`disabledForeground`), and no hover pill
      -- (the pill would hide the dimmed arrow; VS Code's disabled toolbar buttons do not
      -- highlight)
      let off := (act == .back && !w.canBack) || (act == .forward && !w.canForward)
      let hov := !off && s.hoverPt.any fun (x, y) => cx ≤ x && x < cx + bw && y0 ≤ y && y < y0 + h
      if hov then
        out :=
          out.push (.rect cx y0 bw h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      let ifg := if off then s.theme.fgOr .widgetBorder th.borderLine else iconFg
      if m.icons then
        out := out.push (.icon cp (cx + (bw - min bw 16) / 2) (y0 + (h - min h 16) / 2) 16 ifg)
    | _ =>
      let n := Ideil.Term.listWidth label.toList
      let bw := n * cw / 100
      let lab := if label.startsWith "⧉ " then "Detach" else label
      let cp? : Option Nat := match act with
        | .browser =>
          some
            (Codicon.cp "link-external")
            | .detach => some (Codicon.cp "multiple-windows") | _ => none
      let tw := m.widthPt 12 400 lab + (if cp?.isSome && m.icons then 20 else 0)
      let lx := cx + (bw - min bw tw) / 2
      -- `Lean` on a page without declarations: dimmed, no hover pill (its tooltip says why)
      let off := act == .lean && w.leanOff
      let hov := !off && s.hoverPt.any fun (x, y) => cx ≤ x && x < cx + bw && y0 ≤ y && y < y0 + h
      if hov then
        out := out.push
          (.rect (cx - min cx 2) y0 (bw + 4) h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg)
            VsM.radiusSmall)
      if let some cp := cp? then
        if m.icons then out := out.push (.icon cp lx (y0 + (h - min h 16) / 2) 16 iconFg)
      let lfg := if off then
        s.theme.fgOr .widgetBorder th.borderLine else s.theme.fgOr .abbrevFg th.accent.fg
      out := out.push (.text (lx + (if cp?.isSome && m.icons then 20 else 0)) (ty 12) lab 12 lfg)
  -- the slim row's frame line (`State.siteNote?`): a warning codicon and the words, in the
  -- warning colour, between the history buttons and `Lean`; the short form where the whole
  -- line does not fit
  if s.webSlim w then
    if let some note := s.siteNote? w then
      let (nx, nw) := RunWebTab.noteSpan a.w
      let bx := colX nx
      let bw := nw * cw / 100
      let col := (th.diag .warning).fg
      if bw > 40 then
        if m.icons then out := out.push (.icon Codicon.warning bx (y0 + (h - min h 16) / 2) 16 col)
        let tx := bx + (if m.icons then 20 else 0)
        let room := bw - min bw (tx - bx)
        let text := if m.widthPt 12 400 note ≤ room then note else siteNoteShort
        out := out.push (.text tx (ty 12) (m.ellipsize 12 400 text room) 12 col)
    -- a page of the release's chapter (`State.chapterShown`): the fixed mark and words
    else if s.chapterShown w then
      let (nx, nw) := RunWebTab.noteSpan a.w
      let bx := colX nx
      let bw := nw * cw / 100
      let col := s.theme.fgOr .abbrevFg th.accent.fg
      if bw > 40 then
        if m.icons then
          out := out.push (.icon (Codicon.cp "verified-filled") bx (y0 + (h - min h 16) / 2) 16 col)
        let tx := bx + (if m.icons then 20 else 0)
        out := out.push (.text tx (ty 12) (m.ellipsize 12 400 chapterNote (bw - min bw (tx - bx)))
          12 col)
  -- the URL in an input box
  let (ux, uw) := RunWebTab.urlSpan a.w (s.webSlim w)
  if uw > 2 then
    let bx := colX (ux - min ux 1)
    let bw := (uw + 1) * cw / 100
    out := out.push
      (.rect bx (y0 + 1) bw (h - min h 2) (s.theme.bgOr .input th.editor.bg) VsM.radiusSmall)
    out := out.push
      (.stroke bx (y0 + 1) bw (h - min h 2) (s.theme.fgOr .inputBorder th.borderLine) 1
        VsM.radiusSmall)
    let (pre, col) := if w.failed then ("⚠ Cannot load  ", (th.diag .error).fg) else ("", th.dim.fg)
    let pw := m.widthPt 12 600 pre
    if !pre.isEmpty then out := out.push (.text (bx + 6) (ty 12) pre 12 col 600)
    -- the location: a page's path on IDEiL's own sites, else the whole address
    out := out.push
      (.text (bx + 6 + pw) (ty 12) (m.ellipsize 12 400 (s.webLocation w) (bw - min bw (12 + pw)))
        12 (if w.failed then col else fg))
  return out

/-- The toolbar of the visible web tab of each group (of both groups when the editor is split). -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp :=
  groupOps s l ++ (if l.splitBorder.isEmpty then #[] else groupOps s.inactiveLook)

/-- The toolbar targets of one group (`web:<pre><action>`, `web:<pre>url`). `s` is the state that
draws it (for the other group, `inactiveLook` with the prefix `2:`). -/
def groupTargets (s : State) (pre : String) (l : Layout := layout s) :
    Array (String × PxRect) := Id.run do
  let some w := s.curWeb? | return #[]
  if s.mode != .normal then return #[]
  let some p := l.px | return #[]
  let a := RunWebTab.area l
  if a.w < 12 || a.h == 0 then return #[]
  let (x0, y0) := p.cellPt p.tiles a.x a.y
  let cw := p.geom.cellW
  let h := p.geom.cellH / 100
  let colX (c : Nat) : Nat := x0 + c * cw / 100
  let key : RunWebTab.Action → String
    | .back => "back" | .forward => "forward" | .reload => "reload" | .lean => "lean"
    | .browser => "browser" | .detach => "detach"
  let mut out : Array (String × PxRect) := #[]
  for (bx, label, act) in RunWebTab.toolbar a.w (s.webSlim w) do
    out := out.push
      (s!"web:{pre}{key act}", ⟨colX bx, y0, RunWebTab.buttonW label act * cw / 100, h⟩)
    -- a dimmed `Lean` also names its tooltip's target (later targets win for the tooltip)
    if act == .lean && w.leanOff then
      out := out.push
        (s!"web:{pre}lean.off", ⟨colX bx, y0, RunWebTab.buttonW label act * cw / 100, h⟩)
  let (ux, uw) := RunWebTab.urlSpan a.w (s.webSlim w)
  if uw > 2 then out := out.push (s!"web:{pre}url", ⟨colX ux, y0, uw * cw / 100, h⟩)
  -- the chapter's mark (`State.chapterShown`), where `ops` draws it
  if s.webSlim w && (s.siteNote? w).isNone && s.chapterShown w then
    let (nx, nw) := RunWebTab.noteSpan a.w
    if nw * cw / 100 > 40 then
      out := out.push (s!"web:{pre}chapter", ⟨colX nx, y0, nw * cw / 100, h⟩)
  return out

/-- The named targets of the toolbar, the rectangles in which the buttons are drawn. First come the
targets of the focused group (`web:<action>`, `web:url`). Then, with the editor split, the targets
of the other group (`web:2:<action>`). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  groupTargets s "" l ++ (if l.splitBorder.isEmpty then #[] else groupTargets s.inactiveLook "2:")

end Ideil.UI.PxWeb
