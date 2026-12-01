/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.IconGap
import Ideil.UI.PxIcons
import Ideil.UI.RunTreeOps  -- the inline name input
import Ideil.UI.RunTreeOps

/-!
# The activity bar and the side bar in pixels

`docs/design/chrome.md`, "Activity bar" and "Side bar".

**Activity bar**: the floating card of VS Code, 44 wide. It has Explorer, Search, Source Control
(with the changed files as a badge), Blueprint and Documentation, and the gear at the bottom.

* The Codicons are 24, in `activityBar.inactiveForeground`.
* The active view (Explorer, when the side bar shows) is in `activityBar.foreground` on
  `activityBar.activeBackground`. This is a rounded 32 square, the active item of the modern UI.

A press is an action (`actionAt?`):

* Explorer toggles the side bar.
* Search is Find in Files.
* Source Control opens the git menu, as a press on the branch of the status bar does.
* Blueprint is Blueprint: Open.
* Documentation is Help: Documentation. This is the web tab of the manual, brought forward as it is
  when one is open.
* The gear opens the Manage menu.

**Side bar**: the 35 point title (`EXPLORER`, 11 points). New File, New Folder and Refresh show on
hover. Under it is one 22 point row for each row of the side bar of the reducer (`Layout.pxSidebar`
cut it to them):

* The tree. The root is the section header of the folder: 11 points, bold, uppercase, with its
  twistie. Entries are indented 8 for each level. A folder has a twistie 16, and each entry has the
  file icon 16, the label 13 and the colored git letter at the right.
* The OUTLINE section: its header, and the symbols with their kind icons.

The selection is `list.activeSelectionBackground` with the focus outline when the tree is focused.
Otherwise, the row of the active file is in `list.inactiveSelectionBackground`. The row under the
pointer is `list.hoverBackground`. Indent guides show when the pointer is over the tree (`onHover`
of VS Code). Rows map to their cells (`cellAt?`), so each cell rule (select, open, expand, menus,
drag) applies.
-/

namespace Ideil.UI.PxSide

open Ideil.Term

/-- The code point of the `new-file` codicon. -/
def cpNewFile : Nat := Codicon.cp "new-file"
/-- The code point of the `new-folder` codicon. -/
def cpNewFolder : Nat := Codicon.cp "new-folder"
/-- The code point of the `symbol-namespace` codicon (an outline namespace). -/
def cpNamespace : Nat := Codicon.cp "symbol-namespace"
/-- The code point of the `symbol-method` codicon (an outline declaration). -/
def cpFunction : Nat := Codicon.cp "symbol-method"
/-- The code point of the `symbol-structure` codicon (an outline section). -/
def cpSection : Nat := Codicon.cp "symbol-structure"
/-- The code point of the `library` codicon (the Documentation item of the activity bar). Blueprint
has `book`. -/
def cpLibrary : Nat := Codicon.cp "library"

/-! ### Activity bar -/

/-- An item of the activity bar. -/
inductive Item
  /-- Explorer: toggles the side bar. -/
  | explorer
  /-- Search: Find in Files. -/
  | search
  /-- Source Control: the git menu, with the changed files as its badge. -/
  | scm
  /-- Blueprint: a press runs Blueprint: Open. -/
  | blueprint
  /-- Documentation: a press runs Help: Documentation (the web tab of the manual). -/
  | docs
  /-- The gear at the bottom: the `≡` menu. -/
  | settings
deriving Repr, BEq, Inhabited

/-- The name of the item in target names (`activity:<key>`). -/
def Item.key : Item → String
  | .explorer =>
    "explorer"
      | .search => "search" | .scm => "scm" | .blueprint => "blueprint" | .docs => "docs"
      | .settings => "settings"

/-- The code point of the codicon of the item. -/
def Item.icon : Item → Nat
  | .explorer => Codicon.files | .search => Codicon.search | .scm => Codicon.sourceControl
  | .blueprint => Codicon.book | .docs => cpLibrary | .settings => Codicon.gear

/-- The items and their 44 point boxes (the gear at the bottom). -/
def items (p : PxLayout) : Array (Item × PxRect) :=
  let a := p.activity
  if a.isEmpty then #[] else
  let top := [Item.explorer, .search, .scm, .blueprint, .docs].toArray.mapIdx fun k it =>
    (it, (⟨a.x, a.y + k * VsM.actItemH, a.w, VsM.actItemH⟩ : PxRect))
  top.push (.settings, ⟨a.x, a.y + a.h - min (a.y + a.h) VsM.actItemH, a.w, VsM.actItemH⟩)

/-- The Source Control badge: the changed files. -/
def scmCount (s : State) : Nat := s.git.marks.size

/-- The Blueprint badge. It shows when the served site is behind its sources, also when no site tab
is shown (the banner is only on the site).

* It shows the number of stale chapters, or `!` when all chapters are stale.
* Its colors are the error colors after a failed rebuild, and otherwise the warning colors.
* It shows `?` when a detected blueprint has no freshness verdict (none yet, the check failed, or no
  site is built). Thus "unknown" never looks like "fresh".

The value is `none` when the site is fresh or a rebuild runs, and without a blueprint. -/
def blueprintBadge? (s : State) : Option (String × Bool) :=
  match s.blueprint.freshness with
  | .stale cs =>
    some (if s.bpAuto.allStale || cs.isEmpty then "!" else toString cs.size,
      s.bpAuto.failedExit?.isSome)
  | .unknown => if s.blueprint.detected then some ("?", false) else none
  | .fresh | .building => none

