/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.AutoBlueprint
import Ideil.Project.CodeSiteStatements
import Ideil.Project.BlueprintCache
import Ideil.Project.SiteGenerator
import Ideil.Project.SiteMarks
import Ideil.Project.Build
import Ideil.Project.Docs
import Ideil.Project.JsonCap
import Ideil.Project.ComparatorLayout
import Ideil.UI.State.Record

/-!
# The generated blueprint site of a project without one

A blueprint site for any built Lake project, generated from its compiled code: the declarations
the auto-blueprint reads from the build (`Ideil.Project.AutoBlueprint`) are handed to the
verso-blueprint fork's `vbp code-site`, which writes an ordinary blueprint site (a chapter per
module, a node per declaration, the dependency graph, the summary and the Project Stats page).
Nothing is written into the project: the data and the site live in the auto-blueprint's cache
folder for the project, `<AutoBlueprint.dir>/<projectDir>/`.

* **The data** (`dataJson`): the auto-blueprint's per-module entries in the fork's input format
  `verso-blueprint-code-1` (`code-site.json`): the same fields, axioms as names; each
  declaration's constant occurrences (from the `.ilean` file) and, once for the project, the
  hover of every constant they mention (signature and docstring), so the generated pages show
  the source excerpts highlighted, with hovers; each declaration's informal statement when the
  project has one (`CodeSiteStatements.gather`: a Verso blueprint's manifest, a leanblueprint
  folder's TeX, LeanArchitect's attribute docstrings, docstrings with math) and the TeX macros its
  formulas need (`texPrelude`), so the node views show the statement beside the Lean side.
* **The generator** (`generator?`, `Ideil.Project.SiteGenerator.locate`):
  the test build's `IDEIL_BLUEPRINT_GENERATOR=<vbp>`; else the generator shipped in the app (on the
  toolchain's checked shared runtime); else the project's own
  `.lake/packages/VersoBlueprint/.lake/build/bin/vbp`. It must know `code-site`; an older one is
  reported as such. The generator lays out and draws the dependency graph itself while it writes
  the site; the build message ends with the outcome of its kernel replay
  (`SiteGenerator.replayNote`), an acceptance said as the site says it when the site's Project
  Stats page says that sources changed since the build (`SiteGenerator.qualifyReplay`).
* **The project** (`AutoBlueprint.projectRoot`): the folder's Lake workspace root (a path
  package with its own lakefile inside a workspace is the workspace's); generation, `folder?`,
  `existing?` and `check` all answer for it and for the cache folder named after it.
* **Generation** (`generate`): trust first (the extraction runs the project's code, so
  `AutoBlueprint.run` refuses in restricted mode), the generator's check of the Comparator layout
  (`layoutProblems?`: a project off it stops here, and the message line names the rule, with the
  fork's migration command for the single-challenge layout), each Comparator challenge built from
  its current source (`buildChallenges`), the data, the generator under the project's root at
  utility class into an empty folder that then replaces the earlier site (`nextSite`,
  `replaceSite`), then the record (`site.json`): the module keys the data was read with and the
  fingerprint of the files the stats page reads (`BlueprintCache.statsInputs`). The generator gets
  the project's Lean installation as `LEAN_SYSROOT` (`sysrootOf?`; none when it is not installed,
  and then no checker is found). On every generation it loads the project's compiled modules in a
  worker process, exports the site's declarations that rest on Lean's standard three axioms alone,
  with every constant they depend on, and has that installation's two checkers, `con-leche` and
  `con-ron`, each check the export from its own built-in prelude: the kernel replay behind the
  site's "proved" and its check marks, which needs both to accept (`replayEnv`: the record of
  accepted exports stays in the cache folder, the worker is the generator itself, the time limit
  is inside the generator's, and the environment IDEiL was started with names no checker;
  `docs/design/site-kernel-replay.md`).
  For a project with Comparator challenges the worker also compares each solution as a Verso
  blueprint site does, and the replay covers the judged theorems too; when no challenge could be
  built, the generator is told why (`--challenge-not-built`, `Comparison`, `comparisonOf`), leaves
  the comparisons out and the page says why.
