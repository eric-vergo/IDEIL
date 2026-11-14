# WP7-FX14 status: open defects of the round that no package owns

Branch `wt-fx14` in `/Users/eric/Github/IDEIL-wt-fx14`, from `dd5b737c`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FX2, EN9, FX8, EN4 merged (`/tmp/ideil-merged/`).
Scratch `/tmp/fx14-*`. Light gate (build `--wfail`, own tests, fast static checks).

## Plan (one commit per item, in the brief's order)

1. QA10-TR10-02: Markdown inline tokenizer linear (`linkAt?`, `findSeq`); Extreme cases strict.
2. QA10-FE903: stray caret over the side bar with the find widget open.
3. EN6 limits: kept workers after a Lake build; kernel results on return to a tab; 24 vs 25.
4. `lake setup-file` timeout message.
5. Empty HOME / no settings folder.
6. Library page pointer: pointing hand on links and buttons.
7. M1 side-bar parity row (222 vs 220).
8. QA10-EN9-01: can a product user reach embedded mode?
9. Other open / mitigated QA10 rows (QA10-EN7-02).
10. Toast drawn twice (GUI); long terminal message over the editor's last lines.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones (root, manual; `proofs/.lake` has no leantex package in
      the main checkout either).
- [x] 1. `d6b6beb1` Markdown tokenizer linear: `closers` (one pass for every `[`), one `>` search per
      line, and (found on the way, QA10-FX1401) `emphClosers` and `tickRuns`; fuzz target
      `markdown-inline` against the old scan from each opener (90,000 inputs, 3 seeds, a planted
      fault caught); extreme cases strict (0-37 ms against 50).
