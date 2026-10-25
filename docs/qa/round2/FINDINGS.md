# QA round 2 findings (WP-13)

Build: worktree of `claude/ideil-research-scope-az6yia` at 82b7674 (WP-11 merged) plus the
WP-13 fixes, macOS 26 (Apple Silicon), Lean 4.35.0. Driven through `tests/harness` (`H` =
`node tests/harness/cli.mjs`, xterm.js oracle + Chromium screenshots) and `tests/pty`
(pexpect + pyte). Text dumps are in `shots/*.txt` (committed); the matching `shots/*.png` are
git-ignored like round 1's. Bugs are in `docs/qa/BUGS.md` (rows QA2-01 … QA2-10), usability in
`USABILITY.md`. Tools: `tools/latency2.mjs` (latency table), `tools/churn_rss.py`
(constant-size RSS probe), and `tests/harness/monkey.mjs` (now also prints `docLines` and a
`lastThird` RSS summary, and writes the series with `--rss-log`).

## 1. Suites and scenarios

Final `scripts/qa.sh` (full) after all fixes, every scenario and pty test:

| # | file / class | test | result | notes |
|---|---|---|---|---|
| 1 | test_crash.CrashTest | clean_buffer_writes_no_recovery | pass |  |
| 2 | test_crash.CrashTest | embedded_stack_overflow_recovers | pass | WP-13 assertion added |
| 3 | test_crash.CrashTest | eval_guard_uses_external | pass |  |
| 4 | test_crash.CrashTest | line_guard_uses_external | pass |  |
| 5 | test_crash.CrashTest | runaway_eval_stopped_by_restart | pass |  |
| 6 | test_crash.CrashTest | sighup_restores_tty_and_recovers | pass |  |
| 7 | test_crash.CrashTest | sigterm_restores_tty_and_recovers | pass |  |
| 8 | test_editor.EditorTest | big_file_navigation | pass |  |
| 9 | test_editor.EditorTest | dirty_quit_confirm | pass |  |
| 10 | test_editor.EditorTest | goals_pane_and_paste | pass |  |
| 11 | test_editor.EditorTest | help_overlay | pass |  |
| 12 | test_editor.EditorTest | new_file_type_save_reopen | pass |  |
| 13 | test_editor.EditorTest | resize_and_redraw | pass |  |
| 14 | test_editor.EditorTest | undo_redo | pass |  |
| 15 | test_engine_ui.EmbeddedEngineUI | ctrl_r_restart | pass |  |
| 16 | test_engine_ui.EmbeddedEngineUI | goals_pane | pass |  |
| 17 | test_engine_ui.EmbeddedEngineUI | line_shift_keeps_marker | pass |  |
| 18 | test_engine_ui.EmbeddedEngineUI | responsive_while_busy | pass |  |
| 19 | test_engine_ui.EmbeddedEngineUI | save_marks_check_pending | pass |  |
| 20 | test_engine_ui.EmbeddedEngineUI | type_error_then_fix | pass | WP-13: ignores the F1 hint |
| 21 | test_engine_ui.EmbeddedEngineUI | unsolved_goals_typed | pass |  |
| 22 | test_engine_ui.ExternalEngineUI | ctrl_r_restart | pass |  |
| 23 | test_engine_ui.ExternalEngineUI | goals_pane | pass |  |
| 24 | test_engine_ui.ExternalEngineUI | kill_server_recovers | pass |  |
| 25 | test_engine_ui.ExternalEngineUI | line_shift_keeps_marker | pass |  |
| 26 | test_engine_ui.ExternalEngineUI | responsive_while_busy | pass |  |
| 27 | test_engine_ui.ExternalEngineUI | save_marks_check_pending | pass |  |
| 28 | test_engine_ui.ExternalEngineUI | type_error_then_fix | pass | WP-13: ignores the F1 hint |
| 29 | test_engine_ui.ExternalEngineUI | unsolved_goals_typed | pass |  |
| 30 | test_interp.InterpUI | interp_line | pass |  |
| 31 | test_interp.InterpUI | interp_off | pass |  |
| 32 | test_interp.InterpUI | unsupported_degrades_silently | pass |  |
| 33 | test_kernel.KernelUI | kernel_external | pass |  |
| 34 | test_kernel.KernelUI | kernel_flag | pass |  |
| 35 | test_kernel.KernelUI | kernel_lean4lean | pass |  |
| 36 | test_kernel.KernelUI | kernel_skip | pass |  |
| 37 | test_kernel.KernelUI | save_ok_verified | pass |  |
| 38 | test_kernel.KernelUI | save_sorry_declined | pass |  |
| 39 | test_project.TestProject_embedded | build_error_in_other_file | pass |  |
| 40 | test_project.TestProject_embedded | build_streams_and_jumps | pass |  |
| 41 | test_project.TestProject_embedded | foreign_toolchain_shown | pass |  |
| 42 | test_project.TestProject_embedded | imports_resolve_and_goals | pass |  |
| 43 | test_project.TestProject_embedded | kernel_check_in_project | pass |  |
| 44 | test_project.TestProject_embedded | not_a_project | pass |  |
| 45 | test_project.TestProject_embedded | unbuilt_project | pass |  |
| 46 | test_project.TestProject_external | build_error_in_other_file | pass |  |
| 47 | test_project.TestProject_external | build_streams_and_jumps | pass |  |
| 48 | test_project.TestProject_external | foreign_toolchain_shown | pass |  |
| 49 | test_project.TestProject_external | imports_resolve_and_goals | pass |  |
| 50 | test_project.TestProject_external | kernel_check_in_project | pass |  |
| 51 | test_project.TestProject_external | not_a_project | pass |  |
| 52 | test_project.TestProject_external | unbuilt_project | pass |  |
| 53 | test_qa2.QA2Test | shrink_grow_one_tick_repaints | pass | new in WP-13 |
| 54 | test_qa2.QA2Test | stderr_log_per_process | pass | new in WP-13 |
| 55 | test_qa2.QA2Test | stderr_log_removed_after_sigterm | pass | new in WP-13 |
| 56 | test_scenarios.ScenarioInventory | scenarios_present | pass |  |
| 57 | test_scenarios.ScenarioTest | 01_open_type_save | pass |  |
| 58 | test_scenarios.ScenarioTest | 02_undo_redo | pass |  |
| 59 | test_scenarios.ScenarioTest | 03_big5k_navigation | pass |  |
| 60 | test_scenarios.ScenarioTest | 04_help_overlay | pass |  |
| 61 | test_scenarios.ScenarioTest | 05_goals_pane | pass |  |
| 62 | test_scenarios.ScenarioTest | 06_paste | pass |  |
| 63 | test_scenarios.ScenarioTest | 07_dirty_quit | pass |  |
| 64 | test_scenarios.ScenarioTest | 08_resize | pass |  |
| 65 | test_scenarios.ScenarioTest | 09_message_wrap | pass |  |
| 66 | test_scenarios.ScenarioTest | QA1_01_embedded_stack_overflow_survives | pass |  |
| 67 | test_scenarios.ScenarioTest | QA1_04_crlf_edit_end_of_line | pass |  |
| 68 | test_scenarios.ScenarioTest | QA1_05_external_worker_crash_reported | pass |  |
| 69 | test_scenarios.ScenarioTest | QA1_07_external_change_not_overwritten | pass |  |
| 70 | test_scenarios.ScenarioTest | QA1_08_statusbar_labels_visible | pass |  |
| 71 | test_scenarios.ScenarioTest | QA1_11_hscroll_reset_on_grow | pass |  |
| 72 | test_scenarios.ScenarioTest | QA1_14_open_invalid_utf8_or_dir | pass | see QA2-02 |
| 73 | test_scenarios.ScenarioTest | QA1_15_goals_narrow_feedback | pass |  |
| 74 | test_scenarios.ScenarioTest | QA1_16_redo_cursor_position | pass |  |
| 75 | test_scenarios.ScenarioTest | QA1_17_help_small_terminal | pass |  |
| 76 | test_scenarios.ScenarioTest | QA1_18_empty_file_roundtrip | pass |  |
| 77 | test_scenarios.ScenarioTest | QA2_01_check_verdict_fits_status_bar | pass | new in WP-13 |
| 78 | test_scenarios.ScenarioTest | QA2_02_unreadable_in_lake_workspace | pass | new in WP-13 |
| 79 | test_scenarios.ScenarioTest | QA2_03_f1_hint_when_bar_full | pass | new in WP-13 |
| 80 | test_stress.StressTest | big50k_open_and_navigate | pass |  |
| 81 | test_stress.StressTest | monkey_rss_bounded | pass |  |
| 82 | test_stress.StressTest | paste_10k_chars | pass |  |
| 83 | test_stress.StressTest | resize_storm | pass |  |