* **Freshness** (`check`): the current module keys (the `.hash` files Lake writes, no import), the
  stats inputs, the files the informal statements were read from (a Verso blueprint's manifest,
  HTML cache and front page, a leanblueprint folder's TeX) and the generator's identity
  (`generatorId`) against the record: fresh, or stale with the reason. The site follows the build:
  a Lean edit is seen once it is built, a TeX statement as soon as it is saved.
-/

namespace Ideil.Project.CodeSite

open Lean System Ideil.Rt.IO
open Ideil.Project.AutoBlueprint (Entry Summary)

/-- The fork's input format tag. -/
def formatTag : String := "verso-blueprint-code-1"

/-- The format tag of the record (a record of another format counts as no record: the site is
generated again). -/
def recordTag : String := "ideil-code-site-2"

/-- The hovers of `entries`, each constant once (the first module's). -/
def hoversOf (entries : Array Entry) : Array AutoBlueprintCore.Hover := Id.run do
  let mut seen : NameSet := {}
  let mut out := #[]
  for e in entries do
    for h in e.data.hovers do
      unless seen.contains h.name do
        seen := seen.insert h.name
        out := out.push h
  return out

/-- The name `n` as a reader is shown it on the generated pages (`Node.display` in the data): a word
joiner (U+2060, which shows nothing) after every `<` of its components, so that no shown name
holds a tag-like sequence. The data's `name`, which the site's ids and `lean:` jumps use, stays the
declaration's own. -/
def shownName : Name → Name
  | .anonymous => .anonymous
  | .str p s => .str (shownName p) (s.replace "<" "<\u2060")
  | .num p k => .num (shownName p) k

/-- The data of `entries` in the fork's input format, with the informal statements and the TeX
prelude of `g`. Each declaration's `display` is `shownName` of the name it is written with. -/
def dataJson (toolchain : String) (s : Summary) (entries : Array Entry)
    (g : CodeSiteStatements.Gathered := {}) : Json :=
  let node (n : AutoBlueprintCore.Node) : Json :=
    match toJson n with
    | .obj kvs =>
      let kvs := kvs.insert "axioms" (toJson (n.axioms.map (·.name)))
      let kvs := kvs.insert "display" (toJson (shownName n.display))
      .obj <| match g.statements.get? n.name.toString with
        | some st => kvs.insert "statement" st.toJson
        | none => kvs
    | j => j
  Json.mkObj [
    ("hovers", toJson (hoversOf entries)), ("texPrelude", g.prelude),
    ("format", formatTag), ("toolchain", toolchain),
    ("modules", .arr (entries.map fun e => Json.mkObj [
      ("module", toJson e.module), ("source", e.source),
      ("declarations", .arr (e.data.nodes.map node))])),
    ("unbuilt", toJson s.unbuilt),
    ("skipped", toJson (s.skipped.map fun (m, why) =>
      Json.mkObj [("module", toJson m), ("reason", why)]))]

/-- The folder in the cache directory `cache` of the project `root` belongs to
(`AutoBlueprint.projectRoot`: a path package inside a workspace is the workspace's), the folder
`AutoBlueprint.run` and `generate` write into. -/
def folderIn (cache root : FilePath) : IO FilePath := do
  let canon ← ConfigDir.canonical (← AutoBlueprint.projectRoot root).toString
  return AutoBlueprint.projectDir cache canon

/-- The project's folder in the auto-blueprint cache (`folderIn`; `none`: no cache directory). -/
def folder? (root : FilePath) : IO (Option FilePath) := do
  match ← AutoBlueprint.dir with
  | some d => return some (← folderIn d root)
  | none => return none

/-- The generated site's pages in a project folder. -/
def siteDir (folder : FilePath) : FilePath := folder / "site" / "html-multi"

/-- The folder a generation writes its site into before it replaces the site of `folder`
(`replaceSite`): the generator adds to what an output folder holds and removes nothing, so every
generation starts from an empty one. -/
def nextSite (folder : FilePath) : FilePath := folder / "site.next"

/-- The generation in `nextSite folder` put in the place of `folder`'s site: the earlier site
moved aside, the new one renamed into its place, the earlier one removed. Nothing of an earlier
generation stays in the site (a module's page that is gone, a drawing of a graph that changed,
a file an earlier generator wrote). -/
def replaceSite (folder : FilePath) : IO Unit := do
  let site := folder / "site"
  let old := folder / "site.old"
  if ← isDir old then removeAll old
  if ← isDir site then rename site old
  rename (nextSite folder) site
  if ← isDir old then try removeAll old catch _ => pure ()

/-- What a generation recorded. -/
structure Record where
  /-- `recordTag`. -/
  format : String := recordTag
  /-- The module keys the data was read with (`AutoBlueprint.keyOf`), by module. -/
  keys : Array (String × String)
  /-- The fingerprint of the files the Project Stats page reads. -/
  inputs : String
  /-- The files the informal statements were read from (`CodeSiteStatements.Gathered.read`), each
  with its `stampOf`. -/
  statements : Array (String × String) := #[]
  /-- The generator that wrote the site (`generatorId`). -/
  generator : String := ""
  deriving ToJson, FromJson, Inhabited, BEq

/-- The fingerprint of the files the Project Stats page reads (`BlueprintCache.statsInputs`):
path, size and modification time of each. `root` is the project's root
(`AutoBlueprint.projectRoot`). -/
def inputsOf (root : FilePath) : IO String := do
  let mut pairs : Array (String × UInt64) := #[]
  for rel in ← BlueprintCache.statsInputs root do
    let some st ← (try some <$> stat (root / rel) catch _ => pure none) | continue
    pairs := pairs.push (rel, hash s!"{st.size}:{st.mtimeSec}.{st.mtimeNsec}")
  return BlueprintCache.hex (BlueprintCache.combine pairs)

/-- The size and modification time of the file at `p` (`absent` when there is none). -/
def stampOf (p : FilePath) : IO String := do
  match ← (try some <$> stat p catch _ => pure none) with
  | some st => return s!"{st.size}:{st.mtimeSec}.{st.mtimeNsec}"
  | none => return "absent"

/-- The project's toolchain as the auto-blueprint keys its modules. -/
def toolchainOf (root : FilePath) : IO String := do
  let ws? : Option Workspace ← (try find? root catch _ => pure none)
  return ((ws?.bind (·.toolchain?)).getD ideilToolchain).trimAscii.toString

/-- The current module keys of the project at `root` (no module is read; `root` is the project's
root, `AutoBlueprint.projectRoot`). -/
def keysOf (root : FilePath) : IO (Array (String × String)) := do
  let toolchain ← toolchainOf root
  let p ← AutoBlueprint.plan root
  p.code.mapM fun m => return (m.file.module.toString, ← AutoBlueprint.keyOf toolchain m)

/-- The blueprint generator: the test build's `IDEIL_BLUEPRINT_GENERATOR`, the generator in the
app, else the project's own VersoBlueprint build (`SiteGenerator.locate`); the message when there
is none. -/
def generator? (root : FilePath) : IO (Except String SiteGenerator.Generator) :=
  SiteGenerator.locate root

/-- The identity of the generator `g`: its program and the files given before its own arguments
(the app's generator library), each with its `stampOf`, so an update of the app or of the
project's VersoBlueprint build makes a different identity. -/
def generatorId (g : SiteGenerator.Generator) : IO String := do
  let parts ← (#[g.cmd.toString] ++ g.pre).mapM fun (p : String) => return s!"{p}@{← stampOf p}"
  return " ".intercalate parts.toList

/-- The identity of the generator a generation of the project at `root` would run now
(`generatorId` of `generator?`; the message when there is none). -/
def currentGenerator (root : FilePath) : IO String := do
  match ← generator? root with
  | .ok g => generatorId g
  | .error why => return s!"none: {why}"

/-- What `generate` answers. -/
structure Result where
  /-- The site was generated. -/
  ok : Bool
  /-- Workspace trust refused it. -/
  refused : Bool := false
  /-- One line for the message line. -/
  message : String
  /-- The message's short form, its qualification first, when its kernel replay clause has one
  (`SiteGenerator.replayShort?`); empty otherwise. -/
  short : String := ""
  /-- The site's pages when there is a site. -/
  dir? : Option FilePath := none
  /-- How many declarations got an informal statement from each source. -/
  counts : CodeSiteStatements.Counts := {}
  /-- Another running generation of the project holds the lock and this one did not wait
  (`withGenerationLock`'s `onBusy`): who holds it. -/
  busy? : Option String := none
  deriving Inhabited, Repr

/-- The message after a generation and its short form (`Result.message`, `Result.short`): the
`note` (empty, or ending in "; "), "Blueprint generated from the code: " with `counts` (the
declarations, modules and statements), the kernel replay's clause `replay` (`qualifyReplay`'s)
and the comparison's `headline`; the short form, when the replay clause has one
(`SiteGenerator.replayShort?`), is the note, "Blueprint generated; " and that clause's short
form, which says its qualification first. -/
def generatedMessage (counts replay headline : String) (note : String := "") : String × String :=
  (s!"{note}Blueprint generated from the code: {counts}{replay}{headline}",
    ((SiteGenerator.replayShort? replay).map (s!"{note}Blueprint generated; " ++ ·)).getD "")

/-- How long the generator may run (`IDEIL_CODE_SITE_TIMEOUT_MS`, default fifteen minutes: the
generator draws every view of the dependency graph and the neighbourhoods while it writes the
site, which with the kernel replay took 497 s on PrimeNumberTheoremAnd's 2,866 declarations;
`docs/design/blueprint.md`, "Measurements"). -/
def timeoutMs : IO Nat := do
  return ((← IO.getEnv "IDEIL_CODE_SITE_TIMEOUT_MS").bind String.toNat?).getD 900000

/-- The generator's variable for the time limit of its kernel replay, in seconds. -/
def replaySecondsVar : String := "VERSO_BLUEPRINT_KERNEL_REPLAY_SECONDS"

/-- The generator's variable for the file that records the exports a kernel replay accepted. -/
def replayRecordVar : String := Ideil.Project.replayRecordVar

/-- The generator's variable for the program that loads the compiled modules and writes the
replay's export in a process of its own: the program, then each argument that comes before the
generator's own, one per line. -/
def replayWorkerVar : String := "VERSO_BLUEPRINT_KERNEL_REPLAY_WORKER"

/-- The time the generator's kernel replay gets (seconds) inside a generator limit of
`timeoutMs`: two minutes less, so that a replay that does not finish leaves the generator time to
write the site, which then says that the replay did not finish. -/
def replaySeconds (timeoutMs : Nat) : Nat := timeoutMs / 1000 - 120

/-- The environment of the generator's kernel replay (the generator exports the site's
declarations that rest on Lean's standard three axioms alone and the judged theorems, with every
constant they depend on, has the toolchain's `con-leche` and `con-ron`, which it finds in
`LEAN_SYSROOT`'s `bin`, each check the export, and calls nothing proved unless both accept): its
record of accepted exports is kept in `folder` (`Build.replayRecordName`), beside the generated
site in IDEiL's own cache folder, so that generating a site writes nothing into the project and
nothing into the generator's own default cache folder; its worker, the process that loads the
compiled modules and writes the export, is the generator `g` itself as IDEiL starts it (the
launcher's two paths come first for the app's); its time limit fits inside the generator's
(`replaySeconds`) unless the environment already names one; and the variables that would name
other checkers are `Build.replayCheckerEnv`'s (removed in the product). -/
def replayEnv (g : SiteGenerator.Generator) (folder : FilePath) (timeoutMs : Nat) :
    IO (Array (String × Option String)) := do
  let limit := if (← IO.getEnv replaySecondsVar).isSome then #[] else
    #[(replaySecondsVar, some (toString (replaySeconds timeoutMs)))]
  let worker := "\n".intercalate (g.cmd.toString :: g.pre.toList)
  return #[(replayRecordVar, some (folder / Ideil.Project.replayRecordName).toString),
    (replayWorkerVar, some worker)] ++ limit ++ (← Ideil.Project.replayCheckerEnv)

/-- The Lean installation of the project at `root` (its toolchain under elan), when installed. -/
def sysrootOf? (root : FilePath) : IO (Option FilePath) := do
  let ws? : Option Workspace ← (try find? root catch _ => pure none)
  let some ws := ws? | return none
  return (← toolchainBin? ws).bind (·.parent)

/-- The generator's `LEAN_SYSROOT` for a project whose Lean installation is `sysroot?`: that
installation, or no value at all when it is not installed (an inherited one is removed, so the
replay then finds no checker rather than those of another installation). -/
def sysrootEnv (sysroot? : Option FilePath) : Array (String × Option String) :=
  #[("LEAN_SYSROOT", sysroot?.map (·.toString))]

/-- How the headline's comparison is asked of the generator: made (`compare`), left out because
the challenge module could not be built (`notBuilt why`: the page says so, with `why`), or left out
(`off`, for a generator that does not know `--challenge-not-built`). -/
inductive Comparison where
  /-- The generator compares the challenge with its solution. -/
  | compare
  /-- The challenge could not be built (why): nothing is compared, and the page says so. -/
  | notBuilt (why : String)
  /-- Nothing is compared. -/
  | off
  deriving Inhabited, Repr, BEq

/-- The generator's arguments after its own leading ones: `code-site` for the data `data` of the
project at `root` into `out`, reproducible, with the comparison `c`: `--challenge-not-built why`
(the reason follows as its own argument), `--no-comparator`, or neither. -/
def generatorArgs (root data out : FilePath) (c : Comparison) : Array String :=
  #["code-site", "--data", data.toString, "--root", root.toString, "--output", out.toString,
    "--reproducible"] ++
  match c with
  | .compare => #[]
  | .notBuilt why => #["--challenge-not-built", why]
  | .off => #["--no-comparator"]

/-- The projects whose running generation Build: Cancel stopped (`cancel`), by their roots. -/
initialize cancelled : IO.Ref (Array String) ← IO.mkRef #[]

/-- Stop the running generation of the project at `root`: its generator and the kernel replay's
checker processes it started end within 100 ms (`runGenerator`); a generation still reading the
project's data stops when its generator would start. -/
def cancel (root : FilePath) : IO Unit := do
  let key := (← AutoBlueprint.projectRoot root).toString
  cancelled.modify fun a => if a.contains key then a else a.push key

/-- Whether a generation of the project at `root` was cancelled since it started. -/
def isCancelled (root : FilePath) : IO Bool := do
  return (← cancelled.get).contains (← AutoBlueprint.projectRoot root).toString

/-- Forget an earlier Cancel of the project at `root` (a new generation starts). -/
def clearCancel (root : FilePath) : IO Unit := do
  let key := (← AutoBlueprint.projectRoot root).toString
  cancelled.modify (·.filter (· != key))

/-- The error text of a generation that Build: Cancel stopped. -/
def cancelledText : String := "cancelled (Build: Cancel)"

/-- Run `g`'s `code-site` for the data `data` of the project at `root` into `out`
(`generatorArgs` with the comparison `comparison`): the build message's clause on the kernel
replay (`SiteGenerator.replayNote`, empty when the generator printed none), or the error text.
Each line the generator prints goes to `onLine` as it comes. The generator runs in a
process group of its own (`SpawnArgs.ownGroup`), which also holds the kernel replay's checker
processes: at the time limit, at Build: Cancel (`cancel`) and when IDEiL ends, the generator and
everything it started end. A generator that does not know
`--challenge-not-built` is run again with `--no-comparator`. The generator gets IDEiL's own
`PATH`. The app's generator is told where the bundle's
math fonts are (`SiteGenerator.mathFontsDir?`), so it typesets the statements' formulas while it
builds the site. The generator starts without the dynamic loader's `DYLD_` variables
(`Ideil.Engine.SharedRuntime.loaderEnv`). `permit`: the proof that workspace trust allows the
generator to run in the project. -/
partial def runGenerator {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (g : SiteGenerator.Generator) (root data out : FilePath)
    (comparison : Comparison := .compare)
    (onLine : String → IO Unit := fun _ => pure ()) :
    IO (Except String String) := do
  if ← isCancelled root then return .error cancelledText
  let exe := g.cmd
  let sysroot? ← sysrootOf? root
  let fonts? ← SiteGenerator.mathFontsDir? g
  let child ← permit.spawn {
    cmd := exe.toString, cwd := some root, stdin := .null, stdout := .piped, stderr := .piped
    args := g.pre ++ generatorArgs root data out comparison
    -- the app's generator runs under the shared-runtime launcher, which refuses DYLD_ variables
    env := sysrootEnv sysroot? ++
      (fonts?.map fun d => #[(SiteGenerator.mathFontsVar, some d.toString)]).getD #[] ++
      (← replayEnv g (data.parent.getD out) (← timeoutMs)) ++
      (← Ideil.Engine.SharedRuntime.loaderEnv)
    qos := .utility, ownGroup := true }
  let (some stdout, some stderr) := (child.stdout?, child.stderr?)
    | child.kill; return .error "the generator: missing pipe"
  let output ← IO.mkRef ({} : SiteGenerator.Output)
  let o ← IO.asTask (prio := .dedicated) (SiteGenerator.drain stdout output onLine)
  let e ← IO.asTask (prio := .dedicated) (SiteGenerator.drain stderr output onLine)
  let waited ← IO.asTask child.wait
  let deadline := (← IO.monoMsNow) + (← timeoutMs)
  let mut ended : Option (Option UInt32) := none
  while ended.isNone do
    if ← IO.hasFinished waited then
      ended := some (some (← IO.ofExcept waited.get))
    else if ← isCancelled root then
      killTree child.pid.toNat
      discard <| IO.wait waited
      return .error cancelledText
    else if (← IO.monoMsNow) ≥ deadline then
      ended := some none
    else IO.sleep 100
  match ended.getD none with
  | some 0 =>
    discard <| IO.wait o; discard <| IO.wait e
    let out ← output.get
    return .ok (SiteGenerator.replayNote out)
  | some c =>
    discard <| IO.wait o; discard <| IO.wait e
    let lines := (← output.get).tail
    if lines.any (·.startsWith "unknown command 'code-site'") then
      return .error s!"{exe} has no code-site command (verso-blueprint is too old)"
    if comparison matches .notBuilt _ &&
        lines.any (·.startsWith "unknown code-site option '--challenge-not-built'") then
      return ← runGenerator permit g root data out .off onLine
    let last := (lines.filter (!·.trimAscii.isEmpty)).back?.getD ""
    return .error s!"the generator exited with code {c}{if last.isEmpty then "" else ": " ++ last}"
  | none =>
    killTree child.pid.toNat
    return .error s!"the generator did not finish within {(← timeoutMs) / 1000} s"

/-! ### The Comparator challenges

The Project Stats page has a headline per Comparator challenge (`ComparatorLayout`: one folder
`Comparator/<Name>/` each), which compares the challenge, compiled, with its solution, and shows
each theorem's statement as the challenge's source states it now. A Lake build of the default
targets does not build a challenge library that is not one of them, so before the generator runs
each challenge is built from its current source (`buildChallenges`). When none of them could be
built, the generator leaves every comparison out and each headline says it was not compared and
why (`Comparison.notBuilt`); when some were built, the generator compares every challenge and
holds each compiled challenge and solution to its source by Lake's build record, so one that
failed to build is reported as not compared (out of date, or not built) on its own band while the
others are compared: a verdict is never shown beside a statement it was not computed for, and one
challenge never lends its verdict to another. -/

/-- What building one of the project's Comparator challenges gave. -/
inductive Challenge where
  /-- The challenge module was built from its current source. -/
  | built (module : Name)
  /-- It could not be built (why): its headline is not compared. -/
  | notBuilt (module : Name) (why : String)
  deriving Inhabited, Repr, BEq

/-- The challenge's module. -/
def Challenge.module : Challenge → Name
  | .built m | .notBuilt m _ => m

/-- The Comparator challenges of the project at `root` (`ComparatorLayout.challenges`). -/
def challengesOf (root : FilePath) : IO (Array ComparatorLayout.Challenge) :=
  ComparatorLayout.challenges root

/-- The source files of the Comparator challenges of the project at `root`
(`ComparatorLayout.challenges`). No build of the default targets rebuilds them, so the editor
asks for a check of the generated site when one of them is saved. -/
def challengeSources (root : FilePath) : IO (Array FilePath) :=
  return (← challengesOf root).map (·.challengeFile root)

/-- Build the Comparator challenge module `m` of the project at `root` with the project's own
Lake, `lake build <m>`, within `timeoutMs`. Only in a trusted folder (Lake elaborates the folder's
lakefile): in a restricted one the answer is `notBuilt` without a build. -/
def buildChallenge (root : FilePath) (m : Name) : IO Challenge := do
  let some permit ← (try some <$> Ideil.Rt.Permit.ask .lake root catch _ => pure none)
    | return .notBuilt m (Ideil.UI.Trust.refusal .lake)
  let some ws ← (try find? root catch _ => pure none)
    | return .notBuilt m "no Lake workspace"
  let r ← Ideil.Project.start permit ws #[m.toString (escape := false)]
  let deadline := (← IO.monoMsNow) + (← timeoutMs)
  repeat
    if (← r.exitCode.get).isSome then break
    if (← IO.monoMsNow) ≥ deadline then
      r.cancel
      return .notBuilt m s!"lake build did not finish within {(← timeoutMs) / 1000} s"
    IO.sleep 100
  match ← r.exitCode.get with
  | some 0 => return .built m
  | some c =>
    let why := (Ideil.Project.lastErrorLine? (← r.lines.get)).getD s!"exit {c}"
    return .notBuilt m s!"lake build failed: {why}"
  | none => return .notBuilt m "lake build did not finish"

/-- Build every Comparator challenge of the project at `root` (`challengesOf`), one `lake build`
each (`buildChallenge`), in name order. -/
def buildChallenges (root : FilePath) : IO (Array Challenge) := do
  (← challengesOf root).mapM fun c => buildChallenge root c.challengeModule

/-- How the generator is asked to compare after the challenges' builds `built`, and the clause of
the build message on the headlines: every challenge compared when at least one was built (one that
was not is held to its source by the generator and reported as not compared on its own band); none
compared, each headline saying why, when none could be built. -/
def comparisonOf (built : Array Challenge) : Comparison × String :=
  let failed := built.filterMap fun
    | .notBuilt m why => some s!"{m.toString (escape := false)}: {why}"
    | .built _ => none
  if failed.isEmpty then (.compare, "")
  else
    let what := "; ".intercalate failed.toList
    if built.all (· matches .notBuilt ..) then
      (.notBuilt what, s!"; the headline was not compared ({what})")
    else (.compare, s!"; not built, so not compared on its band: {what}")

/-- The layout check of the Comparator files of the project at `root` by the generator `g`
(`vbp comparator-check`, which reads the files only and runs nothing of the project), when the
project has such files (`ComparatorLayout.present`): `none` when they follow the layout (or the
generator has no such check), else the lines it printed, each line also given to `onLine`. -/
def layoutProblems? {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (g : SiteGenerator.Generator) (root : FilePath)
    (onLine : String → IO Unit := fun _ => pure ()) : IO (Option (Array String)) := do
  unless ← ComparatorLayout.present root do return none
  let out? ← permit.run {
    cmd := g.cmd.toString, cwd := some root, stdin := .null
    args := g.pre ++ #["comparator-check"]
    env := ← Ideil.Engine.SharedRuntime.loaderEnv } (some 60000)
  let some out := out? | return some #["vbp comparator-check did not finish within 60 s"]
  if out.exitCode == 0 then return none
  let lines := ((out.stderr ++ out.stdout).splitOn "\n").toArray.filter (!·.trimAscii.isEmpty)
  -- a generator older than the layout knows no such command, and checks nothing
  if lines.any (·.startsWith "unknown command 'comparator-check'") then return none
  for l in lines do onLine l
  return some lines

/-- The most lines of the generator's migration that IDEiL keeps (`migrate`). -/
def migrateLineLimit : Nat := 200

/-- The migration of the single-challenge Comparator layout of the project at `root` by the
generator `g` (`vbp comparator-migrate --name Main`, `ComparatorLayout.migrateCommand`): with
`apply` false its `--dry-run`, which prints the changes and makes none; with `apply` the changes
themselves. The answer: whether it ended with exit code 0, and its non-empty lines (standard
output, then standard error), at most `migrateLineLimit` of them. -/
def migrateWith {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (g : SiteGenerator.Generator) (root : FilePath) (apply : Bool) :
    IO (Bool × Array String) := do
  let out? ← permit.run {
    cmd := g.cmd.toString, cwd := some root, stdin := .null
    args := g.pre ++ #["comparator-migrate", "--name", "Main"] ++
      (if apply then #[] else #["--dry-run"])
    env := ← Ideil.Engine.SharedRuntime.loaderEnv } (some 120000)
  let some out := out? | return (false, #["vbp comparator-migrate did not finish within 120 s"])
  let lines := ((out.stdout ++ "\n" ++ out.stderr).splitOn "\n").toArray.filter
    (!·.trimAscii.isEmpty)
  return (out.exitCode == 0, lines.extract 0 migrateLineLimit)

/-- Blueprint: Migrate Comparator Layout… for the project `root` belongs to
(`AutoBlueprint.projectRoot`): trust first (the generator is the project's or the app's, and its
moves change the project's files), then, when the project is in the single-challenge layout
(`ComparatorLayout.legacy?`), the generator's migration (`migrateWith`; its dry run unless
`apply`). Without that layout, or without a generator, nothing runs and the one line says why. -/
def migrate (root : FilePath) (apply : Bool) : IO (Bool × Array String) := do
  let root ← AutoBlueprint.projectRoot root
  let some permit ← (try some <$> Ideil.Rt.Permit.ask .blueprint root catch _ => pure none)
    | return (false, #[Ideil.UI.Trust.refusal .blueprint])
  if (← ComparatorLayout.legacy? root).isNone then
    return (false, #["Blueprint: the project has no single-challenge Comparator layout to migrate \
      (its challenges are in folders Comparator/<Name>/, or it has none)"])
  match ← generator? root with
  | .error why => return (false, #[why])
  | .ok g => migrateWith permit g root apply

/-- The Project Stats page of a generated site written to `out`. -/
def statsPage (out : FilePath) : FilePath := out / "html-multi" / "Project-Stats" / "index.html"

/-- The record of the last generation in `folder`, if any. -/
def loadRecord (folder : FilePath) : IO (Option Record) := do
  let some text ← ConfigDir.readText? (folder / "site.json") | return none
  match (JsonCap.parse text >>= fromJson? : Except String Record) with
  | .ok r => return if r.format == recordTag then some r else none
  | .error _ => return none

/-! ### One generation at a time per project

A generation holds an exclusive lock on the file `lockName` in its project's cache folder (a file
lock, `flock`: the system gives it back when the holding process ends, however it ends: a quit, a
kill, a crash, a power cut), and names itself beside it (`ownerName`: process id, start time and
program), so a generation that has to wait can say for whom. On a file system without file locks
the name decides: the lock counts as held while the process it names runs. -/

/-- The file whose lock a generation holds, in its project's cache folder. -/
def lockName : String := "generation.lock"

/-- The file beside the lock that names the generation holding it (`Owner`). -/
def ownerName : String := "generation.owner"

/-- The process holding a generation lock: its id, its start time as the system reports it (so a
process id given to another process since does not count), and its program's file name. -/
structure Owner where
  /-- The process id. -/
  pid : Nat
  /-- Its start time (`startOf?`). -/
  started : String
  /-- Its program's file name. -/
  program : String := ""
  deriving ToJson, FromJson, Inhabited, Repr, BEq

/-- The start time of the process `pid` as `ps` reports it (`lstart`); `none` when there is no
such process. -/
def startOf? (pid : Nat) : IO (Option String) := do
  let ps : SpawnArgs := { cmd := "/bin/ps", args := #["-o", "lstart=", "-p", toString pid] }
  let o? ← try runUngated ps (some 5000)
    catch _ => pure none
  let some o := o? | return none
  let t := o.stdout.trimAscii.toString
  return if o.exitCode == 0 && !t.isEmpty then some t else none

/-- This process, as the owner of a lock. -/
def selfOwner : IO Owner := do
  let pid := (← IO.Process.getPID).toNat
  let program := ((← IO.appPath).fileName).getD ""
  return { pid, started := (← startOf? pid).getD "", program }

/-- Whether the process `o` names runs: a process with its id that started when it did. -/
def Owner.alive (o : Owner) : IO Bool := do
  match ← startOf? o.pid with
  | some t => return t == o.started
  | none => return false

/-- The owner as the message line names it: `process <pid> (<program>)`. -/
def Owner.describe (o : Owner) : String :=
  s!"process {o.pid}{if o.program.isEmpty then "" else s!" ({o.program})"}"

/-- The generation named as holding the lock of the cache folder `folder`, if one is. -/
def ownerOf? (folder : FilePath) : IO (Option Owner) := do
  let some text ← ConfigDir.readText? (folder / ownerName) | return none
  return (JsonCap.parse text >>= fromJson?).toOption

/-- How long a generation waits for the lock at most (ms): the challenge's build and the
generator, each within `timeoutMs`, and the extraction within `AutoBlueprint.timeoutMs`, with a
minute to spare. -/
def lockLimitMs : IO Nat := return 2 * (← timeoutMs) + (← AutoBlueprint.timeoutMs) + 60000

/-- Run `act` holding the generation lock of the cache folder `folder` (see the section's
docstring), so that two generations of one project (two jobs of this process, another window,
`ideil-engine --code-site`) never write its site at once. While another running generation holds
it, `onBusy` is told once, with its owner when named: answering `false` gives up at once (the
answer's `busy?` names the owner); else this one waits, at most `limitMs?` (default
`lockLimitMs`), and then gives up with a message. A lock whose holder ended is free at once. -/
def withGenerationLock (folder : FilePath) (act : IO Result) (limitMs? : Option Nat := none)
    (onBusy : Option Owner → IO Bool := fun _ => pure true) : IO Result := do
  let limit ← match limitMs? with | some l => pure l | none => lockLimitMs
  try mkdirAll folder catch _ => pure ()
  -- a lock folder of this older name names no holder: it is left from an earlier generation
  let old := folder / "generating.lock"
  if ← isDir old then try removeAll old catch _ => pure ()
  let h ← try IO.FS.Handle.mk (folder / lockName) .append
    catch e => return { ok := false, message :=
      s!"Blueprint: the generation lock could not be opened ({folder / lockName}): {e}" }
  let me ← selfOwner
  let t0 ← IO.monoMsNow
  let mut told := false
  repeat
    let free ← try h.tryLock catch _ => do
      -- no file locks on this file system: the named holder decides
      match ← ownerOf? folder with
      | some o => pure (o == me || !(← o.alive))
      | none => pure true
    if free then break
    unless told do
      told := true
      let o? ← ownerOf? folder
      unless ← onBusy o? do
        return { ok := false, busy? := some ((o?.map (·.describe)).getD "another process"),
                 message := "Blueprint: another generation of this project's site is running" }
    if (← IO.monoMsNow) - t0 > limit then
      return { ok := false, message :=
        "Blueprint: another generation of this project's site is still running" }
    IO.sleep 250
  discard <| ConfigDir.writeText (folder / ownerName) (toJson me).compress
  -- the name goes before the lock: the next holder writes its own once it has the lock
  try act finally do
    try remove (folder / ownerName) catch _ => pure ()
    try h.unlock catch _ => pure ()

/-- The site of the project `root` belongs to (`AutoBlueprint.projectRoot`), generated (see the
module docstring): trust first, then, holding the project's generation lock
(`withGenerationLock`, whose `onBusy` is `onBusy`), the Comparator challenge built
(`buildChallenge`), the data, the generator. `gen?` replaces the generator (`generator?`) and
`cache?` the auto-blueprint's cache directory (the tests). -/
def generate (root : FilePath) (force : Bool := false)
    (gen? : Option SiteGenerator.Generator := none) (cache? : Option FilePath := none)
    (onBusy : Option Owner → IO Bool := fun _ => pure true)
    (onLine : String → IO Unit := fun _ => pure ()) : IO Result := do
  let root ← AutoBlueprint.projectRoot root
  -- the challenge's build runs the folder's lakefile: nothing before the trust check
  let some permit ← (try some <$> Ideil.Rt.Permit.ask .blueprint root catch _ => pure none)
    | return { ok := false, refused := true, message := Ideil.UI.Trust.refusal .blueprint }
  let cache ← match cache? with | some d => pure (some d) | none => AutoBlueprint.dir
  match cache with
  | some d =>
    withGenerationLock (← folderIn d root) (generateHeld permit root force gen? cache?)
      (onBusy := onBusy)
  | none => generateHeld permit root force gen? cache?
where
  /-- `generate` once the lock is held. -/
  generateHeld (permit : Ideil.Rt.Permit .blueprint) (root : FilePath) (force : Bool)
      (gen? : Option SiteGenerator.Generator) (cache? : Option FilePath) : IO Result := do
    let exe? ← match gen? with
      | some e => pure (.ok e)
      | none => generator? root
    -- the generator refuses Comparator files off its layout: say so before anything is built
    if let .ok exe := exe? then
      if let some lines ← layoutProblems? permit exe root onLine then
        return { ok := false,
                 message := Ideil.UI.ComparatorText.layoutMessage lines
                   (← ComparatorLayout.legacy? root) }
    let challenges ← buildChallenges root
    let (s, entries) ← AutoBlueprint.run root { force } (cache?.map some)
    if s.refused then return { ok := false, refused := true, message := s.message }
    if entries.isEmpty then return { ok := false, message := s.message }
    let root := s.root
    let some folder := s.dir | return { ok := false, message :=
      "Blueprint: no cache folder for the generated site (IDEIL_AUTOBP is off)" }
    let data := folder / "code-site.json"
    let g ← CodeSiteStatements.gather root entries
    -- the generator must never run on an earlier generation's data
    unless ← ConfigDir.writeText data (dataJson (← toolchainOf root) s entries g).compress do
      return { ok := false, counts := g.counts,
               message := s!"Blueprint: the generator's data could not be written to {data}" }
    let exe ← match exe? with
      | .ok e => pure e
      | .error why => return { ok := false, counts := g.counts, message := why }
    let inputs ← inputsOf root
    -- a headline without a comparison says why: the generator writes it
    let (comparison, headline) := comparisonOf challenges
    let next := nextSite folder
    if ← isDir next then removeAll next
    match ← runGenerator permit exe root data next (comparison := comparison)
        (onLine := onLine) with
    | .error e =>
      try removeAll next catch _ => pure ()
      return { ok := false, counts := g.counts,
               message := s!"Blueprint: generating the site failed: {e}" }
    | .ok replay =>
      try replaceSite folder catch e =>
        return { ok := false, counts := g.counts,
                 message := s!"Blueprint: the new site could not replace the earlier one: {e}" }
      -- an acceptance of a build whose sources changed since is said as the site says it
      let replay := SiteGenerator.qualifyReplay replay (← SiteMarks.sourcesChanged (siteDir folder))
      let statements ← g.read.mapM fun p => return (p.toString, ← stampOf p)
      let rec_ : Record := { keys := entries.map fun e => (e.module.toString, e.key), inputs,
                             statements, generator := ← generatorId exe }
      discard <| ConfigDir.writeText (folder / "site.json") (toJson rec_).compress
      let unbuilt := if s.unbuilt.isEmpty then "" else s!", {s.unbuilt.size} modules not built"
      let note := (s.note?.map (· ++ "; ")).getD ""
      let (message, short) := generatedMessage s!"{s.declarations} declarations in \
        {entries.size} modules{unbuilt}; {g.counts.line}" replay headline note
      return { ok := true, dir? := some (siteDir folder), counts := g.counts, message, short }

/-- Freshness of the generated site of the project `root` belongs to
(`AutoBlueprint.projectRoot`): `none` when it is up to date, else why not, as data
(`Ideil.UI.SiteStale`: no site yet or no record of this format, a module built again, a module
built or gone, the files of the stats page, the files the informal statements were read from, the
generator). `folder?` replaces the cache folder
(`folder?`, the tests) and `gen?` the generator found now (`generator?`, the tests). -/
def check (root : FilePath) (folder? : Option FilePath := none)
    (gen? : Option SiteGenerator.Generator := none) : IO (Option Ideil.UI.SiteStale) := do
  let some folder ← (match folder? with | some f => pure (some f) | none => CodeSite.folder? root)
    | return some .noFolder
  let root ← AutoBlueprint.projectRoot root
  unless ← fileExists (siteDir folder / "index.html") do return some .notGenerated
  let some r ← loadRecord folder | return some .noRecord
  let now ← keysOf root
  if now.map (·.1) != r.keys.map (·.1) then return some .modulesChanged
  let changed := now.filter fun (m, k) => r.keys.find? (·.1 == m) != some (m, k)
  unless changed.isEmpty do
    let names := (changed.extract 0 3).map (·.1)
    return some (.rebuilt s!"{", ".intercalate names.toList}\
      {if changed.size > 3 then s!" +{changed.size - 3}" else ""}")
  if (← inputsOf root) != r.inputs then return some .inputsChanged
  for (p, s) in r.statements do
    if (← stampOf p) != s then
      return some (.statementsChanged ((p : FilePath).fileName.getD p))
  let now ← match gen? with
    | some g => generatorId g
    | none => currentGenerator root
  if now != r.generator then return some .generatorChanged
  return none

/-- Whether the project at `root` has a Verso blueprint (`Ideil.Project.versoMarker?`: a
generator file at the root or `VersoBlueprint` in its Lake manifest; a `blueprint/` folder alone
is not one, a LaTeX blueprint has one too). -/
def versoBlueprint (root : FilePath) : IO Bool :=
  return (← versoMarker? root).isSome

/-- The generated site of the project `root` belongs to (`folder?`), when one was generated. -/
def existing? (root : FilePath) (folder? : Option FilePath := none) : IO (Option FilePath) := do
  let some folder ← (match folder? with | some f => pure (some f) | none => CodeSite.folder? root)
    | return none
  let d := siteDir folder
  return if ← fileExists (d / "index.html") then some d else none

end Ideil.Project.CodeSite
