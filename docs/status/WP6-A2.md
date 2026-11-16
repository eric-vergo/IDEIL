# WP6-A2 status: rebrand to IDEiL (round 6)

Branch `wt-a2` (worktree `/Users/eric/Github/IDEIL-wt-a2`), cut from main `189dced`. Spec: `docs/PLAN-6.md`
"A2 — Rebrand to IDEiL", with the overseer's decisions: rename the bundle executable, rebrand the current docs,
leave the historical documents, the logo script and the icon alone. Done by Opus alone (no Sonnet subagent: one
scripted sweep, reviewed by hand, was simpler than a delegated one).

## What changed

The sweep replaced the word `IDEIL` with `IDEiL` in every tracked text file except the historical documents and
`scripts/mac-icon.py`. It skipped `IDEIL_*` (another word), `IDEIL=`, `…Github/IDEIL` / `-Github-IDEIL` (the repository
directory and scratch paths), `IDEIL-wt…` and `IDEIL.icns` / `IDEIL.iconset`. Occurrences replaced (lines added with
the new name):

| Category | Files | Occurrences |
|---|---|---|
| Lean production (`Ideil`, `IdeilGui`, `IdeilNative`, `IdeilSys`, `Main`, `EngineMain`), 24 of them string literals: window title `name — IDEiL`, application menu `IDEiL` / About / Hide / Quit IDEiL, Welcome title and `productLine`, status bar `IDEiL  …`, `--help` / usage of `ideil` and `ideil-gui`, palette and key-reference titles, Viewer menu, toolchain and blueprint messages, the terminal's too-small message, the GUI title `IDEiL - <tab>` | 52 | 94 |
| C / Objective-C (file header comments; the elan dialog, the Open panel messages, the crash line `IDEiL crashed (details: …)`) | 37 | 53 |
| `mac/` (`Info.plist` `CFBundleName`, `CFBundleDisplayName`, `CFBundleExecutable`, copyright; `Credits.html`) | 2 | 5 |
| scripts (`bundle-app.sh`: `dist/IDEiL.app`, `Contents/MacOS/IDEiL`, `IDEiL-<version>-arm64.dmg`, `-volname IDEiL`, install `/Applications/IDEiL.app`; `mac-drive.sh`, `mac-menu-check.sh`, `mac-smoke.sh`, `mathlib-check.sh`, `preflight.sh`, `qa.sh`, `gen-theme-vscode.py` comments; incl. the new `brand-check.sh`) | 13 | 75 |
| `LeanTests` (expected titles, menus, status bar, welcome op) | 25 | 59 |
| GUI scripts and pty scenarios (`tests/gui`, `tests/scenarios`) | 29 | 80 |
| pty Python (`tests/pty`) | 15 | 31 |
| harness and fixtures (`tests/harness`, `tests/fixtures/web/hello.html`, …) | 8 | 12 |
| current docs (`HANDOFF`, `FEATURES`, `MAC-APP`, `QA-GUI`, `THEMES`, `PURITY`, `THIRD-PARTY`, `PLAN-6`) | 8 | 95 |
| other (`.gitattributes`, `.gitignore` comments, `vendor/patches/lean4lean.patch` comment line: still applies to a clean clone, checked) | 3 | 3 |

By hand:

- **Bundle executable** `Contents/MacOS/IDEIL` → `IDEiL` (`CFBundleExecutable`, `bundle-app.sh`, `Viewer.lean`'s
  fallback `/Applications/IDEiL.app/Contents/MacOS/IDEiL`). `scripts/mac-drive.sh` finds the process with a
  case-insensitive match (`tolower($3) ~ /(\/ideil-gui|ideil\.app\/contents\/macos\/ideil)$/`), so an app built
  before the rename is found too; `mac-drive.sh selftest` PASS.
- `CFBundleIconFile` is now `IDEIL.icns` (with the extension, so it names the unchanged file explicitly).
- Script-local shell variables `IDEIL=…` in `rt-test/run.sh` and `scripts/mathlib-check.sh` → `ideil_bin` (they
  were not environment variables); both scripts ran green inside `mac-smoke`.
