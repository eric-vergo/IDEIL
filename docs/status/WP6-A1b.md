# WP6-A1b status: the chosen logo, applied (round 6)

Branch `wt-a1b` (worktree `/Users/eric/Github/IDEIL-wt-a1b`), cut from the merged tree `7ce13d1` (A2 merged,
not pushed). Spec: `docs/PLAN-6.md` "A1b". Eric's pick: `c-flip-gold-tuned` ("It should be a solid color", "the
deeper teal is great"). Design choices are in `docs/decisions/WP6-A1b-logo-applied.md`. Done by Opus alone, with
no Sonnet subagent.

## Commits

| Commit | What |
|---|---|
| `c2f7ea8` | **Brand gate green on the merged tree** (separate, cherry-pickable). `scripts/brand-allow.txt` gets two line entries with reasons: `docs/status/WP6-A2.md` and `docs/decisions/WP6-A1-logo.md` may name the old spelling inside code spans or quotes. All 14 lines it reported are of that kind: A2 describing what it removed, and Eric's quoted words in A1. The gate itself is unchanged. |
| `b357011` | The icon. `scripts/mac-icon.py` gains the final variant `ideil` (= `c-flip-gold-tuned`, pixel-identical at 1024 px) as the default variant and output. `--logo PNG [--size N]` writes the Welcome mark. The round-five `current` drawing (the only code that drew the old wordmark) is removed; the exploration variants stay. The icon file is renamed from upper case to `mac/IDEiL.icns` (two-step `git mv`) and regenerated, and `mac/logo.png` (256 px) is new. `CFBundleIconFile` is now `IDEiL.icns`. `bundle-app.sh` copies both files, and `--test` checks they exist and that the plist names the icon. `.gitattributes` and `PURITY.md` are updated. The gate now flags the old `.icns` / `.iconset` spelling: `brand-check.sh` lost that exception, and its self-test now expects it flagged (10 forbidden). The `mac-icon.py` whole-file allow entry is gone. `LeanTests/ImageViewer.lean` test data is renamed. |
| `ec6c769` | The Welcome mark. There is a new `ChromeOp.image path x y w h`, carried through `Backend.drawImagePx` / `logoPath`, the stub (`ui image …`), `IdeilGui.Raylib` (`rlPxImage`, `logoPath`: `IDEIL_LOGO`, else `Contents/Resources/logo.png`, else `mac/logo.png`), and in C op kind 9 in `c/ideil_gui_px.c` plus `ideil_gui_image_px` in `c/ideil_gui_image.c` (mipmapped once, trilinear). `UiMetrics.logo` is set by `Loop.uiMetricsOf`. `PxWelcome`: the 64-point mark left of the title, the title and subtitle 68 points right, no row moved. Also `LeanTests/WelcomeLogo.lean` (10 checks, library `R6A1bTests`), the `v3_0_empty` golden, the `IDEIL_LOGO` row in FEATURES, `HANDOFF` and `--help`, `MAC-APP.md` "What is inside", and the decision. |
| (this commit) | Status, night-log line, shots. |

## Goldens regenerated (two identical runs)

`tests/gui/golden.sh` was run twice (`/tmp/a1b-golden-r1`, `-r2`). Both FAILed only on `v3_0_empty` (4288 px,
3.4 ‰, identical between the runs: `cmp` equal), and the other 6 shots were at 0 px. `v3_0_empty` was copied from
run 1 at half size (`golden_cmp.py --half`). A third run and the final `gui-regress` PASS 7/7.

| Golden | Why it changed |
|---|---|
| `v3_0_empty.png` | The Welcome page's logo mark left of the title, and the title and subtitle moved 68 points right. Against the old golden: 4263 px differ, all inside the box (297,106)–(526,159) pt, the title block. |

## Acceptance (worktree head, 2026-11-11)

