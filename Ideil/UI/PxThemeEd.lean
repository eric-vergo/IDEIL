/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon
import Ideil.UI.ListSlider

/-!
# The theme designer on the pixel layer

Each front end lays out and drives the designer in cells (`Ideil/UI/ThemeEditor.lean`). With pixel
chrome, this painter draws its parts in the UI font over the cells that they stand for. This is the
"Preview first" look of the mock-up:

* The toolbar has the buttons (the primary and secondary buttons of VS Code, `button`) and the name
  of the theme with its counts. It also has the Mode switch as a segmented control, and Follow macOS
  as a button.
* Each page pill has its `●N` (changed by the last edit) and `✗N` (contrast problems, or `✗…` when
  the scenes are measured). The current pill is on `list.inactiveSelectionBackground`, with the tab
  underline.
* The list column is on the background of the side bar. It has headings, and each row has its
  marker, key, color chips, source and ratio (a failed ratio in the error color). The selected row
  is on `list.activeSelectionBackground` with the focus outline. The hovered row is on
  `list.hoverBackground`.
* The card under the selected row is a widget (r6, `shadow-lg`). It has its value, pair lines, and
  the controls of its last row as small buttons. The OKLCH strips are in `PxPicker`.
* The tray has the seed chips, the ladder with the ratio of each step against `S0`, and the Pair
  control.
* The hint row.

The probe line and outlines of the preview are in `PxThemeSample`.

Each part is drawn over exactly the cells that it stands for. Thus presses, the wheel and the
pointing hand keep the cell rules (`cellAt?` gives `none`, and the canvas layer gives the cell under
the point).

The wheel scrolls the list by points (`RowScroll`, as for each list of the app). The rows and the
card under the selected row are drawn moved up by the part of a row scrolled out
(`ThemeEditor.listSub`). They are clipped to the list. The next row is shown in part. A press there
stands for the drawn row (`ThemeEditor/Keys.lean` reads it from the point of the event).

## References

* `docs/design/pixel-chrome.md`: the pixel chrome of the designer.
-/

namespace Ideil.UI.PxThemeEd

open Ideil.Term ThemeEditor ThemePreview

/-- The height of a list row of the designer in points (the unit of the wheel over its list). -/
def rowH : Nat := 22

/-- The geometry of the designer: its regions in cells, and the pixel layout that places them. -/
structure Geo where
  /-- The regions of the designer in cells. -/
  rg : Regions
  /-- The pixel layout. -/
  px : PxLayout
  /-- The points by which the rows of the list column (and the card under the selected row) are
  drawn moved up. This is the part of a row by which the list is scrolled (`ThemeEditor.listSub`).
  -/
  up : Nat := 0
deriving Inhabited

/-- The geometry of the designer, or `none` outside the tab of the designer or without pixel
geometry. -/
def geo? (s : State) (l : Layout := layout s) : Option Geo := do
  if s.cur.kind != .themeEditor then none
  let px ← l.px
  let rg := s.themeRegions l
  if rg.area.isEmpty then none
  return { rg, px, up := listSub s rg }

/-- The cell rectangle `r` in points. It goes from the corner of its first cell to the corner of its
last cell, plus the whole points of one cell. Thus each point of it stands for one of its cells. -/
def Geo.pt (G : Geo) (r : Rect) : PxRect := ThemeEditor.rectPt G.px r

/-- The cell rectangle `r` of the list column in points, moved up as its rows are drawn. -/
def Geo.ptL (G : Geo) (r : Rect) : PxRect :=
  let q := G.pt r
  { q with y := q.y - min q.y G.up }

/-- The slider of the list (`ListSlider`), when its page has more rows than the list shows. The
value is `none` when all rows fit.

* The rows of the list are `listRowPt` points high.
* The position is the first row and the points of that row scrolled out (`listTop`, `listSub`).
* The view is the cells of the list, in points. -/
def slider? (s : State) (G : Geo) : Option ListSlider := do
  let lr := G.rg.list
  if lr.isEmpty then none
  let rp := listRowPt s
  let n := (pageRows s.cur.themeEd s.cur.themeEd.page).size
  ListSlider.of? { G.pt lr with h := lr.h * rp } (n * rp) (listTop s G.rg * rp + G.up)

/-- The ops of a button in `r` with the label `t`, in points.

* `primary` gives the primary style, and otherwise the secondary style.
* `dim` makes it gray, and `on` marks a set flag.
* `size` is the text size.

