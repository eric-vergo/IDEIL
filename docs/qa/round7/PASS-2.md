# QA pass QA-2 of round 6 (QA9-6): regression after the refactor, style and fix phases

Build: `5cb489e` (`wt-qa2` = main), bundle `dist/IDEiL.app` of the worktree (built by `accept.sh`'s docs-bundle step;
identity `0.0.1 (commit 5cb489e9da24, source 483b645f85dd, Lean 4.35.0, 2026-11-12)` in `--version` of `IDEiL`,
`ideil-engine`, the stamped `dist/ideil` and `Info.plist`; not installed). Comparison build: the QA-1 build `65eac3b`,
built in a temporary detached worktree (`lake build ideil-gui ideil ideil-engine`, 47 s). Date: 2026-11-12, 04:00–06:10.
Display: 2560 × 1440 at 1×. Network: the phone hotspot (nothing downloaded).

**The question: did anything user-visible change that was not meant to, and does everything still work on real
projects?** No unintended change was found: every deterministic state compared with the QA-1 build is pixel-identical
or differs only by a listed, intended change (38 states, below). The journeys on Rokicki, Noperthedron and the
4.34.1 project work. Fifteen findings (3 × P2, 7 × P3, 5 × P4), all but four pre-existing (the QA-1 build behaves the
same); none is a regression of B, C or F. Details: `FINDINGS-2.md`, rows in `docs/qa/BUGS.md` "Round 6: QA-2 (QA9-6)".

Method: scripted **background instances** of the bundled executable (`tools/qa2_run.sh`: the QA isolation settings, the
pixel chrome and git on, every stderr line stamped with ms since the launch, so `expect ok` lines time the steps;
`probe` / `expect` / `web` steps), APFS clones `/tmp/qa2/rok`, `/tmp/qa2/rok2` (scratch branch `qa2-scratch`),
`/tmp/qa2/noper`, `/tmp/qa2/oldtc`; **A/B** of both builds on the same files at the same paths (`tools/qa2_ab.sh`, 1×
frames: the QA-1 build has no 2× offscreen frame; `tests/gui/golden_cmp.py`, ±8 per channel); **real input** under the GUI
lock (`scripts/gui-lock.sh`) through `tools/q.sh` → guarded `scripts/mac-drive.sh` on the pinned pid (selftest PASS
first), presses / full screen / zoom in-process (`IDEIL_GUI_INJECT`); the terminal UI through the pty harness. Captures
`qa2/` (downscaled).

## Acceptance (`bash scripts/accept.sh`, worktree at `5cb489e`)

| check | result | seconds | summary |
|---|---|---|---|
| build | PASS | 81 | Build completed successfully (569 jobs). Build completed successfully (805 jobs). |
| qa | PASS | 272 | QA PASS (full, 272s): … unit=ok(retried) … gui-test=ok(retried) … purity=ok … style=ok doc-check=ok … layer=ok api=ok |
| pty | PASS | 164 | Ran 225 tests in 164.634s OK |
| engine | PASS | 318 | engine tests: 309 passed, 0 failed |
| docs-bundle | PASS | 285 | docs-build: PASS (359 pages, 80M, …) bundle-app: OK |
| gui-smoke | PASS | 227 | gui-smoke: PASS |
| gui-regress | PASS | 78 | golden: PASS gui-regress: PASS |
| mac-free | PASS | 143 | MAC SMOKE PASS |
| bundle-test | PASS | 47 | document: PASS … argv: PASS … worker: PASS |
| menu-check | PASS | 15 | mac-menu-check: PASS |
| mac-locked | PASS | 14 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | idle-cpu: ideil-gui used 20 ms of CPU in 10 s idle (0 %) |
| crashdump | PASS | 5 | crashdump-check: OK: 0 new crash dumps from this checkout (0 from elsewhere; 11 before) |

`accept: wall 515 s; GUI lock held 103 s, waited 0 s for it; IDEIL_TEST_JOBS=8` — `ACCEPT PASS (13 checks)`.
`unit` (1 of 1,073) and `gui-test` (1 of 2,997) failed under load and passed alone; which check failed is not
recoverable from the logs (QA9-615).

