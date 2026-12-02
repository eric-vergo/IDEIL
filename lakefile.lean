/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# The IDEiL build

The Lake build of IDEiL: the Lean libraries, the C and Objective-C objects under `c/`, the
executables, and the test libraries. `lake build` builds the default targets: the `Ideil` library,
the terminal editor `ideil` and the engine `ideil-engine`. Each other target is built by name, for
example `lake build ideil-gui ideil-test ideil-gui-test`.

## Targets

* `Ideil` (library): the editor, the runtime layer, the kernel and engine, projects. Its C shims
  (`c/ideil_term.c`, `c/ideil_pty.c`, `c/ideil_net.c`, `c/ideil_sys.c`, `c/ideil_signal.c`,
  `c/ideil_errlog.c`, `c/ideil_flush.c`, `c/ideil_rmtree.c`) make the static library `libideil_c`.
  Lake links it into each executable of the package.
* `ideil`: the terminal editor and command line (`Main.lean`), the test build.
* `ideil-engine`: the elaboration engine. The editor also starts it as a supervised worker
  (`--serve`).
* `IdeilGui` (library) and `ideil-gui`: the macOS GUI shell, the test build. The library is Lean
  only, and builds on all platforms. The executable links the C and Objective-C objects of the GUI,
  raylib and the Cocoa frameworks, and is not a default target.
* `ideil-product`, `ideil-gui-product`: the same two programs as the product, which
  `scripts/bundle-app.sh` includes. They obey none of the test hooks (`Ideil.Rt.TestHooks`). The
  GUI links none of the C test objects (`ideil_gui_hooks_a`), but links `c/ideil_gui_nohooks.c`.
* `ideil-test`, `ideil-gui-test`, `ideil-engine-test`, `ideil-kernel-test`, `ideil-rt-test`,
  `ideil-interp-test`: the test executables (`ideil-gui-test` runs the GUI over the stub backend,
  with no raylib). `ideil-features` and `ideil-doc-check` are report tools that the QA scripts run.
* `LeanTests`: a library that only exists so that Lake builds the test modules that the test
  executables import (each module under `LeanTests/`).

## C and Objective-C objects

Each object is one row of a `c_objects` table. `| <target> "<file>"` compiles `c/<file>` to
`<buildDir>/c/<file stem>.o` through `cObj`, with the system C compiler (`cc`). The `leanc` of the
toolchain has no libc headers on Linux. The flags are `-O2 -fPIC -Werror` first (a warning fails
the build), then the flags of the group of the table from the `CFlags` namespace.
`scripts/purity-check.sh` checks that each row goes through `cObj`. A new C file is one row in the
table of its flag group. For the GUI, it is also one entry in the `moreLinkObjs` of `ideil-gui`, or
in the archive `ideil_gui_extra_a`. Each C file stays under 100 lines (`docs/PURITY.md`).

Lake tracks a source file, but not the headers that it includes, so `cObj` adds them itself.
`localHeaders` follows the `#include "…"` lines of the source and of its headers. The hashes of the
contents of those headers join the trace of the object. An edit of `c/ideil_gui.h` rebuilds exactly
the objects that include it. A touch of a file without a change rebuilds nothing.

## Two builds of one tree

The executables that the suites run (`ideil`, `ideil-gui`) are the **test build**. Their roots
(`Main.lean`, `IdeilGui/Main.lean`) install the test hooks before anything else
(`Ideil.Rt.TestBuild`). `ideil-gui` links the C test objects (`ideil_gui_hooks_a`: injected input,
background and watched instances, the page queries of scripts).

The **product** (`ideil-product`, `ideil-gui-product`) has roots that run the same entry points
without them (`ProductMain.lean`, `IdeilGui/ProductMain.lean`). It links `c/ideil_gui_nohooks.c`
instead of the test objects. Both share each other module and object, so the second build costs
two links. `scripts/product-check.sh static` checks a product binary for the names of the hooks
and the symbols of the test objects. See `docs/design/product-build.md`.

## The GUI link

`ideil-gui` starts at a C trampoline instead of the `main` of Lean (`-e _ideil_gui_entry`). Cocoa
must have the main thread of the process, and the runtime of Lean runs the Lean `main` on a
different thread. raylib is linked statically, together with the GLFW that it bundles. This is
because the key and mouse hooks call the public API of GLFW, which the dynamic library of Homebrew
does not export. The macOS SDK comes from `macSdkPath`.

## References

* `docs/PURITY.md`: each C and Objective-C file and the function that each one exports.
* `docs/design/frame-pacing.md`: the main-thread trampoline.
* `docs/design/mac-bundle.md`: the SDK choice in `macSdkPath`.
-/

open Lake DSL

