/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# The IDEiL build

The Lake build of IDEiL: the Lean libraries, the C and Objective-C objects under `c/`, the
executables, and the test libraries. `lake build` builds the default targets (the `Ideil` library,
the terminal editor `ideil` and the engine `ideil-engine`); every other target is built by name,
e.g. `lake build ideil-gui ideil-test ideil-gui-test`.

## Targets

* `Ideil` (library): the editor, the runtime layer, the kernel and engine, projects. Its C shims
  (`c/ideil_term.c`, `c/ideil_pty.c`, `c/ideil_net.c`, `c/ideil_sys.c`, `c/ideil_signal.c`,
  `c/ideil_errlog.c`, `c/ideil_flush.c`, `c/ideil_rmtree.c`) form the static library `libideil_c`,
  which Lake links into every executable of the package.
* `ideil`: the terminal editor and command line (`Main.lean`), the test build.
* `ideil-engine`: the elaboration engine; the editor also starts it as a supervised worker
  (`--serve`).
* `IdeilGui` (library) and `ideil-gui`: the macOS GUI shell, the test build. The library is Lean
  only and builds everywhere; the executable links the GUI's C and Objective-C objects, raylib and
  the Cocoa frameworks, and is not a default target.
* `ideil-product`, `ideil-gui-product`: the same two programs as the product, which
  `scripts/bundle-app.sh` ships: they honour none of the test hooks (`Ideil.Rt.TestHooks`) and
  the GUI links none of the C test objects (`ideil_gui_hooks_a`), but `c/ideil_gui_nohooks.c`.
* `ideil-test`, `ideil-gui-test`, `ideil-engine-test`, `ideil-kernel-test`, `ideil-rt-test`,
  `ideil-interp-test`: the test executables (`ideil-gui-test` runs the GUI over the stub backend, no
  raylib). `ideil-features` and `ideil-doc-check` are report tools the QA scripts run.
* `LeanTests`: a library that only exists so that Lake builds the test modules the test
  executables import (every module under `LeanTests/`).

## C and Objective-C objects

Every object is one row of a `c_objects` table: `| <target> "<file>"` compiles `c/<file>` to
`<buildDir>/c/<file stem>.o` through `cObj`, with the system C compiler (`cc`; the toolchain's
`leanc` has no libc headers on Linux), `-O2 -fPIC -Werror` first (a warning fails the build;
`scripts/purity-check.sh` checks that every row goes through `cObj`), then the flags of the
table's group from the `CFlags` namespace. A new C file is one row in the table of its flag group
and, for the GUI, one entry in `ideil-gui`'s `moreLinkObjs` or in the archive `ideil_gui_extra_a`.
Each C file stays under 100 lines (`docs/PURITY.md`).

Lake tracks a source file but not the headers it includes, so `cObj` adds them itself:
`localHeaders` follows the `#include "…"` lines of the source and of its headers, and the hashes
of those headers' contents join the object's trace. Editing `c/ideil_gui.h` rebuilds exactly the
objects that include it; touching a file without changing it rebuilds nothing.

## Two builds of one tree

The executables the suites run (`ideil`, `ideil-gui`) are the **test build**: their roots
(`Main.lean`, `IdeilGui/Main.lean`) install the test hooks before anything else
(`Ideil.Rt.TestBuild`), and `ideil-gui` links the C test objects (`ideil_gui_hooks_a`: injected
input, background and watched instances, the page queries of scripts). The **product**
(`ideil-product`, `ideil-gui-product`) has roots that run the same entry points without them
(`ProductMain.lean`, `IdeilGui/ProductMain.lean`) and links `c/ideil_gui_nohooks.c` in place of
the test objects. Both share every other module and object, so the second build costs two links.
`scripts/product-check.sh static` checks a product binary for the hooks' names and the test
objects' symbols. See `docs/decisions/WP7-TR9-product-build.md`.

## The GUI link

`ideil-gui` starts at a C trampoline instead of Lean's `main` (`-e _ideil_gui_entry`): Cocoa needs
the process's main thread, and Lean's runtime runs the Lean `main` on another one. raylib is linked
statically, together with the GLFW it bundles, because the key and mouse hooks call GLFW's public
API, which Homebrew's dynamic library does not export. The macOS SDK comes from `macSdkPath`.

## References

* `docs/PURITY.md`: every C and Objective-C file and the function each one exports.
* `docs/decisions/WP-14-main-thread.md`: the main-thread trampoline.
* `docs/decisions/mac-sdk-tapi.md`: the SDK choice in `macSdkPath`.
* `docs/status/WP6-B4.md`: the tables, the header tracking, and how a change to this file is
  checked (the objects' traces and the executables' link files compared before and after).
-/

open Lake DSL

-- PV3 begin
/-- `-ffile-prefix-map=<toolchain>=/lean` for the C that Lean generates, as `prefixMap` is for the
shims: the toolchain folder of the running Lake (`IO.appPath` is `<toolchain>/bin/lake`), so a
path the compiler records under it never names the builder's account (SECURITY S-13). Given as
`weakLeancArgs`, outside the trace: today's objects carry no such path, so the flag changes no
byte and must not force every object to be compiled again. -/
def leancPrefixMap : IO (Array String) := do
  let tc := ((← IO.appPath).parent.bind (·.parent)).getD "."
  return #[s!"-ffile-prefix-map={tc}=/lean"]
-- PV3 end

package ideil where
  -- Every implicit argument is declared: an unknown identifier in a signature is an error, not a
  -- new variable.
  leanOptions := #[⟨`autoImplicit, false⟩]
  -- PV3 begin
  weakLeancArgs := run_io leancPrefixMap
  -- PV3 end

/-- The Lean-written kernel that replays declarations for the kernel check. A path dependency on
the clone that `scripts/bootstrap.sh` makes and patches with `vendor/patches/lean4lean.patch`. -/
require lean4lean from "vendor/lean4lean"

