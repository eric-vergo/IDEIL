/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ContextMenu
import Ideil.UI.Dialog
import Ideil.UI.MathImg
import Ideil.UI.QuickPick
import Ideil.UI.Scratch
import Ideil.UI.State.Doc
import Ideil.UI.Terminal
import Ideil.UI.UiText

/-!
# Editor state record

The `State` record the reducer transforms, and the small records and modes it holds: `Mode`,
`Drag`, `SidebarState`, `Popup`, `Overlay`, `WebState`, `SiteOpen`, `SiteState`, `TreeOp`,
`SorryState`. The documents, groups, navigation and blueprint types it holds come from the sibling
modules it imports; the accessors and updates per subsystem are in the modules that import it.
-/

namespace Ideil.UI

open Ideil.Core

inductive Mode where
  | normal
  /-- Ctrl-Q pressed with unsaved changes; waiting for a second Ctrl-Q or Esc. -/
  | confirmQuit
  | help
  /-- Ctrl-W on a dirty tab `i`: a second Ctrl-W closes it, Esc cancels (WP2-C). -/
  | confirmClose (i : Nat)
deriving Repr, BEq, Inhabited

/-- A mouse drag in progress (press on a border, motion, release). -/
inductive Drag where
  | sidebarBorder | infoBorder | panelHeader
  /-- Text selection with the left button (WP2-C). -/
  | select
  /-- Round 4 C4: the split editor's border; tab `i` of the focused group being dragged. -/
  | splitBorder | tab (i : Nat)
  /-- Round 4 M2: a scrollbar thumb being dragged (`State.sbGrab?` holds the grab offset). -/
  | scrollbar (p : Layout.ScrollPane)
deriving Repr, BEq, Inhabited

/-- File-tree sidebar (placeholder until P6 fills it). -/
structure SidebarState where
  scroll : Nat := 0
  sel : Nat := 0
deriving Repr, BEq, Inhabited

/-- A list or text anchored at a buffer position (completion list, hover text). -/
structure Popup where
  anchor : Pos
  lines : Array String
  sel : Option Nat := none
  width : Nat
deriving Repr, BEq, Inhabited

inductive Overlay where
  /-- Round 4 M1: the shared dialog (`Ideil/UI/Dialog.lean`, `Ideil/UI/RunDialog.lean`). -/
  | prompt (d : Dialog)
  | popup (p : Popup)
  /-- Palette, quick open, outline, go to line, input prompts (WP2-P1). -/
  | quickPick (q : QuickPickState)
  /-- WP3-U2: a right-click / Shift-F10 menu (`Ideil/UI/RunMenu.lean`). -/
  | contextMenu (m : ContextMenu)
deriving Repr, BEq, Inhabited

/-- Round 4 B3: Open URL in Web View's state (the round-4 window is gone since round 5 B8: pages
open in web tabs, `State.webTabs`). -/
structure WebState where
  /-- The UI config's `webFrame` (the round-4 window's frame), kept as read so it is written back. -/
  frame? : Option (Nat × Nat × Nat × Nat) := none
  /-- `IDEIL_WEB_TEST_URL` (tests only): what Open URL in Web View's prompt starts with. -/
  testUrl : String := ""
  -- A3 begin
  /-- Round 6 A3: `IDEIL_WEB_EXTERNAL=tab` (a test hook): a link to another site loads in the tab
  instead of the system browser. -/
  externalInTab : Bool := false
  -- A3 end
deriving Repr, BEq, Inhabited

/-- Round 5 B8: what a blueprint open waits for (the build, then the site server). -/
structure SiteOpen where
  /-- Open in the browser instead of a web tab. -/
  browser : Bool := false
  /-- The node to show: (page relative to the site, anchor). -/
  reveal? : Option (String × String) := none
  /-- `AppJob.serveSite` was sent. -/
  serveAsked : Bool := false
  /-- Build and Serve: serve only, open nothing. -/
  serveOnly : Bool := false
deriving Repr, BEq, Inhabited

