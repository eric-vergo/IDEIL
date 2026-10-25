# Phase 0 finding: checker pipeline shape

Measured on the 4.35.0 toolchain in the Linux container (4 cores):

| Export | Declarations | Size | con-leche --verified --jobs=2 |
|---|---|---|---|
| `leanexport Ok` (whole closure incl. Init) | 57,921 | 345 MB | 52 s |
| `leanexport Ok -- t double` (file's constants + their closure) | 26 | 40 KB | 0.02 s (export itself 1.8 s) |

Decision: the on-save verified re-check (WP-07) exports only the current file's new constants (names after `--`), never the whole closure. con-leche fills in the missing prelude basis itself.

Exit codes observed: 0 accept; 2 "decline" for `sorryAx` use ("not implemented yet: use of the sorryAx axiom in value of bad"). The badge maps 0 to verified, 1 to rejected, 2 to declined (with the reason), 3 to error, timeout to timeout.

`leanchecker --from-export FILE` accepts the same stream (official C++ kernel) and is the fallback label when con-leche is unavailable.

The bundled `lean4lean` binary fails with "incompatible header" on the toolchain's own `.olean` files, so the in-process lean4lean route builds the `Lean4Lean` library from `vendor/lean4lean` with `lean-toolchain` bumped to v4.35.0 and `batteries` to `v4.35.0-rc4`.
