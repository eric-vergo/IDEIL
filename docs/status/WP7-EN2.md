# WP7-EN2 status: one LSP client for lean-beam (4.36+) and plain `lean --server` (older toolchains)

Branch `wt-en2` in `../IDEIL-wt-en2`, from `aa5ddaaf` (main with EN6). Model: Opus.
Specification: the task brief (PLAN-7 EN2 block, EN1's contract `docs/decisions/WP7-EN1-lean-beam.md` §7,
the owner's decision 75: older toolchains get the LSP engine too).

## Plan

1. `Ideil/Engine/Client.lean`: QA10-TR10-01 (`readLspBody` returns `none` on a stream that ends inside a
   header line); a framed reader over `Rt.IO.Fd` (header lines capped); fuzz case renamed, `knownOpen` gone.
2. `Ideil/Engine/External.lean`: the shared LSP client for both routes: spawn through `Ideil.Rt.IO.spawn`
   with Lake's environment; `call` (a deadline on every request, LSP error codes, one retry on
   ContentModified, recovery by re-sending the document after a request times out); several open
   documents (a switch back to an open file elaborates nothing); `closeDoc`.
3. `Ideil/Engine/Beam.lean`: the route (toolchain version, plugin path, server arguments), Beam's
   structured goals (`$/lean/goalsPrev`).
4. `Ideil/Project/Engines.lean`: routing (4.35.0 own engines; 4.36+ with the plugin: Beam; any other
   installed toolchain: plain server; no `lean-toolchain`: IDEiL's own toolchain by full path).
5. Tests: unit (routing, version parse, frame reader, structured goals, trust), engine-suite lanes on
   `beam436`, `oldtc` (4.34.1) and one old toolchain (4.8.0 or 4.3.0): diagnostics, goals, restart after
   a kill, a hung request ending at its deadline and recovering; elab-parity on beam436.
6. The pool join (EN6): external projects as one member per project.
7. Docs: decision file, Engine chapter, FEATURES, BUGS, HARDENING; api coverage; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; main with EN6 fast-forwarded.