The text of a primary button is `ThemePalette.controlText`, which is readable on its fill when the
theme sets no button text. -/
def button (s : State) (r : PxRect) (t : String) (primary : Bool) (size : Nat := 13)
    (dim : Bool := false) (on : Bool := false) : Array ChromeOp :=
  let th := s.theme
  let m := s.uiMetrics
  let hov := s.hoverPt.any fun (x, y) => r.contains x y
  let (bg, fg) := if primary then
    (if hov then
      s.theme.bgOr .buttonHoverBg (s.theme.bgOr .button th.accent.fg) else
        s.theme.bgOr .button th.accent.fg,
      ThemePalette.controlText th .button (s.theme.bgOr .button th.accent.fg))
    else
      (if hov then
        s.theme.bgOr .toolbarHoverBg th.editor.bg else
          s.theme.bgOr .buttonSecondary th.editor.bg,
            if dim then th.dim.fg else s.theme.fgOr .buttonSecondary th.editor.fg)
  let border := if primary then
    s.theme.bgOr .button th.accent.fg else if on then
      s.theme.fgOr .focusBorder th.accent.fg else s.theme.fgOr .buttonBorder th.borderLine
  #[.rect r.x r.y r.w r.h bg 4, .stroke r.x r.y r.w r.h border 1 4,
    .text
      (r.x +
        (r.w -
          min r.w
          (m.widthPt size
            (if on then
              700 else
                400) t)) / 2) (r.y + (r.h - min r.h (m.lineBox size)) / 2) t size fg
                  (if on then 700 else 400)]

/-- The y of text of `size` and `weight`, centered in `r`. -/
def mid (s : State) (r : PxRect) (size : Nat) (weight : Nat := 400) : Nat :=
  r.y + (r.h - min r.h (s.uiMetrics.lineBox size weight)) / 2

/-- `r` shrunk by `dx` and `dy` points on each side. -/
def inset (r : PxRect) (dx dy : Nat) : PxRect :=
  ⟨r.x + dx, r.y + dy, r.w - min r.w (2 * dx), r.h - min r.h (2 * dy)⟩

/-- True if the pointer is over `r`. -/
def hovered (s : State) (r : PxRect) : Bool := s.hoverPt.any fun (x, y) => r.contains x y

/-- A color chip in `r`: the color with a 1 point border. For the default color, it is an outline
with a diagonal line across it (the `·` of the cell list). -/
def chip (s : State) (r : PxRect) (c : Color) (radius : Nat := 2) : Array ChromeOp :=
  let line := s.theme.borderLine
  if c == .default then
    #[.stroke r.x r.y r.w r.h s.theme.dim.fg 1 radius,
      .line (r.x + 1) (r.y + r.h - min (r.y + r.h) 2) (r.x + r.w - min (r.x + r.w) 2) (r.y + 1)
        s.theme.dim.fg]
  else #[.rect r.x r.y r.w r.h c radius, .stroke r.x r.y r.w r.h line 1 radius]

/-- The error color of a failed ratio. -/
def errFg (s : State) : Color := s.theme.messageFg .error

/-- The text color of the list on a selected row. -/
def selFg (s : State) : Color := s.theme.fgOr .listActiveSel s.theme.editor.fg

