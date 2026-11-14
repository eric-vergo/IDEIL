/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Render
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import IdeilGui.Mouse
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.GuiFeatures
import LeanTests.FAFixes
import LeanTests.U3Menus
import LeanTests.F1Fixes
import LeanTests.F2Fixes
import LeanTests.F3Fixes
import LeanTests.F4Fixes
import LeanTests.F5Fixes
import LeanTests.FVFixes
import LeanTests.U9Bounds
import LeanTests.P1PickMouse
import LeanTests.W1Welcome
import LeanTests.C3Image
import LeanTests.C1Lang
import LeanTests.W3Mru
import LeanTests.C2Markdown
import LeanTests.C4Split
import LeanTests.W2Session
import LeanTests.W5ThemeMouse
import LeanTests.F1Round4
import LeanTests.F2Round4
import LeanTests.B3Web
import LeanTests.B8Web
import LeanTests.V1Pixel
import LeanTests.V3Chrome
import LeanTests.V4Polish
import LeanTests.V5Polish
import LeanTests.V6Pages
import LeanTests.V7Polish
import LeanTests.V2Theme
import LeanTests.B1Blueprint
import LeanTests.B4Docs
import LeanTests.B6Scratch
import LeanTests.Books
import LeanTests.M1Dialogs
import LeanTests.M2Mouse
import LeanTests.M3Menus
import LeanTests.F3Round4
import LeanTests.FRound4
import LeanTests.FVRound4
import LeanTests.B5Sorries
import LeanTests.B7Ready
import LeanTests.B9Fresh
import LeanTests.F12Round5
import LeanTests.F3Round5
import LeanTests.R6M1Math
import LeanTests.R6M2Math
import LeanTests.LargeFileKeys
import LeanTests.FarJump
import LeanTests.ViewConsistency
import LeanTests.R6F1Fixes
import LeanTests.R6F5Fixes
import LeanTests.R6F2Keys
import LeanTests.R6F2Web
import LeanTests.R6D4Source
import LeanTests.R6F2Misc
import LeanTests.R6S5Resident
import LeanTests.O1Outline
import LeanTests.T1Coverage
import LeanTests.T1bHarness
import LeanTests.R6A3Regex
import LeanTests.R6A3Find
import LeanTests.R6A4Resize
import LeanTests.R6A1bLogo
import LeanTests.R6D1Help
import LeanTests.ServeHardening
import LeanTests.ServePolicy
import LeanTests.RepoHardening
import LeanTests.WebGate
import LeanTests.LocalHardening
import LeanTests.HotExit
import LeanTests.UnsavedWork
import LeanTests.WorkspaceTrust
import LeanTests.WebJumpTrust
import LeanTests.WebLinkSource
import LeanTests.JsonNesting
import LeanTests.TrustPrompt
import LeanTests.InvisibleChars
import LeanTests.ProductBuild
import LeanTests.R6B2Helpers
import LeanTests.R6F6Home
import LeanTests.R6F6Fixes
import LeanTests.R6F7Resize
import LeanTests.FrameTrace
import LeanTests.ResizeScroll
import LeanTests.FindReferences
import LeanTests.WorkspaceSymbols
import LeanTests.Wheel
import LeanTests.SplitView
import LeanTests.PointLayout
import LeanTests.SubPoint
import LeanTests.CellLayout
import LeanTests.SessionPoints
import LeanTests.PxEmbed
import LeanTests.PixelScroll
import LeanTests.PaneScroll
import LeanTests.SmoothScroll
import LeanTests.OutlineHelpScratch
import LeanTests.PaneMath
import LeanTests.MathEdges
import LeanTests.FramePace
import LeanTests.ParityHarness
import LeanTests.DocsButton
import LeanTests.AutoBlueprintUi
import LeanTests.CodeSiteUi
import LeanTests.SiteGenerator
import LeanTests.CodeSiteStatements
import LeanTests.Library
import LeanTests.DocsBooks
import LeanTests.FX5Links
import LeanTests.FX8
import LeanTests.TreeWalks
import LeanTests.TrustRecords
import LeanTests.TrustFixes
import LeanTests.QuitFromDialog  -- FX13
import LeanTests.VisibleDefects  -- FX16b
import LeanTests.GuiFlowHarness  -- FX13
import LeanTests.MessageCaret
import LeanTests.EngineStartMessages
import LeanTests.NoSettingsFolder
import LeanTests.LibraryPointer
import LeanTests.GoalTiming
import LeanTests.ThColor
import LeanTests.ThRecipe
import LeanTests.ThFile
import LeanTests.ThScenes
import LeanTests.ThProv
import LeanTests.ThDesigner
import LeanTests.ThTermColors
import LeanTests.ThRecipeJobs
import LeanTests.ThPixel
import LeanTests.ThCheck
import LeanTests.ThCompose
import LeanTests.ThDraw
import LeanTests.ThPair
import LeanTests.ThImport
import LeanTests.ThBudget
import LeanTests.ThHeader
import LeanTests.ThFixes
import LeanTests.SearchScale
import LeanTests.R6RFixes
import LeanTests.AttrMath
import LeanTests.TexBackend
import LeanTests.MathCost
import LeanTests.R6B5aHit
import LeanTests.R6B5bVM
import LeanTests.BuildVerify
import LeanTests.FolderArg
import LeanTests.StringSequences
import LeanTests.SettingsFiles
import LeanTests.LargeFileChrome  -- FX-FE2c
import LeanTests.FindLarge  -- FX-FE2c
import LeanTests.GoalsWhileChecking  -- FX-FE2c
import LeanTests.ScrollbarPoints  -- FX-FE2b
import LeanTests.SmartCase
import LeanTests.SymbolTiming
import LeanTests.LongLine  -- FX-FE1c
import LeanTests.JobStart  -- FX-FE1c
import LeanTests.DialogLayout
import LeanTests.TestEntryPoints
import LeanTests.EngineItemSwitch  -- CL2

/-!
# GUI slice tests

GUI slice tests on the recording backend (no window). Run: `lake exe ideil-gui-test`. The checks
of this file cover the stub backend, the loop and the shell's jobs; `main` then runs the checks of
every other `LeanTests` module that has a `run`.
-/

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

open LeanTests.Support (Result count failIndented disableHomeFiles typeStr notComparableNote)

/-- One check; a failure prints `FAIL: <name>` and the detail on the next line. -/
def check (r : IO.Ref Result) (name : String) (ok : Bool) (detail : String := "") : IO Unit :=
  count r name ok fun _ => failIndented name detail

private def runs (log : Array String) : Array String := log.filter (·.startsWith "run ")

/-- Rows touched by `run` lines. -/
def runRows (log : Array String) : List Nat :=
  ((runs log).toList.filterMap fun l => ((l.splitOn " ").getD 2 "").toNat?).eraseDups

private def stateOf (text : String) (cols rows : Nat) : State :=
  (State.ofDoc { buf := Buffer.ofString text } cols rows).ensureVisible

/-- `IDEIL_TH7_ONLY=1`: the Check page's checks alone, with the exit code; `none` otherwise. -/
def th7Only (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_TH7_ONLY").isNone then return none
  ThCheck.run ck
  ThCheck.runAll ck
  if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThCheck.runTiming ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)