/-- Round 5 B8: the in-process site server (`Project.Serve`, `AppMsg.siteServed`). -/
structure SiteState where
  /-- The directory served and its URL. -/
  dir : String := ""
  url? : Option String := none
  pending? : Option SiteOpen := none
deriving Repr, BEq, Inhabited

/-- Round 4 M2: a tree operation that asks for a name first (`Explorer: New File… / New Folder… /
Rename…`): what it is and the directory (new) or the path (rename) it acts on. -/
inductive TreeOpKind | newFile | newFolder | rename
deriving Repr, BEq, Inhabited

structure TreeOp where
  kind : TreeOpKind
  path : System.FilePath
deriving Repr, BEq, Inhabited
-- B5 begin
/-- Round 4 B5: the sorry tracker (`Ideil/UI/Sorries.lean`, `Ideil/UI/RunSorries.lean`). -/
structure SorryState where
  /-- The rows shown (disk hits merged with the open buffers; `Sorries.mergeSorries`). -/
  rows : Array AuditRow := #[]
  /-- A scan answered at least once (the status item shows `? 0 sorries` only then). -/
  scanned : Bool := false
  /-- A scan job is in flight. -/
  pending : Bool := false
  /-- The tracker was opened: saves and F5 re-scan, the rows follow the buffers. -/
  wanted : Bool := false
  /-- The last scan's disk hits (merged again with the buffers on every save). -/
  disk : Array SorryHit := #[]
  /-- The root the disk hits are for. -/
  root : String := ""
deriving Repr, Inhabited

-- B5 end

