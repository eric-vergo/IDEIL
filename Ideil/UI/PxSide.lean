import Ideil.UI.View
import Ideil.UI.IconGap  -- round 5 V5
import Ideil.UI.PxIcons
import Ideil.UI.RunTreeOps  -- round 5 V7: the inline name input

/-!
# The activity bar and the side bar in pixels (round 5 V3)

`docs/decisions/WP5-V3-chrome.md`, "Activity bar" and "Side bar".

**Activity bar** (VS Code's floating card, 44 wide): Explorer, Search, Source Control (badge: the
changed files), Blueprint; the gear at the bottom. Codicons 24 in `activityBar.inactiveForeground`,
the active view (Explorer while the side bar shows) in `activityBar.foreground` on
`activityBar.activeBackground` (a rounded 32 square, the modern UI's active item). A press is an
action (`actionAt?`): Explorer toggles the side bar, Search is Find in Files, Source Control opens the
git menu (as a press on the status bar's branch), Blueprint is Blueprint: Open, the gear opens the
`≡` menu (as a press on the command bar's `≡`).

**Side bar**: the 35 point title (`EXPLORER`, 11 points; New File / New Folder / Refresh on hover),
then one 22 point row per row of the reducer's side bar (`Layout.pxSidebar` cut it to them): the
tree (the root as the folder's section header: 11 points bold uppercase with its twistie; entries
indented 8 per level, a twistie 16 for folders, the file icon 16, the label 13, the git letter
coloured at the right), the OUTLINE section (its header, the symbols with their kind icons).
Selection: `list.activeSelectionBackground` with the focus outline while the tree is focused, else
the active file's row in `list.inactiveSelectionBackground`; the row under the pointer
`list.hoverBackground`; indent guides while the pointer is over the tree (VS Code's `onHover`).
Rows map to their cells (`cellAt?`), so every cell rule (select, open, expand, menus, drag) applies.
-/

namespace Ideil.UI.PxSide

open Ideil.Term

def cpChevR : Nat := Codicon.cp "chevron-right"
def cpChevD : Nat := Codicon.cp "chevron-down"
def cpNewFile : Nat := Codicon.cp "new-file"
def cpNewFolder : Nat := Codicon.cp "new-folder"
def cpRefresh : Nat := Codicon.cp "refresh"
def cpNamespace : Nat := Codicon.cp "symbol-namespace"
def cpFunction : Nat := Codicon.cp "symbol-method"
def cpSection : Nat := Codicon.cp "symbol-structure"

def bgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).bg with | .default => d | c => c
def fgOf (s : State) (x : ThemeSlot) (d : Color) : Color := match (s.theme.get x).fg with | .default => d | c => c
def hovered (s : State) (r : PxRect) : Bool := s.hoverPt.any fun (x, y) => r.contains x y

/-! ## Activity bar -/

inductive Item | explorer | search | scm | blueprint | settings
deriving Repr, BEq, Inhabited

def Item.key : Item → String
  | .explorer => "explorer" | .search => "search" | .scm => "scm" | .blueprint => "blueprint" | .settings => "settings"

def Item.icon : Item → Nat
  | .explorer => Codicon.files | .search => Codicon.search | .scm => Codicon.sourceControl
  | .blueprint => Codicon.book | .settings => Codicon.gear

/-- The items and their 44 point boxes (the gear at the bottom). -/
def items (p : PxLayout) : Array (Item × PxRect) :=
  let a := p.activity
  if a.isEmpty then #[] else
  let top := [Item.explorer, .search, .scm, .blueprint].toArray.mapIdx fun k it =>
    (it, (⟨a.x, a.y + k * VsM.actItemH, a.w, VsM.actItemH⟩ : PxRect))
  top.push (.settings, ⟨a.x, a.y + a.h - min (a.y + a.h) VsM.actItemH, a.w, VsM.actItemH⟩)

/-- The Source Control badge: the changed files. -/
def scmCount (s : State) : Nat := s.git.marks.size

def activityOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let m := s.uiMetrics
  if !m.icons then return #[]
  let fgA := fgOf s .activityBar s.theme.editor.fg
  let fgI := fgOf s .activityBarInactiveFg s.theme.dim.fg
  -- round 5 V4: modern UI's items: active `modernActivityBarItem.activeBackground` = `list.inactiveSelectionBackground`
  -- with its foreground (#EDEDED), hovered `list.hoverBackground` / `list.hoverForeground`; the 24 point icon
  -- centred in the 36 point action of the 44 card (x 14: lane 4 + (36 − 24) / 2), the indicator 32 r4
  let actBg := bgOf s .listInactiveSel (bgOf s .activityBarActiveBg s.theme.tabActiveBg)
  let mut out := #[]
  for (it, r) in items p do
    let active := it == .explorer && !p.sidebar.isEmpty
    let hov := hovered s r
    let (ix, iy) := (r.x + 10, r.y + (r.h - 24) / 2)
    if active || hov then
      out := out.push (.rect (ix - 4) (iy - 4) 32 32 (if active then actBg else bgOf s .listHover actBg) VsM.radiusSmall)
    out := out.push (.icon it.icon ix iy 24 (if active then fgOf s .listInactiveSel fgA else if hov then fgOf s .listHover fgA else fgI))
    if it == .scm && scmCount s > 0 then
      let t := toString (scmCount s)
      let tw := m.widthPt 9 600 t
      let bw := max 16 (tw + 8)
      let (bx, by0) := (ix + 24 - 10, iy + 24 - 12)
      out := out.push (.rect bx by0 bw 16 (bgOf s .badge s.theme.accent.fg) 8)
      out := out.push (.text (bx + (bw - tw) / 2) (by0 + (16 - min 16 (m.lineBox 9)) / 2) t 9 (fgOf s .badge (.rgb 255 255 255)) 600)
  return out

/-! ## Side bar -/

/-- The side bar's title row (35 points, inside the card). -/
def titleRect (p : PxLayout) : PxRect := ⟨p.sidebar.x, p.sidebar.y + 1, p.sidebar.w, VsM.paneTitleH⟩

/-- The point rectangle of the side bar's row `k` (0: the reducer's `sidebar.y`). -/
def rowRect (p : PxLayout) (k : Nat) : PxRect :=
  ⟨p.sidebar.x + 1, p.sidebar.y + 1 + VsM.paneTitleH + k * VsM.rowH, p.sidebar.w - min p.sidebar.w 2, VsM.rowH⟩

/-- The title's actions (New File, New Folder, Refresh), right-aligned, 22 square, 4 apart. -/
def titleActions (p : PxLayout) : Array (Command × Nat × PxRect) :=
  let t := titleRect p
  let y := t.y + (t.h - min t.h 22) / 2
  let x0 := t.x + t.w - min (t.x + t.w) (8 + 3 * 26)
  #[(.treeNewFile, cpNewFile, ⟨x0, y, 22, 22⟩), (.treeNewFolder, cpNewFolder, ⟨x0 + 26, y, 22, 22⟩),
    (.refreshTree, cpRefresh, ⟨x0 + 52, y, 22, 22⟩)]

/-- One label row: twistie (`some open`), icon, label, the right-hand mark. -/
structure Row where
  depth : Nat
  twistie : Option Bool := none
  icon : Option (Nat × Color) := none
  label : String
  fg : Color
  weight : Nat := 400
  size : Nat := 13
  right : String := ""
  rightFg : Color := .default
  header : Bool := false
  selected : Bool := false
  active : Bool := false
  /-- Round 5 V7: the inline name input (`label` its text). -/
  input : Bool := false
deriving Inhabited

/-- The rows the reducer's side bar shows (`FileTree.draw`'s rows and the OUTLINE section). -/
def rows (s : State) (l : Layout) : Array Row := Id.run do
  let th := s.theme
  let t := s.tree
  let fg := fgOf s .sidebarFg th.editor.fg
  let orc := Chrome.outlineRect s l
  let treeH := l.sidebar.h - orc.h
  let abs := fun (q : System.FilePath) => FileTree.absOf s.tree.cwd q
  let dirty := s.allDocs.filterMap fun d => if d.doc.dirty then some (abs d.doc.path) else none
  let activeP := abs s.doc.path
  let mut out : Array Row := #[]
  let rs := t.rows
  -- round 5 V7: the inline name input (on its row, or a row inserted under its folder)
  let ti? := s.treeInline?
  let query := match s.overlay with | some (.quickPick q) => q.query | _ => ""
  for r in [0:treeH] do
    let i := t.scroll + r - (match ti? with | some ti => if ti.inserted && r > ti.row then 1 else 0 | none => 0)
    if let some ti := ti? then
      if r == ti.row then
        let (ic, tw) := if ti.isDir then ((PxIcons.folder false, fgOf s .iconFg th.dim.fg), some false) else (PxIcons.ofName (if query.isEmpty then "file" else query), none)
        out := out.push { depth := ti.depth - min ti.depth 1, twistie := tw, icon := some ic, label := query, fg, input := true,
                          selected := false }
        continue
    match rs[i]? with
    | none =>
      if r == 0 && t.root.toString.isEmpty then out := out.push { depth := 0, label := "You have not yet opened a folder.", fg := th.dim.fg }
      else out := out.push { depth := 0, label := "", fg }
    | some row =>
      let n := row.node
      let gm := s.git.markOf n.path
      let (right, rfg) := match gm with
        | some g => (String.singleton (if g == GitMark.untracked then 'U' else g.glyph), (g.style th).fg)
        | none => if n.isDir && s.git.dirs.contains n.path then ("•", th.dim.fg) else ("", .default)
      let right := if !n.isDir && dirty.contains n.path then (if right.isEmpty then "●" else right ++ " ●") else right
      let lfg := match gm with | some g => (g.style th).fg | none => fg
      if row.depth == 0 && n.isDir then
        -- round 5 V4: modern UI's pane headers: 12 point semibold, not uppercase (the workspace
        -- folder's name as it is: `.preserve-workspace-name-case`)
        out := out.push { depth := 0, twistie := some n.expanded, label := n.name, fg, weight := 600, size := 12,
                          header := true, selected := s.focus == Focus.sidebar && i == t.sel }
      else
        out := out.push { depth := row.depth - min row.depth 1, twistie := if n.isDir then some n.expanded else none,
                          icon := some (if n.isDir then (PxIcons.folder n.expanded, fgOf s .iconFg th.dim.fg) else PxIcons.ofName n.name),
                          label := n.name, fg := lfg, right, rightFg := rfg,
                          selected := s.focus == Focus.sidebar && i == t.sel, active := !n.isDir && n.path == activeP }
  -- the OUTLINE section
  if !orc.isEmpty then
    out := out.push { depth := 0, twistie := some s.outlineOpen, label := "Outline", fg, weight := 600, size := 12, header := true }
    if s.outlineOpen then
      let ss := s.cur.symbols
      let body := orc.h - 1
      if ss.isEmpty then
        -- F-12 (QA8-102): nothing on a tab that is not text (`State.outlineEmptyText`)
        out := out.push { depth := 0, label := if s.outlineEmptyText.isNone then "" else "No symbols found in this document.", fg := th.dim.fg }
        for _ in [1:body] do out := out.push { depth := 0, label := "", fg }
      else
        let cur := Chrome.currentSymbol? s
        let sc := Chrome.outlineScroll s body
        for k in [0:body] do
          match ss[sc + k]? with
          | some x =>
            let ic := match x.kind with
              | "namespace" => (cpNamespace, fgOf s .iconFg th.dim.fg)
              | "section" => (cpSection, fgOf s .iconFg th.dim.fg)
              | _ => (cpFunction, PxIcons.purple)
            out := out.push { depth := x.depth, icon := some ic, label := x.name, fg, active := cur == some (sc + k) }
          | none => out := out.push { depth := 0, label := "", fg }
  return out

/-- Round 5 V4: modern UI's pane headers are 28 high (`applyPaneHeaderSize`), list rows 22. -/
def headerH : Nat := 28

/-- Round 5 V4: the point rectangle of row `k` given the rows' header flags (a header 28 high). -/
def rowRectH (p : PxLayout) (hdr : Array Bool) (k : Nat) : PxRect := Id.run do
  let mut y := p.sidebar.y + 1 + VsM.paneTitleH
  for j in [0:k] do y := y + (if hdr.getD j false then headerH else VsM.rowH)
  return ⟨p.sidebar.x + 1, y, p.sidebar.w - min p.sidebar.w 2, if hdr.getD k false then headerH else VsM.rowH⟩

/-- The rows' header flags of the frame. -/
def headerFlags (s : State) : Array Bool := (rows s (layout s)).map (·.header)

/-- The rectangle of row `k` in the frame (the headers 28 high). -/
def rowRectS (s : State) (p : PxLayout) (k : Nat) : PxRect := rowRectH p (headerFlags s) k

/-- Round 5 V7: the label's x of a row (the icon's gap after it). -/
def inputX (m : UiMetrics) (r : Row) (rr : PxRect) : Nat :=
  let x0 := rr.x + IconGap.treeIndent r.depth
  IconGap.labelX m .label (x0 + IconGap.twistieBox)

