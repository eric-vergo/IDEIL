# WP6-C2f2 status: style pass over `LeanTests/` G to Z, and the manual's leftover

Branch `wt-c2f2` (worktree `/Users/eric/Github/IDEIL-wt-c2f2`), cut from main `87f9b66`; main
`03bd063` (H1, F-2) merged at the end and the name baseline re-taken from it (2958 gui checks). Sonnet. Rulebook: `docs/STYLE.md`. Formatting, comments and docstrings
only: no check name, expected value, test logic or order changed.

## Files

All 42 files `LeanTests/[G-Z]*.lean` (39 at the start; `R6F2Keys`, `R6F2Web`, `R6F2Misc` arrived with main's F-2 and were done after the merge) (`Gui`, `GuiFeatures`, `Interp`, `Kernel`, `M1Dialogs`,
`M2Mouse`, `M3Menus`, `O1Outline`, `P1PickMouse`, the `R6*` files, `Rt`, `Support`, `T1Coverage`,
`T1bHarness`, `U3Menus`, `U9Bounds`, `V1Pixel` .. `V7Polish`, `W1Welcome`, `W2Session`, `W3Mru`,
`W5ThemeMouse`) plus `LeanTests/DocCheck.lean`, and `manual/lakefile.lean` and
`manual/Manual/Guide/GettingStarted.lean`. `Unit.lean`, `Engine.lean`, `[A-F]*.lean` and `Support/`
are C2f-1's.

## Counts for these 39 files (gate, before -> after)

| Rule | Before | After |
|---|---|---|
| header | 38 | 0 (after merging H1 and `--fix-safe`) |
| module-doc | 37 | 0 |
| line-length | 1,712 | 0 |
| ticket | 265 | 0 |
| doc (undocumented public) | 206 (measured after the rewrap) | 0 |
| blank-lines, trailing-ws and the rest | 1 | 0 |

`manual/`: the one line over 100 columns (`GettingStarted.lean`) is rewrapped, and `lakefile.lean`
has its module docstring and no ticket in its docstring; its header is H1's. `docs-build.sh` PASS
(warning free).

## How it was done

* Long code lines were rewrapped by a script (kept outside the repository) that breaks only at
  spaces outside string literals and comments, after `=>`, `:=`, `&&`, `,` and before arguments, with
  the indentation rules the parser needs (match alternatives, `{ x with .. }`, `let some .. | ..`).
  Every file was checked token for token before and after (strings decoded, comments ignored) and
  then compiled with `--wfail`.
* String literals longer than a line were broken with string gaps (`\` at the end of a line; the
  gap drops the next line's indentation), only at a space or between two characters outside an
  escape, outside `{..}` interpolation. Two `s!` strings hold interpolations too long for a line
  (`T1bHarness`): a newline was put inside the `{..}` code.
* Comments were rewrapped by a second script; ticket tags were deleted, prose rewritten without ids
  and history; test check names keep their ids.
* File-local helpers that no other file mentions became `private` (132); entry points `run` and
  `main`, `ScriptCells` fields and the few helpers used elsewhere got docstrings.

## Proof that nothing changed

The three test binaries were run with `IDEIL_TEST_NAMES=1` before the first edit and after each
batch; sorted `PASS:` lines and the count lines compared:

| Binary | Before | After |
|---|---|---|
| `ideil-test` | 1076 passed, 0 failed | identical |
| `ideil-gui-test` | 2958 passed, 0 failed (merged main) | identical |
| `ideil-engine-test` | 349 passed, 0 failed | identical |

Only lines with timings (`2 MB paste`, `A3 regex`) and the temp-dir path of `U5` differ between
runs. Notes: stdout and stderr must be captured separately (merged, one `PASS:` line is garbled by
a child process writing at the same moment); the engine binary uses fixed `/tmp` paths, so it
fails when two copies run at once (a first baseline attempt with a sibling worktree running it
reported 2 failures; rerun alone it passes).

## Left

* Nothing. The 42 files and the two manual files are appended to `scripts/style-enforced.txt`;
  `style-check --enforce` and `ideil-doc-check --enforce` pass.
* Also touched for the string gaps: `scripts/feature-coverage.py` joins gaps before matching check
  names (and `docs/PURITY.md`'s ledger row lists the new function).

## Possible test issues noticed

None that look like real bugs. `QA7-311: a small evaluation keeps the worker` (engine tests) is
sensitive to machine load (it failed once while another test run was active).