/-- The painter of the activity bar, in points. It draws the icon of each item (the active item on
its rounded square), the Source Control badge and the Blueprint badge (`blueprintBadge?`). Empty
without an activity bar. -/
def activityOps (s : State) (p : PxLayout) : Array ChromeOp := Id.run do
  let m := s.uiMetrics
  if !m.icons then return #[]
  let fgA := s.theme.fgOr .activityBar s.theme.editor.fg
  let fgI := s.theme.fgOr .activityBarInactiveFg s.theme.dim.fg
  -- modern UI's items: active `modernActivityBarItem.activeBackground` =
  -- `list.inactiveSelectionBackground` with its foreground (#EDEDED), hovered
  -- `list.hoverBackground` / `list.hoverForeground`; the 24 point icon centred in the 36 point
  -- action of the 44 card (x 14: lane 4 + (36 − 24) / 2), the indicator 32 r4
  let actBg := s.theme.bgOr .listInactiveSel (s.theme.bgOr .activityBarActiveBg s.theme.tabActiveBg)
  let mut out := #[]
  for (it, r) in items p do
    let active := it == .explorer && !p.sidebar.isEmpty
    let hov := PxIcons.hovered s r
    let (ix, iy) := (r.x + 10, r.y + (r.h - 24) / 2)
    if active || hov then
      out := out.push
        (.rect (ix - 4) (iy - 4) 32 32
          (if active then actBg else s.theme.bgOr .listHover actBg) VsM.radiusSmall)
    out := out.push
      (.icon it.icon ix iy 24
        (if active then
          s.theme.fgOr .listInactiveSel fgA else if hov then s.theme.fgOr .listHover fgA else fgI))
    let badge? : Option (String × Color × Color) :=
      if it == .scm && scmCount s > 0 then
        let bbg := s.theme.bgOr .badge s.theme.accent.fg
        some (toString (scmCount s), bbg, ThemePalette.controlText s.theme .badge bbg)
      else if it == .blueprint then
        -- VS Code's error and warning badges: the diagnostic colour, text that reads on it
        (blueprintBadge? s).map fun (t, failed) =>
          let bbg := (s.theme.diag (if failed then .error else .warning)).fg
          (t, bbg, ThemePalette.readableOn s.theme bbg)
      else none
    if let some (t, bbg, bfg) := badge? then
      let tw := m.widthPt 9 600 t
      let bw := max 16 (tw + 8)
      let (bx, by0) := (ix + 24 - 10, iy + 24 - 12)
      out := out.push (.rect bx by0 bw 16 bbg 8)
      out := out.push
        (.text (bx + (bw - tw) / 2) (by0 + (16 - min 16 (m.lineBox 9)) / 2) t 9 bfg 600)
  return out

/-! ### Side bar -/

/-- The title row of the side bar (35 points, inside the card). -/
def titleRect (p : PxLayout) : PxRect := ⟨p.sidebar.x, p.sidebar.y + 1, p.sidebar.w, VsM.paneTitleH⟩

/-- The point rectangle of row `k` of the side bar (0 is the `sidebar.y` of the reducer). -/
def rowRect (p : PxLayout) (k : Nat) : PxRect :=
  ⟨p.sidebar.x + 1, p.sidebar.y + 1 + VsM.paneTitleH + k * VsM.rowH,
    p.sidebar.w - min p.sidebar.w 2, VsM.rowH⟩

/-- The actions of the title (New File, New Folder, Refresh), right-aligned, 22 square and 4 apart.
-/
def titleActions (p : PxLayout) : Array (Command × Nat × PxRect) :=
  let t := titleRect p
  let y := t.y + (t.h - min t.h 22) / 2
  let x0 := t.x + t.w - min (t.x + t.w) (8 + 3 * 26)
  #[(.treeNewFile, cpNewFile, ⟨x0, y, 22, 22⟩), (.treeNewFolder, cpNewFolder, ⟨x0 + 26, y, 22, 22⟩),
    (.refreshTree, PxIcons.cpRefresh, ⟨x0 + 52, y, 22, 22⟩)]

/-- One label row: twistie (`some open`), icon, label and the mark on the right. -/
structure Row where
  /-- The nesting level. Each level indents the row by 8 points. -/
  depth : Nat
  /-- The twistie. This is `some open` for a row that can expand (`open` means expanded), and `none`
  for a leaf. -/
  twistie : Option Bool := none
  /-- The codicon of the row and its color, or `none` for no icon. -/
  icon : Option (Nat × Color) := none
  /-- The drawn file icon of the row. It shows instead of `icon` where `PxIcons.iconOp` draws it. -/
  fileIcon : Option FileIcon := none
  /-- The text of the row. -/
  label : String
  /-- The color of the label. -/
  fg : Color
  /-- The font weight of the label. -/
  weight : Nat := 400
  /-- The text size of the label (points). -/
  size : Nat := 13
  /-- The marks on the right: the git letter (`•` on a folder with changes), then `●` for a file
  with unsaved edits. The value is `""` if there are no marks. -/
  right : String := ""
  /-- The color of the mark on the right. -/
  rightFg : Color := .default
  /-- True if the row is a section header (taller, with a rule above it). -/
  header : Bool := false
  /-- True if the row is the selected row. -/
  selected : Bool := false
  /-- True if the row is the row of the active file. -/
  active : Bool := false
  /-- True if the row is the inline name input (`label` is its text). -/
  input : Bool := false
deriving Inhabited

/-- The rows of the tree in the side bar (the rows over the OUTLINE section). -/
def treeRows (s : State) (l : Layout) : Nat :=
  l.sidebar.h - min l.sidebar.h (Chrome.outlineRect s l).h

/-- The points of the first row of the tree scrolled out above it (`FileTree.scrollSub`). The value
is 0 when the inline name input is open, because it shows whole rows. -/
def treeSub (s : State) : Nat :=
  if s.pxGeom.isNone || s.treeInline?.isSome then 0 else s.tree.scrollSub