## Verdicts

| Area | Verdict |
|---|---|
| 1 Real-project journeys | pass, with pre-existing P2s QA9-601 (bad `lean-toolchain` freezes the app), QA9-603 (loose file, slow elan) and P3s 605–609 |
| 2 Comparison with QA-1 | pass: 38 states compared, 0 unexplained differences; every QA9-1xx, -2xx, -3xx row still fixed where checkable |
| 3 Intended changes | pass; the User Guide lacks three of them (QA9-614); one message names Ctrl- keys (QA9-611) |
| 4 Performance and resources | pass: no regression (table below) |
| 5 Robustness | pass with findings: 30 min TUI + 30 min GUI soak, no crash; one freeze found and reproduced (QA9-601); orphans (QA9-604); isolation leak (QA9-602); 0 new crash dumps |

## 1. Real-project journeys

Rokicki (`tools/qa2_rok_journey.txt`, `qa2_rok_journey2.txt`, `qa2_rok_blueprint.txt`; the project's supervised engine):

| # | check | verdict | evidence |
|---|---|---|---|
| 1.1 | open folder + `Defs.lean`, elaboration to clean (`supervised ✓` 4.5 s after launch, warm cache), outline (Go to Symbol → `rokickiDigit_eq_zero_iff` at 90:9) | pass | `qa2_r0`, `qa2_r1` (run logs) |
| 1.2 | goals at 93:5 (`⊢`, hypotheses), hover, go to definition (into Lean's `Tactics.lean`, `Mathlib`'s `Core.lean` read-only) and back (Go ▸ Back, Control-minus) | pass (goal layout: QA9-607) | `qa2/rok_goals.png` |
| 1.3 | find references (3 rows), completion (`Real.rokickiDigit_le_one` offered) | pass (highlight: QA9-605) | `qa2/rok_completion_refs.png` |
| 1.4 | edit → 2 errors, Problems panel, next / previous problem, 6 undos → 0 diagnostics, clean buffer | pass | probes |
| 1.5 | sorry tracker, quick open (`Chi4`), split / join, Light 2026, theme editor, Dark 2026 | pass | run shots |
| 1.6 | project search plain (1,352 hits), whole word (500), regex; Replace in Files with captures `oddPrime_(\w+)` → `oddPrime__$1` (478 in 16 files, confirm dialog, 9.5 s) | pass (row highlight: QA9-606) | `qa2/search_highlight_gap_1x.png` |
| 1.7 | git: commit of a changed file on the scratch branch (`Committed: 8fa7598 qa2 scratch commit`, in `git log`), Diff with HEAD (`Chi4.lean ⇄ HEAD`); a commit with nothing to commit | pass (toast: QA9-612) | `qa2/git_commit_failed_toast.png` |
| 1.8 | terminal panel (`echo qa2-$((40+2))` → `qa2-42`), Kill Shell, Markdown preview to the side, image tab (`a.png`) | pass | `qa2/markdown_terminal.png` |
| 1.9 | crash recovery: dirty buffer, `kill -9`, reopen, Restore from Recovery Copy (both lines back, dirty), Save | pass (copy kept: QA9-609; message: QA9-611) | run logs |
| 1.10 | worker killed (`kill -9` of `ideil-engine` mid-session): respawned silently, the next edit's error and its undo work | pass | run log `wk` |
| 1.11 | blueprint: open (stale clone: `rebuilding: all` then the site), a scripted `element.click()` on a `lean:decl` link from page script does **not** jump, the `web click` (a gesture) does (`Defs.lean`, `noncomputable def oddPrime …`), Reveal, dependency graph page | pass | run log `bp1` |
| 1.12 | a bad `lean-toolchain` (written by the soak), then Blueprint ▸ Open: the app freezes | **fail** (QA9-601, pre-existing) | `qa2/hang_bad_toolchain_sample.txt` |

Noperthedron (`tools/qa2_noper_journey.txt`, `qa2_noper_rebuild.txt`, `qa2_noper_saves*.txt`):

| # | check | verdict | evidence |
|---|---|---|---|
| 1.13 | Blueprint ▸ Open (fresh site: the page about 0.85 s after the menu item); Close Web View, open again: `fresh`, the page 0.40 s after it, no build | pass | stamped log |
| 1.14 | node → source (`lean:decl/Noperthedron.c1_norm_one` → `Exact.lean` 41:1), Reveal in Blueprint (back to `/The-Noperthedron/`), the toolbar's **Lean** (picker "Lean declarations on this page", QA9-202), back / forward, detach / dock, an external link (to the URL logger) | pass | `qa2_n0`…`n2` |
| 1.15 | edit a chapter (`Contents/Introduction.lean`) in the other group → save → resident rebuild → the open page reloads: **3.2 s** save-to-reload (2.0 s debounce + 1.5–1.6 s chapter build + ~0.2 s reload), builds 1.55 / 1.64 / 1.58 / 1.54 s (trace `build N ended`); the first edit after the session starts 25.7 s (Lake + session start, as documented) | pass | `qa2/noper_resident_reload.png`, `IDEIL_BLUEPRINT_TRACE` lines |
| 1.16 | a chapter edit with a Verso error (`_` left open): `stale […] (rebuild failed: …)`, banner "Blueprint rebuild failed (exit 1): this is the last good build", the next good edit builds | pass | probes |
| 1.17 | Help ▸ Documentation, an API page, an `ideil:source` link → `Buffer.lean` read-only from `Contents/Resources/src`; page-script navigations to `ideil:` / `lean:` do nothing; a link to `../../../../etc/hosts` is refused with a message | pass | run log `docs1` |

Other toolchain (`tests/fixtures/oldtc`, 4.34.1, external engine; `tools/qa2_oldtc_journey.txt`): engine label
`external ○ [v4.34.1]`, outline (Oldtc, Pair, Lemmas, pair_fst, helper, instance, example ×2), an error and its undo
(diagnostics 2 → 1, the fixture's own warning), hover / go to definition say `Not available with the external engine`
(the known round-7 gap). Pass.

Window: live resize (`a4_live_check.sh 20`, under the lock, 1×): 0 stretched of 56 (shrink 17 matching + 3 one step
apart, grow 20, zoom 8, full screen 8), 157 live frames all inside AppKit's live resize, 33.1 frames/s, mean 6.5 ms;
first click (`a3_firstclick_check.sh 10`): 20 of 20 acted with the window not key; full screen and green-button zoom
in-process: correct (`r7_fullscreen`, `r8_zoom`). Session restore (quit, relaunch on the folder, `IDEIL_SESSION`):
`b.py` / `e.lean | a.toml` in two groups restored. `open -n -a dist/IDEiL.app <folder> <three files>`: the folder and
three tabs (`qa2/real_open_folder_three_files.png`). `--version`: the identity line, the same in all three programs.

The watchdog (`tools/qa2_watchdog.txt`, supervised engine, `#eval loop 0` uncommented, then the line deleted): worker
replaced `worker restarted (previous elaboration did not stop)` 10.8 s after the deletion on a quiet machine, **14.2 s
with 72 busy processes** (load 32); the file then elaborates (`qa2/watchdog_loaded.png`). Pass.

Fast file switching (QA9-301, `tools/qa2_fastswitch.txt`: 40 Control-<digit> switches 0–250 ms apart among three files,
two with `import Lean`): 7 runs, every file clean at the end, no `enableInitializersExecution` error. In the GUI the
third importing file moves to the external engine (`IDEIL_EMBEDDED_MAX_IMPORTS`), so the embedded race itself is
covered by the pty scenario and the engine check that accept ran, not by these runs.

## 2. Comparison with QA-1

A/B on the same files at the same paths, engine off, math preview on, 1× frames (`tools/qa2_ab.sh`, scripts `tools/ab/`):

| case | states | result |
|---|---|---|
| `Doc.lean`: top, Page Down, split, Light 2026, find bar, replace row, palette | 7 | 0 px each |
| `Bad.lean` (KaTeX errors); `Chapter.lean` (Verso) | 2 | 0 px; Chapter 769 px = QA9-115 (the space moved after the formula), intended (`qa2/ab_chapter_*.png`) |
| `Notes.md`, preview to the side | 2 | 0 px |
| empty window dark, light; theme editor | 3 | 0 px; theme editor 138 px = QA9-203 (gutter codicon), intended (`qa2/ab_theme_editor_*.png`) |
| Rokicki (engine off): open, Find in Files ×2 queries, Problems, Go to File | 8 | 0 px |
| Noperthedron site: home, chapter, split | 3 | home 134 px = the dimmed **Lean** button on a page without declarations (QA9-202); split 13,766 px = the pixel toolbar in a split (QA9-110), both intended (`qa2/ab_lean_button_*`, `qa2/ab_noper_split_*`) |
| Rokicki journey with the engine (13 shots, the same probe sequence: cursor positions, goals, hover text, definitions, references, diagnostics, tabs) | 13 | probe lines identical; 10 shots 0–1 px; theme editor 138 px (QA9-203); the first two differ only because the math preview is now on by default (the QA-1 build shows the module doc's `$$…$$` source), intended |

38 states (+ the probe sequence). **Unexplained differences: none.** The QA-1 captures in `qa1/` were read beside
these: every visible difference is one of the F-1 / F-2 fixes or the default math preview. The terminal: the find /
replace / project-search driver (`tools/tui_find.py`) prints the same rows and counts as QA-1's (the status bar line
now included by the harness's text; the screens of both builds are identical, checked directly); `tui_math.py abbrev
approx`: every form stays as typed (QA9-101), the approximations are QA9-106's fixed ones.

QA-1 rows re-checked: 101 (typed TeX in docstring / `$$` / `\(…\)` in the Rokicki file, GUI; TUI driver) fixed;
102 (Cmd-Shift-F over a focused Noperthedron page takes typing, Esc closes, Cmd-P opens: real input,
`qa2/real_prompt_over_page.png`) fixed; 103 (`h((x))`⏎ `y))`⏎ `z}}`⏎ by pid-posted keys: right,
`qa2/real_doubled_shift_enter.png`) fixed; 104 (regex typed with `.*` on stays as typed) fixed; 106 fixed (TUI);
107 (we are at 1×: inline fractions keep the Unicode fallback) fixed; 108, 105, 109, 111, 112: their tests pass in
accept (not re-observed); 110, 115 fixed (A/B); 113 (dmg) not re-run; 114 (qa stage `menu-check-guard`) fixed; 116
(`open -a` folder + files) fixed. F-2: 201 (keys; scripted and real, §3) fixed, 202 fixed, 203 fixed, 204 fixed (§1.11,
§1.17), 205 (flakes: accept passed with two retries, QA9-615), 206 (launch below), 207 (Option-1 types `¡`, real
input) fixed, 208 (a4 check at 1×) fixed. F-3: 301 §1, 302 §1 (loaded), 303, 304–315: their tests pass in accept; 313
(offline sites: `t1b_web_noper` asserts no remote request) fixed. F-4: no user-visible rows.

## 3. Intended behaviour changes

| change | verdict | evidence |
|---|---|---|
| Toggle Line Comment per language (B2 Q8): `#` in TOML / Python / shell / YAML, `--` in Lean, toggled back; JSON, Markdown, plain text unchanged with `Toggle Line Comment: <Language> files have no line comments` | pass; in the User Guide | `tools/qa2_intended.txt` |
| Markdown preview links percent-decoded (Q6): `my%20file.md`, `caf%C3%A9.md`, `a%23b.md`, `sub%2Fx.md` open the files; `target.md#sec` opens `target.md`; `100%.md` (malformed escape) kept as written and opened | pass; **not in the User Guide** (QA9-614) | same |
| VS Code Mac key table (F-2): Option-Left / Right by word, Cmd-Left / Right line start / end, Option-Backspace word, Cmd-Backspace to line start, Option-Down move line, Cmd-Up file top, Control-minus / Control-Shift-minus back / forward, Cmd-/ comment (scripted); Control-1 / Control-2 switch tabs, Option-1 types `¡`, Cmd-Left (real input) | pass | `qa2/real_control2_tab.png`, `qa2/real_option1_types_char.png` |
| F-5 (parallel, `../IDEIL-wt-f5`) is changing more keys: this build still has QA9-505's keys (Cmd-O Go Back, Cmd-G Go to Line, Cmd-E Next Problem, …); not judged here | — | — |
| math preview on by default | pass (A/B: the QA-1 build shows source, this build renders); in the User Guide ("The preview is on by default") | §2 |
| Control-1..9 switch tabs | pass (Control-9 = the ninth tab, as VS Code; Control-0 not tried); in the User Guide | §3 rows above |
| `lean:` / `ideil:` links only on a real click and only inside allowed roots | pass (scripted navigations ignored, `web click` jumps, out-of-root link refused with a message); Blueprint chapter silent (QA9-614) | §1.11, §1.17 |
| settings files written atomically (Q5): 60 rounds of SIGKILL / SIGTERM at random moments while the palette history was rewritten: 0 cut files, 0 leftover `.tmp`, session files whole | pass (low power: only `commands` is written mid-session, QA9-608) | `tools/qa2_atomic.sh` |
| extra declaration forms in Search / Sorries / Outline (Q2) | covered by `R6B2Helpers` in accept; not re-observed | — |

