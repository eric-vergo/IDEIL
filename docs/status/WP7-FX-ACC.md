# WP7-FX-ACC: main green for the acceptance

Worktree `/Users/eric/Github/IDEIL-wt-fx-acc`, branch `wt-fx-acc`, from main at `94a73b00`. The record of
acceptance run 1: `/tmp/ideil-accept/run1/result.json`. Decision file:
`docs/decisions/WP7-FX-ACC-outline-default.md`. BUGS rows QA10-ACC1-01 to 04.

## Steps

- [x] 1. Cursor-line outline at `default` (the product defect). `ThemePalette.solidBg t c` turns a `default`
      background into the colour the palette draws there (`.rgb`); `drawEditorLine` passes the line's and the
      gutter's background through it before making the edges. New stub check (GuiFeatures) "theme: no
      cursor-line outline edge is left at default (every preset)": the eight presets, `Theme.gui`, `Theme.dark`
      and a theme that sets no colour. U10a: the two checks keep their names as a prefix (FEATURES cites them)
      and now allow exactly one difference, the outline's left edge: `Theme.gui` has no slots, so it cannot
      know Dark+'s `editor.currentLineBorder` `#282828`; its left edge is the gutter's `#1E1E1E`. Resolving
      `default` alone could not make U10a pass (decision file: the alternatives and why not).
      **Which built-in themes showed the wrong line: none.** The presets whose editor background is the
      terminal's default are Dark+ and Dark (16 colours); both set `editor.currentLineBorder` (`#282828`,
      `bright:0`), so no edge fell back to a default background. The wrong line shows for a theme that leaves the
      backgrounds and the border unset: hidden shots with such a theme file (`IDEIL_THEME`, every colour
      `default`), main's `ideil-gui` (06:19 build, FX16b in) against this branch's:
      `/tmp/fx-acc-shot-before/fx_acc_bare.png` (a grey `#474747` box around line 1) and
      `/tmp/fx-acc-shot-after/fx_acc_bare.png` (no outline); crops `/tmp/fx-acc-scratch/crop-before.png`,
      `crop-after.png`. (The before shot's breadcrumb lacks its icons: that binary ran from a copy outside the
      checkout; the outline is the difference that matters.)
- [x] 2. `tests/th/frame-digests.txt` re-recorded (120 of 300 frames: those with a cursor line) and
      `tests/th/screen-digests.txt` (27 of 34 scenes: the same), each in its own commit. The preset frames do
      not change with item 1 (every preset sets the border or gives concrete backgrounds), so the counts equal
      run 1's.
- [x] 3. FAFixes "Ctrl-B clears the sidebar's edge line": finds the side bar's edge from `layout` (its last
      column, its full height) in the first frame and checks no vertical line is left in that column.
- [x] 4. SubPoint "limits: a glyph millions of points away is not drawn": far glyphs built directly (right,
      below, left) plus the one real layout that still places a glyph that far (`a\kern -2957967em b`: KaTeX's
      `maxSize` bounds a size from above only, so a kern back is not cut). New check "limits: a kern of
      millions of em lands at 100 em; such a raise is rejected" (`a\kern 2957967em b` lays out as
      `a\kern 100em b`, `b` at 145,968 hundredths; `\raisebox{-2957967em}` is rejected as too large).
- [x] 5. walk-check: `Ideil/Project/ElanToolchain.lean:installedIn`.
- [x] 6. `math_masks_mouse.txt`: `mouse click @text:Delimiters` (a click on line 10's text: the frame after it
      fills the evicted masks again); hidden flow PASS (shot: the formulas drawn, Ln 10).
- [x] 7. Engine scratch lane: one line, exit 0, `^unavailable: The scratchpad needs lean-beam (a project on Lean
      N or newer)`.
