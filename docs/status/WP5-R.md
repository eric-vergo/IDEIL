# WP5-R status: final regression and close (round 5)

Branch `wt-r` (worktree `/Users/eric/Github/IDEIL-wt-r`), cut from main `382e964` (= F-3, fast-forwarded onto
main; main had been merged into `wt-f3` at `83083f7`). Model: Opus (no Sonnet subagent used). Machine: M2 Ultra,
2026-11-10 18:56–20:10 EST. GUI lock `/tmp/ideil-gui.lock` held for every GUI run (the suites 19:21–19:37 by
`/tmp/ideil-r/gui-suites.sh`, the journeys and the install check 19:37:32–19:48:18).

## Step 1: leftovers (time-boxed)

| Row | Result | Commit | Test |
|---|---|---|---|
| FINDINGS-3 V-4, second half: the stale hover pill after the window moved / resized under a still pointer (new row **QA8-321**) | **fixed**: `ideil_gui_mouse` (`c/ideil_gui_input.c`) notices a changed window frame with no motion (`ideil_gui_frame_changed`, `c/ideil_gui_inject.m`) and reads the real pointer (`ideil_gui_pointer_now`, `NSEvent.mouseLocation`): a motion at that point, or a marker word (kind 5, bit 24) when it is outside the window; `Mouse.takeLeft` → `Backend.pointerLeft` → the loop drops the hover point. Off under `IDEIL_GUI_SCRIPT` (the goldens keep the scripted pointer). New probe key `hover` | `7012369` | `F3Round5` "R V-4 …" (3 checks); a one-off scripted run before the script gate: probe `hover` 26 54 (Explorer item) → 701 413 (the real pointer) after a `resize` (`docs/qa/round6/r/r_hover_{before,after}.png`) |
| QA8-308 live-resize stretch | **skipped** (resists the time box): AppKit's live-resize tracking loop runs inside raylib's `PollInputEvents` in the `EndDrawing` of a Lean frame; drawing during the drag needs a re-entrant `present` from a GLFW refresh callback while the outer frame is unfinished, and raylib's `EndDrawing` would poll again inside the tracking loop. Needs a raylib frame split (draw without polling); a package of its own | — | BUGS.md R note |
| QA8-303 first click on an inactive window | **not verified**: an in-process press into an inactive instance skips the window server's click-to-activate path, so it would not test the row; a real check needs another app frontmost and a real click (global input, not used since the incident) | — | BUGS.md R note |

## Step 2: acceptance (worktree `7012369`; doc commits after it change no code)

| Check | Result |
|---|---|
| `lake build --wfail` + `ideil-test ideil-gui-test ideil-engine-test ideil-gui ideil-engine` | OK, no warnings (439 / 601 jobs) |
| `scripts/qa.sh` | **QA PASS (full, 499 s)**: unit 1076, gui stub 2310, engine-unit 303; purity PASS (28 of 28 C objects with `-Werror`), abbrev-sync, theme-sync ok; feature-coverage PASS (645 rows: 612 covered, 0 none, 33 n.a.; registry 140 commands, 128 menu entries, 95 keys, 14 config keys, 75 env vars); pty Ran 222, OK (skipped=4) |
| `tests/engine/run.sh` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **301 passed, 0 failed** |
| `scripts/home-leak-check.sh` × ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME ×3 |
| `scripts/mac-smoke.sh` | **MAC SMOKE PASS** (792 s): environment, build, TUI 3 s, native-test 20/20, rt-test IDENTICAL, **gui-smoke PASS (661.9 s, 154 shots, t1b flows incl. `t1b_web_noper`)**, **bundle-app --test OK**, lights-check PASS, bundle ships ideil-engine, **mathlib-check --reuse-preflight PASS** (embedded + external) |
| `scripts/mac-menu-check.sh` (on `dist/IDEIL.app` from the run above) | PASS (frontmost, sidebar, save, quit; 11 s) |
| `scripts/gui-regress.sh` | PASS (148 s): 7 goldens 0 px, idle CPU 20 ms in 10 s (0 %) |
| `scripts/purity-check.sh` | PASS (38 files under `c/`) |

No regression found; no flake in this run.

## Step 3: forks (`sbs` heads: verso `304b8561`, subverso `7202fb6`, verso-blueprint `9971dcf8`; unchanged)

Run on APFS clones under `/tmp/ideil-r/forks/` (the clones in `~/Github` were not touched).