83 pty tests (scenarios included), 83 pass, 0 fail, none reopened. Log tail: `Ran 83 tests in 190.261s` / `OK`.

Tests added in WP-13: `scenarios/QA2-01_check_verdict_fits_status_bar`,
`QA2-02_unreadable_in_lake_workspace`, `QA2-03_f1_hint_when_bar_full`; `test_qa2.py`
(QA1-12 one-tick shrink/grow, per-process stderr log on quit and on SIGTERM); one assertion in
`test_crash.test_embedded_stack_overflow_recovers` (the crash notice names the per-process
log); unit checks `compact check label`, `declined verdict replaces Saved`, `undo line budget`.
`test_engine_ui.test_type_error_then_fix` now ignores the dim `F1 help` hint on the message row.

## 2. Round-1 regression by hand (harness, current binary)

| Bug | Repro re-run | Result | Evidence |
|---|---|---|---|
| QA1-01 | `deep_recursion.lean`, `--engine embedded`, guard default / `IDEIL_EVAL_GUARD=off` | confirmed fixed: guarded → `external ✗`, "Lean worker crashed … (Ctrl-R restarts)", app alive. Unguarded → `IDEIL crashed (details: …ideil-stderr-<pid>.log)`, `EXIT=134`, tty back to `icanon echo` (by design: the abort cannot be caught) | `r2_qa101_guarded`, `r2_qa101_unguarded`, `r2_fix_crash_log` |
| QA1-02 | not run (13 GB, as instructed) | partial as documented; the 10k-line guard works: `10001 lines > IDEIL_EMBEDDED_MAX_LINES=10000: using the external engine` | `r2_guard_10k` |
| QA1-03 | SIGTERM / SIGHUP / SIGABRT while dirty | confirmed fixed: screen restored, `.ideil-recover` written, reopen message. SIGKILL loses edits (QA2-07) | `r2_crash_*` |
| QA1-04 | CRLF: End, `0`, Enter, `def c := 3`, Ctrl-S, `od -c` | confirmed fixed: `def a := 10\r\ndef c := 3\r\ndef b := 2\r\n` | `r2_crlf_saved` |
| QA1-05 | `deep_recursion.lean --engine external` | confirmed fixed: `external ✗`, "(restarting in 1 s)", later "(Ctrl-R restarts)" | `r2_qa105` |
| QA1-06 | runaway `#eval` | covered by `test_crash.test_runaway_eval_stopped_by_restart` (green); partial by design | - |
| QA1-07 | external write, then type + Ctrl-S twice | confirmed fixed: "File changed on disk … Ctrl-S again overwrites it", the second Ctrl-S saves | `r2_disk_changed`, `r2_disk_overwrite` |
| QA1-08 | 6-level path at 80/100/120 | path part confirmed fixed; the check label still overflowed → QA2-01 (fixed) | `r2_status_*`, `r2_fix_check_*` |
| QA1-09 | `type_error.lean` 80x24; `eval_panic.lean` 100x15 | confirmed fixed (3 rows, "boom" visible); under external the backtrace fills the rows → QA2-09 | `r2_wrap_80`, `r2_wrap_panic` |
| QA1-10 | `kill -9` of `lean --server` | confirmed fixed: the message is back to the Type mismatch diagnostic, `external ✓` | `r2_qa110` |
| QA1-11 | 50 cols, End, resize to 100 | confirmed fixed (line drawn from column 1) | `r2_qa111` |
| QA1-12 | two `POST /resize` back to back (50x10, then 90x30) with the goals pane on | reproduced before the fix: rows 9-29 and the status bar blank; a keystroke (`Right`) does not repaint them; Ctrl-L does. Two requests 30 ms apart: luck (fine once); 60 ms: blank; 120 and 250 ms: fine (one tick is 100 ms). **Fixed here** (SIGWINCH) | `r2_qa112_one_tick`, `r2_qa112_after_key`, `r2_qa112_after_ctrl_l`, `r2_fix_qa112_one_tick` |
| QA1-13 | CJK + emoji typing | **still open**: `def 名 : :`, cursor misplaced | `r2_qa113_wide` |
| QA1-14 | directory / `bad_utf8.lean` | fixed in `$TMP`, but broken **inside a Lake workspace** (including the IDEIL repo) → QA2-02 (fixed) | `r2_qa114_*`, `r2_dir_in_workspace`, `r2_fix_dir_in_workspace` |
| QA1-15 | Ctrl-G at 50 cols | confirmed fixed | `r2_qa115` |
| QA1-16 | `abc`, Home, Ctrl-Z, Ctrl-Y | confirmed fixed: `Ln 1, Col 4` | `r2_qa116` |
| QA1-17 | F1 at 40x12, 60x16, 80x24 | confirmed fixed (compact help with "Esc closes") | `r2_help_*` |
| QA1-18 | empty file, Ctrl-S | confirmed fixed: 0 bytes, "(1 line)" | `r2_qa118` |

