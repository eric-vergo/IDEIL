/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThProv
import LeanTests.V2Theme

/-!
# The slots the views started drawing

Run alone with `IDEIL_TH12_ONLY=1` (`LeanTests/Gui.lean`'s `main`), and inside the `IDEIL_TH_ONLY=1`
run. Checks of the slots that the theme file, the designer and the VS Code mapping knew but that
no view painted (`docs/decisions/WP7-TH12-undrawn-slots.md`, group (a)):

1. per slot, through the owner probe: a built-in scene draws an element the slot owns, and a click
   there (the designer's `pick?` on the mark under the point; `b` for a background under a glyph)
   names the slot, in the GUI and, where the cells draw it at the reference size, in the terminal;
2. the VS Code presets look as before where VS Code does not show the element: the current line's
   outline in the line's own colour on Dark 2026 and Light 2026, the terminal panel and the side
   bar's headers in the panel's and the side bar's colours on Dark+, the terminal UI's terminal
   panel in the terminal's own colours;
3. IDEiL Dark and IDEiL Light: no measured pair of a newly drawn slot fails its contrast target;
4. the slots no view draws are the decision file's group (b), as many as `docs/THEMES.md` says
   (with the slot metadata's own checks).
-/

namespace ThDraw

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.Scene
open LeanTests.Support (Check)

/-- The slots drawn since: the channel a click names, the scene and preset that show it, whether
the cells draw it at the terminal's reference size, and the region it is drawn in. -/
def drawnSlots : Array (ThemeSlot × Paint.Channel × Scene.Id × String × Bool × String) :=
  #[(.currentLineBorder, .fg, .hover, "darkModern", false, "editor, line 6"),
    (.indentGuideActive, .fg, .workbench, "dark2026", false, "editor, line 3"),
    (.bracketMatchBorder, .fg, .workbench, "dark2026", false, "editor, line 2"),
    (.selectionHighlightBg, .bg, .menu, "dark2026", true, "editor, line 16"),
    (.inactiveSelectionBg, .bg, .terminal, "dark2026", true, "editor, line 5"),
    (.whitespace, .fg, .workbench, "dark2026", true, "editor, line 2"),
    (.hoverHighlightBg, .bg, .hover, "dark2026", true, "editor, line 6"),
    (.diffAddedTextBg, .bg, .diff, "dark2026", true, "editor"),
    (.diffRemovedTextBg, .bg, .diff, "dark2026", true, "editor"),
    (.terminal, .fg, .terminal, "dark2026", true, "terminal"),
    (.terminalCursor, .fg, .terminal, "dark2026", false, "terminal"),
    (.terminalSelectionBg, .bg, .terminal, "dark2026", true, "terminal"),
    (.gitTreeAdded, .fg, .workbench, "dark2026", false, "explorer"),
    (.gitTreeModified, .fg, .workbench, "dark2026", false, "explorer"),
    (.gitTreeDeleted, .fg, .workbench, "dark2026", false, "explorer"),
    (.gitTreeUntracked, .fg, .workbench, "dark2026", false, "explorer"),
    (.gitTreeConflict, .fg, .workbench, "dark2026", false, "explorer"),
    (.sectionHeader, .fg, .workbench, "dark2026", false, "explorer"),
    (.statusItemError, .bg, .dialog, "dark2026", true, "status bar"),
    (.statusItemWarning, .bg, .split, "dark2026", true, "status bar"),
    (.statusItemProminent, .bg, .split, "dark2026", true, "status bar"),
    (.scrollbarShadow, .fg, .dialog, "dark2026", false, "editor"),
    (.menuSeparator, .fg, .menu, "dark2026", false, "context menu"),
    (.pickerGroup, .fg, .search, "dark2026", false, "quick pick")]

/-- The preset of a key of `ThProv.matrix`. -/
def preset (key : String) : ThemeSpec :=
  ((ThProv.matrix.find? (·.1 == key)).map (·.2)).getD .dark2026

/-- Scene `id` probed on front end `fe` with the preset `key`. -/
def probeOf (fe : ThemeSlot.FrontEnd) (id : Scene.Id) (key : String) : ThProv.Probed :=
  ThProv.probe fe id.key id key (preset key) (ThProv.built (Scene.get id) fe)

/-- The places of the probe's map: every point of the boxes the slot channel owns, on a grid
(points with tiles, cells otherwise), the boxes' centres first. -/
def places (p : ThProv.Probed) (k : ThemeSlot) (ch : Paint.Channel) : Array (Nat × Nat) := Id.run do
  let bs := p.map.regions k ch
  let step := if p.fe == .gui then 2 else 1
  let mut out := bs.map (·.centre)
  for b in bs do
    for i in [0:(b.h + step - 1) / step] do
      for j in [0:(b.w + step - 1) / step] do
        if out.size < 4000 then out := out.push (b.x + j * step, b.y + i * step)
  return out

/-- The first place where a click names slot channel `k`/`ch`, and whether it took `b` (the
background under a glyph). -/
def clickNames? (p : ThProv.Probed) (k : ThemeSlot) (ch : Paint.Channel) :
    Option ((Nat × Nat) × Bool) := Id.run do
  let want : ThemePreview.Selection := .slot k ch
  let markAt (x y : Nat) := if p.fe == .gui then p.map.at? x y else p.map.atCell? x y
  for (x, y) in places p k ch do
    if let some mk := markAt x y then
      if ThemeEditor.pick? mk false == some want then return some ((x, y), false)
      if ThemeEditor.pick? mk true == some want then return some ((x, y), true)
  return none

/-- The region of the scene a place is in. -/
def regionOf (p : ThProv.Probed) (x y : Nat) : String :=
  (regionAt? (regionsOf p.st) x y).getD ""

/-- Checks 1: every newly drawn slot is owned in its scene and named by a click there. -/
def runClicks (ck : Check) : IO Unit := do
  for (k, ch, id, key, cells, region) in drawnSlots do
    let fes : Array ThemeSlot.FrontEnd := if cells then #[.gui, .terminal] else #[.gui]
    for fe in fes do
      let p := probeOf fe id key
      let hit := if p.err.isSome then none else clickNames? p k ch
      let inRegion := hit.any fun ((x, y), _) => (regionOf p x y).startsWith region
      ck s!"TH12: {k.key} is drawn in the {id.key} scene ({key}, {ThProv.feName fe}) and a click \
          in the {region} names it"
        (k.drawnIn fe && hit.isSome && inRegion)
        s!"{p.err.getD ""} regions {(p.map.regions k ch).size} hit {hit.map (·.1)} in \
          {(hit.map fun ((x, y), _) => regionOf p x y).getD "-"}"

/-- The colour of the first box decoration (the cursor line's outline) of a cell frame. -/
def lineBox? (scr : Screen) (y : Nat) : Option Color :=
  scr.decos.findSome? fun
    | .box _ y' w 1 c _ _ => if y' == y && w > 1 then some c else none
    | _ => none

/-- Checks 2: the VS Code presets keep their look where VS Code does not show the element. -/
def runLook (ck : Check) : IO Unit := do
  -- the current line's outline: in the line's own background where the theme gives the line one
  for (key, sp) in #[("dark2026", ThemeSpec.dark2026), ("light2026", ThemeSpec.light2026)] do
    let st := themed (ThProv.built (Scene.get .hover) .gui) sp {}
    let scr := render st st.cols st.rows
    let l := layout st
    let y := l.text.y + (st.buf.cur.line - st.scrollLine)
    ck s!"TH12: {key}: the current line's outline is the line's background (VS Code draws none)"
      (lineBox? scr y == some st.theme.currentLineBg && st.theme.currentLineBg != .default)
      s!"{reprStr (lineBox? scr y)}"
  -- Dark Modern draws it in its border colour (VS Code: the theme gives the line no background)
  let st := themed (ThProv.built (Scene.get .hover) .gui) ThemeSpec.darkModern {}
  let scr := render st st.cols st.rows
  let y := (layout st).text.y + (st.buf.cur.line - st.scrollLine)
  ck "TH12: Dark Modern: the current line's outline is editor.lineHighlightBorder"
    (lineBox? scr y == some (ThemeSpec.darkModern.get .currentLineBorder).fg) ""
  -- Dark+ (GUI): the terminal panel and the section headers keep the panel's and the side bar's
  -- colours (their slots are unset)
  ck "TH12: Dark+ leaves the terminal panel's and the section headers' slots unset"
    ([ThemeSlot.terminal, .terminalCursor, .terminalSelectionBg, .sectionHeader].all fun k =>
      [ThemeSpec.darkPlusGui, .darkPlus, .dark16, .dark2026Term].all fun sp => sp.get k == {}) ""
  -- the terminal UI's terminal panel: the program's default colours stay the terminal's
  for (key, sp) in #[("darkPlus", ThemeSpec.darkPlus), ("dark2026Term", ThemeSpec.dark2026Term)] do
    let st := themed (ThProv.built (Scene.get .terminal) .terminal) sp {}
    let scr := render st st.cols st.rows
    let b := Terminal.bodyRect (layout st)
    let row := scr.cells.getD (b.y + 6) #[]
    let dollar := row.findIdx? (·.ch == '$')
    ck s!"TH12: {key} terminal UI: the shell's default text keeps the terminal's own colours"
      (dollar.any fun i => (row[i]!).style.fg == .default && (row[i]!).style.bg == .default)
      s!"{(dollar.map fun i => reprStr (row[i]!).style).getD "no $"}"

/-- The slots of group (a). -/
def newSlots : Array ThemeSlot := drawnSlots.map (·.1)

/-- The sixteen ANSI colour slots. -/
def ansiSlots : Array ThemeSlot :=
  #[.ansiBlack, .ansiRed, .ansiGreen, .ansiYellow, .ansiBlue, .ansiMagenta, .ansiCyan, .ansiWhite,
    .ansiBrightBlack, .ansiBrightRed, .ansiBrightGreen, .ansiBrightYellow, .ansiBrightBlue,
    .ansiBrightMagenta, .ansiBrightCyan, .ansiBrightWhite]

/-- A paint's owner as `key.fg` / `key.bg` (else its description). -/
def ownerKey (p : Paint.Paint) : String :=
  match p.owner with
  | .slot k ch => s!"{k.key}.{if ch == .fg then "fg" else "bg"}"
  | o => reprStr o

/-- Checks 3: no measured pair of a newly drawn slot fails its target on IDEiL Dark and IDEiL
Light, in every scene and front end. -/
def runContrast (ck : Check) : IO Unit := do
  for key in #["ideilDark", "ideilLight"] do
    let mut bad : Array String := #[]
    let mut n := 0
    for fe in #[ThemeSlot.FrontEnd.gui, .terminal] do
      for sc in Scene.all do
        let p := probeOf fe sc.id key
        if p.err.isSome then
          bad := bad.push s!"{sc.id.key}: {p.err.getD ""}"
          continue
        for pr in p.map.pairs sc.id (regionsOf p.st) do
          if pr.role == .surface then continue
          let mine (pt : Paint.Paint) : Bool :=
            newSlots.any fun k => pt.owner == .slot k .fg || pt.owner == .slot k .bg ||
              pt.drawn == .slot k .fg || pt.drawn == .slot k .bg
          if !(mine pr.fg || mine pr.bg) then continue
          -- colours the program in the terminal chose (its 256-colour and 24-bit runs, its ANSI
          -- backgrounds) are its own; VS Code raises them to 4.5:1 at run time
          -- (`terminal.integrated.minimumContrastRatio`, a feature IDEiL does not have)
          let programBg := pr.bg.owner == .site .program ||
            (sc.id == .terminal && ansiSlots.any fun k => pr.bg.owner == .slot k .fg)
          if pr.fg.owner == .site .program || programBg then continue
          if let some r := pr.ratio p.sp p.pal then
            n := n + 1
            if r < pr.role.target - 0.005 && bad.size < 40 then
              bad := bad.push s!"{sc.id.key}/{ThProv.feName fe}: {ownerKey pr.fg} on \
                {ownerKey pr.bg} {r} < {pr.role.target} at {pr.where_}"
    ck s!"TH12: {key}: the newly drawn slots' measured pairs ({n}) all meet their targets"
      (bad.isEmpty && n > 0) s!"{bad}"

/-- Checks 4: the slots no view draws are group (b). -/
def groupB : Array ThemeSlot :=
  #[.wordHighlightBg, .ruler, .codeLens, .stickyScrollBg, .activityBarActiveBorder,
    .statusBarBorder, .dropdown, .dropdownBorder, .notificationHeader, .peekBorder, .peekTitle,
    .peekEditorBg, .peekResult, .peekMatchBg, .titleBarBorder, .diagHint, .gitTreeIgnored]

/-- Checks 4: group (b) is exactly the undrawn slots, counted as `docs/THEMES.md` counts them. -/
def runGroups (ck : Check) : IO Unit := do
  let undrawn := ThemeSlot.all.filter (!·.drawn)
  let doc ← IO.FS.readFile "docs/THEMES.md"
  ck s!"TH12: the undrawn slots are group (b), {groupB.size}, the count of docs/THEMES.md"
    (undrawn == groupB && V2Theme.undrawnCount == groupB.size &&
      V2Theme.documentedCount doc == some groupB.size &&
      newSlots.all (·.drawn) && newSlots.size + groupB.size == 41)
    s!"{undrawn.map (·.key)}"

/-- Every check of this module, with the slot metadata's checks (`V2Theme.designerChecks`: the
undrawn list of `docs/THEMES.md`, the docstrings, the pixel painters' reads). -/
def runAll (ck : Check) : IO Unit := do
  V2Theme.designerChecks ck (← IO.FS.readFile "docs/THEMES.md")
  runGroups ck
  runClicks ck
  runLook ck
  runContrast ck

end ThDraw
