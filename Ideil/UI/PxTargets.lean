import Ideil.UI.PxFrame
import Ideil.UI.RunChrome
import Ideil.UI.MathView  -- round 6 M2: the `math:<i>` targets

/-!
# Named mouse targets (round 5 V3)

Every clickable chrome item's rectangle in window points, by name, computed from the same placement
functions the drawing uses (`docs/decisions/WP5-V3-chrome.md`, "Named targets"). Scripts address
items by name (`mouse press @status:gotoLine`, `move @tab:ok.lean`, `IdeilGui.Script`), the GUI shell
resolves a name to its rectangle's centre and sends a real point event (so the point → cell path is
the one tested), `scripts/mac-drive.sh target <name>` clicks it with real input (the targets file
next to the geometry file), and unit tests look items up with `find?`.

Names are `kind:key`; the kinds so far:
- `card:<title|activity|sidebar|editor|panel|status>`, `tile:<tile name>`;
- `status:<item>`: the status items by what a click does (`RunChrome.StatusHit`: `gotoLine`,
  `problems`, `gitRefresh`, `lang`, `blueprint`, `engine`, `kernel`, `check`, `fixes`, `help`,
  `file`, `sorries`), others `status:<n>` (their index).
-/

namespace Ideil.UI.PxTargets

open Ideil.Term

/-- `RunChrome.StatusHit` as a target key. -/
def hitKey : RunChrome.StatusHit → String
  | .gotoLine => "gotoLine" | .problems => "problems" | .gitRefresh => "gitRefresh" | .lang => "lang"
  | .blueprint => "blueprint" | .engine => "engine" | .kernel => "kernel" | .check => "check"
  | .fixes => "fixes" | .help => "help" | .file => "file" | .sorries => "sorries"

/-- The status items. -/
def statusTargets (s : State) (p : PxLayout) : Array (String × PxRect) := Id.run do
  let segs := PxChrome.segments s.uiMetrics (statusText s) p.statusItems p.geom.cellW PxChrome.placement
  let mut out := #[]
  for i in [0:segs.size] do
    let g := segs[i]!
    let key := match RunChrome.statusHit s g.col with | some h => hitKey h | none => toString i
    out := out.push (s!"status:{key}", (⟨g.x, p.statusItems.y, g.w, p.statusItems.h⟩ : PxRect))
  return out

/-- Every named target of the frame (empty without pixel geometry). Later entries are on top. -/
def targets (s : State) : Array (String × PxRect) := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  let mut out : Array (String × PxRect) := #[]
  for (n, r) in [("title", p.title), ("activity", p.activity), ("sidebar", p.sidebar), ("editor", p.editor),
      ("panel", p.panel), ("status", p.status)] do
    if !r.isEmpty then out := out.push (s!"card:{n}", r)
  for t in PxFrame.tiles s do
    if !t.name.isEmpty then out := out.push (s!"tile:{t.name}", p.tileRect t)
  -- round 5 V7: the split's sash (4 points around the border's point)
  if p.splitCol > 0 then out := out.push ("split.sash", ⟨p.splitX - min p.splitX 2, p.editor.y, 4, p.editor.h⟩)
  out := out ++ PxSide.targets s
  out := out ++ PxTabs.targets s
  out := out ++ PxCrumbs.targets s
  out := out ++ PxInfo.targets s
  out := out ++ PxInfoBody.targets s  -- round 5 V6
  out := out ++ PxPanelList.targets s
  out := out ++ PxImage.targets s
  out := out ++ PxPicker.targets s
  out := out ++ PxPanel.targets s
  out := out ++ PxScroll.targets s
  out := out ++ PxPick.targets s
  out := out ++ PxTitle.targets s
  out := out ++ PxFind.targets s
  out := out ++ PxWeb.targets s  -- A3: the web tab's toolbar
  out := out ++ PxHover.targets s ++ PxHelp.targets s ++ PxThemeEd.targets s  -- round 5 V5
  out := out ++ PxMenu.targets s
  out := out ++ PxDialog.targets s
  out := out ++ statusTargets s p
  -- round 6 M2: the drawn formulas, `math:0` … in screen order
  let ts := PxFrame.tiles s
  let ms := s.mathCellRects
  for h : i in [0:ms.size] do
    let (x, y, w, hh) := ms[i]
    out := out.push (s!"math:{i}", PxFrame.rectPt p ts ⟨x, y, w, hh⟩)
  return out

/-- The rectangle of target `name` (the last one of that name). -/
def find? (s : State) (name : String) : Option PxRect :=
  ((targets s).reverse.find? (·.1 == name)).map (·.2)

/-- The topmost target under a point. -/
def at? (s : State) (x y : Nat) : Option String :=
  ((targets s).reverse.find? (·.2.contains x y)).map (·.1)