-- FE17 begin
/-- `IDEIL_FE17_ONLY=1`: the scrolling checks alone (the wheel, the point layout, the editor's and
the panes' pixel scrolling, the Library, the frame pace, smooth scrolling), with the exit code;
`none` otherwise. -/
def fe17Only (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FE17_ONLY").isNone then return none
  WheelTests.run ck
  PointLayout.run ck
  PixelScroll.run ck
  PaneScroll.run ck
  LeanTests.Library.run ck
  FramePace.run ck
  FrameTraceTests.run ck
  SmoothScrollTests.run ck
  -- the code those touch: the hit path and frame digests, resizes, menus, sessions, pane sizes
  R6B5aHit.run ck
  ResizeScroll.run ck
  PxEmbed.run ck
  M3Menus.run ck
  W2Session.run ck
  SessionPoints.run ck
  V5Polish.run ck
  V7Polish.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FE17 end

-- FE18 begin
/-- `IDEIL_FE18_ONLY=1`: the checks of the OUTLINE section, the key reference and the scratchpad by
points, with the code they touch (the wheel, the panes' and the side bar's scrolling, smooth
scrolling, the hit path and frame digests, the mouse on those surfaces, the scratchpad's and the
outline's suites, the shell's loop step), alone, with the exit code; `none` otherwise. -/
def fe18Only (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FE18_ONLY").isNone then return none
  OutlineHelpScratch.run ck
  WheelTests.run ck
  PaneScroll.run ck
  SmoothScrollTests.run ck
  FrameTraceTests.run ck
  R6B5aHit.run ck
  R6B5bVM.run ck
  M1Dialogs.run ck
  M2Mouse.run ck
  -- the scratchpad, the outline, the side bar's and the panel's frames, the shell's loop step
  B6Scratch.run ck
  Books.run ck
  O1Outline.run ck
  T1Coverage.run ck
  PxEmbed.run ck
  V5Polish.run ck
  V7Polish.run ck
  F1Round4.run ck
  W2Session.run ck
  U3Menus.run ck
  LeanTests.WebJumpTrust.run ck
  LeanTests.HotExit.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FE18 end

-- FX-FE2 begin
/-- `IDEIL_FXFE2_ONLY=1`: the checks that a view changed under the user is drawn in its normal form
and that a press lands on what is drawn, with the code they touch (the wheel, the panes' and the
editor's pixel scrolling, smooth scrolling, far jumps, the hit path and frame digests, sessions,
the outline), alone, with the exit code; `none` otherwise. -/
def fxFe2Only (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FXFE2_ONLY").isNone then return none
  ViewConsistency.run ck
  LeanTests.SubPoint.run ck
  LeanTests.InvisibleChars.run ck
  WheelTests.run ck
  PixelScroll.run ck
  PaneScroll.run ck
  SmoothScrollTests.run ck
  FarJump.run ck
  OutlineHelpScratch.run ck
  R6B5aHit.run ck
  PxEmbed.run ck
  SessionPoints.run ck
  O1Outline.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-FE2 end

-- FX-FE2c begin
/-- `IDEIL_FXFE2C_ONLY=1`: the checks of goals while a file is checked, the find bar and Replace All
in very large files and the keystrokes in a large file of declarations, with the find and
large-file checks they touch, alone, with the exit code; `none` otherwise. -/
def fxFe2cOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FXFE2C_ONLY").isNone then return none
  LargeFileChrome.run ck
  FindLarge.run ck
  R6A3Find.run ck
  LeanTests.GoalTiming.run ck
  LeanTests.GoalsWhileChecking.runAll ck
  if (← IO.getEnv "IDEIL_FXFE2C_NO_TIMING").isNone then
    LargeFileChrome.timing ck
    FindLarge.timing ck
    LargeFileKeys.timing ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-FE2c end
-- FX-FE2b begin
/-- `IDEIL_FXFE2B_ONLY=1`: the checks that every scroll bar is dragged and pressed in points and
that a press acts on the row drawn, with the code they touch (the panes' and lists' scrolling, the
outline, the key reference, the hover and completion list, the tab strip's thumb, the terminal UI's
mouse, the hit path), alone, with the exit code; `none` otherwise. -/
def fxFe2bOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FXFE2B_ONLY").isNone then return none
  ScrollbarPoints.run ck
  ViewConsistency.run ck
  PaneScroll.run ck
  OutlineHelpScratch.run ck
  LeanTests.PaneMath.run ck
  LeanTests.VisibleDefects.run ck
  V5Polish.run ck
  V6Pages.run ck
  M2Mouse.run ck
  R6B5aHit.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-FE2b end

-- FX-FE1b begin
/-- `IDEIL_FXFE1B_ONLY=1`: the editor-behaviour fixes (smart case, the scroll kept by commands
that leave the caret, the workspace symbol search's timing, the wheel during a drag selection)
with the code they touch (find and project search, the wheel, menus, dialogs, the mouse), alone,
with the exit code; `none` otherwise. -/
def fxFe1bOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FXFE1B_ONLY").isNone then return none
  LeanTests.SmartCase.run ck
  LeanTests.SymbolTiming.run ck
  WorkspaceSymbols.run ck
  LeanTests.GoalTiming.run ck
  ResizeScroll.run ck
  WheelTests.run ck
  R6A3Regex.run ck
  R6A3Find.run ck
  M1Dialogs.run ck
  M2Mouse.run ck
  -- the modules that check the editor's scroll after keys, commands, drags and panes
  M3Menus.run ck
  U3Menus.run ck
  C4Split.run ck
  B4Docs.run ck
  F5Fixes.run ck
  R6F5Fixes.run ck
  F1Round4.run ck
  F3Round4.run ck
  R6F1Fixes.run ck
  FarJump.run ck
  PixelScroll.run ck
  PointLayout.run ck
  PaneScroll.run ck
  SmoothScrollTests.run ck
  ViewConsistency.run ck
  OutlineHelpScratch.run ck
  W2Session.run ck
  ThDraw.runAll ck
  R6M1Math.run ck
  LeanTests.MathCost.run ck
  LeanTests.MathEdges.run ck
  LeanTests.PaneMath.run ck
  LeanTests.MessageCaret.run ck
  LeanTests.VisibleDefects.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-FE1b end

-- FX-FE1c begin
/-- `IDEIL_FXFE1C_ONLY=1`: the very long lines' checks and the zoom's part rows, with the checks of
the code they touch (the display map, the editor's rows and scroll clamp, the wheel, the panes'
lists, the infoview and hovers, find, brackets, the hit map and frame digests, the scratch output,
the engine bridge, the dialogs' and rows' text), alone, with the exit code; `none` otherwise. The
timing units (`LongLine.timing`, `JobStart.timing`, `FarJump.timingWithKeys`) run through
`IDEIL_TEST_UNITS`. -/
def fxFe1cOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_FXFE1C_ONLY").isNone then return none
  LongLine.run ck
  ViewConsistency.run ck
  ResizeScroll.run ck
  R6A4Resize.run ck
  R6F7Resize.run ck
  PixelScroll.run ck
  PaneScroll.run ck
  WheelTests.run ck
  SmoothScrollTests.run ck
  FarJump.run ck
  OutlineHelpScratch.run ck
  R6M1Math.run ck
  R6M2Math.run ck
  LeanTests.MathEdges.run ck
  LeanTests.PaneMath.run ck
  R6A3Find.run ck
  R6A3Regex.run ck
  LeanTests.SmartCase.run ck
  FindReferences.run ck
  WorkspaceSymbols.run ck
  LeanTests.GoalTiming.run ck
  R6B5aHit.run ck
  PxEmbed.run ck
  LeanTests.SubPoint.run ck
  LeanTests.InvisibleChars.run ck
  LeanTests.VisibleDefects.run ck
  LeanTests.MessageCaret.run ck
  M1Dialogs.run ck
  M2Mouse.run ck
  C2Markdown.run ck
  C4Split.run ck
  B6Scratch.run ck
  PointLayout.run ck
  SessionPoints.run ck
  LeanTests.DialogLayout.run ck
  ThDraw.runAll ck
  -- the recorded frame digests (TH14, TH15) and the hit digests (`R6B5aHit` above)
  ThCompose.runAll ck
  ThProv.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-FE1c end

-- TX6 begin
/-- `IDEIL_TX6_ONLY=1`: the checks of formulas in hovers and the infoview, the panes' layout cache
and the pane scrolling they touch, alone, with the exit code; `none` otherwise. -/
def tx6Only (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_TX6_ONLY").isNone then return none
  LeanTests.PaneMath.run ck
  LeanTests.PaneMath.scrollTiming ck
  PaneScroll.run ck
  LeanTests.TexBackend.run ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)

/-- `IDEIL_MATH_EDGES_ONLY=1`: the math preview at its edges (the op store, wide and cut formulas,
glyph advances, rejected formulas, the partly shown row) with the math back end's and the panes'
formula checks, alone, with the exit code; `none` otherwise. -/
def mathEdgesOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_MATH_EDGES_ONLY").isNone then return none
  LeanTests.MathEdges.run ck
  LeanTests.TexBackend.run ck
  LeanTests.PaneMath.run ck
  LeanTests.MathEdges.noDrops ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-TX2 begin
/-- `IDEIL_MATH_COST_ONLY=1`: what looking at a formula may cost (the mask store, masks, rows and
ops bounded in every place a formula is drawn, the per-frame work), with the math edges and the
math back end's checks, alone, with the exit code; `none` otherwise. -/
def mathCostOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_MATH_COST_ONLY").isNone then return none
  LeanTests.MathCost.run ck
  LeanTests.MathEdges.run ck
  LeanTests.TexBackend.run ck
  LeanTests.PaneMath.run ck
  LeanTests.MathEdges.noDrops ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)
-- FX-TX2 end

/-- `IDEIL_THFIX_ONLY=1`: the theme designer's fixes found by its review and QA pass (the Fix the
designer runs, undo of a pin, the filter and the selection, the reach with followers, controls on
themed fills, the keys that wait for the recipe job, Contrast High, the import's count) and the
designer's suites over the code they touch; with the timing unit unless `IDEIL_TH_NO_TIMING=1`.
The exit code, `none` when not asked for. -/
private def thFixOnly (r : IO.Ref Result) (ck : LeanTests.Support.Check) :
    IO (Option UInt32) := do
  if (← IO.getEnv "IDEIL_THFIX_ONLY").isNone then return none
  -- `IDEIL_THFIX_BREAKDOWN=1`: what the slow keys cost, alone
  if (← IO.getEnv "IDEIL_THFIX_BREAKDOWN").isSome then
    ThFixes.breakdown ck
    return some 0
  ThFixes.run ck
  ThRecipe.run ck
  ThRecipeJobs.run ck
  ThRecipeJobs.runScenes ck
  V2Theme.run ck
  ThDesigner.run ck
  ThCheck.run ck
  ThImport.run ck
  ThHeader.run ck
  ThPair.run ck
  if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then
    ThBudget.timing ck
    ThFixes.shellTiming ck
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return some (if res.failed == 0 then 0 else 1)

/-- The theme designer's suites alone (`IDEIL_TH_ONLY=1`, `IDEIL_TH15_ONLY=1`, `IDEIL_TH6_ONLY=1`):
their exit code, `none` when none is asked for. -/
private def thSuites (r : IO.Ref Result) (ck : LeanTests.Support.Check) : IO (Option UInt32) := do
  -- `IDEIL_TH_ONLY=1`: the paint provenance and the designer's suites alone (the th-provenance row
  -- of scripts/accept.sh; the shards run the same lines as units)
  -- (`IDEIL_TH15_ONLY=1`: the composed preview's checks alone)
  let th15 := (← IO.getEnv "IDEIL_TH15_ONLY").isSome
  if (← IO.getEnv "IDEIL_TH_ONLY").isSome || th15 then
    if th15 then
      ThCompose.runAll ck
      if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThCompose.runTiming ck
      let res ← r.get
      IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
      return some (if res.failed == 0 then 0 else 1)
    ThProv.runAll ck
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThProv.runTiming ck
    ThTermColors.runAll ck  -- dark16 measured against the terminal's answered colours
    ThDesigner.runAll ck  -- the designer: pointing, reach, counts, Fix
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThDesigner.runTiming ck
    ThRecipeJobs.runScenes ck  -- f on terminal.black, a on every page
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThRecipeJobs.runTiming ck
    ThPixel.runAll ck  -- the designer's pixel chrome: pointing, hover, outlines, mouse
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThPixel.runTiming ck
    ThCheck.runAll ck  -- the Check page: the list, Fix, Fix all, depth, the presets, the mouse
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThCheck.runTiming ck
    ThCompose.runAll ck  -- the preview composed into the window: embed, guard, caps, palette
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThCompose.runTiming ck
    ThDraw.runAll ck  -- the slots the views started drawing
    ThPair.runAll ck  -- the Pair view and following the macOS appearance, on the scenes
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThPair.runTiming ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return some (if res.failed == 0 then 0 else 1)
  -- `IDEIL_TH12_ONLY=1`: the newly drawn slots' checks alone
  if (← IO.getEnv "IDEIL_TH12_ONLY").isSome then
    ThDraw.runAll ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return some (if res.failed == 0 then 0 else 1)
  -- `IDEIL_TH9_ONLY=1`: the light and dark pair's checks alone
  if (← IO.getEnv "IDEIL_TH9_ONLY").isSome then
    ThPair.run ck
    ThPair.runAll ck
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThPair.runTiming ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return some (if res.failed == 0 then 0 else 1)
  -- `IDEIL_TH6_ONLY=1`: the designer's pixel chrome checks alone
  if (← IO.getEnv "IDEIL_TH6_ONLY").isSome then
    ThPixel.runAll ck
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThPixel.runTiming ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return some (if res.failed == 0 then 0 else 1)
  if let some code ← th7Only r ck then return some code
  if let some code ← tx6Only r ck then return some code
  -- `IDEIL_TH18_ONLY=1`: the designer's budgets at every size, its header, Filter and Contrast
  if (← IO.getEnv "IDEIL_TH18_ONLY").isSome then
    ThHeader.run ck
    if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then ThBudget.timing ck
    ThBudget.breakdown ck
    ThBudget.checkBreakdown ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return some (if res.failed == 0 then 0 else 1)
  if let some code ← mathEdgesOnly r ck then return some code
  -- FX-TX2 begin
  if let some code ← mathCostOnly r ck then return some code
  -- FX-TX2 end
  return none

/-- The checks of this file: the stub backend, the loop and the shell's jobs (a failed step ends
them early, its check failed). -/
def coreChecks (r : IO.Ref Result) : IO Unit := do
  let red : Style := { fg := Color.red }
  -- 1. runs of equal style are merged; eol fills the rest of the row
  let scr := ((Screen.blank 10 2).putStr 0 0 "abc" red).putStr 0 3 "de"
  let rec_ ← Stub.new 10 2
  let b := Stub.backend rec_
  let _ ← frame b none scr
  let log ← Stub.take rec_
  -- a full repaint clears decorations and images, and the chrome
  let want := #["begin", "run 0 0 \"abc\" fg=std 1", "run 3 0 \"de\"", "run 5 0 \"     \"",
    "run 0 1 \"          \"", "deco clear", "image clear", "ui clear", "end"]
  check r "full frame: runs merged per style" (log == want) s!"{log}"
  -- reverse/bold are part of the style key
  let scr2 := (scr.putStr 1 0 "xy" { reverse := true }).putStr 1 2 "z"
      { reverse := true, bold := true }
  let got := ((plan none scr2).toList.take 6).drop 3
  check r "style split" (got ==
    [.run 0 1 "xy" { reverse := true }, .run 2 1 "z" { reverse := true, bold := true },
     .run 3 1 "       " {}]) s!"{repr got}"
  -- 2. a rendered editor state: gutter, text, status bar, cursor
  let st := stateOf "def x := 1\ntheorem t : True := trivial" 60 12
  let s1 := render st 60 12
  let _ ← frame b none s1
  let log ← Stub.take rec_
  let col := State.textLeft
  check r "cursor placed at text start" (log.contains s!"cursor {col} 0") s!"{log}"
  check r "all rows painted on first frame" (runRows log == (List.range 12)) s!"{runRows log}"
  check r "text drawn" ((runs log).any (fun l => (l.splitOn "def x := 1").length > 1))
  check r "status bar is reverse"
      ((runs log).any fun l => l.startsWith "run 0 11 " && l.endsWith "reverse")
  -- After `prepareFrame` the keyword is its own run with the Dark+ keyword colour, bold
  let sHl := (stateOf "theorem t : True := trivial -- c" 60 12).prepareFrame
  let _ ← frame b none (render sHl 60 12)
  let log ← Stub.take rec_
  check r "highlight: theorem keyword fg + bold"
    (log.contains s!"run {col} 0 \"theorem\" fg=rgb 86 156 214 bold") s!"{log}"
  check r "highlight: comment italic green"
    ((runs log).any fun l =>
        (l.splitOn "\"-- c\" fg=rgb 106 153 85").length > 1 && l.endsWith "italic") s!"{log}"
  -- 3. second frame after typing: only dirty cells
  let (st2, _) := updateKey st (.char 'q')
  let s2 := render st2 60 12
  let _ ← frame b (some s1) s2
  let log ← Stub.take rec_
  let dirtyRows := (List.range 12).filter fun i => s1.cells[i]! != s2.cells[i]!
  check r "second frame: only changed rows" (runRows log == dirtyRows)
      s!"{runRows log} vs {dirtyRows}"
  check r "second frame: row 0 redraws from the edit"
      ((runs log).any fun l => l.startsWith s!"run {col} 0 \"q")
    s!"{log}"
  check r "second frame: cursor moved" (log.contains s!"cursor {col + 1} 0")
  let _ ← frame b (some s2) s2
  check r "unchanged frame: no runs" ((runs (← Stub.take rec_)).isEmpty)
  -- 4. resize and lost canvas repaint everything
  let s3 := render st2 70 14
  let _ ← frame b (some s2) s3
  check r "resize: full repaint" (runRows (← Stub.take rec_) == List.range 14)
  rec_.lostRef.set true
  let _ ← frame b (some s3) s3
  let log ← Stub.take rec_
  check r "lost canvas: full repaint" (log[0]? == some "begin lost" && runRows log == List.range 14)
  -- 5. key decoding
  let ctrl := Keys.ctrlBit
  let ch (c : Char) := Keys.charBit ||| c.toNat.toUInt32
  let keys := Keys.decode #[265, 264, 263, 262, 257, 259, 261, 268, 269, 266, 267, 290, 256, 258,
    ctrl ||| 83, ch 'a', ch 'é', ch '∀', ctrl ||| ch 's', 65, ctrl ||| 268, 340]
  check r "key map"
      (keys == #[.up, .down, .left, .right, .enter, .backspace, .delete, .home, .endKey,
    .pageUp, .pageDown, .fn 1, .esc, .tab, .ctrl 's', .char 'a', .char 'é', .char '∀', .ctrlHome])
    s!"{repr keys}"
  -- 6. the loop on the stub: keys reach the reducer, resize reaches the state, quit ends it
  let lr ← Stub.new 60 12
  let lb := Stub.backend lr
  lr.keys.set #[.char 'h', .char 'i', .enter]
  let some sh ← step lb {} { st := stateOf "" 60 12 } | check r "loop step" false; return
  check r "loop: typed text" (sh.st.buf.lines == #["hi", ""]) s!"{sh.st.buf.lines}"
  -- typing marks the buffer dirty, which retitles the window before the frame (in the GUI's own
  -- `name • — IDEiL` format)
  let log ← Stub.take lr
  check r "loop: title follows dirty" (log.contains "title untitled.lean • — IDEiL") s!"{log}"
  let log := log.filter (!·.startsWith "title ")
  check r "loop: one frame presented" (log[0]? == some "begin" && log.back? == some "end")
  lr.sizeRef.set (80, 20)
  let some sh ← step lb {} sh | check r "loop resize" false; return
  check r "loop: resize"
      (sh.st.cols == 80 && sh.st.rows == 20 && runRows (← Stub.take lr) == List.range 20)
  lr.keys.set #[.fn 9]
  let some sh ← step lb {} sh | check r "loop goals" false; return
  check r "loop: F9 toggles goals" sh.st.showGoals
  let log ← Stub.take lr
  check r "loop: F9 shows the infoview's Tactic state" ((runs log).any fun l =>
    (l.splitOn "Tactic state").length > 1) s!"{log}"
  -- F1 draws the palette box, typing filters, Enter runs the command
  let _ ← Stub.take lr
  lr.keys.set #[.fn 1]
  let some sh ← step lb {} sh | check r "palette step" false; return
  let log ← Stub.take lr
  check r "loop: F1 draws the palette"
      ((runs log).any fun l => (l.splitOn QuickPick.commandsTitle).length > 1)
    s!"{log}"
  lr.keys.set ("toggle infov".toList.map Key.char).toArray
  let some sh ← step lb {} sh | check r "palette filter step" false; return
  let log ← Stub.take lr
  check r "loop: typing filters"
      (((runs log).any fun l => (l.splitOn "Lean: Toggle Infoview").length > 1) &&
    !((runs log).any fun l => (l.splitOn "File: Save").length > 1)) s!"{log}"
  lr.keys.set #[.enter]
  let some sh ← step lb {} sh | check r "palette enter step" false; return
  check r "loop: Enter runs the command" (!sh.st.showGoals && sh.st.overlay.isNone)
  -- Ctrl-F draws the find bar; F10 shows the panel's Problems tab
  let _ ← Stub.take lr
  lr.keys.set #[.ctrl 'f']
  let some sh ← step lb {} sh | check r "find step" false; return
  let log ← Stub.take lr
  check r "loop: Ctrl-F draws the find bar" (sh.st.find?.isSome &&
    (runs log).any fun l => (l.splitOn "Find:").length > 1) s!"{log}"
  lr.keys.set #[.esc, .fn 10]
  let some sh ← step lb {} sh | check r "problems step" false; return
  let log ← Stub.take lr
  check r "loop: F10 shows the problems panel" (sh.st.find?.isNone && sh.st.build.visible &&
    (runs log).any fun l => (l.splitOn "[Problems (0)]").length > 1) s!"{log}"
  lr.keys.set #[.ctrl 'q', .ctrl 'q']
  let quit ← step lb {} sh
  check r "loop: quit (dirty buffer, confirmed)" quit.isNone
  -- In the focused infoview, Down then Enter collapses the first goal
  -- The infoview auto-shows only when the editor keeps 60 columns: 100 wide
  let ir ← Stub.new 100 20
  let ib := Stub.backend ir
  let hp : UIHyp := { names := #["hp"], type := "p" }
  let g : UIGoals := { goals := #[{ userName? := some "left", type := "p", hyps := #[hp] }] }
  let s0 := ((stateOf "theorem t : p := by\n  exact hp\n" 100 20).applyEngineUpdate
    { goals := some (g, ⟨1, 2⟩) })
  ir.keys.set #[.fn 6, .down, .enter]
  let some sh ← step ib {} { st := s0 } | check r "infoview step" false; return
  let log ← Stub.take ir
  check r "infoview: auto-shown, Enter collapses the goal" (sh.st.showGoals &&
    sh.st.cur.info.isCollapsed (.goal 0) &&
    (runs log).any fun l => (l.splitOn "▸").length > 1) s!"{log}"
  -- 7. modifiers, mouse, resize/close events, platform calls
  let evs := Keys.decodeEvents #[263 ||| Keys.shiftBit, 262 ||| Keys.altBit, ch 'x' ||| Keys.altBit]
  check r "key mods"
      (evs == #[.key .left { shift := true }, .key .right { alt := true }, .key (.char 'x')])
    s!"{repr evs}"
  -- press left at (25, 45) px with Shift, drag with Cmd, wheel down; a partial trailing event
  let ms := Mouse.decode 10 20 #[(32 : UInt32), 25, 45, 2 + 8 + 64, 100, 0, 4 + 24, 0, 0, 1]
  check r "mouse decode" (ms == #[
    { kind := .press, button := .left, col := 2, row := 2, mods := { shift := true } },
    { kind := .drag, button := .right, col := 10, row := 0, mods := { ctrl := true } },
    { kind := .wheelDown, button := .none, col := 0, row := 0 }]) s!"{repr ms}"
  let mr ← Stub.new 60 12
  let mb := Stub.backend mr
  mr.mouseRef.set #[{ kind := .press, col := 7, row := 1 }]
  mr.events.set #[.resize 70 15]
  mr.sizeRef.set (70, 15)
  let some sh ← step mb {} { st := typeStr (stateOf "" 60 12) "ab" }
    | check r "event step" false; return
  check r "step: resize event"
      (sh.st.cols == 70 && sh.st.rows == 15 && runRows (← Stub.take mr) == List.range 15)
  check r "step: click counted" (sh.lastClick.map (·.2.2.2) == some 1)
  mr.mouseRef.set #[{ kind := .press, col := 7, row := 1 }]
  let some sh ← step mb {} sh | check r "double click step" false; return
  check r "step: double click" (sh.lastClick.map (·.2.2.2) == some 2)
  mr.closeRef.set true
  let some sh ← step mb {} sh | check r "close asks" false; return
  check r "step: close on dirty asks"
      (sh.st.mode == .confirmQuit && sh.st.message == sh.st.quitPromptFor)
  let some sh ← step mb {} sh | check r "close edge" false; return
  check r "step: close is edge-triggered" (sh.st.mode == .confirmQuit)
  mr.closeRef.set true
  let quit ← step mb {} sh
  check r "step: second close quits" quit.isNone
  let _ ← Stub.take mr
  let sh ← runCmds {} (platformOf mb) sh #[.setTitle "a.lean • IDEiL", .setClipboard "x y"]
  let log ← Stub.take mr
  -- The GUI titles the window itself (`guiTitle`), the terminal-format command is dropped
  check r "title command dropped, clipboard in log" (log == #["clip set \"x y\""]) s!"{log}"
  mr.clipRef.set (some "pasted")
  -- the quit dialog closed
  let sh ← runCmds {} (platformOf mb)
      { sh with st := { sh.st with mode := .normal, overlay := none } } #[.requestPaste]
  check r "requestPaste inserts clipboard" (sh.st.buf.lines == #["abpasted"] && sh.changed)
    s!"{sh.st.buf.lines}"
  -- `.openFile` from the loop opens a tab; the tab bar takes row 0
  let tmp ← IO.FS.createTempDir
  let other := tmp / "other.lean"
  IO.FS.writeFile other "def other := 1\n"
  let or_ ← Stub.new 60 12
  let ob := Stub.backend or_
  let sh0 : Shell := { st := stateOf "def a := 1" 60 12 }
  let some sh1 ← step ob {} sh0 | check r "openFile step" false; return
  let _ ← Stub.take or_
  let sh2 ← runCmds {} (platformOf ob) sh1 #[.openFile other]
  let some sh3 ← step ob {} sh2 | check r "openFile frame" false; return
  let log ← Stub.take or_
  check r "openFile: second tab active" (sh3.st.docs.size == 2 && sh3.st.active == 1 &&
    sh3.st.buf.lines == #["def other := 1"]) s!"{sh3.st.docs.size} {sh3.st.buf.lines}"
  check r "openFile: title" (log.contains "title other.lean — IDEiL") s!"{log}"
  check r "openFile: tab bar on row 0" ((runs log).any fun l =>
    (l.splitOn " ").getD 2 "" == "0" && (l.splitOn "other.lean").length > 1) s!"{log}"
  check r "openFile: text moves to row 1" ((runs log).any fun l =>
    -- `def` and `1` are coloured runs of their own
    (l.splitOn " ").getD 2 "" == "1" && (l.splitOn " other := ").length > 1) s!"{log}"
  -- Ctrl-V with the stub clipboard pastes; without one the internal clipboard is used
  or_.clipRef.set (some "clip!")
  or_.keys.set #[.ctrl 'v']
  let some sh4 ← step ob {} sh3 | check r "paste step" false; return
  check r "ctrl-v pastes the platform clipboard" (sh4.st.buf.lines == #["clip!def other := 1"])
    s!"{sh4.st.buf.lines}"
  or_.clipRef.set none
  let sh5 ← runCmds {} (platformOf ob) { sh4 with st := { sh4.st with clipboard := "int" } }
      #[.requestPaste]
  check r "requestPaste falls back to the internal clipboard"
      (sh5.st.buf.lines == #["clip!intdef other := 1"])
    s!"{sh5.st.buf.lines}"
  IO.FS.removeDirAll tmp
  -- Truecolour, 256-colour and italic reach the backend
  check r "styleStr rgb idx italic"
      (Stub.styleStr { fg := .rgb 1 2 3, bg := .idx 236, italic := true } ==
    "fg=rgb 1 2 3 bg=idx 236 \
          italic" && Stub.styleStr { bold := true, italic := true, underline := true } ==
    "bold italic underline")
  let _ ← Stub.take rec_
  let _ ←
    frame b none ((Screen.blank 4 1).putStr 0 0 "ab" { fg := .rgb 10 20 30, italic := true })
  let log ← Stub.take rec_
  check r "frame logs rgb italic" (log.contains "run 0 0 \"ab\" fg=rgb 10 20 30 italic") s!"{log}"
  -- A wide glyph's blank continuation run is drawn before the glyph that overhangs it
  let wp := plan none ((Screen.blank 4 1).putStr 0 1 "漢" red)
  check r "wide glyph plan order" (wp.toList.take 4 ==
    [.run 0 0 " " {}, .run 2 0 " " red, .run 1 0 "漢" red, .run 3 0 " " {}]) s!"{repr wp}"
  -- `\alpha` typed through the loop: underlined while pending, `α` afterwards
  let ar ← Stub.new 60 12
  let ab := Stub.backend ar
  ar.keys.set ("\\alp".toList.map Key.char).toArray
  let some sa ← step ab {} { st := stateOf "" 60 12 } | check r "abbrev step" false; return
  let log ← Stub.take ar
  check r "loop: pending abbreviation underlined" ((runs log).any fun l =>
    (l.splitOn "alp\" fg=").length > 1 && (l.splitOn "underline").length > 1) s!"{runs log}"
  ar.keys.set ("ha".toList.map Key.char).toArray
  let some sa ← step ab {} sa | check r "abbrev step 2" false; return
  let log ← Stub.take ar
  check r "loop: \\alpha becomes α, no underline" (sa.st.buf.lines == #["α"] &&
    ((runs log).any fun l => (l.splitOn "\"α").length > 1) &&
    !((runs log).any fun l => (l.splitOn "underline").length > 1)) s!"{runs log}"
  -- Ctrl-B shows the file tree (listed by a shell job), a click on a row opens the file
  let ttmp ← IO.FS.createTempDir
  IO.FS.createDirAll (ttmp / "sub")
  IO.FS.createDirAll (ttmp / ".git")
  IO.FS.writeFile (ttmp / "a.lean") "def a := 1\n"
  IO.FS.writeFile (ttmp / "zz.lean") "def zz := 2\n"
  let tr ← Stub.new 120 30
  let tb := Stub.backend tr
  let tst := { stateOf "def a := 1" 120 30 with tree := FileTree.ofRoot ttmp ttmp }
  tr.keys.set #[.ctrl 'b']
  let some ts0 ← step tb {} { st := tst } | check r "tree step" false; return
  -- the listing comes back as `Event.app (.dirLoaded …)` on a later frame
  let mut ts := ts0
  for _ in [0:200] do
    if ts.st.tree.rootNode.children.isSome then break
    IO.sleep 5
    let some ts' ← step tb {} ts | break
    ts := ts'
  let some ts1 ← step tb {} ts | check r "tree frame" false; return
  let _ ← Stub.take tr
  let some ts2 ← step tb {} { ts1 with prev := none } | check r "tree full frame" false; return
  let log ← Stub.take tr
  let rootName := (Path.normPath ttmp).fileName.getD ""
  check r "Ctrl-B shows the tree" (ts2.st.prefs.sidebar &&
    ((runs log).any fun l => (l.splitOn s!"▾ {rootName}").length > 1) &&
    ((runs log).any fun l => (l.splitOn "▸ sub").length > 1) &&
    !((runs log).any fun l => (l.splitOn ".git").length > 1)) s!"{runs log}"
  -- rows: 0 root, 1 sub, 2 a.lean, 3 zz.lean
  let click : Mouse := { kind := .press, button := .left, col := 4, row := 3 }
  let (_, cc) := update ts2.st (.mouse click)
  check r "click on a row emits openFile" (cc == #[.openFile (Path.normPath ttmp / "zz.lean")])
      s!"{repr cc}"
  tr.mouseRef.set #[click]
  let some ts3 ← step tb {} ts2 | check r "tree click step" false; return
  check r "click opens the file in a tab"
      (ts3.st.docs.size == 2 && ts3.st.buf.lines == #["def zz := 2"])
    s!"{ts3.st.docs.size} {ts3.st.buf.lines}"
  IO.FS.removeDirAll ttmp
  -- Ctrl-click asks for the definition (the answer opens the target through
  -- `Cmd.openFile`); the completion popup is drawn by the backend
  let ns := stateOf "def a := 1\ndef b := a" 60 12
  let ctrlClick : Mouse :=
      { kind := .press, button := .left, col := State.textLeft + 9, row := 1, mods :=
          { ctrl := true } }
  let (n1, _) := update ns (.mouse ctrlClick)
  check r "P7: Ctrl-click emits the definition request" (n1.buf.cur == ⟨1, 9⟩ &&
    (n1.navReq?.map (·.kind)) == some .definition) s!"{repr n1.navReq?}"
  let n2 := n1.applyEngineUpdate { definitions := some (n1.navReqId,
    #[{ path := "/tc/Init/Prelude.lean", selection := (⟨3, 4⟩, ⟨3, 8⟩), readOnly := true }]) }
  let (_, nc) := update n2 (.tick 100)
  check r "P7: the definition answer emits openFile"
      (nc.contains (.openFile "/tc/Init/Prelude.lean" true (some ⟨3, 4⟩))) s!"{repr nc}"
  let cs := { (stateOf "#check Nat." 60 12).setBuf
                ((Buffer.ofString "#check Nat.").setCursor ⟨0, 11⟩) with
    completion? :=
                CompletionState.make
                #[{ label := "succ", detail? := some "Nat → Nat" }, { label := "pred" }]
      ⟨0, 11⟩ ((Buffer.ofString "#check Nat.").setCursor ⟨0, 11⟩) }
  let _ ← frame b none (render cs 60 12)
  let log ← Stub.take rec_
  check r "P7: completion popup drawn" ((runs log).any (fun l => (l.splitOn "succ").length > 1) &&
    (runs log).any (fun l => (l.splitOn "pred").length > 1)) s!"{runs log}"

-- one `do` block of every module's run: deeper than the default limit
set_option maxRecDepth 1024 in
/-- Runs every check of the GUI test binary and prints the totals. Each line `f … ck` or `f … r`
below is a test unit (`LeanTests/Support/Units.lean`): `IDEIL_TEST_SHARD=k/n` runs one shard of
them, `IDEIL_TEST_SHARD=timing` the timing units under the timing lock. -/
def main : IO UInt32 := units% do
  let r ← IO.mkRef ({} : Result)
  disableHomeFiles  -- never the user's ~/.config/ideil/ files (Support.Check)
  -- the test build's frame loop, as the scripted flows run it: presented frames are kept for the
  -- probes (`IdeilGui.Probe.wanted`), and no hook is read (the caller's `IDEIL_*` variables are
  -- not honoured; a check that needs a hook installs its own table and restores this one)
  Ideil.Rt.TestHooks.table.set (some { read := fun _ => pure none, names := #[] })
  -- this executable started as a settings writer by the settings files' checks
  if let some code ← LeanTests.SettingsFiles.writerChild then return code
  -- the large-file and far-jump tables only (`LeanTests/LargeFileKeys.lean`, `FarJump.lean`)
  if ← FarJump.benchesAsked then return 0
  -- FX-FE1c begin
  if ← LongLine.benchAsked then return 0  -- the long-line table only
  -- FX-FE1c end
  -- FX-FE2c begin
  -- the phase table of the large file of declarations only (`LeanTests/LargeFileChrome.lean`)
  if (← IO.getEnv "IDEIL_LARGE_FILE_CHROME_BENCH") == some "1" then
    LargeFileChrome.bench
    return 0
  -- FX-FE2c end
  -- what each test module's `run` gets
  let ck : LeanTests.Support.Check := fun n ok d => check r n ok d
  if let some code ← thSuites r ck then return code
  if let some code ← thFixOnly r ck then return code
  if let some code ← fe17Only r ck then return code  -- FE17: the scrolling checks alone
  if let some code ← fe18Only r ck then return code  -- FE18: the last surfaces by points alone
  if let some code ← fxFe2Only r ck then return code  -- FX-FE2: changed views and presses alone
  -- FX-FE2c: goals while checking, find and keys in large files alone
  if let some code ← fxFe2cOnly r ck then return code
  if let some code ← fxFe2bOnly r ck then return code  -- FX-FE2b: scroll bars, presses alone
  -- FX-FE1c begin
  if let some code ← fxFe1cOnly r ck then return code  -- FX-FE1c: long lines and zoom alone
  -- FX-FE1c end
  -- FX-FE1b begin
  if let some code ← fxFe1bOnly r ck then return code  -- FX-FE1b: the editor-behaviour fixes alone
  -- FX-FE1b end
  -- TR15 begin
  -- `IDEIL_TR15_ONLY=1`: the recovery-copy and hot-exit checks alone
  if (← IO.getEnv "IDEIL_TR15_ONLY").isSome then
    LeanTests.HotExit.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- TR15 end
  -- FX-TR2a begin
  -- `IDEIL_UNSAVED_ONLY=1`: the checks that unsaved work is never lost without a word, alone
  if (← IO.getEnv "IDEIL_UNSAVED_ONLY").isSome then
    LeanTests.UnsavedWork.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- FX-TR2a end
  -- FX5 begin
  -- `IDEIL_FX5_ONLY=1`: the symbolic-link checks alone
  if (← IO.getEnv "IDEIL_FX5_ONLY").isSome then
    LeanTests.FX5Links.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- FX5 end
  -- FX8 begin
  -- `IDEIL_FX8_ONLY=1`: the links in the workspace scan, shown names and delete dialogs alone
  if (← IO.getEnv "IDEIL_FX8_ONLY").isSome then
    LeanTests.FX8.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- FX8 end
  -- FX-TR2c begin
  -- `IDEIL_FXTR2C_ONLY=1`: the trust fixes found by using the app (the banner's colours, the close
  -- request, the prompt after a menu, Stop Trusting, shown names) and the modules they touch
  if (← IO.getEnv "IDEIL_FXTR2C_ONLY").isSome then
    LeanTests.TrustFixes.run ck
    LeanTests.TrustPrompt.run ck
    LeanTests.WorkspaceTrust.run ck
    LeanTests.ProductBuild.run ck
    LeanTests.InvisibleChars.run ck
    LeanTests.HotExit.run ck
    LeanTests.FX8.run ck
    LeanTests.TrustRecords.run ck
    LocalHardening.run ck
    R6B5aHit.run ck
    V3Chrome.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- FX-TR2c end
  -- FX-ENa begin
  -- `IDEIL_FXENA_ONLY=1`: the modules over the workspace detection and the toolchain rules (the
  -- toolchain name, trust's subjects, blueprint folders and builds, the welcome page's projects)
  if (← IO.getEnv "IDEIL_FXENA_ONLY").isSome then
    RepoHardening.run ck
    LeanTests.WorkspaceTrust.run ck
    LeanTests.TrustPrompt.run ck
    LeanTests.TrustRecords.run ck
    F12Round5.run ck
    B1Blueprint.run ck
    B9Fresh.run ck
    W1Welcome.run ck
    LeanTests.AutoBlueprintUi.run ck
    LeanTests.CodeSiteUi.run ck
    LeanTests.SiteGenerator.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- FX-ENa end
  -- theme files and terminal input begin
  -- `IDEIL_FXTHB_ONLY=1`: the theme files and the terminal's input (string control sequences,
  -- the settings folder's reader and writer, export, Save Theme, the recipe digest)
  if (← IO.getEnv "IDEIL_FXTHB_ONLY").isSome then
    LeanTests.StringSequences.run ck
    LeanTests.SettingsFiles.run ck
    ThTermColors.run ck
    ThFile.run ck
    ThRecipeJobs.run ck
    ThImport.run ck
    ThPair.run ck
    LeanTests.NoSettingsFolder.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- theme files and terminal input end
  -- FX-TR2b begin
  -- `IDEIL_WALKS_ONLY=1`: the tree walks' rules and the repository's `.git` behind a link alone;
  -- `IDEIL_FXTR2B_ONLY=1`: those and the modules over the code they share (the walks, the trust
  -- store and its hooks, the blueprint build's start, the product's hooks)
  let fxtr2b := (← IO.getEnv "IDEIL_FXTR2B_ONLY").isSome
  if (← IO.getEnv "IDEIL_WALKS_ONLY").isSome || fxtr2b then
    LeanTests.TreeWalks.run ck
    if fxtr2b then
      LeanTests.TrustRecords.run ck
      LeanTests.ProductBuild.run ck
      LeanTests.WorkspaceTrust.run ck
      LeanTests.TrustPrompt.run ck
      LeanTests.FX8.run ck
      LeanTests.FX5Links.run ck
      B1Blueprint.run ck
      B7Ready.run ck
      B9Fresh.run ck
      R6S5Resident.run ck
      LeanTests.CodeSiteUi.run ck
      LeanTests.SiteGenerator.run ck
    let res ← r.get
    IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
    return if res.failed == 0 then 0 else 1
  -- FX-TR2b end
  coreChecks r  -- the checks of this file
  -- GUI layer checks (LeanTests/GuiFeatures.lean)
  GuiFeatures.run ck
  -- fix pass (LeanTests/FAFixes.lean)
  FAFixes.run ck
  -- macOS menu bar (LeanTests/U3Menus.lean)
  U3Menus.run ck
  -- fix pass (LeanTests/F1Fixes.lean)
  F1Fixes.run ck
  -- boundaries, command bar, UI config (LeanTests/U9Bounds.lean)
  U9Bounds.run ck
  -- fix pass (LeanTests/F2Fixes.lean)
  F2Fixes.run ck
  -- fix pass (LeanTests/F3Fixes.lean)
  F3Fixes.run ck
  -- fix pass (LeanTests/F4Fixes.lean)
  F4Fixes.run ck
  -- final fix round (LeanTests/F5Fixes.lean)
  F5Fixes.run ck
  -- fix pass for the end-of-round verification (LeanTests/FVFixes.lean)
  FVFixes.run ck
  -- the quick pick and the mouse (LeanTests/P1PickMouse.lean)
  P1PickMouse.run ck
  -- the Welcome tab, Open Folder / File / Recent, the workspace switch
  W1Welcome.run ck
  -- the image viewer (LeanTests/C3Image.lean)
  C3Image.run ck
  -- per-type languages (LeanTests/C1Lang.lean)
  C1Lang.run ck
  -- recently used commands in the palette (LeanTests/W3Mru.lean)
  W3Mru.run ck
  -- the Markdown preview and hover markdown (LeanTests/C2Markdown.lean)
  C2Markdown.run ck
  -- the split editor (LeanTests/C4Split.lean)
  C4Split.run ck
  -- session restore per project (LeanTests/W2Session.lean)
  W2Session.run ck
  -- mouse control on the colour theme page (LeanTests/W5ThemeMouse.lean)
  W5ThemeMouse.run ck
  -- the QA fixes (LeanTests/F1Round4.lean)
  F1Round4.run ck
  -- the QA fixes (LeanTests/F2Round4.lean)
  F2Round4.run ck
  -- the QA fixes (LeanTests/F3Round4.lean)
  F3Round4.run ck
  -- the Q fixes (LeanTests/FRound4.lean)
  FRound4.run ck
  -- the V fixes (LeanTests/FVRound4.lean)
  FVRound4.run ck
  -- the web window (LeanTests/B3Web.lean)
  B3Web.run ck
  -- web tabs, jumps, Reveal, the site server (LeanTests/B8Web.lean)
  B8Web.run ck
  -- pixel chrome foundation (LeanTests/V1Pixel.lean)
  V1Pixel.run ck
  V1Pixel.timing ck
  -- the chrome rebuild (LeanTests/V3Chrome.lean)
  V3Chrome.run ck
  V4Polish.run ck
  V3Chrome.tabs ck
  V3Chrome.side ck
  V3Chrome.crumbs ck
  V3Chrome.panel ck
  V3Chrome.scroll ck
  V3Chrome.pick ck
  V3Chrome.menus ck
  V3Chrome.find ck
  V3Chrome.overlays ck
  V5Polish.run ck
  V6Pages.run ck
  V6Pages.infoTiming ck  -- a timing unit
  V7Polish.run ck
  R6A1bLogo.run ck
  -- Dark 2026 (LeanTests/V2Theme.lean)
  V2Theme.run ck
  -- blueprint build / serve / cancel, the panel button row (LeanTests/B1Blueprint.lean)
  B1Blueprint.run ck
  -- Mathlib docs lookup (LeanTests/B4Docs.lean)
  B4Docs.run ck
  -- the scratchpad (LeanTests/B6Scratch.lean)
  B6Scratch.run ck
  Books.run ck  -- Open in Scratchpad from a book's code block (LeanTests/Books.lean)
  -- dialogs, popups, find bar (LeanTests/M1Dialogs.lean)
  M1Dialogs.run ck
  -- scrollbars, gutter, status, tabs, panel, tree (LeanTests/M2Mouse.lean)
  M2Mouse.run ck
  -- menus everywhere (LeanTests/M3Menus.lean)
  M3Menus.run ck
  -- the sorry tracker (LeanTests/B5Sorries.lean; the work queue went with B7)
  B5Sorries.run ck
  -- Ready to Prove, the manifest fallback, nothing left of the reader (LeanTests/B7Ready.lean)
  B7Ready.run ck
  -- blueprint freshness (LeanTests/B9Fresh.lean)
  B9Fresh.run ck
  B9Fresh.realTiming ck  -- a timing unit: the real projects, when there
  -- the Lean outline everywhere (LeanTests/O1Outline.lean)
  O1Outline.run ck
  O1Outline.timing ck  -- a timing unit
  -- the feature matrix's gap tests (LeanTests/T1Coverage.lean)
  T1Coverage.run ck
  -- the QA fixes (LeanTests/F12Round5.lean)
  F12Round5.run ck
  -- the QA fixes (LeanTests/F3Round5.lean)
  F3Round5.run ck
  -- the inline math preview's model (LeanTests/R6M1Math.lean)
  R6M1Math.run ck
  R6M1Math.timing ck  -- a timing unit: the timing stage runs it
  -- rendered math (LeanTests/R6M2Math.lean)
  R6M2Math.run ck
  R6M2Math.timing ck  -- a timing unit
  -- a timing unit: a 500,001-line file against a 5,001-line one, its keystrokes and far jumps
  FarJump.timingWithKeys ck
  -- FX-FE2c begin
  -- a timing unit: a 500,001-line file of declarations with the chrome on, by the caret's line
  LargeFileChrome.run ck
  LargeFileChrome.timing ck
  FindLarge.run ck
  FindLarge.timing ck  -- a timing unit: keys into the find bar over 500,001 lines
  -- FX-FE2c end
  -- resident blueprint builds (LeanTests/R6S5Resident.lean)
  R6S5Resident.run ck
  -- the scripted-GUI assertion harness (LeanTests/T1bHarness.lean)
  T1bHarness.run ck
  T1bHarness.statusProblems ck
  T1bHarness.sessionWeb ck
  T1bHarness.statusLang ck
  T1bHarness.statusLang ck 1280 800
  T1bHarness.statusLang ck 1280 800 true
  T1bHarness.panelPills ck
  T1bHarness.panelPills ck 1440 900
  T1bHarness.findClose ck
  -- regex engine, find toggles, web targets, external links (LeanTests/R6A3*.lean)
  R6A3Regex.run ck
  R6A3Regex.timing ck  -- a timing unit
  R6A3Find.run ck
  R6A3Find.scanTiming ck  -- a timing unit
  R6A4Resize.run ck  -- live resize
  R6F1Fixes.run ck  -- the QA fixes
  R6F5Fixes.run ck  -- the third QA pass's findings
  R6F2Keys.run ck  -- the macOS app's keys
  R6F2Web.run ck  -- the web tab's links
  R6D4Source.run ck  -- links into IDEiL's own source, the build identity
  R6F2Misc.run ck  -- the small rows
  R6D1Help.run ck  -- keyed servers, the Help menu
  -- TR1 begin
  ServeHardening.run ck  -- who may read through the site server (LeanTests/ServeHardening.lean)
  ServePolicy.run ck  -- the content policy of every response of the site server
  -- TR1 end
  -- TR2 begin
  RepoHardening.run ck  -- an opened folder's git config, toolchain name, .gitignore
  RepoHardening.globTiming ck  -- a timing unit: the pathological glob
  LeanTests.WebGate.run ck  -- what a web page may make IDEiL do; the toolbar's location
  -- TR2 end
  -- TR4 begin
  LocalHardening.run ck  -- a child's long line, an LSP header, controls, recovery copies, the build
  LocalHardening.lineTiming ck  -- a timing unit: a 15 MiB line
  -- TR4 end
  -- TR15 begin
  LeanTests.HotExit.run ck  -- durable recovery copies, the restore at start, quit without a prompt
  LeanTests.UnsavedWork.run ck  -- quit asks about tabs without a copy; dirty deletes ask
  -- TR15 end
  -- TR6 begin
  LeanTests.WorkspaceTrust.run ck  -- what an opened folder may make IDEiL run (workspace trust)
  -- TR6 end
  -- TR7 begin
  LeanTests.TrustPrompt.run ck  -- the trust prompt and the restricted-mode banner
  -- TR7 end
  -- TR14 begin
  LeanTests.InvisibleChars.run ck  -- bidirectional and invisible characters shown, Problems row
  -- TR14 end
  -- TR9 begin
  LeanTests.ProductBuild.run ck  -- the product honours no test hook; the test build does
  -- TR9 end
  -- FX-TR2b begin
  LeanTests.TreeWalks.run ck  -- one set of rules for every tree walk; .git never reached
  LeanTests.TrustRecords.run ck  -- trust records as agreed, git's subject, the terminal title
  -- FX-TR2b end
  -- FX-TR2c begin
  LeanTests.TrustFixes.run ck  -- the banner's colours, the close request, Stop Trusting, names
  -- FX13 begin
  QuitFromDialog.run ck  -- the quit key while a dialog is open quits
  GuiFlowHarness.run ck  -- the flows' harness: target offsets, a quit step with a dialog open
  -- FX13 end
  -- FX-TR2c end
  R6B2Helpers.run ck  -- the shared production helpers
  R6F6Home.run ck  -- one settings directory for every per-user file
  R6F6Fixes.run ck  -- the second QA pass's fixes
  R6F7Resize.run ck  -- window resizing
  R6F7Resize.fillTiming ck  -- a timing unit
  R6RFixes.run ck  -- the final regression's fixes
  -- the hit path and the frame, pinned over a matrix of states
  R6B5aHit.run ck
  -- the find bar's and the key reference's view models
  R6B5bVM.run ck
  FrameTraceTests.run ck  -- the frame trace's lines
  ResizeScroll.run ck  -- the editor's scroll kept on a resize
  FindReferences.run ck  -- references wait for the checked file; the other built modules
  WheelTests.run ck  -- one size-aware wheel path for every surface
  -- FE8 begin
  SplitViewTests.run ck  -- VS Code's split-view layout, its properties
  -- FE8 end
  -- FE9 begin
  PointLayout.run ck  -- the GUI's point-first layout: resizes, sashes, the derived cells
  -- FE9 end
  -- FE11 begin
  LeanTests.SubPoint.run ck  -- the sub-point chrome ops and `ChromeOp.translate`
  -- FE11 end
  -- FE9b begin
  PxEmbed.run ck  -- composed frames embedded in the composed frame
  -- FE9b end
  -- FE12 begin
  PixelScroll.run ck  -- pixel scrolling in the editor
  -- FE12 end
  -- FE13 begin
  PaneScroll.run ck  -- pixel scrolling in the panes, the lists and the other tab kinds
  -- FE13 end
  SmoothScrollTests.run ck  -- FE17: the smooth-scrolling setting and its eases
  ViewConsistency.run ck  -- FX-FE2: a changed view drawn in its normal form, presses on it
  -- FX-FE1c begin
  LongLine.run ck  -- very long lines: what is drawn and done past the render limit
  LongLine.timing ck  -- very long lines: each frame kind within the budget (a timing unit)
  JobStart.timing ck  -- a job's starting frame does not do its work (a timing unit)
  -- FX-FE1c end
  OutlineHelpScratch.run ck  -- FE18: the outline, the key reference, the scratchpad by points
  -- FE10 begin
  CellLayoutTests.run ck  -- the terminal's layout on the split views, in cells
  SessionPoints.run ck  -- sessions in points: the old form, the split's ratio
  -- FE10 end
  SearchScaleTests.run ck  -- search box and pickers at scale
  FramePace.run ck  -- the frame loop's pace decision and its event poll
  -- FE2 begin
  ParityHarness.run ck  -- the parity runner's script step and probe
  -- FE2 end
  -- TX9 begin
  AttrMath.run ck  -- comments inside attributes: colour and the math preview
  LeanTests.TexBackend.run ck  -- the math preview drawn by LeAnTeX
  -- TX9 end
  LeanTests.PaneMath.run ck  -- formulas in hovers and the infoview, the panes' layout cache
  LeanTests.PaneMath.scrollTiming ck  -- a timing unit: a scrolled frame's cost and the length
  LeanTests.MathEdges.run ck  -- the math preview at its edges (the TeX QA pass's findings)
  -- FX-TX2 begin
  LeanTests.MathCost.run ck  -- what looking at a formula may cost
  -- FX-TX2 end
  -- FE14 begin
  DocsButton.run ck  -- the activity bar's Documentation item
  -- FE14 end
  -- BP3 begin
  LeanTests.AutoBlueprintUi.run ck  -- Blueprint: Extract from Code
  LeanTests.CodeSiteUi.run ck  -- the generated blueprint site
  -- BP3 end
  -- BP4c begin
  LeanTests.SiteGenerator.run ck  -- the generator IDEiL runs and the Graphviz clause
  -- BP4c end
  -- LB3 begin
  LeanTests.Library.run ck  -- the Library: catalogue, page, Get / Update / Remove, trust on Get
  LeanTests.Library.cancelTiming ck  -- a timing unit: Cancel's latency
  -- LB3 end
  -- LB2 begin
  LeanTests.DocsBooks.run ck  -- the bundled books in Help: Documentation and the Library
  -- LB2 end
  -- FX5 begin
  LeanTests.FX5Links.run ck  -- symbolic links in removal, the Trash fallback and the tree walks
  -- FX5 end
  -- FX8 begin
  LeanTests.FX8.run ck  -- links in the workspace scan, shown names, delete dialogs
  -- FX8 end
  -- FX3 begin
  LeanTests.GoalTiming.run ck  -- when the infoview asks for the goals after cursor moves
  LeanTests.GoalsWhileChecking.runAll ck  -- goals while the file is checked
  -- FX3 end
  ThColor.run ck  -- the colour core: OKLab, gamut mapping, WCAG contrast, the solver
  ThRecipe.run ck  -- theme rules and recipes: derive, Fit, the #@ lines, the IDEiL presets
  ThFile.run ck  -- the recipe in theme.conf: reader, writer, hostile #@ lines
  ThScenes.run ck  -- the theme designer's sample scenes
  ThProv.runAll ck  -- paint provenance: guards, codes and the quick presets' probes
  ThProv.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  -- FX4 begin
  LeanTests.WebJumpTrust.run ck  -- jumps out of web tabs into files, trusted and restricted
  -- FX-TR1 begin
  LeanTests.WebLinkSource.run ck  -- where a page comes from: its links, Open in Scratchpad, schemes
  -- FX-TR1 end
  -- FX4 end
  ThDesigner.run ck  -- the preview-first theme designer in cells
  ThDesigner.runAll ck  -- the designer: pointing, reach, counts, Fix
  ThDesigner.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  ThTermColors.run ck  -- the terminal's colours: query, parser, decoder, scoring
  ThTermColors.runAll ck  -- dark16 measured against the terminal's answered colours
  ThRecipeJobs.run ck  -- the designer's recipe: its job, the theme file, Fix
  ThRecipeJobs.runScenes ck  -- f on terminal.black, a on every page
  ThPixel.runAll ck  -- the designer's pixel chrome: pointing, hover, outlines, mouse
  ThCompose.runAll ck  -- the preview composed into the window: embed, guard, caps, palette
  ThDraw.runAll ck  -- the slots the views started drawing
  ThRecipeJobs.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  ThPixel.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  ThCompose.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  ThCheck.run ck  -- the Check page's keys, depth steps, no colour-blindness simulation
  ThCheck.runAll ck  -- the Check page: the list, Fix, Fix all, depth, the presets, the mouse
  ThCheck.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  ThPair.run ck  -- the light and dark pair: generation, the #@ lines, the Mode switch
  ThPair.runAll ck  -- the Pair view and following the macOS appearance, on the scenes
  ThPair.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  -- BP5 begin
  LeanTests.CodeSiteStatements.run ck  -- generated sites' statements; declarations after a rebuild
  -- BP5 end
  ThImport.run ck  -- VS Code colour theme import and export, the import preview
  ThHeader.run ck  -- the designer's header at every width, Filter, Contrast, exactness
  ThBudget.timing ck  -- a timing unit: the designer's budgets at both window sizes
  ThFixes.run ck  -- the designer's fixes: undo, filter, reach, controls, contrast, import, jobs
  ThFixes.shellTiming ck  -- a timing unit: the slow keys through the shell
  -- FE16 begin
  WorkspaceSymbols.run ck  -- Go to Symbol in Workspace: the index, the picker, the bridge
  WorkspaceSymbols.timing ck  -- a timing unit: ranking an answer on the main thread
  -- FX-FE1b begin
  LeanTests.SmartCase.run ck  -- smart case and the capitals outside ASCII
  LeanTests.SymbolTiming.run ck  -- when Go to Symbol in Workspace asks and shows
  -- FX-FE1b end
  -- FE16 end
  -- PV4 begin
  BuildVerifyTests.run ck  -- Help: Verify This Build: the command, the dialog, the check
  -- PV4 end
  -- FX14 begin
  LeanTests.MessageCaret.run ck  -- the message and the caret drawn once
  LeanTests.EngineStartMessages.run ck  -- what an engine says while it starts
  LeanTests.NoSettingsFolder.run ck  -- a launch without a settings folder
  -- theme files and terminal input begin
  LeanTests.StringSequences.run ck  -- string control sequences in the input are never keys
  LeanTests.SettingsFiles.run ck  -- the settings folder's bounded reader and safe writer
  -- theme files and terminal input end
  LeanTests.LibraryPointer.run ck  -- the pointer over the Library page
  -- FX14 end
  -- FX16b begin
  LeanTests.VisibleDefects.run ck  -- small visible defects: presses, outlines, scroll bars, marks
  -- FX16b end
  LeanTests.MathEdges.noDrops ck  -- no frame of the run dropped an op from the op store
  -- FX-SC begin
  LeanTests.JsonNesting.run ck  -- IDEiL's nesting cap on the JSON it reads from a project
  -- FX-SC end
  -- FX-PV begin
  LeanTests.FolderArg.run ck  -- the folder argument as DIR/, DIR/., ./DIR: the same keys
  -- FX-PV end
  -- FX-FE2b begin
  ScrollbarPoints.run ck  -- scroll bars by points; presses against what is drawn
  -- FX-FE2b end
  -- FX-BN begin
  LeanTests.DialogLayout.run ck  -- every pixel dialog's body wrapped whole, at both window sizes
  -- FX-BN end
  -- CL2 begin
  LeanTests.EngineItemSwitch.run ck  -- the engine item in the tick of a tab switch
  -- CL2 end
  LeanTests.TestEntryPoints.run ck  -- every test module's run / timing is run by a gate
  let res ← r.get
  let failed := res.failed + (← LeanTests.Support.unitErrors.get)  -- the units that threw
  IO.println s!"gui stub: {res.passed} passed, {failed} failed{← notComparableNote}"
  return if failed == 0 then 0 else 1
