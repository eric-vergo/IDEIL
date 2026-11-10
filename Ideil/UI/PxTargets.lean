import Ideil.UI.PxFrame
import Ideil.UI.RunChrome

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
  out := out ++ PxSide.targets s
  out := out ++ PxTabs.targets s
  out := out ++ PxCrumbs.targets s
  out := out ++ PxInfo.targets s
  out := out ++ PxInfoBody.targets s  -- round 5 V6
  out := out ++ PxPanel.targets s
  out := out ++ PxScroll.targets s
  out := out ++ PxPick.targets s
  out := out ++ PxTitle.targets s
  out := out ++ PxFind.targets s
  out := out ++ PxHover.targets s ++ PxHelp.targets s ++ PxThemeEd.targets s  -- round 5 V5
  out := out ++ PxMenu.targets s
  out := out ++ PxDialog.targets s
  out := out ++ statusTargets s p
  return out

/-- The rectangle of target `name` (the last one of that name). -/
def find? (s : State) (name : String) : Option PxRect :=
  ((targets s).reverse.find? (·.1 == name)).map (·.2)

/-- The topmost target under a point. -/
def at? (s : State) (x y : Nat) : Option String :=
  ((targets s).reverse.find? (·.2.contains x y)).map (·.1)

/-- The targets file's lines: `name x y w h` (points; names have no spaces). -/
def lines (s : State) : Array String := Id.run do
  let some p := (layout s).px | return #[]
  -- the cell size and every tile (`#tile col row cols rows x y`), for `mac-drive.sh cell`
  let mut out := #[s!"#cell {p.geom.cellW} {p.geom.cellH} {s.cols} {s.rows}"]
  for t in PxFrame.tiles s do
    out := out.push s!"#tile {t.src.x} {t.src.y} {t.src.w} {t.src.h} {t.x} {t.y}"
  return out ++ (targets s).map fun (n, r) => s!"{n} {r.x} {r.y} {r.w} {r.h}"

end Ideil.UI.PxTargets