/-- The toolbar and the page pills. -/
def headerOps (s : State) (G : Geo) : Array ChromeOp := Id.run do
  let th := s.theme
  let m := s.uiMetrics
  let rg := G.rg
  -- the failing pairs once for the counts of every pill
  let fs? := failuresNow? s
  let mut out : Array ChromeOp := #[]
  let t := rg.toolbar
  if !t.isEmpty then
    let b := G.pt t
    out := out.push (.rect b.x b.y b.w b.h th.editor.bg)
    let ts := tools s t.w fs?
    for (x, label, tool) in ts do
      let r := inset (G.pt ⟨t.x + x, t.y, label.length, 1⟩) 0 1
      out := out ++ button s r ((label.drop 1).dropEnd 1).toString
        (tool == .save || tool == .accept) 12
    -- the name and the counts as text over their cells; the Mode switch as a segmented control
    -- (the shown mode filled) and Follow macOS as a button marked when on
    let mode := shownMode s
    for (ix, n, txt, c?) in placedParts s t.w fs? do
      let ir := G.pt ⟨t.x + ix, t.y, if c?.isSome then n else t.w - min t.w ix, 1⟩
      match c? with
      | some (.mode md) =>
        let r := inset ir 0 1
        let on := md == mode
        -- the lit segment is a primary button: its text readable on its fill
        let litBg := s.theme.bgOr .button th.accent.fg
        let litFg := ThemePalette.controlText th .button litBg
        out := out.push (.rect r.x r.y r.w r.h (if on then litBg else if hovered s r then
            s.theme.bgOr .toolbarHoverBg th.editor.bg else
            s.theme.bgOr .buttonSecondary th.editor.bg) 4)
        let fg := if on then litFg else th.dim.fg
        out := out.push (.text (r.x + (r.w - min r.w (m.widthPt 12 600 txt)) / 2) (mid s r 12 600)
          txt 12 fg 600)
      | some .follow =>
        out := out ++ button s (inset ir 0 1) (txt.drop 2).toString false 12
          (dim := !s.themeFollow.on) (on := s.themeFollow.on)
      | some .contrast =>
        out := out ++ button s (inset ir 0 1) txt false 12
      | none =>
        -- the parts are measured in the UI font (`partW`), so no text is cut here
        if txt != "|" then
          out := out.push (.text ir.x (mid s ir 12) txt 12 th.dim.fg)
  let p := rg.pages
  if !p.isEmpty then
    let b := G.pt p
    out := out ++ #[.rect b.x b.y b.w b.h th.editor.bg,
      .rect b.x (b.y + b.h - min (b.y + b.h) 1) b.w 1 th.borderLine]
    let cur := s.cur.themeEd.page
    let form := pills.form s p.w fs?
    let narrow := form.isNone
    -- the filter: a field with the search icon, the prompt or the typed text, the caret while it
    -- takes typing, and `×` to clear it
    let te := s.cur.themeEd
    let (fw, ft) := filterField s p.w
    let fr := inset (G.pt ⟨p.x + 1, p.y, fw, 1⟩) 0 1
    out := out ++ #[.rect fr.x fr.y fr.w fr.h (s.theme.bgOr .input th.editor.bg) 3,
      .stroke fr.x fr.y fr.w fr.h (if te.filtering then th.accent.fg else th.borderLine) 1 3]
    let body := (ft.drop 2).toString
    let fg := if te.filter.isEmpty && !te.filtering then th.dim.fg else th.editor.fg
    if m.icons then
      out := out.push (.icon (Codicon.cp "search") (fr.x + 3) (mid s fr 12) 12 th.dim.fg)
    else out := out.push (.text (fr.x + 3) (mid s fr 12) "⌕" 12 th.dim.fg)
    out := out.push (.text (fr.x + 18) (mid s fr 12) body 12 fg)
    let x0 := filterSpan s p.w
    for (x, w, tb) in pills s p.w fs? do
      let r := inset (G.pt ⟨p.x + x, p.y, w, 1⟩) 0 1
      let on := tb == cur && (!narrow || w > 1)
      if on then
        out := out ++ #[.rect r.x r.y r.w r.h (s.theme.bgOr .listInactiveSel th.tabActiveBg) 4,
          .rect r.x (r.y + r.h - min (r.y + r.h) 2) r.w 2 th.tabUnderline]
      else if hovered s r then
        out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover th.tabActiveBg) 4)
      if narrow && w == 1 then
        let nm := if x == x0 then "chevron-left" else "chevron-right"
        if m.icons then
          out := out.push
            (.icon (Codicon.cp nm) (r.x + (r.w - min r.w 12) / 2) (mid s r 12) 12 th.dim.fg)
        else out := out.push (.text r.x (mid s r 12) (if x == x0 then "◂" else "▸") 12 th.dim.fg)
        continue
      let (n, label, dot, bad) := pills.pillParts s tb (form.getD true) fs?
      let label := if narrow then s!"{label} {n}/{ThemeSlot.Tab.all.size}" else label
      let ty := mid s r 12
      let mut x := r.x + 4
      if !narrow then
        out := out.push (.text x ty (toString n) 12 th.dim.fg)
        x := x + m.widthPt 12 400 (toString n) + 4
      let wt := if on then 600 else 400
      out := out.push (.text x ty label 12 (if on then th.editor.fg else th.dim.fg) wt)
      x := x + m.widthPt 12 wt label + 4
      if !dot.isEmpty then
        out := out.push (.text x ty dot 11 (s.theme.fgOr .listHighlight th.accent.fg) 600)
        x := x + m.widthPt 11 600 dot + 3
      if !bad.isEmpty then
        out := out.push (.text x ty bad 11 (if bad == "✗…" then th.dim.fg else errFg s) 600)
  return out

/-- What the ratio column of the list must have from the measured pairs, for each slot
(`ThemeSlot.index`):

* the worst measurable ratio and its target, for the foreground of the slot and for its background;
* `true` if any pair draws the slot or is owned by the slot.

This makes one pass over the pairs for each frame (`ratioCol` scans them for each row). -/
structure RatioTable where
  /-- The worst ratio and its target for the foreground of each slot. -/
  fg : Array (Option (Float × Float))
  /-- The same for the background of each slot. -/
  bg : Array (Option (Float × Float))
  /-- For each slot, true if a measured pair draws the slot or is owned by it. -/
  drawn : Array Bool
deriving Inhabited

/-- The ratio table of the measured pairs (`none` when the scenes are measured). With `high`, the
table uses the targets of the Contrast control at High. -/
def ratioTable (c : Cache) (high : Bool := false) : Option RatioTable := do
  let ps ← c.pairs
  let n := ThemeSlot.all.size
  let mut t : RatioTable :=
    { fg := Array.replicate n none, bg := Array.replicate n none, drawn := Array.replicate n false }
  let mark (t : RatioTable) (p : Paint.Paint) : RatioTable :=
    let t := match p.owner? with
      | some (k, _) => { t with drawn := t.drawn.setIfInBounds k.index true }
      | none => t
    match p.drawn with
    | .slot k _ | .viaDefault k _ => { t with drawn := t.drawn.setIfInBounds k.index true }
    | _ => t
  for p in ps do t := mark (mark t p.fg) p.bg
  let lower (a : Array (Option (Float × Float))) (i : Nat) (r target : Float) :=
    match a.getD i none with
    | some (w, _) => if r < w then a.setIfInBounds i (some (r, target)) else a
    | none => a.setIfInBounds i (some (r, target))
  for (p, r?) in c.scoredPairs do
    let some r := r? | continue
    if p.role == .surface || ThemeCheck.kindOf p r? != .judged then continue
    if let some (k, .fg) := paintSlot? p.fg then
      t := { t with fg := lower t.fg k.index r (p.role.target high) }
    if let some (k, .bg) := paintSlot? p.bg then
      t := { t with bg := lower t.bg k.index r (p.role.target high) }
  return t