structure State where
  /-- Open documents. Invariant: nonempty (closing the last tab leaves an untitled one). -/
  docs : Array EditorDoc := #[{}]
  active : Nat := 0
  /-- Terminal size; the reducer needs it for paging and scrolling. -/
  cols : Nat := 80
  rows : Nat := 24
  mode : Mode := .normal
  /-- Transient message for the message line (overrides the diagnostic). -/
  message : String := ""
  /-- Pane visibility and sizes (the goals pane is `prefs.infoview`). -/
  prefs : LayoutPrefs := {}
  /-- Which pane gets the keys. -/
  focus : Focus := .editor
  /-- An open prompt or popup; captures the keys. -/
  overlay : Option Overlay := none
  /-- First row of the infoview body shown. -/
  infoScroll : Nat := 0
  sidebar : SidebarState := {}
  drag : Option Drag := none
  theme : Theme := Theme.dark
  engineLabel : String := "engine: off"
  kernelLabel : String := "kernel: -"
  checkLabel : String := "check: -"
  /-- Bottom build pane (WP-05). -/
  build : BuildPanel := {}
  /-- Internal clipboard: the fallback for Ctrl-V when the platform has none (TUI). -/
  clipboard : String := ""
  /-- Shell clock (`Event.tick`), in ms. -/
  nowMs : Nat := 0
  -- P1 (WP2-P1: commands, key map, quick pick) ------------------------------------------
  /-- A pending chord prefix (`Ctrl-K`); cleared by the next key. -/
  chord? : Option Ideil.Term.Key := none
  /-- First row of the key reference (`Mode.help`) shown. -/
  helpScroll : Nat := 0
  -- end P1 --------------------------------------------------------------------------------
  -- P4 (WP2-P4: find bar, panel tabs, diagnostics navigation, nav stack) -----------------
  /-- The find / replace bar, when open (`Ideil/UI/Find.lean`). -/
  find? : Option FindState := none
  /-- The last query, for F3 with the bar closed and for the next Ctrl-F. -/
  findLast : String := ""
  /-- Bottom panel tabs and their selections (`Ideil/UI/Panel.lean`; `build` keeps the
  output, the visibility and the height). -/
  panel : PanelState := {}
  /-- Back / forward (`Ideil/UI/Nav.lean`). -/
  nav : NavStack := {}
  /-- The diagnostic F8 / Shift-F8 last went to (cursor there, index): equal starts in order. -/
  diagLast : Option (Pos × Nat) := none
  -- end P4 --------------------------------------------------------------------------------
  -- P2 begin
  /-- Unicode abbreviations on (`toggleAbbrev`, "Toggle unicode abbreviations"). -/
  abbrevEnabled : Bool := true
  -- P2 end
  -- P6 begin (WP2-P6: file tree sidebar, quick open, recent files)
  /-- The sidebar's file tree (`Ideil/UI/FileTree.lean`); its width is `prefs.sidebarWidth`. -/
  tree : FileTree := {}
  /-- Workspace scan for quick open: paths relative to `tree.root` (`none`: not scanned). -/
  scan : Option (Array String) := none
  /-- The scan stopped at its cap (20 000 files). -/
  scanTruncated : Bool := false
  scanPending : Bool := false
  /-- Recently opened files, newest first (absolute; `~/.config/ideil/recent`). -/
  recent : Array System.FilePath := #[]
  -- P6 end
  -- P7 begin (WP2-P7: engine-backed navigation; `Ideil/UI/RunNav.lean`)
  /-- The latest navigation request (the bridge starts each id once). -/
  navReq? : Option NavRequest := none
  navNextId : Nat := 1
  /-- Answers waiting for the next `.tick`. -/
  navInbox : Array NavAnswer := #[]
  /-- The hover box, when shown. -/
  hover? : Option HoverState := none
  /-- The completion popup, when shown. -/
  completion? : Option CompletionState := none
  /-- A completion request in flight: its id and the component start it completes. -/
  completionPending? : Option (Nat × Pos) := none
  /-- The text of the quick-pick input just accepted (rename's new name). -/
  pickAccepted? : Option String := none
  /-- GUI: where the mouse rests (col, row, since ms) and whether its hover was asked. -/
  mouseRest? : Option (Nat × Nat × Nat) := none
  mouseHoverAsked : Bool := false
  -- P7 end
  /-- F1b (QA5-10, QA5-13): running in the GUI shell (`IdeilGui/Loop.lean` sets it): the palette
  and the find bar show the GUI's keys, GUI-only commands are listed. -/
  isGui : Bool := false
  /-- WP3-U9: the UI config file is in use (`IDEIL_CONFIG` not `off`); what it holds (last read
  or saved); a change waiting for its debounced save (the config and when it was seen, ms). -/
  configOn : Bool := false
  configSaved : UIConfig := {}
  configPending? : Option (UIConfig × Nat) := none
  /-- F-4 (QA6-408): the infoview is shown because it opened by itself (first goals), not by
  the user: the UI config keeps the user's last choice. -/
  infoAuto : Bool := false
  /-- F1b (QA5-08): the last command was a jump (go to definition / line / problem / symbol,
  back / forward): `ensureVisible` centres the cursor line when it is off screen. Cleared by
  the next key or mouse event. -/
  centerJump : Bool := false
  -- WP3-U10a (data-driven theme; `Ideil/UI/RunTheme.lean`) ---------------------------------
  /-- The theme as data; `theme` is `Theme.ofSpec themeSpec caps` (`State.setTheme`). -/
  themeSpec : ThemeSpec := ThemeSpec.darkPlus
  /-- Colour depth of the shell (`App.run` detects it; the GUI is truecolour). -/
  caps : Ideil.Term.Ansi.Caps := {}
  /-- The theme file's spec, when one was read (the "Custom (theme.conf)" entry). -/
  themeCustom? : Option ThemeSpec := none
  /-- The start theme from `IDEIL_THEME` / the file; `none` = the shell's built-in Dark+. -/
  themeStart? : Option ThemeSpec := none
  -- end WP3-U10a ----------------------------------------------------------------------------
  /-- WP3-T3: the terminal panel (`Ideil/UI/Terminal.lean`, reducer `RunTerminal.lean`). -/
  term : TerminalState := {}
  /-- WP3-U4: the error lens (first line of a line's most severe diagnostic after its text);
  `IDEIL_ERROR_LENS=off` starts with it off, "View: Toggle Error Lens" flips it. -/
  errorLens : Bool := true
  /-- E2b: where the box of the pending infoview goal hover hangs: infoview row (`render`
  indexing) and cell column in the pane. -/
  goalHoverAnchor? : Option (Nat × Nat) := none
  /-- WP3-U6: git marks (`Ideil/UI/Git.lean`, reducer `RunGit.lean`). -/
  git : GitState := {}
  -- WP3-U7 (diff view and Comparator audit; `Ideil/UI/RunDiff.lean`) ---------------------------
  /-- "Compare: Active File with…" is choosing the other file: the active file's path. -/
  compareFrom? : Option System.FilePath := none
  /-- A Comparator audit collecting the declarations of both files. -/
  comparator? : Option ComparatorRun := none
  /-- Audit answers per file and text version. -/
  auditCache : Array AuditCacheEntry := #[]
  -- end WP3-U7 ------------------------------------------------------------------------------
  /-- E3: the largest navigation answer id handled (the auto code-action request waits for
  the slot: it never replaces a request that has not been answered yet), and the latest
  request id with the time it was first seen (a request without an answer frees the slot
  after `CodeActions.slotTimeoutMs`). -/
  navAnswered : Nat := 0
  navSeenAt : Nat × Nat := (0, 0)
  /-- WP3-U8: the sidebar's OUTLINE section is unfolded (`prefs.chrome.outlineSection`). -/
  outlineOpen : Bool := true
  /-- Round 5 F-3 (QA8-313): a single press on this file's Explorer row opened it: when it arrives the
  keyboard focus stays in the tree (VS Code), so F2 renames the file and the arrows move in the tree. -/
  treeFocusFor : Option System.FilePath := none
  /-- Round 5 F-3 (QA8-319): Explorer deletes go to the Trash (`Project.Tree.trashAvailable`). -/
  trashOn : Bool := false
  /-- WP3-U8: the panel's height before `⤢` maximised it. -/
  panelRowsPrev : Option (Option Nat) := none
  /-- Round 4 C1: the "project config changed" notice was shown (once per session). -/
  projectConfigNoticed : Bool := false
  /-- WP4-W1: recently opened workspace folders, newest first (`~/.config/ideil/projects`). -/
  recentProjects : Array System.FilePath := #[]
  /-- WP4-W1: what the open path prompt picks (`acceptPathPick` reads it). -/
  pathPickKind : PickKind := .folder
  /-- Final fix round (QA7-404): `$HOME` at launch, for a `~` typed in the path prompt (`""`: none). -/
  homeDir : System.FilePath := ""
  -- Round 4 W3 (palette MRU; `Ideil/UI/RunMru.lean`) -----------------------------------------
  /-- The recently used command keys (`Command.key`), newest first, at most 10. -/
  commandMru : Array String := #[]
  /-- The MRU is persisted (`~/.config/ideil/commands` in use; off in the tests). -/
  mruOn : Bool := false
  -- Round 4 C4 (split editor; `Ideil/UI/RunSplit.lean`) ---------------------------------------
  /-- The editor group that is not focused (`focusGroup` swaps it with `docs`/`active`). -/
  other? : Option EditorGroup := none
  /-- 0: the focused group is the left one, 1: the right one. -/
  activeGroup : Nat := 0
  /-- This state draws the inactive group (`State.inactiveLook`): `layout` takes the infoview
  rule from the focused group's tab, so both groups get the same geometry. -/
  drawingOther : Bool := false
  /-- A dragged tab (`Drag.tab`) is over the other group (the drop target is highlighted). -/
  splitDropHover : Bool := false
  -- Round 4 W2 (session restore per project; `Ideil/UI/Session.lean`) ----------------------
  /-- Sessions are persisted (`~/.config/ideil/sessions` in use; off in the tests). -/
  sessionOn : Bool := false
  /-- The session last saved or restored for the current root. -/
  sessionSaved : Option Session := none
  /-- A changed session and when it was first seen in that shape (the 2 s debounce). -/
  sessionPending? : Option (Session × Nat) := none
  /-- The session as restored (or first saved) for this root: `View: Reopen Session Tabs`. -/
  sessionRestored? : Option Session := none
  /-- Scroll lines of restored tabs not opened yet (absolute path, line): the shell's `openFile`
  applies one when it opens that path (`State.takeSessionScroll`). -/
  sessionScrolls : Array (String × Nat) := #[]
  /-- Round 5 F-3 (QA8-317): restored tabs of the right editor group still to arrive (absolute
  paths, in order); the first one that arrives splits the editor (`takeSessionGroup`). -/
  sessionRight : Array String := #[]
  /-- Round 5 F-3 (QA8-317): a window size (points) the GUI shell applies once (session restore). -/
  windowWant : Option (Nat × Nat) := none
  -- Round 4 B3 (web window; `Ideil/UI/RunWeb.lean`) -------------------------------------------
  web : WebState := {}
  -- Round 4 B1 (blueprint build / serve; `Ideil/UI/RunBlueprint.lean`) -------------------------
  blueprint : BlueprintState := {}
  -- B4 begin (Mathlib docs lookup; `Ideil/UI/RunDocs.lean`) -----------------------------------
  /-- The documentation site (`""`: `DocsUrl.docsBase`); `IDEIL_DOCS_BASE` (tests) overrides. -/
  docsBase : String := ""
  -- B4 end
  -- B6 begin (scratchpad; `Ideil/UI/Scratch.lean`, `Ideil/UI/RunScratch.lean`) ----------------
  scratch : ScratchState := {}
  -- B6 end
  -- M1 begin (dialogs, popups, find bar; `Ideil/UI/RunDialog.lean`) ---------------------------
  /-- The cell of the last `Drag.select` motion (drag-select auto-scroll on the tick). -/
  dragAt? : Option (Nat × Nat) := none
  -- M1 end
  -- M2 begin (scrollbars, gutter, status, tabs, panel, tree; `Ideil/UI/RunMouse.lean`, `RunTreeOps.lean`)
  /-- The row offset inside the thumb where a scrollbar drag grabbed it. -/
  sbGrab? : Option Nat := none
  /-- The tab strip scrolled by the wheel / `‹ ›`: (first tab shown, the active tab when set);
  ignored once the active tab changed. -/
  tabFirst? : Option (Nat × Nat) := none
  /-- The OUTLINE section scrolled by the wheel (first symbol row); `none`: follows the cursor. -/
  outlineScroll? : Option Nat := none
  /-- The tree operation whose name prompt is open (`treeOpAccept` reads it). -/
  treeOp? : Option TreeOp := none
  /-- A `Revert hunk` waiting for the file's HEAD text (`AppMsg.gitShown`): the file and the
  0-based buffer line of the hunk. -/
  revertHunk? : Option (System.FilePath × Nat) := none
  -- M2 end
  -- B5 begin (sorry tracker; `Ideil/UI/RunSorries.lean`) ---------------------------------------
  sorries : SorryState := {}
  -- B5 end
  -- B8 begin (web tabs; `Ideil/UI/RunWebTab.lean`) --------------------------------------------
  /-- Round 5 B8: the in-process site server and a blueprint open waiting for it
  (`Ideil/UI/RunWebJump.lean`). -/
  site : SiteState := {}
  /-- Every live web tab, docked (a `DocKind.web` tab in a group) or detached (its own window). -/
  webTabs : Array WebTab := #[]
  /-- The next web tab id (ids are never reused within a run). -/
  webNext : Nat := 1
  -- B8 end
  -- V1 begin (pixel chrome; docs/decisions/WP5-V1-pixel-chrome.md) -----------------------------
  /-- Round 5 V1: the window's pixel geometry (the GUI shell sets it every frame); `none`: cells
  only (the terminal, the stub tests that do not ask for pixel chrome). -/
  pxGeom : Option PxGeom := none
  /-- Round 5 V1: the UI font's width table (`Backend.uiAdvances`, filled by the GUI shell). -/
  uiMetrics : UiMetrics := {}
  -- V1 end
  -- V3 begin (chrome rebuild; docs/decisions/WP5-V3-chrome.md) ---------------------------------
  /-- Round 5 V3: the pointer in window points (the GUI shell sets it; `none` outside the window,
  in the terminal), for the pixel chrome's hover states. -/
  hoverPt : Option (Nat × Nat) := none
  -- V3 end
  -- B9 begin (blueprint freshness; `Ideil/UI/RunBlueprintFresh.lean`) -------------------------
  /-- Round 5 B9: rebuild on save, the build queue, reload bookkeeping. -/
  bpAuto : BpAuto := {}
  -- B9 end
  -- V5 begin (polish; docs/decisions/WP5-V5-tabs.md) -------------------------------------------
  /-- Round 5 V5 (pixel chrome): the focused group's tab strip scrolled by this many points, and the
  active tab it was scrolled for (another active tab is revealed from there: `pxTabScroll`). -/
  tabScrollPx? : Option (Nat × Nat) := none
  /-- Round 5 V5 (VIS-046): the cell size (points × 100) the pane sizes were last synced at
  (`syncPanePts`; 0: never). -/
  paneCell : Nat × Nat := (0, 0)
  /-- Round 5 V5 (VIS-025): scrollbar sliders fading out (VS Code's 800 ms `fade`): the pane and when
  its slider stopped being shown (`State.nowMs` clock); dropped when the fade ends. -/
  sliderFades : Array (Layout.ScrollPane × Nat) := #[]
  -- V5 end
  -- V6 begin
  /-- Round 5 V6: the tab strip's scrollbar thumb is dragged (the GUI shell's, `PxTabs.thumbDrag`):
  the strip (0 the focused group's, 1 the other), the pointer's x and the strip's offset at the press. -/
  tabThumbDrag? : Option (Nat × Nat × Nat) := none
  /-- Round 5 V6: a tab strip's scrollbar fading out (VS Code's 800 ms `fade`): the strip and when the
  pointer left it. -/
  tabBarFade? : Option (Nat × Nat) := none
  /-- Round 5 V6: older messages still shown as toasts above the current one (VS Code stacks its
  notifications): the text and when it was replaced (`nowMs`); `PxDialog.noteMessage` keeps it. -/
  toastStack : Array (String × Nat) := #[]
  /-- Round 5 V6: the message the toasts last saw (`PxDialog.noteMessage`). -/
  toastSeen : String := ""
  /-- Round 5 V6: when `toastSeen` was first shown. -/
  toastSeenAt : Nat := 0
  /-- Round 5 V6: when the pointer last moved (`nowMs`; the tooltips' hover delay) and whether the
  tooltip for that rest was drawn. -/
  hoverSince : Nat := 0
  tooltipShown : Bool := false
  -- V6 end
  -- V7 begin
  /-- Round 5 V7: the Search / References files collapsed in the panel's tree (the GUI's pixel
  chrome; the cell list keeps every row). -/
  listCollapsed : Array System.FilePath := #[]
  -- V7 end
  -- math preview begin
  /-- Inline math preview (`mathPreview` in the UI config, Lean: Toggle Math Preview): TeX in
  comments, Markdown and Verso text drawn rendered while the caret is outside it. The app starts
  with `State.mathPreviewDefault` (on); a bare `State` (the tests' states) has it off. -/
  mathPreview : Bool := false
  -- math preview end
  -- math renderer begin (`docs/decisions/WP6-M2-renderer.md`)
  /-- The GUI draws formulas as KaTeX bitmaps (`IdeilGui.Loop` sets it when the backend has the
  renderer; with pixel geometry only); otherwise M1's approximation everywhere. -/
  mathRender : Bool := false
  /-- What the reducer knows of each formula's bitmap, by key (`MathImg.key`). -/
  mathImgs : Std.HashMap String MathImg := {}
  /-- Bumped when bitmaps arrive (a Markdown preview lays its rows out again). -/
  mathGen : Nat := 0
  /-- `IDEIL_MATH_PREVIEW` set `mathPreview` for this run only: the UI config keeps the stored
  value (cleared by the toggle command, a choice of the user). -/
  mathOverride : Bool := false
  -- math renderer end
  /-- The directory of IDEiL's own source last opened from a manual link
  (`AppMsg.ownSourceFound`; empty: none yet): the status bar names a read-only tab under it. -/
  ownSourceRoot : String := ""
deriving Inhabited

end Ideil.UI
