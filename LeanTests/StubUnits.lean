/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Units
import LeanTests.AttrMath
import LeanTests.AutoBlueprintUi
import LeanTests.B1Blueprint
import LeanTests.B3Web
import LeanTests.B4Docs
import LeanTests.B5Sorries
import LeanTests.B6Scratch
import LeanTests.B7Ready
import LeanTests.B8Web
import LeanTests.B9Fresh
import LeanTests.BannerSlots
import LeanTests.Books
import LeanTests.BufferSplit
import LeanTests.BuildVerify
import LeanTests.C1Lang
import LeanTests.C2Markdown
import LeanTests.C3Image
import LeanTests.C4Split
import LeanTests.CellLayout
import LeanTests.CheckedWords
import LeanTests.CodeSiteStatements
import LeanTests.CodeSiteUi
import LeanTests.DialogLayout
import LeanTests.DocsBooks
import LeanTests.DocsButton
import LeanTests.EditDiff
import LeanTests.EngineItemSwitch
import LeanTests.EngineStartMessages
import LeanTests.F12Round5
import LeanTests.F1Fixes
import LeanTests.F1Round4
import LeanTests.F2Fixes
import LeanTests.F2Round4
import LeanTests.F3Fixes
import LeanTests.F3Round4
import LeanTests.F3Round5
import LeanTests.F4Fixes
import LeanTests.F5Fixes
import LeanTests.FAFixes
import LeanTests.FRound4
import LeanTests.FVFixes
import LeanTests.FVRound4
import LeanTests.FX5Links
import LeanTests.FX8
import LeanTests.FarJump
import LeanTests.FileIconsDrawn
import LeanTests.FindLarge
import LeanTests.FindReferences
import LeanTests.FolderArg
import LeanTests.FollowAppearance
import LeanTests.FramePace
import LeanTests.FrameTrace
import LeanTests.GlyphWarm
import LeanTests.GoalTiming
import LeanTests.GoalsWhileChecking
import LeanTests.GuiFeatures
import LeanTests.GuiFlowHarness
import LeanTests.HiddenBarSignals
import LeanTests.HostileFolder
import LeanTests.HotExit
import LeanTests.IdleFrames
import LeanTests.ImageSource
import LeanTests.InvisibleChars
import LeanTests.JobStart
import LeanTests.JsonNesting
import LeanTests.LargeFileChrome
import LeanTests.Library
import LeanTests.LibraryPointer
import LeanTests.ListSliders
import LeanTests.LocalHardening
import LeanTests.LongLine
import LeanTests.M1Dialogs
import LeanTests.M2Mouse
import LeanTests.M3Menus
import LeanTests.MathCost
import LeanTests.MathEdges
import LeanTests.MessageCaret
import LeanTests.NoSettingsFolder
import LeanTests.O1Outline
import LeanTests.OutlineHelpScratch
import LeanTests.OutlineSash
import LeanTests.P1PickMouse
import LeanTests.PaneMath
import LeanTests.PaneScroll
import LeanTests.PanelOverflow
import LeanTests.ParityHarness
import LeanTests.PendingFrames
import LeanTests.PixelScroll
import LeanTests.PointLayout
import LeanTests.ProcSample
import LeanTests.ProductBuild
import LeanTests.PxEmbed
import LeanTests.QuitFromDialog
import LeanTests.R6A1bLogo
import LeanTests.R6A3Find
import LeanTests.R6A3Regex
import LeanTests.R6A4Resize
import LeanTests.R6B2Helpers
import LeanTests.R6B5aHit
import LeanTests.R6B5bVM
import LeanTests.R6D1Help
import LeanTests.R6D4Source
import LeanTests.R6F1Fixes
import LeanTests.R6F2Keys
import LeanTests.R6F2Misc
import LeanTests.R6F2Web
import LeanTests.R6F5Fixes
import LeanTests.R6F6Fixes
import LeanTests.R6F6Home
import LeanTests.R6F7Resize
import LeanTests.R6M1Math
import LeanTests.R6M2Math
import LeanTests.R6RFixes
import LeanTests.R6S5Resident
import LeanTests.RepoHardening
import LeanTests.ResizeMonotonic
import LeanTests.ResizeScroll
import LeanTests.Scaffold
import LeanTests.ScrollbarPoints
import LeanTests.SearchOnType
import LeanTests.SearchScale
import LeanTests.ServeHardening
import LeanTests.ServePolicy
import LeanTests.SessionPoints
import LeanTests.SettingsFiles
import LeanTests.SiteGenerator
import LeanTests.SmartCase
import LeanTests.SmoothScroll
import LeanTests.SplitView
import LeanTests.StatusBarHidden
import LeanTests.StayRestricted
import LeanTests.StringSequences
import LeanTests.SubPoint
import LeanTests.SymbolTiming
import LeanTests.T1Coverage
import LeanTests.T1bHarness
import LeanTests.TabCheckStates
import LeanTests.TargetsFile
import LeanTests.TermToolchain
import LeanTests.TestEntryPoints
import LeanTests.TexBackend
import LeanTests.TexMacros
import LeanTests.ThBudget
import LeanTests.ThCheck
import LeanTests.ThColor
import LeanTests.ThCompose
import LeanTests.ThDesigner
import LeanTests.ThDraw
import LeanTests.ThFile
import LeanTests.ThFixes
import LeanTests.ThHeader
import LeanTests.ThImport
import LeanTests.ThPair
import LeanTests.ThPixel
import LeanTests.ThProv
import LeanTests.ThRecipe
import LeanTests.ThRecipeJobs
import LeanTests.ThScenes
import LeanTests.ThTermColors
import LeanTests.TreeWalks
import LeanTests.TrustFixes
import LeanTests.TrustPrompt
import LeanTests.TrustRecords
import LeanTests.U3Menus
import LeanTests.U9Bounds
import LeanTests.UndoSteps
import LeanTests.UnsavedWork
import LeanTests.UserFileOpen
import LeanTests.V1Pixel
import LeanTests.V2Theme
import LeanTests.V3Chrome
import LeanTests.V4Polish
import LeanTests.V5Polish
import LeanTests.V6Pages
import LeanTests.V7Polish
import LeanTests.VerdictCurrency
import LeanTests.VerdictOracle
import LeanTests.ViewConsistency
import LeanTests.VisibleDefects
import LeanTests.W1Welcome
import LeanTests.W2Session
import LeanTests.W3Mru
import LeanTests.W5ThemeMouse
import LeanTests.WebGate
import LeanTests.WebJumpTrust
import LeanTests.WebLinkSource
import LeanTests.WebSlimRow
import LeanTests.Wheel
import LeanTests.WorkspaceSymbols
import LeanTests.WorkspaceTrust

