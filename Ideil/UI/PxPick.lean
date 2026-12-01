/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunPick
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.ListSlider

/-!
# The quick pick in pixels

The quick input widget of VS Code (`docs/design/chrome.md`, "Quick pick"):

* The widget is 600 points wide (`QuickInputController.MAX_WIDTH`, at most the window less 2 × 20)
  and centered. Its top is on the bottom edge of the title bar.
* It has `quickInput.background`, a 1 point `widget.border`, `cornerRadius.large` 8 (the value of
  `.modern-ui`, not the base `xLarge` 12) and the `widget.shadow`.
* The header (padding 6 6 4) holds the input box: 26 high, `cornerRadius.medium` 6,
  `input.background`. Its border is in `focusBorder`, because it has the focus.
* The list rows are 22 high (`ITEM_HEIGHT`), with radius 3 and padding 4.
* The label is 13, with the matched characters in `list.highlightForeground` bold.
* The keys are right-aligned as key caps (11 points, 1 point border, radius 3, padding 5).
* The focused row is in `quickInputList.focusBackground`.

The title of the mode is the placeholder of the input. The title of an input prompt gets a 22 point
title row over the input.

The rows are the rows of the reducer (`QuickPickState.geometry`, `rowAt`):

* A point on row `k` stands for the cell of item row `k` (on its `×`, for the close button of the
  row).
* A point on the input stands for the input row.
* A point outside the widget keeps its own cell, unless that cell is inside the cell box. Then it
  has no cell.
-/

namespace Ideil.UI.PxPick

open Ideil.Term

/-- The text size of the quick pick (points). -/
def font : Nat := 13
/-- The height of a quick pick row (points), `ITEM_HEIGHT` 22 as in VS Code. -/
def rowH : Nat := 22
/-- The height of the input box (points), 26 as in VS Code. -/
def inputH : Nat := 26

/-- The open pick, its cell geometry, and the parts of the widget in points. -/
structure Geo where
  /-- The open quick pick. -/
  q : QuickPickState
  /-- The cell geometry of the pick. -/
  g : PickGeo
  /-- The box of the widget in points. -/
  box : PxRect
  /-- The title row over the input (input prompts, an override title), or `none` if there is no such
  row. -/
  titleRow : Option PxRect
  /-- The input box in points. -/
  input : PxRect
  /-- The boxes of the drawn list rows in points, from top to bottom. These are the rows of the
  window, moved up by `sub`. When `sub > 0`, they also include the row after them, shown in part. -/
  rows : Array PxRect
  /-- The whole rows of the list in points. The drawn rows are clipped to it. -/
  list : PxRect := {}
  /-- The points of the first row scrolled out above the list (`QuickPickState.scrollSub`). -/
  sub : Nat := 0
deriving Inhabited

/-- The slider of the list (`ListSlider`), when the pick has more rows than the list shows. The rows
are `rowH` points high. The position is the first shown row and the points of that row scrolled out.
The value is `none` when all rows fit. -/
def Geo.slider? (G : Geo) : Option ListSlider :=
  ListSlider.of? G.list (G.q.filtered.size * rowH) (G.q.scroll * rowH + G.sub)

/-- True if the title of the mode goes on its own row (input prompts, an override title). -/
def ownTitle (q : QuickPickState) : Bool :=
  q.titleOverride?.isSome || (match q.effMode with | .input _ _ => true | _ => false)

/-- The geometry of the open quick pick in points, or `none` without a pick or pixel geometry. -/
def geo? (s : State) (l : Layout := layout s) : Option Geo := do
  let (q, g) ← s.pickGeo?
  let p ← l.px
  let W := p.window.w
  let w := min 600 (W - min W 40)
  let x := (W - min W w) / 2
  let y := if p.title.isEmpty then VsM.gap else p.title.y + p.title.h
  let th := if ownTitle q then rowH else 0
  let input : PxRect := ⟨x + 6, y + 6 + th, w - 12, inputH⟩
  let n := max g.nRows 1
  let ry := input.y + inputH + 4
  -- scrolled by part of a row: the rows moved up by it, and the row after them shown in part
  let sub := if g.nRows > 0 then q.scrollSub else 0
  let drawn := g.nRows + (if sub > 0 then 1 else 0)
  let rows := (Array.range drawn).map fun k =>
    (⟨x + 6, RowScroll.rowY ry rowH sub k, w - 12, rowH⟩ : PxRect)
  let h := ry + n * rowH + 6 - y
  return { q, g, box := ⟨x, y, w, h⟩,
           titleRow := if th > 0 then some ⟨x + 6, y + 4, w - 12, rowH⟩ else none, input, rows,
           list := ⟨x + 6, ry, w - 12, g.nRows * rowH⟩, sub }

