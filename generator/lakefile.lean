/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# Build of the blueprint site generator

The Lake package that builds the generator of blueprint sites that IDEiL ships in the app
(`docs/decisions/WP7-BP4c-bundled-generator.md`): verso-blueprint's `vbp`, from the project's fork
at the revisions `lake-manifest.json` pins (the verso and subverso forks too, which replace the
upstream revisions verso-blueprint's own manifest names). Nothing in IDEiL imports it, so IDEiL's
own build gains no dependency on Verso. `scripts/generator-build.sh` fills `.lake/packages` from
checkouts already on the machine (no network) and builds it; `scripts/bundle-app.sh` copies the
result into the bundle.

## Targets

* `vbp` (verso-blueprint's executable, statically linked): built for the size comparison and as
  the generator of a development tree; not shipped.
* `ideil-vbp-lib` (the default target): the objects of `vbp` (the same modules and extern
  libraries) and `c/ideil_engine_entry.c`, linked against the Lean toolchain's shared runtime as
  `libideil_engine.dylib` is (`lakefile.lean` of IDEiL, `ideil-engine-lib`), with the install name
  `@rpath/libideil_vbp.dylib` and no rpath. IDEiL runs it through its shared-runtime launcher
  `ideil-engine-rt`, which loads the checked runtime libraries first and calls the library's
  exported `main` (`ideil_engine_main`).
-/

open Lake DSL

package «ideil-generator»

require subverso from git "https://github.com/eric-vergo/subverso" @ "release/verso-v4.35.0"
require verso from git "https://github.com/eric-vergo/verso" @ "sbs"
require VersoBlueprint from git "https://github.com/eric-vergo/verso-blueprint.git" @ "v4.35.0"

/-- The library's exported entry: IDEiL's `c/ideil_engine_entry.c`, which exports the hidden
`main` that Lean compiles for an executable's root, compiled as IDEiL compiles its C objects
(`-Werror`; `-ffile-prefix-map=<toolchain>=/lean`, so the toolchain's folder under the builder's
home is not recorded in the object). -/
target ideil_vbp_entry_o pkg : System.FilePath := do
  let src ← inputTextFile (pkg.dir / ".." / "c" / "ideil_engine_entry.c")
  let inc ← getLeanIncludeDir
  buildO (pkg.buildDir / "c" / "ideil_vbp_entry.o") src #[]
    #["-O2", "-fPIC", "-Werror", s!"-ffile-prefix-map={← getLeanSysroot}=/lean", "-I", inc.toString,
      "-mmacosx-version-min=26.0"] "cc"

/-- MD4Lean's C wrapper (`wrapper/wrapper.c`, which includes `lean.h`) compiled again with the
same flags as MD4Lean's own build plus `-ffile-prefix-map` for the toolchain and for MD4Lean's
folder: MD4Lean's object records the paths of `lean.h` and of `wrapper.c` under the builder's
home (assertions' file names), which no
shipped binary may hold (`scripts/build-manifest.py paths`). The library links this object in its
place; MD4Lean's sources are not changed. -/
target md4lean_wrapper_o pkg : System.FilePath := do
  let some md := (← getWorkspace).findPackageByName? `MD4Lean | error "no MD4Lean package"
  let src ← inputTextFile (md.dir / "wrapper" / "wrapper.c")
  let inc ← getLeanIncludeDir
  buildO (pkg.buildDir / "c" / "md4lean_wrapper.o") src #[]
    #["-I", inc.toString, "-I", (md.dir / "md4c").toString, "-fPIC",
      s!"-ffile-prefix-map={← getLeanSysroot}=/lean", s!"-ffile-prefix-map={md.dir}=MD4Lean"] "cc"

/-- The link arguments after Lake's own for a library against the shared runtime: the toolchain's
runtime libraries by name (bound by their `@rpath/…` install names to the copies the launcher
loaded), the library's own install name, dead code stripped. -/
def sharedRuntimeLinkArgs : Array String :=
  #["-lleanshared", "-lleanshared_1", "-lleanshared_2", "-lInit_shared", "-lLake_shared",
    "-Wl,-install_name,@rpath/libideil_vbp.dylib", "-Wl,-dead_strip"]

/-- The generator as a library on the toolchain's shared runtime (see the module docstring). -/
@[default_target]
target «ideil-vbp-lib» pkg : System.FilePath := do
  let some exe := (← getWorkspace).findLeanExe? `vbp | error "no `vbp` executable (VersoBlueprint)"
  let info ← exe.root.linkInfoExport.fetch
  let entry ← ideil_vbp_entry_o.fetch
  let wrapper ← md4lean_wrapper_o.fetch
  let file := pkg.sharedLibDir / nameToSharedLib "ideil_vbp"
  info.bindM (sync := true) fun info => entry.bindM (sync := true) fun e => wrapper.mapM fun w => do
    addPureTrace sharedRuntimeLinkArgs "sharedRuntimeLinkArgs"
    addPureTrace info.args "linkArgs"
    let objs := info.objs.map fun o =>
      if o.fileName == some "wrapper.o" && o.parent.bind (·.fileName) == some "wrapper" then w
      else o
    let lib ← buildLeanSharedLibSync "ideil_vbp" file (objs.push e) info.libs
      (info.args ++ sharedRuntimeLinkArgs)
    return lib.path
