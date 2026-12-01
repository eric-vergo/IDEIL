/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Commands
import Ideil.UI.SearchHit
import Ideil.UI.Git
import Ideil.UI.PickKind
import Ideil.UI.SessionText
import Ideil.UI.BackupText
import Ideil.UI.BlueprintFresh
import Ideil.UI.ThemeSpec
import Ideil.UI.ThemeRecipe
import Ideil.UI.ThemeImportReport
import Ideil.UI.TrustState
import Ideil.UI.Paint.Types
import Ideil.UI.ThemeCheck
import Ideil.UI.LibraryState
import Ideil.UI.Nav
import Ideil.UI.LexAhead
import Ideil.UI.Image
import Ideil.UI.VerifyBuild

/-!
# Async shell answers

`AppMsg` is what the IO shell feeds back into the reducer as `Event.app` once an
asynchronous job (`Cmd.io`) or a platform request has an answer. It lives in its own
module, below both `Ideil.UI.Event` (which defines `Event`, whose `app` carries it) and
`Ideil.UI.State` (whose `Cmd` names the jobs it answers), so neither import makes a cycle.

## References

* `docs/design/frame-pacing.md`: the event vocabulary.
-/

namespace Ideil.UI

/-- Raw bytes for the terminal panel's messages and jobs (`ByteArray` has no `Repr`). -/
structure Bytes where
  /-- The bytes. -/
  data : ByteArray
deriving Inhabited

instance : BEq Bytes := ⟨fun a b => a.data == b.data⟩
instance : Repr Bytes := ⟨fun b _ => s!"<{b.data.size} bytes>"⟩

