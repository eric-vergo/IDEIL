# WP5-R0 status: Rokicki → Lean 4.35.0

Done 2026-11-09 in `/tmp/rok5` (fresh clone of `eric-vergo/Rokicki-s-Constant`, base `main` = `77a964d`).
A Sonnet subagent did the mechanical work under S1 (Opus), and S1 reviewed it before the push. The local
checkouts of Eric were never touched.

**PR: https://github.com/eric-vergo/Rokicki-s-Constant/pull/1** (`lean-4.35` → `main`, "Bump to Lean
4.35.0 (Mathlib v4.35.0, VersoBlueprint v4.35.0)").

| Commit | Change |
|---|---|
| `ce1c6c1` | `lean-toolchain` `v4.35.0`; `lakefile.toml` VersoBlueprint `rev = 4943d3335ffa9221a39949e60836a8ad5dc2a456` (= `git ls-remote` head of upstream `v4.35.0`, still a SHA, upstream URL), mathlib `rev = "v4.35.0"` (manifest `56a0058…`), mathlib still last; `lake-manifest.json` from `lake update` |
| `7295f60` | `blueprint/README.md`: pinned SHA, "v4.35.0 release branch, built for Lean v4.35.0", manual link `blob/v4.35.0` (root `README.md` has no version mentions) |

**No Lean source changes were needed**: no Mathlib renames, no VersoBlueprint syntax drift, no `sorry`
added, no statement changed.

## Acceptance

| Step (`~/.elan/bin/lake`) | Exit | Time |
|---|---|---|
| `lake update` | 0 | 131 s |
| `lake exe cache get` | 0 | 11 s |
| `lake build` | 0 | 22 s |
| `lake build ComparatorChallenge` | 0 | only the intended `sorry` at `Comparator/Challenge.lean:25` |
| `lake exe vbp build` | 0 | 179 s; `_out/site/html-multi/index.html` exists |
| `lake exe vbp build` (no-op) | 0 | 11 s |

Logs: `/tmp/rok5-logs/` (`summary.txt`, `build.log`, `bp.log`, `bp2.log`).

## Open notes

- **New warnings (12)**, all of one kind, from Lake 4.35: "imports `Mathlib…` from package `mathlib`,
  which is designed for use with the module system; consider adding `module` to the start of this file",
  in `Defs`, `BinaryExpansion`, `Chi4`, `PartialSums`, `EulerProduct`, `CharacterSums`,
  `Comparator/Solution` and `Comparator/Challenge`. The plan's acceptance says "no new warnings in Rokicki
  modules". The only real fix is to port these files to the module system, which is not a minimal bump
  change. It is left for Eric to decide and is noted in the PR body. Noperthedron shows the same notes
  (WP5-P0).
- The blueprint build prints the same warnings, plus dependency warnings (`VersoBlueprint/Data.lean:512`)
  and "subverso: ignoring missing manifest".
- For fork sites, add the three fork requires locally (never pushed), as described in PLAN-5's "Test
  projects" section.