/-- `-ffile-prefix-map=<toolchain>=/lean` for the C that Lean generates, as `prefixMap` is for the
shims. The folder is the toolchain folder of the Lake that runs (`IO.appPath` is
`<toolchain>/bin/lake`). Thus a path that the compiler records under it never names the account
of the builder (SECURITY S-13). It is given as `weakLeancArgs`, outside the trace. The objects of
now carry no such path, so the flag changes no byte, and must not force a new compile of each
object. -/
def leancPrefixMap : IO (Array String) := do
  let tc := ((← IO.appPath).parent.bind (·.parent)).getD "."
  return #[s!"-ffile-prefix-map={tc}=/lean"]

package ideil where
  -- Every implicit argument is declared: an unknown identifier in a signature is an error, not a
  -- new variable.
  leanOptions := #[⟨`autoImplicit, false⟩]
  weakLeancArgs := run_io leancPrefixMap

/-- LeAnTeX, the TeX math renderer in pure Lean (its parser, layout and display list). The math
preview lays formulas out with it. It is a git dependency, set to one revision of its repository.
Lake clones it into `.lake/packages/leantex` one time, and after that it builds with no network. -/
require leantex from git "https://github.com/eric-vergo/LeAnTeX.git" @ "7af03d4b823b284c2cbb115bc57452b8f3ef139f"

/-- PILean, the image library in pure Lean (the role of Pillow). `ideil-art` draws the pictures of
IDEiL with it at build time: the app icon, the Welcome mark, the disk-image background and the file
icons. No IDEiL executable links it. It is a git dependency, set to one revision of its repository.
Lake clones it into `.lake/packages/pilean` one time, and after that it builds with no network. -/
require pilean from git "https://github.com/eric-vergo/PILean.git" @ "bfdf2147beb43873fb5e458cb93686e3435e1af0"

/-! ## C and Objective-C objects -/

/-- The raylib installation the GUI compiles and links against: `$RAYLIB_PREFIX`, else Homebrew's
`/opt/homebrew/opt/raylib`. -/
def raylibPrefix : IO String := do
  if let some p ← IO.getEnv "RAYLIB_PREFIX" then return p
  return "/opt/homebrew/opt/raylib"

/-- The raylib that the GUI is built with, set to one version. It is the version that
`include/raylib.h` defines as `RAYLIB_VERSION`. It also has the sha256 of each file of the prefix
that the GUI compiles or links against. This prefix is the Homebrew bottle of raylib 6.2 for macOS
26 on arm64. A different raylib fails the GUI build (`raylibCheck`). A move to a different raylib is
a change of these lines. `scripts/build-manifest.py inputs` records the same values in the
`BUILD-INPUTS.json` of the bundle. -/
def raylibPin : String × Array (String × String) :=
  ("6.2", #[
    ("lib/libraylib.a", "e76a28f34f2da001e10edee380506237dd879ee47d673887ff580b8c449330f3"),
    ("include/raylib.h", "7cb38915fa10786af6284abb68d56f1508bf3da2e74d93b9874950981c1fbab9"),
    ("include/raymath.h", "553b0709a3256c33fe3508035b8e9dac77546bea6a2afdca1ec3dc0fd68f4a79"),
    ("include/rcamera.h", "d5b02c7d2a523f88c7f4248047be5292a085c9e47a71b460c43575e218f96293"),
    ("include/rlgl.h", "424d6d7ac018d94cc137b2b489b004aa6ac20045955ebef1c9d2ccfd3ee9bc8e")])

/-- Fails unless the raylib at `pfx` is the one set in `raylibPin`. It checks the version, then the
sha256 of each file (one `shasum` run). The first line of the error names each difference (what was
found, what the pin expects). The lines after it name the place of the pin. They also give the exact
step that moves the pin to the raylib found, after a review of that raylib. -/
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

/-- `none` when the raylib prefix that a build runs with (`now`, read when it runs) is the one that
the configuration of Lake holds (`configured`). Else the result is the refusal: the two prefixes
and the reset. Without this check, a build after a change of `RAYLIB_PREFIX` checked the headers of
one raylib and linked a different one. -/
def raylibPrefixDrift (now configured : String) : Option String :=
  if now == configured then none else
    some <| s!"raylib: RAYLIB_PREFIX names {now}, but Lake's configuration was elaborated with " ++
      s!"{configured}, and the GUI's link arguments still name that raylib (Lake keeps its " ++
      s!"configuration). Run `lake build -R` (with RAYLIB_PREFIX as wanted) to elaborate it again."

/-- Fails with `raylibPrefixDrift`'s refusal unless raylib prefix `now` is the configured one. -/
def raylibPrefixCheck (now : String) : IO Unit := do
  if let some m := raylibPrefixDrift now configuredRaylibPrefix then throw <| IO.userError m

/-- The headers that `file` includes with `#include "…"`, transitively. Each name is resolved as the
compiler does for quotes: against the directory of the file that includes it, then against that
of `file`. Names found in neither (system headers) are skipped. Lake does not track headers
itself, so `cObj` adds the hashes of these to the trace of the object. -/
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

