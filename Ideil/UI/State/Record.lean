/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ContextMenu
import Ideil.UI.Dialog
import Ideil.UI.TexMath
import Ideil.UI.HoverItems
import Ideil.UI.QuickPick
import Ideil.UI.Scratch
import Ideil.UI.State.Doc
import Ideil.UI.Terminal
import Ideil.UI.UiText
import Ideil.UI.Wheel
import Ideil.UI.SmoothScroll
import Ideil.UI.RowScroll
import Ideil.UI.TrustState
import Ideil.UI.LibraryState
import Ideil.UI.VerifyBuild
import Ideil.UI.FileTree
import Ideil.UI.Find
import Ideil.UI.Panel
import Ideil.UI.Search

/-!
# Editor state record

The `State` record the reducer transforms, and the small records and modes it holds: `Mode`,
`Drag`, `Overlay`, `WebState`, `SiteOpen`, `SiteState`, `TreeOp`,
`SorryState`. The documents, groups, navigation and blueprint types it holds come from the sibling
modules it imports; the accessors and updates per subsystem are in the modules that import it.

## Implementation notes

`State` is one flat record: every subsystem's fields sit side by side, grouped under `--` headings
by subsystem, each with the module of its reducer. The reducer is pure: the shells change the
state only through `Ideil.UI.update` (events, including `Event.tick` with the clock and
`Event.app` with job answers) and `State.applyEngineUpdate` (the engine bridge's results). A few
fields are set by the GUI shell before a frame (pixel geometry, metrics, the pointer); their
docstrings say so. Times are in ms on the shell's clock, `nowMs`.

## References

* `docs/design/pixel-chrome.md`, `docs/design/chrome.md`: the pixel chrome.
* `docs/design/scrolling.md`: tab strips, scrollbars, toasts, tooltips.
* `docs/design/math-renderer.md`, `docs/design/math-renderer.md`: the math preview.
-/

namespace Ideil.UI

open Ideil.Core

/-- A modal state of the editor that takes the keys before the panes. -/
inductive Mode where
  /-- Editing: keys go to the focused pane or the overlay. -/
  | normal
  /-- Ctrl-Q pressed with unsaved changes; waiting for a second Ctrl-Q or Esc. -/
  | confirmQuit
  /-- The key reference is shown (F1); `State.helpScroll` is its first row. -/
  | help
  /-- Ctrl-W on a dirty tab `i`: a second Ctrl-W closes it, Esc cancels. -/
  | confirmClose (i : Nat)
deriving Repr, BEq, Inhabited

/-- A mouse drag in progress (press on a border, motion, release). -/
inductive Drag where
  /-- The border between the sidebar and the editor. -/
  | sidebarBorder
  /-- The border between the editor and the infoview. -/
  | infoBorder
  /-- The bottom panel's header (its height). -/
  | panelHeader
  /-- Text selection with the left button. -/
  | select
  /-- The split editor's border. -/
  | splitBorder
  /-- Tab `i` of the focused group being dragged (reordered, or dropped on the other group). -/
  | tab (i : Nat)
  /-- A scrollbar thumb being dragged (`State.sbGrab?` holds the grab offset). -/
  | scrollbar (p : Layout.ScrollPane)
  /-- The sash between the side bar's tree and its OUTLINE section (its height in points;
  `grab`: the points between the pointer and the section's top when the press took the sash). -/
  | outlineSash (grab : Nat)
deriving Repr, BEq, Inhabited

/-- What is open above the panes and captures the keys. -/
inductive Overlay where
  /-- The shared dialog (`Ideil/UI/Dialog.lean`, `Ideil/UI/RunDialog.lean`). -/
  | prompt (d : Dialog)
  /-- Palette, quick open, outline, go to line, input prompts. -/
  | quickPick (q : QuickPickState)
  /-- A right-click / Shift-F10 menu (`Ideil/UI/RunMenu.lean`). -/
  | contextMenu (m : ContextMenu)
deriving Repr, BEq, Inhabited

/-- Open URL in Web View's state. Pages open in web tabs (`State.webTabs`); there is no separate
web window. -/
structure WebState where
  /-- The UI config's `webFrame` (a former web window's frame), kept as read so it is written
  back. -/
  frame? : Option (Nat × Nat × Nat × Nat) := none
  /-- `IDEIL_WEB_TEST_URL` (tests only): what Open URL in Web View's prompt starts with. -/
  testUrl : String := ""
  /-- `IDEIL_WEB_EXTERNAL=tab` (a test hook): a link to another site loads in the tab
  instead of the system browser. -/
  externalInTab : Bool := false