/-- Round 5 V7: the inline input's box in row `rr` from the label's x. -/
def inputRect (rr : PxRect) (x : Nat) : PxRect := ⟨x, rr.y + 1, rr.x + rr.w - min (rr.x + rr.w) (x + 4), VsM.rowH - 2⟩

/-- Round 5 V7: VS Code's input validation colours (`inputValidation.*`, Dark 2026 / Light 2026):
background, border, foreground for an error (`true`) or a warning. -/
def validationColors (s : State) (err : Bool) : Color × Color × Color :=
  let light := match s.theme.editor.bg with | .rgb r g b => r.toNat + g.toNat + b.toNat > 384 | _ => false
  if !light then
    if err then (.rgb 0x3A 0x1D 0x1D, .rgb 0xBE 0x11 0x00, .rgb 0xBF 0xBF 0xBF)
    else (.rgb 0x35 0x2A 0x05, .rgb 0xB8 0x95 0x00, .rgb 0xBF 0xBF 0xBF)
  else if err then (.rgb 0xFD 0xED 0xED, .rgb 0xAD 0x07 0x07, .rgb 0x20 0x20 0x20)
  else (.rgb 0xFD 0xF6 0xE3, .rgb 0xB6 0x95 0x00, .rgb 0x20 0x20 0x20)