- [x] 8. `t1b_bundle_books.txt` follows `t1b_books.txt` (the re-checker's patch); `gui-flow-check.py` requires,
      in every flow that fills the Scratchpad from a page and then expects result rows, `expect message ~ came
      from a page` and `mouse click @panel.button:Run` first (the old bundle flow fails the lint; self-test
      plants both cases).
- [x] 9. elan-default-check: `NO_PROXY` / `no_proxy` = `127.0.0.1,localhost,::1`.
- [x] 10. accept.sh: `skip` gives every wanted check that cannot run a `SKIPPED` row with the reason (the build
      failed; docs-bundle failed: no bundle of this tree), `verdict` counts skipped as not passed
      (`ACCEPT FAIL (9 of 10 checks not passed: 1 failed (docs-bundle), 8 skipped (...))`); `--selftest`.
- [x] 11. Load-bound flakes: test_b8 made robust; dmg-build diagnosed (notes for FX-BN below).
- [x] 12. Main (`52c59dee`, FX-THb) merged; rebuilt; every item's check re-run on the merged head (below). The
      merge brought `ConfigDir.sweepTemps` (FX-THb), a directory listing walk-check did not name: named (one level
      beside a settings file). The digests did not change with the merge (TH14 and TH15 pass unchanged).

## Item 11

**test_b8 `test_viewer_jump_back`** (failed in its shard, passed alone). The failing screen showed the message
`project: lake setup-file failed (1):` and no viewer message. Traced alone: that engine message appears about
0.4 s after the start, *after* `| blueprint` (which the test waited for) and before the engine's check
finishes. Under load it came later than the test's Blueprint: Open, replacing "Opening the blueprint viewer"
before the viewer's own "Blueprint viewer open" arrived; the test also gave that message 15 s while the viewer's
shell has been seen to take over 10 s to start. Now the test waits for the engine idle and the file checked
(`embedded ✓ … check: … ✓`) before the command, and gives the viewer's message 30 s, as it gives the viewer's
arguments file. Three runs alone: OK. Not reproduced under load.

**Notes for FX-BN: dmg-build "the window layout .DS_Store is missing" at load 19-30.** The failing case was
`tests/build/dmg_build_test.py` `wrong_icon_position`, the only case that rewrites `.DS_Store` on the read-write
copy (`moved_icon` runs `scripts/dmg-layout.py --volume <mount>`); every other planted case passed in the same
run, so the built image had its `.DS_Store`. After the rewrite, the detach and the conversion to UDZO, the
checked volume had no `.DS_Store` at all (no empty file, no temporary name). What can lose a just-written file
there: (1) `Mounted.__exit__` runs `hdiutil detach` and, when that fails (a busy volume is likely under load, e.g.
something still scanning the freshly written volume), `hdiutil detach -force` at once, with no retry, no pause and
no log of the first failure; (2) `dmg-layout.py`'s `write_file` opens with `O_TRUNC` and writes without
`fsync`, so the new contents (and the truncation) sit in the cache until the unmount flushes them; a forced
unmount of a non-journaled image volume can leave its catalogue inconsistent, and the next attach's repair can
drop the entry. `scripts/dmg-build.sh`'s own `detach` has the same fall-back (`detach -quiet || detach -force`).
Suggested: fsync the layout file (and `sync` the volume) before detaching; retry the plain detach a few times
with a short pause before forcing; print the first detach's error, so the next failure says which it was.

## Gate (light), on the merged head

- Build: `lake build --wfail` (889 jobs) and `--wfail ideil-test ideil-gui-test ideil-engine-test ideil-fuzz
  ideil-gui ideil-engine ideil-product ideil-gui-product` (1374 jobs): pass.
- Units (`IDEIL_TEST_UNITS`): GuiFeatures 82/0, FAFixes 20/0, LeanTests.SubPoint 85/0, R6B5aHit (hit digests)
  35/0, ServeHardening 31/0; `IDEIL_TH_ONLY=1` (TH14 digests) 229/0, `IDEIL_TH15_ONLY=1` 27/0. Before the merge:
  the whole th-provenance row as accept.sh runs it (`IDEIL_TH_FULL=1 IDEIL_TH_ONLY=1`, timing included, load
  4.9-5.8 while measured): 237/0, exit 0.
- pty: `test_b8` OK (three runs before the merge, one after).
- GUI, hidden: `gui-smoke --flow math_masks` PASS (before and after the merge); test bundle
  (`IDEIL_BOOKS_DIR=/tmp/lb2-books bash scripts/bundle-app.sh --flavour test --out /tmp/fx-acc-bundle`: docs-build
  PASS 511 pages, provenance PASS, `bundle-app: OK`), then `IDEIL_BUNDLE_APP=<it> tests/gui/t1b.sh <out>
  bundle-books`: `t1b: PASS (t1b_bundle_books:47/10s)`; `bundle-codesite`: `t1b: PASS (t1b_bundle_codesite:7/6s
  7/9s 7/5s)`.
- Engine suite, whole, once (gate slot): `engine tests: 456 passed, 0 failed` (load 4.9-12.2; before the merge).
- elan-default (gate slot), once before and once after the merge. After: `elan-default: FAIL (... qa=FAIL
  engine=ok)`; qa --quick's only failures are `feature-coverage` (FEATURES.md:197, 996 name a ThImport check
  FX-THb renamed) and `api` (seven API pages of FX-THb's modules not regenerated): documentation, expected red
  under rule 8. Every stage items 1-7 repair is ok (gui-1..4, gui-timing, unit, walk, gui-flows, engine; the 21
  serve checks pass with the network denied). The first run also failed `proofs` (this worktree's
  `proofs/.lake/packages/leantex` was missing and the denied network stopped its fetch, as it should: cloned
  from the main checkout at the pinned 856cb93b) and `api` (this package's `solidBg`: page regenerated).
- Static: style, brand, purity, layer, local_headers, walk-check (+ self-test), gui-flow-check (+ self-test),
  `accept.sh --selftest`, trust-suites-check, toolchain-suites-check: pass.

## Docs to write

- Guide, editor (cursor line): a theme that leaves `editor.currentLineBorder` unset draws no visible outline,
  also when it leaves the editor and line backgrounds unset (each edge takes the colour drawn under it).
- Architecture, UI core (themes): `ThemePalette.solidBg` resolves a `default` background to the palette's colour
  for decorations, since a decoration at `default` is painted in `chrome.borderLine`.
- FEATURES: the row that cites "GuiFeatures: theme: GUI draw log identical to Theme.gui's (U10a)" still
  resolves (the check's new name keeps that text as its prefix); a row for the outline at `default` could cite
  `GuiFeatures: theme: no cursor-line outline edge is left at default (every preset)`.
- Gates chapter / AGENT-RULES: `bash scripts/accept.sh --selftest`; a check that cannot run is a `SKIPPED` row
  and the last line reads `ACCEPT FAIL (N of M checks not passed: F failed (...), S skipped (...))`.
- Gates chapter: `scripts/gui-flow-check.py`'s new rule (a page's code in the Scratchpad: the refusal of Enter
  and the Run press before result rows).
- `scripts/elan-default-check.sh`: the network is denied except the loopback names (`NO_PROXY`).
