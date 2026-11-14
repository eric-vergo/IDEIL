# WP7-FX-ENa status: fixes from the Engine review, first half

Branch `wt-fx-ena` in `../IDEIL-wt-fx-ena`, from `2afb5fbd`. Model: Opus. Preconditions EN4, EN9,
FX-TR2c: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-review/RV-EN-result.json`, `RV-EN-A.md`,
`RV-EN-B.md`, `RV-EN-verdicts.md`. Scratch: `/tmp/fx-ena-repro/` (runner `run.sh`: scratch HOME, network
denied with the reviewers' sandbox profile).

## Plan

1. A1 with B7: Lake never runs under a toolchain other than the project's. Route `missing` starts IDEiL's
   server where no lakefile is; `lakeFor` refuses on a toolchain problem; every other start checked.
2. B1: every external server gets its toolchain's environment (Lean's and Lake's variables cleared, set
   for that toolchain); Lake runs too.
3. A4: IDEiL's own `lean` by full path on route `own`, whatever the origin.
4. A2: one bounded reader for small control files in `Ideil.Rt.IO` (regular files only, decided without
   following a link, no blocking open, a cap); used for `lean-toolchain`, the lakefile probes, elan's
   settings; the trust check asks for the root only.
5. A3, A9, A10/B5: the project's own `lean-toolchain` resolved as elan does (short form, channel), one
   resolver; one `elanHome`; elan's overrides and parent files looked up along the real path.
6. B4: the shared-runtime worker starts without DYLD_ variables; the launcher refuses them.
7. A16: the engine suite's lanes name the toolchain by full path.
8. Tests; light gate; main merged; Docs to write.

## Reproduced (before any change, worktree build at `2afb5fbd`)

- A1: copy of `tests/fixtures/oldtc` with `leanprover/lean4:v4.99.0`: `--toolchain-route` gives `route
  missing`, `lake .../v4.35.0/bin/lake`; `ideil-engine --engine external` on a file importing
  `Oldtc.Outline` wrote `.lake/build/lib/lean/Oldtc/Outline.olean` with the header `olean 4.35.0`.
- A3: `v4.34.1`, `leanprover/lean4:stable`, `v4.35.0` each give `route missing` and "not installed".
- A2: a FIFO as the parent folder's `lean-toolchain` of a project without one: `--toolchain-route`
  printed nothing in 8 s (killed).
- B1: `LEAN_SYSROOT=<4.35.0>` and the 4.34.1 fixture: the only diagnostic is "incompatible header" and
  `Outline.olean` has the header `olean 4.35.0`.

## Steps

- [x] 0. Worktree, links, build directories cloned; reproductions above.