/-- LeAnTeX, the TeX math renderer in pure Lean (its parser, layout and display list): the math
preview lays formulas out with it. A git dependency at a pinned revision of its repository;
Lake clones it into `.lake/packages/leantex` once, and builds with no network after that. -/
require leantex from git "https://github.com/eric-vergo/LeAnTeX.git" @ "1a4a3d93cb4eaeb358c3c62d614f59ece06be13b"

/-- PILean, the image library in pure Lean (Pillow's role): `ideil-art` draws IDEiL's own pictures
with it at build time (the app icon, the Welcome mark, the disk-image background, the file icons);
no IDEiL executable links it. A git dependency at a pinned revision of its repository; Lake clones
it into `.lake/packages/pilean` once, and builds with no network after that. -/
require pilean from git "https://github.com/eric-vergo/PILean.git" @ "3b6ae17c19b937587484ced231834891447a4557"

/-! ## C and Objective-C objects -/

/-- The raylib installation the GUI compiles and links against: `$RAYLIB_PREFIX`, else Homebrew's
`/opt/homebrew/opt/raylib`. -/
def raylibPrefix : IO String := do
  if let some p ← IO.getEnv "RAYLIB_PREFIX" then return p
  return "/opt/homebrew/opt/raylib"

-- PV3 begin
/-- The raylib the GUI is built with, pinned: the version that `include/raylib.h` defines as
`RAYLIB_VERSION`, and the sha256 of each file of the prefix that the GUI compiles or links
against (the Homebrew bottle of raylib 6.2 for macOS 26 on arm64). Another raylib fails the GUI
build (`raylibCheck`); moving to another raylib is a change of these lines.
`scripts/build-manifest.py inputs` records the same values in the bundle's `BUILD-INPUTS.json`. -/
def raylibPin : String × Array (String × String) :=
  ("6.2", #[
    ("lib/libraylib.a", "e76a28f34f2da001e10edee380506237dd879ee47d673887ff580b8c449330f3"),
    ("include/raylib.h", "7cb38915fa10786af6284abb68d56f1508bf3da2e74d93b9874950981c1fbab9"),
    ("include/raymath.h", "553b0709a3256c33fe3508035b8e9dac77546bea6a2afdca1ec3dc0fd68f4a79"),
    ("include/rcamera.h", "d5b02c7d2a523f88c7f4248047be5292a085c9e47a71b460c43575e218f96293"),
    ("include/rlgl.h", "424d6d7ac018d94cc137b2b489b004aa6ac20045955ebef1c9d2ccfd3ee9bc8e")])

/-- Fails unless the raylib at `pfx` is the pinned one (`raylibPin`): the version, then every
file's sha256 (one `shasum` run). The error's first line names each difference (what was found,
what the pin expects); the lines after it name the pin's place and the exact step that moves the
pin to the raylib found, once that raylib has been reviewed. -/
def raylibCheck (pfx : String) : IO Unit := do
  let (version, files) := raylibPin
  let header : System.FilePath := pfx ++ "/include/raylib.h"
  unless ← header.pathExists do
    throw <| IO.userError s!"raylib: {header} not found (RAYLIB_PREFIX names the raylib prefix)"
  let found := ((← IO.FS.lines header).findSome? fun l =>
    if l.startsWith "#define RAYLIB_VERSION " then (l.splitOn "\"")[1]? else none).getD "?"
  let mut problems : Array String := #[]
  unless found == version do
    problems := problems.push s!"version {found}, the pin is {version}"
  let paths : Array String := files.map fun (f, _) => pfx ++ "/" ++ f
  let missing ← paths.filterM fun (f : String) => return !(← System.FilePath.pathExists f)
  for f in missing do problems := problems.push s!"{f} missing"
  if missing.isEmpty then
    let out ← IO.Process.output { cmd := "shasum", args := #["-a", "256"] ++ paths }
    let sums := out.stdout.splitOn "\n" |>.filterMap fun l => (l.splitOn " ").head?
    for ((f, want), got) in files.zip sums.toArray do
      unless got == want do problems := problems.push s!"{f}: sha256 {got}, the pin is {want}"
  unless problems.isEmpty do
    let quoted := " ".intercalate (paths.map fun f => s!"'{f}'").toList
    throw <| IO.userError <| s!"raylib at {pfx} is not the pinned build " ++
      s!"(lakefile.lean `raylibPin`): " ++ ", ".intercalate problems.toList ++
      s!"\nTo build with this raylib after reviewing it, update the pin in lakefile.lean: in " ++
      s!"`raylibPin` set the version to \"{found}\" (RAYLIB_VERSION in {header}) and each " ++
      s!"file's sha256 to what\n  shasum -a 256 {quoted}\nprints, then check the pin with " ++
      s!"`lake build raylib_pin` (scripts/build-manifest.py reads the same lines)."

/-- The raylib prefix Lake's configuration was elaborated with. The GUI's link arguments
(`guiLinkArgs`, through `run_io`) hold it, and Lake keeps the elaborated configuration whatever
`RAYLIB_PREFIX` says later, until `lake build -R` elaborates it again. -/
def configuredRaylibPrefix : String := run_io raylibPrefix

/-- `none` when the raylib prefix a build runs with (`now`, read when it runs) is the one Lake's
configuration holds (`configured`), else the refusal: the two prefixes and the reset. Without it a
build after a change of `RAYLIB_PREFIX` checked the headers of one raylib and linked another. -/
def raylibPrefixDrift (now configured : String) : Option String :=
  if now == configured then none else
    some <| s!"raylib: RAYLIB_PREFIX names {now}, but Lake's configuration was elaborated with " ++
      s!"{configured}, and the GUI's link arguments still name that raylib (Lake keeps its " ++
      s!"configuration). Run `lake build -R` (with RAYLIB_PREFIX as wanted) to elaborate it again."

/-- Fails with `raylibPrefixDrift`'s refusal unless raylib prefix `now` is the configured one. -/
def raylibPrefixCheck (now : String) : IO Unit := do
  if let some m := raylibPrefixDrift now configuredRaylibPrefix then throw <| IO.userError m
-- PV3 end

/-- The headers that `file` includes with `#include "…"`, transitively. Each name is resolved as
the compiler does for quotes: against the directory of the file that includes it, then against
`file`'s; names found in neither (system headers) are skipped. Lake does not track headers itself,
so `cObj` hashes these into the object's trace. -/
partial def localHeaders (file : System.FilePath) : IO (Array System.FilePath) :=
  go #[file] #[]
where
  go (todo seen : Array System.FilePath) : IO (Array System.FilePath) := do
    let some f := todo.back? | return seen
    let mut todo := todo.pop
    let mut seen := seen
    for l in (← IO.FS.readFile f).splitOn "\n" do
      if l.startsWith "#include \"" then
        let name := ((l.drop 10).takeWhile (· != '"')).toString
        let near := (f.parent.getD ".") / name
        let h := if ← near.pathExists then near else (file.parent.getD ".") / name
        if !seen.contains h && (← h.pathExists) then
          seen := seen.push h
          todo := todo.push h
    go todo seen

/-- `-ffile-prefix-map=<toolchain>=/lean`: the toolchain's folder (under the builder's home, e.g.
`~/.elan/toolchains/…`) is spelled `/lean` in what the compiler records of a path, such as the
`__FILE__` of an assertion in `lean/lean.h`, so no object names the builder's account. -/
def prefixMap : FetchM String := return s!"-ffile-prefix-map={← getLeanSysroot}=/lean"