No round-1 fix regressed. QA1-14 fails in a new context (inside a workspace, which WP-05's
project awareness introduced); it is filed as QA2-02 rather than reopened.

## 3. New surface since round 1

* **Lake project** (`/tmp/ideil-qa2/lp`, a built copy of `tests/fixtures/lakeproj`): B.lean
  opens with imports resolved in both engines, and the goals at `exact double_eq m` show
  `⊢ m + m = 2 * m` (measured in §4; the `r2_lake_B_*` dumps were taken before the goals
  answer arrived and show `(no goals)`). Ctrl-B streams `lake build` into the panel
  (`Build: exit 1 in 0.2 s, 1 error  (Ctrl-E next error, Esc hides)`); Ctrl-E in B.lean says
  `build 1/1: Lakeproj/Bad.lean:6:8 (not the open file)`; F8 in Bad.lean jumps to `Ln 6, Col 9`;
  Esc hides the panel (`r2_lake_*`). Never-built copy: embedded shows `E` on the import and
  `project: imports not built: run build (Ctrl-B)`; under external the server's own setup
  builds the imports, so no error shows (`r2_lake_fresh_*`). Foreign toolchain (`v4.99.0`,
  not installed): external says `toolchain … not installed; using … v4.35.0` with the
  `[v4.99.0]` tag; embedded warns on the message line but shows green (QA2-10).