/-- Round 5 V7: the inline input: the box (its border the message's when there is one), the text
(selected while `selectAll`), clipped to the box. -/
def inputOps (s : State) (b : PxRect) (text : String) : Array ChromeOp := Id.run do
  let m := s.uiMetrics
  let th := s.theme
  let fg := fgOf s .input th.editor.fg
  let border := match s.treeInlineMsg? with
    | some (_, err) => (validationColors s err).2.1
    | none => fgOf s .focusBorder th.accent.fg
  let mut out : Array ChromeOp := #[.rect b.x b.y b.w b.h (bgOf s .input th.editor.bg) 4, .stroke b.x b.y b.w b.h border 1 4]
  let ty := b.y + (b.h - min b.h (m.lineBox 13)) / 2
  let tw := m.widthPt 13 400 text
  let sx := if tw + 8 > b.w then b.x + b.w - min (b.x + b.w) (tw + 4) else b.x + 2
  let sel := match s.overlay with | some (.quickPick q) => q.selectAll | _ => false
  out := out.push (.clip (b.x + 1) b.y (b.w - min b.w 2) b.h)
  if sel && !text.isEmpty then out := out.push (.rect sx (b.y + 2) tw (b.h - 4) th.selection.bg)
  out := out.push (.text sx ty text 13 fg)
  out := out.push .unclip
  return out

/-- Round 5 V7: the input's caret (the point `PxChrome.caretOps` centres its line in). -/
def inputCursor? (s : State) : Option (Nat × Nat) := do
  let _ ← s.treeInline?  -- no layout work on frames without the input
  let l := layout s
  let p ← l.px
  let rs := rows s l
  let k ← rs.findIdx? (·.input)
  let rr := rowRectH p (rs.map (·.header)) k
  let b := inputRect rr (inputX s.uiMetrics rs[k]! rr)
  let tw := s.uiMetrics.widthPt 13 400 rs[k]!.label
  let x := if tw + 8 > b.w then b.x + b.w - min (b.x + b.w) 4 else b.x + 2 + tw
  return (x, b.y + (b.h - min b.h 18) / 2)

/-- Round 5 V7: the message box under the input (VS Code's `.monaco-inputbox-message`: the input's
width, 12 points on 17, padding 5, wrapped; `**name**` bold). -/
def messageOps (s : State) (b : PxRect) : Array ChromeOp := Id.run do
  let some (msg, err) := s.treeInlineMsg? | return #[]
  let m := s.uiMetrics
  let (bg, bd, fg) := validationColors s err
  -- words with their weight (`**…**` bold)
  let parts := (msg.splitOn "**").toArray
  let mut words : Array (String × Nat) := #[]
  for j in [0:parts.size] do
    for w in parts[j]!.splitOn " " do
      if !w.isEmpty then words := words.push (w, if j % 2 == 1 then 700 else 400)
  let room := b.w - min b.w 10
  let sp := m.widthPt 12 400 " "
  let mut lines : Array (Array (String × Nat × Nat)) := #[#[]]
  let mut x := 0
  for (w, wt) in words do
    let ww := m.widthPt 12 wt w
    if x > 0 && x + sp + ww > room then
      lines := lines.push #[]
      x := 0
    let x0 := if x == 0 then 0 else x + sp
    lines := lines.modify (lines.size - 1) (·.push (w, wt, x0))
    x := x0 + ww
  let h := lines.size * 17 + 10
  let y := b.y + b.h
  let mut out : Array ChromeOp := #[.rect b.x y b.w h bg, .stroke b.x y b.w h bd 1]
  for li in [0:lines.size] do
    -- one text op per run of one weight (the probes read whole phrases)
    let ly := y + 5 + li * 17 + (17 - min 17 (m.lineBox 12)) / 2
    let mut run : Option (String × Nat × Nat) := none
    for (w, wt, wx) in lines[li]! do
      match run with
      | some (rt, rw, rx) =>
        if rw == wt then run := some (rt ++ " " ++ w, rw, rx)
        else
          out := out.push (.text (b.x + 5 + rx) ly rt 12 fg rw)
          run := some (w, wt, wx)
      | none => run := some (w, wt, wx)
    if let some (rt, rw, rx) := run then out := out.push (.text (b.x + 5 + rx) ly rt 12 fg rw)
  return out

def sidebarOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let l := layout s
  if p.sidebar.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let fg := fgOf s .sidebarFg th.editor.fg
  let tr := titleRect p
  let mut out : Array ChromeOp := #[]
  -- the title: EXPLORER, the actions while the pointer is over the side bar
  -- round 5 V4: modern UI's part title: 12 point semibold, capitalised, 8 in (`.title-label h2`)
  out := out.push (.text (tr.x + 8) (tr.y + (tr.h - min tr.h (m.lineBox 12)) / 2) "Explorer" 12 (fgOf s .sidebarTitle fg) 600)
  let overSide := hovered s p.sidebar
  if overSide && m.icons then
    for (_, cp, b) in titleActions p do
      if hovered s b then out := out.push (.rect b.x b.y b.w b.h (bgOf s .toolbarHoverBg th.sidebarBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (fgOf s .iconFg th.dim.fg))
  let rs := rows s l
  let hdr := rs.map (·.header)
  -- round 5 V7 (sweep): while the inline input has the focus, the tree's selection is the inactive one
  -- (one focus ring: the input's)
  let focused := s.focus == Focus.sidebar && s.treeInline?.isNone
  let selBg := if focused then bgOf s .listActiveSel th.tabActiveBg else bgOf s .listInactiveSel th.tabActiveBg
  out := out.push (.clip p.sidebar.x (tr.y + tr.h) p.sidebar.w (p.sidebar.h - min p.sidebar.h (tr.h + 2)))
  for k in [0:rs.size] do
    let r := rs[k]!
    let rr := rowRectH p hdr k
    let rowHov := hovered s rr && !r.label.isEmpty
    -- round 5 V4: a header's top line inset 4 each side (`.pane-header:before`), its hover r4
    if r.header && k > 0 then out := out.push (.rect (rr.x + 4) rr.y (rr.w - min rr.w 8) 1 (fgOf s .sectionHeaderBorder th.borderLine))
    if r.selected then
      out := out.push (.rect rr.x rr.y rr.w rr.h selBg)
      if focused then out := out.push (.stroke rr.x rr.y rr.w rr.h (fgOf s .listFocusOutline th.accent.fg) 1)
    else if r.active && !focused && !r.header then out := out.push (.rect rr.x rr.y rr.w rr.h (bgOf s .listInactiveSel th.tabActiveBg))
    else if rowHov && r.header then out := out.push (.rect (rr.x + 4) (rr.y + 2) (rr.w - min rr.w 8) (rr.h - 4) (bgOf s .listHover th.tabActiveBg) VsM.radiusSmall)
    else if rowHov then out := out.push (.rect rr.x rr.y rr.w rr.h (bgOf s .listHover th.tabActiveBg))
    -- round 5 V5 (VIS-023, item 5): VS Code's tree row (`IconGap`): the twistie padded 8 + 8 × depth,
    -- its chevron 3 into the 16 box, the contents after the 22 point twistie; a pane header's
    -- chevron 2 in with 2 after it
    let x0 := rr.x + (if r.header then IconGap.before .paneHeader else IconGap.treeIndent r.depth)
    -- indent guides (VS Code's `onHover`)
    if overSide && !r.header && r.depth > 0 then
      for d in [0:r.depth] do
        out := out.push (.rect (rr.x + IconGap.guideX d) rr.y 1 rr.h (fgOf s .indentGuide th.borderLine) 0 160)
    let cy := rr.y + (rr.h - 16) / 2
    if let some o := r.twistie then
      if m.icons then out := out.push (.icon (if o then cpChevD else cpChevR) (x0 + (if r.header then 0 else IconGap.twistieGlyph)) cy 16 (fgOf s .iconFg fg))
    let x1 := if r.header then x0 + IconGap.icon + IconGap.after m .paneHeader else x0 + IconGap.twistieBox
    if let some (cp, c) := r.icon then
      if m.icons then out := out.push (.icon cp x1 cy 16 c)
    let x2 := if r.icon.isSome then IconGap.labelX m .label x1 else if r.twistie.isNone && !r.header then rr.x + 20 else x1
    let rightW := if r.right.isEmpty then 0 else m.widthPt 12 400 r.right + 12
    let room := rr.x + rr.w - min (rr.x + rr.w) (x2 + rightW + 8)
    let ty := rr.y + (rr.h - min rr.h (m.lineBox r.size)) / 2
    let lfg := if r.selected && focused then fgOf s .listActiveSel fg else r.fg
    -- round 5 V7: the inline input (VS Code's explorer edit box: 20 high in the 22 row, the label's
    -- x to the row's end, `input.background`, a 1 point `focusBorder` outline, radius 4)
    if r.input then
      out := out ++ inputOps s (inputRect rr x2) r.label
      continue
    -- round 5 V4: a message row (no icon, no twistie) wraps onto the empty row under it, as VS
    -- Code's view messages wrap (VIS-022)
    let msg := r.icon.isNone && r.twistie.isNone && !r.header && m.widthPt r.size r.weight r.label > room &&
      (rs[k + 1]?.any (·.label.isEmpty))
    if msg then
      let ws := r.label.splitOn " "
      let mut first := ""
      let mut n := 0
      for w in ws do
        let t := if first.isEmpty then w else first ++ " " ++ w
        if m.widthPt r.size r.weight t > room && !first.isEmpty then break
        first := t
        n := n + 1
      let rest := " ".intercalate (ws.drop n)
      out := out.push (.text x2 ty first r.size lfg r.weight)
      out := out.push (.text x2 (ty + VsM.rowH) (m.ellipsize r.size r.weight rest room) r.size lfg r.weight)
    else
      out := out.push (.text x2 ty (m.ellipsize r.size r.weight r.label room) r.size lfg r.weight)
    if !r.right.isEmpty then
      out := out.push (.text (rr.x + rr.w - rightW) (rr.y + (rr.h - min rr.h (m.lineBox 12)) / 2) r.right 12 r.rightFg)
  -- round 5 V7: the input's validation message over the rows under it
  if let some k := rs.findIdx? (·.input) then
    let rr := rowRectH p hdr k
    out := out ++ messageOps s (inputRect rr (inputX m rs[k]! rr))
  -- no folder: VS Code's Open Folder button
  if s.tree.root.toString.isEmpty then
    let b := openButton p
    out := out.push (.rect b.x b.y b.w b.h (bgOf s .button th.accent.fg) 2)
    let t := "Open Folder"
    out := out.push (.text (b.x + (b.w - min b.w (m.widthPt 13 400 t)) / 2) (b.y + (b.h - min b.h (m.lineBox 13)) / 2) t 13 (fgOf s .button (.rgb 255 255 255)))
  out := out.push .unclip
  return out
where
  openButton (p : PxLayout) : PxRect :=
    let r := rowRect p 1
    ⟨r.x + 19, r.y + 2, r.w - min r.w 38, 26⟩

/-- Every op of the activity bar and the side bar. -/
def ops (s : State) : Array ChromeOp :=
  match (layout s).px with
  | some p => activityOps s p ++ sidebarOps s p
  | none => #[]

/-- The cell a point in the side bar card stands for: its row's cell (the column by x; the Open Folder
button its cell), the title or the empty rows `(cols, rows)`: no cell. `none` outside the card. -/
def cellAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let l := layout s
  let p ← l.px
  if !p.sidebar.contains x y then none
  let nowhere := (s.cols, s.rows)
  if s.tree.root.toString.isEmpty && (sidebarOps.openButton p).contains x y then return (l.sidebar.x + 2, l.sidebar.y)
  let top := p.sidebar.y + 1 + VsM.paneTitleH
  if y < top then return nowhere
  -- round 5 V4: the rows' heights (headers 28)
  let hdr := headerFlags s
  let mut k := 0
  let mut y0 := top
  while k < l.sidebar.h do
    let h := if hdr.getD k false then headerH else VsM.rowH
    if y < y0 + h then break
    y0 := y0 + h
    k := k + 1
  if k ≥ l.sidebar.h then return nowhere
  let col := min (l.sidebar.x + l.sidebar.w - min (l.sidebar.x + l.sidebar.w) 3) ((x - min x (p.sidebar.x + 1)) * 100 / max p.geom.cellW 1 + l.sidebar.x)
  return (col, l.sidebar.y + k)

/-- What a press at a point of the activity bar or the side bar's title does. -/
inductive Act | cmd (c : Command) | pressPt (x y : Nat) | pressCell (col row : Nat)
deriving Repr, BEq, Inhabited

def actionAt? (s : State) (x y : Nat) (gitPt : Option (Nat × Nat)) : Option Act := do
  let l := layout s
  let p ← l.px
  if p.sidebar.contains x y && hovered { s with hoverPt := some (x, y) } (titleRect p) then
    let (c, _, _) ← (titleActions p).find? (·.2.2.contains x y)
    return .cmd c
  let (it, _) ← (items p).find? (·.2.contains x y)
  match it with
  | .explorer => return .cmd .toggleSidebar
  | .search => return .cmd .findInFiles
  | .blueprint => return .cmd .blueprintOpenWeb
  | .scm => return match gitPt with | some (gx, gy) => .pressPt gx gy | none => .cmd .gitRefresh
  | .settings =>
    if l.commandBar.isEmpty then return .cmd .palette
    return .pressCell Layout.barMenuCol l.commandBar.y

/-- The named targets: `activity:<explorer|search|scm|blueprint|settings>`, `side.title`,
`side.action:<newFile|newFolder|refresh>`, `tree:<row label>` (the shown rows; the root header as
`tree:<NAME>`), `section:outline`, `outline:<symbol>`. -/
def targets (s : State) : Array (String × PxRect) := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  let mut out := (items p).map fun (it, r) => (s!"activity:{it.key}", r)
  if p.sidebar.isEmpty then return out
  out := out.push ("side.title", titleRect p)
  for (c, _, b) in titleActions p do
    let k := match c with | .treeNewFile => "newFile" | .treeNewFolder => "newFolder" | _ => "refresh"
    out := out.push (s!"side.action:{k}", b)
  let rs := rows s l
  let hdr := rs.map (·.header)
  let orc := Chrome.outlineRect s l
  let treeH := l.sidebar.h - orc.h
  for k in [0:rs.size] do
    let r := rs[k]!
    -- round 5 V7: the inline name input
    if r.input then
      let rr := rowRectH p hdr k
      out := out.push ("tree.input", inputRect rr (inputX s.uiMetrics r rr))
      continue
    if r.label.isEmpty then continue
    let n := r.label.map fun c => if c == ' ' then '_' else c
    let kind := if k < treeH then "tree" else if r.header then "section" else "outline"
    out := out.push (if kind == "section" then ("section:outline", rowRectH p hdr k) else (s!"{kind}:{n}", rowRectH p hdr k))
  if s.tree.root.toString.isEmpty then out := out.push ("side.openFolder", sidebarOps.openButton p)
  return out

end Ideil.UI.PxSide