/-- `-ffile-prefix-map=<toolchain>=/lean`. The folder of the toolchain (under the home of the
builder, for example `~/.elan/toolchains/…`) is spelled `/lean` in what the compiler records of a
path. An example is the `__FILE__` of an assertion in `lean/lean.h`. Thus no object names the
account of the builder. -/
def prefixMap : FetchM String := return s!"-ffile-prefix-map={← getLeanSysroot}=/lean"

/-- `c/<src>` compiled to `<buildDir>/c/<src stem>.o` with `-O2 -fPIC -Werror`, `prefixMap` and then
`flags`. It is rebuilt when the contents of `src`, or of a local header that it includes, change. -/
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
`.m` files. `buildO` puts the flags after the input file, where clang ignores `-x`, and the `.m`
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
/-- Objective-C with ARC, with deprecation warnings off. The menu bar, the open panel and the
start-up call `activateIgnoringOtherApps:`, which the SDK marks `API_TO_BE_DEPRECATED`. That does
not warn with the SDK 27 command line tools (the web-view files make the same call under
`objcLean`). The flag stops the deprecation of a later SDK from a failure of the `-Werror` build of
these files. -/
def objcDepr : FetchM (Array String) := return (← objc) ++ #["-Wno-deprecated-declarations"]
/-- Objective-C with ARC and Lean's headers, deprecation warnings off. -/
def objcDeprLean : FetchM (Array String) := return (← objcDepr) ++ (← leanInc)
/-- `objcDepr` and the elan directory name of the toolchain IDEiL is built with
(`IDEIL_TOOLCHAIN_DIR`, e.g. `leanprover--lean4---v4.36.0`): the app's start-up puts that
toolchain on `PATH` and starts no program in the opened document's folder. -/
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
  -- the stderr log files of the GUI and of the terminal UI (the per-user temporary folder)
  | ideil_errlog_o "ideil_errlog.c"
  -- a file's data, or a folder's entries, flushed to the disk itself (the recovery copies)
  | ideil_flush_o "ideil_flush.c"
  -- rm -r relative to open folder descriptors (`Ideil.Rt.IO.removeAll`)
  | ideil_rmtree_o "ideil_rmtree.c"
  -- the calls of a checked save: exclusive create, swap, in place (`Ideil.Rt.IO.writeChecked`)
  | ideil_save_o "ideil_save.c"
  -- a process's resident memory and CPU time, read in this process (`Ideil.Rt.Proc.sample`)
  | ideil_procinfo_o "ideil_procinfo.c"

c_objects leanDepr
  | ideil_sys_o "ideil_sys.c"  -- POSIX file, process and clock wrappers (`Ideil.Rt.IO`)
  -- posix_spawnp with the child's class and crash ports (`Ideil.Rt.IO.spawnUngated`)
  | ideil_spawn_o "ideil_spawn.c"

-- the threads' scheduling classes and the worker's park signals (`Ideil.Rt.Qos`)
c_objects leanInc
  | ideil_qos_o "ideil_qos.c"

-- the shared-runtime worker's check: a file's sha256, the image holding the Lean runtime
c_objects leanInc
  | ideil_rtcheck_o "ideil_rtcheck.c"
  -- the engine library's exported entry (`libideil_engine.dylib` only)
  | ideil_engine_entry_o "ideil_engine_entry.c"
  -- the shared-runtime worker's launcher (`ideil-engine-rt`, no Lean in it)
  | ideil_engine_rt_o "ideil_engine_rt.c"

/-- The C shims of the runtime layer as one static library. Lake links an `extern_lib` into each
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
  let o13 ← ideil_save_o.fetch
  buildStaticLib (pkg.staticLibDir / name)
    #[o, o2, o3, o4, o5, o6, o7, o8, o9, o10, o11, o12, o13]

/-! ## Lean libraries and executables -/

/-- The manifest of the generator as a build input. `Ideil/Project/Scaffold.lean` embeds its text
(`include_str`), which Lake does not see as a dependency of the module. The `Ideil` library
`needs` it. Thus its content hash is part of the trace of each module, and a change of a pin
rebuilds the library (`tests/build/manifest_dep.sh` checks that). -/
input_file generatorManifest where
  path := "generator" / "lake-manifest.json"
  text := true

