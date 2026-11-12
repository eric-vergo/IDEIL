# WP6-C2e status: style pass over the GUI shell and the build file

Branch `wt-c2e` (worktree `/Users/eric/Github/IDEIL-wt-c2e`), cut from main `3aa0503`; main `8e8174f`
(B5b) and `569a842` (C2b) merged. Opus, with one Sonnet subagent for the mechanical rewrap of long
code lines (reviewed: token check, build, every rewrapped line read; a few awkward breaks redone).
Rulebook: `docs/STYLE.md`. Formatting, headers, comments and docstrings only: no code token changed.

## Files

`IdeilGui/*.lean` (14), `IdeilGui.lean`, `lakefile.lean`. All 16 are clean for every text rule and
the doc check and are appended to `scripts/style-enforced.txt` (`IdeilGui.lean`, `IdeilGui/`,
`lakefile.lean`); `style-check --enforce` and `ideil-doc-check --enforce` pass on the merged tree.

## Gate counts, before → after (these 16 files)

| Rule | Before | After |
|---|---:|---:|
| header | 16 | 0 |
| module-doc | 2 | 0 |
| line-length | 261 | 0 |
| ticket | 555 | 0 |
| blank-lines | 1 | 0 |
| doc (undocumented public, `ideil-doc-check`) | 122 | 0 |
| total | 957 | 0 |

## What was done

* `--fix-safe` (headers, the one blank-lines run).
* Long code lines (152): rewrapped by breaking at existing spaces, signatures continued 4 spaces in,
  long `s!` / JavaScript strings split with string gaps (the `WebTest` scripts at statement
  boundaries), trailing comments moved above their line. No line was left over 100 columns.
* Module docstrings rewritten for every file: title without ticket, role in the frame loop, main
  definitions, implementation notes (the threading model in `Raylib` and `Loop`, units, the live
  resize, the idle policy), references to the decision files. `IdeilGui.lean` got one.
* `Raylib.lean`: every `@[extern]` binding documented from its C / Objective-C side (what the call
  does, its units, which thread: the module doc says which calls run on the main thread through the
  job queue and which touch only C state; the stub's behaviour is documented on the `Backend`
  fields and in `IdeilGui.Stub`'s `Rec` fields). The bindings are grouped under `/-! ### -/` headings
  by C file.
* `lakefile.lean`: a module docstring for newcomers (targets, the `c_objects` tables and the flag
  groups, how local headers join an object's trace, the GUI link and why `ideil_gui_r6_a` exists),
  docstrings on the `CFlags` groups, `extern_lib` and the executables, the `c_objects` rows'
  comments without package ids (above the row where the row would pass 100 columns), the
  `test_libs` round groupings removed.
* Ticket ids, package names, round numbers and hot-spot markers removed from every comment; tag-only
  comments deleted; no visibility change (the brief forbids it: undocumented public helpers got
  docstrings instead of `private`).

## Proof that nothing changed

* **Tokens**: every file reduced to its tokens (comments and docstrings removed, whitespace collapsed
  outside string and char literals, string gaps resolved) and compared with `3aa0503` (the lakefile
  with main `569a842`, which added one `test_libs` row): identical for all 16 files after every batch.
* **Test names** (`IDEIL_TEST_NAMES=1`, stdout only, sorted `PASS:` names, digits normalised),
  against a pristine checkout of main at the same commit (`8e8174f`, then `569a842`): `ideil-test`
  1,076 passed, `ideil-gui-test` 2,980, `ideil-engine-test` 349, names identical. Under machine load
  (load average above 20, other agents' suites) up to three of the unit tests' timing checks fail
  (`50k first frame < 150 ms`, `abbrev … lookups`, `lex … lines`, `vt feeds … MB`); they do in the
  pristine checkout too, and no file they test is touched here.
* **Build graph** (the lakefile): with everything built, switching `lakefile.lean` between main's
  version and this one and running `lake build --wfail` of every target (the defaults, the six test
  executables, `ideil-features`, `ideil-doc-check`, `ideil-gui`) rebuilds nothing either way; the 77
  `.trace` / `.rsp` files of the C objects, archives and executables and the 60 objects, archives and
  binaries are byte-identical, mtimes included. `scripts/purity-check.sh` still finds the 42
  `c_objects` rows through `cObj` with `-Werror`.
* `bash scripts/docs-build.sh`: PASS, no warning.

## Low-confidence docstrings (checked against the C side, worth a second look)

* `CFlags.objcDepr`: the deprecation warnings are switched off for `activateIgnoringOtherApps:`
  (macOS 14), which the three files call; other deprecated calls may also be the reason.
* `rlIdle`: "a call from another thread to the main thread wakes the wait early" (from
  `ideil_gui_on_main`'s comment).
* `Raylib` module doc, "Threads": the list of calls that touch only C state (`rlCursor`,
  `rlDynPending`, `rlTiles`, `rlMenuPoll`, `rlOpenPoll`, `rlWvPoll`, `rlShotOverlay`) was read off the
  C functions (no `MAIN` / `ideil_gui_on_main` in them); `rlLiveSet` registers the closure on the
  calling thread, as its own docstring says.
* `Probe`'s `prefs` key: "the layout preferences" (`reprStr s.prefs`).

## Things noticed (not fixed: comments only here, or outside the scope)

* `Loop.present`'s docstring said the idle wait is "100 ms at most" and a comment said background
  progress shows "at 5 Hz"; the code waits `bgIdleMs` = 200 ms and spaces background frames by
  `bgFrameMs` = 500 ms (2 Hz). The text now says what the code does.
* `WebSync`'s module doc named a function `sync`; it is `webSync`. `Mouse.leftBit`'s docstring
  described `takeLeft`. `Probe`'s key table lacked `find`, `search` and `window`; `Script`'s step
  list lacked `mouse click`. All corrected in the text.
* Dead state: `IdeilGui.Raylib.fontPt` is set by `setFontSize` and never read.
* `lakefile.lean` `localHeaders` resolves a nested `#include "…"` against the top source file's
  directory (`file.parent`), not the including header's (`f.parent`). Harmless while every header
  lives in `c/`; a header in a subdirectory including a sibling would be missed by the tracking.
* Code names that still carry history (code tokens, so untouched): the archive target
  `ideil_gui_r6_a` / `libideil_gui_r6.a`, the test libraries `C1Tests` … `R6B5bTests` and their
  modules.
* `LeanTests/Unit.lean` has a second, leftover module docstring after its first
  (`/-! Reducer, decoder and view unit tests. … -/`); not in this package's files.

## Acceptance

`bash scripts/accept.sh` on the merged tree (`1f62efd`): **ACCEPT PASS (13 checks)**, wall 378 s, 0 new
crash dumps.

| Check | Result | Seconds | Summary |
|---|---|---:|---|
| build | PASS | 1 | every target, nothing to rebuild |
| qa | PASS | 213 | QA PASS (full): unit, gui-test, purity, brand, style, doc-check, … all ok |
| pty | PASS | 153 | 225 tests OK |
| engine | PASS | 249 | 301 passed, 0 failed |
| docs-bundle | PASS | 30 | docs-build PASS (57 pages) |
| gui-smoke | PASS | 210 | PASS |
| gui-regress | PASS | 84 | golden PASS (0 px) |
| mac-free | PASS | 97 | MAC SMOKE PASS |
| bundle-test | PASS | 36 | document, argv, worker PASS |
| menu-check | PASS | 15 | PASS |
| mac-locked | PASS | 36 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | 40 ms CPU in 10 s idle |
| crashdump | PASS | 5 | 0 new dumps |