## 4. Performance and resources (this build vs the QA-1 build, measured the same way here)

| measure | QA-1 (PASS-1 / measured now on `65eac3b`) | this build |
|---|---|---|
| keystroke frame (`IDEIL_GUI_TRACE` frame lines, 840-line math file, 40 keys + 10 Backspaces, 1×, engine off) | PASS-1: 17.06 ms on / 17.15 off; now: median 16.84 / p95 17.27 on, 16.80 / 17.20 off | median 17.02 / p95 17.46 on, 16.96 / 17.38 off (every frame within one 60 Hz interval) |
| stub keystroke frame (`R6M2` in gui-test) | — | off 2.9 ms, on 3.6 ms (38 bitmaps) |
| idle CPU, editor (Rokicki `Defs.lean`, 20 s after 40 s) | 50 ms / 20 s (0.25 %) | 50 ms / 20 s (0.25 %) |
| idle CPU, infoview with goals | 70 ms / 20 s (0.35 %) | 60 ms / 20 s (0.30 %) |
| idle CPU, web tab (Noperthedron site) | 240 ms / 20 s (1.20 %); QA-3: 2.2 % | 290 ms / 20 s (1.45 %) |
| 40k-line file while elaborating (A3's recipe, 5,000 sections), 20 s from 15 s | PASS-1: 6.5 / 5.1 % external, 6.5 % supervised; now: 6.00 / 5.80 % external, 6.00 / 5.85 % supervised | 5.50 / 6.55 % external, 5.55 / 5.60 % supervised |
| memory, hour-equivalent session (200 opens / closes, 50 blueprint reloads, 500 formulas, `tools/qa2_mem_session.txt`) | 193 → 233 (opens) → 237 (reloads) → 250 MB (formulas) | 122 → 207 (opens) → 217 (reloads) → 232 MB (formulas): flat over the 200 opens, no leak pattern |
| TUI soak RSS (5 min each, 18k keys) | — | 65 → 112–115 MB per run (undo history), no exit |
| GUI soak RSS (5 min each) | — | 220–245 → 260–330 MB per run |
| launch, main → first frame (background, a project file) | ~0.61 s process total | 0.26 s main → first frame, 0.65 s process total; +2 s where elan's lookup is slow (F-2's bound: 2.6 s total in a folder without `lean-toolchain`) |
| bundle size | 366 MB (A1b, the QA-1 era) | 450 MB (`MacOS/` 366 MB, `Resources/` 84 MB: the manual and the source, D4), intended |
| live resize | QA-1: 0 stretched of 48 | 0 stretched of 56, 33 frames/s |

