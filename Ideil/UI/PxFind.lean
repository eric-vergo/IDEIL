import Ideil.UI.View
import Ideil.UI.Codicon

/-!
# The find / replace widget in pixels (round 5 V3)

VS Code's find widget (`docs/decisions/WP5-V3-chrome.md`, "Find widget"): an overlay at the top
right of the editor (14 points in from the right: the scrollbar), 419 wide, 33 high (66 with the
replace row), `editorWidget.background`, the widget shadow, radius 8 (round 5 V4: 4 below the editor's top, 34 high, `.find-widget`); the replace
chevron (18 wide) at the left, the find input (24 high, `input.background`, the focus border on the
focused field) with the match-case toggle inside it, the match count (`1/3`), then ↑ ↓ × as 20
point icon buttons; the replace row: its input, Replace and Replace All. Round 6 A3: the find
input holds VS Code's three toggles at its right, `case-sensitive`, `whole-word` and `regex`. The reducer's find bar
stays (`Layout.find`, rows without a band): every field and button stands for its cell
(`cellAt?`), the chevron is Replace (`findReplace`).
-/

namespace Ideil.UI.PxFind

open Ideil.Term

def font : Nat := 13
def cpChevR : Nat := Codicon.cp "chevron-right"
def cpChevD : Nat := Codicon.cp "chevron-down"
def cpCase : Nat := Codicon.cp "case-sensitive"
def cpWord : Nat := Codicon.cp "whole-word"  -- A3
def cpRegex : Nat := Codicon.cp "regex"  -- A3
def cpUp : Nat := Codicon.cp "arrow-up"
def cpDown : Nat := Codicon.cp "arrow-down"
def cpClose : Nat := Codicon.cp "close"
def cpReplace : Nat := Codicon.cp "replace"
def cpReplaceAll : Nat := Codicon.cp "replace-all"

def bgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).bg with | .default => d | c => c
def fgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).fg with | .default => d | c => c

/-- The widget's parts in points. -/
structure Geo where
  f : FindState
  cells : Rect
  box : PxRect
  toggle : PxRect
  input : PxRect
  count : PxRect
  /-- Each button: its icon, box, and the `FindButton` it is. -/
  buttons : Array (Nat × PxRect × FindButton)
  replace : Option PxRect
deriving Inhabited

def geo? (s : State) : Option Geo := do
  let f ← s.find?
  let l := layout s
  let p ← l.px
  if l.find.isEmpty then none
  let ed := p.tiles.find? (·.name == "editor") |>.map p.tileRect |>.getD p.editor
  let w := min 419 (ed.w - min ed.w 20)
  let x := ed.x + ed.w - min (ed.x + ed.w) (14 + w)
  -- round 5 V4: 4 below the editor's top (`.find-widget` `margin-top: 4px`), 34 high, radius 8
  let y := ed.y + 4
  let rows := if f.showReplace && l.find.h ≥ 2 then 2 else 1
  let h := if rows == 2 then 64 else 34
  let input : PxRect := ⟨x + 22, y + 5, 240, 24⟩
  let count : PxRect := ⟨input.x + input.w + 4, y + 5, 64, 24⟩
  let bx := count.x + count.w
  let btn (k : Nat) (cp : Nat) (b : FindButton) : Nat × PxRect × FindButton := (cp, ⟨bx + k * 22, y + 7, 20, 20⟩, b)
  let tog (k : Nat) (cp : Nat) (b : FindButton) : Nat × PxRect × FindButton :=
    (cp, ⟨input.x + input.w - 22 * (3 - k), input.y + 2, 20, 20⟩, b)
  let buttons := #[btn 0 cpUp .prev, btn 1 cpDown .next, btn 2 cpClose .close,
    tog 0 cpCase .matchCase, tog 1 cpWord .wholeWord, tog 2 cpRegex .regex]  -- A3: three toggles
  let replace := if rows == 2 then some (⟨input.x, y + 33 + 4, input.w, 24⟩ : PxRect) else none
  let buttons := if rows == 2 then
      buttons ++ #[(cpReplace, ⟨input.x + input.w + 4, y + 33 + 6, 20, 20⟩, .replaceOne),
                   (cpReplaceAll, ⟨input.x + input.w + 26, y + 33 + 6, 20, 20⟩, .replaceAll)]
    else buttons
  return { f, cells := l.find, box := ⟨x, y, w, h⟩, toggle := ⟨x + 2, y + 5, 18, if rows == 2 then 57 else 24⟩,
           input, count, buttons, replace }

