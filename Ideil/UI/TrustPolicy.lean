/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Cmd
import Ideil.UI.TrustState

/-!
# Workspace trust: what an opened folder can make IDEiL run

Pure decisions for workspace trust. They are apart from the store on disk (`Ideil.Project.Trust`),
and from the places that apply them. These are the job interpreter `Ideil.UI.runJob` and the start
path of the engine bridge. Thus their properties can be stated and proved on their own.

**The state** (`Trust`, in `Ideil.UI.TrustState`). A folder (or a loose file) has one of these
states:

* `trusted` when the user said so (a record in the trust store);
* `restricted` when trust is on and there is no record;
* `unchecked` when trust is off (`IDEIL_TRUST=off`, which only the test build obeys). Then all runs
  without a trust check.

**The effects** (`Effect`, `Cmd.effect`, `AppJob.effect`). Each command that the reducer can emit is
classified by the most that a run of it can start. Five effects run code that the folder chooses:

* `git` (its configuration);
* `lake` (its lakefile, at `lake build`);
* `engine` (the lakefile at `lake setup-file`, then the own `#eval`, `initialize` and native
  libraries of the file);
* `blueprint` (`lake exe vbp`);
* `site` (a site built inside the folder, served or shown). The scripts of its pages run in the web
  view of IDEiL. No site from an untrusted folder is served or shown at all. The own manual of IDEiL
  does not belong to the folder, and is served in any mode.

The other effects run no code of the folder:

* `inProcess`: work in the own process of IDEiL;
* `tool`: a system program that IDEiL chooses on an action of the user, and that gets none of the
  code of the folder. These are the browser, the Trash, the viewer of the terminal, and the git of
  the Library in the own folder of IDEiL.
* `terminal`: the own shell of the user.

The classification has no catch-all case, so a new command does not compile until it is classified.

**The decision** (`allowed`, `Trust.permits`). Restricted mode refuses exactly the five effects that
run the code of the folder. Trusted and unchecked permit everything. Restricted mode keeps the tree,
the editor, the highlight, search, Markdown, images, the text outline and the terminal.

**The store** (`TrustStore`). It has one canonical real path on each line. A record covers that path
and all below it (`TrustStore.covers`). Thus a folder record covers its files, and a file record
covers only that file.

`TrustMode.of` reads the `IDEIL_TRUST` of the test build (the product gives none). Its values are
`off`, an absolute file, or unset (the default, the file of the settings folder). IDEiL does not
ignore a value that is neither `off` nor an absolute path. Then trust is on with no record at all,
so a setting with a typing error never trusts everything.

## References

* `docs/SECURITY.md` S-1;
* `docs/design/workspace-trust.md`.
-/

namespace Ideil.UI

/-- The most that a run of a command can start. -/
inductive Effect where
  /-- Work in IDEiL's own process: files, the tree, search, settings, dialogs, web tabs. -/
  | inProcess
  /-- A system program that IDEiL chooses on an action of the user, which gets none of the code of
  the folder. These are the browser for a link, the Trash, the viewer window of the terminal, and
  the git of the Library. The Library downloads into the own folder of IDEiL. -/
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
  /-- A site built inside the folder, served or shown. The scripts of its pages will run in the web
  view of IDEiL, and the folder chose them. -/
  | site
deriving Repr, BEq, DecidableEq, Inhabited

namespace Effect

/-- True if the effect can run code that the folder chooses. -/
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

/-- What a run of `job` can start. -/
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

/-- What a run of blueprint operation `op` can start: a build, a serve run, or a file sent to a
running build session. That session elaborates the file. A stop or a cancel starts nothing. -/
def BlueprintOp.effect : BlueprintOp → Effect
  | .build | .serve | .buildForce | .buildAuto | .prepare _ => .blueprint
  | .stop | .cancelBuild => .inProcess

/-- What a run of `c` can start. A command that only gives a document to the engine bridge (open,
switch, edit, save) is `inProcess`. The start path of the bridge decides about the engine itself
(`Trust.permits t .engine`), for any command that led there. -/
def Cmd.effect : Cmd → Effect
  | .restartEngine => .engine
  | .build => .lake
  | .blueprint op => op.effect
  | .io job => job.effect
  | .openUrl _ => .tool
  | .save | .saveAs .. | .saveAll | .quitIfSaved | .quit | .redraw | .docChanged | .setClipboard _
  | .requestPaste | .setTitle _ | .openFile .. | .docSwitched | .checkDisk .. => .inProcess

/-- True if trust `t` lets `e` run. Restricted mode refuses the effects that run the code of the
folder, and nothing else. -/
def Trust.permits : Trust → Effect → Bool
  | .restricted, e => !e.runsFolderCode
  | .trusted, _ | .unchecked, _ => true