| Repo | Check | Result |
|---|---|---|
| verso | `lake build` | first run: `staticWeb` failed reading `static-web/.DS_Store` (Finder files, untracked and ignored, also present in `~/Github/verso`: a `lake build` there fails the same way until they are deleted); after deleting the `.DS_Store` files in the clone: `DemoSite.Blog.Subprojects` failed once (`unknown module prefix 'Examples'`: three concurrent first builds of the `test-projects/website-examples` subproject); rerun: **Build completed successfully (838 jobs)** |
| verso | `lake test` | **766 passed, 0 failed, 0 errors** (+ driver tests 17/17) |
| subverso | `lake build` (v4.29.0-rc7) | Build completed successfully (55 jobs; compile-time `DeclSources` checks) |
| subverso | `lake exe subverso-tests` (full) | fails at its first step, pre-existing: dyld refuses the Lean 4.8.0 demo `subverso-extract-mod` ("__DATA_CONST segment missing SG_READ_ONLY flag", exit 134) |
| subverso | the harness without the demo sections (clone only) | exit 0: alts OK, async aux names OK, **Declaration sources OK** |
| verso-blueprint | `lake build`, `scripts/lean-low-priority lake test` | exit 0, exit 0 |
| verso-blueprint | `generate-test-blueprints.sh` + `validate-test-blueprints.sh` | panel regression OK; browser **6 failed, 92 passed, 94 skipped** = the pre-existing 6 (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment) |
| sites | `lake exe vbp build --verbose --reproducible` from `sbs` on APFS clones of `/tmp/rok5`, `/tmp/noper5` (started by IDEIL's background rebuild, step 4) | exit 0 ×2 each (manifests at VersoBlueprint `9971dcf8`, verso `304b8561`, subverso `7202fb62`) |

## Step 4: real-project journey (bundled `dist/IDEIL.app`, binary started directly)

Guards: pinned pid, keys through `mac-drive.sh` (pid-posted, `selftest` PASS), pointer presses in-process
(`IDEIL_GUI_INJECT`), Apple Event guard `c/ideil_aeguard.c` (no Apple Event attempted: empty log ×3), AX only to
read / set the pinned window's size; isolation env + `IDEIL_BLUEPRINT_CACHE`, `IDEIL_BLUEPRINT_TRACE`,
`IDEIL_WEB_TRACE=1`, `IDEIL_TRASH=off`; projects: APFS clones `/tmp/r-rok5`, `/tmp/r-noper5` (`lake build` no-op
first). Quit: in-process press on the red light (AppKit's close button). Shots `docs/qa/round6/r/`.

| Step | Rokicki | Noperthedron | Shot |
|---|---|---|---|
| open the folder, Cmd-P → file | `RokickiConstant/PartialSums.lean`: `supervised ✓`, 0 errors 0 warnings, outline from the engine (sections, theorems) | `Noperthedron/Cayley/Soundness/KSem.lean`: same | `r_rok_01_elaborated.png`, `r_noper_01_elaborated.png` |
| Blueprint ▸ Open, first (empty cache) | `check fresh (adopted) in 6 ms: 19 files, 19 read`; `show` +47 ms, `done` +338 ms | `adopted in 31 ms: 66 files`; `done` +314 ms | |
| close the tab, Blueprint ▸ Open again | `check fresh in 0 ms … 0 read`; `done` **+162 ms**; no `lake` / `vbp` child in 40 samples over 8 s | `fresh in 1 ms`; `done` **+166 ms** | `r_noper_02_blueprint.png` |
| page links (in-process taps) | sidebar chapter, section, hover previews | | `r_rok_02_blueprint_node.png` |
| Reveal in Blueprint (cursor on line 104, `sum_range_succ_mul_eq_sum_mul_sub`) | the node's page, Lemma 4.2.1 highlighted | | `r_rok_03_reveal.png` |
| node → source (`open in editor` of Theorem 4.2.2) | `jump lean:decl/abs_sum_range_mul_le_of_abs_sum_le` → PartialSums.lean Ln 112 | | `r_rok_04_node_to_source.png` |
| split (View ▸ Move Tab to Other Group), detach, dock | page left / Lean right; `detach 3` own window (◀ ▶ ⟳ Lean Dock); `dock 3` back as a tab | | `r_rok_05_split.png`, `r_rok_06_detached.png`, `r_rok_07_docked.png` |
| one chapter's prose edited on disk, Blueprint ▸ Open | `check stale [RokickiBlueprint.PartialSums] in 1 ms`; page at once with the banner; background `vbp build` **50.4 s** (2 pages changed); edit reverted: **26.8 s** (1 page) | `stale [Chapters.Prelims]`; **24.7 s** (3 pages); reverted: **18.0 s** (2 pages) | `r_rok_08_stale.png`, `r_rok_09_rebuilt.png`, `r_noper_03_rebuilt.png` |

Observations (not filed): a press on the decl preview's file path opens the GitHub source page in the tab (as on the
site); the web toolbar's back arrow took no in-process tap twice (the toolbar is IDEIL's chrome but has no named
target; a real click was not tried). The first Rokicki rebuild (50 s) included Lake re-checking the clone's moved
paths; the second is the representative one.

## Step 5: install

No user-launched IDEIL running. `bash scripts/bundle-app.sh --dmg --install` from the worktree build: `dist/IDEIL.app`
(366 MB), `dist/IDEIL-0.0.1-arm64.dmg` (113 MB), installed `/Applications/IDEIL.app` at 19:47:42 (replacing the
round-4 build of 2026-11-09 14:55; main binary sha256 `01f2cdc5…` → `c8cf27b3…`, identical to `dist/`; contains
R's `ideil_gui_pointer_now`). Version string `0.0.1` (the bundle records no commit; built from `wt-r` `e8dbcc7` =
code of `7012369`). Launched isolated on `tests/fixtures/ok.lean`: window, `supervised ✓`, `check: con-leche ✓`,
outline; quit by the in-process red-light press; no Apple Event attempted.

## Open

- QA8-308, QA8-303 (above); QA8-318 (< 10 % CPU) and QA8-319's remaining rows as F-3 left them.
- verso's `.DS_Store` files in `~/Github/verso` break its `lake build` (`staticWeb`); not deleted (Eric's clone).

## Step 7: fast gates on the final head (`9f2a748`, docs only after `7012369`)

| Check | Result |
|---|---|
| `scripts/qa.sh` | QA PASS (full, 495 s): unit 1076, gui stub 2310, engine-unit 303, pty Ran 222 OK (skipped=4) |
| `scripts/gui-regress.sh` (under the lock) | PASS: 7 goldens 0 px, idle CPU 20 ms in 10 s (0 %) |
