# Findings of QA-2 (round 6): regression after the refactor, style and fix packages

Reconstructed by F-6 (2026-11-12) from the rows `QA9-601` … `QA9-615` in `docs/qa/BUGS.md` "Round 6: QA-2
(QA9-6)" and from `PASS-2.md` (the QA agent could not write this file). Build `5cb489e`; comparison build the
QA-1 build `65eac3b`; evidence in `docs/qa/round7/qa2/`, tools in `docs/qa/round7/tools/qa2_*`.

**Headline: no finding is a regression of the refactor (B), style (C) or fix (F) packages.** 38 deterministic
states were compared pixel by pixel against the QA-1 build with 0 unexplained differences; the journeys on
Rokicki, Noperthedron and the 4.34.1 project work. Fifteen findings: 3 × P2, 7 × P3, 5 × P4. The rows mark
eight as pre-existing (the QA-1 build behaves the same; PASS-2 counts all but four as pre-existing); none of the
others was traced to B, C or F. One of them (QA9-602) wrote the owner's real `~/.config/ideil/theme.conf`.

| ID | Severity | Area | Pre-existing | Title |
|---|---|---|---|---|
| QA9-601 | P2 | Blueprint / app loop | yes | The GUI stops for good (frozen, 0 % CPU, never exits, no message) after Blueprint ▸ Open in a project whose `lean-toolchain` is malformed |
| QA9-602 | P2 | Isolation / settings | yes | The theme editor's Save writes the real `~/.config/ideil/theme.conf` even with `IDEIL_THEME=off` and an isolated `IDEIL_CONFIG` |
| QA9-603 | P2 | Engine / toolchain | yes | A file outside any Lean project never elaborates when elan cannot answer `lean --print-prefix` quickly (offline, a slow link): spinner for ever, no message |
| QA9-604 | P3 | Processes | not stated | Orphaned `lean --print-prefix` and `ideil-engine` processes |
| QA9-605 | P3 | References panel | yes | Find All References: the match highlight is shifted right by the row's trimmed indentation |
| QA9-606 | P3 | Search panel | yes | Search panel rows: a gap before the highlight when the line has a subscript (fallback glyph) before the match |
| QA9-607 | P3 | Infoview | yes | The infoview prints a goal for a much narrower width than the pane and the pane wraps it again |
| QA9-608 | P3 | Settings | yes | Settings changed during a session are written only at a normal quit: a SIGTERM / SIGHUP (or a crash) loses them |
| QA9-609 | P3 | Crash recovery | yes | After File ▸ Restore from Recovery Copy and Save, `<file>.ideil-recover` stays |
| QA9-610 | P3 | Files / special tabs | not stated | Not reproduced: the soak left files named `<Welcome>` and `<Color Theme>` in the project root |
| QA9-611 | P4 | Messages / macOS keys | not stated | Messages in the macOS app still name the Control key for Cmd commands (since F-2, Ctrl- is the Control key there) |
| QA9-612 | P4 | Git | not stated | A failed Git commit shows only git's first output line |
| QA9-613 | P4 | Temporary files | not stated | Per-process files pile up in `$TMPDIR` |
| QA9-614 | P4 | User Guide | not stated | The User Guide does not describe three of the intended changes |
| QA9-615 | P4 | Test harness (qa.sh) | not stated | `qa.sh`'s retry of a stage that failed under load overwrites its stderr log, so the failing check cannot be named |

## QA9-601 (P2): The GUI stops for good (frozen, 0 % CPU, never exits, no message) after Blueprint ▸ Open in a project whose `lean-toolchain` is malformed

Pre-existing.

* **Repro.** a project with a built blueprint (APFS copy of `/tmp/rok5`), `echo garbage > lean-toolchain`, start the app on the folder, Blueprint ▸ Open (`tools/qa2_run.sh` with `q_rokA`: `menu Blueprint Open`, `wait 300`, `probe freshness`, `quit`). Found by the GUI soak (seed 606 typed into `lean-toolchain` and saved it)
* **Expected.** an error ("cannot resolve the toolchain …") and the editor goes on
* **Actual.** no frame after the menu item; the probes never print; the process sits at 0 % CPU until killed (30 s, 60 s, 480 s runs). `sample`: Lean's `main` has returned and waits in `lean_finalize_task_manager` for a task that never ends, the in-process site server's accept loop (`Ideil.Project.Serve.listen`); Lean prints an uncaught error only after that wait, so nothing is shown. The QA-1 build does the same
* **Evidence.** `qa2/hang_bad_toolchain_sample.txt` (the stacks). Fix hint: catch per-message errors in the loop; stop the site server (and other dedicated tasks) before `main` returns, or exit with the error