/-- The ratio column of slot `k` from the table. This is the text of `ratioCol`. It is one of these:

* `…` during the measurement;
* `—` for a slot that no scene draws;
* the worst ratio with its verdict;
* empty without a measurable pair. -/
def ratioText? (t? : Option RatioTable) (k : ThemeSlot) : String :=
  match t? with
  | none => "…"
  | some t =>
    if !t.drawn.getD k.index false then "—" else
    match (if firstChannel k == .fg then t.fg else t.bg).getD k.index none with
    | some (r, target) => verdict r target
    | none => ""

/-- One row of the list column at cell row `y` (`rt?` is the ratio table). -/
def rowOps (s : State) (G : Geo) (y : Nat) (row : Row) (rt? : Option RatioTable := none) :
    Array ChromeOp := Id.run do
  let th := s.theme
  let m := s.uiMetrics
  let lr := G.rg.list
  let r := G.ptL ⟨lr.x, y, lr.w, 1⟩
  let te := s.cur.themeEd
  let sel := row.holds te.sel || match row with
    | .check i | .checkOn i => i == te.checkSel
    | _ => false
  let focused := s.focus == .editor
  let mut out : Array ChromeOp := #[]
  if sel then
    let rr := inset r 2 0
    out := out.push (.rect rr.x rr.y rr.w rr.h (if focused then
      s.theme.bgOr .listActiveSel th.tabActiveBg else
        s.theme.bgOr .listInactiveSel th.tabActiveBg) VsM.radiusSmall)
    if focused then
      out := out.push
        (.stroke rr.x rr.y rr.w rr.h (s.theme.fgOr .listFocusOutline th.accent.fg) 1
          VsM.radiusSmall)
  else if hovered s r && ((row.sel?).isSome || row matches .check _ | .checkOn _) then
    let rr := inset r 2 0
    out := out.push (.rect rr.x rr.y rr.w rr.h (s.theme.bgOr .listHover th.tabActiveBg)
      VsM.radiusSmall)
  let fg := if sel && focused then selFg s else s.theme.fgOr .sidebarFg th.editor.fg
  let (keyW, swX, srcX, ratioX) := rowCols lr
  let at_ (col w : Nat) : PxRect := G.ptL ⟨col, y, w, 1⟩
  let sw (col : Nat) : PxRect := inset (at_ col 1) 1 3
  let text (col w : Nat) (t : String) (size : Nat) (c : Color) (wt : Nat := 400) : ChromeOp :=
    let q := at_ col w
    .text q.x (mid s q size wt) (m.ellipsize size wt t q.w) size c wt
  let ratio (t : String) (c : Color) (wt : Nat) : ChromeOp :=
    let q := at_ ratioX (lr.x + lr.w - min (lr.x + lr.w) ratioX)
    let w := m.widthPt 11 wt t
    .text (q.x + q.w - min (q.x + q.w) (w + 6)) (mid s q 11 wt) t 11 c wt
  match row with
  | .heading h =>
    out := out.push (text (lr.x + 1) (lr.w - 1) h.toUpper 11 th.dim.fg 700)
  | .slot k =>
    let st := s.themeSpec.get k
    let mk := marker s k
    let mc := if mk == '●' then s.theme.fgOr .listHighlight th.accent.fg else th.dim.fg
    out := out.push (text lr.x 2 (String.singleton mk) 12 mc (if mk == '●' then 700 else 400))
    out := out.push (text (lr.x + 2) keyW k.key 12 fg)
    if k.paints.usesFg then out := out ++ chip s (sw swX) st.fg
    out := out ++ chip s (sw (swX + 1)) st.bg
    if k.paints.usesFg || k.paints.usesBg then
      out := out.push (text srcX srcW (sourceOf s k) 11 th.dim.fg)
    let rc := ratioText? rt? k
    if !rc.isEmpty then
      out := out.push (if rc.endsWith "✗" then ratio rc (errFg s) 600 else ratio rc th.dim.fg 400)
  | .seed sd =>
    let c := seedColor s sd
    out := out.push (text lr.x 2 "·" 12 th.dim.fg)
    out := out.push (text (lr.x + 2) keyW sd.label 12 fg)
    out := out ++ chip s (inset (G.ptL ⟨swX, y, 2, 1⟩) 1 3) c
    if c matches .rgb .. then out := out.push (text srcX srcW (colorText c) 11 th.dim.fg)
    if sd != .background then
      if let (some a, some b) := (s.seedRgb? sd, s.seedRgb? .background) then
        out := out.push (ratio (ratioText (Ideil.Core.Color.contrast a b)) th.dim.fg 400)
  | .check i =>
    -- the ratio now in the error colour, then after Fix and the ink
    out := out.push (text lr.x 2 "✗" 12 (errFg s) 700)
    let line := checkLine te i
    let now := (line.splitOn " ").headD ""
    let nowW := m.widthPt 12 600 now
    let q := at_ (lr.x + 2) (lr.w - min lr.w 3)
    out := out.push (.text q.x (mid s q 12 600) now 12 (errFg s) 600)
    let rest := (line.drop now.length).toString
    out := out.push (.text (q.x + nowW) (mid s q 12) (m.ellipsize 12 400 rest (q.w - min q.w nowW))
      12 fg)
  | .checkOn i =>
    let (bw, bx) := fixButton lr.w
    out := out.push (text (lr.x + 2) (bx - min bx 3) (checkOnLine te i) 11 th.dim.fg)
    if fixable te i then
      out := out ++ button s (inset (at_ (lr.x + bx) bw) 0 2) "Fix" true 11
  | .note t => out := out.push (text (lr.x + 1) (lr.w - min lr.w 2) t 11 th.dim.fg)
  | .controls =>
    for (x, label, c) in controls te do
      let on := c == .depth && te.depthCaps?.isSome
      out := out ++ button s (inset (at_ (lr.x + x) label.length) 0 2)
        ((label.drop 1).dropEnd 1).toString false 11 (on := on)
  return out

