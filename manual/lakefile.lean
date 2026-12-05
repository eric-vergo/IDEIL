/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# Build of the manual

The Lake package that builds the manual (`docs/design/manual.md`): the `Manual`
library, the `ideil-manual` executable that renders it, the `ideil-book-links` executable the
books' build uses, and the link stubs for the C symbols that
only an executable of IDEiL links.
-/

open Lake DSL

package «ideil-manual» where
  leanOptions := #[⟨`autoImplicit, false⟩]

require subverso from git "https://github.com/eric-vergo/subverso" @ "release/verso-v4.36.0"
require verso from git "https://github.com/eric-vergo/verso" @ "release/v4.36.0"
require ideil from ".."
-- the theorems about IDEiL's code, for the chapter "Proved Properties" (built by the docs, never
-- by the app)
require «ideil-proofs» from "../proofs"
-- the figures: PILean's adapter for Verso's Manual genre (the directive `figure`, the figures
-- page, the generator wrapper), in the folder `verso/manual` of PILean at the revision the root
-- pins PILean at
require «pilean-verso-manual» from git "https://github.com/eric-vergo/PILean.git" @
  "bfdf2147beb43873fb5e458cb93686e3435e1af0" / "verso/manual"

lean_lib Manual where
  roots := #[`Manual]
  globs := #[.andSubmodules `Manual]

@[default_target]
lean_exe «ideil-manual» where
  root := `Main
  supportInterpreter := true

/-- `ideil-book-links <site>`: the "Open in Scratchpad" links after the Lean code blocks of a
built book (`scripts/books-build.sh`; `Ideil.Project.BookLinks`). Here because this package
already builds against IDEiL's library; not a default target. -/
lean_exe «ideil-book-links» where
  root := `BookLinks

/-- `ideil-figures-sheet OUT.png [light|dark]`: every figure of the manual drawn by PILean on one
contact sheet (`FiguresSheet`), for review; not a default target. -/
lean_exe «ideil-figures-sheet» where
  root := `FiguresSheet

/-- Link stubs for the C symbols that only an executable of IDEiL links (its `moreLinkObjs`), not
the libraries' `extern_lib`: the `@[extern]` functions of `IdeilGui.Native` and
`IdeilGui.CacheNative` (`ideil-gui`'s objects). The manual imports those modules only for their
docstrings and never calls them. Generated from the sources at build time (nothing to keep in sync
by hand); every function stub aborts. -/
target docs_stubs_o pkg : System.FilePath := do
  let dir := pkg.dir / ".." / "IdeilGui"
  let cFile := pkg.buildDir / "c" / "docs_stubs.c"
  let oFile := pkg.buildDir / "c" / "docs_stubs.o"
  let guiJob ← inputTextFile (dir / "Native.lean")
  let cachesJob ← inputTextFile (dir / "CacheNative.lean")
  let cJob ← (guiJob.zipWith (fun g c => (g, c)) cachesJob).mapM fun (g, c) => do
    let src := (← IO.FS.readFile g) ++ (← IO.FS.readFile c)
    let fns := ((src.splitOn "@[extern \"").drop 1).map fun s => (s.splitOn "\"").headD ""
    let body := fns.foldl (fun acc n => acc ++ s!"void {n}(void) \{ abort(); }\n") ""
    IO.FS.createDirAll (pkg.buildDir / "c")
    IO.FS.writeFile cFile ("#include <stdint.h>\n#include <stdlib.h>\n" ++ body)
    pure cFile
  buildO oFile cJob #[] #["-O0", "-Werror"] "cc"

extern_lib ideil_manual_stubs pkg := do
  let o ← docs_stubs_o.fetch
  buildStaticLib (pkg.staticLibDir / nameToStaticLib "ideil_manual_stubs") #[o]

/-- Link stubs for the `@[extern]` functions of `IdeilGui.NativeView`, the native view's calls,
which only `ideil-native-test` links. The manual imports the module only for its docstrings and
never calls them. Generated from the source at build time; every function stub aborts. -/
target docs_native_stubs_o pkg : System.FilePath := do
  let cFile := pkg.buildDir / "c" / "docs_native_stubs.c"
  let oFile := pkg.buildDir / "c" / "docs_native_stubs.o"
  let srcJob ← inputTextFile (pkg.dir / ".." / "IdeilGui" / "NativeView.lean")
  let cJob ← srcJob.mapM fun f => do
    let fns := (((← IO.FS.readFile f).splitOn "@[extern \"").drop 1).map fun s =>
      (s.splitOn "\"").headD ""
    let body := fns.foldl (fun acc n => acc ++ s!"void {n}(void) \{ abort(); }\n") ""
    IO.FS.createDirAll (pkg.buildDir / "c")
    IO.FS.writeFile cFile ("#include <stdlib.h>\n" ++ body)
    pure cFile
  buildO oFile cJob #[] #["-O0", "-Werror"] "cc"

extern_lib ideil_manual_native_stubs pkg := do
  let o ← docs_native_stubs_o.fetch
  buildStaticLib (pkg.staticLibDir / nameToStaticLib "ideil_manual_native_stubs") #[o]