/-! ## Round 5 V6: tooltips for the icon-only controls

VS Code shows an action's title in a hover after `workbench.hover.delay` (1500 ms on macOS) of the
pointer resting on it: the hover widget (`editorHoverWidget.*`, r4, `shadow-lg`, 13 point text,
padded 4 / 8) under the item (right of it in the activity bar). `tooltipText` names the controls
that have no label of their own. The shell draws a frame when the delay has passed (a check per
idle tick; no frames otherwise, `Loop.present`). -/

/-- `workbench.hover.delay` on macOS. -/
def tooltipDelay : Nat := 1500

def tooltipText (name : String) : Option String :=
  match name with
  | "activity:explorer" => some "Explorer" | "activity:search" => some "Search"
  | "activity:scm" => some "Source Control" | "activity:blueprint" => some "Blueprint"
  | "activity:settings" => some "Manage"
  | "title.menu" => some "Application Menu" | "title.back" => some "Go Back" | "title.forward" => some "Go Forward"
  | "title.sidebar" => some "Toggle Primary Side Bar" | "title.panel" => some "Toggle Panel"
  | "title.infoview" => some "Toggle Infoview"
  | "tabs.split" | "tabs.split2" => some "Split Editor Right" | "tabs.more" | "tabs.more2" => some "More Actions…"
  | "panel.action:close" => some "Hide Panel" | "panel.action:max" => some "Maximize Panel Size"
  | "panel.action:add" => some "New Terminal" | "panel.action:refresh" => some "Run Again"
  | "infoview.pin" => some "Pin" | "infoview.pause" => some "Pause Updating"
  | "side.action:newFile" => some "New File…" | "side.action:newFolder" => some "New Folder…"
  | "side.action:refresh" => some "Refresh Explorer"
  | "toast.close" => some "Clear Notification"
  | "image.fit" => some "Fit to Window" | "image.actual" => some "Actual Size"
  | "image.zoomIn" => some "Zoom In" | "image.zoomOut" => some "Zoom Out"
  | "web:back" => some "Back" | "web:forward" => some "Forward" | "web:reload" => some "Reload"  -- A3
  | n =>
    if n.startsWith "tab.close:" then some "Close"
    else if n.startsWith "toast.close:" then some "Clear Notification"
    else if n.startsWith "panel.button:" && n != "panel.button:Cancel" then some (n.drop 13).toString
    else none

/-- The tooltip under the resting pointer: its text and its control's box (`none` before the delay). -/
def tooltip? (s : State) : Option (String × PxRect) := do
  let (x, y) ← s.hoverPt
  if s.nowMs < s.hoverSince + tooltipDelay || s.drag.isSome || s.overlay.isSome then none
  let (n, r) ← (targets s).reverse.find? fun (n, r) => r.contains x y && (tooltipText n).isSome
  return ((tooltipText n).getD "", r)

/-- The tooltip's box and ops. -/
def tooltipOps (s : State) : Array ChromeOp := Id.run do
  let some (t, r) := tooltip? s | return #[]
  let some p := (layout s).px | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let w := m.widthPt 13 400 t + 16
  let h := m.lineBox 13 + 8
  let side := r.x + r.w ≤ p.activity.x + p.activity.w
  let (bx, by0) := if side then (r.x + r.w + 6, r.y + (r.h - min r.h h) / 2)
    else (max 4 (min (r.x + r.w / 2 - min (r.x + r.w / 2) (w / 2)) (p.window.w - min p.window.w (w + 4))), r.y + r.h + 4)
  let by0 := if by0 + h + 4 > p.window.h then r.y - min r.y (h + 4) else by0
  let bg := match (th.get .hover).bg with | .default => th.tabActiveBg | c => c
  let bd := match (th.get .hoverBorder).fg with | .default => th.borderLine | c => c
  let fg := match (th.get .hover).fg with | .default => th.editor.fg | c => c
  #[.shadow bx by0 w h (.rgb 0 0 0) 4 8 36, .rect bx by0 w h bg 4, .stroke bx by0 w h bd 1 4,
    .text (bx + 8) (by0 + 4) t 13 fg]

/-- The targets file's lines: `name x y w h` (points; names have no spaces). -/
def lines (s : State) : Array String := Id.run do
  let some p := (layout s).px | return #[]
  -- the cell size and every tile (`#tile col row cols rows x y`), for `mac-drive.sh cell`
  let mut out := #[s!"#cell {p.geom.cellW} {p.geom.cellH} {s.cols} {s.rows}"]
  for t in PxFrame.tiles s do
    out := out.push s!"#tile {t.src.x} {t.src.y} {t.src.w} {t.src.h} {t.x} {t.y}"
  return out ++ (targets s).map fun (n, r) => s!"{n} {r.x} {r.y} {r.w} {r.h}"

end Ideil.UI.PxTargets
