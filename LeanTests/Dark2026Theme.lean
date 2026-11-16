/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Color
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Palette
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Dark 2026 theme tests

Checks of Dark 2026 as the GUI default (`docs/decisions/WP5-V2-dark-2026.md`), run
from `LeanTests/Gui.lean`'s `main`: the generated VS Code tables (one row per slot, in slot order;
the alpha blend of every row), the presets built from them and the documented VS Code values,
`docs/THEMES.md`'s table = `ThemeVsCode.markdown`, contrast of the text roles, the text format
round trip (also an old 74-slot `theme.conf`), the terminal's Dark 2026, the start themes, the
pick and the commands.
-/

namespace Dark2026Theme

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def tables : List (String × Array ThemeVsCode.Row) :=
  [("dark2026", ThemeVsCode.dark2026Rows), ("darkModern", ThemeVsCode.darkModernRows),
   ("light2026", ThemeVsCode.light2026Rows), ("darkPlusVs", ThemeVsCode.darkPlusVsRows),
   ("lightPlusVs", ThemeVsCode.lightPlusVsRows)]

private def rgbOf? (c : Color) : Option Ideil.Core.Color.Rgb :=
  match c with | .rgb r g b => some ⟨r, g, b⟩ | _ => none

private def hexOf (h : String) : Color :=
  match ThemeSpec.hexBytes? h with
  | some #[r, g, b] => .rgb r.toUInt8 g.toUInt8 b.toUInt8
  | _ => .default

/-- The slots whose foreground is text (lines, borders, guides, shadows are not). -/
def textSlots : Array ThemeSlot := #[
  .editor, .gutter, .gutterCurrent, .tokKeyword, .tokHashCommand, .tokComment, .tokDocComment,
  .tokString, .tokInterp, .tokChar, .tokNumber, .tokAttribute, .tokSorry, .semFunction,
  .semVariable,
  .semProperty, .tabBar, .tabActive, .header, .dim, .status, .confirm, .popup, .popupSel,
  .commandBar,
  .breadcrumbFg, .sidebarFg, .sidebarTitle, .sectionHeader, .activityBar, .activityBarInactiveFg,
  .badge, .tabHover, .tabInactiveFg, .tabUnfocusedActiveFg, .breadcrumbFocusFg,
  .statusItemProminent,
  .statusItemError, .statusItemWarning, .widget, .input, .inputPlaceholder, .dropdown, .button,
  .buttonSecondary, .listActiveSel, .listInactiveSel, .listHover, .listHighlight, .menu, .menuSel,
  .suggest, .suggestHighlight, .hover, .notification, .notificationHeader, .peekTitle, .peekResult,
  .titleBar, .iconFg, .pickerGroup, .infoGoal, .infoHyp, .infoTurnstile, .infoCase, .infoStale,
  .panelHeader, .panelSel, .panelError, .panel, .panelTitleInactive, .msgError, .msgWarning,
  .msgInfo,
  .lensError, .lensWarning, .lensInfo, .diagError, .diagWarning, .diagInfo, .terminal, .success,
  .abbrevFg, .codeLens, .linkActive, .gitTreeAdded, .gitTreeModified, .gitTreeDeleted,
  .gitTreeUntracked, .gitTreeIgnored, .gitTreeConflict]

