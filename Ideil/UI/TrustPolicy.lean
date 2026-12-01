/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Cmd
import Ideil.UI.TrustState

/-!
# Workspace trust: what an opened folder may make IDEiL run

Pure decisions for workspace trust, kept apart from the store on disk (`Ideil.Project.Trust`)
and from the places that apply them (the job interpreter `Ideil.UI.runJob` and the engine
bridge's start path), so that properties of them can be stated and proved on their own.

**The state** (`Trust`, in `Ideil.UI.TrustState`). A folder (or a loose file) is `trusted` when
the user said so (a record in the trust store), `restricted` when trust is switched on and there
is no record, and `unchecked` when trust is switched off (`IDEIL_TRUST=off`, honoured by the test
build only): everything then runs as it did before trust existed.

**The effects** (`Effect`, `Cmd.effect`, `AppJob.effect`). Every command the reducer can emit is
classified by the most a run of it can start. Five effects run code the folder chooses: `git`
(its configuration), `lake` (its lakefile, at `lake build`), `engine` (the lakefile at
`lake setup-file`, then the file's own `#eval`, `initialize` and native libraries), `blueprint`
(`lake exe vbp`) and `site` (serving a site built inside the folder, whose pages' scripts run in
IDEiL's web view: no site from an untrusted folder is served or shown at all; IDEiL's own manual
is not the folder's and is served in any mode). The rest run none: work in IDEiL's own process
(`inProcess`), a system program IDEiL chooses on the user's action that is not given the folder's
code (`tool`: the browser, the Trash, the terminal's viewer, the Library's git in IDEiL's own
folder) and the user's own shell
(`terminal`). The
classification has no catch-all case, so a new command does not compile until it is classified.

**The decision** (`allowed`, `Trust.permits`). Restricted mode refuses exactly the five effects
that run the folder's code; trusted and unchecked allow everything. Restricted mode keeps the
tree, the editor, highlighting, search, Markdown, images, the text outline and the terminal.

**The store** (`TrustStore`). One canonical real path per line; a record covers that path and
everything below it (`TrustStore.covers`), so a folder record covers its files and a file record
covers only that file. `TrustMode.of` reads the test build's `IDEIL_TRUST` (the product passes
none): `off`, an absolute file, or unset (the default, the settings folder's file). A value that
is neither `off` nor an absolute path is not ignored: trust is then on with no record at all, so
a mistyped setting never trusts everything.

## References

* `docs/SECURITY.md` S-1; `docs/design/workspace-trust.md`.
-/

namespace Ideil.UI

/-- The most that running a command can start. -/
inductive Effect where
  /-- Work in IDEiL's own process: files, the tree, search, settings, dialogs, web tabs. -/
  | inProcess
  /-- A system program IDEiL chooses, on the user's action, given none of the folder's code: the
  browser for a link, the Trash, the terminal's viewer window, the Library's git (a download into
  IDEiL's own folder). -/
  | tool
  /-- The terminal panel's shell, the user's own. -/
  | terminal
  /-- `git` in the folder: it reads the folder's own configuration. -/
  | git
  /-- `lake build`: Lake elaborates the folder's lakefile. -/
  | lake
  /-- An elaboration: `lake setup-file` (the lakefile), then the file's own `#eval` and
  `initialize` and the native libraries its package names. -/
  | engine
  /-- A blueprint build or serve run (`lake exe vbp`): the folder's lakefile and generator. -/
  | blueprint
  /-- Serving or showing a site built inside the folder: its pages' scripts would run in IDEiL's
  web view, and the folder chose them. -/
  | site
deriving Repr, BEq, DecidableEq, Inhabited

namespace Effect

/-- The effect can run code that the folder chooses. -/
def runsFolderCode : Effect → Bool
  | .git | .lake | .engine | .blueprint | .site => true
  | .inProcess | .tool | .terminal => false

/-- The words for the effect in restricted mode's messages. -/
def noun : Effect → String
  | .inProcess => "this action"
  | .tool => "this program"
  | .terminal => "the terminal"
  | .git => "Git"
  | .lake => "Lake builds"
  | .engine => "the Lean engine"
  | .blueprint => "blueprint builds"
  | .site => "this folder's blueprint site"

end Effect

/-- What running `job` can start. -/
def AppJob.effect : AppJob → Effect
  | .gitStatus .. | .gitDiff .. | .gitShow .. | .gitRun .. => .git
  | .spawnShell .. | .ptyInput .. | .ptyResize .. | .ptyKill .. => .terminal
  | .deletePath .. | .viewerOpen .. => .tool
  -- the Library's git runs in IDEiL's own folder, its Trash takes a download IDEiL made
  | .libraryFetch .. | .libraryRemove .. => .tool
  -- `codesign --verify` of IDEiL's own app
  | .verifyBuild .. => .tool
  | .serveSite .. => .site
  | .autoBlueprint .. | .codeSite .. | .scaffold .. | .comparatorMigrate .. => .blueprint
  | .serveCodeSite .. => .site
  | .listDir .. | .scanWorkspace .. | .setFontSize .. | .readRecovery .. | .saveTheme ..
  | .saveConfig .. | .searchFiles .. | .searchCancel | .countMentions .. | .replaceInFiles ..
  | .readFile ..
  | .saveThemeHome .. | .pickPath .. | .checkPath .. | .recordProject .. | .saveRecent ..
  | .saveProjects .. | .saveCommandMru .. | .loadSession .. | .saveSession .. | .loadBackups ..
  | .saveScratchHistory .. | .loadScratchHistory | .createFile .. | .createDir .. | .renamePath ..
  | .findDecl .. | .scanSorries .. | .webTabGo .. | .findNode .. | .viewerNext
  -- a project's TeX macros: text read and handed to LeAnTeX, nothing of it is run (the job itself
  -- reads nothing in a restricted folder)
  | .readTexMacros ..
  | .findSource .. | .stopSite | .findReadyPage .. | .blueprintCheck .. | .webTabEval ..
  | .readThemeFile | .serveDocs | .pageDecls .. | .findOwnSource .. | .checkTrust ..
  | .grantTrust .. | .revokeTrust .. | .rememberRestricted .. | .forgetRestricted ..
  | .libraryScan | .libraryCancel .. | .themeOwner ..
  | .themeProbe ..
  | .themeReach ..
  | .leanOutline .. | .themeRecipe .. | .themeDepth .. => .inProcess
  | .themeWork .. | .themeMap .. => .inProcess
  | .lexAhead .. => .inProcess
  | .findSearch .. | .findCancel | .releaseSymbols .. => .inProcess
  | .outlineMerge .. => .inProcess
  | .codeSiteCheck .. | .codeSiteCancel .. => .inProcess
  -- a VS Code colour theme read or written: data only, nothing in it is run
  | .importTheme .. | .exportTheme .. => .inProcess
  | .symbolAt .. => .inProcess
  | .verifyCancel .. => .inProcess

/-- What running blueprint operation `op` can start: a build, a serve run, or a file sent to a
running build session, which elaborates it; stopping and cancelling start nothing. -/
def BlueprintOp.effect : BlueprintOp → Effect
  | .build | .serve | .buildForce | .buildAuto | .prepare _ => .blueprint
  | .stop | .cancelBuild => .inProcess

/-- What running `c` can start. A command that only hands a document to the engine bridge
(open, switch, edit, save) is `inProcess`: the bridge's start path decides about the engine
itself (`Trust.permits t .engine`), whatever command led there. -/
def Cmd.effect : Cmd → Effect
  | .restartEngine => .engine
  | .build => .lake
  | .blueprint op => op.effect
  | .io job => job.effect
  | .openUrl _ => .tool
  | .save | .saveAs .. | .saveAll | .quit | .redraw | .docChanged | .setClipboard _ | .requestPaste
  | .setTitle _ | .openFile .. | .docSwitched | .checkDisk .. => .inProcess

/-- Whether trust `t` lets `e` run: restricted mode refuses the effects that run the folder's
code, and nothing else. -/
def Trust.permits : Trust → Effect → Bool
  | .restricted, e => !e.runsFolderCode
  | .trusted, _ | .unchecked, _ => true

/-- The workspace-trust decision: command `c` may run in a folder of trust `t`. -/
def allowed (t : Trust) (c : Cmd) : Bool := t.permits c.effect

/-- `git status` also looks inside submodules (a `git` run in each, with the submodule's own
configuration) only in a folder the user trusted; otherwise only the commit a submodule is at is
compared. -/
def Trust.fullSubmodules : Trust → Bool
  | .trusted => true
  | .restricted | .unchecked => false

/-- The message for `e` refused in restricted mode. -/
def Trust.refusal (e : Effect) : String :=
  s!"Restricted mode: {e.noun} {if e == .lake || e == .blueprint then "are" else "is"} off \
    until you trust this folder"

/-- The answer a refused job gives instead of its work, so the reducer is not left waiting;
`none` for a job that has no answer or is never refused. -/
def AppJob.refusedAnswer : AppJob → Option AppMsg
  | .gitStatus id _ => some (.gitStatus id {})
  | .gitDiff id _ p => some (.gitDiff id p #[])
  | .gitShow _ p => some (.gitShown p none)
  | .gitRun _ _ what => some (.gitDone what 1 s!"error: {Trust.refusal .git}")
  | .serveSite dir => some (.siteServed dir none (Trust.refusal .site))
  | .autoBlueprint root => some (.autoBlueprintDone root false (Trust.refusal .blueprint))
  | .scaffold root _ => some (.scaffoldDone root none (Trust.refusal .blueprint))
  | .comparatorMigrate root apply =>
    some (.comparatorMigrated root apply false #[Trust.refusal .blueprint])
  | .codeSite root _ => some (.codeSiteDone root false true (Trust.refusal .blueprint) none)
  | .serveCodeSite _ dir => some (.siteServed dir none (Trust.refusal .site))
  | _ => none

/-! ## The store -/

/-- Where the trust records are (`TrustMode.of`). -/
inductive TrustMode where
  /-- Trust is switched off: every folder is `unchecked`. -/
  | off
  /-- Trust is on, with the records in this file (`none`: no file, so no record). -/
  | store (file? : Option System.FilePath)
deriving Repr, BEq, Inhabited

/-- The mode for the test build's `IDEIL_TRUST` = `env?` (`none` in the product), the settings
directory `dir?` and the default `onByDefault` (whether trust is on when the variable is unset or
empty): `off` only when `offAllowed` (the test build, `Ideil.Rt.TestHooks.trustOffAllowed`), else
as unset; an absolute path, that file; unset or empty, `<dir>/trust` when on by default, else
`off`; any other value, on with no file (fail closed). `offAllowed` defaults to `false`, so a
caller that does not pass it never switches trust off. -/
def TrustMode.of (env? : Option String) (dir? : Option System.FilePath) (onByDefault : Bool)
    (offAllowed : Bool := false) : TrustMode :=
  match env? with
  | some "off" => if offAllowed then .off else byDefault
  | some v =>
    if v.isEmpty then byDefault
    else if v.startsWith "/" then .store (some v) else .store none
  | none => byDefault
where
  /-- The variable is unset or empty. -/
  byDefault : TrustMode := if onByDefault then .store (dir?.map (· / "trust")) else .off

namespace TrustStore

/-- `s` without its trailing `/`s (`/` itself becomes `""`, which covers every absolute path). -/
def dropSlashes (s : String) : String :=
  String.ofList (s.toList.reverse.dropWhile (· == '/')).reverse

/-- A record line as stored: trimmed, absolute, no trailing `/`; `none` for a blank line, a
comment (`#`) or a relative path. -/
def entry? (line : String) : Option String :=
  let l := line.trimAscii.toString
  if l.isEmpty || l.startsWith "#" || !l.startsWith "/" then none else some (dropSlashes l)

/-- The records of a trust file's text. -/
def parse (text : String) : Array String :=
  ((text.splitOn "\n").filterMap entry?).toArray

/-- Record `e` covers the canonical path `p`: `p` is `e` or lies below it. -/
def coversOne (e p : String) : Bool := p == e || p.startsWith (e ++ "/")

/-- Some record covers the canonical path `p`. -/
def covers (entries : Array String) (p : String) : Bool := entries.any (coversOne · p)

/-- The trust of canonical path `p` under `mode` with records `entries`. -/
def decide (mode : TrustMode) (entries : Array String) (p : String) : Trust :=
  match mode with
  | .off => .unchecked
  | .store _ => if covers entries p then .trusted else .restricted

/-- The line that records `p`: `p` without its trailing `/`s, and `/` for the root (which reads
back as the record `""` that covers every absolute path, as a hand-written `/` line does). -/
def lineOf (p : String) : String :=
  let q := dropSlashes p
  if q.isEmpty then "/" else q

/-- Whether path `p` can be recorded so that its line reads back as exactly its record: absolute,
no control character (C0, DEL or C1: a line break would make two records of it) and no blank at an
edge (`entry?` trims those, which would record a sibling). A path that is not recordable is never
written (`add`), so a record never names a folder the user did not agree to. -/
def recordable (p : String) : Bool :=
  p.startsWith "/" &&
    !p.any (fun c => c.toNat < 0x20 || (c.toNat ≥ 0x7f && c.toNat < 0xa0)) &&
    entry? (lineOf p) == some (dropSlashes p)

/-- The file's text with record `p` added (unchanged when a record is already exactly `p`, and
when `p` is not `recordable`). -/
def add (text p : String) : String :=
  if !recordable p then text else
  let line := lineOf p
  let p := dropSlashes p
  if (parse text).contains p then text
  else
    let base := if text.isEmpty || text.endsWith "\n" then text else text ++ "\n"
    base ++ line ++ "\n"

/-- Some record of a remembered **Stay restricted** (the same lines, read by `parse`) is exactly
the canonical path `p`. Unlike `covers`, a record never reaches the paths below it: a folder
remembered as restricted says nothing about the folders inside it, and nothing about trust
(`decide` never reads these records). -/
def remembers (entries : Array String) (p : String) : Bool := entries.contains (dropSlashes p)

/-- The file's text without the record lines that are exactly `p`; other lines are kept. -/
def remove (text p : String) : String :=
  let p := dropSlashes p
  let keep := (text.splitOn "\n").filter fun l => entry? l != some p
  "\n".intercalate keep

end TrustStore

end Ideil.UI