| Check | Result |
|---|---|
| `bash scripts/qa.sh` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **QA PASS (full, 549 s)**: build, unit **1076/0**, gui stub **2320/0** (+10 A1b), gui-test-home clean, purity PASS, brand-selftest PASS (10 forbidden), brand PASS (1512 tracked files), engine-unit **303/0**, abbrev-sync, theme-sync, feature-coverage PASS, pty **222 OK** |
| `lake build --wfail` (incl. `ideil-gui`, test executables) | PASS |
| `home-leak-check.sh` `ideil-test`, `ideil-engine-test` (+ `ideil-gui-test` in qa) | nothing written under HOME (all three) |
| `bash scripts/gui-smoke.sh` (lock) | PASS (incl. `welcome_mouse`: the scripted cells still hit their rows) |
| `bash scripts/gui-regress.sh` (lock) | PASS (golden 7/7, idle-cpu PASS) |
| `bash scripts/bundle-app.sh --test --dmg` (lock) | OK. resources PASS (codicon.ttf, Credits.html, **IDEiL.icns = CFBundleIconFile, logo.png**); document, argv, worker PASS; `dist/IDEiL.app` 366 MB, `dist/IDEiL-0.0.1-arm64.dmg` 113 MB |
| `bash scripts/mac-menu-check.sh dist/IDEiL.app` (lock) | PASS |
| `bash scripts/mac-smoke.sh` (lock) | MAC SMOKE PASS (environment, build, TUI 3 s, native-test 20/20, rt-test IDENTICAL, gui-smoke, bundle-app --test, lights-check, bundle ships ideil-engine, mathlib-check) |
| `bash scripts/mac-drive.sh selftest` | PASS |
| `bash scripts/purity-check.sh` | PASS (`c/ideil_gui_image.c` 78, `c/ideil_gui_px.c` 82, `c/ideil_gui.h` 72 lines; ledger rows updated) |
| `tests/engine/run.sh` | not run (not an engine package) |
| `/Applications` | not touched (no install) |

## Shots (`docs/qa/round7/a1b/`; untracked like every QA PNG, `.gitignore` `docs/qa/**/*.png`: in the worktree)

| Shot | What it shows |
|---|---|
| `about-panel.png` | Bundled `dist/IDEiL.app`, IDEiL > About IDEiL (AX menu press on the pinned pid, captured with `mac-drive.sh webshot`, the app's smaller window): the **new icon** (gold ⊢ on the navy/teal tile), IDEiL 0.0.1, the credits. AppKit's standard panel takes the bundle icon by itself; no code change. |
| `app-welcome.png` | The bundled app's window, started without a document: the Welcome tab with the mark left of "IDEiL" / "an IDE for Lean, in Lean", found in `Contents/Resources/logo.png`. |
| `welcome-2x-crop.png`, `welcome-1x-crop.png` | The golden run's Welcome page at 2× and with `IDEIL_GUI_SCALE=1` (1×): the mark is sharp at both scales (mip levels 1 and 2 of the 256 px picture). |
| `welcome-smoke-140x40.png` | `gui-smoke`'s `welcome_mouse_start` (140 × 40 cells, sidebar on). |
| `icon-dock-sizes.png` | The icns representations inside the built bundle (`iconutil -c iconset dist/IDEiL.app/Contents/Resources/IDEiL.icns`) at true size on light and dark backdrops: 16, 32 (1×), 16@2x, 32@2x, 128, 128@2x (= the 128-point Dock), 256@2x. |
| `icon-sips-256.png` | `sips -Z 256` of the bundled icns. |

The real shots ran under the GUI lock. The instance was started with `open -n --env …` (isolated config, recent,
theme, session, scratch history, blueprint cache and trash; `IDEIL_GUI_QUIT_MS=120000`). It was pinned by pid,
activated by pid, sent one AX menu press, and ended with `kill` of its pid. The Dock and Finder were not touched.
A QuickLook thumbnail (`qlmanage -t`) was tried, hung without writing anything, and was stopped (`pkill` of that one
`qlmanage` command line), so it was not used.

## Open

- **Mark position.** The brief said "above the title", the plan says "left of the title". I chose left so that no
  Welcome row moves: rows map to cells for the scripts and `W1Welcome`. If Eric wants it above, the rows would
  move about 80 points and `ScriptCells` / `welcome_mouse.txt` would need re-pinning (decision file).
- `ChromeOp.image` is a new constructor in `Ideil/Term/Screen.lean`. A3 or M1 branches that match `ChromeOp`
  exhaustively would need an arm after the merge (none in the tree today besides `drawChrome`).
- The merge with any branch that runs `gui-regress` needs this `v3_0_empty` golden. A branch that also changes the
  Welcome page must regenerate it.
- The plan's "docs logo for D1 (`manual/`) and `README.md`": the repository has no `README.md` and no `manual/` yet.
  `mac/logo.png` is the asset D1 can use.
- The welcome mark is drawn on the light theme too (same PNG, with its own shadow). Only the dark default was
  captured.