/-- True if command `c` can run in a folder of trust `t` (the workspace-trust decision). -/
def allowed (t : Trust) (c : Cmd) : Bool := t.permits c.effect

/-- True if `git status` also examines submodules (a `git` run in each, with the own configuration
of the submodule). This is true only in a folder that the user trusted. Otherwise, IDEiL compares
only the commit at which a submodule is. -/
def Trust.fullSubmodules : Trust → Bool
  | .trusted => true
  | .restricted | .unchecked => false

/-- The message for `e` refused in restricted mode. -/
def Trust.refusal (e : Effect) : String :=
  s!"Restricted mode: {e.noun} {if e == .lake || e == .blueprint then "are" else "is"} off \
    until you trust this folder"

/-- The answer that a refused job gives instead of its work, so that the reducer does not continue
to wait. The value is `none` for a job that has no answer, or is never refused. -/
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

/-- The mode for these inputs: the `IDEIL_TRUST` of the test build (`env?`, `none` in the product),
the settings directory `dir?`, and the default `onByDefault`. `onByDefault` tells if trust is on
when the variable is unset or empty. The mode is this:

* `off`: only when `offAllowed` (the test build, `Ideil.Rt.TestHooks.trustOffAllowed`). Otherwise,
  as unset.
* an absolute path: that file.
* unset or empty: `<dir>/trust` when trust is on by default, and otherwise `off`.
* any other value: on, with no file (fail closed).

`offAllowed` is `false` by default, so a caller that does not give it never switches trust off. -/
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

/-- `s` without the `/` characters at its end. `/` itself becomes `""`, which covers each absolute
path. -/
def dropSlashes (s : String) : String :=
  String.ofList (s.toList.reverse.dropWhile (· == '/')).reverse

/-- A record line as stored: trimmed, absolute, with no `/` at the end. The value is `none` for a
blank line, a comment (`#`) or a relative path. -/
def entry? (line : String) : Option String :=
  let l := line.trimAscii.toString
  if l.isEmpty || l.startsWith "#" || !l.startsWith "/" then none else some (dropSlashes l)

/-- The records of the text of a trust file. -/
def parse (text : String) : Array String :=
  ((text.splitOn "\n").filterMap entry?).toArray

/-- True if the record `e` covers the canonical path `p`: `p` is `e`, or is below it. -/
def coversOne (e p : String) : Bool := p == e || p.startsWith (e ++ "/")

/-- True if some record of `entries` covers the canonical path `p`. -/
def covers (entries : Array String) (p : String) : Bool := entries.any (coversOne · p)

/-- The trust of canonical path `p` under `mode` with records `entries`. -/
def decide (mode : TrustMode) (entries : Array String) (p : String) : Trust :=
  match mode with
  | .off => .unchecked
  | .store _ => if covers entries p then .trusted else .restricted

/-- The line that records `p`: `p` without the `/` characters at its end, and `/` for the root. That
line reads back as the record `""`, which covers each absolute path, as a hand-written `/` line
does. -/
def lineOf (p : String) : String :=
  let q := dropSlashes p
  if q.isEmpty then "/" else q

/-- True if the path `p` can be recorded so that its line reads back as exactly its record. These
conditions must be true:

* it is absolute;
* it has no control character (C0, DEL or C1), because a line break will make two records of it;
* it has no blank at an edge, because `entry?` trims those, and that will record a sibling.

IDEiL never writes a path that is not recordable (`add`). Thus a record never names a folder to
which the user did not agree. -/
def recordable (p : String) : Bool :=
  p.startsWith "/" &&
    !p.any (fun c => c.toNat < 0x20 || (c.toNat ≥ 0x7f && c.toNat < 0xa0)) &&
    entry? (lineOf p) == some (dropSlashes p)

/-- The text of the file with record `p` added. The text does not change when a record is already
exactly `p`, and when `p` is not `recordable`. -/
def add (text p : String) : String :=
  if !recordable p then text else
  let line := lineOf p
  let p := dropSlashes p
  if (parse text).contains p then text
  else
    let base := if text.isEmpty || text.endsWith "\n" then text else text ++ "\n"
    base ++ line ++ "\n"

/-- True if a record of a remembered **Stay restricted** in `entries` (the same lines, read by
`parse`) is exactly the canonical path `p`. Unlike `covers`, a record never reaches the paths below
it. A folder remembered as restricted says nothing about the folders inside it, and nothing about
trust (`decide` never reads these records). -/
def remembers (entries : Array String) (p : String) : Bool := entries.contains (dropSlashes p)

/-- The text of the file without the record lines that are exactly `p`. Other lines stay. -/
def remove (text p : String) : String :=
  let p := dropSlashes p
  let keep := (text.splitOn "\n").filter fun l => entry? l != some p
  "\n".intercalate keep

end TrustStore

end Ideil.UI
