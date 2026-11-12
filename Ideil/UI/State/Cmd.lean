/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.AppMsg
import Ideil.UI.Find

/-!
# Shell commands

What the reducer asks the IO shell to do: `Cmd` (save, open a file, build, restart the engine,
clipboard, title, ...), the asynchronous jobs `AppJob` behind `Cmd.io` (their answers come back
as `Event.app`) and `BlueprintOp`, the blueprint operations for the engine bridge. The shells
(`Ideil.UI.App`, `IdeilGui.Loop`) run them.

The bottom of the `State` modules: it needs none of the others.
-/

namespace Ideil.UI

open Ideil.Core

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
  /-- The file of an `ideil:source/<rel>:<line>:<col>` link of the manual, in IDEiL's own source
  (`Project.OwnSource.locate`, `resolve`; answer: `AppMsg.ownSourceFound`). -/
  | findOwnSource (rel : String) (line : Nat)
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

end Ideil.UI
