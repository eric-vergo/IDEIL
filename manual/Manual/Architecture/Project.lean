/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Arch
import Manual.Figures.Legend
import VersoManual
import Manual.Meta
import Ideil.Project.Workspace
import Ideil.Project.Setup
import Ideil.Project.DefaultTarget
import Ideil.Project.Engines
import Ideil.Project.Build
import Ideil.Project.Tree
import Ideil.Project.Ignore
import Ideil.Project.Search
import Ideil.Project.Git
import Ideil.Project.ConfigDir
import Ideil.Project.Config
import Ideil.Project.Session
import Ideil.Project.ThemeFile
import Ideil.Project.ScratchFile
import Ideil.Project.Recovery
import Ideil.Project.Ilean
import Ideil.Project.IleanRefs
import Ideil.Project.WorkspaceSymbols
import Ideil.Project.Trust
import Ideil.UI.App
import Ideil.UI.EngineBridge

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Project Services" =>
%%%
tag := "arch-project"
htmlSplit := .never
%%%

`Ideil.Project` is everything IDEiL knows about the folder it works in: the Lake workspace and its
toolchain, the search path a Lean file needs, builds, the file tree and quick open, project-wide
search and replace, git, and the settings and session files. Its modules are the side of the editor
that touches the file system and runs programs, always through IDEiL's own runtime
({ref "arch-rt"}[The Runtime Layer]) and always called from a background job, never from the UI
thread: the editor's reducer asks for the work as a command, and the answer comes back as an event
({ref "arch-overview-reducer"}[The Pure Reducer]).

The blueprint, the in-process web server, the manual and the web viewer are project services too;
they have a chapter of their own, {ref "arch-sites"}[Blueprints and Sites].

# Workspaces and Lake
%%%
tag := "arch-project-workspace"
%%%

IDEiL does not link Lake. Everything Lake-specific goes through the `lake` program, so IDEiL works
with whatever Lake a project's toolchain has, and a fault or a long operation in the `lake`
process never takes the editor down with it.

