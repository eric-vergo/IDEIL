/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.SaveCheck
import Ideil.UI.AppMsg
import Ideil.UI.Find
import Ideil.UI.UiText

/-!
# Shell commands

What the reducer asks the IO shell to do: `Cmd` (save, open a file, build, restart the engine,
clipboard, title, ...), the asynchronous jobs `AppJob` behind `Cmd.io` (their answers come back
as `Event.app`) and `BlueprintOp`, the blueprint operations for the engine bridge. Both front ends
run them through the same `Ideil.UI.runCmds` (`App/Commands.lean`, `App/Jobs.lean`).

The bottom of the `State` modules: it needs none of the others.

## Implementation notes

A job's docstring names its answer, the `AppMsg` the shell sends back. "Synchronous" means the
shell does the work before it runs the next command (small files that must be written before a
quit, native dialogs); every other job runs in a task whose answer `drainJobs` hands to the
reducer on a later tick.
-/

namespace Ideil.UI

open Ideil.Core

/-- An asynchronous shell job, the payload of `Cmd.io`; `Ideil.UI.runJob` runs it and most answer
with an `Event.app`. -/
inductive AppJob where
  /-- List the directory `path` for the file tree (answer: `AppMsg.dirLoaded`). -/
  | listDir (path : System.FilePath)
  /-- Walk the workspace under `root` for quick open, with its ignore rules (answer:
  `AppMsg.treeScanned`). -/
  | scanWorkspace (root : System.FilePath)
  /-- Set the GUI's editor font size to `px` points (zoom; the answer, `AppMsg.fontChanged` with
  the new grid size, comes only from a front end that can change it). -/
  | setFontSize (px : Nat)
  /-- Read the recovery copy of `path` (answer: `AppMsg.recoveryLoaded`). -/
  | readRecovery (path : System.FilePath)
  /-- Write the theme file, `theme.conf` in the settings directory, with the recipe the theme
  designer would save for `spec` (`ThemeFile.saveRecipeFor`; answer: `AppMsg.themeSaved`). -/
  | saveTheme (spec : ThemeSpec)
  /-- Write the UI config, `~/.config/ideil/config` (synchronous; answer: `AppMsg.configSaved`). -/
  | saveConfig (cfg : UIConfig)
  /-- Start the terminal panel's shell `id` in `cwd` on a `cols × rows` pty, closing the one
  running (answer: `AppMsg.ptySpawned`; then `ptyOutput` / `ptyExited` from `App.drainTerminal`). -/
  | spawnShell (id : Nat) (cwd : System.FilePath) (cols rows : Nat)
  /-- Write `bytes` to shell `id`'s pty (no answer; ignored when `id` is not the running one). -/
  | ptyInput (id : Nat) (bytes : Bytes)
  /-- Resize shell `id`'s pty to `cols × rows` cells (no answer). -/
  | ptyResize (id : Nat) (cols rows : Nat)
  /-- End shell `id` (answer: `AppMsg.ptyExited` with its exit code). -/
  | ptyKill (id : Nat)
  /-- Search the files under `root` for `q` (answers: `AppMsg.searchBatch id` while it runs, then
  `AppMsg.searchDone id`); a search with a newer `id` stops this one. -/
  | searchFiles (id : Nat) (root : System.FilePath) (q : SearchQuery)
  /-- Stop the running search in files (no answer): its older answers are dropped as well. -/
  | searchCancel
  /-- Search `lines` for `q` for the find bar, in a task (answers: `AppMsg.findBatch id`, one
  batch every `Find.batchLines` lines, the last with `done`); a newer search or `findCancel` stops
  it. -/
  | findSearch (id : Nat) (lines : Array String) (q : SearchQuery)
  /-- Stop the find bar's running search (no answer). -/
  | findCancel
  /-- Let go of a tab's replaced outline (`old`, a large file's symbols) on a job thread a moment
  later, so its many objects are freed there rather than in the frame that replaced it (no
  answer). -/
  | releaseSymbols (old : Array (Array UISymbol))
  /-- Count the `.lean` files under `root` (not `exclude`) that mention `name`
  (answer: `AppMsg.mentions msg name n`; `msg` is the message the count completes). -/
  | countMentions (root : System.FilePath) (name : String) (exclude : System.FilePath)
      (msg : String)
  /-- Replace the hits `edits` (in files not open in a tab) by `r` on disk, only in files whose
  real path is inside the workspace `root` (answer: `AppMsg.replacedOnDisk id`). -/
  | replaceInFiles (id : Nat) (root : System.FilePath) (edits : Array SearchHit) (r : String)
      (q : SearchQuery := {})
  /-- `git status` in `root` (answer: `AppMsg.gitStatus id`). -/
  | gitStatus (id : Nat) (root : System.FilePath)
  /-- `git diff -U0 HEAD -- path` (answer: `AppMsg.gitDiff id path`). -/
  | gitDiff (id : Nat) (root path : System.FilePath)
  /-- `git show HEAD:path`, the base of a diff against the last commit (answer:
  `AppMsg.gitShown path`). -/
  | gitShow (root path : System.FilePath)
  /-- `git <args>` in `root` for `what` (answer: `AppMsg.gitDone what`). -/
  | gitRun (root : System.FilePath) (args : Array String) (what : String)
  /-- Read `path` as text for a diff (answer: `AppMsg.fileRead path`). -/
  | readFile (path : System.FilePath)
  /-- The theme designer's Save: the theme file in use, as `saveTheme`, with the designer's recipe
  (`recipe?`) as its `#@` lines (nothing with `IDEIL_THEME=off`; answer: `AppMsg.themeSaved`). -/
  | saveThemeHome (spec : ThemeSpec) (recipe? : Option ThemeRecipe := none)
  /-- A native Open Folder / Open File dialog starting in `startDir` (synchronous in the
  GUI; answer: `AppMsg.pathPicked`). -/
  | pickPath (kind : PickKind) (startDir : System.FilePath)
  /-- Check a path typed in the path prompt: a folder must exist (answer: `AppMsg.openPaths`
  when it is a directory, else `AppMsg.pathMissing`); a file opened with no folder open brings
  its project (or its folder, `Tree.rootOfDir`) first (answer: `AppMsg.openPaths`). -/
  | checkPath (kind : PickKind) (path : System.FilePath)
  /-- Write the recent-projects file (`State.recentProjects`, `root` first; answer:
  `AppMsg.projectRecorded`). -/
  | recordProject (root : System.FilePath)
  /-- Write the recent-files list as given (an entry was forgotten; no answer). -/
  | saveRecent (files : Array System.FilePath)
  /-- Write the recent-projects list as given (an entry was forgotten; no answer). -/
  | saveProjects (dirs : Array System.FilePath)
  /-- Write the recently used command keys to `~/.config/ideil/commands` (synchronous; answer:
  `AppMsg.commandMruSaved`). -/
  | saveCommandMru (keys : Array String)
  /-- Read the session of `root` and drop its missing files (synchronous; answer:
  `AppMsg.sessionLoaded`, after `AppMsg.sessionIgnored` when the file was not used). -/
  | loadSession (root : System.FilePath)
  /-- Read the recovery copies of `root` and their files as on disk now (answer:
  `AppMsg.backupsLoaded`). -/
  | loadBackups (root : System.FilePath)
  /-- Write the session file of `sess.root` (synchronous, so the save before a
  quit lands; answer: `AppMsg.sessionSaved`). -/
  | saveSession (sess : Session)
  /-- Write the scratchpad history (`~/.config/ideil/scratch`; synchronous; answer:
  `AppMsg.scratchHistorySaved`). -/
  | saveScratchHistory (lines : Array String)
  /-- Read the scratchpad history (synchronous; answer: `AppMsg.scratchHistoryLoaded`). -/
  | loadScratchHistory
  /-- Create an empty file for the Explorer's New File (fails when it exists; answer:
  `AppMsg.pathCreated`). -/
  | createFile (path : System.FilePath)
  /-- Create a directory for the Explorer's New Folder (answer: `AppMsg.pathCreated`). -/
  | createDir (path : System.FilePath)
  /-- Rename or move `src` to `dst` (fails when `dst` exists; answer: `AppMsg.pathRenamed`). -/
  | renamePath (src dst : System.FilePath)
  /-- Move a file or a directory tree to the Trash (`toTrash`; a failure is answered with
  `AppMsg.pathTrashFailed` and nothing is deleted), or delete it for good, never following a
  symbolic link out of it (`Ideil.Rt.IO.removeAll`; answer: `AppMsg.pathDeleted`). -/
  | deletePath (path : System.FilePath) (toTrash : Bool)
  /-- Find declaration `name` in the `.lean` files under `root`
  (`Project.Search.findDecl`; answer: `AppMsg.declFound`). -/
  | findDecl (root : System.FilePath) (name : String)
  /-- Scan the `.lean` files under `root` for `sorry` (`Project.Search.sorryHits`;
  answer: `AppMsg.sorriesScanned root`). -/
  | scanSorries (root : System.FilePath)
  /-- The TeX macros of the project at `root` (`Project.TexMacros.load`; nothing is read when the
  folder is in restricted mode, nor when the files' stamp is still `stamp`; answer:
  `AppMsg.texMacrosRead`). -/
  | readTexMacros (root : System.FilePath) (stamp : UInt64)
  /-- Web tab `id`: `back`, `forward`, `reload`, `front` (raise its window), `focus`
  (no answer; nothing in the terminal). -/
  | webTabGo (id : Nat) (verb : String)
  /-- Serve the built site `dir` in process (`Project.Serve`; one server, reused for
  the same directory; answer: `AppMsg.siteServed`). -/
  | serveSite (dir : System.FilePath)
  /-- The blueprint node of declaration `name` in the site `dir` (`data-lean-decls`
  anchors, else the manifest; answer: `AppMsg.revealFound`). -/
  | findNode (dir : System.FilePath) (name : String)
  /-- Terminal front end: show `url` in the standalone viewer (`ideil-gui --viewer`) when a
  window server is there, else answer `webEvent "unsupported"` (the browser), or `"viewerOff"`
  with `IDEIL_VIEWER=off`. Its jump events come back through `viewerNext`. -/
  | viewerOpen (url : String)
  /-- Terminal front end: the viewer's next event line (answer: `AppMsg.webEvent`, or
  `"viewerEnded"` when it exits). -/
  | viewerNext
  /-- The file of a `lean:source/<rel>:<line>:<col>` link: `<rel>` under `root`, a
  top-level directory of it (a package such as `Noperthedron/`) or `.lake/packages/*`; answer:
  `AppMsg.declFound rel (file, line - 1)`. -/
  | findSource (root : System.FilePath) (rel : String) (line : Nat)
  /-- Stop the in-process site server (no answer). -/
  | stopSite
  /-- The "Ready to Prove" page of the site `dir` (`BlueprintAnchors.readyPage`;
  answer: `AppMsg.readyPageFound`). -/
  | findReadyPage (dir : System.FilePath)
  /-- Whether the blueprint site of the workspace at `root` is up to date with its sources
  (`Project.BlueprintCache.check`; answer: `AppMsg.blueprintChecked why`). -/
  | blueprintCheck (root : System.FilePath) (why : CheckWhy)
  /-- Run script `js` in web tab `id`'s page (`tag` names it in the stub log; no
  answer; nothing in the terminal). -/
  | webTabEval (id : Nat) (tag : String) (js : String)
  /-- Read the theme file again (`ThemeFile.path`; answer: `AppMsg.themeRead`), so
  View ▸ Custom Theme applies an edit made outside IDEiL. -/
  | readThemeFile
  /-- Help: Documentation: serve the IDEiL manual in process (`Project.Docs.locate`,
  `Project.Serve` key `docs`, beside any blueprint server; synchronous; answer:
  `AppMsg.docsServed`). -/
  | serveDocs
  /-- The Lean declarations of page `rel` of the site `dir` for web tab `id`, whose
  page is `page` (`BlueprintAnchors.pageDecls`; answer: `AppMsg.webDecls`). -/
  | pageDecls (id : Nat) (dir : System.FilePath) (rel page : String)
  /-- The file of an `ideil:source/<rel>:<line>:<col>` link of the manual, in IDEiL's own source
  (`Project.OwnSource.locate`, `resolve`; answer: `AppMsg.ownSourceFound`). -/
  | findOwnSource (rel : String) (line : Nat)
  -- workspace trust (`Ideil/UI/RunTrust.lean`)
  /-- The trust subjects of `path`, a workspace root (`file = false`: its Lake workspace's root
  and its repository's top) or a Lean file (`file = true`: its Lake workspace's root, else the
  file), with their levels (`Project.Trust.subjectsOf`; answer: `AppMsg.trustChecked`). -/
  | checkTrust (path : System.FilePath) (file : Bool)
  /-- Record `paths` as trusted, the answer to the prompt's **Trust** (`Project.Trust.grant`;
  synchronous; answer: `AppMsg.trustGranted`). -/
  | grantTrust (paths : Array String)
  /-- Remove the trust `records` (`Project.Trust.revoke` each), the answer to **Stop Trusting** in
  `Workspace: Manage Trust…` (synchronous; answer: `AppMsg.trustRevoked`). -/
  | revokeTrust (records : Array String)
  /-- Remember **Stay restricted** for `paths` (`Project.Trust.rememberRestricted` each), so the
  prompt is not shown for them again (synchronous; answer: `AppMsg.restrictedRemembered`). -/
  | rememberRestricted (paths : Array String)
  /-- Forget the remembered **Stay restricted** of `paths` (`Project.Trust.forgetRestricted`
  each), from `Workspace: Manage Trust…` (synchronous; answer: `AppMsg.restrictedForgotten`). -/
  | forgetRestricted (paths : Array String)
  -- the auto-blueprint (`Ideil/UI/RunAutoBlueprint.lean`)
  /-- Read the declarations of the Lake project at `root` from its build
  (`Project.AutoBlueprint.run`: a worker started for it, which imports the project's modules and
  so runs its code; refused in restricted mode; answer: `AppMsg.autoBlueprintDone`). -/
  | autoBlueprint (root : System.FilePath)
  -- Blueprint: Create from Code (`Ideil/UI/RunScaffold.lean`)
  /-- Write a Verso blueprint for the Lake project at `root` into the new folder `folder?`
  (`blueprint` when `none`) from its generated site's data (`Project.Scaffold.create`; never into a
  folder that exists; refused in restricted mode; answer: `AppMsg.scaffoldDone`, or
  `AppMsg.scaffoldAsk` when the folder exists). -/
  | scaffold (root : System.FilePath) (folder? : Option String)
  /-- Run the blueprint generator's migration of the single-challenge Comparator layout in the
  Lake project at `root` (`Project.CodeSite.migrateComparator`): its dry run, which changes
  nothing, or with `apply` the moves themselves (only from the dialog that showed the dry run;
  refused in restricted mode; answer: `AppMsg.comparatorMigrated`). -/
  | comparatorMigrate (root : System.FilePath) (apply : Bool)
  -- the generated blueprint site (`Ideil/UI/RunCodeSite.lean`)
  /-- Generate the blueprint site of the Lake project at `root` from its build
  (`Project.CodeSite.generate`: the auto-blueprint's extraction, which runs the project's code,
  then the verso-blueprint generator; `force`: read every module again; refused in restricted
  mode; answer: `AppMsg.codeSiteDone`). -/
  | codeSite (root : System.FilePath) (force : Bool)
  /-- Stop the running generation of the site of the project at `root` (Build: Cancel;
  `Project.CodeSite.cancel`: the generator and its kernel replay end; answer: the generation's
  `AppMsg.codeSiteDone`, which says it was cancelled). -/
  | codeSiteCancel (root : System.FilePath)
  /-- Whether the project at `root` has a Verso blueprint, and whether its generated site exists
  and is up to date (`Project.CodeSite.check`: reads the build's hash files only; answer:
  `AppMsg.codeSiteChecked`). -/
  | codeSiteCheck (root : System.FilePath)
  /-- Serve the generated site `dir` of the project at `root` in process (`Project.Serve`; the
  subject of workspace trust is `root`, not the cache folder; answer: `AppMsg.siteServed`). -/
  | serveCodeSite (root dir : System.FilePath)
  -- the theme designer's preview (`Ideil/UI/ThemePreview/Kick.lean`): pure work on plain data
  /-- The owner column of scene `scene` built for front end `fe` at `size` under `spec`
  (`ThemePreview.runOwner`; answer: `AppMsg.themeOwner`). -/
  | themeOwner (scene : Scene.Id) (size : Scene.Size) (fe : ThemeSlot.FrontEnd) (spec : ThemeSpec)
      (caps : Ideil.Term.Ansi.Caps) (metrics : UiMetrics) (ownerKey : UInt64)
  /-- The measured pairs of scenes `ids` built for front end `fe` at `size` under `spec`
  (`ThemePreview.runProbe`; answer: `AppMsg.themePairs`). -/
  | themeProbe (ids : Array Scene.Id) (size : Scene.Size) (fe : ThemeSlot.FrontEnd)
      (spec : ThemeSpec) (caps : Ideil.Term.Ansi.Caps) (metrics : UiMetrics)
      (keys : UInt64 × UInt64)
  /-- The value probe of scene `scene` built for front end `fe` at `size` under `spec`, decoded
  (`ThemePreview.runMap`; answer: `AppMsg.themeMap`, made for `key`). -/
  | themeMap (scene : Scene.Id) (size : Scene.Size) (fe : ThemeSlot.FrontEnd) (spec : ThemeSpec)
      (metrics : UiMetrics) (key : UInt64)
  /-- The reach of the designer's selection in scene `scene` built for front end `fe` at `size`:
  what differs between `spec` and `nudged` (`spec` with the selection alone nudged), made for
  `key` (`ThemePreview.runReach`; answer: `AppMsg.themeReach`). -/
  | themeReach (scene : Scene.Id) (size : Scene.Size) (fe : ThemeSlot.FrontEnd)
      (spec nudged : ThemeSpec) (metrics : UiMetrics) (key : UInt64)
  /-- The theme designer's recipe for `spec` (digest `key`): the theme file's recipe when
  `fromFile` and the file's slot lines are `spec`'s, else `ThemeSpec.designRecipe` (a fit, about
  150 ms), off the main thread (answer: `AppMsg.themeRecipe`). -/
  | themeRecipe (spec : ThemeSpec) (fromFile : Bool) (key : UInt64)
      (contrast? : Option ThemeRules.Contrast)
  /-- The work of the designer's edit `edit` of `recipe` (a mode switch, the other mode generated,
  following the macOS appearance with the system light when `light?` says so, a contrast level):
  the other mode generated and the theme shown derived whole, off the main thread
  (`ThemeEditor.work`; answer: `AppMsg.themeWork`, made for `key`). -/
  | themeWork (recipe : ThemeRecipe) (edit : ThemeRecipe.Edit) (light? : Option Bool)
      (key : UInt64)
  /-- The pairs of scenes `ids` built for the terminal at `size` under `spec`, as a terminal of
  colour depth `caps` draws them, the terminal's own colours from `term?` (`ThemeCheck.runDepth`;
  answer: `AppMsg.themeDepth`). -/
  | themeDepth (ids : Array Scene.Id) (size : Scene.Size) (spec : ThemeSpec)
      (caps : Ideil.Term.Ansi.Caps) (metrics : UiMetrics) (term? : Option (Array UInt32))
      (key : UInt64)
  -- a VS Code colour theme imported or exported
  /-- Import the VS Code colour theme file `path` and the files it includes, read and mapped off
  the main thread (`Project.ThemeImport.load`; answer: `AppMsg.themeImported`). -/
  | importTheme (path : System.FilePath)
  /-- Write `spec` as a VS Code colour theme file to `path` (`Project.ThemeImport.save`); a colour
  theme already there is replaced only with `replace` (answer: `AppMsg.themeExported`, or
  `AppMsg.themeExportAsk` when one is there and `replace` is off). -/
  | exportTheme (spec : ThemeSpec) (path : System.FilePath) (replace : Bool := false)
  -- the Library (`Ideil/UI/RunLibrary.lean`)
  /-- Read the Library's catalogue, its folder and the downloads in it (`Project.Library.scan`;
  answer: `AppMsg.libraryScanned`). -/
  | libraryScan
  /-- **Get** (`update = false`) or **Update** catalogue item `item` at `ref` into the Library's
  folder: git only, in IDEiL's own folder (`Project.Library.fetch`; answers:
  `AppMsg.libraryProgress` while it runs, then `AppMsg.libraryDone`). -/
  | libraryFetch (item : LibraryItem) (ref : String) (update : Bool)
  /-- Cancel the running fetch of item `id` (no answer of its own: the fetch answers). -/
  | libraryCancel (id : String)
  /-- **Remove** item `id`'s folder `path` to the Trash and drop its trust record
  (`Project.Library.remove`; answer: `AppMsg.libraryDone`). -/
  | libraryRemove (id : String) (path : System.FilePath)
  -- Verify This Build (`Ideil/UI/RunVerify.lean`)
  /-- Check the app this program belongs to against its build manifests
  (`Project.BuildVerify.check`; answers: `AppMsg.verifyProgress` while it runs, then
  `AppMsg.verifyDone`). -/
  | verifyBuild (run : Nat)
  /-- Cancel check `run` (no answer of its own: the check answers that it was cancelled). -/
  | verifyCancel (run : Nat)
  /-- The syntactic outline (`Outline.symbols .lean`) of `lines`, text version `gen` of the tab of
  `path`, computed in a task as job `job` (`State.nextJob`): a large file's scan does not hold up
  a frame (answer: `AppMsg.leanOutline`). -/
  | leanOutline (path : System.FilePath) (gen job : Nat) (lines : Array String)
  /-- The lexer states and math spans of the tab of `path` brought to the end of its text from
  `seed` (`LexAhead.run`), in a task: the lines a frame showed from a guess (answer:
  `AppMsg.lexAhead`). -/
  | lexAhead (path : System.FilePath) (seed : LexAhead.Seed)
  /-- A large file's engine outline `eng` merged with its syntactic one (`Outline.engineMerge`:
  the scan of `lines` unless `syn?` is the shown one for this text; `current`: the answer is for
  this text), text version `gen` of the tab of `path`, in a task as job `job` (`State.nextJob`;
  answer: `AppMsg.outlineMerge`). -/
  | outlineMerge (path : System.FilePath) (gen job : Nat) (eng : Array UISymbol)
      (syn? : Option (Array UISymbol)) (current : Bool) (lines : Array String)
  /-- Line `line` of `path` read from the disk, to turn UTF-16 column `col` of a workspace symbol
  into a codepoint column (answer: `AppMsg.symbolTarget`; `readOnly` passed on). -/
  | symbolAt (path : System.FilePath) (line col : Nat) (readOnly : Bool)