- `LeanTests/SameFileRegressions.lean`: the breadcrumb test's path `/Users/eric/Github/IDEIL/…` → `/Users/eric/Github/proj/…`
  (the folder name is test data, not the brand).
- `docs/PLAN-6.md`: two lines put the old name in code spans; one line reflowed. `docs/HANDOFF.md`: clone line uses
  `~/Github/IDEIL` (the directory); a "Brand (A2)" paragraph in the round-6 section. `docs/QA-GUI.md`: the
  case-insensitive process match.

## Deliberately left

- `IDEIL_*` environment variables and the terminal's `IDEIL=1` (`Ideil/UI/App.lean`: `"IDEIL"` on the allow list).
- Binaries `ideil`, `ideil-gui`, `ideil-engine`; Lean namespaces and modules; `~/.config/ideil/`,
  `~/Library/Caches/ideil/`; bundle id `io.github.eric-vergo.ideil`; the repository directory; branch names.
- `mac/IDEIL.icns` (file name) and `scripts/mac-icon.py` (it still draws "IDEIL" in the icon): A1b's (the About
  panel shot shows the old icon with the old text).
- Historical documents: night logs, night reports 1–5, plans 1–5 and `docs/plan2-4/`, status and decision files of
  rounds 1–5, `docs/qa/round1-6/`, `docs/qa/final/`, `docs/qa/deps/`, `docs/research/`, and `docs/qa/BUGS.md` (as a
  whole file: its rows before QA9 are historical; QA9 rows must use IDEiL by convention, the gate does not see
  inside the file).
- `/Applications/IDEIL.app` not installed or touched (`ls /Applications | grep -i ideil` = `IDEIL.app`, the
  round-5 build); R installs. On this case-insensitive volume `bundle-app.sh --install` removes it and copies
  `IDEiL.app` in its place.

## Gate: `scripts/brand-check.sh`

