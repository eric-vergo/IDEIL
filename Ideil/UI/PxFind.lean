/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxIcons

/-!
# The find / replace widget in pixels

VS Code's find widget (`docs/decisions/WP5-V3-chrome.md`, "Find widget"): an overlay at the top
right of the editor (14 points in from the right: the scrollbar, 4 below its top), 419 wide, 34
high (64 with the replace row), `editorWidget.background`, the widget shadow, radius 8
(`.find-widget`); the replace chevron (18 wide) at the left, the find input
(24 high, `input.background`, the focus border on the focused field) with the match-case toggle
inside it, the match count (`1/3`), then ↑ ↓ × as 20 point icon buttons; the replace row: its input,
Replace and Replace All. The find input holds VS Code's three toggles at its right,
`case-sensitive`, `whole-word` and `regex`.

The pixel painter of `VM.Find.FindVM`: `hits` places the widget's targets, `ops` draws over them.
The reducer's find bar stays (`Layout.find`, rows without a band): every field and button stands for
its cell of the cell bar (`hitOf`, from `CellFind.cellHits`), the chevron is Replace
(`toggleAction?`). -/

namespace Ideil.UI.PxFind

open Ideil.Term Ideil.UI.VM Ideil.UI.VM.Find

/-- The widget's text size (points). -/
def font : Nat := 13

/-- The widget's targets in points (later entries on top): the box, the find input, the chevron, the
replace input, then the buttons (↑ ↓ ×, the option toggles inside the find input, Replace and
Replace All). Empty while the bar is closed or without pixel geometry. -/
def hits (vm : FindVM) (l : Layout) : Hits Target := Id.run do
  let some p := l.px | return #[]
  if l.find.isEmpty then return #[]
  let ed := p.tiles.find? (·.name == "editor") |>.map p.tileRect |>.getD p.editor
  let w := min 419 (ed.w - min ed.w 20)
  let x := ed.x + ed.w - min (ed.x + ed.w) (14 + w)
  -- 4 below the editor's top (`.find-widget` `margin-top: 4px`), 34 high, radius 8
  let y := ed.y + 4
  let two := vm.showReplace && l.find.h ≥ 2
  let input : PxRect := ⟨x + 22, y + 5, 240, 24⟩
  let bx := input.x + input.w + 4 + 64
  let mut out : Hits Target := #[(.box, ⟨x, y, w, if two then 64 else 34⟩), (.input, input),
    (.toggle, ⟨x + 2, y + 5, 18, if two then 57 else 24⟩)]
  if two then out := out.push (.replaceInput, ⟨input.x, y + 33 + 4, input.w, 24⟩)
  let mut k := 0
  for b in vm.row false do
    if b.option then continue
    out := out.push (.button b.button, ⟨bx + k * 22, y + 7, 20, 20⟩)
    k := k + 1
  -- the three toggles at the input's right
  let opts := (vm.row false).filter (·.option)
  for i in [0:opts.size] do
    out := out.push
      (.button opts[i]!.button, ⟨input.x + input.w - 22 * (opts.size - i), input.y + 2, 20, 20⟩)
  if two then
    for (b, dx) in (vm.row true).zip #[4, 26] do
      out := out.push (.button b.button, ⟨input.x + input.w + dx, y + 33 + 6, 20, 20⟩)
  return out

