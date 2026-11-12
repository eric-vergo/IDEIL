import Ideil.Core.Buffer
import Ideil.Core.Undo
import Ideil.Core.Document
import Ideil.UI.BuildPanel
import Ideil.UI.Layout
import Ideil.UI.Theme
import Ideil.UI.ThemeSpec
import Ideil.UI.Highlight
import Ideil.UI.AppMsg
import Ideil.Term.Input
import Ideil.UI.Event
import Ideil.UI.QuickPick
import Ideil.UI.Find
import Ideil.UI.Panel
import Ideil.UI.Nav
import Ideil.Edit.Abbrev
import Ideil.UI.Infoview
import Ideil.UI.FileTree
import Ideil.UI.Hover
import Ideil.UI.Completion
import Ideil.UI.Dialog  -- M1
import Ideil.UI.DeclStatus
import Ideil.UI.ContextMenu
import Ideil.UI.Terminal
import Ideil.UI.Config
import Ideil.UI.Diff
import Ideil.UI.ColorPicker
import Ideil.UI.MarkdownState
import Ideil.UI.Scratch  -- round 4 B6
import Ideil.UI.UiText  -- round 5 V1
import Ideil.UI.BlueprintFresh  -- round 5 B9
import Ideil.UI.MathImg  -- round 6 M2
import Ideil.UI.DisplayMap

/-!
# Editor state

Pure state of the editor UI. The engine fields (`engineLabel`, `kernelLabel`,
`checkLabel`, `diagnostics`, `goalsText`) are owned by the engine integration
(WP-03), which feeds them in via `State.applyEngineUpdate`.
-/

namespace Ideil.UI

open Ideil.Core

-- `Diag` and `wrapLine` moved to `Ideil/UI/Infoview.lean` (WP2-P5).

/-- Asynchronous shell jobs (`Cmd.io`); answers come back as `Event.app`.
Nothing produces them yet (WP-A defines the vocabulary; the shell ignores them). -/
inductive AppJob where
  | listDir (path : System.FilePath)
  | scanWorkspace (root : System.FilePath)
  | writeRecovery
  | removeRecovery
  | setFontSize (px : Nat)
  | rename (pos : Pos) (name : String)
  /-- F1b: read `<path>.ideil-recover` (answer: `AppMsg.recoveryLoaded`). -/
  | readRecovery (path : System.FilePath)
  /-- WP3-U10a: write `~/.config/ideil/theme.conf` (answer: `AppMsg.themeSaved`). -/
  | saveTheme (spec : ThemeSpec)
  /-- WP3-U9: write `~/.config/ideil/config` (answer: `AppMsg.configSaved`). -/
  | saveConfig (cfg : UIConfig)
  /-- WP3-T3: start the terminal panel's shell `id` in `cwd` on a `cols × rows` pty
  (answer: `AppMsg.ptySpawned`; then `ptyOutput` / `ptyExited` from `App.drainTerminal`). -/
  | spawnShell (id : Nat) (cwd : System.FilePath) (cols rows : Nat)
  | ptyInput (id : Nat) (bytes : Bytes)
  | ptyResize (id : Nat) (cols rows : Nat)
  | ptyKill (id : Nat)
  /-- WP3-U5: search the files under `root` for `q` (answer: `AppMsg.searchDone id`). -/
  | searchFiles (id : Nat) (root : System.FilePath) (q : SearchQuery)
  /-- F (QA6-503): count the `.lean` files under `root` (not `exclude`) that mention `name`
  (answer: `AppMsg.mentions msg name n`; `msg` is the message the count completes). -/
  | countMentions (root : System.FilePath) (name : String) (exclude : System.FilePath) (msg : String)
  /-- WP3-U5: replace the hits (files not open in a tab) by `r` on disk
  (answer: `AppMsg.replacedOnDisk id`). -/
  | replaceInFiles (id : Nat) (edits : Array SearchHit) (r : String) (q : SearchQuery := {})
  /-- WP3-U6: `git status` in `root` (answer: `AppMsg.gitStatus id`). -/
  | gitStatus (id : Nat) (root : System.FilePath)
  /-- WP3-U6: `git diff -U0 HEAD -- path` (answer: `AppMsg.gitDiff id path`). -/
  | gitDiff (id : Nat) (root path : System.FilePath)
  /-- WP3-U6 (for U7): `git show HEAD:path` (answer: `AppMsg.gitShown path`). -/
  | gitShow (root path : System.FilePath)
  /-- WP3-U6: `git <args>` in `root` for `what` (answer: `AppMsg.gitDone what`). -/
  | gitRun (root : System.FilePath) (args : Array String) (what : String)
  /-- WP3-U7: read `path` as text for a diff (answer: `AppMsg.fileRead path`). -/
  | readFile (path : System.FilePath)
  /-- WP3-U10b: the theme editor's Save: the theme file, or `~/.config/ideil/theme.conf` even
  with `IDEIL_THEME=off` (answer: `AppMsg.themeSaved`). -/
  | saveThemeHome (spec : ThemeSpec)
  /-- WP4-W1: a native Open Folder / Open File dialog starting in `startDir` (synchronous in the
  GUI; answer: `AppMsg.pathPicked`). -/
  | pickPath (kind : PickKind) (startDir : System.FilePath)
  /-- F-1 (QA7-103/113): a folder typed in the path prompt is checked (answer: `AppMsg.openPaths`
  when it is a directory, else `AppMsg.pathMissing`); a file opened with no folder open brings
  its project (or its folder, `Tree.rootOfDir`) first (answer: `AppMsg.openPaths`). -/
  | checkPath (kind : PickKind) (path : System.FilePath)
  /-- WP4-W1: write the recent-projects file (`State.recentProjects`, `root` first; answer:
  `AppMsg.projectRecorded`). -/
  | recordProject (root : System.FilePath)
  /-- WP4-W1: write the recent-files list as given (a forgotten entry; no answer). -/
  | saveRecent (files : Array System.FilePath)
  /-- WP4-W1: write the recent-projects list as given (a forgotten entry; no answer). -/
  | saveProjects (dirs : Array System.FilePath)
  /-- Round 4 W3: write the recently used command keys to `~/.config/ideil/commands`
  (answer: `AppMsg.commandMruSaved`). -/
  | saveCommandMru (keys : Array String)
  /-- Round 4 W2: read the session of `root` and drop its missing files (synchronous; answer:
  `AppMsg.sessionLoaded`). -/
  | loadSession (root : System.FilePath)
  /-- Round 4 W2: write the session file of `sess.root` (synchronous, so the save before a
  quit lands; answer: `AppMsg.sessionSaved`). -/
  | saveSession (sess : Session)
  -- B6 begin
  /-- Round 4 B6: write the scratchpad history (`~/.config/ideil/scratch`; answer:
  `AppMsg.scratchHistorySaved`). -/
  | saveScratchHistory (lines : Array String)
  /-- Round 4 B6: read the scratchpad history (answer: `AppMsg.scratchHistoryLoaded`). -/
  | loadScratchHistory
  -- B6 end
  -- M2 begin (tree New / Rename / Delete; `Ideil/UI/RunTreeOps.lean`)
  /-- Round 4 M2: create an empty file (fails when it exists; answer: `AppMsg.pathCreated`). -/
  | createFile (path : System.FilePath)
  /-- Round 4 M2: create a directory (answer: `AppMsg.pathCreated`). -/
  | createDir (path : System.FilePath)
  /-- Round 4 M2: rename / move `src` to `dst` (fails when `dst` exists; answer: `AppMsg.pathRenamed`). -/
  | renamePath (src dst : System.FilePath)
  /-- Round 4 M2: delete a file or a directory tree (answer: `AppMsg.pathDeleted`). -/
  | deletePath (path : System.FilePath)
  -- M2 end
  -- B2 begin
  /-- Round 4 B2: find declaration `name` in the `.lean` files under `root`
  (`Project.Search.findDecl`; answer: `AppMsg.declFound`). -/
  | findDecl (root : System.FilePath) (name : String)
  -- B2 end
  -- B5 begin
  /-- Round 4 B5: scan the `.lean` files under `root` for `sorry` (`Project.Search.sorryHits`;
  answer: `AppMsg.sorriesScanned root`). -/
  | scanSorries (root : System.FilePath)
  -- B5 end
  -- B8 begin
  /-- Round 5 B8: web tab `id`: `back`, `forward`, `reload`, `front` (raise its window), `focus`
  (no answer; nothing in the terminal). -/
  | webTabGo (id : Nat) (verb : String)
  /-- Round 5 B8: serve the built site `dir` in process (`Project.Serve`; one server, reused for
  the same directory; answer: `AppMsg.siteServed`). -/
  | serveSite (dir : System.FilePath)
  /-- Round 5 B8: the blueprint node of declaration `name` in the site `dir` (`data-lean-decls`
  anchors, else the manifest; answer: `AppMsg.revealFound`). -/
  | findNode (root dir : System.FilePath) (name : String)
  /-- Round 5 B8 (terminal): show `url` in the standalone viewer (`ideil-gui --viewer`) when a
  window server is there, else answer `webEvent "unsupported"` (the browser). Its jump events come
  back through `viewerNext`. -/
  | viewerOpen (url : String)
  /-- Round 5 B8 (terminal): the viewer's next event line (answer: `AppMsg.webEvent`, or
  `"viewerEnded"` when it exits). -/
  | viewerNext
  /-- Round 5 B8: the file of a `lean:source/<rel>:<line>:<col>` link: `<rel>` under `root`, a
  top-level directory of it (a package such as `Noperthedron/`) or `.lake/packages/*`; answer:
  `AppMsg.declFound rel (file, line - 1)`. -/
  | findSource (root : System.FilePath) (rel : String) (line : Nat)
  /-- Round 5 B8: stop the in-process site server (no answer). -/
  | stopSite
  -- B8 end
  -- B7 begin
  /-- Round 5 B7: the "Ready to Prove" page of the site `dir` (`BlueprintAnchors.readyPage`;
  answer: `AppMsg.readyPageFound`). -/
  | findReadyPage (dir : System.FilePath)
  -- B7 end
  -- B9 begin
  /-- Round 5 B9: is the blueprint site of the workspace at `root` up to date with its sources
  (`Project.BlueprintCache.check`; answer: `AppMsg.blueprintChecked why`)? -/
  | blueprintCheck (root : System.FilePath) (why : CheckWhy)
  /-- Round 5 B9: run script `js` in web tab `id`'s page (`tag` names it in the stub log; no
  answer; nothing in the terminal). -/
  | webTabEval (id : Nat) (tag : String) (js : String)
  -- B9 end
  -- F12 begin
  /-- Round 5 F-12 (QA8-110): read the theme file again (`ThemeFile.path`; answer:
  `AppMsg.themeRead`), so View ▸ Custom Theme applies an edit made outside IDEiL. -/
  | readThemeFile
  -- F12 end
  -- D1 begin
  /-- Help: Documentation: serve the IDEiL manual in process (`Project.Docs.locate`,
  `Project.Serve` key `docs`, beside any blueprint server; answer: `AppMsg.docsServed`). -/
  | serveDocs
  -- D1 end
  -- F2 begin
  /-- Round 6 F-2: the Lean declarations of page `rel` of the site `dir` for web tab `id`, whose
  page is `page` (`BlueprintAnchors.pageDecls`; answer: `AppMsg.webDecls`). -/
  | pageDecls (id : Nat) (dir : System.FilePath) (rel page : String)
  -- F2 end