/-- The indices of the characters of `cand` that a fuzzy `query` matches: the first occurrence of
each query character in order, with case ignored. The list highlights these characters. -/
def matchIdx (query cand : String) : Array Nat := Id.run do
  let q := query.toList.map Char.toLower
  -- a contiguous occurrence first (VS Code's `matchesContiguousSubString`: `theme` in
  -- `Light Theme` is the word, not `t…heme`), one at a word start preferred
  let c := cand.toList.map Char.toLower
  let n := q.length
  if n > 0 && n ≤ c.length then
    let starts := (List.range (c.length + 1 - n)).filter fun i => (c.drop i).take n == q
    let wordStart (i : Nat) : Bool := i == 0 || !(c.getD (i - 1) ' ').isAlphanum
    match starts.find? wordStart |>.orElse fun _ => starts.head? with
    | some i => return (List.range n).toArray.map (· + i)
    | none => pure ()
  let mut out := #[]
  let mut rest := q
  let mut i := 0
  for c in cand.toList do
    match rest with
    | [] => break
    | h :: t => if c.toLower == h then out := out.push i; rest := t
    i := i + 1
  return if rest.isEmpty then out else #[]

/-- `Ctrl-Shift-P` → the caps `⌃ ⇧ P`: the modifier glyphs of macOS, as VS Code labels keys. The
modifiers are in the order of macOS, `⌃ ⌥ ⇧ ⌘` (`Cmd-Shift-M` is `⇧ ⌘ M`, as VS Code shows it). -/
def caps (keys : String) : Array String :=
  -- the first of the alternatives (`Cmd-Shift-M, F10`), its parts
  let first := ((keys.splitOn ", ").head?.getD keys).trimAscii.toString
  let cs := ((first.splitOn "-").filter (!·.isEmpty)).toArray.map fun k =>
    match k with
    | "Ctrl" => "⌃" | "Cmd" => "⌘" | "Shift" => "⇧" | "Alt" | "Opt" | "Option" => "⌥"
    | k => k
  let mods := #["⌃", "⌥", "⇧", "⌘"].filter cs.contains
  mods ++ cs.filter (!mods.contains ·)

/-- True if `d` is a detail that is key names (`Cmd-P`, `F7`, `Cmd-Shift-Z, Cmd-Y`), not a tag. -/
def isKeys (d : String) : Bool :=
  (d.splitOn ", ").all fun k => let k := k.trimAscii.toString
    !k.isEmpty && !k.contains ' ' &&
      (k.contains '-' || (k.startsWith "F" && (k.drop 1).toString.toNat?.isSome) || k.length == 1)

/-- Key names as macOS shows them in menus: `Cmd-Shift-P` → `⇧⌘P` (the first alternative). -/
def macKeys (keys : String) : String :=
  if keys.isEmpty || !isKeys keys then keys else
  let cs := caps keys
  let mods := ["⌃", "⌥", "⇧", "⌘"].filter cs.contains
  String.join mods ++ String.join (cs.toList.filter (!mods.contains ·))