/-- The list column: its rows from `listTop`, and the divider. -/
def listOps (s : State) (G : Geo) : Array ChromeOp := Id.run do
  let th := s.theme
  let lr := G.rg.list
  if lr.isEmpty then return #[]
  let b := G.pt lr
  let mut out : Array ChromeOp := #[.rect b.x b.y b.w b.h (s.theme.bgOr .sidebar th.editor.bg)]
  let rs := pageRows s.cur.themeEd s.cur.themeEd.page
  let top := listTop s G.rg
  let rt? := (cache? s).bind (ratioTable · s.contrastHigh)
  -- scrolled by part of a row: the rows moved up and clipped, the next row shown in part
  let n := if G.up > 0 then lr.h + 1 else lr.h
  let mut rowsOps : Array ChromeOp := #[]
  for i in [0:n] do
    if let some row := rs[top + i]? then rowsOps := rowsOps ++ rowOps s G (lr.y + i) row rt?
  out := if G.up > 0 then (out.push (.clip b.x b.y b.w b.h) ++ rowsOps).push .unclip
    else out ++ rowsOps
  let d := G.rg.divider
  if !d.isEmpty then
    let db := G.pt d
    out := out ++ #[.rect db.x db.y db.w db.h th.editor.bg,
      .rect (db.x + db.w / 2) db.y 1 db.h th.borderLine]
  return out

/-- The card under the selected row: the widget, the title with its close button, and the value.
Also the pair lines below the strips (GUI) and the controls of its last row. -/
def cardOps (s : State) (G : Geo) : Array ChromeOp := Id.run do
  let some cr := cardRect? s G.rg | return #[]
  let th := s.theme
  let m := s.uiMetrics
  let b := G.ptL cr
  let wbg := s.theme.bgOr .widget th.tabActiveBg
  let wfg := s.theme.fgOr .widget th.editor.fg
  let line := s.theme.fgOr .widgetBorder th.borderLine
  let mut out : Array ChromeOp :=
    #[.shadow b.x b.y b.w b.h (.rgb 0 0 0) 6 12 36, .rect b.x b.y b.w b.h wbg 6,
      .stroke b.x b.y b.w b.h line 1 6]
  let te := s.cur.themeEd
  let ls := cardLines s
  let rowR (i : Nat) (c0 : Nat := 1) (w : Nat := cr.w - min cr.w 2) : PxRect :=
    G.ptL ⟨cr.x + c0, cr.y + i, w, 1⟩
  -- the title and its close button
  let t0 := rowR 0 1 (cr.w - min cr.w 4)
  out := out.push (.text t0.x (mid s t0 13 600) (m.ellipsize 13 600 te.sel.name t0.w) 13 wfg 600)
  let xr := G.ptL ⟨cr.x + cr.w - min cr.w 2, cr.y, 2, 1⟩
  if hovered s xr then
    out := out.push (.rect xr.x xr.y xr.w xr.h (s.theme.bgOr .toolbarHoverBg wbg) VsM.radiusSmall)
  if m.icons then
    out := out.push (.icon (Codicon.cp "close") (xr.x + (xr.w - min xr.w 14) / 2) (mid s xr 14) 14
      (s.theme.fgOr .iconFg wfg))
  -- the value: a chip and its text
  if cr.h > 2 then
    let vr := rowR 1 1
    let c := match te.sel with
      | .seed sd => seedColor s sd
      | .slot k ch => let st := s.themeSpec.get k; if ch == .fg then st.fg else st.bg
    let cw := 2 * G.px.geom.cellW / 100
    out := out ++ chip s ⟨vr.x, vr.y + 3, cw, vr.h - min vr.h 6⟩ c
    let tx := vr.x + cw + 6
    out := out.push
      (.text tx (mid s vr 12) (m.ellipsize 12 400 ((ls.getD 1 "").trimAsciiStart.toString)
        (vr.x + vr.w - min (vr.x + vr.w) tx)) 12 wfg)
  -- the pair lines: under the three strips in the GUI (the strips are the picker's painter's)
  let first := 2 + (if s.frontEnd == .gui then stripRows else 0)
  let k := (cardRows te.sel).size
  let body := ls.extract 2 (ls.size - min ls.size k)
  for i in [first:cr.h - min cr.h k] do
    let some t := body[i - first]? | break
    let r := rowR i
    let bad := t.endsWith "✗" || (t.splitOn "✗ ·").length > 1
    out := out.push (.text r.x (mid s r 12) (m.ellipsize 12 400 t.trimAsciiStart.toString r.w) 12
      (if bad then errFg s else wfg))
  -- the control rows at the foot
  if cr.h > k then
    let y0 := cr.y + cr.h - k
    out := out.push (.rect (b.x + 6) (G.ptL ⟨cr.x, y0, 1, 1⟩).y (b.w - min b.w 12) 1 line)
    for (e, x, w, a) in cardActions te.sel do
      if x + w > cr.w then continue
      let r := inset (G.ptL ⟨cr.x + x, cr.y + cr.h - 1 - e, w, 1⟩) 0 2
      out := out ++ button s r a.texts.2 (a == .colour) 11
  return out

