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
* `TestSupport`, `GuiFeatures` and the `test_libs` table: libraries that only exist so that Lake
  builds the test modules the test executables import.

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
preview lays formulas out with it. A git dependency at a pinned revision of its private repository;
Lake clones it into `.lake/packages/leantex` once, and builds with no network after that. -/
require leantex from git "https://github.com/eric-vergo/LeAnTeX.git" @ "856cb93ba6c5efd3fd9364a6655930da643631fe"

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
  -- FX-TR2b end

c_objects leanDepr
  | ideil_sys_o "ideil_sys.c"  -- POSIX file, process and clock wrappers (`Ideil.Rt.IO`)
  -- FE7 begin
  -- posix_spawnp with the child's class and crash ports (`Ideil.Rt.IO.spawn`)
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
  buildStaticLib (pkg.staticLibDir / name) #[o, o2, o3, o4, o5, o6, o7, o8, o9, o10, o11]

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

/-- The elaboration engine; also the supervised worker (`--serve`) that the CLI and the editor
start. -/
@[default_target]
lean_exe «ideil-engine» where
  root := `EngineMain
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
    ← ideil_gui_live_o.fetch, ← ideil_gui_runq_o.fetch, ← ideil_gui_trace_o.fetch,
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

/-! ## Test libraries

`LeanTests` has no library of its own: each module `ideil-gui-test` imports belongs to one of the
libraries below, which makes Lake build it for the test. -/

/-- The shared test support (`LeanTests/Support/*.lean`: checks, events, mouse, the GUI fixture,
temp dirs). -/
lean_lib TestSupport where
  roots := #[`LeanTests.Support]
  globs := #[.andSubmodules `LeanTests.Support]

/-- The GUI layer's feature checks and several modules of fix checks. -/
lean_lib GuiFeatures where
  roots := #[`LeanTests.GuiFeatures, `LeanTests.FAFixes, `LeanTests.U3Menus, `LeanTests.F1Fixes,
    `LeanTests.U9Bounds, `LeanTests.F2Fixes, `LeanTests.F3Fixes, `LeanTests.F4Fixes,
    `LeanTests.F5Fixes, `LeanTests.FVFixes, `LeanTests.P1PickMouse, `LeanTests.W1Welcome]

/-- One row of a `test_libs` table: the library's name and its root modules under `LeanTests`. -/
syntax testLibRow := "| " ident ident+

open Lean in
/-- `test_libs` and rows `| <Lib> <Module>…`: one `lean_lib <Lib>` per row with
`roots := #[`LeanTests.<Module>, …]`. -/
macro "test_libs " rows:testLibRow* : command => do
  let cmds ← rows.mapM fun
    | `(testLibRow| | $lib:ident $mods:ident*) => do
      let roots : Array Term := mods.map fun m => quote (`LeanTests ++ m.getId)
      -- the field name without macro scopes (a hygienic `roots` is an unknown field)
      `(lean_lib $lib:ident where
          $(mkIdent `roots):ident := #[$roots,*])
    | _ => Macro.throwUnsupported
  return ⟨mkNullNode cmds⟩

-- TR10 begin
/-- The fuzz harness and targets, built for `ideil-fuzz`. -/
lean_lib FuzzTests where
  roots := #[`LeanTests.FuzzMain]
  globs := #[.submodules `LeanTests.Fuzz]

-- TR10 end
-- The test modules that `ideil-gui-test` runs, one library per row; a library's name only has to
-- be unique.
test_libs
  | C1Tests C1Lang
  | C2Tests C2Markdown
  | C3Tests C3Image
  | C4Tests C4Split
  | W2Tests W2Session
  | W3Tests W3Mru
  | W5Tests W5ThemeMouse
  | B1Tests B1Blueprint
  | B3Tests B3Web
  | B4Tests B4Docs
  | B5Tests B5Sorries
  | B6Tests B6Scratch
  | M1Tests M1Dialogs
  | M2Tests M2Mouse
  | M3Tests M3Menus
  | F1R4Tests F1Round4
  | F2R4Tests F2Round4
  | F3R4Tests F3Round4
  | FR4Tests FRound4
  | FVR4Tests FVRound4
  | V1Tests V1Pixel
  | V2Tests V2Theme
  | V3Tests V3Chrome
  | V4Tests V4Polish
  | V5Tests V5Polish
  | V6Tests V6Pages
  | V7Tests V7Polish
  | B7Tests B7Ready
  | B8Tests B8Web
  | B9Tests B9Fresh
  | F12Tests F12Round5
  | F3R5Tests F3Round5
  | O1Tests O1Outline  -- the outline view
  | T1Tests T1Coverage  -- checks filling the gaps in the feature coverage
  | T1bTests T1bHarness  -- the scripted-GUI assertion harness
  | R6A1bTests R6A1bLogo
  | R6A3Tests R6A3Regex R6A3Find
  | R6A4Tests R6A4Resize
  | R6D1Tests R6D1Help  -- keyed site servers, the Help menu
  | R6D4Tests R6D4Source  -- links into IDEiL's own source, the build identity
  | R6F1Tests R6F1Fixes
  | R6F5Tests R6F5Fixes  -- the third QA pass's findings
  | R6F2Tests R6F2Keys R6F2Web R6F2Misc  -- the macOS app's keys, the web tab's links, small fixes
  | R6F6Tests R6F6Home R6F6Fixes  -- one settings directory; the second QA pass's fixes
  | R6RTests R6RFixes  -- the final regression's fixes
  | R6F7Tests R6F7Resize  -- window resizing: the title row's drag area, in-place cell writes
  | R6M1Tests R6M1Math  -- inline math preview model
  | R6M2Tests R6M2Math  -- rendered math in the editor and the Markdown preview
  | R6S5Tests R6S5Resident  -- resident blueprint build
  | R6B2Tests R6B2Helpers  -- the shared production helpers
  | R6B3Tests R6B3Client  -- the engine client (run by `ideil-engine-test`)
  | R6B5aTests R6B5aHit  -- the hit path and the frame over a matrix of states
  | R6B5bTests R6B5bVM  -- the find bar's and the key reference's view models
  -- TR1 begin
  | ServeHardeningTests ServeHardening  -- who may read through the site server
  -- TR1 end
  -- TR2 begin
  | RepoHardeningTests RepoHardening  -- what an opened folder's own files may not make IDEiL do
  -- TR2 end
  -- TR3 begin
  | WebGateTests WebGate  -- what a web page may make IDEiL do; the toolbar's location
  -- TR3 end
  -- TR4 begin
  | LocalHardeningTests LocalHardening  -- a child's long line, an LSP header, controls, recovery
  -- TR4 end
  -- TR15 begin
  | HotExitTests HotExit  -- durable recovery copies, the restore at start, quit without a prompt
  -- TR15 end
  -- TR6 begin
  | WorkspaceTrustTests WorkspaceTrust  -- what an opened folder may make IDEiL run
  -- TR6 end
  -- TR7 begin
  | TrustPromptTests TrustPrompt  -- the trust prompt and the restricted-mode banner
  -- TR7 end
  -- TR14 begin
  | InvisibleCharsTests InvisibleChars  -- bidirectional and invisible characters, the Problems row
  -- TR14 end
  -- TR9 begin
  | ProductBuildTests ProductBuild  -- the product honours no test hook; the test build does
  -- TR9 end
  | FrameTraceTests FrameTrace  -- the frame trace's lines
  -- FE4 begin
  | ResizeScrollTests ResizeScroll  -- the editor's scroll kept on a resize
  -- FE4 end
  -- FE5 begin
  | WheelTests Wheel  -- one size-aware wheel path for every surface
  -- FE5 end
  -- LB1 begin
  | BooksTests Books  -- Open in Scratchpad from a bundled book's code block
  -- LB1 end
  -- FE8 begin
  | SplitViewTests SplitView  -- VS Code's split-view layout and its properties
  -- FE8 end
  -- FE9 begin
  | PointLayoutTests PointLayout  -- the GUI's point-first layout: resizes, sashes, derived cells
  -- FE9 end
  -- FE11 begin
  | SubPointTests SubPoint  -- the sub-point chrome ops and `ChromeOp.translate`
  -- FE11 end
  -- FE9b begin
  | PxEmbedTests PxEmbed  -- composed frames embedded in the composed frame
  -- FE9b end
  -- FE12 begin
  | PixelScrollTests PixelScroll  -- pixel scrolling in the editor
  -- FE12 end
  -- FE13 begin
  | PaneScrollTests PaneScroll  -- pixel scrolling in the panes, the lists and the other tab kinds
  -- FE13 end
  -- FE17 begin
  | SmoothScrollTests SmoothScroll  -- the smooth-scrolling setting and its eases
  -- FE17 end
  -- FE18 begin
  | OutlineHelpScratchTests OutlineHelpScratch  -- the outline, key reference, scratchpad by points
  -- FE18 end
  -- FE10 begin
  | CellLayoutTests CellLayout  -- the terminal's layout on the split views, in cells
  | SessionPointsTests SessionPoints  -- sessions in points: the old form, the split's ratio
  -- FE10 end
  -- FE15 begin
  | SearchScaleTests SearchScale  -- search box and pickers at scale
  -- FE15 end
  -- FE2 begin
  | ParityHarnessTests ParityHarness  -- the parity runner's script step and probe
  -- FE2 end
  -- FE6 begin
  | FramePaceTests FramePace  -- the frame loop's pace decision and its event poll
  -- FE6 end
  -- FE7 begin
  | SpawnClassTests SpawnClass  -- the classes of builds, workers and threads (`ideil-engine-test`)
  -- FE7 end
  -- EN8 begin
  | FindReferencesTests FindReferences  -- references wait for the checked file; other modules
  -- EN8 end
  -- TX9 begin
  | AttrMathTests AttrMath  -- comments inside attributes: colour and the math preview
  -- TX9 end
  -- TX4 begin
  | TexBackendTests TexBackend  -- the math preview drawn by LeAnTeX
  -- TX4 end
  -- TX6 begin
  | PaneMathTests PaneMath  -- formulas in hovers and the infoview, the panes' layout cache
  -- TX6 end
  -- FX-TX begin
  | MathEdgesTests MathEdges  -- the math preview at its edges (the TeX QA pass's findings)
  -- FX-TX end
  -- FX-TX2 begin
  | MathCostTests MathCost  -- what looking at a formula may cost
  -- FX-TX2 end
  -- FE14 begin
  | DocsButtonTests DocsButton  -- the activity bar's Documentation item
  -- FE14 end
  -- EN5b begin
  | LakeReuseTests LakeReuse LakeReuseProbe  -- the Lake lookup reused across a project's files
  -- EN5b end
  -- EN6 begin
  | DocumentPoolTests DocumentPool  -- a worker per open tab, kept until the tab closes
  -- EN6 end
  -- EN7 begin
  | LakeServerSetupTests LakeServerSetup  -- what Lake's file setup gives the engines
  -- EN9 begin
  | SharedRuntimeTests SharedRuntime  -- the shared-runtime worker (`ideil-engine-test`)
  -- EN9 end
  -- EN7 end
  -- EN2 begin
  | ExternalEngineTests ExternalEngine ExternalProbe  -- the LSP client: Beam, older toolchains
  -- EN2 end
  -- EN3 begin
  | ExternalNavTests ExternalNav  -- navigation over the LSP client: both routes, Beam's extras
  -- EN3 end
  -- EN4 begin
  | OtherToolchainsTests OtherToolchains  -- other toolchains: messages, elan's toolchain, hardening
  -- EN4 end
  -- BP3 begin
  | AutoBlueprintTests AutoBlueprint  -- the auto-blueprint extractor (`ideil-engine-test`)
  | AutoBlueprintUiTests AutoBlueprintUi  -- Blueprint: Extract from Code (`ideil-gui-test`)
  -- BP3 end
  -- BP4 begin
  | CodeSiteUiTests CodeSiteUi  -- the generated blueprint site (`ideil-gui-test`)
  -- BP4 end
  -- BP4c begin
  | SiteGeneratorTests SiteGenerator  -- the generator IDEiL runs, Graphviz (`ideil-gui-test`)
  -- BP4c end
  -- BP7 begin
  | NotBuiltImportsTests NotBuiltImports  -- the named "imports not built" warning (engine suite)
  | BlueprintFoldersTests BlueprintFolders  -- Verso and LaTeX blueprint folders (`ideil-gui-test`)
  -- BP7 end
  -- LB3 begin
  | LibraryTests Library  -- the Library: catalogue, page, Get / Update / Remove, trust on Get
  -- LB3 end
  -- LB2 begin
  | DocsBooksTests DocsBooks  -- the bundled books in Help: Documentation and the Library
  -- LB2 end
  -- PV4 begin
  | BuildVerifyTests BuildVerify  -- Help: Verify This Build: the command, the dialog, the check
  -- PV4 end
  -- FX5 begin
  | FX5LinksTests FX5Links  -- symbolic links in removal, the Trash fallback and the tree walks
  -- FX5 end
  -- FX8 begin
  | FX8Tests FX8  -- links in the workspace scan, shown names, delete dialogs
  -- FX8 end
  -- FX-TR2b begin
  | TreeWalksTests TreeWalks  -- one set of rules for every tree walk; the repository's .git
  | TrustRecordsTests TrustRecords  -- trust records as agreed, git's subject, the terminal title
  -- FX-TR2b end
  -- FX-ENa begin
  | ProjectToolchainTests ProjectToolchain  -- which program runs for a project; reads before trust
  -- FX-ENa end
  -- FX-ENb begin
  | WorkerStopTests WorkerStop  -- a worker the server reports stopped: probe, re-send, stop
  | ToolchainSourcesTests ToolchainSources  -- a toolchain's own sources ask no trust question
  -- FX-ENb end
  -- FX-TR2c begin
  | TrustFixesTests TrustFixes  -- the banner's colours, the close request, Stop Trusting, names
  -- FX-TR2c end
  -- FX-TR2a begin
  | UnsavedWorkTests UnsavedWork  -- unsaved work never lost without a word: quit, restore, delete
  -- FX-TR2a end
  -- FX14 begin
  | MessageCaretTests MessageCaret  -- the message and the caret drawn once
  | EngineStartMessagesTests EngineStartMessages  -- what an engine says while it starts
  | NoSettingsFolderTests NoSettingsFolder  -- a launch without a settings folder
  | LibraryPointerTests LibraryPointer  -- the pointer over the Library page
  | HeaderDiagsTests HeaderDiags  -- the header's diagnostics across edits (`ideil-engine-test`)
  | EmbeddedRefusalTests EmbeddedRefusal  -- the embedded engine and precompiled code
  -- FX14 end
  -- FX16b begin
  | VisibleDefectsTests VisibleDefects  -- small visible defects: presses, outlines, marks
  -- FX16b end
  -- TH1 begin
  | ThColorTests ThColor  -- the colour core: OKLab, gamut mapping, WCAG contrast, the solver
  -- TH1 end
  -- TH3 begin
  | ThRecipeTests ThRecipe  -- theme rules and recipes: derive, Fit, the #@ lines, the IDEiL presets
  -- TH3 end
  -- FX2 begin
  | LargeFileKeysTests LargeFileKeys  -- keystrokes in a very large file: the frame's phases
  -- FX2 end
  -- FX7 begin
  | FarJumpTests FarJump  -- far jumps in very large files: the frame, the catch-up, the outline
  -- FX7 end
  -- FX-FE2 begin
  | ViewConsistencyTests ViewConsistency  -- a changed view drawn in its normal form, presses on it
  -- FX-FE2 end
  -- FX-FE2b begin
  | ScrollbarPointsTests ScrollbarPoints  -- scroll bars by points; presses against what is drawn
  -- FX-FE2b end
  -- FX3 begin
  | GoalTimingTests GoalTiming  -- when the infoview asks for the goals after cursor moves
  -- FX3 end
  -- FX-FE1a begin
  | SpawnHygieneTests SpawnHygiene  -- what spawned children get; a failed spawn; builds' groups
  -- FX-FE1a end
  -- FX-FE1b begin
  | SmartCaseTests SmartCase  -- smart case and the capitals outside ASCII
  | SymbolTimingTests SymbolTiming  -- when Go to Symbol in Workspace asks and shows
  -- FX-FE1b end
  -- TH4 begin
  | ThFileTests ThFile  -- the recipe in theme.conf: reader, writer, hostile #@ lines
  -- TH4 end
  -- TH13 begin
  | ThScenesTests ThScenes  -- the theme designer's sample scenes
  -- TH13 end
  -- TH14 begin
  | ThProvTests ThProv  -- paint provenance: probes, decode, pairs, reach
  -- TH14 end
  -- FX4 begin
  | WebJumpTrustTests WebJumpTrust  -- jumps out of web tabs into files, trusted and restricted
  -- FX4 end
  -- TH5 begin
  | ThDesignerTests ThDesigner  -- the preview-first theme designer in cells
  -- TH5 end
  -- TH5b begin
  | ThRecipeJobsTests ThRecipeJobs  -- the designer's recipe: its job, the theme file, Fix
  -- TH5b end
  -- TH6 begin
  | ThPixelTests ThPixel  -- the theme designer's pixel chrome
  -- TH6 end
  -- TH7 begin
  | ThCheckTests ThCheck  -- the theme designer's Check page
  -- TH7 end
  -- TH15 begin
  | ThComposeTests ThCompose  -- the theme designer's preview composed into the window
  -- TH15 end
  -- TH9 begin
  | ThPairTests ThPair  -- the light and dark pair, the Pair view, following the macOS appearance
  -- TH9 end
  -- TH16 begin
  | ThTermColorsTests ThTermColors  -- the terminal's colours: query, parser, decoder, scoring
  -- TH16 end
  -- TH12 begin
  | ThDrawTests ThDraw  -- the slots the views started drawing: clicks, looks, contrast, groups
  -- TH12 end
  -- BP5 begin
  | CodeSiteStatementsTests CodeSiteStatements  -- generated sites' statements; page declarations
  -- BP5 end
  -- TH8 begin
  | ThImportTests ThImport  -- VS Code colour theme import and export
  -- TH8 end
  -- TH18 begin
  | ThBudgetTests ThBudget  -- the theme designer's budgets at 1440 x 900 and 2560 x 1440
  | ThHeaderTests ThHeader  -- the designer's header at every width, Filter, Contrast, exactness
  -- TH18 end
  -- FE16 begin
  | WorkspaceSymbolsTests WorkspaceSymbols WorkspaceSymbolsEngine  -- Go to Symbol in Workspace
  -- FE16 end
  -- FX-BP begin
  | ServePolicyTests ServePolicy  -- the content policy of every response of the site server
  -- FX-BP end
  -- FX13 begin
  | QuitFromDialogTests QuitFromDialog  -- the quit key while a dialog is open quits
  | GuiFlowHarnessTests GuiFlowHarness  -- the flows' harness: target offsets, quit with a dialog
  -- FX13 end
  -- FX-TR1 begin
  | WebLinkSourceTests WebLinkSource  -- where a web page comes from: its links, schemes, Scratchpad
  -- FX-TR1 end
  -- FX-SC begin
  | KeptEnginesTests KeptEngines  -- a kept tab: its text, its key, its kind, Stop Trusting
  | JsonNestingTests JsonNesting  -- IDEiL's nesting cap on the JSON it reads from a project
  -- FX-SC end
  -- FX-PV begin
  | FolderArgTests FolderArg  -- the folder argument as DIR/, DIR/., ./DIR: the same keys
  -- FX-PV end
  -- FX-THb begin
  | StringSequencesTests StringSequences  -- string control sequences in the input are never keys
  | SettingsFilesTests SettingsFiles  -- the settings folder's bounded reader and safe writer
  -- FX-THb end
  -- FX-FE2c begin
  | LargeFileChromeTests LargeFileChrome  -- keystrokes in a large file of declarations, chrome on
  | FindLargeTests FindLarge  -- the find bar in a very large file: batches, Replace All, edits
  | GoalsWhileCheckingTests GoalsWhileChecking GoalsSlowTail  -- goals while the file is checked
  -- FX-FE2c end
  | ThFixesTests ThFixes  -- the theme designer's fixes from its review and QA pass
  -- FX-BN begin
  | DialogLayoutTests DialogLayout  -- every pixel dialog's body wrapped whole, at both sizes
  -- FX-BN end
  -- FX-END begin
  | TestEntryPointsTests TestEntryPoints  -- every test module's run / timing is run by a gate
  -- FX-END end
  -- FX-FE1c begin
  | LongLineTests LongLine  -- very long lines: frames bounded by what is shown
  | JobStartTests JobStart  -- the frame that starts a background job does not do its work
  -- FX-FE1c end
  -- CL2 begin
  | EngineItemSwitchTests EngineItemSwitch  -- the engine item in the tick of a tab switch
  -- CL2 end
