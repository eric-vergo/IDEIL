import Lake
open Lake DSL

package «ideil-manual» where
  leanOptions := #[⟨`autoImplicit, false⟩]

require subverso from git "https://github.com/eric-vergo/subverso" @ "sbs"
require verso from git "https://github.com/eric-vergo/verso" @ "sbs"
require ideil from ".."

lean_lib Manual where
  roots := #[`Manual]
  globs := #[.andSubmodules `Manual]

@[default_target]
lean_exe «ideil-manual» where
  root := `Main
  supportInterpreter := true

/-- Link stubs for the C symbols that only an executable of IDEiL links (its `moreLinkObjs`), not
the libraries' `extern_lib`: the `@[extern]` functions of `IdeilGui.Raylib` (`ideil-gui`'s objects)
and the globals `c/ideil_mem.h` declares for `IdeilSys` (`rt-test`'s). The manual imports those
modules only for their docstrings and never calls them. Generated from the sources at build time
(nothing to keep in sync by hand); every function stub aborts. See
`docs/decisions/WP6-D1-manual.md`. -/
target docs_stubs_o pkg : System.FilePath := do
  let gui := pkg.dir / ".." / "IdeilGui" / "Raylib.lean"
  let mem := pkg.dir / ".." / "c" / "ideil_mem.h"
  let cFile := pkg.buildDir / "c" / "docs_stubs.c"
  let oFile := pkg.buildDir / "c" / "docs_stubs.o"
  let guiJob ← inputTextFile gui
  let memJob ← inputTextFile mem
  let cJob ← (guiJob.zipWith (·, ·) memJob).mapM fun (g, m) => do
    let fns := (((← IO.FS.readFile g).splitOn "@[extern \"").drop 1).map fun s =>
      (s.splitOn "\"").headD ""
    let vars := ((← IO.FS.readFile m).splitOn "\n").filterMap fun l =>
      if l.startsWith "extern " && l.endsWith ";" then some ((l.drop 7).toString) else none
    let body := fns.foldl (fun acc n => acc ++ s!"void {n}(void) \{ abort(); }\n") ""
    let body := vars.foldl (fun acc v => acc ++ v ++ "\n") body
    IO.FS.createDirAll (pkg.buildDir / "c")
    IO.FS.writeFile cFile ("#include <stdint.h>\n#include <stdlib.h>\n" ++ body)
    pure cFile
  buildO oFile cJob #[] #["-O0", "-Werror"] "cc"

extern_lib ideil_manual_stubs pkg := do
  let o ← docs_stubs_o.fetch
  buildStaticLib (pkg.staticLibDir / nameToStaticLib "ideil_manual_stubs") #[o]