deriving Repr, BEq, Inhabited

/-- What a blueprint open waits for (the build, then the site server). -/
structure SiteOpen where
  /-- Open in the browser instead of a web tab. -/
  browser : Bool := false
  /-- The node to show: (page relative to the site, anchor). -/
  reveal? : Option (String × String) := none
  /-- `AppJob.serveSite` was sent. -/
  serveAsked : Bool := false
  /-- Build and Serve: serve only, open nothing. -/
  serveOnly : Bool := false
  /-- The message once the site is open, instead of the opening message (the generated site's
  build message). -/
  note? : Option String := none
deriving Repr, BEq, Inhabited

/-- The in-process site server (`Project.Serve`, `AppMsg.siteServed`). -/
structure SiteState where
  /-- The directory served (`""`: none). -/
  dir : String := ""
  /-- Its URL while it runs. -/
  url? : Option String := none
  /-- A blueprint open waiting for the build or the server (`Ideil/UI/RunWebJump.lean`). -/
  pending? : Option SiteOpen := none
  /-- A blueprint open refused in restricted mode, run again once the folder is trusted
  (`Ideil/UI/RunTrust.lean`). -/
  afterTrust? : Option SiteOpen := none
  /-- Blueprint: Extract from Code refused in restricted mode, run once the folder is trusted
  (`Ideil/UI/RunAutoBlueprint.lean`). -/
  extractAfterTrust : Bool := false
  /-- The manual's URL once Help: Documentation served it; its web tab is the one whose `site` is
  this URL. -/
  docsUrl? : Option String := none
  /-- The page below the documentation's URL to show once the server answers (`""`: its root;
  `reference/` when the Library's **Open** asked for a bundled book). -/
  docsPage : String := ""
  /-- The bundled books served with the manual, by their path below `docsUrl?` (`reference`):
  only their pages may put code into the Scratchpad (`WebSource.book`). -/
  docsBooks : List String := []
deriving Repr, BEq, Inhabited

/-- Why a generated site is out of date when there is no record of the generation that wrote it
(`Ideil.Project.CodeSite.check`). -/
def codeSiteNoRecord : String := "no record of the last generation"

/-- Why a generated site is out of date when another generator wrote it (an update of the app, the
project's VersoBlueprint rebuilt). -/
def codeSiteGeneratorChanged : String := "the site generator changed"

/-- Whether a site out of date for `why` is shown only after it is generated again: one without a
record, or one another generator wrote. Such a site's words, marks and colours come from a
generator whose rules for "proved" may not be the current one's (an earlier generator's kernel
replay), so it is not served while the new generation runs; any other stale site is. -/
def codeSiteUnserved (why : String) : Bool :=
  why == codeSiteNoRecord || why == codeSiteGeneratorChanged

/-- The generated blueprint site of a project without a Verso blueprint
(`Ideil/UI/RunCodeSite.lean`). -/
structure CodeSiteView where
  /-- The project root the fields below are about (`""`: none yet). -/
  root : String := ""
  /-- Whether that project has a Verso blueprint, once the shell answered. -/
  verso? : Option Bool := none
  /-- A check was sent for `root` (its answer not in yet). -/
  checking : Bool := false
  /-- The generated site's pages (`""`: none known). -/
  dir : String := ""
  /-- A generation runs. -/
  generating : Bool := false
  /-- A generation is wanted once the running one ends (a check found the site stale, or a
  Build or Rebuild (force) came while it ran). -/
  again : Bool := false
  /-- The wanted generation reads every module again (a Rebuild (force) came while one ran). -/
  againForce : Bool := false
  /-- An open waiting for the check, the generation or the server. -/
  pending? : Option SiteOpen := none
  /-- An open refused in restricted mode, run once the folder is trusted. -/
  afterTrust? : Option SiteOpen := none
  /-- Why the site shown is out of date, while it is regenerated. -/
  stale? : Option String := none
  /-- The Lake build was running at the last update (its end asks for a check). -/
  buildSeen : Bool := false
  /-- A Reveal in Blueprint waits for its node in the generated site. -/
  revealing : Bool := false
  /-- The waiting open asked for the generated site even if there is a Verso blueprint. -/
  forced : Bool := false
  /-- Tabs reloaded after a generation whose scroll position is put back on their next load. -/
  restore : Array Nat := #[]
  /-- The running generation reads every module again (Rebuild (force)). -/
  genForce : Bool := false
  /-- The generation waits for another running generation of the project (named): it is asked
  again at `retryAt` until it starts or Build: Cancel stops the wait. -/
  waiting? : Option String := none
  /-- When a waiting generation is asked again (`State.nowMs`). -/
  retryAt : Nat := 0
  /-- A saved file may be a source of the site's informal statements: the site is checked at
  this time (`State.nowMs`), unless another save comes first. -/
  saveCheckAt? : Option Nat := none
  /-- The source file of the project's Comparator challenge, as the shell's last check named it
  (`""`: none): its save asks for a check, since no build of the default targets rebuilds it. -/
  challengeSrc : String := ""