@[default_target]
lean_lib Ideil where
  roots := #[`Ideil]
  needs := #[generatorManifest]
  -- every public declaration documented (`linter.missingDocs` has `ideil-doc-check`'s exemptions)
  leanOptions := #[⟨`linter.missingDocs, true⟩]

/-- The terminal editor, the test build: the test hooks are honoured (`Ideil.Rt.TestBuild`). -/
@[default_target]
lean_exe ideil where
  root := `Main
  supportInterpreter := true

/-- The terminal editor, the product (`scripts/bundle-app.sh` includes it as `ideil`), with no test
hooks. -/
lean_exe «ideil-product» where
  root := `ProductMain
  supportInterpreter := true

/-- The module of the engine program (`EngineMain.lean`: `engineMain` and its commands). The two
roots of the program import it: `EngineProductMain.lean` and `EngineTestMain.lean`. -/
lean_lib EngineMain where
  roots := #[`EngineMain]

/-- The elaboration engine. It is also the supervised worker (`--serve`) that the CLI and the editor
start. -/
@[default_target]
lean_exe «ideil-engine» where
  root := `EngineProductMain
  supportInterpreter := true

/-- The engine program with the test hooks installed (`EngineTestMain.lean`). The suites run it when
the engine itself must obey a hook. Examples are a fault of a worker and the memory of a worker read
from a file. It is never bundled, and is not a default target. -/
lean_exe «ideil-engine-hooks» where
  root := `EngineTestMain
  supportInterpreter := true

/-- The link arguments of the engine library, after those of Lake for a library against the shared
runtime. That runtime finds each Lean symbol at load time. They have these parts:

* the runtime libraries of the toolchain by name. Thus the library binds to them, and through
  them to the copies that the launcher loaded, by their install names (`@rpath/…`). It fails at
  load when one does not have a symbol.
* its own install name;
* dead code stripped. -/
def sharedRuntimeLinkArgs : Array String :=
  #["-lleanshared", "-lleanshared_1", "-lleanshared_2", "-lInit_shared", "-lLake_shared",
    "-Wl,-install_name,@rpath/libideil_engine.dylib", "-Wl,-dead_strip"]

/-- The engine library. It has the objects of `ideil-engine` (the same modules and extern libraries)
and `c/ideil_engine_entry.c`. It is linked against the shared runtime of the Lean toolchain
(`libleanshared.dylib` and its companions, `libInit_shared.dylib`, `libLake_shared.dylib`), as Lake
links a plugin. It does not carry the runtime as `ideil-engine` does. Its install name is
`@rpath/libideil_engine.dylib`, and it has no rpath, so no path of the builder is in it. Only
`ideil-engine-rt` loads it, and that program loads those libraries first. -/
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

/-- The launcher of the shared-runtime worker (`c/ideil_engine_rt.c`). It is a plain C program,
linked against the libraries of the system only. It loads the runtime libraries of the toolchain,
and then `libideil_engine.dylib`, by the absolute paths that its supervisor gives. -/
@[default_target]
target «ideil-engine-rt» pkg : System.FilePath := do
  let o ← ideil_engine_rt_o.fetch
  let file := pkg.binDir / "ideil-engine-rt"
  buildFileAfterDep file o fun o =>
    compileExe file #[o.toString, "-mmacosx-version-min=26.0"] "cc"

/-- The unit tests of the pure editor, UI, terminal and project modules. -/
lean_exe «ideil-test» where
  root := `LeanTests.Unit

/-- The tests of the engine. Among them are the embedded-engine helpers that use `Lean.*`
(`classify`, `declsOfStx`, `tagOf`), and the engine client. -/
lean_exe «ideil-engine-test» where
  root := `LeanTests.Engine
  supportInterpreter := true

/-- The rule of the re-check (`Ideil.Kernel.Verify.judge`), and con-leche on hand-built
declarations. See `tests/kernel/run.sh`. -/
lean_exe «ideil-kernel-test» where
  root := `LeanTests.Kernel
  supportInterpreter := true

/-- `Ideil.Rt.IO` checks. -/
lean_exe «ideil-rt-test» where
  root := `LeanTests.Rt

/-- Random inputs for the parsers and pure helpers, with oracles, shrinking and stored regression
cases (`LeanTests/Fuzz/`). This is the `fuzz` stage of `scripts/qa.sh`. -/
lean_exe «ideil-fuzz» where
  root := `LeanTests.FuzzMain

/-- The Lean IR interpreter, tested differentially against `Environment.evalConst`. -/
lean_exe «ideil-interp-test» where
  root := `LeanTests.Interp
  supportInterpreter := true

/-! ## The GUI

The `Screen` cells and pixel chrome of the editor, drawn through a backend interface. `IdeilGui` is
Lean only. It and the stub-backend test `ideil-gui-test` build on all platforms. `ideil-gui` links
raylib and the Cocoa frameworks, and is not a default target. The C files are wrapped in
`#ifdef __APPLE__`, so their objects are empty on other platforms. -/
lean_lib IdeilGui where
  roots := #[`IdeilGui]
  globs := #[.andSubmodules `IdeilGui]
  leanOptions := #[⟨`linter.missingDocs, true⟩]