## QA9-602 (P2): The theme editor's Save writes the real `~/.config/ideil/theme.conf` even with `IDEIL_THEME=off` and an isolated `IDEIL_CONFIG`

Pre-existing (by design since U10b).

* **Repro.** `IDEIL_THEME=off IDEIL_CONFIG=/tmp/x/config …`, View ▸ Color Theme Editor, Cmd-S
* **Expected.** an isolated run writes nothing under `~/.config/ideil/` (PLAN-6 "Builds": every settings file has an override and a home-leak check); `off` → "Theme not saved (no theme file)", as Save Theme does
* **Actual.** `Theme saved to /Users/<owner>/.config/ideil/theme.conf`; `ThemeFile.saveHome` uses `HOME`. **This pass wrote the owner's file at 05:49:57 (a 6,153-byte Dark 2026 theme); the GUI soak (05:05–05:40) may have written it too.** Not changed or removed by QA (owner to keep or delete). With `HOME=/tmp/…` the file lands there (`qa2/theme_saved_home.png`)
* **Evidence.** `qa2/theme_saved_home.png`; `Ideil/UI/ThemeEditor.lean` module doc ("even with `IDEIL_THEME=off`")

## QA9-603 (P2): A file outside any Lean project never elaborates when elan cannot answer `lean --print-prefix` quickly (offline, a slow link): spinner for ever, no message

Pre-existing.

* **Repro.** a folder with no `lean-toolchain` (e.g. `/tmp/x/A.lean` = `import Lean` …) on the phone hotspot, where `lean --print-prefix` there takes > 30 s (elan resolves its default channel over the network); open it (embedded or external engine)
* **Expected.** the app's own Lean 4.35 serves a loose file, or a message says the toolchain could not be resolved
* **Actual.** `embedded ⟳` / `external ⟳` after 60 s and after 20 s in a shot; the launch log says `ideil: /Users/…/.elan/bin/lean timed out; PATH without the toolchain's bin` and nothing else. With a `lean-toolchain` beside the file: clean in 1.4 s. Same on the QA-1 build
* **Evidence.** `qa2/loose_import_spinner.png`

## QA9-604 (P3): Orphaned `lean --print-prefix` and `ideil-engine` processes

* **Repro.** (a) the supervised engine on a loose file in a folder without `lean-toolchain` (QA9-603's condition), then quit the app; (b) start the app there and kill it (`kill -9`) within 2 s, 60 times (`tools/qa2_atomic.sh`)
* **Expected.** children end with the app
* **Actual.** (a) the worker (`ideil-engine --serve …`, ppid 1) and its `lean --print-prefix` stayed after the app exited; (b) 12 `lean --print-prefix` processes left (ppid 1, cwd the test folder), alive ≥ 11 min (killed by QA). A normal quit leaves none
* **Evidence.** `ps -axo pid,ppid,etime,command` (in `PASS-2.md` §5)

## QA9-605 (P3): Find All References: the match highlight is shifted right by the row's trimmed indentation

Pre-existing.

* **Repro.** Rokicki copy, `RokickiConstant/Defs.lean`, cursor on `rokickiDigit_le_one` (79:12), Go ▸ Find All References
* **Expected.** the highlight on the name
* **Actual.** rows 2 and 3 (two-space indented source lines) highlight `kickiDigit_le_one 0` instead of `rokickiDigit_le_one`; row 1 (no indent) is right. Identical pixels on the QA-1 build
* **Evidence.** `qa2/refs_highlight_offset.png`, `qa2/rok_completion_refs.png`

## QA9-606 (P3): Search panel rows: a gap before the highlight when the line has a subscript (fallback glyph) before the match

Pre-existing.

* **Repro.** Rokicki copy, Find in Files `oddPrime`
* **Expected.** `RokickiConstant.oddPrime` with the name highlighted
* **Actual.** `RokickiConstant. oddPrime`, `χ₄_ oddPrime`, `(ZMod.χ₄ ( oddPrime k)`: about one cell of gap, rows with `₄` only; rows without it are right. 1× and 2×; identical on the QA-1 build
* **Evidence.** `qa2/search_highlight_gap_1x.png`

## QA9-607 (P3): The infoview prints a goal for a much narrower width than the pane and the pane wraps it again

Pre-existing.

* **Repro.** Rokicki copy, `Defs.lean` 93:5 (in `rokickiDigit_eq_zero_iff`), 1440 × 900 pt window
* **Expected.** the goal laid out to the pane's width (VS Code's infoview)
* **Actual.** `this : Nat.nth Nat.Prime (k + 1)` / `% 4 =` / `1 ∨` / `Nat.nth Nat.Prime (k +` / `1) % 4 =` …: line breaks from the engine every ~30 columns plus the pane's own wraps, ragged indentation
* **Evidence.** `qa2/goals_narrow_wrap.png`, `qa2/rok_goals.png`

