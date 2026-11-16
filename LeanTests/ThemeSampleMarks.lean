/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import Ideil.UI.PxThemeSample
import Ideil.UI.Launch
import Ideil.UI.Draw.Frame
import LeanTests.Support.Events
import LeanTests.Support.Check

/-!
# Small rows: theme sample marks and the GUI font

Run from `LeanTests/Gui.lean`'s `main`:

1. the theme editor's live sample draws its gutter marks as the editor does with pixel chrome
   (codicons, the marker cell blank), not as letters glued to the text (`Wtheorem`);
2. an `IDEIL_GUI_FONT` that names no file keeps Menlo and says so (`Launch.guiFont`).
-/

namespace ThemeSampleMarks

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check frame)

private def sampleChecks (check : Check) : IO Unit := do
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let te := (update (Command.run .openThemeEditor s).1 (.focus true)).1
  -- the window's frame, the composed scene embedded in it
  let scr := Draw.frame te.prepareFrame
  let rg := te.themeRegions
  match te.cur.themeEd.preview with
  | none => check "QA9-203 the preview is filled" false ""
  | some c =>
    -- the preview is the scene's own cells, resolved with the scene's palette
    let same := (List.range (min c.shown.rows rg.preview.h)).all fun y =>
      (List.range (min c.shown.cols rg.preview.w)).all fun x =>
        let a := scr.get (rg.preview.y + y) (rg.preview.x + x)
        let b := c.shown.get y x
        a.ch == b.ch && a.style.fg == b.style.fg && a.style.bg == b.style.bg
    check "QA9-203 the preview's cells are the scene's frame, colours kept"
      (c.shown.cols > 0 && same) s!"{c.shown.cols}×{c.shown.rows}"

private def fontChecks (check : Check) : IO Unit := do
  check
      "QA9-207 IDEIL_GUI_FONT: a file is used, unset is Menlo, a missing file is Menlo with a \
            message"
    (Launch.guiFont "/f/x.ttf" true == ("/f/x.ttf", "") && Launch.guiFont "" false == ("", "") &&
     Launch.guiFont "/no/such.ttf" false ==
     ("", "IDEIL_GUI_FONT: no font file at /no/such.ttf; using Menlo")) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  sampleChecks check
  fontChecks check

end ThemeSampleMarks