/-- `c/<src>` compiled to `<buildDir>/c/<src stem>.o` with `-O2 -fPIC -Werror`, `prefixMap` and
then `flags`; rebuilt when the contents of `src` or of a local header it includes change. -/
def cObj (pkg : Package) (src : String) (flags : Array String) : FetchM (Job System.FilePath) := do
  let oFile := pkg.buildDir / "c" / (System.FilePath.mk src).withExtension "o"
  let srcFile := pkg.dir / "c" / src
  let srcJob ← inputTextFile srcFile
  let headers : JobM BuildTrace := do
    (← localHeaders srcFile).foldlM
      (fun t h => return t.mix (← computeTrace (TextFilePath.mk h))) BuildTrace.nil
  buildO oFile srcJob #[] (#["-O2", "-fPIC", "-Werror", ← prefixMap] ++ flags) "cc" headers

/-! ### Flag groups

What follows `-O2 -fPIC -Werror` for each `c_objects` table. There is no `-x objective-c` for the
`.m` files: `buildO` puts the flags after the input file, where clang ignores `-x`, and the `.m`
suffix already selects Objective-C. -/
namespace CFlags
/-- Lean's C headers (`lean/lean.h`), for files that take or return Lean objects. -/
def leanInc : FetchM (Array String) := return #["-I", (← getLeanIncludeDir).toString]
/-- raylib's headers, from the pinned raylib only (`raylibCheck`). -/
def raylib : FetchM (Array String) := do
  let pfx ← raylibPrefix
  raylibCheck pfx
  raylibPrefixCheck pfx
  return #["-I", pfx ++ "/include"]