Fails on the word `IDEIL` (case-sensitive) in tracked text files, except `IDEIL_*`, `IDEIL=`, `…Github/IDEIL`,
`-Github-IDEIL`, `IDEIL-wt…`, `IDEIL.icns` / `.iconset`; and on any other capitalisation of the word (`IDEil`,
`IdEiL`, `IDEIl`, …) except `ideil`; `Ideil` only as a Lean name (followed by `.` or `/`, in a code span or a
string, or on a `namespace` / `end` / `open` / `import` / `section` / `lean_lib` line). `scripts/brand-allow.txt`:
whole-file globs (historical documents, the gate, the icon script) and `glob @@ regex` entries (occurrences inside a
match are allowed: `PLAN-6` code spans / quotes, `App.lean`'s `"IDEIL"`), each with a reason. `--selftest` builds a
temporary repository with allowed cases (env vars, paths, worktrees, icon name, Lean names, an allow-listed file,
a line-allowed string, a binary, an untracked file) and 9 forbidden lines, and checks exactly those 9 are reported.
Wired into `scripts/qa.sh` as stages `brand-selftest` and `brand` (after `purity`). It caught two of A2's own
lines during the run (a comment in `mac-drive.sh`, a sentence in HANDOFF); both reworded.

## Acceptance (worktree head, 2026-11-10)

| Check | Result |
|---|---|
| `lake build --wfail` | PASS (439 jobs) |
| `bash scripts/qa.sh` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **QA PASS (full, 535 s)**: build, unit **1076/0**, gui stub **2310/0**, gui-test-home clean, purity PASS, brand-selftest PASS, brand PASS (1488 tracked files), engine-unit **303/0**, abbrev-sync, theme-sync, feature-coverage PASS, pty **222 tests OK** |
| `home-leak-check.sh` for `ideil-test`, `ideil-engine-test` (and `ideil-gui-test` in qa) | nothing written under HOME (all three) |
| `bash scripts/gui-smoke.sh` (lock) | PASS |
| `bash scripts/gui-regress.sh` (lock) | PASS after the goldens below (first run: FAIL on exactly those 5 goldens; idle-cpu 0 %) |
| `bash scripts/bundle-app.sh --test --dmg` (lock) | OK: resources, document, argv, worker PASS; `dist/IDEiL.app` 366 MB, `dist/IDEiL-0.0.1-arm64.dmg` 112 MB |
| `bash scripts/mac-menu-check.sh dist/IDEiL.app` (lock) | PASS: menus `Apple, IDEiL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`, frontmost, sidebar, save, quit (`IDEiL > Quit IDEiL`) |
| `bash scripts/mac-smoke.sh` (lock) | PASS: environment, build, TUI 3 s (status bar `IDEiL  …`), native-test 20/20, rt-test IDENTICAL, gui-smoke, bundle-app --test, lights-check, bundle ships ideil-engine, mathlib-check |
| `bash scripts/mac-drive.sh selftest` | PASS |
| `bash scripts/brand-check.sh` / `--selftest` | PASS / PASS |
| dmg volume | `hdiutil attach -nobrowse -readonly -mountpoint /tmp/a2-dmg`: Volume Name `IDEiL`, holding `IDEiL.app` (`Contents/MacOS/IDEiL`, `ideil-engine`; `CFBundleName` `IDEiL`, `CFBundleExecutable` `IDEiL`, id `io.github.eric-vergo.ideil`, icon `IDEIL.icns`); detached |
| `tests/engine/run.sh` | not run (not an engine package) |

## Goldens regenerated (two identical runs)

`tests/gui/golden.sh` run twice (`/tmp/a2-golden-r1`, `-r2`): all 7 shots pixel-identical between the runs; the 5
that differed from the goldens were copied from run 1 at their previous resolution, the other 2 unchanged; a third
run PASSES 7/7, and the final `gui-regress` too.

| Golden | Why it changed |
|---|---|
| `v3_0_empty.png` | the Welcome title reads "IDEiL" (101 px, the `i`; half-size golden as before) |
| `v3_3_problems.png` | status bar first item `IDEiL`: the narrower `i` shifts the items after it (3152 px) |
| `v3_4_palette.png` | the same status-bar shift + the palette placeholder `IDEiL commands (type to filter, Esc closes)` (4571 px) |
| `v3_5_tab_menu.png` | status-bar shift (3152 px) |
| `v3_6_find.png` | status-bar shift (3152 px) |

## Real input (bundled `dist/IDEiL.app`, isolated env, under the GUI lock, pinned pid, AX menu press only)

| Shot | What it shows |
|---|---|
| `docs/qa/round7/a2/about-panel.png` | IDEiL > About IDEiL: name **IDEiL**, credits "IDEiL — a Lean 4 IDE.", copyright "IDEiL: an IDE for Lean, in Lean."; the icon is still the old one (A1b) |
| `docs/qa/round7/a2/menu-bar.png` | the menu bar: Apple, **IDEiL**, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window |
| `docs/qa/round7/a2/window-title.png` | the window; status bar `IDEiL`. The unified title row shows the command centre (`ok.lean — work`), not the window title; System Events reports the window title `ok.lean — IDEiL` and the process name `IDEiL` |

The first launch for these shots quit itself (its `IDEIL_GUI_QUIT_MS`) while a stray `osascript` bounds query
hung; it was relaunched; nothing else ran. Every test instance was ended by `kill` of its own pid.

## Flakes

None seen: both `qa.sh` runs (the first FAILed only on `brand`, which caught a HANDOFF sentence of this package),
both gui runs, and the golden runs were consistent.

## Open

- A1b: rename `mac/IDEIL.icns` (then `CFBundleIconFile`, `bundle-app.sh` :13/:66-67, `.gitattributes`, `PURITY.md`,
  `MAC-APP.md`, `LeanTests/ImageViewer.lean`'s `IDEiL.ICNS` test name is data only) and drop `scripts/mac-icon.py`
  and the `.icns` exceptions from the gate / allow list.
- Every package merged after A2 must pass `brand-check.sh` (it runs in `qa.sh`); a branch cut before A2 that adds
  "IDEIL" prose will fail it after the merge.
- `docs/qa/BUGS.md` is allowed as a whole file; QA9 rows are not checked by the gate.