deriving Repr, BEq, Inhabited

/-- What `Cmd.blueprint` asks the engine bridge to do (`Hooks.onBlueprint`). -/
inductive BlueprintOp
  /-- `vbp build` into the build slot, when the fingerprint says the site is stale. -/
  | build
  /-- `vbp build --serve`: build, then serve the site. -/
  | serve
  /-- Stop the blueprint server. -/
  | stop
  /-- Cancel the running blueprint build. -/
  | cancelBuild
  /-- `build` whatever the fingerprint says (Blueprint: Rebuild (force)). -/
  | buildForce
  /-- `build` started by IDEiL itself (a rebuild on save): clamped at utility, where `build` and
  `buildForce`, which the user starts, run at the normal priority (`Ideil.Project.buildQos`). -/
  | buildAuto
  /-- A `.lean` file of the served blueprint became the active document: a resident
  build session may elaborate it now, so its first rebuild is fast (nothing without a session). -/
  | prepare (path : String)
deriving Repr, BEq, Inhabited

/-- What the reducer asks the IO shell to do; `Ideil.UI.runCmds` runs a reducer step's commands
in order. -/
inductive Cmd where
  /-- Save the active document; a file changed on disk since it was read opens the
  `[Overwrite] [Revert] [Cancel]` dialog instead, unless the overwrite is armed. -/
  | save
  /-- Save the active untitled tab as `path`, expecting `recorded` there (`Recorded.absent`, or the
  file a Replace answer accepted): written, the tab takes the name; a file found there instead
  opens the replace question (`State.replaceDialog`), and the tab stays untitled. -/
  | saveAs (path : System.FilePath) (recorded : Ideil.Core.Recorded)
  /-- Save every dirty, writable document of both editor groups (an untitled or changed-on-disk
  one is skipped and named in the message). -/
  | saveAll
  /-- End the editor (with the terminal's viewer window and the site servers). -/
  | quit
  /-- Repaint the whole terminal (Ctrl-L, resize). -/
  | redraw
  /-- The buffer text changed; the engine should re-check it. -/
  | docChanged
  /-- Ctrl-R: restart the engine (`Hooks.onRestart`). -/
  | restartEngine
  /-- F7: run `lake build` in the workspace root (`Hooks.onBuild`). -/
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
  /-- Compare the open documents with the files on disk (`all`: every tab, else
  the active one): an unmodified tab whose file changed is reloaded, a modified one gets the
  notice once. `force`: reload the active tab even when modified (Revert File). -/
  | checkDisk (all : Bool := false) (force : Bool := false)
  /-- Open `url` (http(s), mailto) in the system's browser / mail app. -/
  | openUrl (url : String)
  /-- A blueprint operation for the engine bridge (`Hooks.onBlueprint`): `vbp build`,
  `vbp build --serve`, stop the server, cancel the running build. -/
  | blueprint (op : BlueprintOp)
deriving Repr, BEq, Inhabited

end Ideil.UI