-- The GUI's C objects with raylib's headers.
c_objects leanRaylib
  -- the window on raylib and GLFW: its opening, the keys' drain, the event poll, the refresh rate
  | ideil_gui_o "ideil_gui.c"
  | ideil_gui_input_o "ideil_gui_input.c"  -- mouse, clipboard, window title on raylib
  -- the frame on either window: the cell canvas, the composition, the DPI scale, the unload
  | ideil_gui_frame_o "ideil_gui_frame.c"
  -- the mouse words both input paths pack (GLFW's hooks and the native view's queue)
  | ideil_gui_words_o "ideil_gui_words.c"
  -- cell size, grid size, canvas PNG; owns the globals declared in `c/ideil_gui.h`
  | ideil_gui_win_o "ideil_gui_win.c"
  -- GLFW char / key hooks: every typed character, F12 kept from raylib's screenshot key
  | ideil_gui_keys_o "ideil_gui_keys.c"
  -- GLFW mouse button / scroll hooks: every edge in order, the wheel summed per frame
  | ideil_gui_mbtn_o "ideil_gui_mbtn.c"
  | ideil_gui_image_o "ideil_gui_image.c"  -- image tabs: texture cache and replay
  -- keyed in-memory bitmaps, filled by the math renderer
  | ideil_gui_imgmem_o "ideil_gui_imgmem.c"
  -- the pixel chrome: the UI text's measurements, the Codicons
  | ideil_gui_ui_o "ideil_gui_ui.c"
  -- the frame's primitives (lowered by Lean) replayed into the frame
  | ideil_gui_pxplay_o "ideil_gui_pxplay.c"
  | ideil_gui_icons_o "ideil_gui_icons.c"
  -- a test hook: `IDEIL_GUI_SCALE=2`, a 2x offscreen frame on a 1x display
  | ideil_gui_scale_o "ideil_gui_scale.c"
  -- the canvas's cell runs, queued for the main thread
  | ideil_gui_runq_o "ideil_gui_runq.c"
  -- UI text from CoreText glyphs (the atlas in C, the raster in `c/ideil_gui_ct.m`)
  | ideil_gui_uitext_o "ideil_gui_uitext.c"
  -- the editor's cell glyphs from the same CoreText atlas, the editor font's em and design numbers
  | ideil_gui_monotext_o "ideil_gui_monotext.c"
  -- the frame's end (raylib's EndDrawing in its steps) and the frame trace's timestamps
  | ideil_gui_trace_o "ideil_gui_trace.c"
  -- the web tabs' event queue (a page's own navigations take at most 48 of its 64 places)
  | ideil_gui_webq_o "ideil_gui_webq.c"
  -- a test hook: wheel lines of `IDEIL_GUI_INJECT` through the window's scroll input
  | ideil_gui_wheelinj_o "ideil_gui_wheelinj.c"
  -- the frame's pace at the display's refresh rate
  | ideil_gui_pace_o "ideil_gui_pace.c"
  -- the system's light or dark appearance, for a theme that follows it (read only)
  | ideil_gui_appear_o "ideil_gui_appear.c"
  -- the pointer now and the window's frame changes, through GLFW (both raylib builds)
  | ideil_gui_pointer_o "ideil_gui_pointer.c"
  -- a test hook: whether a step script drives the run (the test build only)
  | ideil_gui_testhooks_o "ideil_gui_testhooks.c"
  -- the product's inert stand-ins for the test objects of `ideil_gui_hooks_a`
  | ideil_gui_nohooks_o "ideil_gui_nohooks.c"

-- The drawing interface `c/ideil_r.h` over raylib and rlgl: the only objects that draw.
c_objects raylib
  -- the frame, the targets, quads, rectangles, lines, the clip stack
  | ideil_r_raylib_o "ideil_r_raylib.c"
  -- textures, targets, readbacks, and the images in memory
  | ideil_r_raylib_tex_o "ideil_r_raylib_tex.c"
  -- anti-aliased rounded boxes (a shader), and the batch
  | ideil_r_raylib_sdf_o "ideil_r_raylib_sdf.c"
  -- the window's framebuffer read back into an IOSurface (the live layer)
  | ideil_r_raylib_surf_o "ideil_r_raylib_surf.c"
  -- the PNG files (shots, page snapshots over them) and the images' pixels freed: both backends
  | ideil_r_raylib_png_o "ideil_r_raylib_png.c"

