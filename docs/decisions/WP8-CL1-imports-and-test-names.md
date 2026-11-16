# R8-CL1: import narrowing and test renames

Round 8, the last batch, run alone on a tree no other code batch touched. Behaviour unchanged: goldens at
0 px, the terminal scenarios byte-identical, the check counts of every suite identical.

## What the toolchain offers

`lake shake` of Lean 4.35 (Lake 5.0.0) works on `module` files only (`error: lake shake only works with
modules currently`); no file of IDEiL is a `module`. The analysis is therefore the one shake does, written
as a throw-away Lean program over the build's `.olean` files (for every module: the modules that own the
constants its declarations mention, against its imports) and checked by the build, the layer check and
every suite.

## Findings and the rule applied

* The product libraries, the tests and the manual have **no import that contributes nothing**, apart from
  the umbrella modules (`Ideil.lean`, `Ideil/Engine.lean`, `Ideil/UI/State.lean`, ...), whose job is to
  import their children. The analysis reported three imports of `IdeilProofs.Support` in `proofs/` as unused;
  the proofs call its lemmas by name inside tactic blocks, which the olean analysis does not see, and
  the proofs build failed without them, so `proofs/` is not narrowed: a module of theorems keeps its imports.
* A file keeps a direct import for every module whose constants it uses. A transitively implied import is
  never dropped (that would make the file depend on another file's imports by accident), and a module is
  never added only because a deeper one is used.
* An **umbrella** (a module that only imports: `LeanTests.Support`, `Ideil.UI.State`, `Ideil.UI.Layout`,
  `Ideil.Engine`, `Ideil.Rt.Interp`) imported by a file that uses a few of its children is replaced by
  exactly those children (the umbrella's own import list, never deeper). A file that used something only
  through the narrowed umbrella gets the explicit import of that module, so every narrowing is a visible
  line and no file leans on a transitive import it never wrote.
* **Kept as they are:** the executables' roots (`Ideil`, `IdeilGui` stay imported by `Ideil.Cli`,
  `IdeilGui.Entry`, the mains: the link set of an executable keeps every module with an `initialize`);
  `IdeilGui.Palette` (a module of `export` aliases that defines no constant of its own); `import Lean` and the
  `Std` / `Lean.Data` umbrellas (replacing them by the modules used gave no smaller closure, and the files that
  use dozens of `Lean.*` modules would only gain a list); the manual's chapters (`VersoManual`, `Manual.Meta`,
  `Manual.ApiMeta`: the roles and the `#doc` syntax are not constants, so the olean does not show their
  use) and the generated `Manual.Api.*` pages (they import what they document); `ProofsCheck`'s `import Lean`.
* Executables: the transitive module set of every executable was compared before and after; what left it
  are umbrella modules and `Ideil.UI.Layout.Points` (reached only through the `Layout` umbrella by the engine
  and the feature dump, which use nothing of it).

## Test renames

The files under `LeanTests/` whose names were package or round ids (`F3Round5`, `W5ThemeMouse`, `R6A1bLogo`, ...)
carry what they test; the fix-pass files, which test one pass's findings, are named after what the pass found.
The check names (strings, with their `QA...` ids) are unchanged, so the FEATURES references (`File: name`) only
change the file part and `IDEIL_TEST_NAMES` lists stay comparable. Unchanged on purpose: `Th*`, whose prefix is the
theme feature, the `IDEIL_FX5_ONLY` / `IDEIL_FX8_ONLY` selectors of the test main, the scenario and flow files
under `tests/` (their numbers and names), and the historical records (status, night logs, plans), whose file
paths follow the renames and whose prose names stay as written.

| old | new |
|---|---|
| `B1Blueprint` | `BlueprintBuild` |
| `B3Web` | `WebCommands` |
| `B4Docs` | `MathlibDocs` |
| `B5Sorries` | `SorryTracker` |
| `B6Scratch` | `ScratchpadPanel` |
| `B7Ready` | `ReadyToProve` |
| `B8Web` | `WebTabs` |
| `B9Fresh` | `BlueprintFreshness` |
| `C1Lang` | `PerTypeLanguages` |
| `C2Markdown` | `MarkdownPreview` |
| `C3Image` | `ImageViewer` |
| `C4Split` | `SplitEditor` |
| `F12Round5` | `WebPageRegressions` |
| `F1Fixes` | `MenuTerminalRegressions` |
| `F1Round4` | `PathPromptRegressions` |
| `F2Fixes` | `QuickOpenChromeRegressions` |
| `F2Round4` | `SameFileRegressions` |
| `F3Fixes` | `ComparatorSearchRegressions` |
| `F3Round4` | `PlaceholderMenuRegressions` |
| `F3Round5` | `TabStripRegressions` |
| `F4Fixes` | `ThemeDesignerRegressions` |
| `F5Fixes` | `EditorFileRegressions` |
| `FAFixes` | `MacKeysRegressions` |
| `FRound4` | `PaletteEngineRegressions` |
| `FVFixes` | `KeySequenceRegressions` |
| `FVRound4` | `SessionFolderRegressions` |
| `FX5Links` | `SymlinkOperations` |
| `FX8` | `SymlinkScanDeleteDialogs` |
| `M1Dialogs` | `DialogsMouse` |
| `M2Mouse` | `ScrollbarsTabsMouse` |
| `M3Menus` | `MenusMouse` |
| `O1Outline` | `LeanOutline` |
| `P1PickMouse` | `QuickPickMouse` |
| `R6A1bLogo` | `WelcomeLogo` |
| `R6A3Find` | `FindAndSearch` |
| `R6A3Regex` | `RegexEngine` |
| `R6A4Resize` | `LiveResize` |
| `R6B2Helpers` | `SharedHelpers` |
| `R6B3Client` | `EngineClient` |
| `R6B5aHit` | `PixelHitPath` |
| `R6B5bVM` | `FindHelpViewModels` |
| `R6D1Help` | `HelpMenuDocsServer` |
| `R6D4Source` | `OwnSourceLinks` |
| `R6F1Fixes` | `MathTypingRegressions` |
| `R6F2Keys` | `MacAppKeys` |
| `R6F2Misc` | `ThemeSampleMarks` |
| `R6F2Web` | `WebTabLinks` |
| `R6F5Fixes` | `WebToolbarKeyRegressions` |
| `R6F6Fixes` | `ToolchainCommitRegressions` |
| `R6F6Home` | `ConfigDirectory` |
| `R6F7Resize` | `WindowResizeDrag` |
| `R6M1Math` | `MathPreviewModel` |
| `R6M2Math` | `MathRendered` |
| `R6RFixes` | `KeyChordRegressions` |
| `R6S5Resident` | `ResidentBuilds` |
| `T1Coverage` | `FeatureGaps` |
| `T1bHarness` | `GuiScriptHarness` |
| `U3Menus` | `MacMenuBar` |
| `U9Bounds` | `BoundsCommandBar` |
| `V1Pixel` | `PixelChromeBase` |
| `V2Theme` | `Dark2026Theme` |
| `V3Chrome` | `PixelChrome` |
| `V4Polish` | `VisualPolish` |
| `V5Polish` | `ChromePolish` |
| `V6Pages` | `CellPagesPixel` |
| `V7Polish` | `InteractionLeftovers` |
| `W1Welcome` | `WelcomeTab` |
| `W2Session` | `SessionRestore` |
| `W3Mru` | `CommandMru` |
| `W5ThemeMouse` | `ThemeDesignerMouse` |
