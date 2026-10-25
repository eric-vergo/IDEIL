# WP-15: a generated Mathlib project instead of a cloned third-party repo

## Decision

`scripts/mathlib-check.sh` creates its own Lake project (default `/tmp/ideil-mathlib-check`):
a `lakefile.toml` that requires `mathlib` at tag `v4.35.0`, a `lean-toolchain` of
`leanprover/lean4:v4.35.0`, then `lake update` and `lake exe cache get`. It writes three check
files of its own (`Check/Basic.lean`, `Check/Heavy.lean`, `Check/Bad.lean`) and registers them as
`lean_lib Check` (`globs = ["Check.+"]`, in `defaultTargets`). `--reuse-preflight` runs the same
flow inside `/tmp/ideil-preflight-mathlib` (made by `scripts/preflight.sh`), only adding files.

PLAN.md "Verification" item 5 said "clones a Mathlib-dependent repo". We do not clone one.

## Why

- **Toolchain match.** IDEIL runs on Lean 4.35.0. Third-party Mathlib projects follow Mathlib
  `master` (now `v4.36.0-rc1`) or pin older tags; few pin exactly `v4.35.0`. A mismatched
  toolchain tests the foreign-toolchain path (WP-05: the external engine uses the project's
  `lean`; the embedded engine reports the mismatch), not the "file opens, goals render" path
  the acceptance asks for. Requiring the Mathlib tag `v4.35.0` ourselves makes the oleans
  from `cache get` loadable by both engines.
- **Known content.** The acceptance checks need a goal at a known position, a known build
  error for Ctrl-E, and a heavy import. With our own files the line/column numbers are fixed
  (the script rewrites the files every run), so the check is deterministic. In a third-party
  repo we would have to edit their files.
- **Same code path.** Lake workspace detection, `lake --no-build setup-file`, `lake build`
  streaming and error navigation do not care who wrote the lakefile. The dependency is the
  real Mathlib checkout with its real olean cache (about 7 GB, 2000+ modules).
- **No third-party trust or drift.** No arbitrary repository's lakefile (which is Lean code
  run by Lake) is executed, and the check does not break when that repository moves on.

## Preflight dir vs a fresh project

| | `/tmp/ideil-preflight-mathlib` (`--reuse-preflight`) | fresh `/tmp/ideil-mathlib-check` |
|---|---|---|
| created by | `scripts/preflight.sh` (one-time, then kept) | `mathlib-check.sh` on first run |
| package name / default targets | `preflightmathlib`, `["PreflightMathlib", "Check"]` (we append `"Check"`) | `ideilmathlibcheck`, `["Check"]` |
| extra lib | `PreflightMathlib` (one file importing `Mathlib.Logic.Function.Basic`) | none |
| setup cost | none (manifest and oleans exist) | `lake update` (git clone of mathlib and 8 deps) + `lake exe cache get` (download/unpack of the olean cache); timings in docs/qa/deps/FINDINGS.md |
| lakefile edits | append-only: `[[lean_lib]] Check` and `"Check"` in `defaultTargets`; nothing is removed | written whole |

Both projects resolve the same Mathlib commit (the `v4.35.0` tag), so the oleans and the
measured times inside IDEIL are the same once set up.

## Consequences

- The `PLAN.md` wording ("clones a Mathlib-dependent repo") is satisfied in spirit (a real
  Mathlib dependency cloned from GitHub, with the real olean cache; on this Mac `cache get`
  found all 9030 files in `~/.cache/mathlib`, so nothing was downloaded) but not literally.
- `lake build` from the IDE builds the whole `Check` lib, so it always exits 1 (Bad.lean is
  in it on purpose, for Ctrl-E). The Mathlib-only files still build: their replayed
  messages (`warning: Check/Basic.lean:10:0: declaration uses sorry`, the `#check` info)
  appear in the panel before the `Check.Bad` failure, and the header counts exactly 1 error.