/-- The drawing backend in one static archive, linked into both GUI builds: `c/ideil_r.h` over
raylib and rlgl. Every other C and Objective-C file of the GUI draws through that header only (the
reach gate's `drawSymbols`), so this archive is what a second backend replaces. -/
target ideil_r_raylib_a pkg : System.FilePath := do
  let os := #[← ideil_r_raylib_o.fetch, ← ideil_r_raylib_tex_o.fetch,
    ← ideil_r_raylib_sdf_o.fetch, ← ideil_r_raylib_surf_o.fetch, ← ideil_r_raylib_png_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_r_raylib.a") os

-- The drawing interface `c/ideil_r.h` over Metal (`docs/design/native-view.md`, "The Metal
-- backend"):
-- the calls recorded as vertices and passes in C, encoded into one command buffer at each flush.
c_objects leanInc
  -- the clip stack, the passes, the frame's vertex array
  | ideil_r_metal_rec_o "ideil_r_metal_rec.c"
  -- the primitives as vertices: the raylib backend's quads, lines and rounded boxes
  | ideil_r_metal_prim_o "ideil_r_metal_prim.c"
  -- the shaders' source, compiled when the backend starts (no Metal compiler at build time)
  | ideil_r_metal_msl_o "ideil_r_metal_msl.c"

c_objects objcLean
  -- the device, the layer, the window's size, frame and present
  | ideil_r_metal_o "ideil_r_metal.m"
  -- the pipelines, the samplers, the flush
  | ideil_r_metal_enc_o "ideil_r_metal_enc.m"
  -- the readbacks of a target, of the window, into an IOSurface
  | ideil_r_metal_read_o "ideil_r_metal_read.m"
  -- textures, targets, mipmaps, the image decoder (ImageIO)
  | ideil_r_metal_tex_o "ideil_r_metal_tex.m"

/-- The Metal backend in one static archive, linked into `ideil-gui-metal`: `c/ideil_r.h` over
Metal, with the raylib backend's PNG files (`c/ideil_r_raylib_png.c`, raylib's image functions on
the CPU), so a shot is the same file whichever backend draws. -/
target ideil_r_metal_a pkg : System.FilePath := do
  let os := #[← ideil_r_metal_rec_o.fetch, ← ideil_r_metal_prim_o.fetch,
    ← ideil_r_metal_msl_o.fetch,
    ← ideil_r_metal_o.fetch, ← ideil_r_metal_enc_o.fetch, ← ideil_r_metal_read_o.fetch,
    ← ideil_r_metal_tex_o.fetch, ← ideil_r_raylib_png_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_r_metal.a") os

-- The process entry and the main-thread job queue (Cocoa needs the main thread, and Lean's runtime
-- runs the Lean `main` on another one), and the stderr log of a Finder launch.
c_objects raylib
  | ideil_gui_main_o "ideil_gui_main.c"

/-- The raylib pin, checked alone (`lake build raylib_pin`), as the objects of the GUI check it. It
checks the raylib that `RAYLIB_PREFIX` names when it runs. Then it checks that this is the one that
the configuration of Lake holds (`raylibPrefixDrift`). `tests/build/provenance.sh` checks both on
the installed raylib and on fake prefixes. -/
target raylib_pin : Unit := do
  let pfx ← raylibPrefix
  raylibCheck pfx
  raylibPrefixCheck pfx
  return Job.nil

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

/-- Twelve objects of the GUI in one static archive, linked into every GUI build. They are these:

* the in-memory masks of the paths of the formulas;
* the web navigation delegate, and the event queue of the web tabs;
* the live resize, and the cell run queue;
* the end of the frame with the frame trace, and the pace of the frame;
* the appearance of the system, and the replay of the frame's primitives;
* the frame on either window, and the mouse words of either input path.

`moreLinkObjs` takes a `#[…]` literal of targets, which stops elaboration after 32 entries. The
literals of the executables hold 32, so more objects go in here. -/
target ideil_gui_extra_a pkg : System.FilePath := do
  let os := #[← ideil_gui_imgmem_o.fetch, ← ideil_gui_webview5_o.fetch,
    ← ideil_gui_live_o.fetch, ← ideil_gui_livelayer_o.fetch, ← ideil_gui_runq_o.fetch,
    ← ideil_gui_trace_o.fetch,
    ← ideil_gui_webq_o.fetch, ← ideil_gui_pace_o.fetch,
    ← ideil_gui_appear_o.fetch, ← ideil_gui_pxplay_o.fetch, ← ideil_gui_frame_o.fetch,
    ← ideil_gui_words_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_gui_extra.a") os

/-- The C test objects of the GUI, linked into the test build `ideil-gui` only (the product links
`c/ideil_gui_nohooks.c` instead). They have these parts:

* in-process input (`tap` lines, `blur`, the resize hooks, the wheel lines of
  `IDEIL_GUI_INJECT`);
* the background and watched instances (`IDEIL_GUI_BACKGROUND`);
* the page queries of the scripted GUI, and if a step script runs. -/
target ideil_gui_hooks_a pkg : System.FilePath := do
  let os := #[← ideil_gui_inject_o.fetch, ← ideil_gui_inject2_o.fetch,
    ← ideil_gui_inject3_o.fetch, ← ideil_gui_wheelinj_o.fetch, ← ideil_gui_bg_o.fetch,
    ← ideil_gui_watch_o.fetch, ← ideil_gui_webtest_o.fetch, ← ideil_gui_testhooks_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_gui_hooks.a") os

/-- The macOS SDK that the GUI links against. It is `xcrun --show-sdk-path`, which obeys `SDKROOT`.
The exception is when the TAPI stubs of that SDK name a target that the bundled `ld64.lld` of Lean
4.36 rejects. This is `arm64e.x1-macos` from Command Line Tools 27 ("could not load TAPI file ...
unknown target"). Then it is the newest sibling `MacOSX*.sdk` whose stubs it can read. CLT 27 keeps
the 26.5 SDK installed next to 27.0. See `docs/design/mac-bundle.md`. -/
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

/-- The link arguments of both GUI builds. `-e` starts at the trampoline in `c/ideil_gui_main.c`,
which keeps the main thread for Cocoa. raylib is linked statically (`libraylib.a`, with the GLFW
that it bundles). Thus `c/ideil_gui_keys.c` can call the public API of GLFW, which the dylib of
Homebrew does not export. -/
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

/-- The macOS GUI, the test build (the executable of `IDEiL.app` in `bundle-app.sh --flavour test`).
It obeys the test hooks, and links the C test objects. It is not a default target, because it
must have raylib and macOS. -/
lean_exe «ideil-gui» where
  root := `IdeilGui.Main
  supportInterpreter := true
  -- the same options as the `IdeilGui` library, which also builds this root module (its globs):
  -- Lake keys a module's build on the options of the target that asked for it, so differing
  -- options would make each target rebuild the module the other left behind
  leanOptions := #[⟨`linter.missingDocs, true⟩]
  -- At most 32 entries (see `ideil_gui_extra_a`); the order is the link order.
  moreLinkObjs := #[ideil_gui_o, ideil_gui_main_o, ideil_gui_input_o,
    ideil_gui_win_o, ideil_gui_keys_o, ideil_gui_menu_o,
    ideil_gui_mbtn_o, ideil_gui_pointer_o,
    ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_gui_image_o, ideil_gui_open_o,
    ideil_gui_webview_o, ideil_gui_webview2_o, ideil_gui_webview3_o,
    ideil_gui_webfind_o,
    ideil_gui_webeval_o,
    ideil_gui_webview4_o,
    ideil_gui_ui_o, ideil_gui_icons_o,
    ideil_gui_scale_o,
    ideil_gui_uitext_o, ideil_gui_monotext_o, ideil_gui_ct_o,
    ideil_gui_titlebar_o,
    ideil_gui_extra_a, ideil_gui_hooks_a, ideil_r_raylib_a]
  moreLinkArgs := run_io guiLinkArgs