/-- Lean's and raylib's headers. -/
def leanRaylib : FetchM (Array String) := return (← leanInc) ++ (← raylib)
/-- Lean's headers, deprecation warnings off: macOS 26 deprecates
`posix_spawn_file_actions_addchdir_np`, which is the portable spelling. -/
def leanDepr : FetchM (Array String) := return #["-Wno-deprecated-declarations"] ++ (← leanInc)
/-- Objective-C with automatic reference counting. -/
def objc : FetchM (Array String) := return #["-fobjc-arc"]
/-- Objective-C with ARC and Lean's headers. -/
def objcLean : FetchM (Array String) := return (← objc) ++ (← leanInc)
/-- Objective-C with ARC, deprecation warnings off: the menu bar, the open panel and the start-up
call `activateIgnoringOtherApps:`, which the SDK marks `API_TO_BE_DEPRECATED`. That does not warn
with the SDK 27 command line tools (the web-view files make the same call under `objcLean`); the
flag keeps a later SDK's deprecation from failing these files' `-Werror` build. -/
def objcDepr : FetchM (Array String) := return (← objc) ++ #["-Wno-deprecated-declarations"]
/-- Objective-C with ARC and Lean's headers, deprecation warnings off. -/
def objcDeprLean : FetchM (Array String) := return (← objcDepr) ++ (← leanInc)
/-- `objcDepr` and the elan directory name of the toolchain IDEiL is built with
(`IDEIL_TOOLCHAIN_DIR`, e.g. `leanprover--lean4---v4.35.0`): the app's start-up puts that
toolchain on `PATH` without asking elan (never in the opened document's folder, whose
`lean-toolchain` elan's proxy would act on before any trust check). -/
def objcDeprToolchain : FetchM (Array String) :=
  let dir := s!"leanprover--lean4---v{Lean.versionStringCore}"
  return (← objcDepr) ++ #[s!"-DIDEIL_TOOLCHAIN_DIR=\"{dir}\""]
end CFlags

/-- One row of a `c_objects` table: the target's name and its source file under `c/`. -/
syntax cObjRow := "| " ident str

open Lean in
/-- `c_objects <flag group>` and rows `| <target> "<file>"`: one Lake `target` per row, the object
`cObj pkg "<file>" (← CFlags.<flag group>)`. -/
macro "c_objects " group:ident rows:cObjRow* : command => do
  let flags := mkIdentFrom group (`CFlags ++ group.getId)
  let cmds ← rows.mapM fun
    | `(cObjRow| | $name:ident $src:str) =>
      `(target $name:ident pkg : System.FilePath := do cObj pkg $src (← $flags:ident))
    | _ => Macro.throwUnsupported
  return ⟨mkNullNode cmds⟩

-- The runtime layer's shims (`Ideil.Rt.*`).
c_objects leanInc
  | ideil_term_o "ideil_term.c"  -- termios / raw mode, signals
  | ideil_pty_o "ideil_pty.c"  -- pseudo-terminal spawn and resize, poll(2) (`Ideil.Rt.Pty`)
  | ideil_net_o "ideil_net.c"  -- loopback TCP listen / accept (`Ideil.Rt.Net`)
  | ideil_signal_o "ideil_signal.c"  -- quit signals, the children to end (`Ideil.Rt.Signal`)
  -- TR4 begin
  -- the stderr log files of the GUI and of the terminal UI (the per-user temporary folder)
  | ideil_errlog_o "ideil_errlog.c"
  -- TR4 end
  -- TR15 begin
  -- a file's data, or a folder's entries, flushed to the disk itself (the recovery copies)
  | ideil_flush_o "ideil_flush.c"
  -- TR15 end
  -- FX-TR2b begin
  -- rm -r relative to open folder descriptors (`Ideil.Rt.IO.removeAll`)
  | ideil_rmtree_o "ideil_rmtree.c"
  -- a process's resident memory and CPU time, read in this process (`Ideil.Rt.Proc.sample`)
  | ideil_procinfo_o "ideil_procinfo.c"
  -- FX-TR2b end

c_objects leanDepr
  | ideil_sys_o "ideil_sys.c"  -- POSIX file, process and clock wrappers (`Ideil.Rt.IO`)
  -- FE7 begin
  -- posix_spawnp with the child's class and crash ports (`Ideil.Rt.IO.spawnUngated`)
  | ideil_spawn_o "ideil_spawn.c"
  -- FE7 end

-- FE7 begin
-- the threads' scheduling classes and the worker's park signals (`Ideil.Rt.Qos`)
c_objects leanInc
  | ideil_qos_o "ideil_qos.c"
-- FE7 end

-- EN9 begin
-- the shared-runtime worker's check: a file's sha256, the image holding the Lean runtime
c_objects leanInc
  | ideil_rtcheck_o "ideil_rtcheck.c"
  -- the engine library's exported entry (`libideil_engine.dylib` only)
  | ideil_engine_entry_o "ideil_engine_entry.c"
  -- the shared-runtime worker's launcher (`ideil-engine-rt`, no Lean in it)
  | ideil_engine_rt_o "ideil_engine_rt.c"
-- EN9 end

/-- The runtime layer's C shims as one static library; Lake links an `extern_lib` into every
executable of the package. -/
extern_lib libideil_c pkg := do
  let name := nameToStaticLib "ideil_c"
  let o ← ideil_term_o.fetch
  let o2 ← ideil_sys_o.fetch
  let o3 ← ideil_pty_o.fetch
  let o4 ← ideil_net_o.fetch
  let o5 ← ideil_signal_o.fetch
  let o6 ← ideil_errlog_o.fetch
  let o7 ← ideil_spawn_o.fetch
  let o8 ← ideil_qos_o.fetch
  let o9 ← ideil_rtcheck_o.fetch
  let o10 ← ideil_flush_o.fetch
  let o11 ← ideil_rmtree_o.fetch
  let o12 ← ideil_procinfo_o.fetch
  buildStaticLib (pkg.staticLibDir / name) #[o, o2, o3, o4, o5, o6, o7, o8, o9, o10, o11, o12]

/-! ## Lean libraries and executables -/

@[default_target]
lean_lib Ideil where
  roots := #[`Ideil]
  -- every public declaration documented (`linter.missingDocs` has `ideil-doc-check`'s exemptions)
  leanOptions := #[⟨`linter.missingDocs, true⟩]

/-- The terminal editor, the test build: the test hooks are honoured (`Ideil.Rt.TestBuild`). -/
@[default_target]
lean_exe ideil where
  root := `Main
  supportInterpreter := true

-- TR9 begin
/-- The terminal editor, the product (`scripts/bundle-app.sh` ships it as `ideil`): no test
hooks. -/
lean_exe «ideil-product» where
  root := `ProductMain
  supportInterpreter := true
-- TR9 end

/-- The engine program's module (`EngineMain.lean`: `engineMain` and its commands), which the
program's two roots import: `EngineProductMain.lean` and `EngineTestMain.lean`. -/
lean_lib EngineMain where
  roots := #[`EngineMain]

/-- The elaboration engine; also the supervised worker (`--serve`) that the CLI and the editor
start. -/
@[default_target]
lean_exe «ideil-engine» where
  root := `EngineProductMain
  supportInterpreter := true

/-- The engine program with the test hooks installed (`EngineTestMain.lean`): what the suites run
when the engine itself must honour a hook (a worker's fault, a worker's memory read from a
file). Never bundled, not a default target. -/
lean_exe «ideil-engine-hooks» where
  root := `EngineTestMain
  supportInterpreter := true

-- EN9 begin
/-- The engine library's link arguments after Lake's own for a library against the shared runtime
(which has every Lean symbol looked up at load time): the toolchain's runtime libraries by name,
so that the library binds to them, and through them to the copies the launcher loaded, by their
install names (`@rpath/…`) and fails at load when one lacks a symbol; its own install name; dead
code stripped. -/
def sharedRuntimeLinkArgs : Array String :=
  #["-lleanshared", "-lleanshared_1", "-lleanshared_2", "-lInit_shared", "-lLake_shared",
    "-Wl,-install_name,@rpath/libideil_engine.dylib", "-Wl,-dead_strip"]

/-- The engine library: the objects of `ideil-engine` (the same modules, extern libraries and
lean4lean) and `c/ideil_engine_entry.c`, linked against the Lean toolchain's shared runtime
(`libleanshared.dylib` and its companions, `libInit_shared.dylib`, `libLake_shared.dylib`) as
Lake links a plugin, instead of carrying the runtime as `ideil-engine` does. Its install name is
`@rpath/libideil_engine.dylib` and it has no rpath: no builder's path is in it. It is only ever
loaded by `ideil-engine-rt`, which loads those libraries first. -/
@[default_target]
target «ideil-engine-lib» pkg : System.FilePath := do
  let some exe := pkg.findLeanExe? `«ideil-engine» | error "no `ideil-engine` executable"
  let info ← exe.root.linkInfoExport.fetch
  let entry ← ideil_engine_entry_o.fetch
  let file := pkg.sharedLibDir / nameToSharedLib "ideil_engine"
  info.bindM (sync := true) fun info => entry.mapM fun e => do
    addPureTrace sharedRuntimeLinkArgs "sharedRuntimeLinkArgs"
    addPureTrace info.args "linkArgs"
    let lib ← buildLeanSharedLibSync "ideil_engine" file (info.objs.push e) #[]
      (info.args ++ sharedRuntimeLinkArgs)
    return lib.path

/-- The shared-runtime worker's launcher (`c/ideil_engine_rt.c`): a plain C program, linked
against the system's libraries only, that loads the toolchain's runtime libraries and then
`libideil_engine.dylib` by the absolute paths its supervisor passes. -/
@[default_target]
target «ideil-engine-rt» pkg : System.FilePath := do
  let o ← ideil_engine_rt_o.fetch
  let file := pkg.binDir / "ideil-engine-rt"
  buildFileAfterDep file o fun o =>
    compileExe file #[o.toString, "-mmacosx-version-min=26.0"] "cc"
-- EN9 end

/-- The unit tests of the pure editor, UI, terminal and project modules. -/
lean_exe «ideil-test» where
  root := `LeanTests.Unit

/-- The engine's tests, among them the embedded-engine helpers that need `Lean.*` (`classify`,
`declsOfStx`, `tagOf`) and the engine client. -/
lean_exe «ideil-engine-test» where
  root := `LeanTests.Engine
  supportInterpreter := true

/-- The lean4lean replay path on hand-built declarations; see `tests/kernel/run.sh`. -/
lean_exe «ideil-kernel-test» where
  root := `LeanTests.Kernel
  supportInterpreter := true

