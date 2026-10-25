# WP-12: the x86_64 ELF twin is not built

**What.** The plan's WP-12 row asks for an x86_64 encoder (`IdeilNative/X64.lean`) and an ELF64
writer (`IdeilNative/Elf.lean`) next to the arm64/Mach-O path. This slice has neither. MIR is
target-independent (no arm64 registers, condition codes or addressing modes leak into it), so
an x86_64 back end would be a second `selectFn`/`encode`/`write` triple over the same `Fn`.

**Why.** On the Mac the arm64 Mach-O object is executable, so it is the primary target: it is
byte-checked against `llvm-mc` and its functions are run against Lean's C backend. That covers
both halves of the acceptance line ("matches the C backend", "bytes equal llvm-mc"). The ELF
twin existed in the plan only because the overnight machine was Linux x86_64, where Mach-O
could be checked but not run. `docs/HANDOFF.md` demotes it to nice to have. The 90-minute box
went to making the arm64 path airtight instead: a relocation and symbol-table oracle, a split
two-object link that exercises `ARM64_RELOC_BRANCH26`, and a mutation check of the driver.

**Next.** For x86_64: System V argument registers (`rdi rsi rdx rcx r8 r9`, so 6 register
arguments instead of 8), the same all-spill frame off `rbp`, `div` needing `rdx:rax`, variable
shifts needing `cl`, `R_X86_64_PLT32` for external calls, and `llvm-mc -triple x86_64-linux-gnu`
as the oracle. The oracle loop in `native-test/run.sh` (`oracle <name>`) takes another triple
as is.
