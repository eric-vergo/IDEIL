/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.V3Chrome
import Ideil.UI.PxThemeSample
import Ideil.UI.Launch
import LeanTests.Support

/-!
# Small rows: theme sample marks and the GUI font

Run from `LeanTests/Gui.lean`'s `main`:

1. the theme editor's live sample draws its gutter marks as the editor does with pixel chrome
   (codicons, the marker cell blank), not as letters glued to the text (`Wtheorem`);
2. an `IDEIL_GUI_FONT` that names no file keeps Menlo and says so (`Launch.guiFont`).
-/

namespace R6F2Misc

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check frame)

private def sampleChecks (check : Check) : IO Unit := do
  let s := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let te := (Command.run .openThemeEditor s).1
  let some g := ThemeEditor.sampleGeo
      (ThemeEditor.area (layout te)) | check "QA9-203 the sample is shown" false ""; return
  let scr := frame te
  let markCol := g.rx + g.gw - 1
  -- the canned diagnostics: a warning on line 12 (`theorem comm`), an error on line 15 (`oops`)
  let wRow := g.ry + 11
  let eRow := g.ry + 14
  let cellAt (r c : Nat) := (scr.get r c).ch
  check
      "QA9-203 the sample's marker cells are blank with pixel chrome (no `W` / `E` before the text)"
    (cellAt wRow markCol == ' ' && cellAt eRow markCol == ' ' && cellAt wRow (markCol + 1) == 't')
    s!"{cellAt wRow markCol}{cellAt wRow (markCol + 1)} {cellAt eRow markCol}"
  let ops := PxThemeSample.ops te
  let icon (cp : Nat) := ops.any fun | .icon c _ _ 9 _ _ => c == cp | _ => false
  check "QA9-203 the sample's marks are the editor's codicons (warning, error)"
    (icon Codicon.warning && icon Codicon.error) s!"{ops.size}"
  -- the mark sits in the spacer cell before the text, clear of it (PxGutter's 3 points in)
  let some p := (layout te).px | check "QA9-203 pixel layout" false ""; return
  let (tx, _) := p.cellPt p.tiles (markCol + 1) wRow
  let left := ops.filterMap fun | .icon c x _ 9 _ _ =>
                                  if c == Codicon.warning then some x else none | _ => none
  check "QA9-203 the warning mark ends before the text starts" (left.any (· + 9 ≤ tx))
      s!"{left} {tx}"
  -- without the icon font the letters stay (the cell fallback)
  let noIcons := { te with uiMetrics := { te.uiMetrics with icons := false } }
  check "QA9-203 without icons the letters stay" (((frame noIcons).get wRow markCol).ch == 'W') ""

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

end R6F2Misc