/-- `Ideil.Rt.IO` checks. -/
lean_exe «ideil-rt-test» where
  root := `LeanTests.Rt

-- TR10 begin
/-- Random inputs for the parsers and pure helpers, with oracles, shrinking and stored regression
cases (`LeanTests/Fuzz/`); the `fuzz` stage of `scripts/qa.sh`. -/
lean_exe «ideil-fuzz» where
  root := `LeanTests.FuzzMain

-- TR10 end
/-- The Lean IR interpreter, tested differentially against `Environment.evalConst`. -/
lean_exe «ideil-interp-test» where
  root := `LeanTests.Interp
  supportInterpreter := true

/-! ## The GUI

The editor's `Screen` cells and pixel chrome drawn through a backend interface. `IdeilGui` is Lean
only, and it and the stub-backend test `ideil-gui-test` build on every platform; `ideil-gui` links
raylib and the Cocoa frameworks and is not a default target. The C files are wrapped in
`#ifdef __APPLE__`, so their objects are empty elsewhere. -/
lean_lib IdeilGui where
  roots := #[`IdeilGui]
  globs := #[.andSubmodules `IdeilGui]
  leanOptions := #[⟨`linter.missingDocs, true⟩]

-- The GUI's C objects with raylib's headers.
c_objects leanRaylib
  | ideil_gui_o "ideil_gui.c"  -- the window, the cell canvas, the frame
  | ideil_gui_input_o "ideil_gui_input.c"  -- mouse, clipboard, window title and DPI scale
  | ideil_gui_font_o "ideil_gui_font.c"  -- fonts with fallbacks, metrics, zoom
  -- cell size, grid size, canvas PNG; owns the globals declared in `c/ideil_gui.h`
  | ideil_gui_win_o "ideil_gui_win.c"
  -- GLFW char / key hooks: every typed character, F12 kept from raylib's screenshot key
  | ideil_gui_keys_o "ideil_gui_keys.c"
  -- GLFW mouse button / scroll hooks: every edge in order, the wheel summed per frame
  | ideil_gui_mbtn_o "ideil_gui_mbtn.c"
  -- on-demand fallback glyphs: CJK, Hangul, subscripts
  | ideil_gui_glyphs_o "ideil_gui_glyphs.c"
  | ideil_gui_image_o "ideil_gui_image.c"  -- image tabs: texture cache and replay
  -- keyed in-memory bitmaps, filled by the math renderer
  | ideil_gui_imgmem_o "ideil_gui_imgmem.c"
  -- the pixel chrome: the UI font, the chrome op store, the Codicons
  | ideil_gui_ui_o "ideil_gui_ui.c"
  | ideil_gui_px_o "ideil_gui_px.c"
  -- FX-TX begin
  -- the chrome op store replayed into the frame
  | ideil_gui_pxplay_o "ideil_gui_pxplay.c"
  -- FX-TX end
  | ideil_gui_icons_o "ideil_gui_icons.c"
  -- the canvas drawn tile by tile, the text cursor at a point
  | ideil_gui_tiles_o "ideil_gui_tiles.c"
  -- a test hook: `IDEIL_GUI_SCALE=2`, a 2x offscreen frame on a 1x display
  | ideil_gui_scale_o "ideil_gui_scale.c"
  -- anti-aliased rounded rectangles
  | ideil_gui_shape_o "ideil_gui_shape.c"
  -- the canvas's cell runs, queued for the main thread
  | ideil_gui_runq_o "ideil_gui_runq.c"
  -- UI text from CoreText glyphs (the atlas in C, the raster in `c/ideil_gui_ct.m`)
  | ideil_gui_uitext_o "ideil_gui_uitext.c"
  -- the editor's cell glyphs from the same CoreText atlas
  | ideil_gui_monotext_o "ideil_gui_monotext.c"
  -- the frame's end (raylib's EndDrawing in its steps) and the frame trace's timestamps
  | ideil_gui_trace_o "ideil_gui_trace.c"
  -- TR3 begin
  -- the web tabs' event queue (a page's own navigations take at most 48 of its 64 places)
  | ideil_gui_webq_o "ideil_gui_webq.c"
  -- TR3 end
  -- FE5 begin
  -- a test hook: wheel lines of `IDEIL_GUI_INJECT` through GLFW's scroll input
  | ideil_gui_wheelinj_o "ideil_gui_wheelinj.c"
  -- FE5 end
  -- FE6 begin
  -- the frame's pace at the display's refresh rate, and the loop's event poll
  | ideil_gui_pace_o "ideil_gui_pace.c"
  -- FE6 end
  -- TH9 begin
  -- the system's light or dark appearance, for a theme that follows it (read only)
  | ideil_gui_appear_o "ideil_gui_appear.c"
  -- TH9 end
  -- TR9 begin
  -- the pointer now and the window's frame changes, through GLFW (both builds)
  | ideil_gui_pointer_o "ideil_gui_pointer.c"
  -- a test hook: whether a step script drives the run (the test build only)
  | ideil_gui_testhooks_o "ideil_gui_testhooks.c"
  -- the product's inert stand-ins for the test objects of `ideil_gui_hooks_a`
  | ideil_gui_nohooks_o "ideil_gui_nohooks.c"
  -- TR9 end

