/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import IdeilGui.Render
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Regression checks: theme designer layout, picker and hex field

Regression checks for the theme designer's preview layout, the colour picker's fit and grid, the
hex field and the renaming of an edited theme, run from `LeanTests/Gui.lean`'s `main` on pure
state and the stub backend.
-/

namespace ThemeDesignerRegressions

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check frame)

private def docAt (path text : String) : EditorDoc :=
  { buf := Buffer.ofString text, doc := { path := path } }

/-- The GUI's default window (140 × 40 by default): command bar, chrome, sidebar and infoview on. -/
def guiState (cols : Nat := 140) (rows : Nat := 40) : State :=
  let s :=
    { (State.ofDoc (docAt "/p/goalhover.lean" "theorem t : True := trivial\n") cols rows) with
      isGui := true }
  let s := (s.withBar none).withChrome none
  let s := { s with prefs := { s.prefs with sidebar := true, infoview := true } }
  (s.initTheme {}).setTheme .darkPlusGui  -- these checks pin Dark+ (the default before Dark 2026)

private def rows (scr : Screen) : List String := (List.range scr.rows).map scr.rowText
private def has (scr : Screen) (t : String) : Bool := (rows scr).any fun r =>
  (r.splitOn t).length > 1
private def keys (s : State) (ks : List Key) : State := ks.foldl (fun s k => (updateKey s k).1) s
private def typeStr (s : State) (t : String) : State := keys s (t.toList.map Key.char)
/-- The designer opened, its preview filled (the reducer's step). -/
private def openTE (s : State) : State :=
  LeanTests.Support.withRecipe (update (Command.run .openThemeEditor s).1 (.focus true)).1
/-- Select slot `i` of `ThemeSlot.all` on the theme tab (its first channel), the card open. -/
def selectSlot (s : State) (i : Nat) : State :=
  let k := ThemeSlot.all[i]!
  let s := s.select (.slot k (ThemeEditor.firstChannel k))
  s.setThemeEd { s.cur.themeEd with cardOpen := true }
private def withPanel (s : State) : State := { s with build := { s.build with visible := true } }

/-- The picker's box lies inside the theme tab's area and is a whole or a compact box. -/
def pickerFits (s : State) : Bool :=
  let l := layout s
  let a := ThemeEditor.area l
  match ThemeEditor.pickerRect s l with
  | some r => r.y ≥ a.y && r.y + r.h ≤ a.y + a.h && r.x + r.w ≤ a.x + a.w &&
      (r.h == ColorPicker.boxH || r.h == ColorPicker.compactH || r.h == a.h)
  | none => false

private def pickerDesc (s : State) : String :=
  s!"{repr (ThemeEditor.pickerRect s (layout s))} area {repr (ThemeEditor.area (layout s))}"

/-- The theme editor checks: layout with the infoview and the panel, the colour picker, hex input
and the edited theme's name. -/
def themeTests (check : Check) : IO Unit := do
  -- the default window with the infoview open: the sample and whole slot names
  let g := guiState
  check "the infoview is shown on the file tab" (!(layout g).infoview.isEmpty) ""
  let t := openTE g
  let ft := frame t
  check "no infoview on the theme tab (preference kept)"
    ((layout t).infoview.isEmpty && t.prefs.infoview) ""
  check "the preview's workbench scene is drawn beside the list"
    (t.themeRegions.wide && has ft "theorem add_zero'" && has ft "def greet") s!"{rows ft}"
  let card := frame (selectSlot t ThemeSlot.currentLineBorder.index)
  check "slot names are whole on the card"
    (has card "editor.currentLineBorder · foreground" || has card "editor.currentLineBorder")
    s!"{rows card}"
  check "the preview's infoview and status bar" (has ft "⊢" && has ft "engine:") ""
  let back := (t.switchTab 0).1
  check "the infoview comes back on the file tab" (!(layout back).infoview.isEmpty) ""
  -- with the panel open: the preview still shows
  let tp := openTE (withPanel g)
  let fp := frame tp
  check "panel open: the preview shows" (has fp "theorem add_zero'") s!"{rows fp}"
  -- a narrow area: the list alone; v shows the preview
  let n := openTE (guiState 100 50)
  let fn := frame n
  let nv := (update (keys n [.char 'v']) (.focus true)).1
  check "100 × 50 (area 72 columns): the list alone, v shows the preview"
    (!n.themeRegions.wide && !has fn "theorem add_zero'" && has (frame nv) "theorem add_zero'")
    s!"{rows fn}"
  -- the picker fits at 140 × 40 with the panel open (a high row and a low row)
  let p1 := keys (selectSlot tp ThemeSlot.trailingWsBg.index) [.enter]
  let f1 := frame p1
  check "140×40 + panel: picker on editor.trailingWsBg fits" (pickerFits p1)
    (pickerDesc p1)
  check "its fields row is drawn" (has f1 "#FFD7D7" || has f1 "R ") s!"{rows f1}"
  let p2 := keys (selectSlot tp 40) [.enter]
  check "140×40 + panel: picker on a low row fits" (pickerFits p2) (pickerDesc p2)
  -- the frame (deco box) is the content's rectangle
  let fr := ThemeEditor.decos p2 (layout p2)
  check "the frame is the drawn box" (match ThemeEditor.pickerRect p2 (layout p2), fr with
    | some r, #[.box x y w h ..] => x == r.x && y == r.y && w == r.w && h == r.h
    | _, _ => false) s!"{repr fr}"
  -- 100 × 24: the compact box
  let small := keys (selectSlot (withPanel (openTE (guiState 100 24))) 3) [.enter]
  check "100×24 + panel: picker fits (compact)" (pickerFits small) (pickerDesc small)
  let sm2 := keys (selectSlot (openTE (guiState 100 24)) ThemeSlot.tokKeyword.index) [.enter]
  check "theme designer: at 100x24 the colour picker fits" (pickerFits sm2) (pickerDesc sm2)
  let fs := frame sm2
  check "100×24: the hex field shows" (has fs "#569CD6") s!"{rows fs}"
  -- Enter on a background-only slot picks the background
  check "Enter on editor.trailingWsBg → background"
    ((p1.cur.themeEd.picker.map (·.field)) == some .bg) ""
  let pk := keys (selectSlot t ThemeSlot.tokKeyword.index) [.enter]
  check "Enter on token.keyword → foreground" ((pk.cur.themeEd.picker.map (·.field)) ==
    some .fg) ""
  check "theme designer: background-only slots are marked"
      (ThemeSlot.trailingWsBg.bgOnly && ThemeSlot.sidebar.bgOnly &&
    ThemeSlot.tabActiveBg.bgOnly &&
    !ThemeSlot.tokKeyword.bgOnly && !ThemeSlot.borderLine.bgOnly) ""
  -- pure red from the grid (hue 0, right column, 50 % row)
  let pr := (Picker.ofColor .tokKeyword .fg {} (0, 0, 255)).setHue 0
  let hit := pr.press 0 (1 + 2 * 15) (ColorPicker.gridRow + 3)
  check "grid right column, 50 % row = #FF0000"
    ((hit.bind (·.picker?)).map (·.rgb) == some (255, 0, 0))
      s!"{repr ((hit.bind (·.picker?)).map (·.rgb))}"
  check "rows include white, 50 % and black"
    (ColorPicker.gridL 0 == 100 && ColorPicker.gridL 3 == 50 && ColorPicker.gridL 7 == 0) ""
  let pure_ (h : Float) := ((pr.setHue h).setSL (ColorPicker.gridS 15) (ColorPicker.gridL 3)).rgb
  check "green and blue reachable" (pure_ 120 == (0, 255, 0) && pure_ 240 == (0, 0, 255))
    ""
  -- the hex field refuses visibly
  let kw0 := (pk.themeSpec.get .tokKeyword).fg
  let h1 := typeStr pk "G"
  let hp (s : State) := s.cur.themeEd.picker.getD default
  check "G is refused with a message" ((hp h1).hexErr.startsWith "invalid hex" &&
    (h1.themeSpec.get .tokKeyword).fg == kw0) (hp h1).hexErr
  check "the error shows in the box" (has (frame h1) "invalid hex") ""
  let h2 := typeStr h1 "123456"
  check "theme designer: six hex digits apply the colour"
      ((h2.themeSpec.get .tokKeyword).fg == .rgb 0x12 0x34 0x56 &&
    (hp h2).hexErr.isEmpty) ""
  let h3 := typeStr h2 "7"
  check "a seventh digit is refused" ((hp h3).hexErr.startsWith "invalid hex" &&
    (hp h3).hexInput.isEmpty &&
    (h3.themeSpec.get .tokKeyword).fg == .rgb 0x12 0x34 0x56) (hp h3).hexErr
  let h4 := typeStr h3 "ABCDEF"
  check "then a new value applies" ((h4.themeSpec.get .tokKeyword).fg == .rgb 0xAB 0xCD
    0xEF) ""
  let h5 := (updateKey h4 (.paste "#FF8800")).1
  check "a pasted #RRGGBB applies" ((h5.themeSpec.get .tokKeyword).fg == .rgb 0xFF 0x88 0)
    ""
  let h6 := typeStr h5 "#12"
  check "a leading # is accepted" ((hp h6).hexInput == "12" && (hp h6).hexErr.isEmpty)
    (hp h6).hexInput
  -- an edited theme is renamed, and the pick marks it current
  check "theme designer: an edited theme is renamed"
      (h2.themeSpec.name == "Dark+ (edited)") h2.themeSpec.name
  let h7 := typeStr h2 "654321"
  check "theme designer: a second edit keeps the edited name"
      (h7.themeSpec.name == "Dark+ (edited)") h7.themeSpec.name
  let pick := h2.openThemePick
  let pickOk := match pick.overlay with
    | some (.quickPick q) => (q.items[0]?.map (·.label)) == some "Dark+ (edited)" &&
        (q.items[0]?.map (·.detail)) == some "current" && q.sel == 0
    | _ => false
  check "Color Theme pick lists the edited theme as current" pickOk ""
  let lt := (g.applyTheme .light).1.openThemePick
  let ltOk := match lt.overlay with
    | some (.quickPick q) => (q.items[q.sel]?.map (·.label)) == some "Light+"
    | _ => false
  check "the pick's cursor starts on the theme in use (Light+)" ltOk ""
  -- the theme tab's breadcrumb
  check "theme designer: the breadcrumb is Color Theme" ((Chrome.breadcrumbParts t).map (·.1) ==
    #["Color Theme"])
    s!"{(Chrome.breadcrumbParts t).map (·.1)}"

/-- The theme file checks: bad lines, 16-colour borders and the save messages. -/
def themeFileTests (check : Check) : IO Unit := do
  -- bad lines are ignored as a whole and reported once
  let base := ThemeSpec.light.complete.toText
  let txt := base ++
    "token.keyword = #GGGGGG bold\ntoken.string = #12345\ntoken.number = idx:999\nthis is not a \
    line\nradius = -3\n"
  let (sp, bad) := ThemeSpec.ofTextReport txt
  let n0 := (base.splitOn "\n").length - 1
  check "five bad lines, numbered" (bad == #[n0 + 1, n0 + 2, n0 + 3, n0 + 4, n0 + 5])
    s!"{bad} {n0}"
  check "bad slots keep their style"
    (sp.get .tokKeyword == ThemeSpec.light.get .tokKeyword &&
    sp.get .tokString == ThemeSpec.light.get .tokString && sp.get .tokNumber == ThemeSpec.light.get
      .tokNumber &&
    sp.radiusPx == ThemeSpec.light.radiusPx) ""
  check "theme: idx colours above 255 are rejected"
      (ThemeSpec.parseColor? "idx:999" == none && ThemeSpec.parseColor?
    "idx:255" == some (.idx 255) &&
    ThemeSpec.parseColor? "std:9" == none) ""
  check "theme: the ignored lines message names the first line"
      (ThemeSpec.badLinesMessage "theme.conf" bad ==
    some s!"theme.conf: 5 lines ignored (first: line {n0 + 1})")
      s!"{ThemeSpec.badLinesMessage "theme.conf" bad}"
  check "a good file says nothing" ((ThemeSpec.ofTextReport base).2.isEmpty) ""
  -- Light+ on 16 colours: the borders differ from the pane background
  let l16 := Theme.ofSpec .light Ideil.Term.Ansi.Caps.c16
  check "Light+ 16: borders visible" (l16.border.fg != l16.editor.bg && l16.borderLine !=
    l16.editor.bg &&
    l16.borderLine != l16.sidebarBg && l16.panelEdge != l16.editor.bg)
      s!"{repr l16.border} {repr l16.editor}"
  let d16 := Theme.ofSpec .dark16 Ideil.Term.Ansi.Caps.c16
  check "Dark 16 borders unchanged" (d16.border == (Theme.ofSpec .dark16 {}).border) ""
  -- the messages name the path written
  let s := guiState
  let (s1, _) := s.configSavedMsg false "/tmp/qa10/config"
  check "config failure names IDEIL_CONFIG's path"
    (s1.message == "Could not write the UI config (/tmp/qa10/config)") s1.message
  let (s2, _) := s.themeSavedMsg true "/tmp/qa10/nope/missing.conf"
  check "theme save names IDEIL_THEME's path"
    (s2.message == "Theme saved to /tmp/qa10/nope/missing.conf") s2.message
  let (s3, _) := update s (.app (.themeSaved true "/x/t.conf"))
  check "theme: the saved answer shows the save message"
      (s3.message == "Theme saved to /x/t.conf") s3.message

/-- The checks of the clamped UI config and the sidebar resize. -/
def layoutTests (check : Check) : IO Unit := do
  -- values clamped on load, re-saved clamped
  let raw := UIConfig.ofText
    "version = 1\nsidebarWidth = -5\ninfoWidth = 99999\npanelRows = abc\nsidebar = maybe\ninfoview \
    = on\ngarbage line\n"
  check "ui config: values are clamped to their limits"
      (raw.clamp.infoWidth == 300 && raw.clamp.sidebarWidth == 28 &&
    raw.clamp.panelRows == none) s!"{repr raw.clamp}"
  check "ui config: text values are clamped to their ranges"
    ((UIConfig.ofText "sidebarWidth = 2\ninfoWidth = 1\npanelRows = 500\n").clamp ==
    { sidebarWidth := 10, infoWidth := 20, panelRows := some 100 }) ""
  let s := ({ (guiState).withConfig (some (some raw)) with nowMs := 0 } : State)
  check "prefs from the clamped values" (s.prefs.infoWidth == 300 && s.prefs.infoview) ""
  let (s1, c1) := s.configKick
  let (s2, c2) := { s1 with nowMs := 2500 }.configKick
  let saved := c2.filterMap fun | .io (.saveConfig c) => some c | _ => none
  check "the clamped config is written back" (c1.isEmpty && (saved.map (·.infoWidth)) ==
    #[300]) s!"{repr c2}"
  let _ := s2
  -- dragging the infoview border to the left edge keeps the tree
  let g := guiState
  let l := layout g
  let gd := { g with drag := some .infoBorder }
  let (d1, _) := update gd
    (.mouse { kind := .drag, button := .left, col := 0, row := l.infoview.y + 3 })
  check "the drag stops where the sidebar fits"
    (!(layout d1).sidebar.isEmpty && !(layout d1).infoview.isEmpty)
    s!"{d1.prefs.infoWidth} {repr (layout d1).sidebar}"
  let k := (List.range 40).foldl (fun s _ => (Command.run .infoviewWider s).1) g
  check "Ctrl-Alt-Left keeps the tree" (!(layout k).sidebar.isEmpty)
    s!"{k.prefs.infoWidth}"
  -- a bar glyph on a pane collapsed for size
  let w := { guiState 40 12 with prefs := { (guiState 40 12).prefs with sidebar := true } }
  let wl := layout w
  let (_, _, cs, _, ci) := wl.barCols
  let (w1, _) := update w (.mouse { kind := .press, button := .left, col := cs, row := 0 })
  check "sidebar glyph on a collapsed sidebar: message, pref kept"
    (w1.prefs.sidebar && w1.message.startsWith "Sidebar hidden") w1.message
  let (w2, _) := update w (.mouse { kind := .press, button := .left, col := ci, row := 0 })
  check "infoview glyph on a collapsed infoview: message, pref kept"
    (w2.prefs.infoview && w2.message.startsWith "Infoview hidden") w2.message
  let (g1, _) :=
    update g (.mouse { kind := .press, button := .left, col := (layout g).barCols.2.2.1, row := 0 })
  check "a visible sidebar still toggles" (!g1.prefs.sidebar) ""
  -- an auto-shown infoview is not saved as on
  let a0 := { guiState with prefs := { (guiState).prefs with infoview := false }, configOn := true }
  let a1 := a0.applyEngineUpdate
    { path := some a0.doc.path, goals := some (ThemeEditor.sampleGoals, ⟨0, 0⟩) }
  check "goals auto-show the infoview" (a1.prefs.infoview && a1.infoAuto) ""
  check "…which is not saved as on" (a1.uiConfig.infoview == a0.configSaved.infoview)
    s!"{repr a1.uiConfig.infoview}"
  let (a2, _) := Command.run .toggleInfoview a1
  let (a3, _) := Command.run .toggleInfoview a2
  check "a user toggle is saved" (a3.uiConfig.infoview == some true && !a3.infoAuto)
    s!"{repr a3.uiConfig.infoview}"

/-- The remaining checks (hover wrapping, dialog titles). -/
def miscTests (check : Check) : IO Unit := do
  -- the hover wraps at the pane width
  let h : UIHover :=
    { signature := "Nat : Type",
      doc := String.join (List.replicate 12
        "The natural numbers, used by both the kernel and with an efficient representation. ") }
  let hs := Hover.ofAnswer h ⟨0, 0⟩ false 40
  check "rows fit a 40-column pane" (hs.lines.all fun l => Ideil.Term.listWidth l.toList ≤
    38 && Hover.boxWidth hs.lines ≤ 40)
    s!"{hs.lines}"
  let wide := Hover.boxWidth (Hover.ofAnswer h ⟨0, 0⟩ false 200).lines
  check "wide panes keep the 60-column box" (wide > 50 && wide ≤ Hover.maxCols) s!"{wide}"
  -- file switches are in the back history
  let a := docAt "/p/ok.lean" "a\n"
  let b := docAt "/p/unsolved.lean" "b\n"
  let c := docAt "/p/theme_sample.lean" "c\n"
  let s := { State.ofDoc a 120 40 with docs := #[a, b, c] }
  let (s1, _) := s.switchTab 1
  let (s2, _) := s1.switchTab 2
  let (s3, _) := Command.run .back s2
  check "◀ after two file switches returns to the previous file" (s3.active == 1)
    s!"{s3.active} {s3.message}"
  let (s4, _) := Command.run .back s3
  check "and again to the first" (s4.active == 0) s!"{s4.active}"
  let (s5, _) := Command.run .forward s4
  check "tabs: the forward mark goes to the next tab" (s5.active == 1) s!"{s5.active}"
  let o := { State.ofDoc a 120 40 with docs := #[a] }
  let o2 := o.recordNav.openDoc b
  let (o3, _) := Command.run .back o2
  check "back from a newly opened file" (o3.active == 0) s!"{o3.active}"
  -- the Replace in Files box is titled so
  let r := { State.ofDoc a 120 40 with isGui := true }
  let (r1, _) := Command.run .replaceInFiles r
  let title := match r1.overlay with | some (.quickPick q) => q.title | _ => ""
  check "note: Replace in Files box title" (title.startsWith "Replace in Files") title

/-- The regression checks of the module. -/
def run (check : Check) : IO Unit := do
  themeTests check
  themeFileTests check
  layoutTests check
  miscTests check

end ThemeDesignerRegressions