def ops (s : State) : Array ChromeOp := Id.run do
  let some G := geo? s | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let f := G.f
  let b := G.box
  let bg := bgOf s .widget th.tabActiveBg
  let fg := th.editor.fg
  let shadow := fgOf s .widgetShadow (.rgb 0 0 0)
  let mut out : Array ChromeOp := #[]
  -- round 5 V4: `box-shadow: var(--vscode-shadow-lg)` (`0 0 12px`, black at 14 %)
  out := out.push (.shadow b.x b.y b.w b.h shadow VsM.radius 12 36)
  out := out.push (.rect b.x b.y b.w b.h bg VsM.radius)
  out := out.push (.stroke b.x b.y b.w b.h (fgOf s .widgetBorder th.borderLine) 1 VsM.radius)
  if m.icons then
    out := out.push (.icon (if f.showReplace then cpChevD else cpChevR) (G.toggle.x + 1) (G.toggle.y + (G.toggle.h - 16) / 2) 16 fg)
  let field (r : PxRect) (text : String) (active : Bool) (toggles : Nat := 26) : Array ChromeOp := Id.run do
    let mut o : Array ChromeOp := #[.rect r.x r.y r.w r.h (bgOf s .input th.editor.bg) 2,
      .stroke r.x r.y r.w r.h (if active && f.focused then fgOf s .focusBorder th.accent.fg else fgOf s .inputBorder th.borderLine) 1 2]
    let ty := r.y + (r.h - min r.h (m.lineBox font)) / 2
    o := o.push (.clip (r.x + 2) r.y (r.w - min r.w toggles) r.h)
    if active && f.selectAll && !text.isEmpty then o := o.push (.rect (r.x + 4) (r.y + 3) (m.widthPt font 400 text) (r.h - 6) th.selection.bg)
    o := o.push (.text (r.x + 4) ty text font fg)
    o := o.push .unclip
    return o
  out := out ++ field G.input f.query (f.field == .find) (toggles := 70)
  if let some rr := G.replace then out := out ++ field rr f.replacement (f.field == .replace)
  let ct := if f.query.isEmpty then "No results" else f.countText
  out := out.push (.text G.count.x (G.count.y + (24 - min 24 (m.lineBox 12)) / 2) (m.ellipsize 12 400 ct G.count.w) 12
    (if f.hits.isEmpty && !f.query.isEmpty then fgOf s .panelError th.dim.fg else fg))
  if m.icons then
    for (cp, r, btn) in G.buttons do
      let on := (btn == .matchCase && f.caseOn) || (btn == .wholeWord && f.wholeWord) ||
        (btn == .regex && f.regex)  -- A3
      let hov := s.hoverPt.any fun (x, y) => r.contains x y
      if on then out := out.push (.rect r.x r.y r.w r.h (bgOf s .activityBarActiveBg th.selection.bg) 3)  -- `inputOption.activeBackground` (#313233)
      else if hov then out := out.push (.rect r.x r.y r.w r.h (bgOf s .toolbarHoverBg bg) 3)
      out := out.push (.icon cp (r.x + 2) (r.y + 2) 16 fg)
  return out

/-- The focused field's text cursor. -/
def cursor? (s : State) : Option (Nat × Nat) := do
  let G ← geo? s
  if !G.f.focused then none
  let (r, text) ← match G.f.field with
    | .find => some (G.input, G.f.query)
    | .replace => G.replace.map (·, G.f.replacement)
  let pre := String.ofList (text.toList.take G.f.cursor)
  return (r.x + 4 + s.uiMetrics.widthPt font 400 pre, r.y + (r.h - min r.h 18) / 2)

/-- The cell a point on the widget stands for (`none`: not on it). -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let G ← geo? s
  if !G.box.contains x y then none
  let rc := G.cells
  let cellOf (b : FindButton) : Option (Nat × Nat) :=
    (G.f.buttonCells rc.w).findSome? fun (b', r, cx, _) => if b' == b then some (rc.x + cx, rc.y + r) else none
  if let some (_, _, b) := G.buttons.find? (·.2.1.contains x y) then
    if let some c := cellOf b then return c
  if G.input.contains x y then return (rc.x + FindState.labelW + 1, rc.y)
  if let some rr := G.replace then
    if rr.contains x y then return (rc.x + FindState.labelW + 1, rc.y + 1)
  return (s.cols, s.rows)

/-- The chevron: Replace (opens the replace row). -/
def toggleAt? (s : State) (x y : Nat) : Bool :=
  match geo? s with
  | some G => G.toggle.contains x y && !G.f.showReplace
  | none => false

def targets (s : State) : Array (String × PxRect) := Id.run do
  let some G := geo? s | return #[]
  let key : FindButton → String
    | .prev => "prev" | .next => "next" | .matchCase => "case" | .close => "close"
    | .replaceOne => "replace" | .replaceAll => "replaceAll"
    | .wholeWord => "word" | .regex => "regex"  -- A3
  let mut out := #[("find", G.box), ("find.input", G.input), ("find.toggle", G.toggle)]
  if let some r := G.replace then out := out.push ("find.replaceInput", r)
  for (_, r, b) in G.buttons do out := out.push (s!"find.{key b}", r)
  return out

end Ideil.UI.PxFind
