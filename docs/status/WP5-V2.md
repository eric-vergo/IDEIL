# WP5-V2 status: Dark 2026 as the GUI default

Done on branch `wt-v2` (worktree `/Users/eric/Github/IDEIL-wt-v2`, cut from `1bc6af5`; main `e4a55b5` (B7) merged in `c597f38`).
Decision file: `docs/decisions/WP5-V2-dark-2026.md` (where every value came from, the deviations from
PLAN-5's table). Not merged, not pushed.

## What changed

- `scripts/gen-theme-vscode.py` → `Ideil/UI/ThemeVsCode.lean`: every colour from the installed VS Code
  1.145.2 (theme files, the colour registry in the workbench bundle, the git extension, the Lean 4
  grammar's scopes); `--check` (qa.sh stage `theme-sync`, SKIP without VS Code).
- 188 slots (114 new, at the end of their groups; new group Terminal); presets Dark 2026 (GUI default),
  Dark Modern, Light 2026, the terminal's Dark 2026 (truecolour default); Dark+, Dark (16 colours),
  Light+ draw exactly as before.
- GUI palette from the theme (`IdeilGui/Palette.lean`, `Backend.setPalette`, `ideil_gui_set_colors`):
  no colour constants left in `c/` or `IdeilGui/Raylib.lean`.
- Commands `themeDarkPlus`, `themeDarkModern`, `themeLight2026`; `resetThemeDark` is
  "Preferences: Dark 2026 Theme (Reset)"; View menu entries.
- `docs/THEMES.md` (the generated Dark 2026 table, unit-checked), `docs/FEATURES.md` rows (V2 and V1's
  `IDEIL_PX_CHROME`, `IDEIL_CODICONS`), `docs/PURITY.md`.

## Acceptance on the merged state (tails, 2026-11-10 02:00–03:22)

| Check | Result |
|---|---|
| `lake build --wfail` (+ test exes, `ideil-gui`, `ideil-features`) | Build completed successfully (381 / 506 jobs) |
| `bash scripts/qa.sh` | QA PASS (full, 527 s): unit 1074 passed 0 failed; gui stub 1875 passed 0 failed; engine-unit 303 passed; purity PASS; theme-sync OK; feature-coverage PASS (581 rows); pty Ran 215 tests, OK |
| `bash tests/engine/run.sh` | engine tests: 292 passed, 0 failed |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME, exit 0 ×3 |
| `bash scripts/gui-smoke.sh` | PASS |
| `bash scripts/gui-regress.sh` | PASS: qa6_a12 edge column 1332 px → 0; infoview_click ink 8749 → 0; v2_dark2026 editor-bg 1000‰, sidebar-bg 1000‰, status-band 886‰, keyword-ink 90‰, darkplus-keyword 0‰, palette-bg 941‰, palette-sel 856‰, panel-edge 64‰; idle-cpu 30 ms in 10 s (0 %) |
| `bash scripts/bundle-app.sh --test` | bundle-app: OK (worker PASS) |
| `bash scripts/mac-menu-check.sh` | PASS |
| `bash scripts/mac-smoke.sh` | MAC SMOKE PASS (its gui-smoke 1352 s, bundle-app, mathlib-check --reuse-preflight) |

Before the merge (`f4caaf6`): qa.sh all stages ok except feature-coverage (24 errors, all B7/B8 rows that main then fixed).

## Probe changes (`scripts/gui-regress.sh`)

- `qa6_a12`: the sidebar edge is `chrome.borderLine`, which in Dark 2026 is `#2A2B2C` (VS Code's `sideBar.border`) instead of Dark+'s `#474747`: the probe colour is now `42 43 44`; thresholds unchanged (1332 px before Ctrl-B, 0 after).
- `infoview_click`: unchanged (ink = pixels differing from the area's most common colour, theme-independent).
- New `v2_dark2026` block (`tests/gui/v2_dark2026_mouse.txt`, mouse-only, theme_sample.lean at 120×34, chrome on): `near` per mille on the editor background, sidebar, status band, line 6's `def` (keyword `#FF7B72` ink present, Dark+ `#569CD6` absent), palette rows `#202122`, the selected row `#297AA0`, the panel's `#3994BC` top edge.

## Shots (`docs/qa/round6/v2/`)

`before_darkplus_{editor,panel,palette}.png` / `after_dark2026_{editor,panel,palette}.png`: the same script and fixture. "Before" is Dark+ loaded from a `theme.conf` written from `ThemeSpec.darkPlusGui` (`IDEIL_THEME=/tmp/ideil-v2/darkplus.conf`): the unit checks pin that Dark+ draws exactly as the pre-V2 default did (same frame, same draw log, same palette).

## Notes / not done

- No screenshot of the real VS Code: driving the running VS Code was not allowed (it hosts the session). The values come from its installed files instead (decision file). V4 should take the reference shots; in particular the infoview colours (`infoview.*`) are not verified against the Lean infoview's CSS.
- No infoview in the reference shots (theme_sample.lean without a goal at the cursor). The goal colours stay checked by the unit and stub tests.
- Panel bodies still use the editor background, and panel / tab / activity-bar roles are not drawn yet: that is V3, and the slots exist (`panel.body`, `chrome.tab*`, `chrome.activity*`, …).
- GUI lock: I waited for other agents' locks (taken 01:18, then B7's acceptance until 02:10, then again until 02:26). I never removed a lock I did not take.