deriving Repr, BEq, Inhabited

/-- Round 4 B1: what `Cmd.blueprint` asks the engine bridge to do. -/
inductive BlueprintOp | build | serve | stop | cancelBuild
  /-- Round 5 B9: `build` whatever the fingerprint says (Blueprint: Rebuild (force)). -/
  | buildForce
  /-- Round 6 S5: a `.lean` file of the served blueprint became the active document: a resident
  build session may elaborate it now, so its first rebuild is fast (nothing without a session). -/
  | prepare (path : String)
deriving Repr, BEq, Inhabited

/-- What the reducer asks the IO shell to do. -/
inductive Cmd where
  | save
  /-- Save every dirty, writable document (WP2-C). -/
  | saveAll
  | quit
  /-- Repaint the whole terminal (Ctrl-L, resize). -/
  | redraw
  /-- The buffer text changed; the engine should re-check it. -/
  | docChanged
  /-- Ctrl-R: restart the engine (WP-03). -/
  | restartEngine
  /-- F7: run `lake build` in the workspace root (WP-05). -/
  | build
  /-- Put text on the platform clipboard (TUI: OSC 52). -/
  | setClipboard (text : String)
  /-- Ask the shell for the platform clipboard; it comes back as a `.paste` key. -/
  | requestPaste
  /-- Window / terminal title (TUI: OSC 2). -/
  | setTitle (title : String)
  /-- An asynchronous shell job. -/
  | io (job : AppJob)
  /-- Open `path` in a tab (or focus its tab), optionally read-only, optionally at `goto`. -/
  | openFile (path : System.FilePath) (readOnly : Bool := false) (goto : Option Pos := none)
  /-- The active tab changed (switch, close, open): the engine follows. -/
  | docSwitched
  /-- F (QA6-502): compare the open documents with the files on disk (`all`: every tab, else
  the active one): an unmodified tab whose file changed is reloaded, a modified one gets the
  notice once. `force`: reload the active tab even when modified (Revert File). -/
  | checkDisk (all : Bool := false) (force : Bool := false)
  /-- Round 4 C2: open `url` (http(s), mailto) in the system's browser / mail app. -/
  | openUrl (url : String)
  /-- Round 4 B1: a blueprint operation for the engine bridge (`Hooks.onBlueprint`): `vbp build`,
  `vbp build --serve`, stop the server, cancel the running build. -/
  | blueprint (op : BlueprintOp)
deriving Repr, BEq, Inhabited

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

-- P7 begin: engine-backed navigation requests (docs/decisions/WP2-P7-navigation.md)

/-- What a navigation request asks the engine. -/
inductive NavKind where
  | hover | definition | completion | references | symbols
  | rename (newName : String)
  /-- E1b: the file's constants for the Comparator audit (`EngineUpdate.audit`). -/
  | audit
  /-- E2b: hover for the span starting at `(line, col)` of `part` of goal `goalIdx` of the
  infoview's goals (`NavRequest.pos` is their position); `jump`: Enter on a `const` span (go to
  its definition instead of showing the box). -/
  | goalHover (goalIdx : Nat) (part : UIGoalPart) (line col : Nat) (jump : Bool := false)
  /-- E3: the code actions of buffer line `line` (`EngineUpdate.codeActions`). -/
  | codeActions (line : Nat)
  -- B4 begin
  /-- Round 4 B4: the definition location and full name of the identifier at the position, for
  its hosted documentation page (`EngineUpdate.docs`, `Ideil/UI/RunDocs.lean`); tag 9. -/
  | docs
  -- B4 end
  -- B6 begin
  /-- Round 4 B6: evaluate `text` (`#eval`, `#check`, …) after the file's last command
  (`EngineUpdate.scratch`, `Ideil/UI/RunScratch.lean`); tag 10. -/
  | scratch (text : String)
  -- B6 end
deriving Repr, BEq, Inhabited

-- E2b begin
/-- Answer to `NavKind.goalHover` (`Ideil.Engine.GoalTermHover` without `Lean.*`). -/
structure UIGoalTermHover where
  kind : String
  name? : Option String := none
  typeText : String
  doc? : Option String := none
  defOf? : Option UILocation := none
deriving Repr, BEq, Inhabited
-- E2b end

-- E3 begin (code actions; docs/decisions/WP3-E3-code-actions.md)
/-- `Ideil.Engine.CodeAction` without `Lean.*`: edits on this document, sorted descending;
`unavailable?` says why it cannot be applied (the quick pick greys it). -/
structure UICodeAction where
  title : String
  kind? : Option String := none
  isPreferred : Bool := false
  edits : Array UITextEdit := #[]
  unavailable? : Option String := none
  /-- F-V (QA6-522): `Try exact? here`: choosing it asks the engine at this position (where it
  runs `exact?`) instead of applying an edit. -/
  runAt? : Option Pos := none
deriving Repr, BEq, Inhabited

/-- The reducer's bookkeeping for the automatic code-action requests of one document. -/
structure CodeActionTrack where
  /-- The (line, edit generation) the cursor rests on and when it is due (300 ms debounce). -/
  due? : Option (Nat × Nat × Nat) := none
  /-- The last (line, generation) asked for. -/
  asked? : Option (Nat × Nat) := none
  /-- The request in flight: id, line, generation. -/
  req? : Option (Nat × Nat × Nat) := none
  /-- Alt-Enter was pressed before the answer came: open the quick pick when it does. -/
  openOnAnswer : Bool := false
  /-- F-V (QA6-522): the request in flight runs `exact?` at this position (`Try exact? here`). -/
  point? : Option Pos := none
deriving Repr, BEq, Inhabited
-- E3 end

/-- The reducer's latest navigation request. The bridge sees it in `Hooks.poll` (it gets the
`State`) and starts it once (its `id` is new) when the engine holds the current text;
completion waits 150 ms after the request first appeared. -/
structure NavRequest where
  id : Nat
  kind : NavKind
  pos : Pos
  path : System.FilePath
  /-- Not asked for by a key (auto completion, mouse hover): no "not available" message. -/
  auto : Bool := false
  /-- F-V (QA6-522): a code-action request for the empty range at `pos` (not the whole line):
  the engine runs `exact?` on a `sorry` there. -/
  point : Bool := false
deriving Repr, BEq, Inhabited

/-- An answer, queued by `applyEngineUpdate` and handled on the next `.tick` (the reducer
needs to emit commands, e.g. `Cmd.openFile`, which `applyEngineUpdate` cannot). -/
inductive NavAnswer where
  | hover (id : Nat) (h : Option UIHover)
  | definitions (id : Nat) (ls : Array UILocation)
  | completions (id : Nat) (items : Array UICompletionItem)
  | references (id : Nat) (rs : Array (Pos × Pos))
  | renameEdits (id : Nat) (es : Option (Array UITextEdit))
  | symbols (id : Nat) (ss : Array UISymbol)
  | goalHover (id : Nat) (h : Option UIGoalTermHover)  -- E2b
  | codeActions (id : Nat) (cas : Array UICodeAction)  -- E3
  -- B4 begin
  /-- Round 4 B4: where the identifier is defined (`none`: no definition) and its full name
  (`""`: no hover signature). -/
  | docs (id : Nat) (loc? : Option UILocation) (name : String)
  -- B4 end
  -- B6 begin
  /-- Round 4 B6: the messages of the scratch commands (positions in the scratch text). -/
  | scratch (id : Nat) (diags : Array Diag)
  -- B6 end
deriving Repr, BEq, Inhabited
-- P7 end

