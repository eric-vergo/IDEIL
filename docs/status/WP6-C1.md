# WP6-C1 status: the style gate (round 6)

Branch `wt-c1` (worktree `/Users/eric/Github/IDEIL-wt-c1`), cut from main `0ba0aff`; main `5589706`
(D3a) merged before the final acceptance run. Brief: `docs/PLAN-6.md` "C1", with the overseer's
updates (LICENSE exists, research slices gone, rule set from current Mathlib / Lean core, a guide and
gate precise enough for Sonnet agents, `--fix-safe`, `--explain`, a work list). Decisions:
`docs/decisions/WP6-C1-style-gate.md`. No style pass done (no mass edits of Lean files).

## Outcome

* `scripts/style-check.sh` (→ `scripts/style-check.py`): ten text rules over the 356 checked Lean
  files in under a second; modes report (default), `--list`, `--enforce`, `--fix-safe`,
  `--explain`, `--selftest`; selectors by path, glob or `--package C2a…C2f|manual`; `--doc` merges
  the docstring rows.
* `lake exe ideil-doc-check` (`LeanTests/DocCheck.lean`, new `lean_exe`, not a default target):
  public declarations without a docstring per module, read from the built environment with Lean
  core's `linter.missingDocs` exemptions; `--list`, `--enforce`, `--tsv` (for D4), `--naming`,
  `--selftest`.
* `scripts/style-enforced.txt`: empty (comments only); both checkers fail only for its entries.
* `scripts/qa.sh`: stages `style` and `doc-check` after `engine-unit` (report-only today).
* `docs/STYLE.md` (the rules, examples from the tree, the agent checklist, the differences from
  Mathlib); `docs/review/STYLE-WORKLIST.md` (counts per package, files with the most work,
  estimates, assignment).
* `docs/PURITY.md`: rows for `style-check.py`, `style-check.sh`, `style-enforced.txt`; the manual's
  Non-Lean Surface chapter regenerated. `LICENSE` verified (decision §9), not re-added.

## Rules

| Rule | Machine-checked | `--fix-safe` |
|---|---|---|
| `header` (the five lines, exactly) | yes | inserts when missing (not in generated files) |
| `module-doc` (`/-!` + `# Title` first after the imports; Verso `#doc` files exempt) | yes | no |
| `line-length` (≤ 100 codepoints; URL / import lines exempt) | yes | no |
| `ticket` (WP…, QA<n>-…, F-…, round N, bare package ids in reference positions, hot-spot markers; comments, docstrings, Verso text; not strings) | yes | no |
| `trailing-ws`, `tab`, `final-newline`, `crlf`, `blank-lines` | yes | yes, outside string literals |
| `syntax` (`$`, `λ`, lone `by`) | yes | no |
| `doc` (every public declaration) | yes (`ideil-doc-check`) | no |
| naming (UpperCamelCase types, lowerCamelCase the rest) | report only (`--naming`) | no |
| comment quality, docstring content, module-doc sections, `private` helpers | checklist (`docs/STYLE.md`, `--explain comments`) | no |

## Counts (merged tree; `style` and `doc-check` stage logs)

Text rules (`bash scripts/style-check.sh`, 356 files, 0.9 s): 11,845 violations in 312 files, 332 of
them fixable by `--fix-safe`.

| Rule | C2a | C2b | C2c | C2d | C2e | C2f | manual | Total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| header | 55 | 40 | 69 | 58 | 16 | 72 | 1 | 311 |
| module-doc | 1 | 4 | 0 | 0 | 2 | 71 | 1 | 79 |
| line-length | 104 | 145 | 1,828 | 715 | 251 | 3,665 | 1 | 6,709 |
| ticket | 117 | 317 | 959 | 2,111 | 527 | 690 | 1 | 4,722 |
| blank-lines | 2 | 0 | 9 | 9 | 1 | 1 | 0 | 22 |
| tab | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 2 |
| trailing-ws, final-newline, crlf, syntax | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

Docstrings (`lake exe ideil-doc-check`, 310 modules, 6–10 s): 3,298 undocumented of 7,851 public
declarations, 0 modules not built, 1 naming report. Per package: C2a 565, C2b 473, C2c 740, C2d 945,
C2e 122, C2f 453 (per module: the stage log; per package and kind: `docs/review/STYLE-WORKLIST.md`).
Against P0's recount: production lines over 100: 3,053 then, 3,043 now; tests 3,401 then, 3,665 now.

## Acceptance (on the merged tree)

| Check | Result |
|---|---|
| `bash scripts/style-check.sh --selftest` | PASS (25 fixtures: one or more per rule, a clean one and a Verso one; 9 `--fix-safe` cases incl. 2 inside string literals left alone; 4 enforce cases). Mutation check: disabling the ticket pattern, the line limit or the char-literal scanning makes it FAIL |
| `lake exe ideil-doc-check --selftest` | PASS (25 fixture declarations: the 9 undocumented, the 2 naming reports, the path matching) |
| `--enforce` clean / dirty | style-check on a fixture dir: clean dir exit 0, dirty dir exit 1; doc-check: `LeanTests/DocCheck.lean` exit 0, `Ideil/Core/` exit 1 (52 undocumented) |
| `--fix-safe` dry run, whole tree | 311 files would change, 0 code tokens or string literals changed, idempotent, nothing fixable left; applied for real to an APFS clone of the tree (308 files, generated files skipped): `lake build --wfail` and the three test executables build, `ideil-test` 1076 / 0, `ideil-gui-test` 2898 / 0, `abbrev-sync` current; 11,513 violations left, 0 fixable (clone deleted) |
| `lake build --wfail` | PASS |
| `scripts/qa.sh` (full, merged tree) | **QA PASS** (569 s), every stage ok incl. `style` and `doc-check` (report-only, counts above); first run before the merge PASS 591 s |
| `bash scripts/purity-check.sh`, `brand-check.sh` | PASS (in qa.sh) |

GUI suites (gui-smoke, gui-regress, bundle, mac-*) not run: C1 changes no product code (a new test
executable, scripts, docs, two qa stages).

## Commits (on `wt-c1`)

`d6eb75e` ideil-doc-check · `79c9824` style-check, enforced list, ledger · `110d7f1` qa.sh stages ·
`26c97e7` blank-lines / syntax rules, bare ids, generated files · `6cb96a1` STYLE.md, worklist ·
`bce4b5b` decision · merge of main `5589706` · this status and the night-log line.

## Not done / open

* No style pass (C2's job). `linter.missingDocs` stays off until C2 ends.
* Bare package ids in mid-sentence positions (`… the split editor (C4) exists` is caught, `… W5: OK`
  is caught, `see V3 for` is not) are checklist items, not machine-checked: ~1,100 candidates, mostly
  function keys (`F6`) and mouse buttons, too ambiguous for a gate.
* Open questions for the overseer: hot-spot markers (`-- A3 begin` / `end`) are flagged and the
  style pass removes them; later packages then append to enforced files without markers — confirm.
  `Ideil/Edit/AbbrevTable.lean` gets the IDEiL header from its generator although its data is
  vscode-lean4's (Apache 2.0, attributed in its module docstring) — confirm with Eric.
