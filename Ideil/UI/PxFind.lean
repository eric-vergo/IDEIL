/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.PxIcons

/-!
# The find and replace widget in pixels

The find widget of VS Code (`docs/design/chrome.md`, "Find widget"). It is an overlay at the top
right of the editor:

* The overlay is 14 points in from the right (the scrollbar), and 4 below the top of the editor.
* It is 419 wide and 34 high (64 with the replace row), with `editorWidget.background`, the widget
  shadow and radius 8 (`.find-widget`).
* The replace chevron (18 wide) is at the left.
* The find input is 24 high, with `input.background` and the focus border on the focused field. The
  match-case toggle is inside it.
* Then come the match count (`1/3`), and ↑ ↓ × as 20 point icon buttons.
* The replace row has its input, Replace and Replace All.

The find input holds the three toggles of VS Code at its right: `case-sensitive`, `whole-word` and
`regex`.

In a narrow editor, the widget follows `FindWidget._tryUpdateWidgetWidth` of VS Code (`fit`):

* The widget is at most the width of the editor less 43.
* The match count goes away when the editor is at most 447 wide.
* The widget is 257 wide when the editor is at most 378 wide.
* The widget is 170 wide when the editor is at most 328 wide. Then ↑ ↓, the option toggles and the
  buttons of the replace row also go away.

The find input takes the width that the parts to its right leave (`flex: 1`). Thus the buttons stay
inside the box, and the box stays inside its editor group.

This module is the pixel painter of `VM.Find.FindVM`. `hits` places the targets of the widget, and
`ops` draws over them. The find bar of the reducer stays (`Layout.find`, rows without a band). Each
field and button stands for its cell of the cell bar (`hitOf`, from `CellFind.cellHits`). The
chevron is Replace (`toggleAction?`).
-/

namespace Ideil.UI.PxFind

open Ideil.Term Ideil.UI.VM Ideil.UI.VM.Find

/-- The text size of the widget (points). -/
def font : Nat := 13

/-- How the widget fits an editor `edW` points wide (`_tryUpdateWidgetWidth` of VS Code, without a
minimap). It has these values:

* the width of the widget;
* `true` if the match count is shown;
* `true` if ↑ ↓, the option toggles and the buttons of the replace row are shown (they are not in
  the collapsed widget). -/
structure Fit where
  /-- The width of the widget in points. -/
  w : Nat
  /-- True if the match count is shown (not in the reduced widget). -/
  count : Bool
  /-- True if ↑ ↓, the option toggles and the buttons of the replace row are shown. -/
  controls : Bool
deriving Repr, BEq

/-- The fit of the widget in an editor `edW` points wide:

* 419 wide (`FIND_WIDGET_INITIAL_WIDTH`), and at most `edW - 43`;
* without the match count (69 wide) at `edW ≤ 447`;
* 257 wide at `edW ≤ 378` (`narrow-find-widget`);
* 170 wide, without ↑ ↓, the toggles and the replace buttons, at `edW ≤ 328`
  (`collapsed-find-widget`).

An editor can be narrower than the widget and its 14 points from the right. Then the widget goes
past the left edge of the editor, and is cut there, as in VS Code (`editorTile`). -/
def fit (edW : Nat) : Fit :=
  let w := if edW + 50 ≤ 378 then 170 else if edW ≤ 378 then 257 else min 419 (edW - min edW 43)
  { w, count := edW > 447, controls := edW + 50 > 378 }

/-- The editor tile that holds the widget and cuts it (`none` without pixel geometry). -/
def editorTile (l : Layout) : Option PxRect := do
  let p ← l.px
  return p.tiles.find? (·.name == "editor") |>.map p.tileRect |>.getD p.editor

/-- `r` cut to `c` (`none` when they do not meet). -/
def cutTo (c r : PxRect) : Option PxRect :=
  let x := max c.x r.x
  let y := max c.y r.y
  let x2 := min (c.x + c.w) (r.x + r.w)
  let y2 := min (c.y + c.h) (r.y + r.h)
  if x < x2 && y < y2 then some ⟨x, y, x2 - x, y2 - y⟩ else none