/-- Round 4 B1: what the engine bridge mirrors about the blueprint (`EngineUpdate.blueprint`);
`none` fields are left unchanged. `url?` / `exit?` are `some none` to clear. -/
structure BlueprintUpdate where
  /-- The workspace has a Verso blueprint (`Workspace.blueprint?`). -/
  detected? : Option Bool := none
  /-- Its `_out/site/html-multi` directory (empty when none). -/
  outDir? : Option String := none
  /-- The preview server's URL while it runs. -/
  url? : Option (Option String) := none
  /-- `vbp build --serve` runs (building or serving). -/
  serving? : Option Bool := none
  /-- A `vbp build` runs (also the serve run's build phase, until its URL is printed). -/
  building? : Option Bool := none
  /-- Exit code of the last finished blueprint build. -/
  exit? : Option (Option UInt32) := none
  /-- `<outDir>/index.html` exists. -/
  outExists? : Option Bool := none
  /-- Round 5 B9: a blueprint build finished (once per run: its `seq`). -/
  finished? : Option BlueprintFinished := none
deriving Repr, BEq, Inhabited

/-- Round 4 B1: what `Blueprint: Open…` waits for once its build / serve lands
(`RunBlueprint.firePending`): the web tab (B3/B8), the browser. -/
structure BlueprintPending where
  web : Bool := false
  browser : Bool := false
deriving Repr, BEq, Inhabited

/-- Round 4 B1: the blueprint as the reducer sees it (`State.blueprint`, mirrored by
`BlueprintUpdate`). -/
structure BlueprintState where
  detected : Bool := false
  outDir : String := ""
  url? : Option String := none
  serving : Bool := false
  building : Bool := false
  lastExit? : Option UInt32 := none
  outExists : Bool := false
  pendingOpen : Option BlueprintPending := none
  /-- Round 5 B9: whether the site is up to date with its sources (`RunBlueprintFresh`). -/
  freshness : Freshness := .unknown
  /-- Round 5 B9: the last finished build the bridge reported (the reducer acts on a new `seq`). -/
  finished? : Option BlueprintFinished := none
  /-- Round 5 B9: the status item's freshness suffix (`stale: Cayley, Main`, `rebuilding`, …). -/
  freshLabel : String := ""
deriving Repr, BEq, Inhabited

namespace BlueprintState

/-- Apply a mirror update. -/
def apply (b : BlueprintState) (u : BlueprintUpdate) : BlueprintState :=
  { b with detected := u.detected?.getD b.detected, outDir := u.outDir?.getD b.outDir,
           url? := u.url?.getD b.url?, serving := u.serving?.getD b.serving,
           building := u.building?.getD b.building, lastExit? := u.exit?.getD b.lastExit?,
           outExists := u.outExists?.getD b.outExists,
           finished? := u.finished?.orElse fun _ => b.finished? }  -- round 5 B9

/-- The server's port (`:8123`) from its URL. -/
def port? (b : BlueprintState) : Option Nat := b.url?.bind fun u =>
  match u.splitOn "://" with
  | [_, rest] => match ((rest.splitOn "/").headD "").splitOn ":" with
    | [_, p] => p.toNat?
    | _ => none
  | _ => none

end BlueprintState

/-- Partial update from the engine; `none` fields are left unchanged. -/
structure EngineUpdate where
  /-- The document the doc-level fields (`diagnostics`, `goalsText`) are for; they are dropped
  when it is not the active tab's path (`none`: the active document). -/
  path : Option System.FilePath := none
  engineLabel : Option String := none
  kernelLabel : Option String := none
  checkLabel : Option String := none
  diagnostics : Option (Array Diag) := none
  goalsText : Option (Array String) := none
  /-- Transient message for the message line (engine errors). -/
  message : Option String := none
  /-- Build output (WP-05); shows the build panel. -/
  build : Option BuildData := none
  -- P3 begin
  /-- Semantic tokens of the finished prefix, with the line texts they describe (doc-level). -/
  semTokens : Option SemLines := none
  -- P3 end
  -- P5 begin
  /-- Infoview goals (doc-level) and the position they are for (WP2-P5). -/
  goals : Option (UIGoals × Pos) := none
  /-- The engine went busy (`true`) since the goals were computed (doc-level). -/
  infoStale : Option Bool := none
  -- P5 end
  -- P7 begin: answers to `State.navReq?`, keyed by the request id (doc-level)
  hover : Option (Nat × Option UIHover) := none
  definitions : Option (Nat × Array UILocation) := none
  completions : Option (Nat × Array UICompletionItem) := none
  references : Option (Nat × Array (Pos × Pos)) := none
  renameEdits : Option (Nat × Option (Array UITextEdit)) := none
  symbols : Option (Nat × Array UISymbol) := none
  -- P7 end
  -- E1b begin (doc-level)
  /-- Per-declaration status with the kernel merged in, and the line texts it describes. -/
  declStatus : Option UIDeclStatuses := none
  /-- The engine's progress line changed: `some none` when it is idle or does not know. -/
  progressLine : Option (Option Nat) := none
  /-- Answer to `NavKind.audit`: request id and the file's constants. -/
  audit : Option (Nat × Array UIAuditDecl) := none
  /-- F-3 (QA6-301): with `audit`: `false` when the engine had no answer (the file was not fully
  elaborated), so an empty list is not "no declarations". -/
  auditReady : Option Bool := none
  -- E1b end
  /-- E2b: answer to `NavKind.goalHover` (request id, hover). -/
  goalHover : Option (Nat × Option UIGoalTermHover) := none
  /-- E3: answer to `NavKind.codeActions` (request id, actions). -/
  codeActions : Option (Nat × Array UICodeAction) := none
  /-- Round 4 B1: the blueprint's detection / server / build state changed (not doc-level). -/
  blueprint : Option BlueprintUpdate := none
  -- B4 begin
  /-- Round 4 B4: answer to `NavKind.docs` (request id, definition location, full name). -/
  docs : Option (Nat × Option UILocation × String) := none
  -- B4 end
  -- B6 begin
  /-- Round 4 B6: answer to `NavKind.scratch` (request id, the messages as diagnostics). -/
  scratch : Option (Nat × Array Diag) := none
  -- B6 end
deriving Inhabited

/-- One open document (a tab). -/
structure EditorDoc where
  buf : Buffer := {}
  undo : Undo := {}
  doc : Document := { path := "untitled.lean" }
  /-- First buffer line / codepoint column shown in the editor area. -/
  scrollLine : Nat := 0
  scrollCol : Nat := 0
  /-- Selection anchor; the selection is `[min anchor cur, max anchor cur)`. -/
  anchor : Option Pos := none
  diagnostics : Array Diag := #[]
  /-- Goals pane lines (a stale snapshot while the tab is inactive). -/
  goalsText : Array String := #[]
  /-- Opened read-only (toolchain / package source): no edits, no engine. -/
  readOnly : Bool := false
  /-- The last Ctrl-S found the file changed on disk; the next Ctrl-S overwrites it. -/
  overwriteArmed : Bool := false
  -- P3 begin
  /-- Lexer cache and frame spans (`State.prepareFrame`). -/
  hl : HighlightCache := {}
  /-- Last semantic tokens from the engine (lines whose text changed since are ignored). -/
  semTokens : Option SemLines := none
  -- P3 end
  -- P2 begin
  /-- A pending unicode abbreviation (`\` typed; `Ideil.Edit.Abbrev`), WP2-P2b. -/
  abbrev? : Option Ideil.Edit.Abbrev.Pending := none
  -- P2 end
  -- P5 begin
  /-- Infoview state of this document: goals, pin, collapsed sections, scroll (WP2-P5). -/
  info : Infoview.InfoviewState := {}
  -- P5 end
  -- E1b begin
  /-- Last declaration statuses (`UIDeclStatuses.atLine` for a buffer line). -/
  declStatus : Option UIDeclStatuses := none
  /-- 0-based line elaboration is at while the engine is busy (U4 draws the bar). -/
  progressLine : Option Nat := none
  /-- Last audit answer (request id, constants); the Comparator caches it per tab. -/
  audit : Option (Nat × Array UIAuditDecl) := none
  /-- F-3 (QA6-301): the last audit answer came from a fully elaborated file. -/
  auditReady : Bool := true
  -- E1b end
  /-- F1b (QA5-07): the buffer lines as last loaded or saved, recorded by the first edit (or
  undo) after a clean state; an edit, undo or redo that comes back to them clears `dirty`. -/
  savedLines : Option (Array String) := none
  /-- WP3-U6: `git diff -U0 HEAD` hunks of the file as last saved (`none`: not known yet; stale
  while the buffer is dirty, recomputed after a save). -/
  gitHunks : Option (Array Hunk) := none
  /-- WP3-U7: a text tab, a side-by-side diff (read-only), or the theme editor (WP3-U10b). -/
  kind : DocKind := .text
  /-- WP3-U10b: the theme editor tab's picker state (`kind = .themeEditor`). -/
  themeEd : ThemeEditorState := {}
  -- E3 begin
  /-- Code actions of (line, edit generation); shown only while both are the cursor's. -/
  codeActions : Option (Nat × Nat × Array UICodeAction) := none
  /-- Bumped by every change of the text (`State.codeActionsKick` sees `Cmd.docChanged`). -/
  editGen : Nat := 0
  caTrack : CodeActionTrack := {}
  -- E3 end
  -- WP3-U8 begin
  /-- The outline (sidebar section, breadcrumbs) from the last symbol answer for this tab. -/
  symbols : Array UISymbol := #[]
  /-- The automatic symbols request: (request id, `editGen` it was asked for, when, ms). -/
  symbolsAsk : Option (Nat × Nat × Nat) := none
  /-- The `editGen` the cached `symbols` were answered for. -/
  symbolsGot : Option Nat := none
  -- WP3-U8 end
  /-- F (QA6-502): the disk mtime the "changed on disk" notice was shown for (once each). -/
  diskNoticed : Option (Nat × Nat) := none
  /-- F (QA6-507): a File > New File buffer (`untitled-N.lean`): Save asks for a path first. -/
  untitled : Bool := false
  /-- WP4-W1: the workspace rule governs this tab's `readOnly` (`State.setWorkspace`): a clean
  tab outside the root became read-only (writable again inside a later root); a modified one
  stays writable until `markSaved` re-applies the rule. -/
  roByWorkspace : Bool := false
  /-- Round 4 C3: an image tab's zoom (`kind = .image _`). -/
  img : ImageView := {}
  /-- Round 4 C1: the tab's language (`EditorDoc.withLang` at open / Save As; `Change Language
  Mode`): highlighting, engine, abbreviations, outline. -/
  lang : Ideil.Lang.Lang := .lean
  /-- Round 4 C2: a Markdown preview tab's source file (`kind = .markdown src`). -/
  previewOf : Option System.FilePath := none
  /-- Round 4 C2: a Markdown preview tab's rendering (`Ideil/UI/RunMarkdown.lean`). -/
  md : MarkdownView := {}
  /-- F-3 (QA7-305): the Close Tab dialog's `[Save]`: close this tab once its save completed
  (`State.closeAfterSaved`); cleared when the save is cancelled (`State.clearCloseAfterSave`). -/
  closeAfterSave : Bool := false
  -- WP5-O1 begin
  /-- `symbols` is the syntactic outline (`Outline.symbols .lean`, `RunChrome.kick`), shown
  until a non-empty engine answer replaces it (`RunNav`). -/
  symbolsSyn : Bool := false
  /-- The `editGen` the syntactic outline was computed for, and when (ms). -/
  symbolsSynAt : Option (Nat × Nat) := none
  /-- Round 5 F-3 (QA8-318): the symbols around the cursor (`enclosingSyms`), for (cursor, a
  fingerprint of `symbols`): refreshed once per frame by `prepareFrame` instead of a scan of every
  symbol each time the breadcrumbs, the outline section and the targets ask. -/
  encCache : Option (Pos × UInt64 × Array UISymbol) := none
  -- WP5-O1 end
  -- math preview begin
  /-- The math spans of the tab (`State.prepareFrame`; `docs/decisions/WP6-M1-display-map.md`). -/
  math : Ideil.Lang.MathScan.Cache := {}
  /-- The display column up / down keep with the math preview on, for the caret position the last
  vertical move left (any other caret change makes it stale). -/
  goalDisp : Option (Pos × Nat) := none
  -- math preview end
deriving Inhabited

/-- F-3 (QA7-301/306): a tab with no file behind it: File > New File's `untitled-N.lean`
(`untitled`), or the placeholder `untitled.lean` left when the last tab closes (the default
`EditorDoc`, never loaded from disk). Such a tab has no directory: it is not resolved against
the process's cwd (breadcrumbs, the pick start) and the workspace rule leaves it writable. -/
def EditorDoc.isUntitled (d : EditorDoc) : Bool :=
  d.untitled || (d.kind == .text && !d.doc.existed && d.doc.path.toString == "untitled.lean")

/-- Round 4 C4: an editor group that is not focused: its tabs and its active index
(`State.other?`; `State.docs`/`active` are always the focused group's). -/
structure EditorGroup where
  docs : Array EditorDoc := #[{}]
  active : Nat := 0
  /-- Round 5 V5: the group's pixel tab strip scroll (`State.tabScrollPx?`). -/
  tabScrollPx? : Option (Nat × Nat) := none
deriving Inhabited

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
deriving Inhabited

namespace State

/-- The math preview's default when the UI config does not say (on since QA-1:
`docs/decisions/WP6-F1-math-default.md`; `IDEIL_MATH_PREVIEW=off` turns it off for a run). -/
def mathPreviewDefault : Bool := true

/-- Round 4 M1: show a dialog (`Overlay.prompt`). -/
def openDialog (s : State) (d : Dialog) : State := { s with overlay := some (.prompt d) }

/-- Round 4 M1: the open dialog, if any. -/
def dialog? (s : State) : Option Dialog := match s.overlay with | some (.prompt d) => some d | _ => none

/-! ## Documents (WP2-C) -/

/-- The active document. -/
def cur (s : State) : EditorDoc := s.docs.getD s.active default
def modifyDoc (s : State) (f : EditorDoc → EditorDoc) : State :=
  { s with docs := s.docs.modify s.active f }
def buf (s : State) : Buffer := s.cur.buf
def undo (s : State) : Undo := s.cur.undo
def doc (s : State) : Document := s.cur.doc
def scrollLine (s : State) : Nat := s.cur.scrollLine
def scrollCol (s : State) : Nat := s.cur.scrollCol
def anchor (s : State) : Option Pos := s.cur.anchor
def diagnostics (s : State) : Array Diag := s.cur.diagnostics
def goalsText (s : State) : Array String := s.cur.goalsText
def overwriteArmed (s : State) : Bool := s.cur.overwriteArmed
def readOnly (s : State) : Bool := s.cur.readOnly
def setBuf (s : State) (b : Buffer) : State := s.modifyDoc fun d => { d with buf := b }
def setDoc (s : State) (doc : Document) : State := s.modifyDoc fun d => { d with doc }
def setScroll (s : State) (line col : Nat) : State :=
  s.modifyDoc fun d => { d with scrollLine := line, scrollCol := col }
def setScrollLine (s : State) (line : Nat) : State := s.modifyDoc fun d => { d with scrollLine := line }
def setAnchor (s : State) (a : Option Pos) : State := s.modifyDoc fun d => { d with anchor := a }
def setDiagnostics (s : State) (ds : Array Diag) : State :=
  s.modifyDoc fun d => { d with diagnostics := ds }
def setGoalsText (s : State) (g : Array String) : State := s.modifyDoc fun d => { d with goalsText := g }
def setOverwriteArmed (s : State) (b : Bool) : State :=
  s.modifyDoc fun d => { d with overwriteArmed := b }

/-- A state showing one document (tests and the shells). -/
def ofDoc (d : EditorDoc) (cols : Nat := 80) (rows : Nat := 24) : State :=
  { docs := #[d], cols, rows }

-- B2 begin: the status-line message (round 6 B2, B1 §1.8)
/-- `s` with the status-line message `m`. -/
def withMessage (s : State) (m : String) : State := { s with message := m }

/-- A reducer step that only sets the message (no commands). -/
def say (s : State) (m : String) : State × Array Cmd := (s.withMessage m, #[])

/-- `s` with the status-line message cleared. -/
def clearMessage (s : State) : State := { s with message := "" }

/-- Append `m` to the message line (`; ` between; an empty `m` changes nothing). -/
def addMessage (s : State) (m : String) : State :=
  if m.isEmpty then s else s.withMessage (if s.message.isEmpty then m else s!"{s.message}; {m}")
-- B2 end

/-- The selection as an ordered half-open range, when it is not empty. -/
def selection? (s : State) : Option (Pos × Pos) :=
  match s.anchor with
  | some a =>
    let (x, y) := s.buf.ordered a s.buf.cur
    if x == y then none else some (x, y)
  | none => none

-- math preview begin

/-- The math preview applies to the active tab: the setting is on and the tab is a text tab of a
language with math (Lean, Markdown). -/
def mathActive (s : State) : Bool :=
  s.mathPreview && s.cur.kind == .text && Ideil.Lang.MathScan.DocLang.ofLang s.cur.lang != .none

/-- The ranges that reveal a math span besides the caret and the selection: the diagnostics and the
current find match. -/
def mathTouch (s : State) : Array (Pos × Pos) :=
  let ds := s.diagnostics.map fun d => (d.start, d.stop)
  match s.find?.bind fun f => if f.forPath != s.doc.path then none else f.currentMatch? with
  | some m => ds.push m
  | none => ds

/-- Whether span `sp` shows its source (`spanRevealed` with the active tab's caret, selection,
diagnostics, find match and horizontal scroll). -/
def revealed (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Bool :=
  spanRevealed sp s.buf.cur s.selection? s.mathTouch s.scrollCol

-- math renderer begin

/-- Bitmaps are drawn for this state: the renderer is there and the window has pixel geometry. -/
def mathBitmaps (s : State) : Bool := s.mathRender && s.pxGeom.isSome

/-- The key of span `sp`'s bitmap: the editor font's size and foreground, the backing scale. -/
def mathKeyOf (s : State) (tex : String) (display : Bool) : String :=
  let g := s.pxGeom.getD { winW := 0, winH := 0, cellW := 0, cellH := 0 }
  MathImg.key tex display g.fontPt s.theme.editor.fg g.dpi

/-- What is known of span `sp`'s bitmap (`none`: nothing asked yet, or no bitmaps). -/
def mathImg? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option MathImg :=
  if !s.mathBitmaps then none else s.mathImgs[s.mathKeyOf sp.tex sp.display]?

/-- An inline bitmap `h` points high that would have to shrink below 70 % to fit its row (the
renderer fits an inline formula into the row and a quarter row above and below) on a 1× display:
too small to read there (a fraction is 6 pixels high; QA9-107), so the span keeps the Unicode
approximation. At 2× the shrunk bitmap stays readable and is drawn. -/
def mathTooTall (s : State) (sp : Ideil.Lang.MathScan.MathSpan) (h : Nat) : Bool :=
  match s.pxGeom with
  | some g => !sp.display && g.dpi < 200 && h * 100 * 14 > g.cellH * 30
  | none => false

/-- The key of span `sp` when its bitmap is drawn. -/
def mathReadyKey? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  match s.mathImg? sp with
  | some (.ready _ h) => if s.mathTooTall sp h then none else some (s.mathKeyOf sp.tex sp.display)
  | _ => none

/-- KaTeX's message for span `sp` when it failed (the span shows its source, squiggled). -/
def mathError? (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Option String :=
  match s.mathImg? sp with
  | some (.failed e) => if e.isEmpty then none else some e
  | _ => none

/-- KaTeX's message as the hover and the block row show it: `KaTeX: ` once (KaTeX's own messages
start with `KaTeX parse error: `; QA9-108). -/
def mathErrorText (e : String) : String :=
  let e := (e.dropPrefix? "KaTeX parse error: ").map (·.toString) |>.getD e
  let e := (e.dropPrefix? "KaTeX: ").map (·.toString) |>.getD e
  s!"KaTeX: {e}"

/-- The cells a concealed span takes: its bitmap's width once drawn, else M1's placeholder. -/
def mathCells (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  if sp.display then 0 else
  match s.mathImg?  sp, s.pxGeom with
  | some (.ready w h), some g => if s.mathTooTall sp h then placeholderCells sp else MathImg.cellsFor w g.cellW
  | _, _ => placeholderCells sp

/-- The block rows a display span takes below its line: its bitmap's height once drawn, else one. -/
def mathBlockRows (s : State) (sp : Ideil.Lang.MathScan.MathSpan) : Nat :=
  match s.mathImg? sp, s.pxGeom with
  | some (.ready _ h), some g => MathImg.rowsFor h g.cellH
  | _, _ => 1

-- math renderer end

/-- The display map of buffer line `line` shown from buffer column `origin`: the identity unless the
math preview is active and the line ends spans. Round 6 M2: a span KaTeX failed on shows its source;
a drawn one takes its bitmap's cells. `also` is revealed too (a vertical move landing in it). -/
def lineMapAt (s : State) (line origin : Nat) (also : Option Ideil.Lang.MathScan.MathSpan := none) :
    LineMap :=
  let text := s.buf.getLine line
  if !s.mathActive then LineMap.identity line text origin else
  let spans := s.cur.math.on line
  if spans.isEmpty then LineMap.identity line text origin else
  let touch := s.mathTouch
  let sel := s.selection?
  let cur := s.buf.cur
  LineMap.build line text spans origin (fun sp => spanRevealed sp cur sel touch origin ||
    (s.mathError? sp).isSome || also == some sp) s.mathCells

/-- The display map of buffer line `line` at the editor's horizontal scroll. -/
def lineMap (s : State) (line : Nat) : LineMap := s.lineMapAt line s.scrollCol

/-- Block rows below line `l` (display math ending on it; 0 with the preview off). -/
def mathExtraRows (s : State) (l : Nat) : Nat :=
  if !s.mathActive then 0 else
  ((s.cur.math.on l).filter (·.display)).foldl (fun n sp => n + s.mathBlockRows sp) 0

/-- The editor's screen rows for a text area of `h` rows. -/
def viewRows (s : State) (h : Nat) : ViewRows :=
  if !s.mathActive then ViewRows.build s.scrollLine h s.buf.lineCount
  else ViewRows.build s.scrollLine h s.buf.lineCount s.mathExtraRows

/-- The cell of buffer position `p` in a text area of `h` rows, as offsets `(cells right of the
area's left edge, row)`, when its line is on screen and `p` is not left of the horizontal scroll
(the caller checks the width). The one mapping behind the cursor, `cellOf`, popups and menus. -/
def editorCellOff? (s : State) (h : Nat) (p : Pos) : Option (Nat × Nat) :=
  if p.col < s.scrollCol then none else
  if !s.mathActive then
    if p.line < s.scrollLine || p.line ≥ s.scrollLine + h then none else
    some ((s.lineMap p.line).toDisplay p.col, p.line - s.scrollLine)
  else
  (s.viewRows h).rowOf? p.line |>.map fun r => ((s.lineMap p.line).toDisplay p.col, r)

/-- Block row `k` (from 1) below line `l`: the display span it shows and the row inside that span's
block (from 0). -/
def mathBlockAt? (s : State) (l k : Nat) : Option (Ideil.Lang.MathScan.MathSpan × Nat) := Id.run do
  let mut acc := 0
  for sp in (s.cur.math.on l).filter (·.display) do
    let n := s.mathBlockRows sp
    if k ≤ acc + n then return some (sp, k - 1 - acc)
    acc := acc + n
  return none

/-- The display span shown on block row `k` (from 1) below line `l`. -/
def displaySpan? (s : State) (l k : Nat) : Option Ideil.Lang.MathScan.MathSpan :=
  (s.mathBlockAt? l k).map (·.1)

-- math preview end

/-! ### Round 4 C4: editor groups -/

/-- Two editor groups are open. -/
def isSplit (s : State) : Bool := s.other?.isSome

/-- Every open tab: the focused group's, then the other group's. -/
def allDocs (s : State) : Array EditorDoc := s.docs ++ ((s.other?.map (·.docs)).getD #[])

/-- The other group focused, everything else the same (the identity without a split). -/
def swapped (s : State) : State :=
  match s.other? with
  | none => s
  | some g => { s with docs := g.docs, active := g.active, other? := some { docs := s.docs, active := s.active, tabScrollPx? := s.tabScrollPx? },
                       activeGroup := 1 - s.activeGroup, tabScrollPx? := g.tabScrollPx? }

/-- The other group's active tab. -/
def otherCur? (s : State) : Option EditorDoc := s.other?.map fun g => g.docs.getD g.active default

/-- Focus group `g` (0 left, 1 right): the groups swap, the engine follows (`.docSwitched`). -/
def focusGroup (s : State) (g : Nat) : State × Array Cmd :=
  if !s.isSplit || g == s.activeGroup then ({ s with focus := .editor }, #[]) else
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  ({ s.swapped with focus := .editor, hover? := none, completion? := none, completionPending? := none },
   #[.docSwitched])

/-- `f` on every open tab of both groups. -/
def mapAllDocs (s : State) (f : EditorDoc → EditorDoc) : State :=
  { s with docs := s.docs.map f, other? := s.other?.map fun g => { g with docs := g.docs.map f } }

/-- When no tab of the focused group satisfies `p` and one of the other group does, focus that
group with that tab active (the same file is never open in both groups). -/
def toGroupWith (s : State) (p : EditorDoc → Bool) : State × Array Cmd :=
  if s.docs.any p then (s, #[]) else
  match s.other? with
  | none => (s, #[])
  | some g =>
    match g.docs.findIdx? p with
    | none => (s, #[])
    | some i =>
      let (s, c) := s.focusGroup (1 - s.activeGroup)
      ({ s with active := i }, c)

/-- The other group becomes the only one (the focused group's last tab closed). -/
def dropFocusedGroup (s : State) : State :=
  match s.other? with
  | none => s
  | some g => { s with docs := g.docs, active := min g.active (g.docs.size - 1), other? := none,
                       activeGroup := 0, splitDropHover := false }

/-- How the inactive group is drawn: through the real draw functions on the swapped state,
with nothing that looks focused (no current-line background, no popups, no drag). -/
def inactiveLook (s : State) : State :=
  let s := s.swapped
  { s with theme := { s.theme with currentLineBg := .default }, focus := .sidebar, hover? := none,
           completion? := none, drag := none, drawingOther := true }

/-- A blank untitled tab (a new split group's placeholder; a file opened there replaces it). -/
def _root_.Ideil.UI.EditorDoc.isBlank (d : EditorDoc) : Bool :=
  d.untitled && !d.doc.dirty && d.buf.lineCount == 1 && d.buf.getLine 0 == ""

/-- Any open document has unsaved changes. -/
def anyDirty (s : State) : Bool := s.allDocs.any (·.doc.dirty)

/-- Round 4 C1: the tab's language from its path (`Lang.ofPath`). -/
def _root_.Ideil.UI.EditorDoc.withLang (d : EditorDoc) : EditorDoc :=
  { d with lang := Ideil.Lang.Lang.ofPath d.doc.path }

/-- Short name of a document for tabs and the title: the file name. -/
def _root_.Ideil.UI.EditorDoc.tabName (d : EditorDoc) : String :=
  (System.FilePath.mk d.doc.displayName).fileName.getD d.doc.displayName

/-- Most cells a tab label takes (F1b, QA4-02). -/
def tabLabelMax : Nat := 24

/-- Tab bar label of a document: ` name ` or ` name* ` when dirty; a long name is cut with `…`
so the label takes at most `tabLabelMax` cells (F1b, QA4-02). -/
def _root_.Ideil.UI.EditorDoc.tabLabel (d : EditorDoc) (close : Bool := false) : String :=
  let star := if d.doc.dirty then "*" else ""
  -- WP3-U8: ` name × ` with the close button (`prefs.chrome.tabClose`)
  let x := if close then "× " else ""
  -- WP3-U7: a diff tab (`A.lean ⇄ B.lean`) may take up to 40 cells
  let mx := if d.kind.isDiff then 40 else Ideil.UI.State.tabLabelMax
  " " ++ ellipsize d.tabName (mx - 2 - star.length - x.length) ++ star ++ " " ++ x

-- round 5 V3 begin: the pixel tab strip's widths (`Ideil/UI/PxTabs.lean` draws it)
/-- VS Code's tab (connected tabs, `sizing-fit`, measured on the reference capture): padding 8, the
file icon 16 and 6, the label (13 points, at most `pxTabLabelMax`), the actions slot 28. -/
def pxTabPadL : Nat := 8
def pxTabIcon : Nat := 16
def pxTabIconGap : Nat := 6
def pxTabActions : Nat := 28
def pxTabLabelMax : Nat := 220
def pxTabMin : Nat := 80
/-- The group actions (split, more) at the right of each strip: 2 × 26 points and 4. -/
def pxGroupActionsW : Nat := 56

/-- A document's tab label in the pixel strip: its name (a diff tab's `A ⇄ B`). -/
def _root_.Ideil.UI.EditorDoc.pxTabName (d : EditorDoc) : String := d.tabName

/-- The natural width in points of a document's pixel tab. -/
def pxTabWidth (m : UiMetrics) (d : EditorDoc) : Nat :=
  max pxTabMin (pxTabPadL + pxTabIcon + pxTabIconGap + min pxTabLabelMax (m.widthPt 13 400 d.pxTabName) + pxTabActions)

/-- The cells a pixel tab takes (its width rounded up to whole cells). -/
def pxTabCells (m : UiMetrics) (g : PxGeom) (d : EditorDoc) : Nat :=
  (pxTabWidth m d * 100 + g.cellW - 1) / max g.cellW 1

/-- The cells the group actions take. -/
def pxActionCells (g : PxGeom) : Nat := (pxGroupActionsW * 100 + g.cellW - 1) / max g.cellW 1

/-- `l` padded with blanks or cut (with `…`) to exactly `n` cells, its last two cells `× ` when it
had them (the close button's cells). -/
def fitCells (l : String) (n : Nat) : String :=
  let w := Ideil.Term.listWidth l.toList
  if w == n then l else if w < n then
    (if l.endsWith "× " then (l.dropEnd 2).toString ++ String.ofList (List.replicate (n - w) ' ') ++ "× "
     else l ++ String.ofList (List.replicate (n - w) ' '))
  else if l.endsWith "× " && n ≥ 3 then ellipsize (l.dropEnd 2).toString (n - 2) ++ "× " else ellipsize l n
-- round 5 V3 end

/-- Round 5 V5: the pixel strip's room for tabs in a strip of `w` cells (points): the strip less the
group actions pinned at its right (the tabs are clipped under them). -/
def pxTabRoom (g : PxGeom) (w : Nat) : Nat := w * g.cellW / 100 - min (w * g.cellW / 100) pxGroupActionsW

/-- Round 5 V5: the pixel strip's scroll (points) in a room `room` wide: the stored offset while
the active tab is the one it was set for (the user scrolled; the active tab may be out of view),
else the least change of it that shows the active tab whole (VS Code reveals the active tab);
clamped to the strip's overflow. -/
def pxTabScroll (s : State) (room : Nat) : Nat := Id.run do
  let ws := s.docs.map (pxTabWidth s.uiMetrics)
  let total := ws.foldl (· + ·) 0
  if total ≤ room then return 0
  let (off, a) := match s.tabScrollPx? with | some (o, a) => (o, some a) | none => (0, none)
  let mut off := min off (total - room)
  if a != some s.active then
    let x := (ws.extract 0 (min s.active ws.size)).foldl (· + ·) 0
    let w := ws.getD s.active 0
    if x < off then off := x
    else if x + w > off + room then off := x + w - min (x + w) room
  return min off (total - room)

/-- F1b (QA4-02): what the tab bar shows in `w` cells: whether tabs are hidden on the left
(`‹`) and on the right (`›`), and the visible tabs as (index, x offset, label). The bar scrolls
so the active tab is always on it; each marker takes one cell. -/
def tabBarItems (s : State) (w : Nat) : Bool × Bool × Array (Nat × Nat × String) := Id.run do
  let labels := s.docs.map (·.tabLabel s.prefs.chrome.tabClose)
  -- round 5 V3: with pixel chrome each tab takes the cells its pixel tab needs (`pxTabCells`), its
  -- label padded / cut to them, and the group actions keep their cells at the right
  -- round 5 V5: the pixel strip scrolls by points (`pxTabScroll`): the tabs from the first one in
  -- view (a cell per point's worth, rounded down, so every tab in view has its cells), no `‹ ›`
  if let some g := s.pxGeom then
    let ws := s.docs.map (pxTabWidth s.uiMetrics)
    let room := pxTabRoom g w
    let off := s.pxTabScroll room
    let wc := w - min w (pxActionCells g)
    let mut x := 0
    let mut cx := 0
    let mut out : Array (Nat × Nat × String) := #[]
    for i in [0:ws.size] do
      let wi := ws[i]!
      if x + wi > off && x < off + room then
        -- the cells of the part in view (a tab cut by either end of the room has fewer)
        let vis := min (x + wi) (off + room) - max x off
        let n := max 3 (vis * 100 / max g.cellW 1)
        if cx + n > wc && !out.isEmpty then break
        out := out.push (i, cx, fitCells (labels.getD i "") n)
        cx := cx + n
      x := x + wi
    return (false, false, out)
  let (labels, w) := match s.pxGeom with
    | none => (labels, w)
    | some g => ((s.docs.zip labels).map fun (d, l) => fitCells l (pxTabCells s.uiMetrics g d), w - min w (pxActionCells g))
  let ws := labels.map fun l => Ideil.Term.listWidth l.toList
  let n := labels.size
  let total := ws.foldl (· + ·) 0
  let act := min s.active (n - 1)
  let sumW (a b : Nat) : Nat := Id.run do  -- cells of tabs [a, b)
    let mut t := 0
    for i in [a:b] do t := t + ws.getD i 0
    return t
  let mut first := 0
  if total > w then
    -- the first tab such that it, the tabs up to the active one and the markers fit
    while first < act &&
        (if first > 0 then 1 else 0) + sumW first (act + 1) + (if act + 1 < n then 1 else 0) > w do
      first := first + 1
    -- round 4 M2: the wheel / `‹ ›` scrolled the strip (while the active tab is the one it was
    -- scrolled for; the active tab may then be out of view)
    if let some (f, a) := s.tabFirst? then
      if a == s.active then first := min f (n - 1)
  let left := first > 0
  let mut x := if left then 1 else 0
  let mut out : Array (Nat × Nat × String) := #[]
  let mut last := first
  for i in [first:n] do
    let wi := ws.getD i 0
    let more := i + 1 < n
    let room := w - (if total > w && more then 1 else 0)
    -- the active tab is always shown (clipped by the bar when even it does not fit)
    if x + wi > room && i != act then break
    out := out.push (i, x, labels.getD i "")
    x := x + wi
    last := i + 1
  return (left, last < n, out)

/-- Window / terminal title: `IDEiL - name*`. -/
def title (s : State) : String :=
  let star := if s.doc.dirty then "*" else ""
  "IDEiL - " ++ s.cur.tabName ++ star

/-- Width of the line-number gutter (number + space) under 1000 lines (`Layout.gutterWidthFor`). -/
def gutterWidth : Nat := Layout.gutterWidth
/-- Gutter plus the 1-column diagnostic marker. -/
def textLeft : Nat := Layout.gutterCols

/-- Open documents (one until multi-document support, WP-C). The tab bar shows from 2. -/
def docCount (s : State) : Nat := s.docs.size

/-- The goals pane / infoview is requested (a projection of `prefs.infoview`). -/
def showGoals (s : State) : Bool := s.prefs.infoview
def setShowGoals (s : State) (b : Bool) : State := { s with prefs := { s.prefs with infoview := b } }

end State

/-- Where every pane goes for the state's window size. -/
def layout (s : State) : Layout :=
  -- F-4 (QA6-401): the Color Theme tab has no engine, so no infoview: its room goes to the
  -- editor's live sample (the preference is kept; other tabs show the infoview again)
  -- F (QA6-511): a diff tab (read-only, no engine) too, so both sides get the width
  -- WP4-W1: the Welcome tab too; round 4 C2: a Markdown preview too
  -- round 4 C4: the inactive group's drawing takes the rule from the focused group's tab
  let k := if s.drawingOther then (s.otherCur?.map (·.kind)).getD s.cur.kind else s.cur.kind
  let p := if k == .themeEditor || k == .welcome || k.isDiff || k.isMarkdown || k.isWeb then { s.prefs with infoview := false } else s.prefs  -- round 5 B7: a web tab too
  let p := if s.pxGeom.isSome then { p with tabsAlways := true } else p  -- round 5 V3: VS Code's strip, always shown
  -- round 5 V5: VS Code's Welcome page has no breadcrumbs (no resource); the terminal keeps its row
  -- round 5 V6: nor the Color Theme editor (no resource: VS Code's settings-like pages have none)
  let p := if s.pxGeom.isSome && (k == .welcome || k == .themeEditor) then { p with chrome := { p.chrome with breadcrumbs := false } } else p
  -- round 5 V5 (VIS-046): the automatic panel height in points (a third of the window at the
  -- default editor font's 18 point rows, at most 10 rows: `BuildPanel.height`), so a zoom keeps it
  let p := match s.pxGeom with
    | some g => if p.panelRows.isNone && s.build.visible then
        let head := 2 + VsM.paneTitleH
        let auto := head + (min 10 (g.winH / 18 / 3) - 1) * 18
        { p with panelRows := some (max 2 (1 + (auto - head) * 100 / max g.cellH 1)), panelPt := auto }
      else p
    | none => p
  let go (p : LayoutPrefs) := Layout.compute p s.cols s.rows s.docCount s.build ((s.find?.map (·.rows)).getD 0)
    s.buf.lineCount  -- F1b (QA5-14): the gutter follows the line count
    (s.other?.map fun _ => (s.prefs.splitWidth, s.activeGroup == 1))  -- round 4 C4
    ((s.otherCur?.map (·.buf.lineCount)).getD 0)
  let l := go p
  -- F-12 (QA8-103): the infoview yields to a split that would not fit beside it (the user's
  -- groups stay; the preference is kept, so the infoview shows again once both fit)
  let l := if s.other?.isSome && p.infoview && l.splitBorder.isEmpty then
      let l' := go { p with infoview := false }
      if l'.splitBorder.isEmpty then l else l'
    else l
  -- round 5 V5 (VIS-046): the side bar's and the panel's cards in points when the cells shown are
  -- the preference's (not clamped by the window)
  let l := match s.pxGeom with
    | none => l
    | some g =>
      let sidePt := if l.sidebar.w > 0 && p.sidebarPt > 0 && l.sidebar.w == Layout.sidebarWidthFor p s.cols then p.sidebarPt else 0
      let panelPt := if l.panel.h > 0 && p.panelPt > 0 && p.panelRows == some l.panel.h &&
          p.panelPt ≥ 2 + VsM.paneTitleH + (l.panel.h - 1) * g.cellH / 100 then p.panelPt else 0
      -- round 5 V6: the infoview's width in points when its cells are the preference's
      let infoPt := if l.infoview.w > 0 && p.infoPt > 0 && l.infoview.w == p.infoWidth then p.infoPt else 0
      -- round 5 V7: the split in points when its cells are the preference's (or the even split)
      let edEnd := if l.infoview.w > 0 then l.infoview.x else s.cols
      let rw := edEnd - min edEnd l.splitBorder.x
      let splitPt := if l.splitBorder.isEmpty || p.splitWidth == 0 || p.splitPt == 0 || rw != p.splitWidth then 0 else p.splitPt
      let splitEven := !l.splitBorder.isEmpty && p.splitWidth == 0
      { l with sidePt, panelPt, infoPt, splitPt, splitEven }
  l.pxSidebar s.pxGeom  -- round 5 V3: 22 point tree rows
    |>.withPx s.pxGeom  -- round 5 V1

/-- Round 5 V5 (VIS-046): the pane sizes made the points' (GUI with pixel chrome). After a zoom (the
cell size changed since the last sync) the cells follow the points; otherwise a change of the cells
(a key, a drag, a double click, the config, the session) sets the points (`n` cells: `n × cell`), and
points not known yet (an old config) come from the cells. -/
def State.syncPanePts (s : State) : State := Id.run do
  let some g := s.pxGeom | return s
  let cw := max g.cellW 1
  let ch := max g.cellH 1
  let cellsOf (pt : Nat) : Nat := (pt * 100 + cw / 2) / cw
  let ptOf (c : Nat) : Nat := c * cw / 100
  let head := 2 + VsM.paneTitleH
  let rowsOf (pt : Nat) : Nat := 1 + (pt - min pt head) * 100 / ch
  let ptOfRows (r : Nat) : Nat := head + (r - min r 1) * ch / 100
  let zoom := s.paneCell != (0, 0) && s.paneCell != (g.cellW, g.cellH)
  let mut p := s.prefs
  if zoom then
    if p.sidebarPt > 0 then p := { p with sidebarWidth := max Layout.minSidebarWidth (cellsOf p.sidebarPt) }
    -- round 5 V6: the infoview's cells are those that fit in its points (floor; its tile is point-exact)
    if p.infoPt > 0 then p := { p with infoWidth := max Layout.minInfoWidth (p.infoPt * 100 / cw) }
    -- round 5 V7: the split's cells are those that fit in its points (floor; the border is point-exact)
    if p.splitPt > 0 && p.splitWidth > 0 then p := { p with splitWidth := Layout.splitCellsOf p.splitPt cw }
    if p.panelPt > 0 && p.panelRows.isSome then p := { p with panelRows := some (max 2 (rowsOf p.panelPt)) }
  else
    if p.sidebarPt == 0 || cellsOf p.sidebarPt != p.sidebarWidth then p := { p with sidebarPt := ptOf p.sidebarWidth }
    if p.infoPt == 0 || p.infoPt * 100 / cw != p.infoWidth then p := { p with infoPt := (p.infoWidth * cw + 99) / 100 }
    if p.splitWidth == 0 then p := { p with splitPt := 0 }
    else if p.splitPt == 0 || Layout.splitCellsOf p.splitPt cw != p.splitWidth then p := { p with splitPt := Layout.splitPtOf p.splitWidth cw }  -- V7
    match p.panelRows with
    | none => p := { p with panelPt := 0 }
    | some r => if p.panelPt == 0 || rowsOf p.panelPt != r then p := { p with panelPt := ptOfRows r }
  if p == s.prefs && s.paneCell == (g.cellW, g.cellH) then return s
  return { s with prefs := p, paneCell := (g.cellW, g.cellH) }

/-- Round 5 V5: the pane sizes to save: the points, and the cells at the default editor font
(Menlo 12: what a terminal or an older build reads), so the cells written do not depend on the zoom
in force. -/
def State.savedPanes (s : State) : LayoutPrefs × PanePts :=
  let p := s.prefs
  match s.pxGeom with
  | none => (p, { sidebar := (some p.sidebarPt).filter (· > 0), info := (some p.infoPt).filter (· > 0),
                  panel := (some p.panelPt).filter (· > 0), split := (some p.splitPt).filter (· > 0) })
  | some g =>
    -- the cell size at 12 points (Menlo's advance and line height scale with the size)
    let cw := max 1 (g.cellW * 12 / max g.fontPt 1)
    let ch := max 1 (g.cellH * 12 / max g.fontPt 1)
    let cellsOf (pt : Nat) : Nat := (pt * 100 + cw / 2) / cw
    let head := 2 + VsM.paneTitleH
    let p := { p with
      sidebarWidth := if p.sidebarPt > 0 then max Layout.minSidebarWidth (cellsOf p.sidebarPt) else p.sidebarWidth
      infoWidth := if p.infoPt > 0 then max Layout.minInfoWidth (cellsOf p.infoPt) else p.infoWidth
      splitWidth := if p.splitPt > 0 && p.splitWidth > 0 then cellsOf p.splitPt else p.splitWidth
      panelRows := if p.panelPt > 0 then p.panelRows.map fun _ => max 2 (1 + (p.panelPt - min p.panelPt head) * 100 / ch) else p.panelRows }
    (p, { sidebar := (some p.sidebarPt).filter (· > 0), info := (some p.infoPt).filter (· > 0),
          panel := (some p.panelPt).filter (· > 0), split := (some p.splitPt).filter (· > 0) })

/-- F-3 (QA7-307): the message of a panel that cannot show: `Layout.panelHeight` needs 12 rows
under the command bar, so with the bar shown the window needs 13. -/
def State.panelTooSmallMsg (s : State) : String :=
  let need := if (layout s).commandBar.isEmpty then 12 else 13
  s!"The panel needs at least {need} rows (now {s.rows})"

/-- WP3-U9: the region under a cell with the GUI's wide border hits (`Layout.hit … wide`). -/
def State.hitAt (s : State) (col row : Nat) : Option Region := (layout s).hit col row s.isGui

namespace State

/-- The tab whose label covers screen column `col` of the tab bar (starting at `x0`), as
`tabBarItems` lays the bar out (F1b, QA4-02). -/
def tabAt (s : State) (x0 col : Nat) : Option (Nat × Bool) :=
  let (_, _, items) := s.tabBarItems (layout s).tabBar.w
  (items.find? fun (_, x, l) => x0 + x ≤ col && col < x0 + x + Ideil.Term.listWidth l.toList).map
    fun (i, x, l) =>
      -- WP3-U8: the label's last two cells (`× `) are the close button
      let w := Ideil.Term.listWidth l.toList
      (i, s.prefs.chrome.tabClose && x0 + x + w ≤ col + 2)

end State

namespace State

/-- Rows for buffer text (minus message line, status bar, tab bar and build panel). -/
def editorRows (s : State) : Nat := (layout s).text.h - (if s.cur.kind.isMarkdown then 1 else 0)  -- C2: toolbar row

/-- Columns of the editor area, including gutter. -/
def editorCols (s : State) : Nat := let l := layout s; l.gutter.w + l.text.w

/-- Whether the goals pane is actually drawn (needs enough width). -/
def goalsVisible (s : State) : Bool := (layout s).infoview.w > 0

def textCols (s : State) : Nat := (layout s).text.w

def dirty (s : State) : Bool := s.doc.dirty

/-- Scroll so the cursor is visible. -/
def ensureVisible (s : State) : State :=
  let p := s.buf.cur
  let h := max s.editorRows 1
  let w := max s.textCols 1
  let off := p.line < s.scrollLine || p.line ≥ s.scrollLine + h
  -- F1b (QA5-08): a jump to an off-screen line centres it (clamped to the last full screen)
  let sl := if s.centerJump && off then
      min (p.line - h / 2) (s.buf.lineCount - min s.buf.lineCount h)
    else if p.line < s.scrollLine then p.line
    else if p.line ≥ s.scrollLine + h then p.line + 1 - h else s.scrollLine
  -- math preview: display blocks take rows, so the caret's row is counted from the top
  let sl := if !s.mathActive || p.line < sl then sl else Id.run do
    let mut sl := sl
    let mut rows := (List.range (p.line - sl)).foldl (fun n i => n + 1 + s.mathExtraRows (sl + i)) 0
    while rows ≥ h && sl < p.line do
      rows := rows - (1 + s.mathExtraRows sl)
      sl := sl + 1
    return sl
  -- horizontal scroll in cells (WP2-D): advance `scrollCol` (a codepoint index) until the
  -- cells from it to the cursor leave room for the cursor's own cell
  let sc := if p.col < s.scrollCol then p.col
    else if s.mathActive && !(s.lineMap p.line).isIdentity then Id.run do
      -- math preview: the cells through the map at each candidate scroll
      let mut sc := s.scrollCol
      while sc < p.col && (s.lineMapAt p.line sc).toDisplay p.col ≥ w do sc := sc + 1
      return sc
    else Id.run do
    let seg := ((s.buf.getLine p.line).toList.drop s.scrollCol).take (p.col - s.scrollCol)
    let mut sc := s.scrollCol
    -- columns past the end of the line count one cell each
    let mut width := Ideil.Term.listWidth seg + (p.col - s.scrollCol - seg.length)
    let mut rest := seg
    while width ≥ w do
      match rest with
      | c :: cs => width := width - Ideil.Term.charWidth c; rest := cs
      | [] => width := width - 1
      sc := sc + 1
    return sc
  s.setScroll sl sc

/-- Narrowest terminal that shows the goals pane. -/
def goalsMinCols (s : State) : Nat := s.prefs.infoWidth + Layout.infoReserve

/-- A resize recomputes the horizontal scroll from column 0, so text that fits
after the window grew is shown from its start (QA1-11). -/
def resize (s : State) (cols rows : Nat) : State :=
  let s' := ensureVisible ({ s with cols, rows }.setScroll s.scrollLine 0)
  -- round 4 C4: the "Split needs at least N editor columns" message follows the size too
  let s' := if !s'.message.startsWith "Split needs at least " then s' else
    let l := layout s'
    if s'.isSplit && !l.splitBorder.isEmpty then s'.clearMessage
    else s'.withMessage s!"Split needs at least {Layout.splitMinCols} editor columns (now {cols - l.sidebar.w - l.infoview.w})"
  -- F-A (QA6-A13): the "Sidebar needs at least N columns (now M)" message follows the size:
  -- gone once the sidebar fits, else with the new width
  if !s'.message.startsWith "Sidebar needs at least " then s' else
  if (layout s').sidebar.w > 0 || !s'.prefs.sidebar then s'.clearMessage
  else s'.withMessage s!"Sidebar needs at least {Layout.sidebarMinCols} columns (now {cols})"

-- P5 begin
/-- Text width of the infoview (its rectangle minus the border column); the pref when hidden. -/
def infoWidth (s : State) : Nat :=
  let w := (layout s).infoview.w
  (if w == 0 then s.prefs.infoWidth else w) - 1

/-- Body rows of the infoview (below its title row). -/
def infoBodyRows (s : State) : Nat := (layout s).infoview.h - 1

/-- The active document's infoview with the message sections for the cursor line (or the
pinned line) and the focus flag: what `render`, `rowToggles` and the pane keys see. -/
def infoState (s : State) : Infoview.InfoviewState :=
  let st := s.cur.info
  let l := (st.pinned.map (·.line)).getD s.buf.cur.line
  -- F-1 (QA6-113): a read-only tab has no engine to answer, so its title follows the cursor
  let pos := if s.readOnly then st.pinned.getD s.buf.cur else st.pos
  let st := { st.withDiags s.diagnostics l with focused := s.focus == Focus.infoview, pos }
  { st with buttons := s.prefs.chrome.infoButtons, file := s.cur.tabName,  -- WP3-U8
            restart := !s.readOnly && s.cur.lang.hasEngine,  -- F-2 (QA6-218), C1
            gui := s.pxGeom.isSome }  -- round 5 V6: the pixel GUI's infoview colours

/-- WP3-U8: goal requests are allowed (not while the infoview is paused with `‖`). -/
def goalsAllowed (s : State) : Bool := !s.cur.info.paused

def setInfo (s : State) (st : Infoview.InfoviewState) : State :=
  s.modifyDoc fun d => { d with info := { st with focused := false } }

/-- Doc-level infoview fields of an engine update (already checked to be for the active
document). Auto-show: the first non-empty goals of a document show the hidden pane once,
when the window is wide enough. -/
def applyInfoUpdate (s : State) (u : EngineUpdate) : State :=
  let s := match u.infoStale with
    | some b => s.modifyDoc fun d => { d with info := { d.info with stale := b } }
    | none => s
  match u.goals with
  | none => s
  | some (g, pos) =>
    let s := s.modifyDoc fun d => { d with info := d.info.apply g pos d.diagnostics,
                                           goalsText := g.toLines }
    -- U11: rows that disappeared (fewer goals, "No goals") take `sel` / `scroll` with them
    let s := s.setInfo (s.infoState.clampRows s.infoWidth s.infoBodyRows)
    let info := s.cur.info
    if info.autoShown then s
    else if s.showGoals then s.modifyDoc fun d => { d with info := { d.info with autoShown := true } }
    -- F1b (QA5-09): only when the editor keeps `Layout.autoInfoMinEditor` columns
    -- round 4 C4: never when it would hide a shown split
    -- F-1 (QA7-114): a widened infoview that no longer fits shows narrower (`autoInfoWidth`)
    else match (if g.goals.isEmpty then none else Layout.autoInfoWidth s.prefs s.cols) with
    | none => s
    | some w =>
      let s' := { s with prefs := { s.prefs with infoWidth := w } }
      -- F-12 (QA8-103): nor when it would not show (it yields to the split): it fires later
      let l' := layout (s'.setShowGoals true)
      if (!s'.isSplit || (layout s').splitBorder.isEmpty || !l'.splitBorder.isEmpty) && l'.infoview.w > 0 then
        { (s'.setShowGoals true) with infoAuto := true }.modifyDoc fun d => { d with info := { d.info with autoShown := true } }
      else s
-- P5 end

-- P7 begin
/-- Queue the navigation answers of an update (for the active document) for the next tick. -/
def queueNavAnswers (s : State) (u : EngineUpdate) : State :=
  let a : Array NavAnswer :=
    (u.hover.map fun (i, h) => NavAnswer.hover i h).toArray ++
    (u.definitions.map fun (i, l) => NavAnswer.definitions i l).toArray ++
    (u.completions.map fun (i, c) => NavAnswer.completions i c).toArray ++
    (u.references.map fun (i, r) => NavAnswer.references i r).toArray ++
    (u.renameEdits.map fun (i, e) => NavAnswer.renameEdits i e).toArray ++
    (u.symbols.map fun (i, x) => NavAnswer.symbols i x).toArray ++
    (u.goalHover.map fun (i, h) => NavAnswer.goalHover i h).toArray ++  -- E2b
    (u.codeActions.map fun (i, c) => NavAnswer.codeActions i c).toArray ++  -- E3
    (u.docs.map fun (i, l, n) => NavAnswer.docs i l n).toArray ++  -- B4
    (u.scratch.map fun (i, d) => NavAnswer.scratch i d).toArray  -- B6
  if a.isEmpty then s else { s with navInbox := s.navInbox ++ a }
-- P7 end

/-- Merge an engine update into the state. -/
def applyEngineUpdate (s : State) (u : EngineUpdate) : State :=
  -- a new negative verdict after a save replaces "Saved …" with its full text: the status
  -- bar may only have room for `check: declined` (QA2-01). Not otherwise: the message row
  -- also shows the diagnostic under the cursor, which a late verdict must not hide.
  let verdict := match u.checkLabel with
    | some l => if l != s.checkLabel && u.message.isNone && s.message.startsWith "Saved " &&
        ["check: declined", "check: rejected", "check: invalid"].any (fun (p : String) => l.startsWith p) then some l else none
    | none => none
  let s := match verdict with | some l => s.withMessage l | none => s
  -- F-12 (stale message): "Restarting engine" goes once the engine reports itself idle and fine (`✓`)
  let s := if s.message == "Restarting engine" && u.engineLabel.any (·.contains '✓') then s.clearMessage else s
  -- doc-level fields only for the document they were computed for: a late answer for a tab
  -- that is no longer active is dropped (WP2-C)
  let forActive := match u.path with | some p => p == s.doc.path | none => true
  let s := if forActive then
      (s.modifyDoc fun d => { d with diagnostics := u.diagnostics.getD d.diagnostics,
                                     goalsText := u.goalsText.getD d.goalsText,
                                     semTokens := u.semTokens.orElse fun _ => d.semTokens,
                                     declStatus := u.declStatus.orElse fun _ => d.declStatus,  -- E1b
                                     progressLine := u.progressLine.getD d.progressLine,  -- E1b
                                     audit := u.audit.orElse fun _ => d.audit,  -- E1b
                                     auditReady := u.auditReady.getD d.auditReady })  -- F-3
      |>.applyInfoUpdate u |>.queueNavAnswers u  -- P7
    else s
  { s with
    engineLabel := u.engineLabel.getD s.engineLabel
    kernelLabel := u.kernelLabel.getD s.kernelLabel
    checkLabel := u.checkLabel.getD s.checkLabel
    message := u.message.getD s.message
    build := match u.build with
      | some d =>
        -- a new run (fewer lines than before) clears the jump selection
        let sel := if d.lines.size < s.build.data.lines.size then none else s.build.sel
        -- round 5 B9: a background blueprint rebuild leaves the panel as it was
        { data := d, visible := s.build.visible || !s.bpAuto.background, sel }
      | none => s.build
    blueprint := match u.blueprint with | some b => s.blueprint.apply b | none => s.blueprint }  -- round 4 B1
  |> fun s' => if u.build.isSome then s'.ensureVisible else s'

/-- Screen rectangle of a popup: below its anchor when there is room, else above, clipped to
the text area. Empty when the anchor is scrolled out of view. -/
def popupRect (s : State) (p : Popup) : Rect :=
  let t := (layout s).text
  if p.anchor.line < s.scrollLine || p.anchor.col < s.scrollCol then {} else
  -- math preview: through the display map (the anchor's own cell and row)
  let off := if !s.mathActive then some (p.anchor.col - s.scrollCol, p.anchor.line - s.scrollLine)
    else s.editorCellOff? t.h p.anchor
  match off with
  | none => {}
  | some (dx, dy) =>
  let ay := t.y + dy
  let ax := t.x + dx
  if ay ≥ t.y + t.h || ax ≥ t.x + t.w then {} else
  let w := min (max p.width 1) t.w
  let x := min ax (t.x + t.w - w)
  let want := max p.lines.size 1
  let below := t.y + t.h - (ay + 1)
  let above := ay - t.y
  if want ≤ below || below ≥ above then ⟨x, ay + 1, w, min want below⟩
  else ⟨x, ay - min want above, w, min want above⟩

/-- Last line a diagnostic visibly touches: a range ending at column 0 of a
later line does not cover that line. -/
def _root_.Ideil.UI.Diag.lastLine (d : Diag) : Nat :=
  if d.stop.col == 0 && d.stop.line > d.start.line then d.stop.line - 1 else d.stop.line

/-- Diagnostics touching buffer line `l`, most severe first. -/
def diagsOnLine (s : State) (l : Nat) : Array Diag :=
  let ds := s.diagnostics.filter fun d => d.start.line ≤ l && l ≤ d.lastLine
  let rank : Severity → Nat := fun | .error => 0 | .warning => 1 | .info => 2
  ds.qsort fun a b => rank a.severity < rank b.severity

/--
Keep stale diagnostics aligned while the engine catches up. An edit moved the
cursor from `o` to `n`, changed the line count by `delta` (at most one line is
removed per edit: Backspace/Delete join two lines), and, when `delta = 0`,
changed the length of line `o.line` by `lenDelta`. Positions after the edit
point move with their text.
-/
def mapPos (o n : Pos) (delta lenDelta : Int) (p : Pos) : Pos :=
  let add (x : Nat) (d : Int) : Nat := (Int.ofNat x + d).toNat
  if delta > 0 then
    -- text inserted at `o`; the rest of `o`'s line now ends up on `n.line`
    if p.line == o.line && p.col ≥ o.col then ⟨n.line, p.col - o.col + n.col⟩
    else if p.line > o.line then { p with line := add p.line delta }
    else p
  else if delta < 0 then
    -- line `j` was joined onto the end of line `n.line` (at column `n.col`)
    let j := if n.line < o.line then o.line else o.line + 1
    if p.line == j then ⟨n.line, n.col + p.col - (if j == o.line then o.col else 0)⟩
    else if p.line > j then { p with line := add p.line delta }
    else p
  else if p.line != o.line || lenDelta == 0 then p
  else if lenDelta > 0 then
    if p.col ≥ o.col then { p with col := add p.col lenDelta } else p
  else
    if p.col ≥ n.col + lenDelta.natAbs then { p with col := add p.col lenDelta } else p

def shiftDiags (ds : Array Diag) (o n : Pos) (delta lenDelta : Int) : Array Diag :=
  if delta == 0 && lenDelta == 0 then ds else
  let mv := mapPos o n delta lenDelta
  ds.map fun d => { d with start := mv d.start, stop := mv d.stop }

-- P3 begin: decorations hooks and the per-frame highlight step

/-- Find matches to highlight (layer 7): those on the visible rows, while the bar is open and
its matches are for the active document (P4). -/
def findMatches? (s : State) : Option (Array (Pos × Pos)) :=
  s.find?.bind fun f =>
    if f.query.isEmpty || f.forPath != s.doc.path then none
    else some (Find.visible f.hits s.scrollLine (layout s).text.h)

/-- The current find match (layer 7, `findCurrentBg`; P4). -/
def findCurrent? (s : State) : Option (Pos × Pos) :=
  s.find?.bind fun f => if f.forPath != s.doc.path then none else f.currentMatch?

/-- Round 4 C1: unicode abbreviations apply in the active tab (enabled, and its language keeps
them: Lean, Markdown). The quick pick's abbreviations stay global. -/
def abbrevOn (s : State) : Bool := s.abbrevEnabled && s.cur.lang.abbrevs

/-- A pending unicode abbreviation: start of the `\` and its length in codepoints (layer 9).
P2b fills this from `EditorDoc.abbrev?`. -/
def pendingAbbrev? (s : State) : Option (Pos × Nat) :=
  match s.cur.abbrev? with
  | some p => if s.abbrevOn && p.valid s.buf then some (p.start, p.len) else none
  | none => none

/-- Round 5 F-3 (QA8-318): a cheap fingerprint of a symbol array (its size and five spread rows). -/
def symbolsFp (ss : Array UISymbol) : UInt64 := Id.run do
  let n := ss.size
  let mut h : UInt64 := hash n
  for i in [0, n / 4, n / 2, 3 * n / 4, n - min n 1] do
    if let some x := ss[i]? then
      h := mixHash h (mixHash (hash x.name) (mixHash (hash x.range.1.line) (mixHash (hash x.range.2.line) (hash x.depth))))
  return h

/-- The symbols around `p`, outermost first: the innermost symbol (preorder: the last one)
whose range contains `p`, and its ancestors (earlier symbols of smaller depth containing it).
A3 (QA8-318): the symbols are in preorder, so sorted by their start: a binary search finds the
last one starting at or before `p`, the walk goes back from there and stops at a top-level
symbol that ends before `p` (no earlier symbol can contain it then). -/
def enclosingScan (ss : Array UISymbol) (p : Pos) : Array UISymbol := Id.run do
  let mut out : Array UISymbol := #[]
  let mut depth : Option Nat := none
  let mut lo := 0
  let mut hi := ss.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if decide (ss[mid]!.range.1 ≤ p) then lo := mid + 1 else hi := mid
  let mut i := lo
  while i > 0 do
    i := i - 1
    let x := ss[i]!
    if !(decide (x.range.1 ≤ p) && decide (p < x.range.2)) then
      if x.depth == 0 && decide (x.range.2 ≤ p) then break
      continue
    match depth with
    | none => out := out.push x; depth := some x.depth
    | some d => if x.depth < d then out := out.push x; depth := some x.depth
    if depth == some 0 then break
  return out.reverse

/-- `enclosingScan` of the cursor, from the frame's cache when it is current. -/
def _root_.Ideil.UI.EditorDoc.enclosingSyms (d : EditorDoc) : Array UISymbol :=
  match d.encCache with
  | some (p, fp, xs) => if p == d.buf.cur && fp == symbolsFp d.symbols then xs else enclosingScan d.symbols d.buf.cur
  | none => enclosingScan d.symbols d.buf.cur

/-- Recompute the cache when the cursor or the symbols changed. -/
def _root_.Ideil.UI.EditorDoc.refreshEnc (d : EditorDoc) : EditorDoc :=
  let fp := symbolsFp d.symbols
  match d.encCache with
  | some (p, f, _) => if p == d.buf.cur && f == fp then d else { d with encCache := some (d.buf.cur, fp, enclosingScan d.symbols d.buf.cur) }
  | none => { d with encCache := some (d.buf.cur, fp, enclosingScan d.symbols d.buf.cur) }

/-- Bring the active document's highlight data up to date for the next `render`: lex the
lines up to the last visible row (and the cursor line), compute the visible rows' spans with
the semantic overlay, and the matching bracket pair at the cursor. The only place that lexes;
both shells call it right before `render` (`App.tickOnce`). -/
def prepareFrameGroup (s : State) : State :=
  (s.modifyDoc fun d =>
    let d := d.refreshEnc  -- F-3 (QA8-318)
    -- Round 4 C1: a language change starts the cache over
    let d := if d.hl.lang != d.lang then { d with hl := HighlightCache.forLang d.lang } else d
    let lines := d.buf.lines
    let n := lines.size
    let h := (layout s).text.h
    let first := min d.scrollLine n
    let stop := min (d.scrollLine + h) n
    let cur := d.buf.cur
    let hl := d.hl.ensure lines (max (stop - 1) cur.line)
    let vis := (Array.range (stop - first)).map fun r =>
      let l := first + r
      let text := lines[l]!
      let sp := (Ideil.Lang.Scan.scanLine d.lang (hl.startState l) text).1
      match d.semTokens with
      | some t => if d.lang.hasEngine then Ideil.Lang.Lex.overlay sp (t.forLine n l text) else sp
      | none => sp
    let key := some (hl.gen, cur)
    let (bracket?, bracketKey) := if hl.bracketKey == key then (hl.bracket?, key)
      else (Ideil.Edit.Brackets.matchAt lines hl.startOfLean cur, key)
    -- math preview: the spans of the lines lexed above
    let kind := if s.mathPreview && d.kind == .text then Ideil.Lang.MathScan.DocLang.ofLang d.lang
      else .none
    let math := if kind == .none && d.math.kind == .none then d.math
      else d.math.ensure kind hl.gen lines hl.startState (max (stop - 1) cur.line)
    { d with hl := { hl with visFrom := first, vis, visGen := hl.gen, bracket?, bracketKey }, math })
  |> fun s' =>
    -- math preview: an edit can change the block rows above the caret; keep the caret on screen
    if !s'.mathActive || s'.cur.math.gen == s.cur.math.gen then s' else
    let p := s'.buf.cur
    let h := (layout s').text.h
    if p.line < s'.scrollLine || p.line ≥ s'.scrollLine + h || ((s'.viewRows h).rowOf? p.line).isSome then s'
    else s'.ensureVisible

/-- `prepareFrameGroup` for the focused group and (round 4 C4) the other group's visible tab. -/
def prepareFrame (s : State) : State :=
  let s := s.prepareFrameGroup
  if s.isSplit then s.swapped.prepareFrameGroup.swapped else s

-- P3 end

-- P4 begin: the Problems tab's rows

/-- F1b (QA5-03): a document's name in the Problems tab: relative to the workspace root when
it is inside it, else the file name of an absolute path. -/
def problemLabel (s : State) (p : System.FilePath) : String :=
  let root := s.tree.root
  let abs := Path.absOf p s.tree.cwd
  if !root.toString.isEmpty && Path.isStrictlyUnder abs root then Path.relToOr abs root
  else if p.toString.startsWith "/" then p.fileName.getD p.toString else p.toString

/-- Problems: every open document's diagnostics (tab order, by position), then the build
entries about files that are not open. -/
def problems (s : State) : Array Problem := Id.run do
  let mut out : Array Problem := #[]
  for d in s.allDocs do  -- round 4 C4: both groups
    let ds := d.diagnostics.qsort fun a b => decide (a.start < b.start)
    let label := s.problemLabel d.doc.path  -- F1b (QA5-03)
    for x in ds do
      out := out.push { severity := x.severity, path := d.doc.path, label,

                        pos := x.start, message := x.message }
  for e in s.build.data.entries do
    let isOpen := if e.file.isEmpty then e.inOpenFile
      else s.allDocs.any (·.doc.path.toString == e.file)
    if isOpen then continue
    let file := (e.label.splitOn ":").headD e.label
    let line := s.build.data.lines.getD e.outLine ""
    -- `error: file:6:8: message` → `message`
    let msg := match line.splitOn (e.label ++ ": ") with
      | _ :: rest@(_ :: _) => (e.label ++ ": ").intercalate rest
      | _ => line
    out := out.push { severity := if e.isError then .error else .warning, path := e.file,
                      label := file, pos := ⟨e.line - 1, e.col⟩, message := msg }
  return out

-- P4 end

-- F12 begin
/-- Round 5 F-12 (QA8-102): what the sidebar's OUTLINE says when the tab has no symbols: nothing
on a tab that is not text (web page, Welcome, theme editor, diff, image: no outline to have);
`(symbols unavailable)` only before a text tab's first outline (no engine request); otherwise
`(no symbols)` / `(no symbols yet)`. -/
def outlineEmptyText (s : State) : Option String :=
  if !(s.cur.kind matches .text) then none else
  let noEngine := s.readOnly || s.engineLabel.startsWith "engine: off"
  let computed := s.cur.symbolsGot.isSome || s.cur.symbolsSynAt.isSome
  some (if noEngine && !computed then "   (symbols unavailable)"
    else if !s.cur.lang.hasEngine || noEngine then "   (no symbols)"  -- round 4 C1: computed, none found
    else "   (no symbols yet)")
-- F12 end

end State

end Ideil.UI