/-- The tray: the seed chips, and the ladder with the ratio of each step against `S0`. -/
def trayOps (s : State) (G : Geo) : Array ChromeOp := Id.run do
  let tr := G.rg.tray
  if tr.isEmpty then return #[]
  let th := s.theme
  let b := G.pt tr
  let mut out : Array ChromeOp := #[.rect b.x b.y b.w b.h th.editor.bg,
    .rect b.x b.y b.w 1 th.borderLine]
  let label (row : Nat) (t : String) : ChromeOp :=
    let r := G.pt ⟨tr.x, tr.y + row, 7, 1⟩
    .text (r.x + 4) (mid s r 10 700) t 10 th.dim.fg 700
  out := out.push (label 0 "SEEDS")
  let te := s.cur.themeEd
  let focused := s.focus == .editor
  for (row, x, sd) in chips tr.w do
    if row ≥ tr.h || x + 2 > tr.w then continue
    let r := inset (G.pt ⟨tr.x + x, tr.y + row, sd.label.length + 3, 1⟩) 0 1
    if te.sel == .seed sd then
      out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listActiveSel th.tabActiveBg) 4)
      if focused then
        out := out.push (.stroke r.x r.y r.w r.h (s.theme.fgOr .listFocusOutline th.accent.fg) 1 4)
    else if hovered s r then
      out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover th.tabActiveBg) 4)
    out := out ++ chip s (inset (G.pt ⟨tr.x + x, tr.y + row, 2, 1⟩) 1 3) (seedColor s sd) 3
    let lr := G.pt ⟨tr.x + x + 3, tr.y + row, sd.label.length, 1⟩
    out := out.push (.text lr.x (mid s lr 12) sd.label 12
      (if te.sel == .seed sd && focused then selFg s else th.editor.fg))
  if tr.h < 4 then return out
  out := out.push (label 2 "LADDER")
  let lad := ladder s
  let s0 := (lad[0]?.map (·.2)).getD ⟨0, 0, 0⟩
  let mut x := 7
  for (st, c) in lad do
    if x + 6 > tr.w then break
    let lr := G.pt ⟨tr.x + x, tr.y + 2, 2, 1⟩
    out := out.push (.text lr.x (mid s lr 10) st.label 10 th.dim.fg)
    out := out ++ chip s (inset (G.pt ⟨tr.x + x + 2, tr.y + 2, 3, 1⟩) 0 2) (ThemeRules.ofRgb c) 3
    let rr := G.pt ⟨tr.x + x, tr.y + 3, 6, 1⟩
    out := out.push
      (.text rr.x (mid s rr 10) (ratioText (Ideil.Core.Color.contrast c s0)) 10 th.dim.fg)
    x := x + 6
  -- the Pair control at the ladder row's end
  if let some (px, label) := pairCtl tr.w then
    let r := inset (G.pt ⟨tr.x + px, tr.y + 2, label.length, 1⟩) 0 1
    out := out ++ button s r "Pair  P" false 12 (on := te.pairView)
  return out

/-- The hint row: the message of the designer, or otherwise the keys. -/
def hintOps (s : State) (G : Geo) : Array ChromeOp :=
  let hr := G.rg.hint
  if hr.isEmpty then #[] else
  let th := s.theme
  let b := G.pt hr
  let te := s.cur.themeEd
  let (t, c, wt) := if te.hint.isEmpty then (pageKeys s, th.dim.fg, 400)
    else (te.hint, th.editor.fg, 600)
  #[.rect b.x b.y b.w b.h th.editor.bg,
    .text (b.x + 6) (mid s b 11 wt) (s.uiMetrics.ellipsize 11 wt t (b.w - min b.w 12)) 11 c wt]