/-- The targets of the widget in points (later entries are on top). These are the box, the find
input, the chevron, the replace input, then the buttons. The buttons are ↑ ↓ ×, the option toggles
inside the find input, Replace and Replace All. Each target is inside the box (`fit`). The buttons
go from the right of the box, and the find input takes the rest. Empty when the bar is closed, or
without pixel geometry. -/
def hits (vm : FindVM) (l : Layout) : Hits Target := Id.run do
  let some p := l.px | return #[]
  if l.find.isEmpty then return #[]
  let ed := p.tiles.find? (·.name == "editor") |>.map p.tileRect |>.getD p.editor
  let f := fit ed.w
  let w := f.w
  let x := ed.x + ed.w - min (ed.x + ed.w) (14 + w)
  -- 4 below the editor's top (`.find-widget` `margin-top: 4px`), 34 high, radius 8
  let y := ed.y + 4
  let two := vm.showReplace && l.find.h ≥ 2
  let btns := (vm.row false).filter fun b => !b.option && (f.controls || b.button == .close)
  -- the buttons end 23 points in from the box's right; the match count (64) and 4 before them
  let bx := x + w - min (x + w) (23 + 22 * btns.size)
  let inEnd := bx - min bx (if f.count then 4 + 64 else 4)
  let input : PxRect := ⟨x + 22, y + 5, inEnd - min inEnd (x + 22), 24⟩
  let mut out : Hits Target := #[(.box, ⟨x, y, w, if two then 64 else 34⟩), (.input, input),
    (.toggle, ⟨x + 2, y + 5, 18, if two then 57 else 24⟩)]
  if two then out := out.push (.replaceInput, ⟨input.x, y + 33 + 4, input.w, 24⟩)
  for h : k in [0:btns.size] do
    out := out.push (.button btns[k].button, ⟨bx + k * 22, y + 7, 20, 20⟩)
  -- the three toggles at the input's right
  let opts := if f.controls then (vm.row false).filter (·.option) else #[]
  for i in [0:opts.size] do
    out := out.push
      (.button opts[i]!.button, ⟨input.x + input.w - 22 * (opts.size - i), input.y + 2, 20, 20⟩)
  if two && f.controls then
    for (b, dx) in (vm.row true).zip #[4, 26] do
      out := out.push (.button b.button, ⟨input.x + input.w + dx, y + 33 + 6, 20, 20⟩)
  return out

/-- The ops of the widget over its targets `hs` (`hits`). -/
def ops (vm : FindVM) (s : State) (hs : Hits Target) : Array ChromeOp := Id.run do
  let some b := hs.get? .box | return #[]
  let some input := hs.get? .input | return #[]
  let ed := (editorTile (layout s)).getD b
  let m := s.uiMetrics
  let th := s.theme
  let bg := s.theme.bgOr .widget th.tabActiveBg
  let fg := th.editor.fg
  let shadow := s.theme.fgOr .widgetShadow (.rgb 0 0 0)
  let hover := hs.hover? s.hoverPt
  -- cut by the editor, as VS Code's widget in a very narrow editor
  let mut out : Array ChromeOp := #[.clip ed.x ed.y ed.w ed.h]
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
  -- the option toggles inside the find input (none in the collapsed widget)
  let toggles := hs.any fun (t, _) => t == .button .matchCase
  out := out ++ field input vm.find (toggles := if toggles then 70 else 4)
  if let some rr := hs.get? .replaceInput then out := out ++ field rr vm.replace
  -- the match count right of the find input, where the find row's buttons leave it room
  let count : PxRect := ⟨input.x + input.w + 4, input.y, 64, 24⟩
  let bx := (hs.filterMap fun (t, r) => match t with
    | .button .prev | .button .next | .button .close => some r.x | _ => none).foldl min (b.x + b.w)
  if count.x + count.w ≤ bx then
    let ct := if vm.empty then "No results" else vm.count
    out := out.push
      (.text count.x (count.y + (24 - min 24 (m.lineBox 12)) / 2) (m.ellipsize 12 400 ct count.w)
        12 (if vm.countIsError then s.theme.fgOr .panelError th.dim.fg else fg))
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
  return out.push .unclip

/-- The text cursor of the focused field. -/
def cursor? (vm : FindVM) (s : State) (hs : Hits Target) : Option (Nat × Nat) := do
  if !vm.focused then none
  let (r, fv) ← if vm.find.active then (hs.get? .input).map (·, vm.find)
    else (hs.get? .replaceInput).map (·, vm.replace)
  let pre := String.ofList (fv.text.toList.take fv.cursor)
  return (r.x + 4 + s.uiMetrics.widthPt font 400 pre, r.y + (r.h - min r.h 18) / 2)

/-- What a target stands for in the grid of the reducer:

* A button stands for its cell of the cell bar. On a bar too narrow for the cell buttons, an option
  toggle stands for the find field, which holds it.
* A field stands for its first cell.
* The box and the chevron stand for no cell. -/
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

/-- The layer of the widget in the GUI hit map (`none` when closed). Its targets are cut to the
editor (`cutTo`). Thus a press next to a very narrow editor never goes to the part of the widget
that is cut off. -/
def layer (vm : FindVM) (l : Layout) (hs : Hits Target) : Option Layer := do
  let hs := match editorTile l with
    | some ed => hs.filterMap fun (t, r) => (cutTo ed r).map (t, ·)
    | none => hs
  let box ← hs.get? .box
  return Layer.ofHits .find box hs (hitOf vm l)

/-- The chevron: Replace (which opens the replace row) when the replace row is closed. -/
def toggleAction? (vm : FindVM) (hs : Hits Target) (x y : Nat) : Option Action :=
  if !vm.showReplace && hs.at? x y == some .toggle then some (.cmd .findReplace) else none

/-- The frame parts of the widget for state `s` (layout `l`): its view model and targets. The value
is `none` when the widget is closed. -/
def frame? (s : State) (l : Layout := layout s) : Option (FindVM × Hits Target) := do
  let vm ← VM.Find.compute s
  let hs := hits vm l
  if hs.isEmpty then none
  return (vm, hs)

/-- The named targets of the widget in points (empty when the widget is closed). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) :=
  ((frame? s l).map (·.2.named)).getD #[]

end Ideil.UI.PxFind