/-- Text roles under 4.5:1 that VS Code itself ships so (the values are VS Code's, unchanged):
Dark 2026's white on `statusBarItem.prominentBackground` #3994BC, the `#555555` placeholder and
disabled text; Dark Modern's line numbers `#6E7681`, disabled text, the registry's deleted-file
`#C74E39`; Light 2026's prominent item, placeholder, disabled text, `editorWarning.foreground`
`#BF8803` (diagnostics and lens) and the ignored-file grey. -/
def contrastExceptions : List (String × List ThemeSlot) :=
  [("dark2026", [.statusItemProminent, .inputPlaceholder, .infoStale]),
   ("darkModern", [.gutter, .infoStale, .gitTreeDeleted]),
   -- the Lean 4 extension's light infoview colours (`lean4.infoView.hypothesisName` #CC7A00,
   -- `turnstile` #367CB6) are its own
   ("light2026", [.statusItemProminent, .inputPlaceholder, .infoHyp, .infoTurnstile, .infoStale,
       .lensWarning, .diagWarning, .gitTreeIgnored])]

/-- The text between `<!-- <tag> begin -->` and `<!-- <tag> end -->` lines. -/
def between (doc tag : String) : Option String :=
  match doc.splitOn s!"<!-- {tag} begin -->\n" with
  | [_, rest] => match rest.splitOn s!"<!-- {tag} end -->" with
    | [body, _] => some body
    | _ => none
  | _ => none

/-- The slots `docs/THEMES.md` lists as drawn by no view: the backticked keys between "slots are
in the theme file" and "Every other slot is drawn.". -/
def documentedUndrawn (doc : String) : Option (List ThemeSlot) := do
  let rest ← (doc.splitOn " slots are in the theme file")[1]?
  let body ← (rest.splitOn "Every other slot is drawn.")[0]?
  let keys := (body.splitOn "`").toArray.toList.zipIdx.filterMap fun (s, i) =>
    if i % 2 == 1 then some s else none
  return keys.filterMap ThemeSlot.ofKey?

/-- The number `docs/THEMES.md` gives for the slots drawn by no view ("N slots are in the theme
file"). -/
def documentedCount (doc : String) : Option Nat := do
  let pre ← (doc.splitOn " slots are in the theme file")[0]?
  let word ← (pre.splitOn "- ").getLast?
  word.trimAscii.toString.toNat?

/-- The slots no view draws: those waiting for a feature IDEiL does not have (group (b) of the
decision record on the undrawn slots, `LeanTests/ThDraw.lean`'s `groupB`). -/
def undrawnCount : Nat := 17

/-- The constructors of `ThemeSlot` whose docstring says "Not drawn yet." in the source `src`. -/
def notDrawnInSource (src : String) : List String := Id.run do
  let body := ((src.splitOn "inductive ThemeSlot where")[1]?.getD "").splitOn "deriving"
  let mut doc := ""
  let mut out := #[]
  for ln in (body[0]?.getD "").splitOn "\n" do
    let l := ln.trimAscii.toString
    if l.startsWith "| " then
      if (doc.splitOn "Not drawn yet.").length > 1 then out := out.push (l.drop 2).toString
      doc := ""
    else if !l.startsWith "--" then doc := doc ++ " " ++ l
  return out.toList

/-- The slot a constructor name stands for. -/
def slotOfName? (n : String) : Option ThemeSlot :=
  ThemeSlot.all.find? fun sl => ((reprStr sl).splitOn ".").getLast? == some n

/-- The slots the source text `src` reads through `get`, `bgOr`, `fgOr` or `slotFg`. -/
def slotsRead (src : String) : List ThemeSlot := Id.run do
  let mut out : Array ThemeSlot := #[]
  for key in ["get .", "bgOr .", "fgOr .", "slotFg th ."] do
    for piece in (src.splitOn key).drop 1 do
      let n := String.ofList (piece.toList.takeWhile Char.isAlphanum)
      if let some sl := slotOfName? n then
        if !out.contains sl then out := out.push sl
  return out.toList

open ThemeSlot in
/-- The theme designer's metadata (`ThemeSlot.info`): the tabs partition the slots, every
foreground has a surface, the undrawn slots are the documented ones, the front ends agree with the
painters. `doc` is `docs/THEMES.md`. -/
def designerChecks (check : Check) (doc : String) : IO Unit := do
  let sizes := Tab.all.map fun tb => (onTab tb).size
  check "TH2: the tabs partition all 190 slots (Palette and Check hold none)"
    (sizes.foldl (· + ·) 0 == all.size && all.all (!·.tab.isVirtual) &&
      Tab.all.all fun tb => tb.isVirtual == (onTab tb).isEmpty) s!"{sizes}"
  check "TH2: the designer's examples: panel.progress Editor, chrome.success Info and Panel, \
      editor.abbrevFg Syntax"
    (progress.tab == .editor && success.tab == .infoPanel && abbrevFg.tab == .syntax) ""
  check "TH2: every subheading of a tab has a slot, every slot's subheading is its tab's"
    (Tab.all.all fun tb =>
      (headings tb).all (fun h => (onTab tb).any (·.heading == h)) &&
      (onTab tb).all fun sl => (headings tb).contains sl.heading) ""
  let noSurface := all.filter fun sl => sl.paints.usesFg && !sl.paints.usesBg && sl.surface.isNone
  check "TH2: every slot with a foreground but no background has a surface" noSurface.isEmpty
    s!"{noSurface.map (·.key)}"
  let badSurf := all.filter fun sl =>
    !(sl.surfaces.all (·.paints.usesBg)) ||
    (sl.paints == .fill && !sl.surfaces.isEmpty) ||
    (sl.paints.usesFg && sl.paints.usesBg && sl.surface != some sl) ||
    (!sl.paints.usesBg && sl.surfaces.contains sl)
  check "TH2: surfaces are surfaces; a fill has none, a slot with its own surface lists it first"
    badSurf.isEmpty s!"{badSurf.map (·.key)}"
  let fgless := textSlots.filter (!·.paints.usesFg)
  check "TH2: the contrast test's text slots all use their foreground" fgless.isEmpty
    s!"{fgless.map (·.key)}"
  let undrawn := (all.filter (!·.drawn)).toList
  check s!"TH2: the undrawn slots = the {undrawnCount} of docs/THEMES.md (its count and its list)"
    (undrawn.length == undrawnCount && documentedCount doc == some undrawnCount &&
      documentedUndrawn doc == some undrawn)
    s!"{undrawn.length} {documentedCount doc} {(documentedUndrawn doc).map (·.map (·.key))}"
  let src ← IO.FS.readFile "Ideil/UI/ThemeSlot.lean"
  check "TH2: the undrawn slots = the constructors documented \"Not drawn yet.\""
    (notDrawnInSource src == undrawn.map fun sl => ((reprStr sl).splitOn ".").getLast!)
    s!"{notDrawnInSource src}"
  -- every slot a pixel painter reads is drawn by the pixel GUI; the backend palette's by both
  let mut pxMiss : Array String := #[]
  for e in ← System.FilePath.readDir "Ideil/UI" do
    if e.fileName.startsWith "Px" && e.fileName.endsWith ".lean" then
      for sl in slotsRead (← IO.FS.readFile e.path) do
        if !sl.drawnIn .gui then pxMiss := pxMiss.push s!"{e.fileName}: {sl.key}"
  for sl in slotsRead (← IO.FS.readFile "IdeilGui/Palette.lean") do
    if !(sl.drawnIn .gui && sl.drawnIn .guiCells) then pxMiss := pxMiss.push s!"Palette: {sl.key}"
  check "TH2: every slot the pixel painters and the GUI palette read is drawn there"
    pxMiss.isEmpty s!"{pxMiss}"
  check "TH2: front ends: the terminal's own borders, the cell GUI's edges, the GUI's infoview"
    ((all.filter (·.terminalOnly)).toList == [border, borderActive, helpBorder] &&
      (all.filter (fun sl => sl.drawnIn .guiCells && !sl.drawnIn .gui &&
        !sl.drawnIn .terminal)).toList == [panelEdge, findEdge] &&
      [infoGoal, infoHyp, infoTurnstile, infoCase, cursor, ansiRed, linkActive].all (·.guiOnly) &&
      [editor, tokKeyword, status, diagError, gitAdded, borderLine].all fun sl =>
        FrontEnd.all.all sl.drawnIn) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. slots: 190, `index` = position in `all`, keys at most 24 characters (the editor's list
  -- width)
  let all := ThemeSlot.all
  check "V2: 190 slots, index = position in all" (all.size == 190 &&
    (List.range all.size).all fun i => all[i]!.index == i) s!"{all.size}"
  check "V2: keys unique, at most 24 characters (the theme editor's list keeps its width)"
    (all.all (·.key.length ≤ 24) && (all.map (·.key)).toList.eraseDups.length == all.size)
    s!"{(all.filter (·.key.length > 24)).map (·.key)}"
  check "V2: the V2 slots end their groups (Editor, Chrome, Panel, Diagnostics, Git, then Terminal)"
    ((all.map (·.group)).toList.eraseDups ==
      ["Editor", "Tokens", "Semantic", "Chrome", "Infoview", "Panel", "Diagnostics", "Git",
        "Terminal"]) ""
  -- 2. the generated tables: one row per slot, in order; every alpha colour blended as the
  -- generator did
  for (n, rows) in tables do
    check s!"V2: table {n}: one row per slot, in slot order" (rows.map (·.slot) == all)
        s!"{rows.size}"
    let bad := rows.filter fun r =>
      (!r.fg.isEmpty && ThemeVsCode.blend r.fg r.base != r.fgOut) ||
          (!r.bg.isEmpty && ThemeVsCode.blend r.bg r.base != r.bgOut)
    check s!"V2: table {n}: ThemeVsCode.blend = the generated fgOut / bgOut" bad.isEmpty
      s!"{bad.map fun r => (r.slot.key, r.fg, r.bg, r.base, r.fgOut, r.bgOut)}"
    check s!"V2: table {n}: the V2 rows are exactly the V2 slots"
        ((rows.filter (·.new)).size == 116) ""
  check "V2: blend table" (ThemeVsCode.blend "#276782DD" "#121314" == "#245C73" &&
    ThemeVsCode.blend "#FFFFFF22" "#191A1B" == "#383939" &&
    ThemeVsCode.blend "#3994BC55" "#121314" == "#1F3E4C" &&
    ThemeVsCode.blend "#00000000" "#191A1B" == "#191A1B" &&
    ThemeVsCode.blend "#000000FF" "#FFFFFF" == "#000000" &&
    ThemeVsCode.blend "#abcdef" "#000000" == "#ABCDEF" && ThemeVsCode.blend "bad" "#000000" ==
    "bad")
    s!"{ThemeVsCode.blend "#FFFFFF22" "#191A1B"}"
  -- 3. the presets: complete, equal to their tables, the documented VS Code values
  let d := ThemeSpec.dark2026
  for (n, sp, rows) in
      [("Dark 2026", d, ThemeVsCode.dark2026Rows),
        ("Dark Modern", ThemeSpec.darkModern, ThemeVsCode.darkModernRows),
      ("Light 2026", ThemeSpec.light2026, ThemeVsCode.light2026Rows)] do
    -- the current line's border is unset where VS Code does not draw it
    check s!"V2: {n}: complete, named, every slot = its row's style"
        (sp.isComplete && sp.name == n &&
      rows.all fun r => sp.get r.slot == r.style ||
        (r.slot == .currentLineBorder && !ThemeVsCode.drawsLineBorder rows &&
          sp.get r.slot == {})) ""
    check s!"V2: {n}: round trip through the text format" (ThemeSpec.ofLines sp.toLines == sp &&
      ThemeSpec.ofTextReport sp.toText == (sp, #[])) ""
  let fg (sl : ThemeSlot) := (d.get sl).fg
  let bg (sl : ThemeSlot) := (d.get sl).bg
  check
      "V2: Dark 2026 editor #BBBEBF on #121314, gutter #858889, current line #242526, selection \
            #276782DD → #245C73"
    (fg .editor == hexOf "#BBBEBF" && bg .editor == hexOf "#121314" && fg .gutter ==
        hexOf "#858889" &&
     bg .currentLineBg == hexOf "#242526" && bg .selection == hexOf "#245C73" && fg .cursor ==
     hexOf "#BBBEBF") ""
  check
      "V2: Dark 2026 Lean tokens as VS Code shows them (keyword #FF7B72, comment #8B949E, string \
            #A5D6FF, number #B5CEA8, attribute #569CD6, sorry #FFA198 italic)"
    (fg .tokKeyword == hexOf "#FF7B72" && fg .tokHashCommand == hexOf "#FF7B72" && fg .tokInterp ==
        hexOf "#FF7B72" &&
     fg .tokComment == hexOf "#8B949E" && fg .tokDocComment == hexOf "#8B949E" && fg .tokString ==
     hexOf "#A5D6FF" &&
     fg .tokChar == hexOf "#A5D6FF" && fg .tokNumber == hexOf "#B5CEA8" && fg .tokAttribute ==
     hexOf "#569CD6" &&
     fg .tokSorry == hexOf "#FFA198" && (d.get .tokSorry).italic && !(d.get .tokKeyword).bold &&
     d.get .tokText == {} && d.get .tokIdent == {}) ""
  check "V2: Dark 2026 semantic function #D2A8FF, variable / property #C9D1D9"
    (fg .semFunction == hexOf "#D2A8FF" && fg .semVariable == hexOf "#C9D1D9" && fg .semProperty ==
        hexOf "#C9D1D9") ""
  check
      "V2: Dark 2026 chrome (tabs, sidebar, status, borders, accent, activity bar, lists, input, \
            button, badge)"
    (bg .tabBar == hexOf "#191A1B" && fg .tabActive == hexOf "#BFBFBF" && bg .tabActive ==
        hexOf "#121314" &&
     fg .tabUnderline == hexOf "#3994BC" && bg .sidebar == hexOf "#191A1B" && fg .status ==
     hexOf "#8C8C8C" &&
     bg .status == hexOf "#191A1B" && fg .borderLine == hexOf "#2A2B2C" && fg .accent ==
     hexOf "#3994BC" &&
     bg .activityBarActiveBg == hexOf "#313233" && bg .listActiveSel == hexOf "#383939" &&
     bg .listInactiveSel == hexOf "#2C2D2E" &&
     bg .input == hexOf "#191A1B" && fg .inputBorder == hexOf "#333536" && bg .button ==
     hexOf "#297AA0" &&
     bg .badge == hexOf "#307E9F" && bg .popupSel == hexOf "#297AA0" && bg .popup ==
     hexOf "#202122" &&
     bg .statusItemHoverBg == hexOf "#323233" && fg .focusBorder == hexOf "#2F708C") ""
  check
      "V2: Dark 2026 diagnostics (registry #F14C4C / #CCA700 / #59A4F9 underlined), git, terminal \
            ANSI"
    (fg .diagError == hexOf "#F14C4C" && (d.get .diagError).underline && fg .diagWarning ==
        hexOf "#CCA700" &&
     fg .diagInfo == hexOf "#59A4F9" && fg .msgError == hexOf "#F48771" && fg .gitAdded ==
     hexOf "#72C892" &&
     fg .gitModified == hexOf "#0078D4" && fg .gitDeleted == hexOf "#F28772" && bg .terminal ==
     hexOf "#191A1B" &&
     fg .ansiBlack == hexOf "#000000" && fg .ansiRed == hexOf "#CD3131" && fg .ansiBrightWhite ==
     hexOf "#E5E5E5") ""
  check "V2: Dark Modern / Light 2026 spot values"
      ((ThemeSpec.darkModern.get .editor).bg == hexOf "#1F1F1F" &&
    (ThemeSpec.darkModern.get .tokKeyword).fg == hexOf "#569CD6" &&
    (ThemeSpec.darkModern.get .tabUnderline).fg == hexOf "#0078D4" &&
    (ThemeSpec.light2026.get .editor).fg == hexOf "#202020" &&
    (ThemeSpec.light2026.get .tokKeyword).fg == hexOf "#CF222E") ""
  -- 4. docs/THEMES.md carries the generated table
  let doc ← IO.FS.readFile "docs/THEMES.md"
  check "V2: docs/THEMES.md's Dark 2026 table = ThemeVsCode.markdown dark2026Rows"
    (between doc "dark2026 table" == some (ThemeVsCode.markdown ThemeVsCode.dark2026Rows)) ""
  -- 5. contrast of the text roles (≥ 4.5:1 on their background; VS Code's own exceptions listed)
  for (n, rows) in tables.take 3 do
    let exc := ((contrastExceptions.lookup n).getD [])
    let low := textSlots.filterMap fun sl => do
      let r ← ThemeVsCode.rowOf? rows sl
      let f ← rgbOf? (hexOf r.fgOut)
      let b ← rgbOf? (hexOf (if r.bgOut.isEmpty then r.base else r.bgOut))
      if Ideil.Core.Color.contrast f b < 4.5 then some sl else none
    check s!"V2: {n}: text roles ≥ 4.5:1 except VS Code's own {exc.map (·.key)}" (low.toList == exc)
      s!"{low.map (·.key)}"
  -- 6. the older presets keep their colours; their V2 slots: VS Code Dark+ / Light+, the GUI's
  -- former cursor and ANSI
  check "V2: an old 74-slot theme.conf (Dark+) still loads, the V2 slots from Dark+"
    (let v2 := (ThemeVsCode.dark2026Rows.filter (·.new)).map (·.slot.key)
     let old := ThemeSpec.darkPlusGui.toLines.filter fun l =>
     !(v2.any fun k => l.startsWith (k ++ " ="))
     old.size == 2 + 74 && ThemeSpec.ofTextReport ("\n".intercalate old.toList) ==
     (ThemeSpec.darkPlusGui, #[])) ""
  let oldGui := [ThemeSpec.darkPlusGui, .darkPlus, .light, .dark16].all fun sp =>
    (sp.get .cursor).fg == hexOf "#FFC800" && (sp.get .ansiBlack).fg == hexOf "#1E1E1E" &&
        (sp.get .ansiBrightWhite).fg == hexOf "#FFFFFF"
  let lightPal : Array UInt32 :=
      #[0x000000FF, 0xFFFFFFFF, 0xFFC800FF, 0xCECECEFF] ++ Palette.legacy.extract 4 20
  check "V2: Dark+ / Light+ / 16 colours: the GUI's former cursor and ANSI colours"
    (oldGui && Palette.ofTheme (Theme.ofSpec .darkPlusGui) == Palette.legacy &&
        Palette.ofTheme Theme.gui == Palette.legacy &&
     Palette.ofTheme (Theme.ofSpec .light) == lightPal) ""
  check "V2: Dark+'s V2 slots from VS Code Dark+ (tab hover none: VS Code draws none)"
    ((ThemeSpec.darkPlusGui.get .listHover).bg == hexOf "#2A2D2E" &&
        (ThemeSpec.darkPlusGui.get .tabHover) == {} &&
     (ThemeSpec.light.get .listHover).bg == hexOf "#E8E8E8") ""
  -- 7. the terminal's Dark 2026: the token / overlay colours on Dark+'s terminal structure
  let t := ThemeSpec.dark2026Term
  check "V2: terminal Dark 2026 = Dark+ + Dark 2026's editor-text colours"
    (t.isComplete && t.name == "Dark 2026" && ThemeSlot.all.all fun sl =>
      t.get sl == (if ThemeSpec.termOverlaySlots.contains sl then d.get
        sl else ThemeSpec.darkPlus.get sl)) ""
  let tt := Theme.ofSpec t {}
  check "V2: terminal Dark 2026 keeps the terminal's editor colours, reverse bars, std diagnostics"
    (tt.editor == {} && tt.status.reverse && tt.diag .error == Theme.diagDefault .error &&
     tt.diag .warning == Theme.diagDefault .warning && tt.messageFg .error == .bright 1 &&
     (tt.token .keyword).fg == hexOf "#FF7B72") ""
  -- 8. start themes, the pick, the commands
  let s : State := State.ofDoc { buf := Buffer.ofLines #["def a := 1"] } 80 24
  check "V2: start themes: GUI Dark 2026, truecolour terminal Dark 2026, 256 Dark+, 16 dark16"
    (({ s with isGui := true }.initTheme {}).themeSpec == .dark2026 && (s.initTheme {}).themeSpec ==
        .dark2026Term &&
     (s.initTheme Ansi.Caps.c256).themeSpec == .darkPlus && (s.initTheme Ansi.Caps.c16).themeSpec ==
     .dark16) ""
  let g := { s with isGui := true }.initTheme {}
  let (g1, c1) := Command.run .themeDarkPlus g
  let (g2, _) := Command.run .themeDarkModern g1
  let (g3, _) := Command.run .themeLight2026 g2
  let (g4, _) := Command.run .resetThemeDark g3
  check "V2: Dark+ / Dark Modern / Light 2026 / reset commands"
      (g1.themeSpec == .darkPlusGui && c1 == #[.redraw] &&
    g2.themeSpec == .darkModern && g3.themeSpec == .light2026 && g4.themeSpec == .dark2026) ""
  check "V2: the commands are listed, with titles"
      ([Command.themeDarkPlus, .themeDarkModern, .themeLight2026].all
    (Command.all.contains ·) && Command.themeDarkModern.title == "Preferences: Dark Modern Theme" &&
    Command.resetThemeDark.title == "Preferences: Dark 2026 Theme (Reset)") ""
  check "V2: the Color Theme pick: the six presets, the default first and current"
    (match g.openThemePick.overlay with
     | some (.quickPick q) => (q.items.map (·.label)).toList.take 6 ==
         ["Dark 2026", "Dark Modern", "Dark+", "Dark (16 colours)", "Light+", "Light 2026"] &&
         q.items[0]!.detail == "current"
     | _ => false) ""
  check "V2: presets: Dark 2026 first" (ThemeSpec.presets.map (·.name) ==
    #["Dark 2026", "Dark Modern", "Dark+", "Dark (16 colours)", "Light+", "Light 2026",
      "IDEiL Dark", "IDEiL Light"]) ""
  -- 9. the GUI frame in Dark 2026: every cell painted (no terminal-default colour), the clear
  -- colour = editor bg
  let gf := { g with cols := 100, rows := 30 }.ensureVisible
  let scr := render gf.prepareFrame 100 30
  check "V2: the Dark 2026 GUI frame has no default-coloured cell"
    (scr.cells.all fun row => row.all fun c => c.style.bg != .default && c.style.fg != .default) ""
  check "V2: palette of Dark 2026: clear = editor bg, cursor = editorCursor.foreground"
    ((Palette.ofTheme gf.theme).extract 0 4 == #[0xBBBEBFFF, 0x121314FF, 0xBBBEBFFF, 0x2A2B2CFF]) ""
  -- 10. the theme designer's metadata
  designerChecks check doc

end Dark2026Theme