/-- An answer for the reducer from the shell: a job's result, a platform event (a menu command,
documents sent to the app, a web view's event). The reducer handles each in `Ideil.UI.update`'s
`.app` case; most name the `AppJob` they answer. -/
inductive AppMsg where
  /-- A directory listing for the file tree: `(name, isDir)` entries. -/
  | dirLoaded (path : System.FilePath) (entries : Array (String × Bool))
  /-- Workspace scan for quick open: relative paths. -/
  | treeScanned (paths : Array String)
  /-- Platform clipboard contents (answer to `Cmd.requestPaste`). -/
  | clipboard (text : String)
  /-- The GUI font changed size; the grid is now `cols × rows`. -/
  | fontChanged (cols rows : Nat)
  /-- The crash-recovery copy of `path` (its disk bytes), `none` when there is none. -/
  | recoveryLoaded (path : System.FilePath) (text : Option String)
  /-- A command from the macOS menu bar (`IdeilGui.Menu`); the reducer closes any open
  mode or overlay first, then runs it as a key would. -/
  | command (c : Command)
  /-- The theme file was written (`Cmd.io (.saveTheme spec)`). -/
  | themeSaved (ok : Bool) (path : String := "theme.conf")
  /-- The UI config file was written (`Cmd.io (.saveConfig cfg)`). -/
  | configSaved (ok : Bool) (path : String := "~/.config/ideil/config")
  /-- The terminal panel's shell `id` was started (`ok`), or failed with `err`. -/
  | ptySpawned (id : Nat) (ok : Bool) (err : String)
  /-- Output of shell `id` (one tick's read, at most 4 MB). -/
  | ptyOutput (id : Nat) (bytes : Bytes)
  /-- Shell `id` ended (its pty reached end of stream) with exit status `code`. -/
  | ptyExited (id : Nat) (code : UInt32)
  /-- A command (not the shell itself) holds shell `id`'s terminal, or no longer. -/
  | ptyBusy (id : Nat) (busy : Bool)
  /-- Search job `id` is running: the hits `hits` of the files up to `upTo` (the walk's order),
  `done` of `total` files searched so far. -/
  | searchBatch (id : Nat) (hits : Array SearchHit) (upTo : System.FilePath) (done total : Nat)
  /-- Search job `id` ended: the hits not sent in a batch yet (`truncated`: the cap was reached,
  or a regular expression's step budget cut a line). -/
  | searchDone (id : Nat) (hits : Array SearchHit) (truncated : Bool)
  /-- The find bar's search job `id` (`AppJob.findSearch`): the matches `hits` of the lines it
  searched since its previous batch, up to line `upTo`; `done` at its end, `capped` when `Find.cap`
  stopped it, `cut` lines the regular expression's step budget cut short. -/
  | findBatch (id : Nat) (hits : Array (Ideil.Core.Pos × Ideil.Core.Pos)) (upTo : Nat)
      (done capped : Bool) (cut : Nat)
  /-- `files` other `.lean` files mention `name` (for the message `msg`). -/
  | mentions (msg : String) (name : String) (files : Nat)
  /-- Replace job `id` changed `hits` matches in `files` files on disk. -/
  | replacedOnDisk (id : Nat) (files hits : Nat)
  /-- The answer of status job `id` (`Ideil/UI/Git.lean`). -/
  | gitStatus (id : Nat) (ans : GitAnswer)
  /-- Diff job `id`: the `-U0` hunks of `path` against HEAD (empty when none / failed). -/
  | gitDiff (id : Nat) (path : System.FilePath) (hunks : Array Hunk)
  /-- `path`'s text at HEAD, `none` when not in git / no HEAD version. -/
  | gitShown (path : System.FilePath) (text? : Option String)
  /-- `git <args>` for `what` (`commit`, `stash`) exited with `code`; its output. -/
  | gitDone (what : String) (code : Nat) (output : String)
  /-- The text of `path` (`AppJob.readFile`), `none` when it could not be read. -/
  | fileRead (path : System.FilePath) (text? : Option String)
  /-- The image probe `id` of `path` ended (`App.Files.probeImage`): the header's information, or
  `none` and the sentence that says why no image tab opens. -/
  | imageProbed (id : Nat) (path : System.FilePath) (info? : Option ImageInfo) (why : String)
  /-- The image files whose size or modification time changed since their tabs' probes read them
  (`App.Files.pollImages`), each with the number of the probe that reads it again. -/
  | imagesChanged (changes : Array (System.FilePath × Nat))
  /-- The answer of `AppJob.pickPath` (a native dialog, or `.unsupported`). -/
  | pathPicked (kind : PickKind) (r : PickResult)
  /-- `AppJob.recordProject` wrote the recent-projects file (`ok`). -/
  | projectRecorded (ok : Bool)
  /-- `AppJob.saveCommandMru` finished (`false`: not written). -/
  | commandMruSaved (ok : Bool)
  /-- `AppJob.loadSession root`: the session saved for `root` (`none`: none, or
  sessions off), with the tabs whose file is gone dropped (`missing` of them). -/
  | sessionLoaded (root : System.FilePath) (sess? : Option Session) (missing : Nat)
  /-- `AppJob.loadBackups root`: the recovery copies of `root` with their files as on disk now,
  and the copies refused (`name: reason`), set aside. -/
  | backupsLoaded (root : System.FilePath) (items : Array RestoreItem) (bad : Array String)
  /-- `AppJob.saveSession` finished (`false`: not written; `path` the file). -/
  | sessionSaved (ok : Bool) (path : String)
  /-- Documents sent to the running GUI (`open -a IDEiL x`, a Dock / Finder drop),
  each with `true` for a folder: a folder becomes the workspace, a file opens. -/
  | openPaths (paths : Array (System.FilePath × Bool))
  /-- The folder typed in the path prompt does not exist (`AppJob.checkPath`). -/
  | pathMissing (path : System.FilePath)
  /-- The session file of the new root was ignored (`reason`) and moved aside. -/
  | sessionIgnored (reason : String)
  /-- An event of web tab `id` (`Backend.webViewPoll`, `kind\tid\targ` lines: `nav`, `done`,
  `title`, `fail` with a URL, `jump` (the `Lean` button or a `lean:` / `ideil:` link), `focus`,
  `dock`, `closed`), or one of the shell's: `viewerOpened`, `viewerOff`, `unsupported` (no
  viewer: the browser) and `viewerEnded` with `id` 0, and the terminal's standalone viewer's
  events as `viewer-<kind>`. -/
  | webEvent (kind : String) (id : Nat) (arg : String)
  /-- `AppJob.serveSite`: the site's URL (`none`: the server could not start, `err`) and what
  the site's own record says of its marks (`marks`, read when it was served; not known when not
  read). -/
  | siteServed (dir : System.FilePath) (url? : Option String) (err : String)
      (marks : SiteMarks := .unknown "its record was not read")
  /-- `AppJob.findNode`: the node's page (relative to the site) and anchor. -/
  | revealFound (name : String) (loc? : Option (String × String))
  /-- `AppJob.findReadyPage`: the site's "Ready to Prove" page (relative), if any. -/
  | readyPageFound (page? : Option String)
  /-- `AppJob.loadScratchHistory`: the saved scratchpad history (oldest first). -/
  | scratchHistoryLoaded (lines : Array String)
  /-- `AppJob.saveScratchHistory` finished (`false`: not written). -/
  | scratchHistorySaved (ok : Bool)
  /-- `AppJob.createFile` / `createDir` finished (`err` when not `ok`). -/
  | pathCreated (path : System.FilePath) (isDir ok : Bool) (err : String := "")
  /-- `AppJob.renamePath` finished. -/
  | pathRenamed (src dst : System.FilePath) (ok : Bool) (err : String := "")
  /-- `AppJob.deletePath` finished. -/
  | pathDeleted (path : System.FilePath) (ok : Bool) (err : String := "")
  /-- `AppJob.deletePath` to the Trash failed (`err`); nothing was deleted. -/
  | pathTrashFailed (path : System.FilePath) (err : String)
  /-- `AppJob.findDecl`: where declaration `name` is (`(path, 0-based line)`). -/
  | declFound (name : String) (loc? : Option (System.FilePath × Nat))
  /-- `AppJob.scanSorries root`: every `sorry` on disk under `root` (an answer for
  another root is stale and dropped). -/
  | sorriesScanned (root : System.FilePath) (hits : Array SorryHit)
  /-- `AppJob.readTexMacros root stamp`: the project's TeX macros (name and body) and the stamp of
  the files they were read from; `none`: the files are unchanged since the stamp asked with. An
  answer for another root is stale and dropped. -/
  | texMacrosRead (root : String) (stamp : UInt64) (defs? : Option (Array (String × String)))
  /-- `AppJob.blueprintCheck root why`: the site against its sources. -/
  | blueprintChecked (why : CheckWhy) (v : BlueprintVerdict)
  /-- `AppJob.readThemeFile`: the theme file's spec (`none`: no file, or
  `IDEIL_THEME=off`) and its path (empty with no theme file). -/
  | themeRead (spec? : Option ThemeSpec) (path : String)
  /-- `AppJob.serveDocs`: the manual's URL (`none`: no manual or no server, `err` says why) and
  the bundled books served with it (their paths below the URL, `reference`). -/
  | docsServed (url? : Option String) (err : String) (books : List String := [])
  /-- `AppJob.pageDecls`: each node of web tab `id`'s page `page` with its
  `data-lean-decls` names, in page order. -/
  | webDecls (id : Nat) (page : String) (decls : Array (String × Array String))
  /-- `AppJob.findOwnSource`: the file of IDEiL's own source under `root` (empty: no source
  tree) and the 0-based line, or `none` when the link names no such file. -/
  | ownSourceFound (rel : String) (root : String) (loc? : Option (System.FilePath × Nat))
  /-- The shell got quit signal `sig` (SIGTERM, SIGHUP, SIGINT; `Ideil.Rt.Signal`): quit now,
  without the unsaved-changes prompt (the dirty tabs' recovery copies are written first); the
  quit writes the settings and the session as a normal quit does. -/
  | signalQuit (sig : Nat)
  /-- The terminal answered the start-up colour query (`Ideil.Term.ColorQuery`): its default
  foreground and background and 16 palette entries as palette words, an unanswered entry 0. -/
  | termColors (words : Array UInt32)
  /-- The GUI read the system's appearance, `light` or dark, and it changed (or was read for
  the first time): while the theme follows the macOS appearance the matching theme is applied
  (`State.followSystem`). -/
  | appearance (light : Bool)
  -- workspace trust (`Ideil/UI/RunTrust.lean`)
  /-- `AppJob.checkTrust`: the subjects of the path asked about and their levels. -/
  | trustChecked (info : TrustInfo)
  /-- `AppJob.grantTrust`: the subjects recorded as trusted (`ok = false`: no trust file, or it
  could not be written). -/
  | trustGranted (paths : Array String) (ok : Bool)
  /-- `AppJob.revokeTrust`: the records removed (`ok = false`: no trust file, or it could not be
  written). -/
  | trustRevoked (records : Array String) (ok : Bool)
  /-- `AppJob.rememberRestricted`: **Stay restricted** remembered for `paths` (`ok = false`: no
  file for it, it could not be written, or a path cannot be recorded). -/
  | restrictedRemembered (paths : Array String) (ok : Bool)
  /-- `AppJob.forgetRestricted`: the remembered choice of `paths` forgotten (`ok = false`: no file
  for it, or it could not be written). -/
  | restrictedForgotten (paths : Array String) (ok : Bool)
  -- the auto-blueprint (`Ideil/UI/RunAutoBlueprint.lean`)
  /-- `AppJob.autoBlueprint root` finished (`ok = false`: refused or failed); `message` is the
  message line's text. -/
  | autoBlueprintDone (root : System.FilePath) (ok : Bool) (message : String)
  /-- `AppJob.scaffold` ended: the blueprint's folder when it was written (`none`: nothing was), and
  the message line's text. -/
  | scaffoldDone (root : System.FilePath) (dir? : Option System.FilePath) (message : String)
  /-- `AppJob.scaffold` found the folder `dir` taken and wrote nothing; `free` is a free name to
  ask the user about. -/
  | scaffoldAsk (root dir : System.FilePath) (free : String)
  /-- `AppJob.comparatorMigrate root apply` ended: whether the generator's migration (its dry run
  unless `apply`) succeeded, and its lines, or the one line that says why it did not run. -/
  | comparatorMigrated (root : System.FilePath) (apply ok : Bool) (lines : Array String)
  -- the generated blueprint site (`Ideil/UI/RunCodeSite.lean`)
  /-- `AppJob.codeSite root` finished: `ok`, refused by workspace trust, the message line's text,
  the site's pages when it was generated, and the message's short form (empty: none;
  `Project.SiteGenerator.replayShort?`, `State.withMessageShort`). -/
  | codeSiteDone (root : System.FilePath) (ok refused : Bool) (message : String)
      (dir? : Option System.FilePath) (short : String := "")
  /-- `AppJob.codeSiteCheck root`: the project has a Verso blueprint (`verso`); its generated
  site's pages when there is one, why it is out of date (`none`: up to date), and the source files
  of the project's Comparator challenges (a save of one asks for a check). -/
  | codeSiteChecked (root : System.FilePath) (verso : Bool) (dir? : Option System.FilePath)
      (stale? : Option SiteStale) (challenges : Array System.FilePath := #[])
  /-- `AppJob.codeSite root`: another running generation of the project holds its generation lock
  (`who` names it); this one did not start (`Ideil.Project.CodeSite.withGenerationLock`). -/
  | codeSiteBusy (root : System.FilePath) (who : String)
  /-- `AppJob.codeSite root`: a line the generator printed about its kernel replay while it runs
  (`Project.SiteGenerator.replayPrefix`: its start, a module, its end), and the short form of
  its clause when it has one (empty: none; `Project.SiteGenerator.replayShort?`). -/
  | codeSiteProgress (root : System.FilePath) (line : String) (short : String := "")
  -- the theme designer's preview (`Ideil/UI/ThemePreview/Kick.lean`)
  /-- `AppJob.themeOwner`: the owner column of the visible scene `scene`, made for owner key
  `ownerKey`, with the real frame's shape digest `shape` (merged only into a map of that shape). -/
  | themeOwner (ownerKey : UInt64) (scene : Scene.Id) (shape : UInt64)
      (owners : Paint.OwnerColumn)
  /-- `AppJob.themeProbe`: the measured pairs of every scene, made for the probe keys `keys`. -/
  | themePairs (keys : UInt64 × UInt64) (pairs : Array Paint.Pair)
  /-- `AppJob.themeReach`: the merged boxes of the selection's reach, made for `key`
  (`ThemePreview.ReachKey.digest`). -/
  | themeReach (key : UInt64) (boxes : Array Paint.Box)
  /-- `AppJob.themeMap`: the decoded value probe of the visible scene and its frame's shape digest,
  made for `key` (`ThemePreview.mapDigest`). -/
  | themeMap (key : UInt64) (map : Paint.SlotMap) (shape : UInt64)
  /-- `AppJob.themeRecipe`: the designer's recipe for the theme of digest `key`, and the slots
  whose line in the theme file was edited outside the designer (now overrides). -/
  | themeRecipe (key : UInt64) (recipe : ThemeRecipe) (editedOutside : Array ThemeSlot)
  /-- `AppJob.themeWork`: the work of the designer's edit asked for with `key`. -/
  | themeWork (key : UInt64) (work : ThemeRecipe.Work)
  /-- `AppJob.themeDepth`: every scene's pairs at a reduced colour depth, made for `key`
  (`ThemeCheck.depthKey`). -/
  | themeDepth (key : UInt64) (pairs : Array ThemeCheck.DepthPair)
  -- a VS Code colour theme imported or exported
  /-- `AppJob.importTheme`: the imported theme and its counts (`none`: the file `path` cannot be
  imported, and `err` says why). -/
  | themeImported (path : System.FilePath) (result? : Option (ThemeSpec × ThemeImportReport))
      (err : String)
  /-- `AppJob.exportTheme`: whether the file was written, and the message to show. -/
  | themeExported (ok : Bool) (msg : String)
  /-- `AppJob.exportTheme`: a colour theme is already at `path` (`link`: the path is a symbolic
  link to one); nothing was written, the user is asked whether to replace it. -/
  | themeExportAsk (path : System.FilePath) (link : Bool)
  -- the Library (`Ideil/UI/RunLibrary.lean`)
  /-- `AppJob.libraryScan`: the catalogue, the downloads and the Library's folder. -/
  | libraryScanned (scan : LibraryScan)
  /-- A running `AppJob.libraryFetch` of item `id`: git's phase and its percentage. -/
  | libraryProgress (id : String) (phase : String) (pct : Nat)
  /-- `AppJob.libraryFetch` or `libraryRemove` of item `id` ended (`ok = false`: refused, failed
  or cancelled; nothing changed); `message` is the message line's text, `inst?` the new download. -/
  | libraryDone (id : String) (op : LibraryOp) (ok : Bool) (message : String)
      (inst? : Option LibraryInstalled := none)
  /-- `AppJob.leanOutline path gen job`: the syntactic outline of text version `gen` of the tab
  of `path` that asked for it as job `job`. -/
  | leanOutline (path : System.FilePath) (gen job : Nat) (symbols : Array UISymbol)
  /-- `AppJob.lexAhead path`: the lexer states and math spans of the tab of `path` to the end of
  its text, for the version and the job the answer names. -/
  | lexAhead (path : System.FilePath) (answer : LexAhead.Answer)
  /-- `AppJob.outlineMerge path gen job`: the engine outline of the tab of `path` merged with the
  syntactic one, for text version `gen`, asked for as job `job`. -/
  | outlineMerge (path : System.FilePath) (gen job : Nat) (symbols : Array UISymbol)
  /-- `AppJob.symbolAt`: open the workspace symbol at `pos` of `path` (codepoint column). -/
  | symbolTarget (path : System.FilePath) (pos : Ideil.Core.Pos) (readOnly : Bool)
  -- Verify This Build (`Ideil/UI/RunVerify.lean`)
  /-- A running `AppJob.verifyBuild run`: how far it is. -/
  | verifyProgress (run : Nat) (p : VerifyBuild.Progress)
  /-- `AppJob.verifyBuild run` ended: its report (cancelled, could not run, or the groups). -/
  | verifyDone (run : Nat) (r : VerifyBuild.Report)

deriving Repr, BEq, Inhabited

end Ideil.UI