## QA9-608 (P3): Settings changed during a session are written only at a normal quit: a SIGTERM / SIGHUP (or a crash) loses them

Pre-existing.

* **Repro.** `IDEIL_CONFIG=/tmp/x/config`, Lean: Toggle Math Preview, then `kill -TERM` (or `-HUP`) the app
* **Expected.** the choice saved when made (VS Code writes settings on change; the manual: "the choice is saved as `mathPreview`")
* **Actual.** no settings file at all after TERM / HUP; after a quit it holds the toggle. (The atomic-write check, B2 Q5: 60 random SIGKILL / SIGTERM rounds while the palette history `commands` was rewritten twice a second: 0 cut files, 0 leftover `.tmp`; it is the only settings file written mid-session)
* **Evidence.** `tools/qa2_atomic.sh` output (`PASS-2.md` §3)

## QA9-609 (P3): After File ▸ Restore from Recovery Copy and Save, `<file>.ideil-recover` stays

Pre-existing.

* **Repro.** `IDEIL_RECOVERY=on`; type in `R.lean`, `kill -9` the app after the copy is written; reopen, Restore from Recovery Copy, Save
* **Expected.** the copy is removed on save (User Guide "Crash Recovery")
* **Actual.** `R.lean.ideil-recover` still there after the save (and after a quit); the next session can restore the stale copy over newer text. An ordinary edit + save afterwards removes it
* **Evidence.** `PASS-2.md` §1.9

## QA9-610 (P3): Not reproduced: the soak left files named `<Welcome>` and `<Color Theme>` in the project root

* **Repro.** GUI soak seed 202 (`tools/qa2_gui_monkey.py --seed 202 --seconds 300`) on the Rokicki copy; the files were dated 05:14 (that run)
* **Expected.** pseudo-tabs are never saved as files
* **Actual.** `<Welcome>` (128 bytes of typed soak text) and `<Color Theme>` (`[x, y]`) in `/tmp/qa2/rok`; a replay of the seed did not make them again; typing into the Welcome tab (also after Move Tab to Other Group / Split) is refused (`Read-only file`)
* **Evidence.** the two files (QA copy, deleted with the clones; content quoted here)

## QA9-611 (P4): Messages in the macOS app still name the Control key for Cmd commands (since F-2, Ctrl- is the Control key there)

* **Repro.** `IDEIL_RECOVERY=on`, File ▸ Restore from Recovery Copy
* **Expected.** `… (Cmd-S saves, Cmd-Z undoes)` in the app
* **Actual.** `Restored R.lean from R.lean.ideil-recover (Ctrl-S saves, Ctrl-Z undoes)`. Other fixed strings with Ctrl- keys in `Ideil/UI` (code reading, not all seen in the app): `(Ctrl-R restarts)`, `(unsaved changes … Ctrl-S first)`, `Ctrl-E next error, Esc hides`, `No search yet (Find in Files: Alt-Shift-F or Ctrl-K Ctrl-F)`
* **Evidence.** `Ideil/UI/RunTree.lean:223`

## QA9-612 (P4): A failed Git commit shows only git's first output line

* **Repro.** Git ▸ Commit… on a file without changes (scratch branch of a clone)
* **Expected.** the reason (`nothing to commit, working tree clean`)
* **Actual.** toast `Git commit failed: On branch qa2-scratch`
* **Evidence.** `qa2/git_commit_failed_toast.png`

## QA9-613 (P4): Per-process files pile up in `$TMPDIR`

* **Repro.** quit the app normally (`wait 1500`, `quit`)
* **Expected.** the session's files removed at exit (as the geometry file is)
* **Actual.** `ideil-gui-targets-<pid>.txt` stays after every quit; `ideil-gui-stderr-<pid>.log` after every launch without `IDEIL_GUI_STDERR`; 1,735 `ideil*` files in this account's `$TMPDIR` (362 from this pass)
* **Evidence.** `ls $(getconf DARWIN_USER_TEMP_DIR) \| grep -c ideil`

## QA9-614 (P4): The User Guide does not describe three of the intended changes

* **Repro.** read `manual/Manual/Guide/Markdown.lean` "Links", `Settings.lean`, `Blueprint.lean` "From a node to its declaration"
* **Expected.** each behaviour where a user looks for it
* **Actual.** percent-decoded preview links (B2 Q6) not mentioned; settings written whole (Q5) only in Architecture ▸ Rt; the Blueprint chapter does not say that `lean:` links act only on a click and only inside the project and its packages (F-2 QA9-204; the Own Source chapter says it for `ideil:`)
* **Evidence.** the chapters

