# WP6-M2 status: math renderer (KaTeX bitmaps in the GUI)

Branch `wt-m2` (worktree `/Users/eric/Github/IDEIL-wt-m2`), cut from main `f80be3f` (with M1 and A2); main
merged before the acceptance run (see the table). Decision: `docs/decisions/WP6-M2-renderer.md` (spike, design,
the overseer's four answers, deviations). Stub checks: `LeanTests/MathRendered.lean` (library `R6M2Tests`, run by
`ideil-gui-test`).

## Outcome

Typed LaTeX in Lean comments, docstrings, module docs, Verso roles and Markdown renders in place in the GUI as
KaTeX bitmaps (bundled KaTeX 0.19.1 in an offscreen `WKWebView`, cached by TeX / size / colour / scale); the
source returns when the caret enters the span; display math is a block of the bitmap's rows below the line; the
Markdown preview uses the same renderer. The TUI keeps M1's approximation. The setting stays **off** by
default (`IDEIL_MATH_PREVIEW=on` for a run; never saved).

## What is implemented

| Part | Where |
|---|---|
| Offscreen renderer: one `WKWebView` in no window, non-persistent store, the bundled page, batches of 16 (async script call after the fonts load, all snapshots at once), crop to ink, un-premultiply | `c/ideil_gui_math.m` (99 lines) |
| Keyed RGBA texture store (LRU, 64 MB / 2048), keyed draws (baseline-aligned inline, block), `lost` | `c/ideil_gui_imgmem.c` (88 lines); hooks: `ideil_gui_replay_images` → `ideil_gui_replay_mem`, `ideil_gui_mono_base` |
| KaTeX page (`ideilRender`, CSP: own files only) | `vendor/katex/page.html`; KaTeX files `vendor/katex/` |
| `ImageSrc = file | mem`, `ImageDraw.place / clip`; backend `mathAvailable / mathRender / mathPoll`; stub renderer (deterministic, `math render` / `image mem` log lines) | `Ideil/Term/Screen.lean`, `IdeilGui/Backend.lean`, `Raylib.lean`, `Stub.lean`, `Render.lean` via `drawImage` |
| Key, results, cells / rows | `Ideil/UI/MathImg.lean` |
| Requests, answers, hover, counts, `math:<i>` rects, Markdown look | `Ideil/UI/MathView.lean` |
| M1's hooks: `mathCells` (bitmap width), `mathBlockRows` (bitmap height), `mathBlockAt?`, failed spans revealed | `Ideil/UI/State.lean` (math blocks) |
| Drawing: blank cells + `image mem`, block images, error squiggle, `KaTeX:` block row, preview images | `Ideil/UI/View.lean` |
| Markdown preview: formulas taken out before parsing (marks), bitmaps / approximation, display paragraphs as blocks, re-render on arrival | `Ideil/UI/Markdown.lean`, `MarkdownState.lean`, `RunMarkdown.lean` |
| Hover over a formula (source; KaTeX's message) | `RunNav.navTick` |
| Up / down landing on a formula: the column of its source; Page Up / Down by rows; no abbreviation while typing TeX | `Ideil/UI/Reduce.lean` |
| `IDEIL_MATH_PREVIEW` run-only (not saved) | `App.lean`, `RunBounds.lean`, `RunCore.lean` |
| Loop: `mathAsk` before each present, `mathPoll` in `readInput`, `IDEIL_GUI_TRACE` frame lines | `IdeilGui/Loop.lean` (3 small additions) |
| Probes `math`, `hovertext`; targets `math:<i>` | `IdeilGui/Probe.lean`, `Ideil/UI/PxTargets.lean` |
| GUI scripts (mouse only + T1b assertions): `m2_math_mouse` (Doc.lean), `m2_markdown_mouse` (Notes.md + preview), `m2_verso_mouse` (Chapter.lean), `m2_error_mouse` (new fixture `Bad.lean`) in `gui-smoke.sh`; goldens `m2_golden_doc`, `m2_golden_preview` in `golden.sh` | `tests/gui/` |
| Bundle (`Contents/Resources/katex/`, checked by `--test`), PURITY rows, THIRD-PARTY (version, hashes), Credits, `vendor/README.md`, FEATURES rows | |

Deferred / not done: the scrollbar thumb in rows (needs a whole-document math scan; QA-1); math in engine
hovers and the infoview (plan: later); Verso block directives; a display block cut by the top of the preview
is not drawn (its rows stay blank until scrolled in); TeX typed in Verso document text (outside comments)
still triggers abbreviations (only comments / docstrings / Markdown are guarded).

## Acceptance (merged tree)

Run 2026-11-11 on `wt-m2` with main `d1cef57` (M1, A2, A1b) merged (`02faaa3`; keep-both in `Backend.lean`,
`Raylib.lean`, `bundle-app.sh`). **A3 had not merged when this ran**: the overseer merges A3 first and reruns,
or merges M2 and reruns after A3 (M2's web-view code is in new files only; no file A3 touches but
`gui-smoke.sh`, `FEATURES.md`, `PURITY.md` rows, keep-both).

| Check | Result |
|---|---|
| `lake build --wfail` (+ test executables) | ok, no warnings |
| `ideil-test` | unit: 1076 passed, 0 failed |
| `ideil-gui-test` | gui stub: 2496 passed, 0 failed (main 2320 + A1b + M1 → 2436 before M2; + 60 `R6M2Math`) |
| `ideil-engine-test` | 303 passed, 0 failed |
| `purity-check.sh` | PASS (30 of 30 C objects -Werror; `ideil_gui_math.m` 99 lines, `ideil_gui_imgmem.c` 88) |
| `home-leak-check.sh` × 3 executables | nothing written under HOME |
| `feature-coverage.sh` | PASS |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 223, OK (`101_math_tui` updated: Down onto the display-only line lands at Col 1, decision §2; the first qa run failed on exactly that line before the update) |
| `scripts/qa.sh` (full) | QA PASS (532 s), brand ok |
| `gui-smoke.sh` (GUI lock) | PASS, incl. `m1_math_mouse` (now with `IDEIL_KATEX=off`: the placeholder) and the four `m2_*_mouse` scripts |
| `gui-regress.sh` (GUI lock) | PASS; goldens 0 px diff, incl. the new `m2_golden_doc`, `m2_golden_preview` (two runs, both 0 px) |
| `bundle-app.sh --test` | OK; resources: `katex/` with its licence, Credits names KaTeX; KaTeX adds 600 KB |
| `mac-menu-check.sh` | PASS |
| `mac-smoke.sh` | MAC SMOKE PASS (incl. mathlib-check --reuse-preflight) |
| `tests/engine/run.sh` | not run (not an engine package) |

Setting off: every existing stub check, pty scenario (but the one M1 line above, which runs with the setting
on) and golden unchanged.

## Real input

| What | Result | Shot |
|---|---|---|
| Rokicki APFS copy `/tmp/m2-rok` (engine off), `RokickiConstant/Defs.lean`: Cmd-Home, a new line, typed `/-- The sum $\sum_{i=0}^n i^2$` (guarded `mac-drive.sh`, keys to the pinned pid) | source shown while the caret is in the span; `\sum` stayed TeX | `docs/qa/round7/m2/real_input_rokicki.png` (row 1) |
| typed ` of the first squares. -/` | rendered on caret exit (bitmap 18 ms after the request, warm) | row 2 |
| Home + 15 × Right (into the formula) | source back | row 3 |
| Down | rendered again | row 4 |
| The file's own module doc (`$$ρ = ∑_{k≥2} …$$`) | rendered as a block | (in the same session, `/tmp/m2/real/r1_typing.png`, first attempt) |

Scripted-GUI shots (looked at, iterated: baseline, size, colour, crop): `docs/qa/round7/m2/` —
`lean_docstring_dark.png`, `lean_docstring_light.png`, `lean_caret_in_dark.png`, `verso_dark.png`,
`verso_light.png`, `markdown_file_dark.png`, `markdown_file_light.png`, `markdown_preview_dark.png`,
`markdown_preview_light.png`, `error_hover_dark.png`, `source_hover_dark.png` (half size; the full-size
originals of a run are in the gui-drive output directory).

## Timings (M2 Ultra, Retina 2×)

| What | Measured |
|---|---|
| First render after launch (web process + page + fonts + 9 formulas of `Doc.lean`) | 717–732 ms from the first request to all 9 bitmaps (`IDEIL_MATH_TRACE`); the placeholder shows meanwhile |
| Warm render | 18 ms (one new formula, real input); 70–139 ms for 9 new formulas (theme change, two batches) |
| Cached frame | a known key is never asked again; a key the store still holds answers without rendering |
| Keystroke frame, stub (update + prepareFrame + requests + render + composition, 1200×800 pt, 2000 lines, 38 bitmaps drawn) | on 3.3–3.6 ms, off 2.7–3.4 ms (`R6M2Math` timing, 4 runs); targets (`PxTargets.lines`) on 1.6 ms, off 1.0 ms |
| Keystroke frame, real app (`IDEIL_GUI_TRACE`, 1440×900 pt, 44 formulas on screen, 50 keys typed; the time includes `EndDrawing`'s vsync wait) | **on: median 17.1 ms, p95 17.4 ms; off: median 17.1 ms, p95 17.4 ms** (every frame within one 60 Hz interval). Before the scissor fix: on 27.6 ms median (88 batch flushes) |
| M1's cell frame (unchanged) | `R6M1Math` off 1.2 ms, on 1.3 ms |

## Open notes

- Scrollbar thumb counts lines (decision §3).
- Offline: the page's CSP allows nothing remote; KaTeX's `trust` is off. Not verified with the network
  unplugged (the machine's network was not touched).