/-- The macOS GUI, the product (the executable of `IDEiL.app` in `bundle-app.sh`). It has no test
hooks, and has `c/ideil_gui_nohooks.c` instead of the C test objects. -/
lean_exe «ideil-gui-product» where
  root := `IdeilGui.ProductMain
  supportInterpreter := true
  leanOptions := #[⟨`linter.missingDocs, true⟩]
  -- `ideil-gui`'s objects, with `ideil_gui_nohooks_o` for `ideil_gui_hooks_a`
  moreLinkObjs := #[ideil_gui_o, ideil_gui_main_o, ideil_gui_input_o,
    ideil_gui_win_o, ideil_gui_keys_o, ideil_gui_menu_o,
    ideil_gui_mbtn_o, ideil_gui_pointer_o,
    ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_gui_image_o, ideil_gui_open_o,
    ideil_gui_webview_o, ideil_gui_webview2_o, ideil_gui_webview3_o,
    ideil_gui_webfind_o,
    ideil_gui_webeval_o,
    ideil_gui_webview4_o,
    ideil_gui_ui_o, ideil_gui_icons_o,
    ideil_gui_scale_o,
    ideil_gui_uitext_o, ideil_gui_monotext_o, ideil_gui_ct_o,
    ideil_gui_titlebar_o,
    ideil_gui_extra_a, ideil_gui_nohooks_o, ideil_r_raylib_a]
  moreLinkArgs := run_io guiLinkArgs

/-- The GUI's renderer, key map, loop and features over the stub backend (no raylib). -/
lean_exe «ideil-gui-test» where
  root := `LeanTests.Gui

-- The native view: AppKit's window, view and input in place of GLFW's (`IdeilGui.NativeView`,
-- `docs/design/native-view.md`). `ideil-native-test` and `ideil-gui-metal` link these objects.
c_objects leanInc
  -- the view's events packed into the key and mouse words, with their arrival stamps
  | ideil_native_queue_o "ideil_native_queue.c"
  -- the test program's stand-ins for the GUI's drawing parts, and raylib's decoder to compare
  | ideil_native_alone_o "ideil_native_alone.c"

c_objects objcLean
  | ideil_native_window_o "ideil_native_window.m"  -- the window, its delegate, the event poll
  | ideil_native_view_o "ideil_native_view.m"  -- the view: its layer, size, mouse and wheel
  | ideil_native_keys_o "ideil_native_keys.m"  -- keys and committed text (NSTextInputClient)
  | ideil_native_lean_o "ideil_native_lean.m"  -- the calls from Lean
  | ideil_native_image_o "ideil_native_image.m"  -- images decoded by ImageIO
  -- a test hook: real NSEvents posted to the native window
  | ideil_native_inject_o "ideil_native_inject.m"
  -- the GUI's window, keys, poll and close on the native view (`ideil-gui-metal`)
  | ideil_gui_nwin_o "ideil_gui_nwin.m"
  -- the GUI's mouse, clipboard, pointer shape and wheel injection on the native view
  | ideil_gui_ninput_o "ideil_gui_ninput.m"

/-- The native view's window, view, keys, queue and image decoder in one static archive, linked
into `ideil-gui-metal`. -/
target ideil_native_a pkg : System.FilePath := do
  let os := #[← ideil_native_queue_o.fetch, ← ideil_native_window_o.fetch,
    ← ideil_native_view_o.fetch, ← ideil_native_keys_o.fetch, ← ideil_native_image_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_native.a") os

/-- The link arguments of `ideil-native-test`: the GUI's (raylib for its decoder only), ImageIO,
and Carbon (the keyboard layout's name). -/
def nativeLinkArgs : IO (Array String) :=
  return (← guiLinkArgs) ++ #["-framework", "ImageIO", "-framework", "Carbon"]

/-- The native view driven through AppKit: a hidden window, real posted events, the packed words
checked against the key map of Lean; ImageIO's decoder checked against raylib's. It links the GUI's
main-thread loop (`c/ideil_gui_main.c`) and idle wait, and none of its drawing. It is not a default
target, because it must have macOS. -/
lean_exe «ideil-native-test» where
  root := `LeanTests.NativeView
  moreLinkObjs := #[ideil_gui_main_o, ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_native_queue_o, ideil_native_window_o, ideil_native_view_o, ideil_native_keys_o,
    ideil_native_lean_o, ideil_native_image_o, ideil_native_inject_o, ideil_native_alone_o,
    ideil_gui_words_o, ideil_gui_bg_o, ideil_gui_watch_o, ideil_r_raylib_a]
  moreLinkArgs := run_io nativeLinkArgs