deriving Repr, BEq, Inhabited

/-- A tree operation that asks for a name first (`Explorer: New File… / New Folder… /
Rename…`). -/
inductive TreeOpKind
  /-- New File… in a directory. -/
  | newFile
  /-- New Folder… in a directory. -/
  | newFolder
  /-- Rename… of a file or directory. -/
  | rename
deriving Repr, BEq, Inhabited

/-- The tree operation whose name prompt is open: what it is and the path it acts on. -/
structure TreeOp where
  /-- Which operation. -/
  kind : TreeOpKind
  /-- The directory a new entry goes in, or the path renamed. -/
  path : System.FilePath
deriving Repr, BEq, Inhabited

/-- The sorry tracker (`Ideil/UI/Sorries.lean`, `Ideil/UI/RunSorries.lean`). -/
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

/-- The whole state of the editor UI, transformed by the pure reducer (`Ideil.UI.update`) and
drawn by the views; the shells hold one and run the commands each step returns. -/
structure State where
  /-- Open documents of the focused editor group. Invariant: nonempty (closing the last tab
  leaves an untitled one). -/
  docs : Array EditorDoc := #[{}]
  /-- The index of the active tab in `docs`. -/
  active : Nat := 0
  /-- Terminal size in cells (the GUI's cell grid); the reducer needs it for paging and
  scrolling. -/
  cols : Nat := 80
  /-- Terminal height in cells. -/
  rows : Nat := 24
  /-- The modal state (quit or close confirmation, the key reference). -/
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
  /-- The mouse drag in progress. -/
  drag : Option Drag := none
  /-- The resolved colours (`Theme.ofSpec themeSpec caps`). -/
  theme : Theme := Theme.dark
  /-- The status bar's engine item (`EngineUpdate.engineLabel`). -/
  engineLabel : String := "engine: off"
  /-- What the active engine cannot do: features and the messages that say so
  (`EngineUpdate.engineRefusals`, `engineRefusal?`). -/
  engineRefusals : Array (String × String) := #[]
  /-- The engine workers kept for the open documents (`EngineUpdate.workers`). -/
  engineWorkers : Array EngineWorker := #[]
  /-- The status bar's kernel item (`EngineUpdate.kernelLabel`). -/
  kernelLabel : String := "kernel: -"
  /-- The status bar's verified re-check item (`EngineUpdate.checkLabel`). -/
  checkLabel : String := "check: -"
  /-- What the engine item says, as data (`EngineUpdate.engineRun`): what tabs and the status
  bar's colours read. -/
  engineRun : EngineRun := .none
  /-- What the kernel item says, as data (`EngineUpdate.kernelRun`). -/
  kernelRun : KernelRun := .unknown
  /-- What the check item says, as data (`EngineUpdate.checkRun`). -/
  checkRun : CheckRun := .none
  /-- What the engines say of the open documents, as the engine bridge last published it
  (`EngineUpdate.board`, replaced as a whole by `State.applyEngineUpdate` and written nowhere
  else): every mark of a tab, of the gutter and of the status bar's check item is derived from
  it when drawn (`State.verdictOf`). -/
  board : Board := Board.empty
  /-- The next tab identity to give (`EditorDoc.uid`, `State.withUids`). -/
  nextUid : Nat := 1
  /-- Bottom build pane: the `lake build` output, the panel's visibility and height. -/
  build : BuildPanel := {}
  /-- Internal clipboard: the fallback for Ctrl-V when the platform has none (TUI). -/
  clipboard : String := ""
  /-- Shell clock (`Event.tick`), in ms. -/
  nowMs : Nat := 0
  -- Commands, key map, quick pick
  /-- A pending chord prefix (`Ctrl-K`); cleared by the next key. -/
  chord? : Option Ideil.Term.Key := none
  /-- First row of the key reference (`Mode.help`) shown. -/
  helpScroll : Nat := 0
  /-- (GUI) The points of the key reference's first row shown that the wheel scrolled out above
  its list (below a row's 22 points): the pixel page scrolls by points, as VS Code's Keyboard
  Shortcuts list; 0 in the terminal and after a key. -/
  helpSub : Nat := 0
  -- Find bar, panel tabs, diagnostics navigation, back and forward
  /-- The find / replace bar, when open (`Ideil/UI/Find.lean`). -/
  find? : Option FindState := none
  /-- The last query, for F3 with the bar closed and for the next Ctrl-F. -/
  findLast : String := ""
  /-- The find bar's search running in a task (`AppJob.findSearch`), by its job number, so that
  `findKick` stops it when the bar closes or a newer search replaces it. -/
  findTask : Option Nat := none
  /-- Bottom panel tabs and their selections (`Ideil/UI/Panel.lean`; `build` keeps the
  output, the visibility and the height). -/
  panel : PanelState := {}
  /-- Back / forward (`Ideil/UI/Nav.lean`). -/
  nav : NavStack := {}
  /-- The diagnostic F8 / Shift-F8 last went to (cursor there, index): equal starts in order. -/
  diagLast : Option (Pos × Nat) := none
  /-- Unicode abbreviations on (`toggleAbbrev`, "Toggle unicode abbreviations"). -/
  abbrevEnabled : Bool := true
  -- File tree sidebar, quick open, recent files
  /-- The sidebar's file tree (`Ideil/UI/FileTree.lean`); its width is `prefs.sidebarWidth`. -/
  tree : FileTree := {}
  /-- Workspace scan for quick open: paths relative to `tree.root` (`none`: not scanned). -/
  scan : Option (Array String) := none
  /-- The scan stopped at its cap (20 000 files). -/
  scanTruncated : Bool := false
  /-- A workspace scan job is in flight. -/
  scanPending : Bool := false
  /-- Recently opened files, newest first (absolute; `~/.config/ideil/recent`). -/
  recent : Array System.FilePath := #[]
  -- Engine-backed navigation (`Ideil/UI/RunNav.lean`)
  /-- The latest navigation request (the bridge starts each id once). -/
  navReq? : Option NavRequest := none
  /-- The id the next navigation request gets. -/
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
  /-- The hover for the current `mouseRest?` was asked (once per rest). -/
  mouseHoverAsked : Bool := false
  /-- Running in the GUI shell (`IdeilGui/Loop.lean` sets it): the palette
  and the find bar show the GUI's keys, GUI-only commands are listed. -/
  isGui : Bool := false
  /-- The UI config file is in use (`IDEIL_CONFIG` not `off`). -/
  configOn : Bool := false
  /-- What the UI config file holds (last read or saved). -/
  configSaved : UIConfig := {}
  /-- A config change waiting for its debounced save: the config and when it was seen (ms). -/
  configPending? : Option (UIConfig × Nat) := none
  /-- The infoview is shown because it opened by itself (first goals), not by
  the user: the UI config keeps the user's last choice. -/
  infoAuto : Bool := false
  /-- The last command was a jump (go to definition / line / problem / symbol,
  back / forward): `ensureVisible` centres the cursor line when it is off screen. Cleared by
  the next key or mouse event. -/
  centerJump : Bool := false
  -- The theme as data (`Ideil/UI/RunTheme.lean`)
  /-- The theme as data; `theme` is `Theme.ofSpec themeSpec caps` (`State.setTheme`). -/
  themeSpec : ThemeSpec := ThemeSpec.darkPlus
  /-- Colour depth of the shell (`App.run` detects it; the GUI is truecolour). -/
  caps : Ideil.Term.Ansi.Caps := {}
  /-- The colours the terminal answered at start-up (`Ideil.Term.ColorQuery`): the default
  foreground, the default background and the 16 palette entries as palette words, an unanswered
  entry 0; `none` when nothing was answered (and always in the GUI). The theme designer measures
  the terminal's own colours against them (`Paint.Pair.ratio`'s `term?`). -/
  termColors? : Option (Array UInt32) := none
  /-- The theme file's spec, when one was read (the "Custom (theme.conf)" entry). -/
  themeCustom? : Option ThemeSpec := none
  /-- The start theme from `IDEIL_THEME` / the file; `none` = the shell's built-in Dark+. -/
  themeStart? : Option ThemeSpec := none
  /-- Following the macOS appearance, and the theme for each appearance
  (`Ideil/UI/ThemeEditor/Edit.lean`, `State.followSystem`). -/
  themeFollow : ThemeFollow := {}
  /-- GUI: the system's appearance last read (`some true`: light); `none` before the first read
  and in the terminal, which does not read it. -/
  sysLight? : Option Bool := none
  /-- The terminal panel (`Ideil/UI/Terminal.lean`, reducer `RunTerminal.lean`). -/
  term : TerminalState := {}
  /-- The error lens (first line of a line's most severe diagnostic after its text);
  `IDEIL_ERROR_LENS=off` starts with it off, "View: Toggle Error Lens" flips it. -/
  errorLens : Bool := true
  /-- Where the box of the pending infoview goal hover hangs: infoview row (`render`
  indexing) and cell column in the pane. -/
  goalHoverAnchor? : Option (Nat × Nat) := none
  /-- Git marks (`Ideil/UI/Git.lean`, reducer `RunGit.lean`). -/
  git : GitState := {}
  -- Diff view and Comparator audit (`Ideil/UI/RunDiff.lean`)
  /-- "Compare: Active File with…" is choosing the other file: the active file's path. -/
  compareFrom? : Option System.FilePath := none
  /-- A Comparator audit collecting the declarations of both files. -/
  comparator? : Option ComparatorRun := none
  /-- Audit answers per file and text version. -/
  auditCache : Array AuditCacheEntry := #[]
  /-- The largest navigation answer id handled. The automatic code-action request waits for
  the slot: it never replaces a request that has not been answered yet. -/
  navAnswered : Nat := 0
  /-- The latest request id and the time it was first seen: a request without an answer frees
  the slot after `CodeActions.slotTimeoutMs`. -/
  navSeenAt : Nat × Nat := (0, 0)
  /-- The latest Find All References request: its answer is taken even after automatic requests
  took the slot, since the bridge keeps a references request until the file is checked. -/
  refsReqId : Nat := 0
  -- Go to Symbol in Workspace (`Ideil/UI/RunSymbols.lean`)
  /-- The newest workspace symbol search; the bridge answers each id once (the newest when
  several came while one ran) through `EngineUpdate.wsSymbols`. -/
  wsSymReq? : Option WsRequest := none
  /-- Find in Files' query box: the text last seen there and the time (`nowMs`) it last changed;
  once it stayed for `Search.typeDelayMs` the search runs (`State.searchTypeTick`). -/
  searchTyped? : Option (String × Nat) := none
  /-- The sidebar's OUTLINE section is unfolded (`prefs.chrome.outlineSection`). -/
  outlineOpen : Bool := true
  /-- A single press on this file's Explorer row opened it: when it arrives the keyboard focus
  stays in the tree (as in VS Code), so F2 renames the file and the arrows move in the tree. -/
  treeFocusFor : Option System.FilePath := none
  /-- Explorer deletes go to the Trash (`Project.Tree.trashAvailable`). -/
  trashOn : Bool := false
  /-- The panel's height before `⤢` maximised it. -/
  panelRowsPrev : Option (Option Nat) := none
  /-- The "project config changed" notice was shown (once per session). -/
  projectConfigNoticed : Bool := false
  /-- Recently opened workspace folders, newest first (`~/.config/ideil/projects`). -/
  recentProjects : Array System.FilePath := #[]
  /-- What the open path prompt picks (`acceptPathPick` reads it). -/
  pathPickKind : PickKind := .folder
  /-- `$HOME` at launch, for a `~` typed in the path prompt (`""`: none). -/
  homeDir : System.FilePath := ""
  /-- Why there is no settings folder (`Project.ConfigDir.noDirWhy`: `HOME is not set`, …); `""`
  when there is one. The features that keep something there say so (`noSettingsNote`). -/
  settingsNote : String := ""
  /-- The features that said once that they keep nothing past the run (`noSettingsNote`). -/
  settingsSaid : Array String := #[]
  /-- With no settings folder: the settings as the first event found them (each shell adjusts its
  defaults after the start state is made), which a change of a setting is measured against
  (`configKick`); `none` before it. -/
  settingsBase? : Option UIConfig := none
  -- The palette's recently used commands (`Ideil/UI/RunMru.lean`)
  /-- The recently used command keys (`Command.key`), newest first, at most 10. -/
  commandMru : Array String := #[]
  /-- The MRU is persisted (`~/.config/ideil/commands` in use; off in the tests). -/
  mruOn : Bool := false
  -- Split editor (`Ideil/UI/RunSplit.lean`)
  /-- The editor group that is not focused (`focusGroup` swaps it with `docs`/`active`). -/
  other? : Option EditorGroup := none
  /-- 0: the focused group is the left one, 1: the right one. -/
  activeGroup : Nat := 0
  /-- This state draws the inactive group (`State.inactiveLook`): `layout` takes the infoview
  rule from the focused group's tab, so both groups get the same geometry. -/
  drawingOther : Bool := false
  /-- A dragged tab (`Drag.tab`) is over the other group (the drop target is highlighted). -/
  splitDropHover : Bool := false
  -- Recovery copies and quitting without the save prompt (`Ideil/UI/RunBackup.lean`)
  /-- Recovery copies are kept at all (a recovery folder is named, `IDEIL_RECOVERY` not `off`): a
  start and an Open Folder restore the root's copies. -/
  recoveryOn : Bool := false
  /-- Recovery copies can be written now (`recoveryOn`, the folder could be written at the start
  and the last copy write succeeded; the shell keeps it current): a quit then keeps them instead of
  asking (`quitAsks`). -/
  backupsOn : Bool := false
  /-- The quit that ran keeps the unsaved buffers' copies for the next start (no save prompt). -/
  quitKeeps : Bool := false
  /-- The quit dialog for unsaved tabs that got no recovery copy is up, or was answered: a quit
  from it goes on without checking the copies again (`State.uncopiedQuit`). -/
  quitUncopiedAsked : Bool := false
  /-- Copies this state restored, for the shell to take as its own (removed on save, close, a
  quit that discards). -/
  restoredCopies : Array String := #[]
  -- Session restore per project (`Ideil/UI/Session.lean`)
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
  /-- Restored tabs of the right editor group still to arrive (absolute paths, in order); the
  first one that arrives splits the editor (`takeSessionGroup`). -/
  sessionRight : Array String := #[]
  /-- A window size (points) the GUI shell applies once (session restore). -/
  windowWant : Option (Nat × Nat) := none
  -- Open URL in Web View (`Ideil/UI/RunWeb.lean`)
  /-- Open URL in Web View's state. -/
  web : WebState := {}
  -- Blueprint build and serve (`Ideil/UI/RunBlueprint.lean`)
  /-- The blueprint mirror (`EngineUpdate.blueprint`). -/
  blueprint : BlueprintState := {}
  -- Documentation lookup (`Ideil/UI/RunDocs.lean`)
  /-- The documentation site (`""`: `DocsUrl.docsBase`); `IDEIL_DOCS_BASE` (tests) overrides. -/
  docsBase : String := ""
  -- Scratchpad (`Ideil/UI/Scratch.lean`, `Ideil/UI/RunScratch.lean`)
  /-- The scratchpad's input, history and results. -/
  scratch : ScratchState := {}
  -- Dialogs, popups, find bar (`Ideil/UI/RunDialog.lean`)
  /-- The cell of the last `Drag.select` motion (drag-select auto-scroll on the tick). -/
  dragAt? : Option (Nat × Nat) := none
  /-- The pointer of a selection drag: the press, then its last motion (its point and the part of
  its cell). A wheel turn during the drag places the caret under it again (`dragAfterWheel`). -/
  dragMouse? : Option Ideil.Term.Mouse := none
  -- Scrollbars, gutter, status, tabs, panel, tree (`Ideil/UI/RunMouse.lean`, `RunTreeOps.lean`)
  /-- The row offset inside the thumb where a scrollbar drag grabbed it. -/
  sbGrab? : Option Nat := none
  /-- (GUI) The points below the drawn thumb's top where a scrollbar drag grabbed it, with pixel
  chrome (`PxScroll.press`): the drag keeps that point of the thumb under the pointer. -/
  sbGrabPt? : Option Nat := none
  /-- (GUI) A slider drawn over a popup, a page or a section dragged by the GUI shell's point pass
  (`PxScroll.overlayEvents`): its kind (`PxScroll.Overlay.code`) and the points below its thumb's
  top where it was grabbed. -/
  overlayDrag? : Option (Nat × Nat) := none
  /-- The tab strip scrolled by the wheel / `‹ ›`: (first tab shown, the active tab when set);
  ignored once the active tab changed. -/
  tabFirst? : Option (Nat × Nat) := none
  /-- The OUTLINE section scrolled by the wheel (first symbol row); `none`: at its first symbol. -/
  outlineScroll? : Option Nat := none
  /-- (GUI) The points of the OUTLINE section's first symbol row that the wheel scrolled out above
  its rows (below a row's 22 points), while `outlineScroll?` is set: VS Code's Outline view
  scrolls by pixels. Read through `Chrome.outlineSub`; 0 in the terminal. -/
  outlineSub : Nat := 0
  /-- The tree operation whose name prompt is open (`treeOpAccept` reads it). -/
  treeOp? : Option TreeOp := none
  /-- A `Revert hunk` waiting for the file's HEAD text (`AppMsg.gitShown`): the file and the
  0-based buffer line of the hunk. -/
  revertHunk? : Option (System.FilePath × Nat) := none
  -- Sorry tracker (`Ideil/UI/RunSorries.lean`)
  /-- The sorry tracker's rows and scan state. -/
  sorries : SorryState := {}
  -- Web tabs (`Ideil/UI/RunWebTab.lean`)
  /-- The in-process site server and a blueprint open waiting for it
  (`Ideil/UI/RunWebJump.lean`). -/
  site : SiteState := {}
  /-- Every live web tab, docked (a `DocKind.web` tab in a group) or detached (its own window). -/
  webTabs : Array WebTab := #[]
  /-- The next web tab id (ids are never reused within a run). -/
  webNext : Nat := 1
  -- Workspace trust (`Ideil/UI/RunTrust.lean`)
  /-- The trust of the workspace root and the active Lean file, as the shell last answered. -/
  trust : TrustView := {}
  -- The Library (`Ideil/UI/RunLibrary.lean`)
  /-- The Library page's catalogue, downloads, running fetch and selection. -/
  library : LibraryView := {}
  -- The generated blueprint site (`Ideil/UI/RunCodeSite.lean`)
  /-- The generated site of a project without a Verso blueprint: its pages, a running generation,
  an open waiting for it. -/
  codeSite : CodeSiteView := {}
  -- Pixel chrome
  /-- The window's pixel geometry (the GUI shell sets it every frame); `none`: cells
  only (the terminal, the stub tests that do not ask for pixel chrome). -/
  pxGeom : Option PxGeom := none
  /-- The UI font's width table (`Backend.uiAdvances`, filled by the GUI shell). -/
  uiMetrics : UiMetrics := {}
  /-- The pointer in window points (the GUI shell sets it; `none` outside the window,
  in the terminal), for the pixel chrome's hover states. -/
  hoverPt : Option (Nat × Nat) := none
  -- Blueprint freshness (`Ideil/UI/RunBlueprintFresh.lean`)
  /-- Rebuild on save, the build queue, reload bookkeeping. -/
  bpAuto : BpAuto := {}
  -- Tab strips, scrollbars, toasts, tooltips
  /-- Pixel chrome: the focused group's tab strip scrolled by this many points, and the
  active tab it was scrolled for (another active tab is revealed from there: `pxTabScroll`). -/
  tabScrollPx? : Option (Nat × Nat) := none
  /-- The cell size (points × 100) the pane sizes were last synced at (`syncPanePts`; 0: never). -/
  paneCell : Nat × Nat := (0, 0)
  /-- Pixel chrome: the panel's automatic height in points, a third of the window's height taken
  once, at the first layout with a window geometry (`syncPanePts`), and kept while the window
  changes, as VS Code's first panel size; 0: not taken yet. A height set by hand (`panelRows`)
  replaces it; it is not saved. -/
  panelAutoPt : Nat := 0
  /-- A sash drag of the pixel chrome in progress (the side bar's, the infoview's, the panel's or
  the split's border): the split view's drag (`SplitView.dragStart`) and the sash's position in
  points when it started; set by the drag's first motion, cleared by its release. -/
  sash? : Option (SplitView.Drag × Nat) := none
  /-- The window point (points) of the last press, from which a sash drag that it starts is
  measured (VS Code's sash measures from where the pointer was pressed); `none` without a point
  (the terminal, scripted cells). -/
  pressPt? : Option (Nat × Nat) := none
  /-- Scrollbar sliders fading out (VS Code's 800 ms `fade`): the pane and when its slider
  stopped being shown (`State.nowMs` clock); dropped when the fade ends. -/
  sliderFades : Array (Layout.ScrollPane × Nat) := #[]
  /-- The tab strip's scrollbar thumb is dragged (the GUI shell's, `PxTabs.thumbDrag`): the
  strip (0 the focused group's, 1 the other), the pointer's x and the strip's offset at the
  press. -/
  tabThumbDrag? : Option (Nat × Nat × Nat) := none
  /-- A tab strip's scrollbar fading out (VS Code's 800 ms `fade`): the strip and when the
  pointer left it. -/
  tabBarFade? : Option (Nat × Nat) := none
  /-- Older messages still shown as toasts above the current one (VS Code stacks its
  notifications): the text and when it was replaced (`nowMs`); `PxDialog.noteMessage` keeps it. -/
  toastStack : Array (String × Nat) := #[]
  /-- The message the toasts last saw (`PxDialog.noteMessage`). -/
  toastSeen : String := ""
  /-- When `toastSeen` was first shown. -/
  toastSeenAt : Nat := 0
  /-- When the pointer last moved (`nowMs`; the tooltips' hover delay). -/
  hoverSince : Nat := 0
  /-- The tooltip for the current pointer rest was drawn. -/
  tooltipShown : Bool := false
  /-- The Search / References files collapsed in the panel's tree (the GUI's pixel
  chrome; the cell list keeps every row). -/
  listCollapsed : Array System.FilePath := #[]
  -- Math preview (`State/Math.lean`)
  /-- Inline math preview (`mathPreview` in the UI config, Lean: Toggle Math Preview): TeX in
  comments, Markdown and Verso text drawn rendered while the caret is outside it. The app starts
  with `State.mathPreviewDefault` (on); a bare `State` (the tests' states) has it off. -/
  mathPreview : Bool := false
  /-- The formulas LeAnTeX laid out, by `TexMath.key`: filled by `prepareFrame` for the formulas on
  screen and the Markdown previews', at most `State.texKeep` of them. -/
  texCache : Std.HashMap String TexMath.Entry := {}
  /-- The advances of characters KaTeX's faces do not have, measured by the shell in the font
  that draws them (`State.texMeasured`); the formulas are laid out with them. -/
  texAdv : TexMath.Advances := {}
  /-- The project's TeX macros the formulas are laid out with, and the job that reads them
  (`Ideil.UI.RunTexMacros`). -/
  texMacros : TexMath.ProjectMacros := {}
  /-- Bumped when the formulas are laid out again (advances measured, `State.texMeasured`): the
  Markdown preview, the infoview and the hover lay their rows out again. -/
  mathGen : Nat := 0
  -- The hover's layout cache (`Ideil/UI/HoverFlow.lean`)
  /-- (GUI) The open hover's laid-out contents and what they were laid out for (`prepareFrame`;
  `PxHover.hoverGeo?` takes them while they fit). -/
  hoverFlow : Option (PxHover.FlowKey × PxHover.Flow) := none
  /-- `IDEIL_MATH_PREVIEW` set `mathPreview` for this run only: the UI config keeps the stored
  value (cleared by the toggle command, a choice of the user). -/
  mathOverride : Bool := false
  /-- The directory of IDEiL's own source last opened from a manual link
  (`AppMsg.ownSourceFound`; empty: none yet): the status bar names a read-only tab under it. -/
  ownSourceRoot : String := ""
  -- The wheel (`Ideil/UI/Wheel.lean`; `Reduce.lean` `State.wheelRows`)
  /-- The wheel's classifier and the remainder carried for the surface that took the last
  event. -/
  wheel : WheelState := {}
  /-- The Welcome page's first row as the wheel left it, and the item selected then
  (`Welcome.top`): kept while that item stays selected or the selected row is in view; `none`:
  the page follows the selection. -/
  welcomeTop? : Option (Nat × Nat) := none
  /-- (GUI) The points of the Welcome page's first row shown that the wheel scrolled out (below the
  row's height, `Welcome.advancePt`), while `welcomeTop?` is the page's first row
  (`Welcome.subShown`). -/
  welcomeSub : Nat := 0
  /-- The status bar's visibility the launch began with (`State.withStatusBar`): the UI config
  writes `statusBarVisible` once the bar is toggled away from it. -/
  statusBarStart : Bool := true
  -- Smooth scrolling (`Ideil/UI/SmoothScroll.lean`, `RunSmooth.lean`)
  /-- The `smoothScrolling` setting (VS Code's `editor.smoothScrolling`; Preferences: Toggle
  Smooth Scrolling): with pixel chrome a wheel notch, and in the editor a key or a jump that
  scrolls, ease to the target over 125 ms. Off unless switched on. -/
  smoothScroll : Bool := false
  /-- The eases in progress (`SmoothScroll.SmoothState`). -/
  smooth : SmoothScroll.SmoothState := {}
  -- Verify This Build (`Ideil/UI/RunVerify.lean`)
  /-- The last check's id and whether it still runs (its answers name the id). -/
  verify : VerifyBuild.RunState := {}
  -- Background jobs of a tab (the lexer's catch-up, a large file's outline tasks)
  /-- The last number given to a tab's background job (`State.nextJob`): never given twice in a
  run, so an answer is taken only by the tab that asked for it (a tab closed and opened again
  under the same path, or `untitled-1.lean` reused, counts its text versions from 0 again). -/
  jobSeq : Nat := 0
deriving Inhabited

end Ideil.UI