/-- The key caps of `keys` (`.monaco-keybinding-key` of VS Code), right-aligned at `right` in a 22
point row at `y`. The value is the ops and the left edge of the caps. -/
def keyCapOps (s : State) (keys : String) (right y : Nat) (sel : Bool) :
    Array ChromeOp × Nat := Id.run do
  let m := s.uiMetrics
  let mut rx := right
  let mut out : Array ChromeOp := #[]
  if keys.isEmpty then return (out, rx)
  let rfg := (s.theme.get .popup).fg
  let light :
    Bool :=
    match s.theme.tabActiveBg with
    | .rgb r g b => decide (r.toNat * 299 + g.toNat * 587 + b.toNat * 114 > 128000) | _ => false
  -- a chord (`Cmd-K Cmd-P`): each part's caps, 8 apart
  let first := ((keys.splitOn ", ").head?.getD keys).trimAscii.toString
  let parts := (first.splitOn " ").filter (!·.isEmpty) |>.toArray
  let cs : Array String := parts.reverse.foldl (init := #[]) fun acc part =>
    (if acc.isEmpty then acc else acc.push "") ++ (caps part).reverse
  for c in cs do
    if c.isEmpty then rx := rx - min rx 4; continue
    let cw := max 12 (m.widthPt 11 400 c) + 10
    rx := rx - min rx cw
    let (kb, kbA, kl, kbot, klA) := if light then
      (Color.rgb 221 221 221, 102, Color.rgb 204 204 204, Color.rgb 187 187 187, 102)
      else (Color.rgb 128 128 128, 43, Color.rgb 51 51 51, Color.rgb 68 68 68, 153)
    out := out.push (.rect rx (y + 2) cw 18 kb 3 kbA)
    out := out.push (.stroke rx (y + 2) cw 18 kl 1 3 klA)
    if !sel then out := out.push (.rect (rx + 3) (y + 19) (cw - 6) 1 kbot 0 klA)
    out := out.push (.text (rx + 5) (y + 2 + (18 - min 18 (m.lineBox 11)) / 2) c 11 rfg)
    rx := rx - min rx 4
  return (out, rx)

/-- Text runs: the label split into (text, highlighted) pieces at the matched indices. -/
def runs (label : String) (hl : Array Nat) : Array (String × Bool) := Id.run do
  let mut out : Array (String × Bool) := #[]
  let mut cur := ""
  let mut curHl := false
  let mut i := 0
  for c in label.toList do
    let h := hl.contains i
    if h != curHl && !cur.isEmpty then
      out := out.push (cur, curHl)
      cur := ""
    curHl := h
    cur := cur.push c
    i := i + 1
  if !cur.isEmpty then out := out.push (cur, curHl)
  return out

/-- True if the theme is light (from the brightness of the editor background). The registry defaults
of VS Code are different for a light theme. -/
def lightTheme (s : State) : Bool :=
  match s.theme.editor.bg with | .rgb r g b => r.toNat + g.toNat + b.toNat > 384 | _ => false

/-- The detail of a row as (keys, group tag): `"Cmd-P  recently used"`, `"Cmd-P"`,
`"other commands"`. -/
def splitDetail (d : String) : String × String :=
  match d.splitOn "  " with
  | [k, t] => (k, t)
  | [k] => if isKeys k then (k, "") else ("", k)
  | _ => ("", d)

/-- The painter of the quick pick, in points. It draws the shadow, box, border, the title row, the
input box, and the rows. The rows have their icons, highlighted labels, key caps and close buttons.
Empty without a pick. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some G := geo? s l | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let q := G.q
  let b := G.box
  let bg := s.theme.bgOr .popup th.tabActiveBg
  let fg := s.theme.fgOr .popup th.editor.fg
  let dim := th.dim.fg
  let line := s.theme.fgOr .widgetBorder th.borderLine
  let shadow := s.theme.fgOr .widgetShadow (.rgb 0 0 0)
  let mut out : Array ChromeOp := #[]
  -- the shadow (a few widening translucent outlines), the box, its border
  -- `.quick-input-widget`'s `box-shadow: var(--vscode-shadow-xl)` (`0 0 20px`, black at
  -- 15 %); `.modern-ui .quick-input-widget`'s radius `cornerRadius.large` 8 (not the base 12)
  out := out.push (.shadow b.x b.y b.w b.h shadow VsM.radius 20 38)
  out := out.push (.rect b.x b.y b.w b.h bg VsM.radius)
  out := out.push (.stroke b.x b.y b.w b.h line 1 VsM.radius)
  -- the title row of an input prompt
  if let some tr := G.titleRow then
    out := out.push
      (.text (tr.x + 4) (tr.y + (rowH - min rowH (m.lineBox font)) / 2)
        (m.ellipsize font 600 q.title tr.w) font fg 600)
  -- the input box (focused)
  let ib := G.input
  out := out.push (.rect ib.x ib.y ib.w ib.h (s.theme.bgOr .input th.editor.bg) 6)
  out := out.push (.stroke ib.x ib.y ib.w ib.h (s.theme.fgOr .focusBorder th.accent.fg) 1 6)
  let ty := ib.y + (ib.h - min ib.h (m.lineBox font)) / 2
  let shown := q.query
  if shown.isEmpty && !ownTitle q then
    out := out.push
      (.text (ib.x + 6) ty (m.ellipsize font 400 q.title (ib.w - 12)) font
        (s.theme.fgOr .inputPlaceholder dim))
  else
    out := out.push (.clip ib.x ib.y ib.w ib.h)
    let tw := m.widthPt font 400 shown
    let sx := if tw + 12 > ib.w then ib.x + ib.w - min (ib.x + ib.w) (tw + 8) else ib.x + 6
    -- the selected part (from `selFrom`) behind the text
    if q.selectAll && !shown.isEmpty then
      let lead := m.widthPt font 400 (String.ofList (shown.toList.take q.selFrom))
      out := out.push (.rect (sx + lead) (ib.y + 4) (tw - min tw lead) (ib.h - 8) th.selection.bg)
    out := out.push (.text sx ty shown font fg)
    out := out.push .unclip
  -- the rows
  if q.filtered.isEmpty then
    if let some r := G.rows[0]? then
      out := out.push
        (.text (r.x + 4) (r.y + (rowH - min rowH (m.lineBox font)) / 2) q.emptyText font dim)
  let hlFg := s.theme.fgOr .listHighlight th.accent.fg
  -- the rows are cut at the list's whole rows (moved up by part of a row while scrolled)
  let lr := G.list
  if G.sub > 0 then out := out.push (.clip lr.x lr.y lr.w lr.h)
  for k in [0:G.rows.size] do
    let r := G.rows[k]!
    let fi := q.scroll + k
    let some (i, _) := q.filtered[fi]? | continue
    let it := q.items.getD i default
    let isSel := fi == q.sel
    let hov := s.hoverPt.any fun (x, y) => r.contains x y
    let selBg := s.theme.bgOr .popupSel th.accent.fg
    let selFg := ThemePalette.controlText th .popupSel selBg
    if isSel then out := out.push (.rect r.x r.y r.w r.h selBg 3)
    else if hov then out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover bg) 3)
    let rfg := if isSel then selFg else fg
    let ly := r.y + (rowH - min rowH (m.lineBox font)) / 2
    -- the right part: keys as caps, then the tag dim; the close `×`
    let close := it.closeAction.isSome
    let mut rx := r.x + r.w - min (r.x + r.w) (4 + (if close then 20 else 0))
    -- the row's action (×) only on the focused or hovered row
    -- (`.quick-input-list-entry-action-bar`)
    if close && m.icons && (isSel || hov) then
      out := out.push (.icon (Codicon.cp "close") (r.x + r.w - 20) (r.y + 3) 16 rfg)
    -- an input prompt's accept row (`[Search]`, `[Create]` …, its detail the query) is
    -- VS Code's input box message: the action's name and the hint, no bracket text, no key caps
    let isInput := match q.effMode with | .input _ _ => true | _ => false
    let (keys, tag) := if isInput then
      ("", "Press 'Enter' to confirm or 'Escape' to cancel") else splitDetail it.detail
    -- a group's label only on its first row; a line above every group but the first
    -- (`.quick-input-list-separator`, `.quick-input-list-separator-border`)
    let prevTag := if fi == 0 then
      none else
        (q.filtered[fi - 1]?).map fun (j, _) => (splitDetail (q.items.getD j default).detail).2
    let tag := if prevTag == some tag then "" else tag
    if !tag.isEmpty && prevTag.isSome && !isSel then
      out :=
        out.push (.rect (r.x + 2) r.y (r.w - min r.w 4) 1 (s.theme.fgOr .pickerGroupBorder line))
    if !tag.isEmpty then
      let tw := m.widthPt 11 400 tag
      rx := rx - min rx tw
      out := out.push
        (.text rx (r.y + (rowH - min rowH (m.lineBox 11)) / 2) tag 11
          (if isSel then selFg else s.theme.fgOr .pickerGroup dim))
      rx := rx - min rx 8
    if !keys.isEmpty then
      let cs := (caps keys).reverse
      for c in cs do
        let cw := max 12 (m.widthPt 11 400 c) + 10
        rx := rx - min rx cw
        -- `.monaco-keybinding-key`: `keybindingLabel.background` (#808080 at 17 %), its border
        -- (#333333 at 60 %, the bottom #444444 at 60 %), 3 radius, 11 points, padding 3 5
        let (kb, kbA, kl, kbot, klA) := if lightTheme s then
          (Color.rgb 221 221 221, 102, Color.rgb 204 204 204, Color.rgb 187 187 187, 102)
          else (Color.rgb 128 128 128, 43, Color.rgb 51 51 51, Color.rgb 68 68 68, 153)
        out := out.push (.rect rx (r.y + 2) cw 18 kb 3 kbA)
        out := out.push
          (.stroke rx (r.y + 2) cw 18
            (if isSel then selFg else kl) 1 3 (if isSel then 255 else klA))
        if !isSel then out := out.push (.rect (rx + 3) (r.y + 19) (cw - 6) 1 kbot 0 klA)
        out := out.push (.text (rx + 5) (r.y + 2 + (18 - min 18 (m.lineBox 11)) / 2) c 11 rfg)
        rx := rx - min rx 4
    -- the label with the matched characters highlighted
    let room := rx - min rx (r.x + 4 + 8)
    let lab0 := if isInput && it.label.startsWith "[" && it.label.endsWith "]" then
      ((it.label.drop 1).dropEnd 1).toString else it.label
    -- a file row of quick open as VS Code's: the file name, then its
    -- folder dimmed (`label-description`)
    let isFile := q.quickOpen && (match it.action with | .openPath _ | .tab _ => true | _ => false)
    let parts := lab0.splitOn "/"
    let (lab0, dir) := if isFile && parts.length > 1 then
      (parts.getLast!, "/".intercalate parts.dropLast) else (lab0, "")
    let lab := m.ellipsize font 400 lab0 room
    let hl := if q.filterText.isEmpty then #[] else matchIdx q.filterText lab
    let mut x := r.x + 4
    for (t, h) in runs lab hl do
      out :=
        out.push (.text x ly t font (if h && !isSel then hlFg else rfg) (if h then 700 else 400))
      x := x + m.widthPt font (if h then 700 else 400) t
    if !dir.isEmpty && x + 6 < rx then
      out := out.push
        (.text (x + 6) ly (m.ellipsize font 400 dir (rx - (x + 6))) font
          (if isSel then rfg else dim))
  if G.sub > 0 then out := out.push .unclip
  -- the list's slider over the rows' right edge, while the pointer is over the list
  if let some sl := G.slider? then out := out ++ ListSlider.ops s sl .pick G.list bg
  return out

/-- The text cursor of the input (its point), when the pick is open. -/
def cursor? (s : State) (l : Layout := layout s) : Option (Nat × Nat) := do
  let G ← geo? s l
  let m := s.uiMetrics
  let tw := m.widthPt font 400 G.q.query
  let ib := G.input
  let x := if tw + 12 > ib.w then ib.x + ib.w - min (ib.x + ib.w) 8 else ib.x + 6 + tw
  return (x, ib.y + (ib.h - min ib.h 18) / 2)

/-- The cell that a point stands for when the pick is open (`none`: no pick). -/
def cellAt? (s : State) (x y : Nat) (other : Option (Nat × Nat)) (l : Layout := layout s)
    (G? : Option Geo := geo? s l) : Option (Nat × Nat) := do
  let G ← G?
  let g := G.g
  let inBox (c : Nat × Nat) := g.box.contains c.1 c.2
  if !G.box.contains x y then
    return match other with
      | some c => if inBox c then (s.cols, s.rows) else c
      | none => (s.cols, s.rows)
  if G.input.contains x y then return (g.x0 + 2, g.inputRow)
  -- the drawn row under the point (inside the list's whole rows; the row shown in part under
  -- them stands for the last whole row's cell, `nextRow?`)
  match (G.rows.zipIdx.find? fun (r, _) => r.contains x y && G.list.contains x y) with
  | some (r, k) =>
    let onClose := x + 22 ≥ r.x + r.w
    return (if onClose then g.closeCol else g.x0 + 1, g.firstItem + min k (g.nRows - min g.nRows 1))
  | none => return (g.x0 + 1, g.box.y)

/-- True if a point is on the row that the list shows in part under its last whole row. Such a row
is there when the list is scrolled by part of a row. Then the event stands for the row after the
cell that `cellAt?` gives. -/
def nextRow? (s : State) (x y : Nat) (l : Layout := layout s) (G? : Option Geo := geo? s l) :
    Bool :=
  match G? with
  | some G =>
    G.sub > 0 && G.list.contains x y && (G.rows[G.g.nRows]?).any (·.contains x y)
  | none => false

/-- The named targets in points:

* `pick` and `pick.input`;
* `pick.row:<k>` and `pick.item:<label>` for each visible row;
* `pick.close:<k>` for the close button `×` of a row that has one. It is drawn on the focused or
  hovered row, and a press anywhere in its last 22 points uses it (`cellAt?`).
* `pick.slider` (the thumb) and `pick.slider.track` (the band), when the list scrolls. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some G := geo? s l | return #[]
  let mut out := #[("pick", G.box), ("pick.input", G.input)]
  for k in [0:G.g.nRows] do
    out := out.push (s!"pick.row:{k}", G.rows[k]!)
    match G.q.filtered[G.q.scroll + k]? with
    | some (i, _) =>
      let l := (G.q.items.getD i default).label.map fun c => if c == ' ' then '_' else c
      out := out.push (s!"pick.item:{l}", G.rows[k]!)
      if (G.q.items.getD i default).closeAction.isSome then
        let r := G.rows[k]!
        out := out.push (s!"pick.close:{k}", ⟨r.x + r.w - min (r.x + r.w) 20, r.y + 3, 16, 16⟩)
    | none => pure ()
  if let some sl := G.slider? then
    out := out ++ #[("pick.slider", sl.thumb), ("pick.slider.track", sl.band)]
  return out

end Ideil.UI.PxPick
