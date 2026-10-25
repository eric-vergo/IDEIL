import Lake
open Lake DSL

package ideil where
  -- Lean-only IDE written in Lean. See docs/research for the layer map.
  leanOptions := #[⟨`autoImplicit, false⟩]

/-- Small C shims. Each file stays under 100 lines; see docs/PURITY.md. -/
target ideil_term_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_term.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_term.c"
  -- The system C compiler: the bundled `leanc` has no libc headers on Linux.
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-I", (← getLeanIncludeDir).toString] "cc"

extern_lib libideil_c pkg := do
  let name := nameToStaticLib "ideil_c"
  let o ← ideil_term_o.fetch
  buildStaticLib (pkg.staticLibDir / name) #[o]

@[default_target]
lean_lib Ideil where
  roots := #[`Ideil]

@[default_target]
lean_exe ideil where
  root := `Main
  supportInterpreter := true

lean_exe «ideil-engine» where
  root := `EngineMain
  supportInterpreter := true

lean_exe «ideil-test» where
  root := `Tests.Unit