## 5. Robustness

- **TUI soak**: `tests/harness/monkey.mjs`, seeds 11 22 33 44 55 66, 300 s each, on `RokickiConstant/PartialSums.lean`
  of the Rokicki copy (project engine, isolation env): 107,973 keystrokes, 0 exits, 0 failed checks.
- **GUI soak**: `tools/qa2_gui_monkey.py`, seeds 101 202 303 404 505 606, 300 s each (keys incl. Cmd / Option / Control
  chords, typed Lean / TeX, presses, drags, wheels, 45 menu items, resizes; a frame check every 40 steps), on the
  Rokicki copy with the engine, `IDEIL_SHELL=/bin/cat`: five seeds ran to the end with every check passing; **seed 606
  froze** (QA9-601: it had typed into `lean-toolchain` and saved, then Blueprint ▸ Open); reproduced on a clean copy and
  on the QA-1 build. The soak also left `<Welcome>` / `<Color Theme>` files (QA9-610, not reproduced) and may have
  saved the theme to the owner's `~/.config/ideil/theme.conf` (QA9-602; the later checks ran with `HOME` redirected).
- **Stray files**: under `HOME` since the session marker: `~/.config/ideil/theme.conf` (QA9-602, written 05:49:57 by
  this pass's theme-save check), `~/.elan/known-projects` (elan's own record of the test folders); nothing in
  `~/Library/WebKit`, `~/Library/Caches` or `HTTPStorages` for IDEiL's bundle ids; in `$TMPDIR` the per-pid files of
  QA9-613; nothing else outside `/tmp/qa2`.