/-- The widget's ops over its targets `hs` (`hits`). -/
def ops (vm : FindVM) (s : State) (hs : Hits Target) : Array ChromeOp := Id.run do
  let some b := hs.get? .box | return #[]
  let some input := hs.get? .input | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let bg := s.theme.bgOr .widget th.tabActiveBg
  let fg := th.editor.fg
  let shadow := s.theme.fgOr .widgetShadow (.rgb 0 0 0)
  let hover := hs.hover? s.hoverPt
  let mut out : Array ChromeOp := #[]
  -- `box-shadow: var(--vscode-shadow-lg)` (`0 0 12px`, black at 14 %)
  out := out.push (.shadow b.x b.y b.w b.h shadow VsM.radius 12 36)
  out := out.push (.rect b.x b.y b.w b.h bg VsM.radius)
  out := out.push (.stroke b.x b.y b.w b.h (s.theme.fgOr .widgetBorder th.borderLine) 1 VsM.radius)
  if m.icons then
    if let some t := hs.get? .toggle then
      out := out.push
        (.icon
          (if vm.showReplace then
            PxIcons.cpChevD else PxIcons.cpChevR) (t.x + 1) (t.y + (t.h - 16) / 2) 16 fg)
  let field (r : PxRect) (fv : FieldVM) (toggles : Nat := 26) : Array ChromeOp := Id.run do
    let mut o : Array ChromeOp := #[.rect r.x r.y r.w r.h (s.theme.bgOr .input th.editor.bg) 2,
      .stroke r.x r.y r.w r.h
        (if fv.active &&
          vm.focused then
          s.theme.fgOr .focusBorder th.accent.fg else s.theme.fgOr .inputBorder th.borderLine) 1 2]
    let ty := r.y + (r.h - min r.h (m.lineBox font)) / 2
    o := o.push (.clip (r.x + 2) r.y (r.w - min r.w toggles) r.h)
    if fv.selectAll && !fv.text.isEmpty then
      o := o.push (.rect (r.x + 4) (r.y + 3) (m.widthPt font 400 fv.text) (r.h - 6) th.selection.bg)
    o := o.push (.text (r.x + 4) ty fv.text font fg)
    o := o.push .unclip
    return o
  out := out ++ field input vm.find (toggles := 70)
  if let some rr := hs.get? .replaceInput then out := out ++ field rr vm.replace
  -- the match count right of the find input
  let count : PxRect := ⟨input.x + input.w + 4, input.y, 64, 24⟩
  let ct := if vm.empty then "No results" else vm.count
  out := out.push
    (.text count.x (count.y + (24 - min 24 (m.lineBox 12)) / 2) (m.ellipsize 12 400 ct count.w) 12
    (if vm.countIsError then s.theme.fgOr .panelError th.dim.fg else fg))
  if m.icons then
    for (t, r) in hs do
      let .button btn := t | continue
      let some bv := vm.buttons.find? (·.button == btn) | continue
      -- `inputOption.activeBackground` (#313233)
      if bv.on then
        out :=
          out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .activityBarActiveBg th.selection.bg) 3)
      else if hover == some t then
        out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .toolbarHoverBg bg) 3)
      out := out.push (.icon bv.icon (r.x + 2) (r.y + 2) 16 fg)
  return out

/-- The focused field's text cursor. -/
def cursor? (vm : FindVM) (s : State) (hs : Hits Target) : Option (Nat × Nat) := do
  if !vm.focused then none
  let (r, fv) ← if vm.find.active then (hs.get? .input).map (·, vm.find)
    else (hs.get? .replaceInput).map (·, vm.replace)
  let pre := String.ofList (fv.text.toList.take fv.cursor)
  return (r.x + 4 + s.uiMetrics.widthPt font 400 pre, r.y + (r.h - min r.h 18) / 2)

/-- What a target stands for in the reducer's grid: a button its cell of the cell bar (an option
toggle on a bar too narrow for the cell buttons: the find field, which holds it), a field its first
cell, the box and the chevron no cell. -/
def hitOf (vm : FindVM) (l : Layout) : Target → PointHit :=
  let ch := CellFind.cellHits vm l.find
  let rc := l.find
  fun
  | .button b => match ch.get? (.button b) with
    | some r => .cell r.x r.y
    | none =>
      if (vm.buttons.find? (·.button == b)).any (·.option) then
        .cell (rc.x + CellFind.labelW + 1) rc.y else .offGrid
  | .input => .cell (rc.x + CellFind.labelW + 1) rc.y
  | .replaceInput => .cell (rc.x + CellFind.labelW + 1) (rc.y + 1)
  | .box | .toggle => .offGrid

/-- The widget's layer of the GUI hit map (`none` while closed). -/
def layer (vm : FindVM) (l : Layout) (hs : Hits Target) : Option Layer := do
  let box ← hs.get? .box
  return Layer.ofHits .find box hs (hitOf vm l)

/-- The chevron: Replace (opens the replace row) while the replace row is closed. -/
def toggleAction? (vm : FindVM) (hs : Hits Target) (x y : Nat) : Option Action :=
  if !vm.showReplace && hs.at? x y == some .toggle then some (.cmd .findReplace) else none

/-- The widget's frame parts for state `s` (layout `l`): its view model and targets, `none` while
closed. -/
def frame? (s : State) (l : Layout := layout s) : Option (FindVM × Hits Target) := do
  let vm ← VM.Find.compute s
  let hs := hits vm l
  if hs.isEmpty then none
  return (vm, hs)

/-- The widget's named targets in points (empty while closed). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  ((frame? s l).map (·.2.named)).getD #[]

end Ideil.UI.PxFind