- [x] 2+10. `3d6d28e2` `PxFrame.screen` drops the cell cursor without a point; `View.render` leaves
      the message to the toast with pixel chrome; `LeanTests/MessageCaret.lean` (GUI and terminal);
      `tests/b5/hit-digests.txt` re-baselined (8 scenes: the message row's cells).
- [x] 3a/3b. `1ad3623c` `markRestartAfterBuild`, `restoreDoc` carries `restartAt`; `restoreKernel`
      and the leave-time filter; `DocumentPool` 27/27 (5 new; a planted fault fails 2).
- [x] 3c. `f3793be8` the 25th diagnostic is the header's deprecated-import warning: Lean's processor
      drops a reused header's messages; `Embedded.headerAgain`; `--header-diags` 5/5 (3 fail without).
      GUI: ZetaAppendix 24 diagnostics before and after an edit (`/tmp/pnt7-fx14/runs/fx14-edit2`; 24
      then 23 before the fix, `fx14-edit`, and 24 then 23 across EN6's kill flow, `fx14-restart`).
- [x] 4. `23f2a0cd` the slow lookup: `lookupWaitMessage`, `lookupTimeoutMessage` + retry (a new
      engine), `noAnswerNoteFor` (the permission prompt only for an idle worker);
      `LeanTests/EngineStartMessages.lean` 5/5; `ideil-engine-test` 568/0 (QA6-102 included).
- [x] 5. `bd209d61`, `5eaee66d` no settings folder: `Rt.IO.homeDir?` everywhere, `noDirWhy`,
      `noSettingsNote`, `Trust.sessionGrants`, `Library.offWhy`; `tests/pty/test_nohome.py` 6/6,
      `LeanTests/NoSettingsFolder.lean` 9/9; `t1b.sh recover-off recover-nohome` PASS; pty `test_f6`,
      `test_crash -k NoSettings`, `test_hot_exit` OK.
- [x] 6. `2b84bf66` `shapeAt` asks `Library.clickable`; `LeanTests/LibraryPointer.lean` 2/2.
- [x] 7. `98a6dcc5` the trace's `gw` key, trace-stats and parity selftests PASS, `FrameTrace` 14/14.
- [x] 8. `5a847dc9` `embeddedRefusal?`; `ideil-engine-test --embedded-refusal` 8/8 (builds the plugin
      fixture with Lake).
- [x] 9. `81aeb73d` QA10-EN7-02 stays mitigated (reason in its row).
- [x] Stub units with pixel states (78 units): 2022 passed, 1 failed (TH14 frame digests: the GUI
      frames changed as intended, re-baselined in `tests/th/frame-digests.txt`, 90 GUI lines only).
- [x] Decision file `docs/decisions/WP7-FX14-open-defects.md`.
- [x] Main `3e0ddb44` merged (`5ca4fc37`; conflicts in `Poll.lean` (main's workspace-symbol poll and
      the build marks, both kept), `FrameTrace.lean` (both docstring additions), `hit-digests.txt`
      (regenerated on the merged head: the same 8 scenes)). Rebuilt `--wfail` with `ideil`, `ideil-gui`,
      `ideil-product`, `ideil-gui-product`, `ideil-test`, `ideil-gui-test`, `ideil-engine-test`,
      `ideil-fuzz`. Again: stub units 2397/0 (the 78 pixel units and every FX14 module), `ideil-test`
      1078/0, `ideil-engine-test` 580/0 plus `--header-diags` 5/5, `--document-pool` 27/27,
      `--embedded-refusal` 8/8, `ideil-fuzz` default PASS (48 targets, 94,000 inputs, extremes ok),
      `test_nohome.py` 6/6, `t1b.sh recover-off recover-nohome` PASS, goldens PASS (`v3_6_find` 18 px:
      the stray caret gone; `pane_math` 4 px), proofs PASS; static checks PASS.

- [x] Main `4cb0d9fe` (TH18) merged again (`0953df2f`; BUGS.md: both blocks kept; hit digests
      regenerated, the same 8 scenes). Rebuilt `--wfail` (defaults and every test and product
      executable); stub units 817/0, `--header-diags` 5/5, `--document-pool` 27/27,
      `--embedded-refusal` 8/8, `ideil-fuzz` PASS, `test_nohome.py` OK, static checks PASS.

Scratch outside the repo (`/tmp/pnt7-fx14`, `/tmp/fx14-*`, the plugin fixture copy, shots, logs, the
two failed `t1b` run folders) removed. The GUI's diagnostics list came from a temporary probe that was
never committed.

## Docs to write

- **Architecture, Lang (Markdown scanner)**: `MarkdownLex.inlineToks` is linear in the line: every closer
  search goes through tables made once per line — `closers` (link `]` and `)` in one stack pass; a scan
  that skips the character after a backslash visits every column after a non-backslash, so all scans run
  along one chain), `emphClosers` (one table per delimiter, filled from the line's end), `tickRuns` (code
  spans: the backtick runs by length, a forward cursor per length), one `>` search shared by a line's `<`.
  Test: fuzz target `markdown-inline` (the old scan as the definition), `ideil-fuzz` extreme cases.
- **Architecture, UI views / GuiShell**: with pixel chrome `View.render` writes no message rows (the
  message is the toast, `PxDialog.toastOps`; a diagnostic at the caret is in the error lens and Problems);
  `PxFrame.screen` keeps `Screen.cursor` only beside `cursorPt` (a renderer that finds no point would draw
  the cell cursor at its raw canvas cell). Test: `LeanTests/MessageCaret.lean`.
- **Guide, Lean: A Worker per Open File (and Architecture, Engine)**: after a Lake build, a hidden tab's
  worker whose imports had failed (an error on the first line, or the project's import warning) restarts
  when its tab is shown again (`EngineBridge.markRestartAfterBuild`, `restoreDoc` carries `restartAt`);
  back on a checked tab the kernel marks of the declaration statuses come back without a new check
  (`restoreKernel`). EN6's decision file lists both as known limits; they are gone. Test:
  `ideil-engine-test --document-pool` (27 checks).
- **Architecture, Engine (the embedded engine and its reporter)**: `Embedded.headerAgain` adds a reused
  header's messages back (Lean 4.35's incremental processor drops them on every edit below the header; a
  reused leaf has no info tree); a deprecated import's warning stays after an edit. Test:
  `ideil-engine-test --header-diags`.
- **Guide, Environment (the worker answer setting, lines 92-93) and Architecture, Engine (line 426)**: now
  wrong in part: the status line names a permission prompt only for a worker that has used no CPU since it
  started ("worker not responding: it has used no CPU since it started, as when a macOS permission prompt
  is waiting for an answer"); a worker still starting says "worker not responding yet: it is still
  starting (the machine is busy)"; while the engine is still being created after 10 s the status detail is
  `(waiting for Lake's lookup)` and the message "Engine: still starting: Lake's lookup of this file (lake
  setup-file) has taken more than 10 s"; a lookup over its 30 s limit says "project: Lake's lookup of this
  file (lake setup-file) took longer than its 30 s limit; Restart Engine (<key>) looks it up again", and
  Restart Engine then creates the engine again with a new lookup. FEATURES row: "A slow Lake lookup says
  what runs, its limit and the retry" — test `LeanTests/EngineStartMessages.lean`.
- **Guide, Settings and Environment; Guide, Workspace trust**: an empty or relative `HOME` counts as no home
  directory (no `.config/ideil/` under the working folder). With no settings folder (`HOME` unset, empty or
  relative, or `IDEIL_HOME=off`): **Trust** trusts the folder for the run and says once "Trust is kept only
  until IDEiL quits: no settings folder (<why>)" (Environment line 241 says no folder is trusted: now wrong);
  the first switched setting says once "Settings are kept only until IDEiL quits: no settings folder
  (<why>)"; Save Theme says "Theme not saved: no settings folder (<why>)"; the Library page says "Downloads
  are off (no settings folder: <why>): the links still open". `<why>` is `HOME is not set`, `HOME is
  empty`, `HOME is not an absolute path` or `IDEIL_HOME=off`. FEATURES row: "Without a settings folder
  nothing is written outside the files you edit, and each feature that keeps something says so once" —
  tests `tests/pty/test_nohome.py`, `LeanTests/NoSettingsFolder.lean`.
- **Guide, Help ▸ Library**: the pointing hand over the page's buttons (Get, Open, Update, Remove), as on
  the Welcome page. Test: `LeanTests/LibraryPointer.lean`.
- **QA-GUI / the frame trace (Architecture, GuiShell; `docs/status/WP7-FE1.md` describes format v1)**: the
  `ft` line ends with `gw=<editor groups' width>` (points; `-` without pixel chrome); `scripts/trace-stats.py`
  reads it for `side_changes`; M1's parity row is now "side bar: editor groups' width when the side bar
  first changes" (Code-OSS's 220 is the editor part the groups fill). Tests: `LeanTests/FrameTrace.lean`,
  `trace-stats.py --selftest`, `parity.py --selftest`.
- **Guide, Environment (`IDEIL_ENGINE`) and Architecture, Engine**: the editor's embedded engine
  (`IDEIL_ENGINE=embedded`, `--engine embedded`, or the fallback when the supervised worker cannot start)
  refuses a file whose imports bring precompiled libraries it cannot load: "the built-in engine cannot load
  this project's precompiled code inside IDEiL, where running it could stop IDEiL; the supervised engine
  (IDEIL_ENGINE=supervised, the default) checks this file". FEATURES row with test
  `ideil-engine-test --embedded-refusal`.
- **Golden**: `tests/gui/golden/v3_6_find.png` still shows the stray caret bar at about (70, 810) points
  (within the comparison's tolerance); the next golden re-baseline drops it.
