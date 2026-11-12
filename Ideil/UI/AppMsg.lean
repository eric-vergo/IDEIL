import Ideil.UI.Commands
import Ideil.UI.SearchHit
import Ideil.UI.Git
import Ideil.UI.PickKind
import Ideil.UI.SessionText
import Ideil.UI.BlueprintFresh  -- round 5 B9
import Ideil.UI.ThemeSpec  -- round 5 F-12

/-!
# Async shell answers

`AppMsg` is what the IO shell feeds back into the reducer as `Event.app` once an
asynchronous job (`Cmd.io`) or a platform request has an answer. It lives in its own
module, below both `Ideil.Term.Input` (which defines `Event`) and `Ideil.UI.State`
(which re-exports it), so `State` can import `Input` without a cycle
(docs/decisions/WP2-A-events.md).
-/

namespace Ideil.UI

/-- WP3-T3: raw bytes for the terminal panel's messages and jobs (`ByteArray` has no `Repr`). -/
structure Bytes where
  data : ByteArray
deriving Inhabited

instance : BEq Bytes := ⟨fun a b => a.data == b.data⟩
instance : Repr Bytes := ⟨fun b _ => s!"<{b.data.size} bytes>"⟩

inductive AppMsg where
  /-- A directory listing for the file tree: `(name, isDir)` entries. -/
  | dirLoaded (path : System.FilePath) (entries : Array (String × Bool))
  /-- Workspace scan for quick open: relative paths. -/
  | treeScanned (paths : Array String)
  /-- Platform clipboard contents (answer to `Cmd.requestPaste`). -/
  | clipboard (text : String)
  /-- The GUI font changed size; the grid is now `cols × rows`. -/
  | fontChanged (cols rows : Nat)
  /-- F1b: the crash-recovery copy of `path` (its disk bytes), `none` when there is none. -/
  | recoveryLoaded (path : System.FilePath) (text : Option String)
  /-- WP3-U3: a command from the macOS menu bar (`IdeilGui.Menu`); the reducer closes any open
  mode or overlay first, then runs it as a key would. -/
  | command (c : Command)
  /-- WP3-U10a: the theme file was written (`Cmd.io (.saveTheme spec)`). -/
  | themeSaved (ok : Bool) (path : String := "theme.conf")
  /-- WP3-U9: the UI config file was written (`Cmd.io (.saveConfig cfg)`). -/
  | configSaved (ok : Bool) (path : String := "~/.config/ideil/config")
  /-- WP3-T3: the terminal panel's shell `id` was started (`ok`), or failed with `err`. -/
  | ptySpawned (id : Nat) (ok : Bool) (err : String)
  /-- WP3-T3: output of shell `id` (one tick's read, at most 256 KB). -/
  | ptyOutput (id : Nat) (bytes : Bytes)
  /-- WP3-T3: shell `id` ended (its pty reached end of stream) with exit status `code`. -/
  | ptyExited (id : Nat) (code : UInt32)
  /-- F-1 (QA6-121): a command (not the shell itself) holds shell `id`'s terminal, or no longer. -/
  | ptyBusy (id : Nat) (busy : Bool)
  /-- WP3-U5: the answer of search job `id` (`truncated`: the 2000-hit cap was reached). -/
  | searchDone (id : Nat) (hits : Array SearchHit) (truncated : Bool)
  /-- F (QA6-503): `files` other `.lean` files mention `name` (for the message `msg`). -/
  | mentions (msg : String) (name : String) (files : Nat)
  /-- WP3-U5: replace job `id` changed `hits` matches in `files` files on disk. -/
  | replacedOnDisk (id : Nat) (files hits : Nat)
  /-- WP3-U6: the answer of status job `id` (`Ideil/UI/Git.lean`). -/
  | gitStatus (id : Nat) (ans : GitAnswer)
  /-- WP3-U6: diff job `id`: the `-U0` hunks of `path` against HEAD (empty when none / failed). -/
  | gitDiff (id : Nat) (path : System.FilePath) (hunks : Array Hunk)
  /-- WP3-U6 (for U7): `path`'s text at HEAD, `none` when not in git / no HEAD version. -/
  | gitShown (path : System.FilePath) (text? : Option String)
  /-- WP3-U6: `git <args>` for `what` (`commit`, `stash`) exited with `code`; its output. -/
  | gitDone (what : String) (code : Nat) (output : String)
  /-- WP3-U7: the text of `path` (`AppJob.readFile`), `none` when it could not be read. -/
  | fileRead (path : System.FilePath) (text? : Option String)
  /-- WP4-W1: the answer of `AppJob.pickPath` (a native dialog, or `.unsupported`). -/
  | pathPicked (kind : PickKind) (r : PickResult)
  /-- WP4-W1: `AppJob.recordProject` wrote the recent-projects file (`ok`). -/
  | projectRecorded (ok : Bool)
  /-- Round 4 W3: `AppJob.saveCommandMru` finished (`false`: not written). -/
  | commandMruSaved (ok : Bool)
  /-- Round 4 W2: `AppJob.loadSession root`: the session saved for `root` (`none`: none, or
  sessions off), with the tabs whose file is gone dropped (`missing` of them). -/
  | sessionLoaded (root : System.FilePath) (sess? : Option Session) (missing : Nat)
  /-- Round 4 W2: `AppJob.saveSession` finished (`false`: not written; `path` the file). -/
  | sessionSaved (ok : Bool) (path : String)
  /-- F-1 (QA7-101): documents sent to the running GUI (`open -a IDEiL x`, a Dock / Finder drop),
  each with `true` for a folder: a folder becomes the workspace, a file opens. -/
  | openPaths (paths : Array (System.FilePath × Bool))
  /-- F-1 (QA7-103): the folder typed in the path prompt does not exist (`AppJob.checkPath`). -/
  | pathMissing (path : System.FilePath)
  /-- F-1 (QA7-106): the session file of the new root was ignored (`reason`) and moved aside. -/
  | sessionIgnored (reason : String)
  /-- Round 4 B3: the web window (`Backend.webPoll`, `kind\turl` lines) or the shell: `nav`,
  `done`, `fail` with a URL, `jump` (the `Lean` button or a `lean:` / `ideil:` link), `closed`
  with the frame `x y w h`, `opened` (the shell showed it), `unsupported` (no web window).
  Round 5 B8: `id` is the web tab (`Backend.webViewPoll`, `kind\tid\targ` lines: `nav`, `done`,
  `title`, `fail`, `jump`, `focus`, `dock`, `closed`); 0 is the round-4 web window. -/
  | webEvent (kind : String) (id : Nat) (arg : String)
  -- B8 begin
  /-- Round 5 B8: `AppJob.serveSite`: the site's URL (`none`: the server could not start, `err`). -/
  | siteServed (dir : System.FilePath) (url? : Option String) (err : String)
  /-- Round 5 B8: `AppJob.findNode`: the node's page (relative to the site) and anchor. -/
  | revealFound (name : String) (loc? : Option (String × String))
  -- B8 end
  -- B7 begin
  /-- Round 5 B7: `AppJob.findReadyPage`: the site's "Ready to Prove" page (relative), if any. -/
  | readyPageFound (page? : Option String)
  -- B7 end
  -- B6 begin
  /-- Round 4 B6: `AppJob.loadScratchHistory`: the saved scratchpad history (oldest first). -/
  | scratchHistoryLoaded (lines : Array String)
  /-- Round 4 B6: `AppJob.saveScratchHistory` finished (`false`: not written). -/
  | scratchHistorySaved (ok : Bool)
  -- B6 end
  -- M2 begin
  /-- Round 4 M2: `AppJob.createFile` / `createDir` finished (`err` when not `ok`). -/
  | pathCreated (path : System.FilePath) (isDir ok : Bool) (err : String := "")
  /-- Round 4 M2: `AppJob.renamePath` finished. -/
  | pathRenamed (src dst : System.FilePath) (ok : Bool) (err : String := "")
  /-- Round 4 M2: `AppJob.deletePath` finished. -/
  | pathDeleted (path : System.FilePath) (ok : Bool) (err : String := "")
  -- M2 end
  -- B2 begin
  /-- Round 4 B2: `AppJob.findDecl`: where declaration `name` is (`(path, 0-based line)`). -/
  | declFound (name : String) (loc? : Option (System.FilePath × Nat))
  -- B2 end
  -- B5 begin
  /-- Round 4 B5: `AppJob.scanSorries root`: every `sorry` on disk under `root` (an answer for
  another root is stale and dropped). -/
  | sorriesScanned (root : System.FilePath) (hits : Array SorryHit)
  -- B5 end
  -- B9 begin
  /-- Round 5 B9: `AppJob.blueprintCheck root why`: the site against its sources. -/
  | blueprintChecked (why : CheckWhy) (v : BlueprintVerdict)
  -- B9 end
  -- F12 begin
  /-- Round 5 F-12 (QA8-110): `AppJob.readThemeFile`: the theme file's spec (`none`: no file, or
  `IDEIL_THEME=off`) and its path (empty with no theme file). -/
  | themeRead (spec? : Option ThemeSpec) (path : String)
  -- F12 end
  -- D1 begin
  /-- `AppJob.serveDocs`: the manual's URL (`none`: no manual or no server, `err` says why). -/
  | docsServed (url? : Option String) (err : String)
  -- D1 end
  -- F2 begin
  /-- Round 6 F-2: `AppJob.pageDecls`: each node of web tab `id`'s page `page` with its
  `data-lean-decls` names, in page order. -/
  | webDecls (id : Nat) (page : String) (decls : Array (String × Array String))
  -- F2 end
  /-- `AppJob.findOwnSource`: the file of IDEiL's own source under `root` (empty: no source
  tree) and the 0-based line, or `none` when the link names no such file. -/
  | ownSourceFound (rel : String) (root : String) (loc? : Option (System.FilePath × Nat))

deriving Repr, BEq, Inhabited

end Ideil.UI