- **Orphans**: QA9-604 (12 `lean --print-prefix`, one worker; killed by QA after recording).
- **Crash dumps**: `scripts/crashdump-check.sh compare` over the whole pass: 0 new from this checkout (1 foreign, a
  verso test runner of another agent); `~/Library/Logs/DiagnosticReports`: no new IDEiL or `lean` report (two foreign).

## Not tested (and why)

- Physical keyboard and pointer (agents may not): first click with another app frontmost, the window edge drag, real
  pointer clicks inside a WKWebView page (`lean:` / `ideil:` links were clicked by the page API, which counts as a
  gesture), the menu bar's ⌃- glyph for Go ▸ Back (not read by AX here), Control-minus by real input (`mac-drive.sh`
  has no key code for `minus` with modifiers).
- The dmg (QA9-113): `bundle-app.sh --dmg` not re-run.
- A second display; Retina (this display is 1×; 2× was seen only in offscreen frames).
- Find references / rename across files on the external engine (round-7 gap); rename on Rokicki (not run).
- Q2's declaration forms in the app (unit-tested only).
- QA9-301's embedded race in the GUI (the GUI moves the third file to the external engine).
- The `open`-launch menu-bar time (F-2's measure) was not re-measured; the direct launch was.

## For the owner

1. `~/.config/ideil/theme.conf` was written by this pass at 05:49:57 (QA9-602), possibly also by the soak before; QA did
   not touch it afterwards. Keep or delete it.
2. The hand checks still open from QA-1 / F-2 / D4: first click from another app, a physical window drag at 1×,
   `f (g x))` + Return on the physical keyboard, a real click on a `lean:` / `ideil:source` link, Go ▸ Back showing ⌃-.
3. QA9-603 and F-2's open question: pin elan's default toolchain (`elan default leanprover/lean4:v4.35.0`) on this Mac,
   or have loose files use the app's own Lean.

Tools (`docs/qa/round7/tools/`): `qa2_run.sh`, `qa2_openurl.sh`, `qa2_ab.sh` with `ab/`, `qa2_atomic.sh` +
`qa2_atomic.txt`, `qa2_cpu.sh`, `qa2_mem.sh` + `qa2_mem_session.txt`, `qa2_gui_monkey.py`, the journey and check scripts
`qa2_*.txt`.