* **Crash recovery**: SIGTERM and SIGHUP while dirty write `<file>.ideil-recover`
  (`-rw-------`, the edited text), restore the screen, and the next open says
  `Recovery copy from a crash: crash_TERM.lean.ideil-recover (compare, then delete it)`.
  Opening the `.ideil-recover` file itself works. SIGKILL leaves nothing (QA2-07). No `lean`
  child was left behind after any of the kills.
* **Guards**: `#eval` → external with a two-row explanation; `warn` keeps embedded with a
  warning; 10,001 lines → external (`r2_guard_*`).
* **CRLF and on-disk change**: §2 (QA1-04, QA1-07).
* **Status bar at 80/100/120** with a 6-level path and real labels: the path is shortened as
  designed; the check verdict overflowed (QA2-01, fixed: `| check: declined`, and the full
  reason replaces "Saved …" on the message line after a save).
* **Message wrap**: 3 rows at 80 columns for the Type mismatch; panic case: QA2-09.
* **Compact help**: used below 23 rows; complete apart from F8 (USABILITY).
* **`interp:`** (`IDEIL_EVAL_GUARD=off`, embedded): `info: interp: 42` on `#eval double 21`
  (`r2_interp_ok`); IO and Float `#eval`s fall back to Lean's output (`r2_interp_demo`).
* **Resize storm**: 40 resizes 10 ms apart, then 100x30: full screen, app alive
  (`r2_storm_end`). The monkey runs did 614 + 177 + more resizes without a failure.
* **Wide characters**: QA1-13 unchanged.

## 4. Latency (pty through the harness, default debounce 200 ms, no monkey running)

`node docs/qa/round2/tools/latency2.mjs /tmp/ideil-qa2 /tmp/ideil-qa2/lp`; medians.
"Before" is the tree with every WP-13 fix except QA2-04, "after" adds QA2-04 (one `read(2)`
per tick instead of `fread`). Each figure includes the harness's ~5 ms polling.