/-- The ops of the designer in points: toolbar, pills, list, card, tray and hint row. Empty outside
the designer. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp :=
  match geo? s l with
  | none => #[]
  | some G =>
    let sl := match slider? s G with
      | some sl =>
        ListSlider.ops s sl .designer (G.pt G.rg.list) (s.theme.bgOr .sidebar s.theme.editor.bg)
      | none => #[]
    headerOps s G ++ listOps s G ++ cardOps s G ++ sl ++ trayOps s G ++ hintOps s G

/-- The cell that a point on the designer stands for: none. Its parts are drawn over their cells,
which take the presses. -/
def cellAt? (_s : State) (_x _y : Nat) (_l : Layout := layout _s) (_G? : Option Geo := none) :
    Option (Nat × Nat) := none

/-- The name of a region as a target: without ` bar`, in lower case, with a space or comma as `-`.
Examples: `status bar` → `status`, `editor, line 3` → `editor-line-3`. -/
def regionSlug (n : String) : String :=
  let n := if n.endsWith " bar" then (n.dropEnd 4).toString else n
  (n.replace ", " " ").map fun c => if c == ' ' || c == ',' then '-' else c.toLower

/-- The word of a channel in target names. -/
def chWord : Paint.Channel → String
  | .fg => "fg"
  | .bg => "bg"

/-- The regions of the preview as targets, `theme.preview:<region>`. They come from the region table
of the visible scene (`Scene.regionsOf`), never from the decode. Each is cut to the part of the
scene that the preview shows. For the composed scene, they are in scene points moved to the origin
of the preview. Otherwise, they are in scene cells.

There is also `theme.preview.slot:<key>.<fg|bg>` for each slot channel of the visible page that the
scene draws. This is a one-point target where a click names the channel (`clickPlace?`, from the
decode). -/
def previewTargets (s : State) (G : Geo) : Array (String × PxRect) := Id.run do
  let pr := G.rg.preview
  let some c := cache? s | return #[]
  let some port := s.cur.themeEd.port | return #[]
  if pr.isEmpty then return #[]
  -- the visible page's slots: a place of the scene where a click names the slot
  let slots := ThemeSlot.onTab s.cur.themeEd.page
  if c.inPoints then
    let p := G.pt pr
    let mut out := #[("theme.preview", p)]
    for (bx, n) in port.regions do
      if bx.x ≥ p.w || bx.y ≥ p.h || bx.isEmpty then continue
      out := out.push (s!"theme.preview:{regionSlug n}",
        ⟨p.x + bx.x, p.y + bx.y, min bx.w (p.w - bx.x), min bx.h (p.h - bx.y)⟩)
    for k in slots do
      for ch in [Paint.Channel.fg, .bg] do
        if let some ((x, y), _) := clickPlace? c.map true k ch then
          if x < p.w && y < p.h then
            out := out.push (s!"theme.preview.slot:{k.key}.{chWord ch}", ⟨p.x + x, p.y + y, 1, 1⟩)
    return out
  let w := min c.frame.cols pr.w
  let h := min c.frame.rows pr.h
  let mut out := #[("theme.preview", G.pt ⟨pr.x, pr.y, w, h⟩)]
  for (bx, n) in port.regions do
    if bx.x ≥ w || bx.y ≥ h || bx.isEmpty then continue
    let bw := min bx.w (w - bx.x)
    let bh := min bx.h (h - bx.y)
    out := out.push (s!"theme.preview:{regionSlug n}", G.pt ⟨pr.x + bx.x, pr.y + bx.y, bw, bh⟩)
  for k in slots do
    for ch in [Paint.Channel.fg, .bg] do
      if let some ((x, y), _) := clickPlace? c.map false k ch then
        if x < w && y < h then
          out :=
            out.push (s!"theme.preview.slot:{k.key}.{chWord ch}", G.pt ⟨pr.x + x, pr.y + y, 1, 1⟩)
  return out

/-- The named targets of the designer, in points:

* `theme.button:<label>` and `theme.tab:<n>` (when narrow, also `theme.tab:prev` and
  `theme.tab:next`);
* `theme.list`, and `theme.slot:<key>` and `theme.row:seed:<key>` for each drawn row;
* on the Check page, `theme.check:<i>` for the first line of each failure, `theme.check.fix:<i>` for
  its Fix button, and `theme.check.button:<depth|fixall|fit>`;
