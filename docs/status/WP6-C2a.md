# WP6-C2a status: style pass over the lower layers of the production code

Branch `wt-c2a` (worktree `/Users/eric/Github/IDEIL-wt-c2a`), cut from main `3aa0503`; main `8e8174f`
(B5b) merged at the end. Sonnet. Rulebook: `docs/STYLE.md`. Formatting, comments, headers and
docstrings only: no code token, visibility or name changed, no string literal touched.

## Files

All 54 files of `Ideil/Core/` (12), `Ideil/Edit/` (7), `Ideil/Lang/` (15), `Ideil/Term/` (8),
`Ideil/Rt/` (9, with `Rt/Interp/`) and `Ideil/Kernel/` (3). `Ideil/Lang/AbbrevTable.lean` is
generated: `scripts/gen-abbrev.py` now emits the header (the module docstring was already there; no
line is over 100 columns) and the file was regenerated; `gen-abbrev.py --check` passes. The six
directories are appended to `scripts/style-enforced.txt`; `style-check --enforce` and
`ideil-doc-check --enforce` pass.

## Gate counts (before -> after)

| Rule | Before | After |
|---|---|---|
| header | 55 | 0 |
| module-doc | 1 (`Core/Version.lean`) | 0 |
| line-length | 104 | 0 |
| ticket | 109 | 0 |
| doc (undocumented public) | 557 | 0 |
| blank-lines, trailing-ws | 2 | 0 |

## Proof that nothing changed

* Comparator (kept outside the repository): a Lean file reduced to its code tokens (comments and
  docstrings stripped, `\` string gaps joined, whitespace collapsed outside strings). The output of
  all 54 files equals the baseline taken before the first edit. One edit was caught by it and
  redone: `Vt.lean`'s `let cell := vt.bce; return ...` arms, where a first rewrap turned the `;`
  into a line break.
* `lake build --wfail` after every directory (the comparator ignores docstrings, so a misplaced one
  is only found by the build: two slips were caught that way).
* The three test binaries with `IDEIL_TEST_NAMES=1` (stdout only), baseline taken from main
  `8e8174f` in a separate worktree, then from this branch:

| Binary | Baseline (main) | This branch |
|---|---|---|
| `ideil-test` | 1076 passed, 0 failed | identical sorted names, 1076 passed |
| `ideil-gui-test` | 2980 passed, 0 failed | identical sorted names, 2980 passed |
| `ideil-engine-test` | 349 passed, 0 failed | identical sorted names, 349 passed |

Only lines carrying timings (`2 MB paste`, `enclosingScan`) and the temp-dir path of `U5` differ.
`50k first frame < 150 ms` failed once in the first run of `ideil-test` on this branch (the lexer
takes 120 to 130 ms CPU, close to the bound) and passed in three reruns and in `accept.sh`.
* `docs-build.sh` PASS, warning free (a changed docstring flows into the API and architecture pages).
* `accept.sh`: `ACCEPT PASS (13 checks)`. The first full run was 12 of 13: `pty` failed in
  `test_crash` (`SIGHUP`, "app did not die") because that run had been started with `nohup`, which
  makes the app inherit an ignored SIGHUP; started plainly the run passes (`pty` 225 tests OK in
  135 s; the other twelve rows are "reused" from the identical tree state of the first run).

## How it was done

Docstrings were written from the code and its callers (the C files for `Rt/IO`, `Rt/Pty`,
`Rt/Net`), inserted by a small script keyed on the doc-check's line numbers; one-line enumerations
(`Lang`, `Kind`, `PState`, `Stdio`, ...) became one constructor per line with a docstring. Ticket
prose was rewritten without ids; the `docs/…` paths the gate does not allow in a docstring moved to
the module docstring (`Term/Screen.lean`). Long code lines were wrapped by a script that breaks at
spaces outside strings, then fixed by hand where the layout rule mattered (a `match` alternative
must not be left of the first `|` of its `match`; a bare `return` at the end of a line returns
`()`). The table of identifier predicates in `Core/Ident.lean` became a list (its rows were over
100 columns).

## Declarations documented with less confidence

* `Term/Vt.lean`: `VtScreen.bell`, `VtScreen.dirty` (set by `feed`/`resize`; nothing in the tree
  reads or clears them, so the docstring says only that), `Parser.lead`, `PState.str`/`strEsc`
  (DCS/SOS/PM/APC strings, consumed without acting).
* `Rt/Interp/Prim.lean`: the helper constructors (`nat1`, `int2`, `sub?`, ...) are described by
  their argument shapes; `Value.int` is documented as an `Int`.
* `Lang/Lex.lean`: `Kind.property`, `Kind.variable`, `Kind.function` ("semantic overlay kinds") and
  `SemKind.other`.
* `Rt/IO.lean`: the `sys*` bindings repeat the one-line comments of `c/ideil_sys.c`.

## Lines left over 100 columns

None.

## Noticed, not fixed

* `Ideil/Rt/Interp/Prim.lean` had a docstring about `panic` attached to `flt`; it moved to
  `miscPrims` (comment only).
* `VtScreen.bell` and `VtScreen.dirty` look unused outside the module (possible dead fields).
* `Lang.isProjectConfig` and `Lang.ofPath` match the Lake file names twice (two tables); harmless.
* `docs/review/STYLE-WORKLIST.md` names `Edit/AbbrevTable.lean`; the generated file is
  `Lang/AbbrevTable.lean`.
* `scripts/accept.sh` run under `nohup` fails `test_crash`'s SIGHUP test (inherited ignored signal);
  worth a line in `docs/QA-GUI.md`.