/-- The link arguments of `ideil-gui-metal`: the GUI's (raylib for its PNG files only), Metal,
ImageIO and Carbon. -/
def metalLinkArgs : IO (Array String) :=
  return (← nativeLinkArgs) ++ #["-framework", "Metal"]

/-- The macOS GUI on the native view and Metal, the test build (`IdeilGui/MetalMain.lean`): the
Lean code and the test hooks of `ideil-gui`, and the window, input and drawing of
`c/ideil_gui_nwin.m`, `c/ideil_gui_ninput.m`, the native view (`ideil_native_a`) and the Metal
backend (`ideil_r_metal_a`) in place of raylib's and GLFW's. The suites run it with
`IDEIL_GUI_EXE=metal`. It is not a default target, because it must have macOS. -/
lean_exe «ideil-gui-metal» where
  root := `IdeilGui.MetalMain
  supportInterpreter := true
  leanOptions := #[⟨`linter.missingDocs, true⟩]
  moreLinkObjs := #[ideil_gui_main_o, ideil_gui_nwin_o, ideil_gui_ninput_o,
    ideil_gui_win_o, ideil_gui_menu_o,
    ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_gui_image_o, ideil_gui_open_o,
    ideil_gui_webview_o, ideil_gui_webview2_o, ideil_gui_webview3_o,
    ideil_gui_webfind_o,
    ideil_gui_webeval_o,
    ideil_gui_webview4_o,
    ideil_gui_ui_o, ideil_gui_icons_o,
    ideil_gui_scale_o,
    ideil_gui_uitext_o, ideil_gui_monotext_o, ideil_gui_ct_o,
    ideil_gui_titlebar_o,
    ideil_gui_extra_a, ideil_gui_hooks_a, ideil_native_a, ideil_r_metal_a]
  moreLinkArgs := run_io metalLinkArgs

/-- The feature registry dump (commands, menu entries, key bindings, config keys) that
`scripts/feature-coverage.sh` checks `docs/FEATURES.md` against. Not a default target. -/
lean_exe «ideil-features» where
  root := `LeanTests.FeatureDump

/-- The docstring coverage check (`docs/STYLE.md` "Docstrings"): every public declaration without
a docstring, per module, read from the built environment. Not a default target. -/
lean_exe «ideil-doc-check» where
  root := `LeanTests.DocCheck
  supportInterpreter := true

/-- The reach gate (`LeanTests/Reach.lean`). It finds which declarations of the built environment
can get to a process start or a code load. It also finds those that can get to an elaboration, a
file open or a folder listing. It holds them against its lists, and also checks the symbols that the
C objects import. It is not a default target. -/
lean_exe «ideil-reach» where
  root := `LeanTests.Reach
  supportInterpreter := true

/-! ## Build-time art

The pictures of IDEiL are Lean values that PILean draws when the app is built
(`docs/design/images-and-figures.md`). `ideil-art` writes the macOS iconset, the disk-image
background and the comparison sheets on request (`scripts/bundle-app.sh`, `scripts/dmg-build.sh`).
The two targets below draw what a build from source shows into `.lake/build/art/`. -/

/-- The drawing of the pictures of IDEiL (`IdeilArt/`): a build tool over PILean, never linked into
the app. -/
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

`LeanTests` has no root module. The library below only makes Lake find and build the test modules
that the test executables import. Thus a new test module does not have an entry in this file. -/

/-- Every module under `LeanTests/`: the test support, the fuzz targets and the test modules the
test executables import. Not a default target. -/
lean_lib LeanTests where
  roots := #[]
  globs := #[.submodules `LeanTests]