/-!
# The stub suite's units

The test units of `ideil-gui-test` (`LeanTests/Gui.lean`'s `main` runs `all`). Each line `f … ck` or
`f … r` below is one unit (`LeanTests/Support/Units.lean`): a new test module adds its line here,
anywhere in the list, and runs `python3 -I scripts/gen-registry.py`, which writes the imports
above. The file is merged with git's `union` driver, so two branches that each add a unit merge
without a conflict; `python3 -I scripts/gen-registry.py --check` (a static check) fails on a unit
listed twice or an import out of step.
-/

namespace LeanTests.StubUnits

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Result Check)

-- one `do` block of every module's run: deeper than the default limit
set_option maxRecDepth 1024 in
/-- Run the stub suite's units with the result counter `r` and the check callback `ck`;
`coreChecks` is the suite's own unit, the checks of `LeanTests/Gui.lean`. -/
def all (r : IO.Ref Result) (ck : Check) (coreChecks : IO.Ref Result → IO Unit) :
    IO Unit := units% do
  coreChecks r  -- the checks of `LeanTests/Gui.lean`
  GuiFeatures.run ck  -- GUI layer checks (LeanTests/GuiFeatures.lean)
  FAFixes.run ck  -- fix pass (LeanTests/FAFixes.lean)
  U3Menus.run ck  -- macOS menu bar (LeanTests/U3Menus.lean)
  F1Fixes.run ck  -- fix pass (LeanTests/F1Fixes.lean)
  U9Bounds.run ck  -- boundaries, command bar, UI config (LeanTests/U9Bounds.lean)
  F2Fixes.run ck  -- fix pass (LeanTests/F2Fixes.lean)
  F3Fixes.run ck  -- fix pass (LeanTests/F3Fixes.lean)
  F4Fixes.run ck  -- fix pass (LeanTests/F4Fixes.lean)
  F5Fixes.run ck  -- final fix round (LeanTests/F5Fixes.lean)
  FVFixes.run ck  -- fix pass for the end-of-round verification (LeanTests/FVFixes.lean)
  P1PickMouse.run ck  -- the quick pick and the mouse (LeanTests/P1PickMouse.lean)
  W1Welcome.run ck  -- the Welcome tab, Open Folder / File / Recent, the workspace switch
  C3Image.run ck  -- the image viewer (LeanTests/C3Image.lean)
  C1Lang.run ck  -- per-type languages (LeanTests/C1Lang.lean)
  W3Mru.run ck  -- recently used commands in the palette (LeanTests/W3Mru.lean)
  C2Markdown.run ck  -- the Markdown preview and hover markdown (LeanTests/C2Markdown.lean)
  C4Split.run ck  -- the split editor (LeanTests/C4Split.lean)
  W2Session.run ck  -- session restore per project (LeanTests/W2Session.lean)
  W5ThemeMouse.run ck  -- mouse control on the colour theme page (LeanTests/W5ThemeMouse.lean)
  F1Round4.run ck  -- the QA fixes (LeanTests/F1Round4.lean)
  F2Round4.run ck  -- the QA fixes (LeanTests/F2Round4.lean)
  F3Round4.run ck  -- the QA fixes (LeanTests/F3Round4.lean)
  FRound4.run ck  -- the Q fixes (LeanTests/FRound4.lean)
  FVRound4.run ck  -- the V fixes (LeanTests/FVRound4.lean)
  B3Web.run ck  -- the web window (LeanTests/B3Web.lean)
  B8Web.run ck  -- web tabs, jumps, Reveal, the site server (LeanTests/B8Web.lean)
  V1Pixel.run ck  -- pixel chrome foundation (LeanTests/V1Pixel.lean)
  V1Pixel.timing ck
  V3Chrome.run ck  -- the chrome rebuild (LeanTests/V3Chrome.lean)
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
  V2Theme.run ck  -- Dark 2026 (LeanTests/V2Theme.lean)
  -- blueprint build / serve / cancel, the panel button row (LeanTests/B1Blueprint.lean)
  B1Blueprint.run ck
  B4Docs.run ck  -- Mathlib docs lookup (LeanTests/B4Docs.lean)
  B6Scratch.run ck  -- the scratchpad (LeanTests/B6Scratch.lean)
  Books.run ck  -- Open in Scratchpad from a book's code block (LeanTests/Books.lean)
  M1Dialogs.run ck  -- dialogs, popups, find bar (LeanTests/M1Dialogs.lean)
  M2Mouse.run ck  -- scrollbars, gutter, status, tabs, panel, tree (LeanTests/M2Mouse.lean)
  M3Menus.run ck  -- menus everywhere (LeanTests/M3Menus.lean)
  B5Sorries.run ck  -- the sorry tracker (LeanTests/B5Sorries.lean; the work queue went with B7)
  -- Ready to Prove, the manifest fallback, nothing left of the reader (LeanTests/B7Ready.lean)
  B7Ready.run ck
  B9Fresh.run ck  -- blueprint freshness (LeanTests/B9Fresh.lean)
  B9Fresh.realTiming ck  -- a timing unit: the real projects, when there
  O1Outline.run ck  -- the Lean outline everywhere (LeanTests/O1Outline.lean)
  O1Outline.timing ck  -- a timing unit
  T1Coverage.run ck  -- the feature matrix's gap tests (LeanTests/T1Coverage.lean)
  F12Round5.run ck  -- the QA fixes (LeanTests/F12Round5.lean)
  F3Round5.run ck  -- the QA fixes (LeanTests/F3Round5.lean)
  R6M1Math.run ck  -- the inline math preview's model (LeanTests/R6M1Math.lean)
  R6M1Math.timing ck  -- a timing unit: the timing stage runs it
  R6M2Math.run ck  -- rendered math (LeanTests/R6M2Math.lean)
  R6M2Math.timing ck  -- a timing unit
  -- a timing unit: a 500,001-line file against a 5,001-line one, its keystrokes and far jumps
  FarJump.timingWithKeys ck
  -- a timing unit: a 500,001-line file of declarations with the chrome on, by the caret's line
  LargeFileChrome.run ck
  LargeFileChrome.timing ck
  FindLarge.run ck
  FindLarge.timing ck  -- a timing unit: keys into the find bar over 500,001 lines
  R6S5Resident.run ck  -- resident blueprint builds (LeanTests/R6S5Resident.lean)
  T1bHarness.run ck  -- the scripted-GUI assertion harness (LeanTests/T1bHarness.lean)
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
  ServeHardening.run ck  -- who may read through the site server (LeanTests/ServeHardening.lean)
  ServePolicy.run ck  -- the content policy of every response of the site server
  RepoHardening.run ck  -- an opened folder's git config, toolchain name, .gitignore
  RepoHardening.globTiming ck  -- a timing unit: the pathological glob
  LeanTests.WebGate.run ck  -- what a web page may make IDEiL do; the toolbar's location
  LocalHardening.run ck  -- a child's long line, an LSP header, controls, recovery copies, the build
  LocalHardening.lineTiming ck  -- a timing unit: a 15 MiB line
  LeanTests.HotExit.run ck  -- durable recovery copies, the restore at start, quit without a prompt
  LeanTests.UnsavedWork.run ck  -- quit asks about tabs without a copy; dirty deletes ask
  LeanTests.WorkspaceTrust.run ck  -- what an opened folder may make IDEiL run (workspace trust)
  LeanTests.TrustPrompt.run ck  -- the trust prompt and the restricted-mode banner
  LeanTests.InvisibleChars.run ck  -- bidirectional and invisible characters shown, Problems row
  LeanTests.ProductBuild.run ck  -- the product honours no test hook; the test build does
  LeanTests.TreeWalks.run ck  -- one set of rules for every tree walk; .git never reached
  LeanTests.TrustRecords.run ck  -- trust records as agreed, git's subject, the terminal title
  LeanTests.TrustFixes.run ck  -- the banner's colours, the close request, Stop Trusting, names
  QuitFromDialog.run ck  -- the quit key while a dialog is open quits
  GuiFlowHarness.run ck  -- the flows' harness: target offsets, a quit step with a dialog open
  R6B2Helpers.run ck  -- the shared production helpers
  R6F6Home.run ck  -- one settings directory for every per-user file
  R6F6Fixes.run ck  -- the second QA pass's fixes
  R6F7Resize.run ck  -- window resizing
  R6F7Resize.fillTiming ck  -- a timing unit
  R6RFixes.run ck  -- the final regression's fixes
  R6B5aHit.run ck  -- the hit path and the frame, pinned over a matrix of states
  R6B5bVM.run ck  -- the find bar's and the key reference's view models
  FrameTraceTests.run ck  -- the frame trace's lines
  ResizeScroll.run ck  -- the editor's scroll kept on a resize
  FindReferences.run ck  -- references wait for the checked file; the other built modules
  WheelTests.run ck  -- one size-aware wheel path for every surface
  SplitViewTests.run ck  -- VS Code's split-view layout, its properties
  PointLayout.run ck  -- the GUI's point-first layout: resizes, sashes, the derived cells
  LeanTests.SubPoint.run ck  -- the sub-point chrome ops and `ChromeOp.translate`
  PxEmbed.run ck  -- composed frames embedded in the composed frame
  PixelScroll.run ck  -- pixel scrolling in the editor
  PaneScroll.run ck  -- pixel scrolling in the panes, the lists and the other tab kinds
  SmoothScrollTests.run ck  -- FE17: the smooth-scrolling setting and its eases
  ViewConsistency.run ck  -- FX-FE2: a changed view drawn in its normal form, presses on it
  TargetsFile.run ck  -- the named-targets file: written for a scripted run only
  IdleFrames.run ck  -- an idle window: a background frame showing what is shown is not drawn
  LongLine.run ck  -- very long lines: what is drawn and done past the render limit
  BufferSplit.run ck  -- the buffer's line cut on ASCII and other lines: the edits, the work
  UndoSteps.run ck  -- the undo history of changes: against the snapshots it replaced, the cost
  GlyphWarm.run ck  -- the editor's common glyphs rasterised once after the first frame
  LongLine.timing ck  -- very long lines: each frame kind within the budget (a timing unit)
  JobStart.timing ck  -- a job's starting frame does not do its work (a timing unit)
  OutlineHelpScratch.run ck  -- FE18: the outline, the key reference, the scratchpad by points
  CellLayoutTests.run ck  -- the terminal's layout on the split views, in cells
  SessionPoints.run ck  -- sessions in points: the old form, the split's ratio
  SearchScaleTests.run ck  -- search box and pickers at scale
  SearchOnTypeTests.run ck  -- Find in Files searches 300 ms after the last key
  FramePace.run ck  -- the frame loop's pace decision and its event poll
  ParityHarness.run ck  -- the parity runner's script step and probe
  AttrMath.run ck  -- comments inside attributes: colour and the math preview
  LeanTests.TexBackend.run ck  -- the math preview drawn by LeAnTeX
  LeanTests.PaneMath.run ck  -- formulas in hovers and the infoview, the panes' layout cache
  LeanTests.PaneMath.scrollTiming ck  -- a timing unit: a scrolled frame's cost and the length
  LeanTests.MathEdges.run ck  -- the math preview at its edges (the TeX QA pass's findings)
  LeanTests.MathCost.run ck  -- what looking at a formula may cost
  DocsButton.run ck  -- the activity bar's Documentation item
  LeanTests.AutoBlueprintUi.run ck  -- Blueprint: Extract from Code
  LeanTests.CodeSiteUi.run ck  -- the generated blueprint site
  LeanTests.Scaffold.run ck  -- Blueprint: Create from Code
  LeanTests.CheckedWords.run ck  -- what each mark says was checked: labels, audit, help link
  LeanTests.SiteGenerator.run ck  -- the generator IDEiL runs and the Graphviz clause
  LeanTests.Library.run ck  -- the Library: catalogue, page, Get / Update / Remove, trust on Get
  LeanTests.Library.cancelTiming ck  -- a timing unit: Cancel's latency
  LeanTests.DocsBooks.run ck  -- the bundled books in Help: Documentation and the Library
  LeanTests.FX5Links.run ck  -- symbolic links in removal, the Trash fallback and the tree walks
  LeanTests.FX8.run ck  -- links in the workspace scan, shown names, delete dialogs
  LeanTests.GoalTiming.run ck  -- when the infoview asks for the goals after cursor moves
  LeanTests.GoalsWhileChecking.runAll ck  -- goals while the file is checked
  LeanTests.TermToolchain.run ck  -- the toolchain the terminal panel's lean and lake find
  LeanTests.FollowAppearance.run ck  -- Follow macOS Appearance kept across launches
  LeanTests.StayRestricted.reducer ck  -- a remembered Stay restricted: the prompt and Manage Trust
  LeanTests.StayRestricted.disk ck  -- a remembered Stay restricted: the file, tampered files
  ThColor.run ck  -- the colour core: OKLab, gamut mapping, WCAG contrast, the solver
  ThRecipe.run ck  -- theme rules and recipes: derive, Fit, the #@ lines, the IDEiL presets
  ThFile.run ck  -- the recipe in theme.conf: reader, writer, hostile #@ lines
  ThScenes.run ck  -- the theme designer's sample scenes
  ThProv.runAll ck  -- paint provenance: guards, codes and the quick presets' probes
  ThProv.runTiming ck  -- a timing unit (IDEIL_TH_NO_TIMING=1 leaves it out)
  LeanTests.WebJumpTrust.run ck  -- jumps out of web tabs into files, trusted and restricted
  LeanTests.WebLinkSource.run ck  -- where a page comes from: its links, Open in Scratchpad, schemes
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
  LeanTests.CodeSiteStatements.run ck  -- generated sites' statements; declarations after a rebuild
  ThImport.run ck  -- VS Code colour theme import and export, the import preview
  ThHeader.run ck  -- the designer's header at every width, Filter, Contrast, exactness
  ThBudget.timing ck  -- a timing unit: the designer's budgets at both window sizes
  ThFixes.run ck  -- the designer's fixes: undo, filter, reach, controls, contrast, import, jobs
  ThFixes.shellTiming ck  -- a timing unit: the slow keys through the shell
  WorkspaceSymbols.run ck  -- Go to Symbol in Workspace: the index, the picker, the bridge
  WorkspaceSymbols.timing ck  -- a timing unit: ranking an answer on the main thread
  LeanTests.SmartCase.run ck  -- smart case and the capitals outside ASCII
  LeanTests.SymbolTiming.run ck  -- when Go to Symbol in Workspace asks and shows
  BuildVerifyTests.run ck  -- Help: Verify This Build: the command, the dialog, the check
  LeanTests.MessageCaret.run ck  -- the message and the caret drawn once
  LeanTests.EngineStartMessages.run ck  -- what an engine says while it starts
  LeanTests.NoSettingsFolder.run ck  -- a launch without a settings folder
  -- string control sequences in the input are never keys
  LeanTests.StringSequences.run ck
  LeanTests.SettingsFiles.run ck  -- the settings folder's bounded reader and safe writer
  -- theme files and terminal input end; the pointer over the Library page
  LeanTests.LibraryPointer.run ck
  LeanTests.VisibleDefects.run ck  -- small visible defects: presses, outlines, scroll bars, marks
  LeanTests.StatusBarHidden.run ck  -- the status bar hidden by default; the tabs' check state
  LeanTests.OutlineSash.run ck  -- the OUTLINE section at any height: its sash in points
  LeanTests.ResizeMonotonic.run ck  -- pane edges stay or follow the window's bottom by points
  LeanTests.PanelOverflow.run ck  -- the panel's overflow menu for the tabs that do not fit
  LeanTests.WebSlimRow.run ck  -- the slim row of IDEiL's own sites; external pages keep the address
  LeanTests.MathEdges.noDrops ck  -- no frame of the run dropped an op from the op store
  LeanTests.JsonNesting.run ck  -- IDEiL's nesting cap on the JSON it reads from a project
  LeanTests.FolderArg.run ck  -- the folder argument as DIR/, DIR/., ./DIR: the same keys
  ScrollbarPoints.run ck  -- scroll bars by points; presses against what is drawn
  LeanTests.ListSliders.run ck  -- one list slider model: quick pick, Library page, designer list
  LeanTests.DialogLayout.run ck  -- every pixel dialog's body wrapped whole, at both window sizes
  LeanTests.EngineItemSwitch.run ck  -- the engine item in the tick of a tab switch
  LeanTests.BannerSlots.run ck  -- the restricted-mode banner reads an imported theme's banner keys
  LeanTests.TestEntryPoints.run ck  -- every test module's run / timing is run by a gate
  LeanTests.ImageSource.run ck  -- the source line of images PILean generated
  LeanTests.UserFileOpen.run ck  -- opening FIFOs, devices, link loops, huge files
  PendingFrames.run ck  -- a frame pending work asks for is drawn, also when idle
  LeanTests.HiddenBarSignals.run ck  -- a search's end and a stale site, with the bar hidden
  LeanTests.ProcSample.run ck  -- a gone worker sampled without ps; a session's tree ended
  EditDiff.run ck  -- the editor against a model of its text (differential)
  TexMacrosTest.run ck  -- a project's TeX macros in the editor's formulas
  LeanTests.TabCheckStates.run ck  -- every engine, kernel and check state of a tab
  LeanTests.FileIconsDrawn.run ck  -- drawn file icons: the mapping, the op, the setting, the store
  LeanTests.VerdictCurrency.run ck  -- a positive mark only for a current verdict
  LeanTests.VerdictOracle.run ck  -- a positive mark against ground truth, through the real loop
  LeanTests.HostileFolder.run ck  -- links in a hostile folder never lead its readers out

end LeanTests.StubUnits