| Measure | before | after | earlier reference |
|---|---|---|---|
| key echo (status bar column changes) | 106 ms (15 samples, 102-109) | **3 ms** (2-7) | round 1: ~110 ms |
| open → first diagnostic, embedded, `/tmp` | 245 ms | 266 ms | WP-03: 0.10-0.40 s (debounce 0) |
| open → first diagnostic, embedded, Lake project (Bad.lean) | 442 ms | 472 ms | WP-05: 0.53 s |
| open → first diagnostic, embedded, inside the IDEIL repo | 650 ms | 670 ms | WP-05 note: ~0.67 s |
| open → first diagnostic, external, `/tmp` | 332 ms | 338 ms | WP-03: 0.31-0.52 s |
| open → first diagnostic, external, Lake project | 434 ms | 433 ms | WP-05: 0.53 s |
| open → first diagnostic, external, inside the IDEIL repo | 638 ms | 639 ms | - |
| Ctrl-B → `Build: exit` (cached rebuild) | 411 ms | **310 ms** | WP-05 header: "exit 1 in 0.2 s" (Lake's own time) |
| goals pane after a cursor move (B.lean line 1 → 8), embedded / external | 209 / 204 ms | **106 / 108 ms** | WP-03: cursor move 0.16-0.19 s |
| type `#eval double 20` → `interp: 40` shown (embedded) | 408 ms | **308 ms** | WP-11: interpreter budget ≤ 0.2 s |

Open times are unchanged within noise (they are engine-bound). The in-repo penalty from
WP-05 (Lake loads IDEIL's own lakefile) is still about +0.4 s over `/tmp`, in both engines;
left open (a `--no-project` switch would remove it).

## 5. Soak (RSS)

`monkey.mjs` samples RSS every 2 s; "last third" is the final third of the samples.

| Run | Engine, file | Binary | Keys / resizes | Doc lines at end | RSS first / max / last (MB) | Last third first → last (MB), monotonic | Alive, failures |
|---|---|---|---|---|---|---|---|
| 30 min, seed 11 | off, copy of ok.lean | WP-11 tree, no WP-13 change | 122,997 / 614 | not recorded (feature added after) | 56.5 / 198.8 / 198.8 | 138.5 → 198.8, yes | alive, 0 failures, 901 checks |
| 10 min, seed 21 | embedded, ok.lean without `#eval` | before QA2-06 | 40,718 / 177 | 1928 | 274.7 / 1700.1 / 1700.1 | 1688.0 → 1700.1 (+0.7 %), no | alive, 0 failures, 301 checks |
| 5 min, seed 12 | off, copy of ok.lean | final | 20,701 / 82 | 1039 | 56.8 / 78.5 / 78.5 | 73.2 → 78.5, yes | alive, 0 failures, 152 checks |
| 5 min, seed 13 | off, copy of ok.lean | final | 19,975 / 109 | 721 | 56.8 / 69.8 / 69.8 | 64.7 → 69.8, yes | alive, 0 failures, 151 checks |

Series (every 15th/30th/75th sample, KB): seed 11
`56528 63744 76560 80624 100528 107392 123552 133312 138496 139088 139920 192608 198784`;
seed 21 `274736 823648 826704 1664272 1668144 1674640 1687008 1688432 1692992 1696096 1700144`;
seed 12 `56832 58096 60752 62864 64048 65264 69072 75856 77952 78480 78480`;
seed 13 `56848 57728 59712 61232 61936 63552 63904 65344 66496 68752 69792`.
The engine-off growth tracks the document: about 20 MB per 1000 lines of random text in the
final binary (seed 12: +21.6 MB at 1039 lines, seed 13: +13 MB at 721 lines).

Constant-size churn (`tools/churn_rss.py`: type 40 chars, Backspace 40, undo/redo, arrows,
repeat; the document never grows): engine off on big5k.lean 89.7 → 109.7 MB, then flat for 70
rounds, before the QA2-06 fix; 77.0 → 77.6 MB and flat after it. Embedded on the 7-line soak
file: 405 → 404 MB, flat for 90 rounds (no growth from repeated re-elaboration).

**Judgement.** No leak: with the document size fixed, RSS is flat in both engines. The
30-minute run grows (56 → 199 MB, monotonic in its last third) because the monkey's random
input keeps growing the document, and each of the 1000 undo snapshots held its own line array
(QA2-06, now capped by a 2M-line budget; that run used the binary from before the cap). The
embedded 10-minute run reaches 1.7 GB on a 1928-line random document (Lean's per-command
snapshot data for that much garbage) and is flat in its last third (+0.7 %, not monotonic).
Bounded with respect to document size: yes. Bounded in absolute terms while a monkey keeps
adding text: no, and it cannot be.

## 6. Bugs found in round 2

| ID | Severity | Status |
|---|---|---|
| QA2-01 check verdict overflows the bar | P2 | fixed |
| QA2-02 unreadable path in a Lake workspace | P2 | fixed |
| QA2-03 `F1 help` never visible at 80 columns | P2 | fixed |
| QA2-04 echo waits a full tick | P2 | fixed |
| QA2-05 shared, symlink-following `/tmp/ideil-stderr.log` | P1 | fixed |
| QA2-06 undo memory = lines × 1000 | P2 | fixed (line budget) |
| QA2-07 SIGKILL / OOM loses edits | P2 | open |
| QA2-08 0x08 opens help | P3 | open |
| QA2-09 panic backtrace in the message rows | P3 | open |
| QA2-10 embedded on a foreign toolchain shows green | P2 | open |
| QA1-12 shrink+grow in one tick | P2 | fixed |
| QA1-13 wide characters | P2 | open |