-- The process entry and the main-thread job queue (Cocoa needs the main thread, and Lean's runtime
-- runs the Lean `main` on another one), and the stderr log of a Finder launch.
c_objects raylib
  | ideil_gui_main_o "ideil_gui_main.c"

-- PV3 begin
/-- The raylib pin checked on its own (`lake build raylib_pin`), as the GUI's objects check it:
the raylib `RAYLIB_PREFIX` names when it runs, then that it is the one Lake's configuration holds
(`raylibPrefixDrift`). `tests/build/provenance.sh` checks both on the installed raylib and on fake
prefixes. -/
target raylib_pin : Unit := do
  let pfx ← raylibPrefix
  raylibCheck pfx
  raylibPrefixCheck pfx
  return Job.nil
-- PV3 end

-- Objective-C with ARC.
c_objects objc
  -- in-process test input; the point of the event being dispatched
  | ideil_gui_inject_o "ideil_gui_inject.m"
  -- a test hook: `blur`, another window of the process made key
  | ideil_gui_inject2_o "ideil_gui_inject2.m"
  -- resize test hooks (`drag`, `anim`, `zoom`, `fullscreen`)
  | ideil_gui_inject3_o "ideil_gui_inject3.m"
  -- web tabs: the host view of each page, its keys
  | ideil_gui_webview3_o "ideil_gui_webview3.m"
  -- find in page (Cmd-F on a focused web page)
  | ideil_gui_webfind_o "ideil_gui_webfind.m"
  -- the web tabs' navigation delegate (external links, history flags)
  | ideil_gui_webview5_o "ideil_gui_webview5.m"
  | ideil_gui_ct_o "ideil_gui_ct.m"  -- one glyph at a time through CoreText

c_objects objcLean
  -- live frames during a window resize
  | ideil_gui_live_o "ideil_gui_live.m"
  | ideil_gui_livelayer_o "ideil_gui_livelayer.m"
  -- the idle wait for a Cocoa event, without taking it from the queue
  | ideil_gui_idle_o "ideil_gui_idle.m"
  -- a WKWebView per web tab: show, hide, the event queue, snapshots
  | ideil_gui_webview_o "ideil_gui_webview.m"
  -- web tabs in their own windows (detach, dock), the viewer mode
  | ideil_gui_webview2_o "ideil_gui_webview2.m"
  -- the web views' data store, the failed-load page, bringing the main window to the front
  | ideil_gui_webview4_o "ideil_gui_webview4.m"
  -- a script in a web tab's page (the freshness banner, the reload)
  | ideil_gui_webeval_o "ideil_gui_webeval.m"
  -- a test hook: the scripted GUI's page queries
  | ideil_gui_webtest_o "ideil_gui_webtest.m"
  -- a test hook: `IDEIL_GUI_BACKGROUND=1`, a never-active, off-screen instance
  | ideil_gui_bg_o "ideil_gui_bg.m"
  -- a test hook: `IDEIL_GUI_BACKGROUND=watch`, that instance shown on the display, captioned
  | ideil_gui_watch_o "ideil_gui_watch.m"
  -- the unified title bar
  | ideil_gui_titlebar_o "ideil_gui_titlebar.m"

c_objects objcDeprLean
  -- the macOS menu bar, activation, the menu command queue
  | ideil_gui_menu_o "ideil_gui_menu.m"
  -- the Open Folder / Open File panel (NSOpenPanel), documents sent to the running app
  | ideil_gui_open_o "ideil_gui_open.m"

c_objects objcDeprToolchain
  -- IDEiL.app's start-up before the Lean thread: the document Apple Event, the toolchain on PATH
  | ideil_gui_cocoa_o "ideil_gui_cocoa.m"

