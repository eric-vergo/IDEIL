# WP6-T0 status: test environment after the 2026-11-11 restart (test projects, 1x display)

2026-11-11, Opus agent (package T0+X1; no subagent used). Branch `wt-x1` (worktree
`/Users/eric/Github/IDEIL-wt-x1`), so one branch carries X1 and T0. Main `2536560` merged into `wt-x1`
(`e6a2cd6`, no conflicts: git merged the top of `scripts/qa.sh` and `scripts/mac-menu-check.sh` by itself).

## Outcome

- The three test projects are back, on the pins, built, with **25 MiB** received over the hotspot in all
  (interface counter, including this session's own traffic). No Mathlib clone, no olean download.
- The GUI suites are now display-independent: with `IDEIL_GUI_SCALE=2` (the default of the scripted launchers)
  a 1x display renders a 2x offscreen frame, and **all nine goldens compare at 0 px** on the 2560 x 1440 1x
  display. Before, `golden.sh` skipped and `gui-regress` passed without comparing, and one pixel probe passed by
  erroring. Decision: `docs/decisions/WP6-T0-display.md`.
- Acceptance: table in `docs/status/WP6-X1.md` (one run of each suite on this branch).

## Test projects

Recipe (now PLAN-6 "Test projects"): package checkouts APFS-cloned from Eric's
`/Users/eric/Github/Rokicki's Constant/.lake/packages` (read only; its git objects already held every 4.35.0
rev) and git-cloned from the forks; `.lake/packages` of `/tmp/rok5` cloned into the next two projects before
`lake update`; oleans from `~/.cache/mathlib` (`lake exe cache get`: "No files to download", 9030 files
decompressed). Every `lake` step ran under a byte guard (`netstat -ib -I en1`, kill above a limit). Logs and
the original lakefiles: `/tmp/t0/*.log`, `/tmp/t0/rok5-lakefile.toml.orig`, `/tmp/t0/noper5-lakefile.lean.orig`.

| Project | Head | Pins (manifest) | Local edits (never pushed) | Steps (received, time) |
|---|---|---|---|---|
| `/tmp/rok5` | `lean-4.35` `f160ed7` | Mathlib `56a00585` (v4.35.0), VersoBlueprint `9624b32a`, verso `bcdd9406`, subverso `7202fb62` | `lakefile.toml`: the three fork `[[require]]` tables in place of the upstream VersoBlueprint one; `BlueprintMain.lean`: `(sideBySide := true)`, `(sidebar? := …GitHub…)`; `blueprint/RokickiBlueprint.lean`: `{blueprint_work_queue}` | clone 12 KiB (`--reference` Eric's checkout, `--dissociate`); `lake update` 3.2 MiB, 100 s (incl. building `cache`); `lake build` 0.1 MiB, 19 s; `vbp build` 1.1 MiB, 187 s |
| `/tmp/noper5` | `3071cda`, submodules `Noperthedron` `0ec3d16`, `tools/verso-harness` `4c90b3e` | same four pins (+ tryAtEachStep `65c41061`, checkdecls `3d425859`) | `lakefile.lean`: the three fork `require`s before mathlib; `Main.lean`: `(sideBySide := true)`, `(sidebar? := …GitHub, Upstream…)`; `Contents.lean`: `{blueprint_work_queue}` | clone 0.4 MiB; submodules 18 MiB; `lake update` 0.3 MiB, 30 s; `lake build` 0.8 MiB, 109 s; `vbp build` 0.6 MiB, 78 s |
| `/tmp/ideil-preflight-mathlib` | (no git) | Mathlib `56a00585` via `leanprover-community/mathlib` @ `v4.35.0` | none (preflight.sh's three files, written by hand) | `lake update` 0.5 MiB, 22 s; `lake build` 4 s |

Both sites have `_out/site/html-multi` with `Ready-to-Prove/` and verso's `theme-toggle.js`. `preflight.sh`
itself was not run: besides the Mathlib project it runs the engine and pty suites from the main checkout,
which has no crash-dump guard.

## 1x display (2560 x 1440 at 1x, 120 Hz)

Measured on `wt-x1` before the change (`/tmp/t0/regress1.log`, `/tmp/t0/smoke1.log`):

| Suite | At 1x before T0 | After T0 |
|---|---|---|
| `tests/gui/golden.sh` | `golden: SKIP` (1440 px shots), exit 0; compared by hand: all fail, 6.5–15.5 ‰ (glyph antialiasing only, geometry identical) | 9 / 9 at **0 px** |
| `gui-regress.sh` `infoview_click` | probe rectangle outside the shot → Python `ValueError`, `[` error, **no FAIL** | 2x shots; a non-number is a FAIL |
| rest of `gui-regress.sh` (qa6_a12, v2_dark2026, idle-cpu) | PASS | PASS |
| `gui-smoke.sh` | PASS | PASS |

The change: `c/ideil_gui_scale.c` (new, 66 lines), call sites in `c/ideil_gui.c`, `_win.c`, `_px.c`,
`_image.c`, `_imgmem.c`, `_shape.c`, `_math.m`, `ideil_gui.h`; `IDEIL_GUI_SCALE=2` in `scripts/gui-drive.sh`,
`scripts/v3-shots.sh`, `tests/gui/golden.sh`; `golden.sh` fails on a non-2x shot; `gui-regress.sh` `isnum`.
PURITY row, FEATURES row (`IDEIL_GUI_SCALE`). No golden changed.

Found on the way: Lake's C object targets do not trace `c/ideil_gui.h`. After a header-only change the old
objects stay (the first 2x run had 1x cell heights). The two affected files got a comment edit so every
checkout recompiles them; the lakefile fix is left open (decision file).

## mac-smoke (F-1's left-over check)

Run on `wt-x1` (main + X1 + T0), not on the main checkout: same product code, and main's test scripts have no
crash-dump guard. **MAC SMOKE PASS** (878 s, 0 new dumps); `t1b_web_noper` (verso's theme toggle on the moved
site, F-1's open point) **PASS** with 20 expects, also run alone. `mac-menu-check.sh` failed twice: the menu bar
was not there 4 s after `open` (the save and quit steps later passed). The script now waits for the menu bar
(up to 20 s more) and prints the time: **PASS**, menu bar after 7.5 s. Why the start is slower than before was
not found (first launches after the restart, the rebuilt bundle, or the 1x display); worth a look if it grows.

## Open

- **`qa.sh` stage `theme-sync` fails** (environment, not this branch): the installed VS Code is now 1.146.0
  (`ThemeVsCode.lean` was generated from 1.145.2). Its minified bundle renamed the Color class (`et` → `nt`), and
  `scripts/gen-theme-vscode.py` hard-codes `et.white` and friends and the helper names `Mi`, `th`, `Sb`:
  `ValueError: unknown variable nt.white`. Porting the generator and regenerating against 1.146 can change
  theme colours (and so goldens). That needs its own package. Until then `VSCODE_APP` can point at a 1.145.2
  copy, if one exists.
- The lakefile header-trace fix above.