: Finding the workspace

  {name}`Ideil.Project.find?` walks up from a file to the nearest directory with a
  {file}`lakefile.lean` or `lakefile.toml` and reads its {file}`lean-toolchain`; without one, the
  toolchain
  elan picks for the folder ({api}`Ideil.Project.ElanToolchain`,
{name}`Ideil.Project.ElanToolchain.forDir`:
  elan's settings and toolchains are read, never changed).
  {name}`Ideil.Project.engineWorkspace?` then climbs further while the enclosing workspace includes
  the one found as a package (a path dependency, or a package under `.lake/packages`): that is the
  workspace Lake and the Lean server use from the root, so a nested package's own manifest is never
  resolved by mistake.

: The toolchain

  {name}`Ideil.Project.toolchainBin?` resolves the project's {file}`lean-toolchain` to elan's
  toolchain directory, so `lake` and the external engine run the project's own toolchain by full
  path rather than relying on elan's default. The project's own {file}`lean-toolchain` goes through
  the
  same resolver as elan's default ({name}`Ideil.Project.ElanToolchain.resolveName`), so elan's short
  forms (`v4.34.1`) and channels (`stable`: the newest installed release) work as in a terminal;
  elan's overrides and the {file}`lean-toolchain` files of parent folders are looked up along the
  real
  path. The directory is one path component under `toolchains/`
  ({name}`Ideil.Project.toolchainDir?`): a name that starts with `.`, such as `..`, is refused with
  a message instead of being resolved outside it. A project on another Lean version than IDEiL's
  4.36 is flagged ({name}`Ideil.Project.Workspace.foreignToolchain?`): only the external engine can
  check it ({ref "arch-engine-external"}[The External Engine]).

  These files are read before the folder is trusted, so they are read as untrusted input: every
  control file ({file}`lean-toolchain`, the lakefile's probe, {file}`lake-manifest.json`'s, elan's
  `settings.toml`) goes through {name}`Ideil.Rt.IO.readControl`, which reads only a regular file,
  opened without following a link and without blocking, up to a cap
  ({name}`Ideil.Rt.IO.controlFileMax`, 4 KiB; 64 KiB for elan's settings,
  {name}`Ideil.Project.ElanToolchain.settingsMax`), so a FIFO, a device, a link or a huge file
  cannot stall the editor. A file that cannot be read gives
  {name Ideil.Project.ToolchainOrigin.unreadable}`ToolchainOrigin.unreadable` and the
  message "cannot resolve the toolchain of …: …"; `find? (toolchain := false)` and
  `engineWorkspace? (toolchain := false)` find the workspace without reading its toolchain at all
  ({name Ideil.Project.ToolchainOrigin.notRead}`ToolchainOrigin.notRead`), which is what the trust
  check uses.

: The search path

  {name}`Ideil.Project.searchPath` asks Lake which `.olean` roots a file's imports live in:
  `lake --no-build setup-file` (`--no-build` makes it fail at once when an import is out of
  date, so a project that was never built reports "run build" instead of starting a long build)
  and, beside it, one `lake env printenv`, whose `LEAN_PATH` stands in when `setup-file` fails and
  whose `LEAN_SRC_PATH` serves go to definition. The project's own library directories are
  appended, so that a worker started for a file that imports only Mathlib can still open the
  project's next file. The same lookup fills the project's record, from which a later file of the
  project starts its engine at once while its own `setup-file` runs behind
  ({ref "arch-engine-start"}[Starting in a Lake Project]). Results are cached per workspace and
  file, records per workspace, in the app's process only, together with the modification times
  and sizes of the root's {file}`lakefile.lean`, `lakefile.toml`, {file}`lake-manifest.json` and
  {file}`lean-toolchain`; a changed configuration runs Lake again. Every call has a timeout. A
  workspace
  whose dependencies are not downloaded runs no Lake at all ({name}`Ideil.Project.missingDeps`):
  Lake would start downloading, and that is Build's job.

: Imports that are not built

  When `setup-file` exits with Lake's "out of date" code, the warning names the module and the
  command that builds it ({name}`Ideil.Project.notBuiltFor`): the first of the file's direct imports
  (read with Lean's own header parser, `Lean.parseImports'`) without an `.olean` in the project's
  or the toolchain's library directories, else the first that Lake's `✖ … Building M` lines
  report. {api}`Ideil.Project.DefaultTarget` reads the lakefile, without running it, for what a
  plain `lake build` builds (the default targets' roots and globs and the root package's modules
  they import); Build (F7) is offered only for a module in that set, `lake build <Module>` for any
  other. The late answer of a file that started from the project record carries the same text.

: Blueprint folders

  {name}`Ideil.Project.Workspace.blueprint?` finds a Verso blueprint by its generator file at the
  root (`BlueprintMain.lean`, `VbpMain.lean`) or `VersoBlueprint` in the manifest
  ({name}`Ideil.Project.versoMarker?`); a `blueprint/` folder alone is not one.
  {name}`Ideil.Project.latexBlueprintAt?` recognises leanblueprint's layout in `blueprint/` (one of
  {name}`Ideil.Project.latexMarkers` in `src/`, or a TeX file with a `\lean{…}` macro): IDEiL never
  builds it, and {name}`Ideil.Project.LatexBlueprint.texFiles` lists its TeX for a generated site's
  LaTeX column. Both only read files, so they run in a restricted folder too.

: Sources of other modules

  The engine's {api}`Ideil.Engine.SrcPath` resolves a module name to its `.lean` file for go to
  definition, from roots IDEiL chooses ({name}`Ideil.Engine.SrcPath.roots`: `LEAN_SRC_PATH`, the
  workspace's source path, the root and `.lake/packages/*`, the toolchain's sources). The
  toolchain's own lookup would search next to the running executable — IDEiL's — and lose every
  toolchain target.

{api}`Ideil.Project.Engines` puts these together to create an engine for a file
({ref "arch-engine-tool"}[The `ideil-engine` Tool]): the external engine runs in the workspace root
with the project's `lean` on the workspace's route ({name}`Ideil.Project.route`: lean-beam's plugin
on a toolchain of 4.36 or newer that carries it, the plain server on any other) and Lake's search
paths; the embedded and
supervised engines get the search path, the dynamic libraries and the source roots as arguments,
so the worker never runs Lake itself.

Every JSON text IDEiL reads from a project or its build products ({file}`lake-manifest.json`, Lake's
`setup-file` answer, a blueprint's manifest and caches, the auto-blueprint data) goes through
{name}`Ideil.Project.JsonCap.parse` or {name}`Ideil.Project.JsonCap.parsePruned`: a text nested
deeper than {name}`Ideil.Core.JsonDepth.maxDepth` (512 levels) is refused before any parser runs,
as a malformed file is, with "its arrays and objects are nested more than 512 levels deep (IDEiL
reads at most 512): not read".

# Builds
%%%
tag := "arch-project-build"
%%%

{name}`Ideil.Project.start` runs the workspace toolchain's `lake build` in the root and
returns at once with a {name}`Ideil.Project.Run`: two background tasks append the output's
lines as they arrive, a third waits for the exit code, and the editor reads a
{name}`Ideil.Project.Snapshot` each tick, which only reads references.
{name}`Ideil.Project.parseLocation` recognises both of the forms in which Lean reports a problem in
build output (`error: Path/File.lean:6:8: msg` from Lake and `Path/File.lean:6:8: error: msg` from
`lean`), so build errors appear in the Problems list and in files that are not open. A failed run
whose output has none says so honestly: {name}`Ideil.Project.finishedSummary` quotes its last error
line ({name}`Ideil.Project.lastErrorLine?`) instead of `0 errors`.

```lean (name := projectBuildEx)
open Ideil.Project in
#eval
  ["error: Foo/Bar.lean:6:8: unknown identifier 'x'",
   "Foo/Baz.lean:3:1: warning: unused variable",
   "✔ [12/40] Built Foo.Qux"].map fun l =>
    (parseLocation 0 l).map fun e =>
      (e.file, e.line, e.col, e.isError)
```

```leanOutput projectBuildEx (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
[some ("Foo/Bar.lean", 6, 8, true), some ("Foo/Baz.lean", 3,
 1, false), none]
```

{name}`Ideil.Project.startWith` runs any `lake` subcommand the same way; the blueprint
builds use it. {name}`Ideil.Project.Run.cancel` ends a run and every process below it: the
child is stopped first, so it cannot start new processes while its tree is listed; then the whole
tree gets `SIGTERM`, and `SIGKILL` 300 ms later if anything is left. The run then reports exit code
130 and a last line `cancelled`.

A build also ends with the editor, however the editor ends. `startWith` and the resident blueprint
session start their child with {name Ideil.Rt.IO.SpawnArgs.ownGroup}`SpawnArgs.ownGroup`: it runs in
a process group led by a stopped
`/bin/sleep` placeholder, so when the editor's process ends in any way (a quit, a crash, a kill)
the group is orphaned and the system sends it `SIGHUP` and `SIGCONT`, which ends Lake and the
`lean` processes it started ({ref "arch-rt-proc"}[Processes]).

# Files, Quick Open and Search
%%%
tag := "arch-project-files"
%%%

Every file the editor reads whole is read by {name}`Ideil.Rt.IO.readUser` (and
{name}`Ideil.Rt.IO.readBytes`, {name}`Ideil.Rt.IO.readFile` on top of it): symbolic links are
followed (a loop fails at once), the file is opened without blocking, it is read only when the
opened descriptor is a regular file, and at most {name}`Ideil.Rt.IO.userFileMax` bytes (256 MiB)
are read. A FIFO, a device, a socket, a directory, a link loop or a larger file is refused with
its reason ({name}`Ideil.Rt.IO.UserRefusal`), which {name}`Ideil.Core.Document.load` shows as the
tab's load error. An image tab reads its file in a task: {name}`Ideil.UI.syncImageProbes` (once a
tick) starts {name}`Ideil.UI.readImage` for each tab that waits ({name}`Ideil.UI.ImageInfo` with
`checking`), which reads the file once and hands its bytes to the GUI under their hash, stops the
task of a tab that closed, and through {name}`Ideil.UI.pollImages` compares the shown image files
with the stamps their reads saw; {name}`Ideil.UI.State.imageProbedMsg` takes only the answer of
the probe its tab waits for. The reach gate (`lake exe ideil-reach
check`, the `reach` stage) names every other declaration that opens a file and fails on a new
one.

{api}`Ideil.Project.Tree` lists directories for the sidebar, walks the workspace for quick open
(skipping `.lake`, `.git`, `node_modules` and hidden suffixes, with a cap on the number of files),
finds the tree root for a file, keeps the recent-files and recent-projects lists, and moves files to
the Trash ({name}`Ideil.Project.Tree.trashWith`, which never deletes for good: a failed move throws,
and the Explorer then asks VS Code's question before a permanent delete).
{name}`Ideil.Project.Tree.walkWith` is the one recursive tree walk, and every recursive walk of the
code goes through it with its rules ({name}`Ideil.Project.Tree.WalkRules`: what to skip, a file cap,
and how to treat links, {name}`Ideil.Project.Tree.WalkLinks`: follow those inside the workspace,
list linked files only, or follow none); the reach gate (the `reach` stage of `qa.sh`) names
every other declaration that lists a folder and fails on a new one, and the table of walks is in
{file}`LeanTests/Reach/Allow.lean`. The
workspace walk follows a symbolic link only when its target, fully resolved at the time of the walk,
lies inside the workspace ({name}`Ideil.Project.Tree.walkEntryWith`,
{name}`Ideil.Project.Tree.insideReal`) and is not inside the repository's `.git`
({name}`Ideil.Project.Tree.underGit`; links into `.lake` are followed): it walks the real
directories first, then the links to directories it found, in that order, and keeps the set of real
directories walked, so each is walked once (a link cycle, a link to an ancestor and two links to one
folder all end) and no file outside the workspace, or in its `.git`, is listed, searched or replaced
in; its order is depth first by name ({name}`Ideil.Project.Tree.depthFirstLt`).
{name}`Ideil.Core.Path.within` is the one textual test of a path inside a folder, and
{name}`Ideil.Project.ConfigDir.canonicalPath` spells a path that may not exist yet canonically.
{name}`Ideil.Project.Search.replaceOnDisk` checks each file's real path against the workspace's
before it reads the file and again just before it writes. Every permanent delete is
{name}`Ideil.Rt.IO.removeAll` ({file}`c/ideil_rmtree.c`: relative to open directory descriptors, at
most
100 levels deep, a deeper folder refused by name), which decides by `lstat(2)` and unlinks a link
instead of following it; the other recursive walks (the blueprint site's pages, the `.ilean` index)
descend only into real directories ({name}`Ideil.Rt.IO.isRealDir`). The audit of every tree walk,
with what each does with a link, is in {file}`docs/design/workspace-and-files.md`.
{api}`Ideil.Project.Ignore` reads the root's {file}`.gitignore` and `.git/info/exclude`, with the
common
subset of git's syntax — comments, `!` to re-include, a trailing `/` for directories only, patterns
anchored by an inner `/`, `*` and `?` within one name, a leading `**/` — and the rule that the last
matching line wins. Quick open leaves out what they ignore, as VS Code does. A {file}`.gitignore` is
written by whoever wrote the repository and is matched against every name of the scan, so
{name}`Ideil.Project.Ignore.globName` follows the set of pattern positions a name's prefix can
reach, which takes at most (pattern length + 1) × (name length + 1) steps whatever the stars;
{name}`Ideil.Project.Ignore.globNameRef` keeps the plain backtracking definition, with fuel, as the
reference the tests compare it with. The rules are pure:

```lean (name := projectIgnoreEx)
open Ideil.Project in
#eval
  let rules := Ignore.parse
    "*.olean\nbuild/\n!keep.olean\n/docs/out"
  [("A.olean", false), ("keep.olean", false),
   ("build", true), ("src/build", true),
   ("docs/out", false), ("x/docs/out", false)].map
    fun (p, dir) => Ignore.ignored rules p dir
```

```leanOutput projectIgnoreEx
[true, false, true, true, true, false]
```

{api}`Ideil.Project.Search` is the file-system side of project-wide search and replace. It walks the
workspace and runs the find bar's own search ({ref "arch-regex"}[Regular Expressions] when the
pattern is a regular expression, compiled once for all files) over every text file — a file over
the size limit, with a NUL byte in its first 8 KiB, or not valid UTF-8 is skipped — and stops at a
cap of hits, or early when a newer search has started. Replacing loads each file with
{name}`Ideil.Core.Document.load` and writes it with `save`, so CRLF line endings and the final
newline survive a project-wide replace. The same module finds declarations by name for Go to Symbol
and the `sorry`s of a project for the sorry tracker.

# Built Modules and Their References
%%%
tag := "arch-project-ilean"
%%%

Lake writes an `.ilean` file next to each `.olean` it builds: the module's declarations with their
ranges, and every identifier the module mentions with its definition and use sites. Lean's language
server answers Find All References across a project from these files, without elaborating it, and
IDEiL does the same. {api}`Ideil.Project.Ilean` is the reader, in Lean's own format
(`Lean.Server.Ilean`, parsed by the toolchain's code): {name}`Ideil.Project.Ilean.modules` lists
the built modules of the workspace and of each package in `.lake/packages`,
{name}`Ideil.Project.Ilean.decls` a module's declarations, and
{name}`Ideil.Project.Ilean.usesOf` the uses of one identifier. A search reads each candidate file's
bytes and parses only the files whose text contains the identifier's key
({name}`Ideil.Project.Ilean.bytesContain`), so a search over Mathlib's nine thousand modules parses
a handful; the packages' module lists are kept until their build directories change. Positions stay
as the file has them — 0-based lines, UTF-16 columns — until a caller converts them with the line's
text ({name}`Ideil.Project.Ilean.colOfUtf16`).
{name}`Ideil.Project.Ilean.isStale` tells a module whose source changed after its build, and
{name}`Ideil.Project.Ilean.unbuilt` the workspace's modules that have no `.ilean` yet.

{api}`Ideil.Project.IleanRefs` turns the engine's Go to Definition answer at the cursor into the
`.ilean` identifier (the declaration of the defining module whose name starts on the definition's
line) and returns the other files' uses as the References tab's rows. The engine bridge runs it
after the engine's own answer for the open file, which it asks for only once the file is checked:
until then the engine knows only the finished prefix, and an empty answer would read as "no
references".

# Workspace Symbols
%%%
tag := "arch-project-workspace-symbols"
%%%

Go to Symbol in Workspace searches every declaration of the workspace, as VS Code's workspace symbol
search does with Lean's language server, which answers it from every `.ilean` file on its search
path. {api}`Ideil.Project.WorkspaceSymbols` builds the same index: the built modules of the
workspace and its packages ({name}`Ideil.Project.Ilean.modules`) and the toolchain's own. It reads
only each file's `decls` object, straight from the bytes
({name}`Ideil.Project.WorkspaceSymbols.declsOfBytes?`):
Lean writes the file as compact JSON with sorted keys, so the declarations come first and the
format version last, and a file of another version is skipped rather than misread. On
PrimeNumberTheoremAnd that is 11,805 modules and 361,860 declarations in one to five seconds on
background tasks; {name}`Ideil.Project.WorkspaceSymbols.get` keeps the index per process and, when
the picker opens again, reads only the files whose modification time changed. A query
({name}`Ideil.Project.WorkspaceSymbols.query`) scores every name with Lean's own fuzzy matcher and
keeps the best thousand, as the server does, in tens of milliseconds.

The picker is quick open's `#` mode ({api}`Ideil.UI.RunSymbols`). Each new query becomes a request
({api}`Ideil.UI.WorkspaceSymbols`) that the engine bridge answers off the main thread
({api}`Ideil.UI.EngineBridge.Symbols`): from the external engine's own `workspace/symbol` on the
lean-beam and plain `lean --server` routes, else from the index, with the open documents' outlines
in place of their files' declarations. A burst of keys while a search runs is answered once, for the
newest query. The picker then orders the rows as VS Code does: by VS Code's own fuzzy score
({api}`Ideil.UI.FuzzyScore`, ported from Code-OSS and checked value for value against VS Code's
scorer; a symbol query is prepared once,
{name Ideil.UI.FuzzyScore.symbolQuery}`FuzzyScore.symbolQuery`, and scored with
`symbolScoreIn?`, at most `maxQueryLen` characters), then by name. The fuzzy matchers give up at
once
on a query longer than the candidate ({name Ideil.UI.Fuzzy.score}`Fuzzy.score`, `pathScore`). A row
from a file edited since
its
build (saved after it, or unsaved in a tab) is marked `(edited since its build)`, and an open file
reached through a link is listed once. The search step runs on every tick
({name Ideil.UI.EngineBridge.pollWsTick}`EngineBridge.pollWsTick`, not inside
{name Ideil.UI.Hooks.poll}`Hooks.poll`), and a finished search wakes the frame loop
after it is marked finished (`answerWake`), so the answer is drawn in the next frame.

# Git
%%%
tag := "arch-project-git"
%%%

{api}`Ideil.Project.Git` runs `git` in the tree root with a five-second timeout, on a job thread:
{name}`Ideil.Project.Git.status` (the branch and the marked paths, from
`status --porcelain=v1 -z -b`), {name}`Ideil.Project.Git.diffU0` (the hunks of the file against
`HEAD`, for the gutter), `show` (the committed text, for the diff view) and `run` (any other
command, for commit and the like). Every call, the Library's included, runs with
{name}`Ideil.Project.Git.callEnv`: the git variables that would choose another repository, work
tree, index or object store, add configuration or start another program are removed
({name}`Ideil.Project.Git.envCleared`; the user's global configuration stays, so a commit keeps the
user's name), and four settings make it a good citizen: `GIT_LITERAL_PATHSPECS=1`, so a path is
always a path and never a pattern; `GIT_OPTIONAL_LOCKS=0`, so `status` never takes the index lock
away from a `git` the user is running in the terminal panel; `LC_ALL=C`, so its output can be
parsed; and `GIT_TERMINAL_PROMPT=0`, so it never waits for a password. Paths are passed relative to
the root, so `/tmp` against
`/private/tmp` on macOS never matters. When `git` is missing, the editor turns the git features off
for the session once instead of reporting an error on every refresh. Parsing the output is pure and
lives with the user interface's git model.

A folder can arrive with its own `.git/config`, and that file can name programs for git to run. What
IDEiL runs on its own — `status`, `rev-parse`, `diff` and `show` — runs none of them:
{name}`Ideil.Project.Git.guardedArgs` puts `-c core.fsmonitor=false` first, adds `--no-textconv` to
`diff` and `show` and `--ignore-submodules=dirty` to `status` (so git starts no `status` inside a
submodule, whose configuration is not looked at; in a folder the user trusted, `fullSubmodules`
leaves it out and a submodule's own changes are marked), and switches off every filter driver the
repository's own configuration defines; {name}`Ideil.Project.Git.localFilters` finds those names in
`git config --show-scope` output, which only reads configuration. Drivers of the user's own global
configuration keep working. A driver name that `-c` cannot carry means the call is not made. Every
call IDEiL makes on its own, the Library's fetches included, goes through one rule,
{name}`Ideil.Project.Git.guardedArgv`: the drivers are read first
({name}`Ideil.Project.Git.filterReadArgs`), and only when that read succeeded
({name}`Ideil.Project.Git.filtersOf?`: exit 0 lists entries, 1 means none, anything else is a
failure) is the call made, with them switched off; the runner is a parameter, so
{name Ideil.Project.Git.git}`Git.git` and the
Library's `guardedGit` share it. The user's own commands (`run`) get only the first option. The
functions are pure, so the tests check them directly; workspace trust
({ref "arch-project-trust"}[Workspace Trust]) is the gate above them.

# Workspace Trust
%%%
tag := "arch-project-trust"
%%%

Opening a folder must not run the folder's code unasked: its lakefile runs when Lake elaborates it
(`lake setup-file` before every elaboration, `lake build`, `lake exe vbp`), a file's `#eval` and
`initialize` run in the engine, and git reads the folder's configuration. Workspace trust decides,
per folder, whether any of that may start.

{api}`Ideil.UI.TrustPolicy` holds the decision, pure and small. A folder's trust is
{name}`Ideil.UI.Trust` (`trusted`, `restricted`, or `unchecked` while trust is switched off; with
the prompt's types in {api}`Ideil.UI.TrustState`); every command the reducer can emit has an
{name}`Ideil.UI.Effect` ({name}`Ideil.UI.Cmd.effect`, by cases with no catch-all, so a new command
must be classified to compile), and {name}`Ideil.UI.allowed` refuses, in restricted mode, exactly
the five effects that run the folder's code: git, Lake, the engine, blueprint builds and serving a
site built inside the folder (its pages' scripts would run in IDEiL's web view; IDEiL's own manual
is not the folder's and is served in any mode). The tree, the editor, highlighting, search,
Markdown, images, the text outline and the terminal stay.

:::drawn IdeilManual.Figures.Arch.trustPicture
The decision, drawn by calling it: {name}`Ideil.UI.TrustStore.decide` on three cases, and
{name}`Ideil.UI.Trust.permits` for every constructor of {name}`Ideil.UI.Effect`.
:::

{api}`Ideil.Project.Trust` is the store: one canonical real path per line in the settings folder's
`trust` file. In the test build {env}`IDEIL_TRUST` names another file or, with `off`, switches trust
off
({name Ideil.UI.TrustMode.of}`TrustMode.of` allows `off` only when told to, and only the test build
tells it); the product reads
the settings folder's file only. A record covers its path and everything below it. A path is
recorded only when its line reads back as exactly its record
({name}`Ideil.UI.TrustStore.recordable`: absolute, no control character, no blank at an edge;
{name}`Ideil.UI.TrustStore.lineOf`, `/` recorded as `/`), so a record never names a folder the user
did not agree to; with no settings folder a trusted folder is kept in memory for the run. The
subject of a check is the directory whose code would run: the Lake workspace's root for the engine
and builds ({name}`Ideil.Project.Trust.workspaceSubject`), the repository's top for git
({name}`Ideil.Project.Trust.gitSubject`, which walks the parents of the real path). Trust is on by
default ({name}`Ideil.Project.Trust.onByDefault`). The test suites name their own store: the scratch
home of every suite ({file}`scripts/home-isolate.sh`, {file}`scripts/home_isolate.py`) holds a trust
file naming
the fixture roots (`/tmp`, `$TMPDIR` and the checkout), exported as {env}`IDEIL_TRUST` to every
launch,
and the Lean test mains set {name}`Ideil.Project.Trust.override` to such a file; the tests of trust
itself name an empty file. {file}`scripts/trust-suites-check.py` (a `qa.sh` stage) fails when a
script
starts IDEiL without going through that set-up.

The decision is held by a type. A process that runs a folder's code and code loaded into a
process of IDEiL start only through {api}`Ideil.Rt.Permit`
({name}`Ideil.Rt.Permit.spawn`, {name}`Ideil.Rt.Permit.run`, {name}`Ideil.Rt.Permit.loadDynlib`,
{name}`Ideil.Rt.Permit.loadPlugin`), and each takes a {name}`Ideil.Rt.Permit`: a value whose
constructor is private to that module and that only {name}`Ideil.Rt.Permit.ask` makes, by asking
the process's one trust decision ({name}`Ideil.Project.Trust.decide`, installed once as the
program starts; a second installation throws). The engine's worker and server ask for a new permit
before every start ({name Ideil.Engine.Supervised.State.gate}`Supervised.State.gate`,
{name Ideil.Engine.External.Config.gate}`External.Config.gate`); the built-in engine, Lake's
lookups and builds, git ({api}`Ideil.Project.Git`), the site generator and the extraction take
theirs as an argument. A start site whose trust check was removed has no permit to pass and does
not compile. What runs none of a folder's code (IDEiL's own tools by full path, the user's shell)
uses the ungated primitives ({name}`Ideil.Rt.IO.spawnUngated`, {name}`Ideil.Rt.IO.runUngated`).
That nothing else goes around a permit is checked on the built program by the reach gate (`lake
exe ideil-reach check`, {ref "arch-testing"}[Testing]): every declaration that can reach a
process start, a load of native code, an import, an elaboration or an evaluation takes a permit
or is named with its reason, and so is every use of the engine program's own permit
({name}`Ideil.Rt.Permit.ofInvocation`: a worker started by a supervisor that held the permit, a
file named on `ideil-engine`'s command line) and every import of a start or load function in the
C layer. Its `selftest` plants what the check must report and `plants` what the compiler must
refuse.

A process that outlives its start asks its permit whether it still stands
({name}`Ideil.Rt.Permit.stillHeld`): a permit of the trust decision asks the decision again about
the path it was given for, so a Lake lookup ends when trust is taken back
({name}`Ideil.Project.runWithTimeout`, which says how the child ended:
{name}`Ideil.Project.RunEnd`); a permit of the engine program's own invocation stands while the
process runs, because the trust store was never what allowed it.

The decision is asked where processes start, in two places. The job interpreter,
{name}`Ideil.UI.runJob`, checks every job whose effect runs the folder's code before it starts and
answers a refused one at once ({name}`Ideil.UI.AppJob.refusedAnswer`). The engine bridge's start
path checks before an engine exists: {name}`Ideil.UI.EngineBridge.createEngine` throws
{name}`Ideil.UI.Trust.refusal` in restricted mode, `openOp` never falls back to another engine on
that refusal, the document hooks show the tab as having no engine (`engine: - (restricted)`), and
`onBuild` and `onBlueprint` put the refusal in the Build panel instead of starting Lake. The check
is not made once per folder: {name}`Ideil.UI.EngineBridge.engineGate` asks again, by the folder's
real path at that moment, at every engine process start (`createEngine`, the supervised engine's
`gate`, the external engine's), at every restart and for every text an engine is given to check,
so a trusted folder replaced by a link to an untrusted one turns restricted at once; the bridge's
restart path then closes the workspace's pool members.

The user answers in a dialog IDEiL draws itself, in both front ends ({api}`Ideil.UI.TrustPrompt`,
{api}`Ideil.UI.RunTrust`). With trust on ({name}`Ideil.UI.TrustView`, set at start), an update hook
asks the shell for the subjects of every new workspace root and every new active Lean file
({name}`Ideil.UI.AppJob.checkTrust`, {name}`Ideil.Project.Trust.subjectsOf`: the Lake root, the
repository's top, else the loose file), and opens the prompt for the restricted ones it has not
asked about in this session. *Trust* records exactly those subjects
({name}`Ideil.UI.AppJob.grantTrust`); its answer sends `docSwitched`, so the engine bridge's start
path runs again for the active tab, and with it a git status. *Stay restricted* writes the
subjects to `trust.restricted` beside the trust file ({name}`Ideil.UI.AppJob.rememberRestricted`,
{name}`Ideil.Project.Trust.rememberRestricted`), by the trust file's rules (canonical real paths,
{name Ideil.UI.TrustStore.recordable}`TrustStore.recordable`, the bounded reader); a subject whose
exact path is there
({name}`Ideil.UI.TrustStore.remembers`, never a folder below it) is marked
{name}`Ideil.UI.TrustSubject.remembered` and left out of the prompt's automatic opening
({name}`Ideil.UI.TrustView.toAsk`); no trust decision reads that file. *Forget Choice* and
*Trust* remove it. A project of the recent list, which has no record, asks on its next open
(there is no migration).

The terminal panel's shell ({name}`Ideil.UI.spawnTermPty`) reads the trust of its working folder
when it
starts ({name}`Ideil.UI.termTrusted`: the folder and its Lake workspace): trusted, its `PATH` is the
app's without IDEiL's own
toolchain directory ({name}`Ideil.UI.trustedPath`), so elan's shims lead; restricted, it is the
app's `PATH` unchanged, and the shell starts in the user's home folder with a line above its
prompt that says why and gives the `cd` ({name}`Ideil.UI.termStart`): a prompt that shows the git
branch runs git with the repository's settings in the folder it starts in. Nothing is run or
read in the folder for it.
While a subject is restricted a banner row sits under the title bar
({name Ideil.UI.Layout.banner}`Layout.banner`; in pixels
{api}`Ideil.UI.PxTrust`, VS Code's 26 point banner part), with *Trust…* and a close button. The
blueprint's entry points (`openSite`, `buildAndServe`) refuse before anything is served and open
the prompt, keeping the open for after *Trust*; the shell's refusal of
{name}`Ideil.UI.AppJob.serveSite` leads to the same prompt. The banner's colours are the list
selection's, VS Code's banner defaults, with a fallback that keeps its text at 4.5:1 in every
preset ({name Ideil.UI.PxTrust.colors}`PxTrust.colors`, `PxTrust.minContrast`).

*Workspace: Manage Trust…* on a trusted subject shows the records that cover it
({name Ideil.UI.TrustSubject.records}`TrustSubject.records`, {name}`Ideil.Project.Trust.recordsFor`)
in {name Ideil.UI.TrustPrompt.manageDialog}`TrustPrompt.manageDialog`,
with *Stop Trusting* and *Close* (selected); the subjects are taken one per path
({name Ideil.UI.TrustView.subjects}`TrustView.subjects`,
{name Ideil.UI.TrustView.onePerPath}`TrustView.onePerPath`), so a root and an active file in the
same Lake
project are listed once. *Stop Trusting* is {name Ideil.UI.AppJob.revokeTrust}`AppJob.revokeTrust`:
the shell removes the records and
answers {name Ideil.UI.AppMsg.trustRevoked}`AppMsg.trustRevoked`;
{name Ideil.UI.State.trustRevokedMsg}`State.trustRevokedMsg` then stops every engine member of the
subjects, hidden tabs' included, cancels a running build, stops the served site and shows the
banner, without the prompt.

A file of a toolchain's own sources (the `src/` folder of an installed toolchain, by its real
path, {name}`Ideil.Project.Trust.toolchainSource`) is no subject at all
({name}`Ideil.Project.Trust.subjectsOf` gives none for it): Go to Definition into Lean's sources
asks no question, and Back returns at once.

# Settings Files
%%%
tag := "arch-project-config"
%%%

IDEiL keeps a few files under `~/.config/ideil/`: `config` (the window layout and the editor's
settings), `commands` (the command palette's ten most recently used commands), `scratch` (the
scratchpad's history), `theme.conf` (a custom theme), `sessions/` (one file per workspace: the open
tabs and their cursors, the pane sizes in points and the editor groups' ratio; the text format and
its reader of the older form in cells are {api}`Ideil.UI.SessionText`), `recent` and `projects`
(recently opened files and folders), and the blueprint freshness cache elsewhere. Each owning
module keeps its own API — {name Ideil.Project.Config.load}`Config.load`,
{name Ideil.Project.Session.save}`Session.save`,
{name Ideil.Project.ThemeFile.load}`ThemeFile.load`,
{name Ideil.Project.ScratchFile.load}`ScratchFile.load`, …
— and {api}`Ideil.Project.ConfigDir` holds what they share.

*Every file can be redirected or switched off.* Each has an `IDEIL_*` variable: a path uses another
file, `off` reads and writes nothing. This is what keeps the test suites, which set `off` or a
temporary path, from ever touching the user's own settings; a gate checks that the test executables
leave the home directory alone ({file}`scripts/home-leak-check.sh` runs them with a throwaway home
directory and fails when anything was written there). The rules differ slightly per file and are
kept apart on purpose ({name}`Ideil.Project.ConfigDir.resolve` takes them as parameters): for most
files an empty value means the default path, for `recent` it means off, and {env}`IDEIL_THEME` also
accepts the words `light` and `dark`.

```lean (name := projectConfigEx)
open Ideil.Project in
#eval
  let home := some "/Users/a"
  let r (e : Option String) n (off := false) :=
    ConfigDir.resolve e home n (emptyIsOff := off)
  [r none "config", r (some "off") "config",
   r (some "") "recent" (off := true),
   r (some "/tmp/t.conf") "theme.conf"].map
    (·.map toString)
```

```leanOutput projectConfigEx (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
[some "/Users/a/.config/ideil/config", none, none,
 some "/tmp/t.conf"]
```

*Every read is bounded.* {name}`Ideil.Project.ConfigDir.read` resolves a link first, then reads
only a regular file through {name}`Ideil.Rt.IO.readControl`, within the file's cap
({name}`Ideil.Project.ConfigDir.smallCap`, 1 MiB, for `config`, `commands`, `scratch`, `recent`,
`projects` and the trust records; {name}`Ideil.Project.ConfigDir.sessionCap` and
{name}`Ideil.Project.ConfigDir.themeCap`, 4 MiB), as UTF-8. A refused file is noted once per path
({name Ideil.Project.ConfigDir.note}`ConfigDir.note`, shown on the message line through `takeNotes`)
as `<file> not read: <why>; <what
is used>`, and the default applies.

*Every write is atomic and durable.* {name}`Ideil.Project.ConfigDir.writeText` writes the whole file
to a temporary name of its own beside it (`<file>.<pid>-<n>.tmp`, mode 0600, never through a link),
flushes it to the disk ({name Ideil.Rt.IO.writeDurable}`Rt.IO.writeDurable`) and renames it over the
file, so neither another
reader nor a crash ever sees half a file; writes are serialised within the process
({name Ideil.Project.ConfigDir.writeLock}`ConfigDir.writeLock`), and the temporaries of processes
that are gone are swept
({name Ideil.Project.ConfigDir.sweepTemps}`ConfigDir.sweepTemps`). A settings file that is a
symbolic link is written through the link, so
dotfile managers keep working. A file that cannot be read gives `none` and the defaults apply; a
session file that cannot be parsed is moved aside to `.bad` rather than overwritten.

*When they are read and written.* The configuration, the theme and the session are read
synchronously when IDEiL starts, before the first frame. They are written by background jobs the
editor's reducer asks for: the configuration two seconds after the last change, the session on
every change that matters and synchronously right before a quit, the scratchpad history after every
command. The file names on disk are fixed by their owners (a session file is named by a hash of the
workspace root's real path) and must not change, since they name existing users' files.

*Recovery copies* of unsaved buffers live in the settings folder too, in `recover/`, never beside
the user's file: {name}`Ideil.Project.Recovery.path?` names the copy of a file by the 64-bit FNV-1a
hash of its canonical path and its file name (a fixed function, so a later IDEiL finds the copies of
an earlier one, and the next open of the file finds its copy); a never-saved tab's copy and the
scratchpad's are named after the workspace root and the tab's name
({name}`Ideil.Project.Recovery.untitledName`, {name}`Ideil.Project.Recovery.scratchName`), never
after the text. {name}`Ideil.Project.Recovery.write` creates the folder with mode 0700 and writes
the copy durably with mode 0600 ({name Ideil.Rt.IO.writeDurable}`Rt.IO.writeDurable`: a temporary
name of its own, created exclusively, so never through a
link, flushed to the disk itself with `fcntl(F_FULLFSYNC)`, renamed into place, the folder's entry
flushed), so once a write returns the copy survives a power cut. A copy is a header and the text
({name}`Ideil.UI.Backup`); read back it is untrusted input: {name}`Ideil.Project.Recovery.scan`
takes regular files only, of bounded size, and {name}`Ideil.UI.Backup.decode` refuses a damaged
header, path or text, which {name}`Ideil.Project.Recovery.loadFor` sets aside as `.bad`.
{name}`Ideil.Project.Recovery.loadFor` reads each copy's header first
({name}`Ideil.Project.Recovery.readCopy`, {name}`Ideil.Project.Recovery.readHead`,
{name}`Ideil.UI.Backup.headerRoot`) and reads in full only the copies of the opened root; a backup
whose numbers (times, tab, cursor) fit the header's digits ({name}`Ideil.UI.Backup.fits`) encodes
and decodes back unchanged. The terminal editor's crash handler writes `<copy>.crash.tmp` and
renames it over the copy, so a crash during the write leaves the last good copy. Without a settings
folder (`IDEIL_HOME=off`, no `HOME`) the folder is `ideil-recover/` in the per-user temporary folder
({name}`Ideil.Project.Recovery.tempDir`). Started without a folder,
{name}`Ideil.Project.Recovery.loadFor` with an empty root restores the copies whose folder no longer
exists ({name}`Ideil.Project.Recovery.orphan?`), as VS Code's empty window does, instead of keeping
them for good. For the temporary folder, {name}`Ideil.Project.Recovery.userTempDir` takes `$TMPDIR`
when it is a directory of this user nobody else may write, else the folder `confstr` names, never
the shared `/tmp` ({file}`c/ideil_errlog.c`, which finds the stderr logs' folder the same way), and
{name}`Ideil.Project.Recovery.privateDir` checks the folder is this user's own directory and not a
link before any copy is read or written there. The open message names the copy's path. The test
executables point {name}`Ideil.Project.Recovery.dirOverride` at a scratch folder; the terminal
harness ({file}`tests/pty/harness_py.py`) and {file}`scripts/gui-drive.sh` give a launch without a
settings
folder the run's own `TMPDIR`, so no test sees another run's copies.

The formats themselves — `key = value` lines — are the user interface's data types (`UIConfig`,
`Session`, `ThemeSpec`), built on {ref "arch-core-helpers"}[the core's settings format].

# Testing
%%%
tag := "arch-project-tests"
%%%

The project services are tested at three levels. Their pure parts — build-output parsing, the
ignore rules, the per-file settings rules, `setup-file` output, manifest and lakefile parsing — are
unit tests ({file}`LeanTests/Unit.lean`, {file}`LeanTests/SharedHelpers.lean` for the settings
plumbing). The
parts that touch the disk run against temporary directories: project search and replace with CRLF
files and files without a final newline, the tree and its ignore rules, the settings files with
their overrides, and every test executable sets the settings files' `disabled` flags so it never
reads the user's. The parts that run Lake and git are exercised end to end by the pty suite on
fixture projects (`tests/fixtures/lakeproj`) and, with `IDEIL_MATHLIB_DIR`, on a Mathlib project.

# Modules
%%%
tag := "arch-project-modules"
%%%

: {api}`Ideil.Project.Workspace`, {api}`Ideil.Project.Setup`

  The workspace and its toolchain, its Verso or LaTeX blueprint; the search path from Lake (and
  the source path the engine's {api}`Ideil.Engine.SrcPath` searches) and the "imports not built"
  warning.

: {api}`Ideil.Project.DefaultTarget`

  What a plain `lake build` builds, read from the lakefile.

: {api}`Ideil.Project.Engines`

  Creating an engine for a file of a project.

: {api}`Ideil.Project.Build`

  `lake build` and other `lake` runs, their output and their cancellation; the resident blueprint
  session ({ref "arch-sites-build"}[Building a Blueprint]).

: {api}`Ideil.Project.Tree`, {api}`Ideil.Project.Ignore`, {api}`Ideil.Project.Search`

  Directory listings, quick open, recent lists, the Trash; {file}`.gitignore` rules; project-wide
  search,
  replace, symbols and sorries.

: {api}`Ideil.Project.Ilean`, {api}`Ideil.Project.IleanRefs`

  The built modules' `.ilean` files; Find All References across them.

: {api}`Ideil.Project.JsonCap`

  Lean's JSON parser behind the nesting cap of {api}`Ideil.Core.JsonDepth`, for every JSON text
  read from a project or its build products; `parsePruned` also steps over the members of an
  object that the reader did not ask for, without building them.

: {api}`Ideil.Project.Git`

  The `git` calls.

: {api}`Ideil.Project.ConfigDir`, {api}`Ideil.Project.Config`, {api}`Ideil.Project.Session`,
  {api}`Ideil.Project.ThemeFile`, {api}`Ideil.Project.ScratchFile`

  The shared settings-file plumbing; the configuration and command history, session, theme and
  scratchpad history files.

: {api}`Ideil.Project.Recovery`

  Where the recovery copies live, how they are written durably, found and read back.