/-- Ten of the GUI's objects in one static archive, linked into both builds (the in-memory masks
of the formulas' paths, the web navigation delegate and the web tabs' event queue, the live
resize, the cell run queue, the frame's end with the frame trace, the frame's pace and event poll,
the pointer, the system's appearance, the chrome op store's replay). `moreLinkObjs` takes a `#[…]`
literal of targets, which stops elaborating past 32 entries; the executables' literals hold 32, so
further objects go in here. -/
target ideil_gui_extra_a pkg : System.FilePath := do
  let os := #[← ideil_gui_imgmem_o.fetch, ← ideil_gui_webview5_o.fetch,
    ← ideil_gui_live_o.fetch, ← ideil_gui_livelayer_o.fetch, ← ideil_gui_runq_o.fetch,
    ← ideil_gui_trace_o.fetch,
    ← ideil_gui_webq_o.fetch, ← ideil_gui_pace_o.fetch, ← ideil_gui_pointer_o.fetch,
    ← ideil_gui_appear_o.fetch, ← ideil_gui_pxplay_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_gui_extra.a") os

-- TR9 begin
/-- The GUI's C test objects, linked into the test build `ideil-gui` only (the product links
`c/ideil_gui_nohooks.c` instead): in-process input (`tap` lines, `blur`, the resize hooks, the
wheel lines of `IDEIL_GUI_INJECT`), the background and watched instances
(`IDEIL_GUI_BACKGROUND`), the scripted GUI's page queries, and whether a step script runs. -/
target ideil_gui_hooks_a pkg : System.FilePath := do
  let os := #[← ideil_gui_inject_o.fetch, ← ideil_gui_inject2_o.fetch,
    ← ideil_gui_inject3_o.fetch, ← ideil_gui_wheelinj_o.fetch, ← ideil_gui_bg_o.fetch,
    ← ideil_gui_watch_o.fetch, ← ideil_gui_webtest_o.fetch, ← ideil_gui_testhooks_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_gui_hooks.a") os
-- TR9 end

/-- The macOS SDK the GUI links against: `xcrun --show-sdk-path` (honours `SDKROOT`), unless that
SDK's TAPI stubs name a target Lean 4.35's bundled `ld64.lld` rejects (`arm64e.x1-macos` since
Command Line Tools 27: "could not load TAPI file ... unknown target"); then the newest sibling
`MacOSX*.sdk` whose stubs it can read (CLT 27 keeps the 26.5 SDK installed next to 27.0). See
`docs/decisions/mac-sdk-tapi.md`. -/
def macSdkPath : IO String := do
  let sdk :=
    (← IO.Process.output { cmd := "xcrun", args := #["--show-sdk-path"] }).stdout.trimAscii.toString
  let unreadable (s : String) : IO Bool := do
    let tbd : System.FilePath := s ++ "/System/Library/Frameworks/Cocoa.framework/Cocoa.tbd"
    unless ← tbd.pathExists do return false
    return ((← IO.FS.readFile tbd).splitOn "arm64e.x1").length > 1
  unless ← unreadable sdk do return sdk
  let dir := (System.FilePath.mk sdk).parent.getD "/Library/Developer/CommandLineTools/SDKs"
  let mut best := sdk
  for e in (← dir.readDir).qsort (·.fileName < ·.fileName) do
    let n := e.fileName
    if n.startsWith "MacOSX" && n.endsWith ".sdk" && (n.drop 6).front.isDigit then
      unless ← unreadable e.path.toString do best := e.path.toString
  return best

/-- The link arguments of both GUI builds. `-e`: start at the trampoline in `c/ideil_gui_main.c`,
which keeps the main thread for Cocoa. raylib is linked statically (`libraylib.a`, with the GLFW
it bundles) so that `c/ideil_gui_keys.c` can call GLFW's public API, which Homebrew's dylib does
not export. -/
def guiLinkArgs : IO (Array String) := do
  let rl ← raylibPrefix
  -- Lean's bundled clang / lld has no macOS SDK search path for frameworks: ask xcrun (via
  -- `macSdkPath`).
  let sdk ← macSdkPath
  return #[rl ++ "/lib/libraylib.a", "-F" ++ sdk ++ "/System/Library/Frameworks",
    "-L" ++ sdk ++ "/usr/lib",
    "-framework", "Cocoa", "-framework", "IOKit",
    "-framework", "OpenGL", "-framework", "CoreVideo", "-framework", "QuartzCore",
    "-framework", "IOSurface",
    "-framework", "CoreGraphics", "-framework", "CoreText", "-framework", "CoreServices",
    "-framework", "Foundation",
    "-framework", "AppKit", "-framework", "UniformTypeIdentifiers", "-framework", "WebKit",
    "-lobjc", "-Wl,-e,_ideil_gui_entry",
    -- The GUI is the bundle's executable, and Lean's linker otherwise stamps minos 99.0, which
    -- LaunchServices refuses (-10825). 26.0 is what Homebrew's static libraylib.a is built for
    -- (the toolchain's libuv.a: 15.0); also LSMinimumSystemVersion in mac/Info.plist.
    "-mmacosx-version-min=26.0"]

/-- The macOS GUI, the test build (`IDEiL.app`'s executable in `bundle-app.sh --flavour test`):
the test hooks honoured, the C test objects linked. Not a default target: it needs raylib and
macOS. -/
lean_exe «ideil-gui» where
  root := `IdeilGui.Main
  supportInterpreter := true
  -- the same options as the `IdeilGui` library, which also builds this root module (its globs):
  -- Lake keys a module's build on the options of the target that asked for it, so differing
  -- options would make each target rebuild the module the other left behind
  leanOptions := #[⟨`linter.missingDocs, true⟩]
  -- At most 32 entries (see `ideil_gui_extra_a`); the order is the link order.
  moreLinkObjs := #[ideil_gui_o, ideil_gui_main_o, ideil_gui_input_o, ideil_gui_font_o,
    ideil_gui_win_o, ideil_gui_keys_o, ideil_gui_glyphs_o, ideil_gui_menu_o,
    ideil_gui_mbtn_o,
    ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_gui_image_o, ideil_gui_open_o,
    ideil_gui_webview_o, ideil_gui_webview2_o, ideil_gui_webview3_o,
    ideil_gui_webfind_o,
    ideil_gui_webeval_o,
    ideil_gui_webview4_o,
    ideil_gui_ui_o, ideil_gui_px_o, ideil_gui_icons_o,
    ideil_gui_tiles_o,
    ideil_gui_scale_o,
    ideil_gui_shape_o, ideil_gui_uitext_o, ideil_gui_monotext_o, ideil_gui_ct_o,
    ideil_gui_titlebar_o,
    ideil_gui_extra_a, ideil_gui_hooks_a]
  moreLinkArgs := run_io guiLinkArgs

