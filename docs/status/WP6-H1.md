# WP6-H1 status: the per-file header without a copyright line (round 6)

Branch `wt-h1` (worktree `/Users/eric/Github/IDEIL-wt-h1`), cut from `87f9b66`; the main branch had
not moved at the final merge ("Already up to date"). Decision: `docs/decisions/WP6-H1-headers.md`.

## Outcome

The per-file header is now the licence reference and the authors; the copyright line is gone.

```
/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
```

Other languages carry the same two lines in their comment syntax (C and Objective-C `/* ... */` with
` * ` continuation, shell and Python `#`, JavaScript `//`, HTML and plist `<!-- ... -->`).

## Gates (commit 1)

* `scripts/style-check.py`: `header` requires exactly the four lines; `--fix-safe` inserts them where
  there is no header and rewrites the former five-line header (authors `Eric Vergo` or the new line)
  into them; any other block is "malformed" (by hand). `--explain header` updated; new fixture
  `header-old`; self-test 26 fixtures, 10 fix cases, 4 enforce cases, PASS. With the rule disabled
  (the exact-match branch forced to accept) the self-test fails on `header`, `header-old` and
  `header-malformed`.
* `scripts/purity-doc.py`: requires the two new lines per language, rejects a header that still
  carries the copyright line (new self-test case per language); chapter generator emits the new
  header. `scripts/docs-reference.sh` (generator of the two manual reference chapters) likewise.
* Docs: `docs/STYLE.md`, `docs/PURITY.md` policy text, `docs/decisions/WP6-D1-manual.md` section 8.

## Conversion (commits 2 and 3)

Files whose header changed: Lean 45 (every Lean file that had the old header; the other 378 Lean files
have no header and are left for the style pass), C 23 + headers 2, Objective-C 19, shell 42, Python 41,
JavaScript 5 (4 `.mjs`, 1 `.js`), HTML 3, plist 1, `scripts/style-enforced.txt` 1: 182 files, among
them four code files under `docs/` (`docs/qa/round7/tools/*`, `docs/review/tools/leandefs.py`) that
the purity gate checks. The diff is header comment lines only, apart from the six `--help` ranges. Every file is
shorter, so all C files stay under 100 lines. `vendor/katex/page.html` is IDEiL's own page (ledger
row: Apache-2.0, "IDEiL's math page") and was converted; the third-party files under `vendor/` were
not touched.

* `--help` of `brand-check.sh`, `crashdump-check.sh`, `docs-build.sh`, `mac-drive.sh`,
  `mathlib-check.sh`, `qa.sh` prints `sed -n '4,N-1p'` instead of `'5,Np'`: output byte-identical to
  before (diffed).
* Regenerated: the manual's Non-Lean Surface chapter (`scripts/purity-doc.py chapter --check` ok), the
  two reference chapters (`scripts/docs-reference.sh --check` ok). The three table generators emit
  files with no header; `--check` / diff against the generator: `gen-abbrev`, `gen-theme-vscode`,
  `gen-codicons` (no `--check` mode: its output diffed against `Ideil/UI/Codicon.lean`) all in sync.
* `mac/Credits.html`: IDEiL's line now reads "released under the Apache License 2.0 — authors: Eric
  Vergo (Two-Circle Solutions), Claude (Anthropic)"; third-party notices unchanged.
  `mac/Info.plist`: `NSHumanReadableCopyright` is `Released under the Apache License 2.0`.
  `docs/THIRD-PARTY.md` states no IDEiL copyright line: unchanged.

## Left unchanged

* `LICENSE` (its appendix has the standard example notice filled with `Copyright 2026 Eric Vergo`).
* `docs/PLAN-6.md`, `docs/decisions/WP5-forks.md`: history quoting the old header.
* Third-party `vendor/**` headers.

## Acceptance

* `lake build --wfail`: ok. `style-check.sh --selftest`: PASS (and FAIL with the rule disabled).
  `purity-check.sh` (with its self-test): PASS. `brand-check.sh`: PASS. `docs-build.sh`: PASS (57
  pages, warning-free). `abbrev-sync`, `theme-sync`, codicon generator in sync.
* `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh`: **QA PASS** (full, 619 s). A
  first full run failed only `unit` on the 150 ms timing test (161 ms with a machine load average of
  9 to 17 from the other worktrees); the test alone then passed three times (125 to 132 ms) and the
  second full run passed.
* `bash scripts/bundle-app.sh --test`, holding `/tmp/ideil-gui.lock`: OK (About string and Credits
  bundled).
* `git grep "All rights reserved"` / `"Copyright (c) 2026 Eric Vergo"` return only: `docs/PLAN-6.md`,
  `docs/decisions/WP6-H1-headers.md`, the two gate scripts (fixtures and rule text that test the old
  header), and for the first also the third-party `vendor/codicons/codicon.css`,
  `vendor/patches/lean4lean.patch`, `vendor/vscode-theme/LICENSE`.

Re-merge: main with F-2 merged at the final step (27fba6a); F-2 added no old-header files (nothing to convert), generated chapters check ok, qa.sh QA PASS (714 s), the 50k first-frame test did not flake.
