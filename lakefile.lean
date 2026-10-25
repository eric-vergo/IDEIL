import Lake
open Lake DSL

package ideil where
  -- Lean-only IDE written in Lean. See docs/research for the layer map.
  leanOptions := #[⟨`autoImplicit, false⟩]

/-- Lean-written kernel (WP-07 kernel route). A path dependency on the clone that
`scripts/bootstrap.sh` makes and patches with `vendor/patches/lean4lean.patch`. -/
require lean4lean from "vendor/lean4lean"

/-- Small C shims. Each file stays under 100 lines; see docs/PURITY.md. -/
target ideil_term_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_term.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_term.c"
  -- The system C compiler: the bundled `leanc` has no libc headers on Linux.
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-I", (← getLeanIncludeDir).toString] "cc"

/-- POSIX file/process/clock wrappers under `Ideil.Rt.IO` (WP-09). -/
target ideil_sys_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_sys.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_sys.c"
  -- macOS 26 deprecates posix_spawn_file_actions_addchdir_np; it is the portable spelling
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Wno-deprecated-declarations", "-I",
    (← getLeanIncludeDir).toString] "cc"

extern_lib libideil_c pkg := do
  let name := nameToStaticLib "ideil_c"
  let o ← ideil_term_o.fetch
  let o2 ← ideil_sys_o.fetch
  buildStaticLib (pkg.staticLibDir / name) #[o, o2]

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
  root := `LeanTests.Unit

/-- lean4lean replay path on hand-built declarations (WP-07); see tests/kernel/run.sh. -/
lean_exe «ideil-kernel-test» where
  root := `LeanTests.Kernel
  supportInterpreter := true

/-- Differential test of `Ideil.Rt.Bignum` against `Nat`, plus `Ideil.Rt.IO` checks (WP-09). -/
lean_exe «ideil-rt-test» where
  root := `LeanTests.Rt

/-! WP-10 (Step 3 slice): the runtime allocator and refcount deletion in Lean's scalar subset.
Not a default target: `scripts/sys-purity.sh` and `rt-test/run.sh` build it explicitly.
`c/ideil_mem.h` is force-included so each `@[extern]` intrinsic binds to its `static inline`
definition. The C glue that maps `lean.h`/mimalloc symbol names onto these exports is linked
only by `rt-test/run.sh`, never into the IDE. -/
lean_lib IdeilSys where
  roots := #[`IdeilSys.Mem, `IdeilSys.Object, `IdeilSys.Alloc, `IdeilSys.Rc]
  moreLeancArgs := #["-include", (__dir__ / "c" / "ideil_mem.h").toString]

/-- WP-10 differential workload and allocator microbenchmark (stock runtime when built by Lake;
`rt-test/run.sh` relinks the same object statically with the IdeilSys allocator). -/
lean_exe «rt-test» where
  srcDir := "rt-test"
  root := `RtTest

/-! WP-12 (Step 4 native slice): scalar-only `Lean.IR` decls lowered to arm64 machine code and
written as a relocatable Mach-O object from Lean. Not default targets: `native-test/run.sh`
builds them explicitly. -/
lean_lib IdeilNative where
  roots := #[`IdeilNative]

/-- The 20-function scalar corpus; its C-backend objects are the oracle for `ideil-native`. -/
lean_lib Corpus where
  srcDir := "native-test"
  roots := #[`Corpus]

lean_exe «ideil-native» where
  root := `IdeilNative.Main

/-- Lean IR interpreter differential test against `Environment.evalConst` (WP-11). -/
lean_exe «ideil-interp-test» where
  root := `LeanTests.Interp
  supportInterpreter := true