* `theme.card`, `theme.card.close` and `theme.card.button:<label>`;
* `theme.strip:<L|C|h>` with `.minus` and `.plus` (GUI);
* `theme.seed:<key>`, `theme.ladder:<step>`, `theme.probe` and `theme.hint`;
* the sides of the Mode switch, `theme.mode:dark` and `theme.mode:light`, and `theme.follow`;
* `theme.pair` of the tray, and `theme.preview.other`, the second preview of the Pair view;
* the regions of the preview (`previewTargets`). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some G := geo? s l | return #[]
  let rg := G.rg
  let mut out : Array (String × PxRect) := #[]
  if !rg.toolbar.isEmpty then
    for (x, label, _) in tools s rg.toolbar.w do
      out := out.push (s!"theme.button:{((label.drop 1).dropEnd 1).toString}",
        G.pt ⟨rg.toolbar.x + x, rg.toolbar.y, label.length, 1⟩)
    for (x, w, c) in headerCtls s rg.toolbar.w do
      let n := match c with
        | .mode md => s!"theme.mode:{md.key}"
        | .follow => "theme.follow"
        | .contrast => "theme.contrast"
      out := out.push (n, G.pt ⟨rg.toolbar.x + x, rg.toolbar.y, w, 1⟩)
  let fs? := failuresNow? s
  let narrow := (pills.form s rg.pages.w fs?).isNone
  if !rg.pages.isEmpty then
    let (fw, ft) := filterField s rg.pages.w
    out := out.push ("theme.filter", G.pt ⟨rg.pages.x + 1, rg.pages.y, fw, 1⟩)
    if ft.endsWith " ×" then
      out := out.push ("theme.filter.clear",
        G.pt ⟨rg.pages.x + 1 + fw - min fw (filterClearW s), rg.pages.y, filterClearW s, 1⟩)
    let x0 := filterSpan s rg.pages.w
    for (x, w, tb) in pills s rg.pages.w fs? do
      let n := if narrow && w == 1 then (if x == x0 then "prev" else "next")
        else toString (pageIndex tb + 1)
      out := out.push (s!"theme.tab:{n}", G.pt ⟨rg.pages.x + x, rg.pages.y, w, 1⟩)
  if !rg.list.isEmpty then
    out := out.push ("theme.list", G.pt rg.list)
    let te := s.cur.themeEd
    let rs := pageRows te te.page
    let top := listTop s rg
    for i in [0:rg.list.h] do
      let y := rg.list.y + i
      let r := G.ptL ⟨rg.list.x, y, rg.list.w, 1⟩
      match rs[top + i]? with
      | some (.slot k) => out := out.push (s!"theme.slot:{k.key}", r)
      | some (.seed sd) => out := out.push (s!"theme.row:seed:{sd.key}", r)
      | some (.check j) => out := out.push (s!"theme.check:{j}", r)
      | some (.checkOn j) =>
        let (bw, bx) := fixButton rg.list.w
        if fixable te j then
          out := out.push (s!"theme.check.fix:{j}", G.ptL ⟨rg.list.x + bx, y, bw, 1⟩)
      | some .controls =>
        for (x, label, c) in controls te do
          let n := match c with | .depth => "depth" | .fixAll => "fixall" | .fit => "fit"
          out := out.push (s!"theme.check.button:{n}", G.ptL ⟨rg.list.x + x, y, label.length, 1⟩)
      | _ => pure ()
  if let some cr := cardRect? s rg then
    out := out.push ("theme.card", G.ptL cr)
    out := out.push ("theme.card.close", G.ptL ⟨cr.x + cr.w - min cr.w 2, cr.y, 2, 1⟩)
    for (e, x, w, a) in cardActions s.cur.themeEd.sel do
      if e + 1 > cr.h then continue
      out := out.push (s!"theme.card.button:{a.texts.2.replace "…" ""}",
        G.ptL ⟨cr.x + x, cr.y + cr.h - 1 - e, w, 1⟩)
    if s.frontEnd == .gui && (selRgb? s).isSome then
      let (x0, n, minus, plus) := stripCols cr.w
      for k in Comp.all do
        if k.row + (cardRows s.cur.themeEd.sel).size ≥ cr.h then continue
        let y := cr.y + k.row
        out := out ++ #[(s!"theme.strip:{k.label}", G.ptL ⟨cr.x + x0, y, n, 1⟩),
          (s!"theme.strip:{k.label}.minus", G.ptL ⟨cr.x + minus, y, 1, 1⟩),
          (s!"theme.strip:{k.label}.plus", G.ptL ⟨cr.x + plus, y, 1, 1⟩)]
  if !rg.tray.isEmpty then
    for (row, x, sd) in chips rg.tray.w do
      if row ≥ rg.tray.h then continue
      out := out.push (s!"theme.seed:{sd.key}",
        G.pt ⟨rg.tray.x + x, rg.tray.y + row, sd.label.length + 3, 1⟩)
  if rg.tray.h ≥ 4 then
    let mut x := 7
    for (st, _) in ladder s do
      if x + 6 > rg.tray.w then break
      out := out.push (s!"theme.ladder:{st.label}", G.pt ⟨rg.tray.x + x, rg.tray.y + 2, 6, 2⟩)
      x := x + 6
    if let some (px, label) := pairCtl rg.tray.w then
      out := out.push ("theme.pair", G.pt ⟨rg.tray.x + px, rg.tray.y + 2, label.length, 1⟩)
  if !rg.probe.isEmpty then out := out.push ("theme.probe", G.pt rg.probe)
  if !rg.other.isEmpty then out := out.push ("theme.preview.other", G.pt rg.other)
  if !rg.hint.isEmpty then out := out.push ("theme.hint", G.pt rg.hint)
  if let some sl := slider? s G then
    out := out ++ #[("theme.slider", sl.thumb), ("theme.slider.track", sl.band)]
  return out ++ previewTargets s G

end Ideil.UI.PxThemeEd