## QA9-615 (P4): `qa.sh`'s retry of a stage that failed under load overwrites its stderr log, so the failing check cannot be named

* **Repro.** this pass's `accept.sh`: `unit=ok(retried)`, `gui-test=ok(retried)`
* **Expected.** the first attempt's failing check named (kept as `<stage>.first.stderr.log` or quoted in the summary)
* **Actual.** `unit.first.log` / `gui-test.first.log` hold only `1072 passed, 1 failed` / `2996 passed, 1 failed`; `unit.stderr.log` is the retry's
* **Evidence.** `.lake/accept/20261112-040112/qa/`

## Fixes (F-6)

Package F-6 (`wt-f6`, round 6), one commit per row (QA9-604 and QA9-608 share one mechanism and one commit);
`docs/status/WP6-F6.md` has the acceptance table. QA9-616 is a row F-6 added from F-5's observation (F1 went to
the shell with the terminal panel focused).

| ID | Status | Commit(s) | Test |
|---|---|---|---|
| QA9-601 | fixed | 22440f8 | t1b flows `badtc`, `guard`; R6F6Fixes toolchain parser |
| QA9-602 | fixed | d5b557d, b35dff6, 92cd5ba, a7f5f42 | R6F6Home; tests/pty/test_f6.py; home_guard selftest; accept.sh home-guard row; planted-write proof |
| QA9-603 | fixed | 22440f8 (Rt.sysroot), 82993e8 | tests/pty/test_f6_offline.py (fake slow lean/elan, empty ELAN_HOME) |
| QA9-604 | fixed (kill -9: see note) | adcd1af | tests/pty/test_f6_signals.py (quit/TERM/HUP/INT/KILL, slow elan); 40 early kill -9 of the bundle: 0 orphans |
| QA9-605 | fixed | 832ef7e | R6F6Fixes highlightTests |
| QA9-606 | fixed | f1b355b | R6F6Fixes highlightTests |
| QA9-607 | fixed | bb1393a | LeanTests/Engine.lean goalWidthTests |
| QA9-608 | fixed | adcd1af | test_f6_signals settings on TERM/HUP; qa2_atomic.sh 30 rounds: 0 cut, 0 .tmp |
| QA9-609 | fixed | 1d6bfdb | test_f6_signals test_restored_copy_removed_on_save |
| QA9-610 | fixed (by reading; not reproduced) | e85e214 | R6F6Fixes pseudoSaveTests |
| QA9-611 | fixed | 5e8ba64 | R6F6Fixes keyMessageTests; F2Fixes pin check |
| QA9-612 | fixed | 1044d4f | R6F6Fixes gitTests |
| QA9-613 | fixed | 7cb61e4 | R6F6Fixes tmpFileTests; t1b flow `tmpfiles` |
| QA9-614 | fixed | 260ed6e | the docs build |
| QA9-615 | fixed | da02a6d | qa stage `qa-retry-selftest` |
| QA9-616 | fixed | e4cb6b9 | t1b flow `termkeys` |

Notes:

* **QA9-601**: by reading, the escape path was `Lean.findSysroot` (called by `binDir` for a build) asking elan's
  proxy for `--print-prefix` in the project folder; elan failed on the malformed toolchain, `IO.Process.run` threw
  out of the blueprint hook and the loop, `main` returned and the runtime waited on the site server's listener
  task. Not reproduced on this machine's network (elan took 57 s instead of failing at once), so the two scripted
  flows test the parts: the malformed toolchain gives a clean error and starts no build, and a hook that throws
  (`IDEIL_FAULT=blueprint-throws`) is reported while the app goes on and quits by itself.
* **QA9-602**: the rule and the guarantees are in `docs/decisions/WP6-F6-home-isolation.md`. The owner's
  `~/.config/ideil/theme.conf` written by QA was neither read, changed nor removed.
* **QA9-604**: `kill -9` of the app runs no handler; the worker and `lean --server` end when their input closes
  (tested); a `lake` build started by the app keeps running until it ends. The app's start-up no longer runs an
  elan lookup outside a project, which is what QA found orphaned.
* **QA9-610**: not reproduced; the save paths that could write a pseudo-name are closed at the shell and at
  `Document.save` (the lowest level).
* **F-5's second observation** (F1 doing nothing once, after the native Open panel was closed with Esc) needs real
  input and was not reproduced (not attempted under the GUI lock in this package).
