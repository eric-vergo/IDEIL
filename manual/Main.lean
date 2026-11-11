/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Verso.Code.Highlighted.WebAssets
import Manual
import Manual.Style

/-!
# `ideil-manual`: build the IDEiL manual

`lake exe ideil-manual --output _out` (run in `manual/`, as `scripts/docs-build.sh` does) writes
the site to `_out/html-multi`. The options are Verso's (`manualMain`); this file adds the
configuration:

* the logo, read from the repository's `mac/logo.png` (`IDEIL_MANUAL_LOGO` overrides the path)
  and written as `-verso-data/ideil-logo.png`: the header shows it and the landing page's banner
  uses it;
* the stylesheet of `Manual.Style`;
* the screenshots, `static/shots/` (written by `scripts/docs-shots.sh`), as `shots/`;
* `marked`, the Markdown renderer that docstring hovers use, as a local file: Verso's page
  template loads it from a CDN, which fails offline (IDEiL shows the manual without network), and
  the local copy defines the same global. The copy is the one Verso vendors
  (`Verso.Code.Highlighted.WebAssets.marked`, MIT).
-/

open Verso.Genre.Manual

/-- The logo's path: `IDEIL_MANUAL_LOGO`, else `mac/logo.png` above `manual/`. -/
def logoPath : IO System.FilePath := do
  if let some p ← IO.getEnv "IDEIL_MANUAL_LOGO" then return p
  for c in ["../mac/logo.png", "mac/logo.png"] do
    if ← System.FilePath.pathExists c then return c
  throw <| IO.userError
    "ideil-manual: mac/logo.png not found (run in manual/ or set IDEIL_MANUAL_LOGO)"

/-- The manual's configuration, with the logo's bytes. -/
def config (logo : ByteArray) : RenderConfig :=
  let base : RenderConfig := {}
  { base with
    logo := some "-verso-data/ideil-logo.png"
    extraCss := base.extraCss.insert ⟨IdeilManual.css⟩
    extraJsFiles := base.extraJsFiles.insert
      { filename := "marked.min.js", contents := ⟨Verso.Code.Highlighted.WebAssets.marked⟩,
        sourceMap? := none }
    extraDataFiles := base.extraDataFiles.insert { filename := "ideil-logo.png", contents := logo }
    extraFiles := base.extraFiles ++ [((("static" : System.FilePath) / "shots"), "shots")]
    sectionTocDepth := some 2
    rootTocDepth := some 1 }

def main (args : List String) : IO UInt32 := do
  let logo ← IO.FS.readBinFile (← logoPath)
  manualMain (%doc Manual) (options := args) (config := config logo)
