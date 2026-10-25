# WP-15: dependency-project check with real Mathlib

Result: the acceptance flow from PLAN.md ("file opens, imports resolve, goals render, build
completes from inside IDEIL") passes in **both** engines on real Mathlib v4.35.0, in the
preflight project and in a freshly generated one. No code change in IDEIL was needed. Two P3
findings went to `docs/qa/BUGS.md` (QA3-01, QA3-02).

## Setup

- Machine: Apple M4 Pro (Mac16,7), 24 GB, macOS 26.5.2 (Darwin 25.5.0).
- Toolchain: Lean 4.35.0 (`eb6cafb`, arm64-apple-darwin), Lake 5.0.0-src, via elan.
- Mathlib: tag `v4.35.0` = `56a005855ea17e0b0958f73ec801ae140b0a1679` in both projects
  (plus batteries, aesop, Qq, proofwidgets, plausible, importGraph, LeanSearchClient, Cli).
- Projects: `/tmp/ideil-preflight-mathlib` (`--reuse-preflight`, made by
  `scripts/preflight.sh`) and `/tmp/ideil-mathlib-check` (fresh; 7.2 GB after setup).
  Why a generated project: `docs/decisions/WP-15-generated-project.md`.
- Check files (written by the script): `Check/Basic.lean` (imports
  `Mathlib.Logic.Function.Basic`, `Mathlib.Order.Basic`; `Function.Injective.comp`, an
  `example … := by sorry` on lines 10-11, `#check @le_antisymm`), `Check/Heavy.lean`
  (`Mathlib.Analysis.SpecialFunctions.Pow.Real`; `Real.rpow_one`; `example … := by sorry`),
  `Check/Bad.lean` (`exact not_a_mathlib_lemma hp` on line 4).

## Commands

```sh
source scripts/env.sh
lake build --wfail && lake build --wfail ideil-engine
bash scripts/mathlib-check.sh --reuse-preflight     # preflight project, ~45 s
bash scripts/mathlib-check.sh                       # fresh /tmp/ideil-mathlib-check (setup on first run)
IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib python3 -m unittest tests/pty/test_mathlib.py -v
```

Harness steps per engine (what the script does with `node tests/harness/cli.mjs`):
`start --cols 120 --rows 40 --env IDEIL_ENGINE=<e> -- .lake/build/bin/ideil <DIR>/Check/Basic.lean`,
`expect "IDEIL  "`, poll `expect --timeout 500 "<e> ✓"` + `proc` until idle (180 s cap; 8 GB RSS
cap), `key C-g`, `tokens "<Down>×10<Home><Right><Right>"`, `expect "Ln 11, Col 3 "`,
`expect "⊢ a = b"`, `text --plain` + `shot`; `key C-b`, `expect "Build: exit [0-9]+ in"`,
`text` + `shot`; restart on `Check/Bad.lean`, `key C-b`, wait for the exit line, `key C-Home`,
`key C-e`, `expect "Ln 4, Col 9 "`; restart on `Check/Heavy.lean`, idle, Ctrl-G, cursor on line 6,
`expect "⊢ 0 < x \^ 2"`.

## Results (`--reuse-preflight`, final run)

Open-to-idle: wall time from harness `start` (process launch) to the engine label `✓`, polled
every ~0.6 s, so ±0.5 s. RSS: `proc`, app plus children (`lean --server`, `lean --worker`) once
idle (for Heavy: peak while waiting). Build: the panel's own exit line; the build is the whole
`Check` lib, so exit 1 is expected (Bad.lean).

| file | engine | open-to-idle | RSS | goals shown | no import error | build (panel) | Ctrl-E | check |
|---|---|---|---|---|---|---|---|---|
| Check/Basic.lean | embedded | 1.7 s | 883 MB | yes (`⊢ a = b`, 5 hyps) | yes | exit 1 in 1.6 s, 1 error | | `con-leche ✓ 5 (74 ms)` badge |
| Check/Basic.lean | external | 1.8 s | 1239 MB (app 56 MB) | yes | yes | exit 1 in 1.6 s, 1 error | | n/a (external) |
| Check/Bad.lean | embedded | idle | | | | exit 1, 1 error | lands on Ln 4, Col 9 | |
| Check/Bad.lean | external | idle | | | | exit 1, 1 error | lands on Ln 4, Col 9 | |
| Check/Heavy.lean | embedded | 2.8 s | 2196 MB peak | yes (`⊢ 0 < x ^ 2`) | yes | | | badge still `running` at the shot |
| Check/Heavy.lean | external | 2.6 s | 2523 MB peak | yes | yes | | | n/a (external) |

Fresh project `/tmp/ideil-mathlib-check` (first run): `lake update` 75.4 s (clones Mathlib and
8 deps; Mathlib's post-update hook already ran `cache get`: "Decompressed 9030 already-cached
file(s)", 38 s of it, from `~/.cache/mathlib`, no download), explicit `lake exe cache get` 4.6 s.
Then the same numbers within noise: Basic 1.7 / 1.8 s, Heavy 2.4 / 2.6 s, 882 / 1241 MB,
2172 / 2522 MB (embedded / external). One difference: the embedded run's first `lake build`
compiled all three Check files, and Heavy's warnings pushed the `error: Check/Bad.lean:4:8`
line out of the 12-row panel (`shots/fresh_embedded_basic_build.txt`; QA3-02). The header
still said `1 error` and Ctrl-E still jumped. The script then checked for the line literally
and reported embedded FAIL; it now checks the header's error count.

Deterministic tier (`ideil-engine`, run in the project dir; wall time and max RSS from
`/usr/bin/time -l`, which for external is the largest process of the tree):

| command | result | wall | max RSS |
|---|---|---|---|
| `--engine embedded --verbose --diags Check/Basic.lean` | idle, `sorry` warning + `#check` info, no errors | 2.0 s | 874 MB |
| `--engine embedded --goals 11:3 Check/Basic.lean` | `⊢ a = b` with 5 hypotheses | 1.4 s | 874 MB |
| `--engine embedded --verbose --diags Check/Heavy.lean` | idle, `sorry` warning | 3.3-6.5 s | 2156 MB |
| `--engine external --verbose --diags Check/Basic.lean` | same as embedded | 1.6 s | 879 MB |
| `--engine external --goals 11:3 Check/Basic.lean` | same goal | 1.6 s | 879 MB |
| `--engine external --verbose --diags Check/Heavy.lean` | idle, `sorry` warning | 2.6-3.4 s | 2160 MB |
| `--check Check/Basic.lean` | `con-leche: accepted 5 declarations (73 ms, export 11534 bytes in 33 ms)`, rc 0 | 1.5 s | 875 MB |
| `--check Check/Heavy.lean` (by hand) | `con-leche: accepted 16011 declarations (5176 ms, export 71306982 bytes in 2090 ms)`, rc 0 | 7.7 s | |

`lake --no-build setup-file Check/Basic.lean` takes about 1 s, far inside the 30 s deadline of
`Ideil/Project/Setup.lean`; nothing in the flow needed a longer timeout.

## Screenshots and text dumps (`docs/qa/deps/shots/`; `*.png` are git-ignored)

| name | what |
|---|---|
| `embedded_basic_goals`, `external_basic_goals` | Basic.lean, cursor at 11:3, goals pane |
| `embedded_basic_build`, `external_basic_build` | after Ctrl-B on Basic.lean: panel with exit line |
| `embedded_bad_ctrl_e`, `external_bad_ctrl_e` | Bad.lean after Ctrl-B, Ctrl-Home, Ctrl-E: `E` marker, cursor Ln 4, Col 9 |
| `embedded_heavy_goals`, `external_heavy_goals` | Heavy.lean, cursor at 6:3, goals pane |
| `fresh_embedded_basic_build.txt` | fresh-project first build, error line scrolled out (QA3-02) |

## Observations

1. Nothing blocked. Workspace detection, `setup-file`, the embedded search path and the
   external engine's `lean --server` in the project root all work with a 2000+-module
   dependency and the module-system Mathlib.
2. Memory: importing Mathlib costs ~0.9 GB for `Logic.Function.Basic` + `Order.Basic` and
   ~2.2 GB for `Analysis.SpecialFunctions.Pow.Real` (mmap'd oleans, counted in RSS). The
   embedded engine holds that in the IDE process; the external engine holds it in the worker
   (the app stays at 56 MB). Far from the 8 GB stop.
3. Latency: open-to-idle is import loading, 1.6-2.8 s; goals appear right after.
4. The build panel is noisy on Mathlib (module-system warnings per import, Lake's `trace:` line)
   and its tail can hide the error (QA3-02). The Ctrl-E counter counts warnings (QA3-01).
5. The embedded check badge on Heavy.lean stays `running` for several seconds: the export pulls
   16011 declarations (71 MB) through con-leche in ~5 s, against 5 for Basic.lean.
6. Lean warns, per import, that Mathlib "is designed for use with the module system; consider
   adding `module`". A user's first Mathlib file shows these in the build output (not in the
   editor diagnostics).
