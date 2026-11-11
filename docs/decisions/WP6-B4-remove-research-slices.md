# WP6-B4: remove the research slices

Owner's decision (round 6, relayed by the overseer): "let's pull them and keep the repo focused on the
IDE". Done by package B4 (it owns `lakefile.lean` and `LeanTests/`), as its own commits on `wt-b4`.

**The last commit that contains everything removed here is `163c946`** (`git show 163c946:<path>`,
or `git checkout 163c946 -- IdeilNative IdeilSys …` to bring a slice back).

## What was removed

| What | Files (lines at `163c946`) |
|---|---|
| WP-12 native backend (`IdeilNative`: MIR, IR lowering, all-spill allocation, arm64 encoder, Mach-O writer) | `IdeilNative.lean` 5, `IdeilNative/{Arm64 259, Lower 288, MIR 87, MachO 110, Main 78, RegAlloc 40}.lean` |
| its test (the 20-function scalar corpus against Lean's C backend) | `native-test/{Corpus.lean 119, driver.c 98, run.sh 90, .gitignore 1}` |
| WP-10 runtime slice (`IdeilSys`: Lean allocator and rc deletion in the scalar subset) | `IdeilSys/{Alloc 150, Mem 45, Object 70, Rc 80}.lean`, `c/ideil_mem.h` 72, `c/ideil_rt_glue.c` 58 |
| its test and purity gate | `rt-test/{RtTest.lean 157, run.sh 70}`, `scripts/sys-purity.sh` 74 |
| WP-09 bignum (test-only: nothing in the product imported it) | `Ideil/Rt/Bignum.lean` 396 |

2,347 lines in 21 files. There was no `IdeilSys.lean` root file.

Lake targets removed: `lean_lib IdeilSys`, `lean_lib IdeilNative`, `lean_lib Corpus` (only
`native-test/` used it), `lean_exe rt-test`, `lean_exe ideil-native`. None was a default target and
none was linked into `ideil`, `ideil-gui` or `ideil-engine`; the executables' `.rsp` link files do not
name any of their objects.

Edited to match:

- `Ideil.lean`: the `import Ideil.Rt.Bignum` line; `Ideil/Rt/Interp/Value.lean`: a comment naming it.
- `LeanTests/Rt.lean` (`ideil-rt-test`): the `Ideil.Rt.Bignum` differential test against `Nat`
  (edge pairs + 10,000 random cases, 17 operations each: **178,995 checks**, the `rt bignum:` line)
  and its four timing lines are gone; the 18 `Ideil.Rt.IO` checks (`rt io: 18 passed`) stay as they
  were.
- `scripts/mac-smoke.sh`: the steps `native-test (arm64 Mach-O)` and `rt-test (Lean allocator)` and
  the Homebrew LLVM environment check (`llvm-mc`/`llvm-objdump` were the WP-12 oracles only);
  `scripts/preflight.sh`: the two LLVM warnings; `scripts/env.sh`: the LLVM `PATH` append.
- `scripts/docs-build.sh`: the manual's fingerprint no longer lists `IdeilNative/ IdeilSys/`.
- `manual/lakefile.lean`: `docs_stubs_o` no longer reads `c/ideil_mem.h` (the two globals it declared
  were for `IdeilSys`); `manual/Manual/Architecture.lean`: the layer list.
- `.gitattributes`: the `native-test/` and `rt-test/` Linguist rows.
- `docs/PURITY.md`: the "Step 3: IdeilSys" and "Step 4: IdeilNative" sections (ledger rows of
  `c/ideil_mem.h`, `c/ideil_rt_glue.c`, `native-test/driver.c`), replaced by a pointer here; the
  manual paragraph. `docs/PLAN-6.md`: the namespace list, the C2e/C2f rows and two greps.

## What was kept, and why

- `Ideil/Rt/IO`, `Pty`, `Net`: the product's runtime calls (files, processes, terminals, the site
  server). `ideil-rt-test` keeps testing `Ideil.Rt.IO`.
- `Ideil/Rt/Interp` and `ideil-interp-test`: the embedded engine's `#eval` runs through it
  (`Ideil/Engine/Embedded.lean`).
- `Ideil/Kernel` and `ideil-kernel-test`: the kernel/checker verification routes of the product.
- Historical documents (night logs and reports, old plans, status and decision files, the B1 review
  and its raw data) stay as written; `docs/HANDOFF.md`'s old work-package list (WP-09 to WP-12) is
  history and stays too, as do PLAN-6's measured line counts of 2026-11 (they describe that tree).
- The "replaceable by: step 3 syscall intrinsics" column of PURITY's C table names a direction, not
  the removed code; left as is.

## Test counts

Only `ideil-rt-test` loses checks (the 178,995 bignum checks above), and `mac-smoke` loses its two
slice steps. `ideil-test`, `ideil-gui-test`, `ideil-engine-test`, `ideil-kernel-test` and the pty
suite are unchanged by this removal.
