/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Chrome
import Ideil.UI.Panel

/-!
# Tab bar, breadcrumbs and command bar

The cell painters of the bars above the editor:

* the tab bar (`drawTabBar`);
* the breadcrumbs row (`drawBreadcrumbs`);
* the command bar at the top of the window (`drawCommandBar`), with `barAnchor` and `quickPickRect`.
  `quickPickRect` is the box of the quick pick under the command bar.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

open Ideil.Core.Text (padLeft oneLine)

/-- The tab bar, shown from 2 open documents. It has one label for each document, and the active
label is in `tabActive`. A label is ` name* ` when the document is dirty (`EditorDoc.tabLabel`).
When the status bar is hidden, the check mark of a Lean file follows the label, in its color. -/
def drawTabBar (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.tabBar
  if r.isEmpty then return scr
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := s.theme.tabBar }
  -- labels cut to 24 cells, the bar scrolled so the active tab shows, `‹` / `›`
  -- when tabs are hidden on that side (`State.tabBarItems`)
  let (left, more, items) := s.tabBarItems r.w
  let active := s.active
  for (i, dx, label) in items do
    let x := r.x + dx
    if x ≥ r.x + r.w then break
    let st := if i == active then s.theme.tabActive else s.theme.tabBar
    scr := scr.putStr r.y x label st (r.x + r.w - x)
    -- the check state's mark (status bar hidden) in its colour, on the tab's background
    if let some c := s.tabCheckShown? i then
      if let some cs := c.style? s.theme then
        let m := c.mark
        let mw := Ideil.Term.listWidth m.toList
        let lw := Ideil.Term.listWidth label.toList
        -- the label ends ` <mark> ` (` <mark> × ` with the close button)
        let back := mw + 1 + (if label.endsWith "× " then 2 else 0)
        if lw ≥ back && (label.splitOn m).length > 1 then
          scr := scr.putStr r.y (x + lw - back) m { st with fg := cs.fg, bold := cs.bold }
            (r.x + r.w - min (r.x + r.w) (x + lw - back))
  let mark : Style := { s.theme.tabBar with bold := true }
  if left then scr := scr.set r.y r.x { ch := '‹', style := mark }
  if more && r.w > 0 then scr := scr.set r.y (r.x + r.w - 1) { ch := '›', style := mark }
  return scr

/-- The breadcrumbs row: `dir › dir › File.lean › Ns › decl` in `breadcrumbFg`. The file and the
symbols are in the color of the editor, and the file is bold. -/
def drawBreadcrumbs (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.breadcrumbs
  if r.isEmpty then return scr
  let th := s.theme
  let base : Style := { th.breadcrumbFg with bg := th.editor.bg }
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := base }
  let (t, parts) := Chrome.breadcrumbLayout s
  scr := scr.putStr r.y r.x (ellipsize t r.w) base r.w
  for (a, b, c) in parts do
    match c with
    | .dir _ => pure ()
    | _ =>
      for x in [a:b] do
        if x < r.w then
          scr := scr.modifyStyle r.y (r.x + x) fun st =>
            { st with fg := th.editor.fg, bold := c == .file }
  return scr

/-! ### The command bar and the quick pick's box -/

/-- The center box of the command bar as the anchor of the quick pick (`Layout.barAnchor?`). The
value is `none` when the bar is off. -/
def barAnchor (l : Layout) : Option (Nat × Nat × Nat) := l.barAnchor?

/-- The box of the quick pick: under the bar when the bar is shown, else centered. -/
def quickPickRect (s : State) (l : Layout) (q : QuickPickState) : Rect :=
  let (x, y, w, h) := match barAnchor l with
    | some a => q.anchoredRect a s.rows
    | none => q.rect s.cols s.rows
  ⟨x, y, w, h⟩

/-- The command bar. It has these parts:

* ` ◀ ▶`, dim when there is nothing to go back or forward to;
* the center box `file — workspace` in `commandBar`;
* the layout glyphs `▯ ▭ ▯` (sidebar, panel, infoview), with the shown panes in `accent`. -/
def drawCommandBar (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.commandBar
  if r.isEmpty then return scr
  let th := s.theme
  let base : Style := if s.isGui then { bg := th.tabInactiveBg } else {}
  let on (b : Bool) : Style := if b then { th.accent with bg := base.bg } else
    { base with fg := th.dim.fg }
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := base }
  let (cb, cf, cs, cp, ci) := l.barCols
  let arrow (b : Bool) : Style := if b then base else { base with fg := th.dim.fg }
  scr := scr.set r.y cb { ch := '◀', style := arrow !s.nav.back.isEmpty }
  scr := scr.set r.y cf { ch := '▶', style := arrow !s.nav.fwd.isEmpty }
  let b := l.barBox
  -- the `≡` button (the menu tree); in `accent` while its menu is open
  let menuOpen : Bool := match s.overlay with
    | some (.contextMenu m) => m.«from» == .commandBar &&
      (m.parent?.isSome || m.items.any fun it =>
        match it.action with | .submenu _ => true | _ => false)
    | _ => false
  if Layout.barMenuCol < b.x then
    scr :=
      scr.set r.y Layout.barMenuCol { ch := '≡', style := if menuOpen then on true else base }
  if b.w ≥ 4 then
    scr := scr.fill b.y b.x b.w { ch := ' ', style := th.commandBar }
    let ws := s.tree.root.fileName.getD ""
    let t := if ws.isEmpty then s.cur.tabName else s!"{s.cur.tabName} — {ws}"
    let t := ellipsize t (b.w - 2)
    let tw := listWidth t.toList
    scr := scr.putStr b.y (b.x + (b.w - tw) / 2) t th.commandBar tw
  if cs > b.x + b.w then
    scr := scr.set r.y cs { ch := '▯', style := on !l.sidebar.isEmpty }
    scr := scr.set r.y cp { ch := '▭', style := on !l.panel.isEmpty }
    scr := scr.set r.y ci { ch := '▯', style := on !l.infoview.isEmpty }
  return scr

end Ideil.UI