/-- The shown rows `r0` to `r0 + count - 1` of the tree (0 is the first shown row), as
`FileTree.draw` shows them. The inline name input is on its row. -/
def treeRowsFrom (s : State) (r0 count : Nat) : Array Row := Id.run do
  let th := s.theme
  let t := s.tree
  let fg := s.theme.fgOr .sidebarFg th.editor.fg
  let abs := fun (q : System.FilePath) => Ideil.Core.Path.absOf q s.tree.cwd
  let dirty := s.allDocs.filterMap fun d => if d.doc.dirty then some (abs d.doc.path) else none
  let activeP := abs s.doc.path
  let mut out : Array Row := #[]
  let rs := t.rows
  -- the inline name input (on its row, or a row inserted under its folder)
  let ti? := s.treeInline?
  let query := match s.overlay with | some (.quickPick q) => q.query | _ => ""
  for r in [r0:r0 + count] do
    let i := t.scroll + r -
      (match ti? with | some ti => if ti.inserted && r > ti.row then 1 else 0 | none => 0)
    if let some ti := ti? then
      if r == ti.row then
        let (ic, tw) := if ti.isDir then
          ((PxIcons.folder false, s.theme.fgOr .iconFg th.dim.fg), some false) else
            (PxIcons.ofName (if query.isEmpty then "file" else query), none)
        out := out.push
          { depth := ti.depth - min ti.depth 1, twistie := tw, icon := some ic, label := query, fg,
            input := true,
                          selected := false }
        continue
    match rs[i]? with
    | none =>
      if r == 0 && t.root.toString.isEmpty then
        out :=
          out.push { depth := 0, label := "You have not yet opened a folder.", fg := th.dim.fg }
      else out := out.push { depth := 0, label := "", fg }
    | some row =>
      let n := row.node
      let gm := s.git.markOf n.path
      -- the name and its letter in the git colour (VS Code's explorer decorations); a folder
      -- holding changes in the modified colour with a `•`
      -- its most important child's colour (`GitState.dirFg?`)
      let dirFg? := if gm.isNone && n.isDir then s.git.dirFg? th n.path else none
      let changedDir := dirFg?.isSome
      let (right, rfg) := match gm with
        | some g =>
          (String.singleton (if g == GitMark.untracked then 'U' else g.glyph), g.treeFg th)
        | none => if changedDir then ("•", dirFg?.getD .default) else ("", .default)
      let right := if !n.isDir && dirty.contains n.path then
        (if right.isEmpty then "●" else right ++ " ●") else right
      let lfg := match gm with
        | some g => g.treeFg th
        | none => dirFg?.getD fg
      if row.depth == 0 && n.isDir then
        -- modern UI's pane headers: 12 point semibold, not uppercase (the workspace
        -- folder's name as it is: `.preserve-workspace-name-case`)
        out := out.push
          { depth := 0, twistie := some n.expanded, label := n.name,
            fg := s.theme.fgOr .sectionHeader fg, weight := 600, size := 12, header := true,
            selected := s.focus == Focus.sidebar && i == t.sel }
      else
        out := out.push
          { depth := row.depth - min row.depth 1,
            twistie := if n.isDir then some n.expanded else none,
                          icon := some
                            (if n.isDir then
                              (PxIcons.folder n.expanded, s.theme.fgOr .iconFg th.dim.fg) else
                                PxIcons.ofName n.name),
                          fileIcon := FileIcon.ofName n.name n.isDir n.expanded
                            (FileIcon.underBlueprint n.path.toString),
                          label := n.name, fg := lfg, right, rightFg := rfg,
                          selected := s.focus == Focus.sidebar && i == t.sel,
                            active := !n.isDir && n.path == activeP }
  return out

/-- The row after the shown rows of the tree. It is shown in part under them when the tree is
scrolled by part of a row (`treeSub`). The value is `none` at rest. -/
def treeAfter? (s : State) (l : Layout) : Option Row :=
  if treeSub s == 0 then none else (treeRowsFrom s (treeRows s l) 1)[0]?

/-- The rows after the shown rows of the tree from the first (and also the second), as
`FileTree.draw` will show them. -/
def treeAfters (s : State) (l : Layout) (k : Nat) : Array Row := treeRowsFrom s (treeRows s l) k

/-- The rows that the side bar of the reducer shows (the rows of `FileTree.draw` and the OUTLINE
section). -/
def rows (s : State) (l : Layout) : Array Row := Id.run do
  let th := s.theme
  let fg := s.theme.fgOr .sidebarFg th.editor.fg
  let orc := Chrome.outlineRect s l
  let mut out := treeRowsFrom s 0 (treeRows s l)
  -- the OUTLINE section
  if !orc.isEmpty then
    out := out.push
      { depth := 0, twistie := some s.outlineOpen, label := "Outline",
        fg := s.theme.fgOr .sectionHeader fg, weight := 600, size := 12, header := true }
    if s.outlineOpen then
      let ss := s.cur.symbols
      let body := orc.h - 1
      if ss.isEmpty then
        -- nothing on a tab that is not text (`State.outlineEmptyText`)
        out := out.push
          { depth := 0,
            label := if s.outlineEmptyText.isNone then
            "" else "No symbols found in this document.", fg := th.dim.fg }
        for _ in [1:body] do out := out.push { depth := 0, label := "", fg }
      else
        let cur := Chrome.currentSymbol? s
        let sc := Chrome.outlineScroll s body
        for k in [0:body] do
          match ss[sc + k]? with
          | some x => out := out.push (outlineRow s x (cur == some (sc + k)))
          | none => out := out.push { depth := 0, label := "", fg }
  return out
where
  /-- The row of a symbol in the OUTLINE section. `active` means that the cursor is in the symbol.
  -/
  outlineRow (s : State) (x : UISymbol) (active : Bool) : Row :=
    let th := s.theme
    let ic := match x.kind with
      | "namespace" => (cpNamespace, s.theme.fgOr .iconFg th.dim.fg)
      | "section" => (cpSection, s.theme.fgOr .iconFg th.dim.fg)
      | _ => (cpFunction, PxIcons.purple)
    let fg := s.theme.fgOr .sidebarFg th.editor.fg
    { depth := x.depth, icon := some ic, label := x.name, fg, active }

/-- The points of the first symbol row of the OUTLINE section scrolled out above its rows
(`Chrome.outlineSub`). The value is 0 when the section is folded, empty or too short, and in the
terminal. -/
def outlineSub (s : State) (l : Layout) : Nat :=
  let orc := Chrome.outlineRect s l
  if orc.h < 2 || !s.outlineOpen || s.cur.symbols.isEmpty then 0 else
  Chrome.outlineSub s (orc.h - 1)

/-- The symbol row after the shown rows of the OUTLINE section. It is shown in part under them when
the section is scrolled by part of a row (`outlineSub`). The value is `none` at rest. -/
def outlineAfter? (s : State) (l : Layout) : Option Row := do
  if outlineSub s l == 0 then none
  let body := (Chrome.outlineRect s l).h - 1
  let k := Chrome.outlineScroll s body + body
  let x ← s.cur.symbols[k]?
  return rows.outlineRow s x (Chrome.currentSymbol? s == some k)

/-- The pane headers of the modern UI are 28 high (`applyPaneHeaderSize`), and list rows are 22
high. -/
def headerH : Nat := FileTree.headerPt

/-- The point rectangle of row `k`, from the header flags of the rows (a header is 28 high). -/
def rowRectH (p : PxLayout) (hdr : Array Bool) (k : Nat) : PxRect := Id.run do
  let mut y := p.sidebar.y + 1 + VsM.paneTitleH
  for j in [0:k] do y := y + (if hdr.getD j false then headerH else VsM.rowH)
  return ⟨p.sidebar.x + 1, y, p.sidebar.w - min p.sidebar.w 2,
    if hdr.getD k false then headerH else VsM.rowH⟩

/-- The rectangle at which row `k` of `rows` is drawn. The `n` rows of the tree are moved up by
`sub` points (the part of a row by which the tree is scrolled). The rows of the OUTLINE section are
at their place. -/
def drawnRect (p : PxLayout) (hdr : Array Bool) (n sub k : Nat) : PxRect :=
  let r := rowRectH p hdr k
  if k < n then { r with y := r.y - min r.y sub } else r

/-- The rectangle of the row after the `n` rows of the tree (`treeAfter?`, a header when `header`),
moved up by `sub` points. -/
def afterRect (p : PxLayout) (hdr : Array Bool) (n sub : Nat) (header : Bool) : PxRect :=
  let r := rowRectH p hdr n
  { r with y := r.y - min r.y sub, h := if header then headerH else VsM.rowH }

/-- The view of the tree in points: its whole rows and the `tail` under them (`treeTail`). The rows
of the tree are clipped to it when it shows a row in part. -/
def treeRect (p : PxLayout) (hdr : Array Bool) (n : Nat) (tail : Nat := 0) : PxRect :=
  let top := (rowRectH p hdr 0).y
  let r := rowRectH p hdr n
  ⟨p.sidebar.x, top, p.sidebar.w, r.y - min r.y top + tail⟩

/-- The points of the side bar card under all its rows. The value is 0 when the inline name input is
open, and in the terminal.

* The view of the tree is that much taller, and the rows after its whole rows are shown in part
  there.
* The OUTLINE section under it moves down by the same amount, as the side bar panes of VS Code fill
  the card.

The value is less than a row, or a little more when a 28 point header scrolled out. -/
def treeTail (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) : Nat :=
  if s.pxGeom.isNone || s.treeInline?.isSome || l.sidebar.isEmpty then 0 else
  -- the OUTLINE section's height in points (its sash): the tree's view ends at the section's top
  if let some t := s.outlineTopPt? l then
    let last := (rowRectH p hdr (treeRows s l)).y
    t - min t last
  else
  let last := (rowRectH p hdr l.sidebar.h).y
  let bottom := p.sidebar.y + p.sidebar.h - min (p.sidebar.y + p.sidebar.h) 1
  min (bottom - min bottom last) (2 * VsM.rowH)

/-- The rows after the whole rows of the tree that its view shows in part. At rest without a tail,
there are none. Otherwise, there are as many as the part of a row scrolled out and the tail reach
into (one to three). -/
def treeAfterCount (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) : Nat := Id.run do
  let room := treeSub s + treeTail s l p hdr
  let rs := treeAfters s l 3
  let mut k := 0
  let mut y := 0
  while y < room && k < 3 do
    y := y + (if (rs[k]?.any (·.header)) then headerH else VsM.rowH)
    k := k + 1
  return k

/-- The symbol rows of the OUTLINE section in points, under its header, which is under the tail of
the tree. These are its whole rows. Its rows are clipped to them when the section is scrolled by
part of a row. -/
def outlineBody (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) : PxRect :=
  let orc := Chrome.outlineRect s l
  let r := rowRectH p hdr (treeRows s l + 1)
  let y := r.y + treeTail s l p hdr
  -- cut to the card (the section's height in points may leave part of a row under its rows)
  let bottom := p.sidebar.y + p.sidebar.h - min (p.sidebar.y + p.sidebar.h) 1
  ⟨p.sidebar.x, y, p.sidebar.w, min ((orc.h - min orc.h 1) * VsM.rowH) (bottom - min bottom y)⟩

/-- The sash between the tree and the OUTLINE section (the pane sash of VS Code). It is 4 points,
centered on the top edge of the header of the section, across the side bar card. It is there only
when the section is expanded and has a body. Otherwise, the value is `none`. A drag sets the height
of the section in points (`LayoutPrefs.outlinePt`). -/
def outlineSash? (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) : Option PxRect := do
  let orc := Chrome.outlineRect s l
  if orc.h < 2 || !s.outlineOpen then none
  let y := (rowRectH p hdr (treeRows s l)).y + treeTail s l p hdr
  return ⟨p.sidebar.x, y - min y 2, p.sidebar.w, 4⟩

/-- The drawn row of the OUTLINE section under a point, when the section is scrolled by part of a
row (`outlineSub`). The value is its index from 0 (the first shown symbol row). The row count of the
section stands for the row after them, shown in part. The value is `none` at rest or outside its
rows. -/
def outlineRowAt? (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) (x y : Nat) :
    Option Nat :=
  let sub := outlineSub s l
  let b := outlineBody s l p hdr
  if sub == 0 || !b.contains x y then none else some (RowScroll.rowAt b.y VsM.rowH sub y)

/-- The slider thumb of the OUTLINE section, as the Outline view of VS Code has one. It is 8 points
wide at the right edge of the side bar card, over the rows of the section, and at least 20 high.

The thumb is at the exact share of the position of the section in points. The position is its first
row and the part of that row scrolled out. Thus it follows the part of a row. The value is `none`
when all symbol rows fit or the section is folded. -/
def outlineThumb? (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) : Option PxRect := do
  let orc := Chrome.outlineRect s l
  if orc.h < 2 || !s.outlineOpen then none
  let body := orc.h - 1
  let n := s.cur.symbols.size
  if n ≤ body then none
  let b := outlineBody s l p hdr
  let th := max 20 (b.h * body / n)
  let mx := (n - body) * VsM.rowH
  let pos := min mx (Chrome.outlineScroll s body * VsM.rowH + outlineSub s l)
  let right := p.sidebar.x + p.sidebar.w - min (p.sidebar.x + p.sidebar.w) 1
  return ⟨right - min right 8, b.y + (b.h - min b.h th) * pos / mx, 8, th⟩

/-- The header flags of the rows of the frame. -/
def headerFlags (s : State) (l : Layout := layout s) : Array Bool := (rows s l).map (·.header)

/-- The rectangle of row `k` in the frame (the headers are 28 high). -/
def rowRectS (s : State) (p : PxLayout) (k : Nat) : PxRect := rowRectH p (headerFlags s) k

/-- The x of the label of a row (after the gap of the icon). -/
def inputX (m : UiMetrics) (r : Row) (rr : PxRect) : Nat :=
  let x0 := rr.x + IconGap.treeIndent r.depth
  IconGap.labelX m .label (x0 + IconGap.twistieBox)

/-- The box of the inline input in row `rr`, from the x of the label. -/
def inputRect (rr : PxRect) (x : Nat) : PxRect :=
    ⟨x, rr.y + 1, rr.x + rr.w - min (rr.x + rr.w) (x + 4), VsM.rowH - 2⟩

/-- The input validation colors of VS Code (`inputValidation.*`, Dark 2026 and Light 2026):
background, border and foreground for an error (`true`) or a warning. -/
def validationColors (s : State) (err : Bool) : Color × Color × Color :=
  let light :=
    match s.theme.editor.bg with | .rgb r g b => r.toNat + g.toNat + b.toNat > 384 | _ => false
  if !light then
    if err then (.rgb 0x3A 0x1D 0x1D, .rgb 0xBE 0x11 0x00, .rgb 0xBF 0xBF 0xBF)
    else (.rgb 0x35 0x2A 0x05, .rgb 0xB8 0x95 0x00, .rgb 0xBF 0xBF 0xBF)
  else if err then (.rgb 0xFD 0xED 0xED, .rgb 0xAD 0x07 0x07, .rgb 0x20 0x20 0x20)
  else (.rgb 0xFD 0xF6 0xE3, .rgb 0xB6 0x95 0x00, .rgb 0x20 0x20 0x20)

/-- The inline input: the box (with the border of the message when there is one) and the text,
clipped to the box. The text is selected when `selectAll` is set. -/
def inputOps (s : State) (b : PxRect) (text : String) : Array ChromeOp := Id.run do
  let m := s.uiMetrics
  let th := s.theme
  let fg := s.theme.fgOr .input th.editor.fg
  let border := match s.treeInlineMsg? with
    | some (_, err) => (validationColors s err).2.1
    | none => s.theme.fgOr .focusBorder th.accent.fg
  let mut out : Array
    ChromeOp :=
    #[.rect b.x b.y b.w b.h (s.theme.bgOr .input th.editor.bg) 4,
      .stroke b.x b.y b.w b.h border 1 4]
  let ty := b.y + (b.h - min b.h (m.lineBox 13)) / 2
  let tw := m.widthPt 13 400 text
  let sx := if tw + 8 > b.w then b.x + b.w - min (b.x + b.w) (tw + 4) else b.x + 2
  let sel := match s.overlay with | some (.quickPick q) => q.selectAll | _ => false
  out := out.push (.clip (b.x + 1) b.y (b.w - min b.w 2) b.h)
  if sel && !text.isEmpty then out := out.push (.rect sx (b.y + 2) tw (b.h - 4) th.selection.bg)
  out := out.push (.text sx ty text 13 fg)
  out := out.push .unclip
  return out

/-- The caret of the input (the point in which `PxChrome.caretOps` centers its line). -/
def inputCursor? (s : State) (l : Layout := layout s) : Option (Nat × Nat) := do
  let _ ← s.treeInline?  -- no layout work on frames without the input
  let p ← l.px
  let rs := rows s l
  let k ← rs.findIdx? (·.input)
  let rr := rowRectH p (rs.map (·.header)) k
  let b := inputRect rr (inputX s.uiMetrics rs[k]! rr)
  let tw := s.uiMetrics.widthPt 13 400 rs[k]!.label
  let x := if tw + 8 > b.w then b.x + b.w - min (b.x + b.w) 4 else b.x + 2 + tw
  return (x, b.y + (b.h - min b.h 18) / 2)

/-- The message box under the input. This is the `.monaco-inputbox-message` of VS Code: the width of
the input, 12 points on 17, padding 5, wrapped, and `**name**` in bold. -/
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

/-- The painter of the side bar, in points. Empty without a side bar. It draws these items:

* the title with its actions;
* the rows (selection, hover, twisties, icons, labels, marks);
* the indent guides;
* the inline name input and the Open Folder button. -/
def sidebarOps (s : State) (p : PxLayout) (l : Layout := layout s) : Array ChromeOp := Id.run do
  if p.sidebar.isEmpty then return #[]
  let m := s.uiMetrics
  let th := s.theme
  let fg := s.theme.fgOr .sidebarFg th.editor.fg
  let tr := titleRect p
  let mut out : Array ChromeOp := #[]
  -- the title: EXPLORER, the actions while the pointer is over the side bar
  -- modern UI's part title: 12 point semibold, capitalised, 8 in (`.title-label h2`)
  out := out.push
    (.text (tr.x + 8) (tr.y + (tr.h - min tr.h (m.lineBox 12)) / 2) "Explorer" 12
      (s.theme.fgOr .sidebarTitle fg) 600)
  let overSide := PxIcons.hovered s p.sidebar
  if overSide && m.icons then
    for (_, cp, b) in titleActions p do
      if PxIcons.hovered s b then
        out := out.push
          (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg th.sidebarBg) VsM.radiusSmall)
      out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (s.theme.fgOr .iconFg th.dim.fg))
  let rs := rows s l
  let hdr := rs.map (·.header)
  -- while the inline input has the focus, the tree's selection is the inactive
  -- one (one focus ring: the input's)
  let focused := s.focus == Focus.sidebar && s.treeInline?.isNone
  let selBg := if focused then
    s.theme.bgOr .listActiveSel th.tabActiveBg else s.theme.bgOr .listInactiveSel th.tabActiveBg
  out := out.push
    (.clip p.sidebar.x (tr.y + tr.h) p.sidebar.w (p.sidebar.h - min p.sidebar.h (tr.h + 2)))
  -- the rows as drawn: the tree's moved up by the part of a row it is scrolled by, with the rows
  -- after them shown in part (at rest too, in the points under the side bar's rows), all cut at
  -- the tree's view; then the OUTLINE section's, under the tree's tail
  let n := treeRows s l
  let sub := treeSub s
  let tail := treeTail s l p hdr
  let na := treeAfterCount s l p hdr
  let afterRs := treeAfters s l na
  let after : Array (Row × PxRect) := Id.run do
    let mut out := #[]
    let mut y := (rowRectH p hdr n).y - min (rowRectH p hdr n).y sub
    for r in afterRs do
      let h := if r.header then headerH else VsM.rowH
      out := out.push (r, ({ rowRectH p hdr n with y, h } : PxRect))
      y := y + h
    return out
  -- the OUTLINE section's symbol rows moved up by the part of a row it is scrolled by, the row
  -- after them shown in part, cut at its rows
  let osub := outlineSub s l
  let oAfter : Array (Row × PxRect) := match outlineAfter? s l with
    | some r =>
      let q := rowRectH p hdr rs.size
      #[(r, { q with y := q.y + tail - min (q.y + tail) osub, h := VsM.rowH })]
    | none => #[]
  let drawn : Array (Row × PxRect) :=
    (rs.extract 0 n).mapIdx (fun k r => (r, drawnRect p hdr n sub k)) ++ after ++
      (rs.extract n rs.size).mapIdx (fun k r =>
        (r, let q := rowRectH p hdr (n + k)
          { q with y := q.y + tail - (if k > 0 then min (q.y + tail) osub else 0) })) ++ oAfter
  let nt := n + after.size
  let part := sub > 0 || na > 0
  for k in [0:drawn.size] do
    let (r, rr) := drawn[k]!
    if part && k == 0 then
      let tc := treeRect p hdr n tail
      out := out.push (.clip tc.x tc.y tc.w tc.h)
    if part && k == nt then out := out.push .unclip
    if osub > 0 && k == nt + 1 then
      let ob := outlineBody s l p hdr
      out := out.push (.clip ob.x ob.y ob.w ob.h)
    let rowHov := PxIcons.hovered s rr && !r.label.isEmpty
    -- a header on `sideBarSectionHeader.background`; its top line inset 4 each side
    -- (`.pane-header:before`), its hover r4
    if r.header then
      out := out.push (.rect rr.x rr.y rr.w rr.h (s.theme.bgOr .sectionHeader th.sidebarBg))
    if r.header && k > 0 then
      out := out.push
        (.rect (rr.x + 4) rr.y (rr.w - min rr.w 8) 1
          (s.theme.fgOr .sectionHeaderBorder th.borderLine))
    if r.selected then
      out := out.push (.rect rr.x rr.y rr.w rr.h selBg)
      if focused then
        out :=
          out.push (.stroke rr.x rr.y rr.w rr.h (s.theme.fgOr .listFocusOutline th.accent.fg) 1)
    else if r.active && !focused && !r.header then
      out := out.push (.rect rr.x rr.y rr.w rr.h (s.theme.bgOr .listInactiveSel th.tabActiveBg))
    else if rowHov && r.header then
      out := out.push
        (.rect (rr.x + 4) (rr.y + 2) (rr.w - min rr.w 8) (rr.h - 4)
          (s.theme.bgOr .listHover th.tabActiveBg) VsM.radiusSmall)
    else if rowHov then
      out := out.push (.rect rr.x rr.y rr.w rr.h (s.theme.bgOr .listHover th.tabActiveBg))
    -- VS Code's tree row (`IconGap`): the twistie padded 8 + 8 ×
    -- depth, its chevron 3 into the 16 box, the contents after the 22 point twistie; a pane
    -- header's chevron 2 in with 2 after it
    let x0 := rr.x + (if r.header then IconGap.before .paneHeader else IconGap.treeIndent r.depth)
    -- indent guides (VS Code's `onHover`)
    if overSide && !r.header && r.depth > 0 then
      for d in [0:r.depth] do
        out := out.push
          (.rect (rr.x + IconGap.guideX d) rr.y 1 rr.h (s.theme.fgOr .indentGuide th.borderLine) 0
            160)
    let cy := rr.y + (rr.h - 16) / 2
    if let some o := r.twistie then
      if m.icons then
        out := out.push
          (.icon
            (if o then
              PxIcons.cpChevD else
                PxIcons.cpChevR)
                  (x0 +
                    (if r.header then 0 else IconGap.twistieGlyph)) cy 16 (s.theme.fgOr .iconFg fg))
    let x1 := if r.header then
      x0 + IconGap.icon + IconGap.after m .paneHeader else x0 + IconGap.twistieBox
    if let some (cp, c) := r.icon then
      if m.icons then out := out.push (PxIcons.iconOp s r.fileIcon cp c x1 cy)
    let x2 := if r.icon.isSome then
      IconGap.labelX m .label x1 else if r.twistie.isNone && !r.header then rr.x + 20 else x1
    let rightW := if r.right.isEmpty then 0 else m.widthPt 12 400 r.right + 12
    let room := rr.x + rr.w - min (rr.x + rr.w) (x2 + rightW + 8)
    let ty := rr.y + (rr.h - min rr.h (m.lineBox r.size)) / 2
    let lfg := if r.selected && focused then s.theme.fgOr .listActiveSel fg else r.fg
    -- the inline input (VS Code's explorer edit box: 20 high in the 22 row, the label's
    -- x to the row's end, `input.background`, a 1 point `focusBorder` outline, radius 4)
    if r.input then
      out := out ++ inputOps s (inputRect rr x2) r.label
      continue
    -- a message row (no icon, no twistie) wraps onto the empty row under it, as VS
    -- Code's view messages wrap
    let msg :=
      r.icon.isNone && r.twistie.isNone && !r.header && m.widthPt r.size r.weight r.label > room &&
      (drawn[k + 1]?.any (·.1.label.isEmpty))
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
      out := out.push
        (.text x2 (ty + VsM.rowH) (m.ellipsize r.size r.weight rest room) r.size lfg r.weight)
    else
      out := out.push (.text x2 ty (m.ellipsize r.size r.weight r.label room) r.size lfg r.weight)
    if !r.right.isEmpty then
      out := out.push
        (.text (rr.x + rr.w - rightW) (rr.y + (rr.h - min rr.h (m.lineBox 12)) / 2) r.right 12
          r.rightFg)
  -- the tree's clip ends with its rows also when nothing comes after them
  if part && nt == drawn.size then out := out.push .unclip
  if osub > 0 && nt + 1 < drawn.size then out := out.push .unclip
  -- the OUTLINE section's slider while the pointer is over the section (VS Code's `auto`)
  let orc := outlineBody s l p hdr
  let overOutline := s.hoverPt.any fun (x, y) =>
    orc.contains x y || (rowRectH p hdr n).contains x (y - min y tail)
  if overOutline then
    if let some t := outlineThumb? s l p hdr then
      out := out.push
        (.rect t.x t.y t.w t.h
          (PxIcons.sliderUnblend (s.theme.bgOr .scrollbarSliderBg th.dim.fg) th.editor.bg)
          VsM.radiusSmall 133)
  -- the input's validation message over the rows under it
  if let some k := rs.findIdx? (·.input) then
    let rr := rowRectH p hdr k
    out := out ++ messageOps s (inputRect rr (inputX m rs[k]! rr))
  -- no folder: VS Code's Open Folder button
  if s.tree.root.toString.isEmpty then
    let b := openButton p
    let bbg := s.theme.bgOr .button th.accent.fg
    let bfg := ThemePalette.controlText th .button bbg
    out := out.push (.rect b.x b.y b.w b.h bbg 2)
    let t := "Open Folder"
    out := out.push
      (.text (b.x + (b.w - min b.w (m.widthPt 13 400 t)) / 2)
        (b.y + (b.h - min b.h (m.lineBox 13)) / 2) t 13 bfg)
  out := out.push .unclip
  return out
where
  openButton (p : PxLayout) : PxRect :=
    let r := rowRect p 1
    ⟨r.x + 19, r.y + 2, r.w - min r.w 38, 26⟩

/-- True if the user drags the sash of the OUTLINE section. -/
def outlineDragging (s : State) : Bool :=
  match s.drag with | some (.outlineSash _) => true | _ => false

/-- The sash of the OUTLINE section when it is hovered or dragged: `sash.hoverBorder`, 4 points
across the card. This is the sash highlight of VS Code. VS Code delays it by 300 ms, but IDEiL shows
it at once, as for its other sashes. -/
def sashOps (s : State) (l : Layout) (p : PxLayout) : Array ChromeOp :=
  match outlineSash? s l p (headerFlags s l) with
  | some r =>
    if outlineDragging s || s.hoverPt.any (fun (x, y) => r.contains x y) then
      #[.rect r.x r.y r.w r.h (s.theme.fgOr .sashHover s.theme.accent.fg)]
    else #[]
  | none => #[]

/-- Each op of the activity bar and the side bar. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp :=
  match l.px with
  | some p => activityOps s p ++ sidebarOps s p l ++ sashOps s l p
  | none => #[]

/-- The column of the cell of the side bar under point `x`. -/
def sideCol (l : Layout) (p : PxLayout) (x : Nat) : Nat :=
  min (l.sidebar.x + l.sidebar.w - min (l.sidebar.x + l.sidebar.w) 3)
    ((x - min x (p.sidebar.x + 1)) * 100 / max p.geom.cellW 1 + l.sidebar.x)

/-- The drawn row of the tree under a point, when the tree is scrolled by part of a row (`treeSub`).
The value is its index from 0 (the first shown row). The row count of the tree stands for the row
after them, shown in part. The value is `none` at rest or outside the whole rows of the tree. -/
def treeRowAt? (s : State) (l : Layout) (p : PxLayout) (hdr : Array Bool) (x y : Nat) :
    Option Nat := Id.run do
  let sub := treeSub s
  let n := treeRows s l
  let tail := treeTail s l p hdr
  if (sub == 0 && tail == 0) || !(treeRect p hdr n tail).contains x y then return none
  let afters := treeAfters s l 3
  let yy := y + sub
  let mut y0 := (rowRectH p hdr 0).y
  for k in [0:n + 3] do
    let isHdr := if k < n then hdr.getD k false else (afters[k - n]?.any (·.header))
    let h := if isHdr then headerH else VsM.rowH
    if yy < y0 + h then return some k
    y0 := y0 + h
  return some (n + 2)

/-- The cell that a point in the side bar card stands for:

* on a row, the cell of the row, with the column from x (the Open Folder button has its own cell);
* on the title or the empty rows, `(cols, rows)`, which is no cell.

The value is `none` outside the card. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (hdr : Array Bool := headerFlags s l) :
    Option (Nat × Nat) := do
  let p ← l.px
  if !p.sidebar.contains x y then none
  let nowhere := (s.cols, s.rows)
  if s.tree.root.toString.isEmpty && (sidebarOps.openButton p).contains x y then
    return (l.sidebar.x + 2, l.sidebar.y)
  let top := p.sidebar.y + 1 + VsM.paneTitleH
  if y < top then return nowhere
  -- the tree scrolled by part of a row: the drawn row under the point (the row shown in part
  -- under its whole rows stands for the last one's cell, `nextRow?`)
  if let some k := treeRowAt? s l p hdr x y then
    return (sideCol l p x, l.sidebar.y + min k (treeRows s l - min (treeRows s l) 1))
  -- the OUTLINE section scrolled by part of a row: the drawn symbol row under the point (the row
  -- shown in part under its whole rows stands for the last one's cell, `nextRow?`)
  if let some j := outlineRowAt? s l p hdr x y then
    let body := (Chrome.outlineRect s l).h - 1
    return (sideCol l p x, l.sidebar.y + treeRows s l + 1 + min j (body - min body 1))
  -- the rows' heights (headers 28); the OUTLINE section under the tree's tail
  let n := treeRows s l
  let tail := treeTail s l p hdr
  let mut k := 0
  let mut y0 := top
  while k < l.sidebar.h do
    if k == n then y0 := y0 + tail
    let h := if hdr.getD k false then headerH else VsM.rowH
    if y < y0 + h then break
    y0 := y0 + h
    k := k + 1
  if k ≥ l.sidebar.h then return nowhere
  return (sideCol l p x, l.sidebar.y + k)

/-- The row on which a point is, after the whole rows of the tree (or of the OUTLINE section). These
are the rows shown in part when the list is scrolled by part of a row. The event stands for the row
this many rows after the cell that `cellAt?` gives. The value 0 means none. -/
def nextRow? (s : State) (x y : Nat) (l : Layout := layout s)
    (hdr : Array Bool := headerFlags s l) : Nat :=
  match l.px with
  | some p =>
    match treeRowAt? s l p hdr x y with
    | some k => if k ≥ treeRows s l then k + 1 - treeRows s l else 0
    | none =>
      match outlineRowAt? s l p hdr x y with
      | some j =>
        let body := (Chrome.outlineRect s l).h - 1
        if j ≥ body then j + 1 - body else 0
      | none => 0
  | none => 0

/-- What a press at a point of the activity bar or of the title of the side bar does. -/
inductive Act
  /-- Run the command `c`. -/
  | cmd (c : Command)
  /-- The press, handled again at window point (`x`, `y`). Source Control presses the branch item of
  the status bar. -/
  | pressPt (x y : Nat)
  /-- The press, handled again on the cell (`col`, `row`) of the reducer. -/
  | pressCell (col row : Nat)
deriving Repr, BEq, Inhabited

/-- The action of a press at point (`x`, `y`) on the activity bar or on the title of the side bar.
The value is `none` in other places. `gitPt` is the point of the branch item of the status bar, if
it is shown. -/
def actionAt? (s : State) (x y : Nat) (gitPt : Option (Nat × Nat)) (l : Layout := layout s) :
    Option Act := do
  let p ← l.px
  if p.sidebar.contains x y && PxIcons.hovered { s with hoverPt := some (x, y) } (titleRect p) then
    let (c, _, _) ← (titleActions p).find? (·.2.2.contains x y)
    return .cmd c
  let (it, _) ← (items p).find? (·.2.contains x y)
  match it with
  | .explorer => return .cmd .toggleSidebar
  | .search => return .cmd .findInFiles
  | .blueprint => return .cmd .blueprintOpenWeb
  | .docs => return .cmd .helpDocs
  | .scm => return match gitPt with | some (gx, gy) => .pressPt gx gy | none => .cmd .gitRefresh
  | .settings => return .cmd .manageMenu  -- a Manage menu beside the gear

/-- The named targets:

* `activity:<explorer|search|scm|blueprint|docs|settings>`;
* `side.title` and `side.action:<newFile|newFolder|refresh>`;
* `tree:<row label>` for the shown rows (the root header as `tree:<NAME>`);
* `section:outline` and `outline:<symbol>`;
* `sash:outline` (the sash of the OUTLINE section). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some p := l.px | return #[]
  let mut out := (items p).map fun (it, r) => (s!"activity:{it.key}", r)
  if p.sidebar.isEmpty then return out
  out := out.push ("side.title", titleRect p)
  for (c, _, b) in titleActions p do
    let k :=
      match c with | .treeNewFile => "newFile" | .treeNewFolder => "newFolder" | _ => "refresh"
    out := out.push (s!"side.action:{k}", b)
  let rs := rows s l
  let hdr := rs.map (·.header)
  let orc := Chrome.outlineRect s l
  let treeH := l.sidebar.h - orc.h
  for k in [0:rs.size] do
    let r := rs[k]!
    -- the inline name input
    if r.input then
      let rr := rowRectH p hdr k
      out := out.push ("tree.input", inputRect rr (inputX s.uiMetrics r rr))
      continue
    if r.label.isEmpty then continue
    let n := r.label.map fun c => if c == ' ' then '_' else c
    let kind := if k < treeH then "tree" else if r.header then "section" else "outline"
    -- the OUTLINE section's rows under the tree's tail, its symbol rows moved up by the part of a
    -- row it is scrolled by
    let below (q : PxRect) : PxRect :=
      let y := q.y + treeTail s l p hdr
      { q with y := if kind == "outline" then y - min y (outlineSub s l) else y }
    out := out.push
      (if kind ==
        "section" then
        ("section:outline", below (rowRectH p hdr k)) else
          (s!"{kind}:{n}", if k < treeH then drawnRect p hdr treeH (treeSub s) k
            else below (rowRectH p hdr k)))
  if s.tree.root.toString.isEmpty then out := out.push ("side.openFolder", sidebarOps.openButton p)
  if let some r := outlineSash? s l p hdr then out := out.push ("sash:outline", r)
  return out

end Ideil.UI.PxSide