-- TR9 begin
/-- The macOS GUI, the product (`IDEiL.app`'s executable in `bundle-app.sh`): no test hooks, and
`c/ideil_gui_nohooks.c` in place of the C test objects. -/
lean_exe «ideil-gui-product» where
  root := `IdeilGui.ProductMain
  supportInterpreter := true
  leanOptions := #[⟨`linter.missingDocs, true⟩]
  -- `ideil-gui`'s objects, with `ideil_gui_nohooks_o` for `ideil_gui_hooks_a`
  moreLinkObjs := #[ideil_gui_o, ideil_gui_main_o, ideil_gui_input_o, ideil_gui_font_o,
    ideil_gui_win_o, ideil_gui_keys_o, ideil_gui_glyphs_o, ideil_gui_menu_o,
    ideil_gui_mbtn_o,
    ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_gui_image_o, ideil_gui_open_o,
    ideil_gui_webview_o, ideil_gui_webview2_o, ideil_gui_webview3_o,
    ideil_gui_webfind_o,
    ideil_gui_webeval_o,
    ideil_gui_webview4_o,
    ideil_gui_ui_o, ideil_gui_px_o, ideil_gui_icons_o,
    ideil_gui_tiles_o,
    ideil_gui_scale_o,
    ideil_gui_shape_o, ideil_gui_uitext_o, ideil_gui_monotext_o, ideil_gui_ct_o,
    ideil_gui_titlebar_o,
    ideil_gui_extra_a, ideil_gui_nohooks_o]
  moreLinkArgs := run_io guiLinkArgs
-- TR9 end

/-- The GUI's renderer, key map, loop and features over the stub backend (no raylib). -/
lean_exe «ideil-gui-test» where
  root := `LeanTests.Gui

/-- The feature registry dump (commands, menu entries, key bindings, config keys) that
`scripts/feature-coverage.sh` checks `docs/FEATURES.md` against. Not a default target. -/
lean_exe «ideil-features» where
  root := `LeanTests.FeatureDump

/-- The docstring coverage check (`docs/STYLE.md` "Docstrings"): every public declaration without
a docstring, per module, read from the built environment. Not a default target. -/
lean_exe «ideil-doc-check» where
  root := `LeanTests.DocCheck
  supportInterpreter := true

/-- The reach gate (`LeanTests/Reach.lean`): which declarations of the built environment can reach
a process start, a code load, an elaboration, a file open or a folder listing, held against its
lists, and the symbols the C objects import. Not a default target. -/
lean_exe «ideil-reach» where
  root := `LeanTests.Reach
  supportInterpreter := true

/-! ## Build-time art

IDEiL's pictures are Lean values drawn by PILean when the app is built
(`docs/decisions/R8-X8-art.md`): `ideil-art` writes the macOS iconset, the disk-image background
and the comparison sheets on request (`scripts/bundle-app.sh`, `scripts/dmg-build.sh`), and the two
targets below draw what a build from source shows into `.lake/build/art/`. -/

/-- The drawing of IDEiL's pictures (`IdeilArt/`): a build tool over PILean, never linked into the
app. -/
lean_lib IdeilArt where
  globs := #[.submodules `IdeilArt]
  leanOptions := #[⟨`linter.missingDocs, true⟩]

/-- Draws IDEiL's pictures (`ideil-art --help`). -/
lean_exe «ideil-art» where
  root := `IdeilArt.Main
  leanOptions := #[⟨`linter.missingDocs, true⟩]

/-- `.lake/build/art/<file>`, drawn by `ideil-art <cmd> <path>` and drawn again when the program
changes. -/
def artFile (pkg : Package) (file cmd : String) : FetchM (Job System.FilePath) := do
  let some exe := pkg.findLeanExe? `«ideil-art» | error "no `ideil-art` executable"
  let bin ← exe.exe.fetch
  let out := pkg.buildDir / "art" / file
  buildFileAfterDep out bin fun bin => do
    IO.FS.createDirAll (pkg.buildDir / "art")
    proc { cmd := bin.toString, args := #[cmd, out.toString] }

/-- The Welcome page's mark (`.lake/build/art/logo.png`, `IdeilGui.Raylib.logoPath`), also the
manual's logo. -/
@[default_target]
target «ideil-art-logo» pkg : System.FilePath := artFile pkg "logo.png" "logo"

/-- The drawn file icons (`.lake/build/art/file-icons.bin`, `IdeilGui.FileIconStore`). -/
@[default_target]
target «ideil-art-icons» pkg : System.FilePath := artFile pkg "file-icons.bin" "icons"

/-! ## Test modules

`LeanTests` has no root module: the library below only makes Lake find and build the test modules
that the test executables import, so a new test module needs no entry in this file. -/

/-- Every module under `LeanTests/`: the test support, the fuzz targets and the test modules the
test executables import. Not a default target. -/
lean_lib LeanTests where
  roots := #[]
  globs := #[.submodules `LeanTests]
