/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene
import IdeilGui.Palette
import LeanTests.Support

/-!
# Paint provenance

Run from `LeanTests/Gui.lean`'s `main`. Checks of what paints each element of the theme designer's
sample scenes:

1. guards: the GUI palette's words of every colour class (frozen), and the frames of every preset,
   scene and front end (`tests/th/frame-digests.txt`, `IDEIL_TH_DIGEST_UPDATE=1` rewrites it);
2. the information diagnostic's recolour keeps a token colour equal to the editor text.
-/

namespace ThProv

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.Scene
open LeanTests.Support (Check)

/-! ## Front ends and frames -/

/-- The GUI's default window at the reference size's cell metrics. -/
def geom : PxGeom := defaultGeom 1440 900

/-- The UI metrics the GUI scenes are built with (codicons on, as in the app). -/
def metrics : UiMetrics := { icons := true }

/-- The presets every check runs, with the names the digest file uses. -/
def matrix : Array (String × ThemeSpec) :=
  #[("dark2026", .dark2026), ("darkModern", .darkModern), ("darkPlusGui", .darkPlusGui),
    ("dark16", .dark16), ("light", .light), ("light2026", .light2026), ("ideilDark", .ideilDark),
    ("ideilLight", .ideilLight), ("darkPlus", .darkPlus), ("dark2026Term", .dark2026Term)]

/-- A front end's name in test labels and the digest file. -/
def feName : ThemeSlot.FrontEnd → String
  | .gui => "gui" | .guiCells => "guiCells" | .terminal => "terminal"

/-- Scene `sc` built for front end `fe` at its reference size: the GUI with pixel chrome at the
preview's points; the GUI drawn in cells (a GUI state without pixel geometry, as
`IDEIL_PX_CHROME=off` runs it) and the terminal at 96 × 28 cells. -/
def built (sc : Scene) : ThemeSlot.FrontEnd → State
  | .gui => sc.build metrics (refSize (some geom))
  | .guiCells => Build.settle { sc.build {} (refSize none) with isGui := true }
  | .terminal => sc.build {} (refSize none)

/-- A state's frame as its front end draws it: composed with pixel chrome, the cells otherwise. -/
def frameOf (s : State) : Screen :=
  let scr := render s s.cols s.rows
  if s.pxGeom.isSome then PxFrame.screen s scr else scr

/-- Every scene built once per front end. -/
def builtAll : Array (ThemeSlot.FrontEnd × Scene × State) :=
  ThemeSlot.FrontEnd.all.flatMap fun fe => Scene.all.map fun sc => (fe, sc, built sc fe)

/-! ## Guards -/

/-- The GUI palette's word of every colour class with the built-in ANSI colours and the default
`0x11223344`, frozen from the backend's resolution before it moved into the UI core. -/
def wordTable : Array (Color × UInt32) :=
  #[(.default, 287454020), (.std 0, 505290495), (.std 3, 3856994559), (.std 7, 3857049087),
    (.std 9, 3442553343), (.bright 0, 1987475199), (.bright 5, 3597719295),
    (.bright 7, 4294967295), (.bright 12, 999222015), (.idx 0, 505290495), (.idx 7, 3857049087),
    (.idx 15, 4294967295), (.idx 16, 255), (.idx 100, 2273771775), (.idx 231, 4294967295),
    (.idx 232, 134744319), (.idx 255, 4008636159), (.idx 256, 255), (.idx 300, 14145535),
    (.rgb 0 0 0, 255), (.rgb 255 255 255, 4294967295), (.rgb 0x12 0x34 0x56, 305420031),
    (.rgb 200 3 99, 3355665407)]

/-- The digest file of the frames before the information recolour compared provenance. -/
def digestPath : System.FilePath := "tests/th/frame-digests.txt"

/-- One line per preset, scene and front end: names and the frame's digest. -/
def digestLines : Array String := Id.run do
  let mut out : Array String := #[]
  for (fe, sc, st) in builtAll do
    for (name, sp) in matrix do
      out := out.push s!"{name} {sc.id.key} {feName fe} {frameDigest (frameOf (themed st sp {}))}"
  return out

/-- A theme whose keyword colours are the editor text's: Dark 2026 with `token.keyword` and
`token.hashCommand` (`#eval`) set to `editor.text`'s foreground. -/
def keywordAsText : ThemeSpec :=
  let sp := ThemeSpec.dark2026
  let fg := (sp.get .editor).fg
  (sp.set .tokKeyword { sp.get .tokKeyword with fg }).set .tokHashCommand
    { sp.get .tokHashCommand with fg }

/-- The foregrounds of the first three cells showing `#eval` (the workbench's last line, under
an information diagnostic). -/
def evalFgs (scr : Screen) : Array Color := Id.run do
  for r in [0:scr.rows] do
    let row := scr.cells[r]!
    for c in [0:row.size] do
      if c + 5 ≤ row.size && (List.range 5).all fun i => row[c + i]!.ch == "#eval".toList[i]! then
        return (List.range 5).toArray.map fun i => row[c + i]!.style.fg
  return #[]

/-- The guards and the information recolour. -/
def runGuards (ck : Check) : IO Unit := do
  -- the palette words
  let ansi := IdeilGui.Palette.legacy.extract 4 20
  let bad := wordTable.filter fun (c, w) => IdeilGui.Palette.word ansi c 0x11223344 != w
  ck "TH14: the GUI palette's word of every colour class is unchanged" bad.isEmpty
    s!"{bad.map fun (c, _) => reprStr c}"
  let short := ansi.extract 0 4
  ck "TH14: a palette entry the palette lacks takes the default word"
    ([Color.std 5, .bright 2, .idx 9].all fun c =>
      IdeilGui.Palette.word short c 0x11223344 == 0x11223344) ""
  -- the frame digests
  let lines := digestLines
  if (← IO.getEnv "IDEIL_TH_DIGEST_UPDATE").isSome then
    IO.FS.createDirAll "tests/th"
    IO.FS.writeFile digestPath ("\n".intercalate lines.toList ++ "\n")
    IO.println s!"TH14: wrote {digestPath} ({lines.size} frames)"
  else
    let want := ((← IO.FS.readFile digestPath).splitOn "\n").filter (!·.isEmpty) |>.toArray
    let diff := lines.filter (!want.contains ·)
    ck s!"TH14: every preset's frame of every scene and front end is unchanged ({lines.size})"
      (diff.isEmpty && want.size == lines.size) s!"{diff.size} differ, first {diff[0]?}"
  -- the information recolour: a keyword coloured as the editor text keeps its colour
  let kw := (keywordAsText.get .tokHashCommand).fg
  let info := (keywordAsText.get .diagInfo).fg
  for fe in #[ThemeSlot.FrontEnd.gui, .terminal] do
    let st := themed (built (Scene.get .workbench) fe) keywordAsText {}
    let fgs := evalFgs (render st st.cols st.rows)
    ck s!"TH14: a keyword coloured as the editor text keeps its colour under an information \
        diagnostic ({feName fe})"
      (fgs.size == 5 && fgs.all (· == kw) && kw != info) s!"{fgs.map reprStr}"

/-- Run the checks. -/
def run (ck : Check) : IO Unit := do
  runGuards ck

end ThProv
