# R8-I6: carry-over (the leftovers and ideas lists, slow live frames, the last long-line gap)

Seat O1. Worktree `/Users/eric/Github/IDEIL-wt-r8-i6`, branch `wt-r8-i6`, from main `62a2f830`. Scratch
`/tmp/r8-i6-*`. PV2 was done by the Sonnet subagent on `wt-r8-i6-pv2` (merged here).

## Questions for the owner

1. **Blueprint commands and the active tab's workspace.** After Blueprint: Create from Code the new `blueprint/`
   folder must be opened as a folder before Blueprint: Build works, because Blueprint commands act on the open
   folder. VS Code's tasks act on the workspace folder of the active file. Options: (a) Blueprint commands follow
   the active tab's Lake workspace (recommended, as VS Code); (b) keep the open folder.
2. **Quitting at log-out.** macOS's quit request at log-out or restart gets "cancel" from the windowing library;
   a proper answer needs a few lines of new Objective-C. VS Code (Electron) answers it and quits after saving
   state. Options: (a) allow the few lines (recommended); (b) keep it.
3. **A check mark on View > Status Bar** needs native checked menu items (Objective-C). VS Code shows the mark.
   Options: (a) allow it with question 2's change (recommended); (b) no mark.
4. **A kept worker for recently closed tabs** was not built: reopening (4.1-4.6 s) is already faster than VS Code's
   (7.8 s, which ends the file's worker when its tab closes). Options: (a) leave it (recommended); (b) build it.
5. **The glyph warm-up** blocks about 0.1 s right after the first frame (it makes the first file's frame 1.5-3.6 ms
   instead of 40 ms). VS Code has no equivalent step. Options: (a) keep it (recommended); (b) spread it over idle
   frames.
6. **Crash reports from the engine's own children in test runs.** The test switch covers what IDEiL starts; the
   engine (no test build) still resets its children's crash handler, so a deliberate crash of its runtime or of
   Lean under Lake still leaves a report (47 of the 100 or so IDEiL-related reports in your folder). Options:
   (a) the engine keeps an inherited handler when IDEiL started it (IDEiL resets the engine's ports in the
   product, so the product behaves the same; recommended); (b) leave it.
7. **Line storage on 500,001 lines** (a key at line 1: three passes over the line array, 4.8 ms, inside the 8 ms
   budget). VS Code uses a piece tree. Options: (a) leave it (recommended: inside budget); (b) a persistent array.
8. **Build output shown at once** rather than on the next background frame (VS Code shows it at once). Options:
   (a) as VS Code (recommended); (b) keep the hold.
9. **Split Editor** opens an untitled tab in the new group; VS Code opens the same file. Options: (a) as VS Code
   (recommended); (b) keep.
10. **Go to File on a file open in the other group** focuses that group's tab; VS Code opens it in the active group.
    Options: (a) as VS Code (recommended); (b) keep.
11. **A pressed `mailto:` link** reloads the tab's page first; the fix is one condition in Objective-C. VS Code does
    not reload. Options: (a) allow it (recommended); (b) keep.
12. **What Verify This Build claims** with an ad hoc signature (it does not protect against someone who can write the
    app and re-sign it). Options: (a) say so in the dialog and the manual until a Developer ID signature
    (recommended); (b) decide at the release audit.
13. **Two crash reports of an earlier capture-tool build and about 8 GB of recordings** (`/tmp/r8-i1-*`) are left;
    deleting the reports needs your word. Options: (a) delete both (recommended); (b) keep.
14. **A maximised panel keeps its height when the window grows; the infoview's width changes by a few points
    across zoom levels** (no VS Code record). Options: (a) leave them (recommended); (b) match VS Code by a
    recorded run.

## Progress

| Step | State | Commit |
|---|---|---|
| Long-line hint (typing and Backspace mid-line) | done | `c2661792` |
| PV2 (manual roles), rewrap at 100 columns | done | `64de727e`, merge `fa612abf`, rewrap |
| Live frames (shapes batched) | done | `5d4ace85` |
| Crash reports of IDEiL's children in test runs | done (IDEiL's children; the engine's not) | `e1f382c3` |
| M6 row from Enter | done | parity commit |
| SymbolTiming load-proof | done | |
| TH18: slot table, load cap 8 | done | `dd1a5bbd` |
| Terminal panel header's tab menu | done | `3173347c` |
| Project TeX macros | not built (row 49) | |
| Large-graph view | not measured (row 123) | |
| Inventory, the owner's questions, BUGS rows, decision file | done | |

## Functions touched (for the independent review)

- `Ideil/Core/Text.lean`: new `ColHint`, `ColHint.none`, `ColHint.at`, `Hint`, `Hint.none`, `posOfColWith`,
  `posOfCol`; `window` and `splitAtCol` take a hint (non-ASCII path through `posOfCol`).
- `Ideil/Core/Buffer.lean`: new field `Buffer.hint`; `insertInline`, `insertText`, `backspace`, `delete`,
  `deleteRange` record a hint and cut through it; `wordLeft`, `wordRight`, `wordAt` read through it.
- `Ideil/Edit/Indent.lean`: `backspace` (its test reads a slice through `posOfCol`).
- `Ideil/Edit/Brackets.lean`: `matchAt` takes a hint; `Ideil/UI/State/Frame.lean` passes `d.buf.hint`.
- Readers passing `buf.hint`: `Completion.prefixStartAt`, `Completion.prefixOf`, `RunNav` (the two
  completion triggers), `Reduce` (the abbreviation's backslash), `View/Editor.lean` `EditorFrame.of`,
  `Ident.lean` `Buffer.identWordAt?`.
- Proofs: `IdeilProofs.Core.Text` (`posOfColWith_none_splits`, `posOfCol_hint`, `posOfCol_splits`,
  `posOfCol_eq`, `window_hint`, `window_eq_of_not_ascii`, `splitAtCol_eq` with a hint);
  `IdeilProofs.Core.Buffer` (the `_def` proofs close the hint field); `IdeilProofs.Core.Undo`
  (`undo_record`, `redo_undo`, `undo_redo` close it); `IdeilProofs.Support.buffer_ext`;
  `IdeilProofs.Edit.Indent.backspace_def`.
- C: `c/ideil_gui_shape.c` (`ideil_gui_shape`, `ideil_gui_shape_end`, `ideil_gui_batch_init`),
  `c/ideil_gui_pxplay.c` (`replay`), `c/ideil_spawn.c` (`child_attrs`); Lean `Ideil.Rt.IO.spawn`
  (bit 8 of the class), hook `keepCrashPorts`.

## Measured

Typing (`IDEIL_LONG_LINE_TYPE=1 ideil-gui-test`, the pixel state 1500 x 900 pt, timing lock), median of
10 keys, start / middle / end, ms:

| Line | Before (load 4.6) | After (load 8.8) |
|---|---|---|
| 2,000,000 ASCII | 2.9 / 2.8 / 2.7 | 2.7 / 2.5 / 2.5 |
| 2,000,000 non-ASCII | 6.3 / 22.2 / 6.1 | 5.9 / 5.7 / 5.7 |
| 20,000,000 ASCII | 9.6 / 9.5 / 9.7 | 9.2 / 9.0 / 9.1 |
| 20,000,000 non-ASCII | 41.1 / 197.3 / 42.1 | 40.1 / 39.8 / 40.0 |

Backspace in the middle of the 2,000,000-character non-ASCII line: 6.0 ms (`LongLine.timing`, load 3.4).
Enter there: 19.7 ms (open, see below). What bounds the rest: 20,000,000 ASCII characters, the copies of
the line's bytes (the two halves and the joined line, about 40 MB of memory traffic a key); 20,000,000
non-ASCII characters, the invisible-character scan's one byte pass over the changed line (about 31 ms of
the 40, sampled) and the runtime's codepoint count of each copy (about 7 ms).

Live frames (hidden instance, in-process corner drags, `IDEIL_GUI_LIVE_LOG`, composition median / p95):

| Window | Before | After |
|---|---|---|
| Theme designer, 1500 x 894 pt | 9.4 / 10.0 | 2.9 / 3.7 |
| Theme designer, 2540 x 1374 pt | 11.0 / 11.7 | 4.5 / 5.4 |
| Lean file, 1500 x 894 pt | 2.6 / 3.3 | 1.8 / 2.3 |
| Lean file, 2540 x 1374 pt | 4.8 / 5.6 | 5.0 / 6.3 |

## Open

- Project TeX macros in the editor's math preview (row 49): the pinned LeAnTeX (`856cb93b`) takes them as they
  are (`LeAnTeX.Settings.macros`, name and body, `#1`.. arguments); no pin move is needed. Not built: a job that
  walks the workspace with `Tree.walkWith` for `TeXPrelude.lean` (its `tex_prelude` blocks) and
  `blueprint/src/**/*.tex|*.sty`, reads them with `Rt.IO.readUser`, parses `\newcommand`, `\renewcommand`,
  `\providecommand`, `\DeclareMathOperator` and `\def` (bounded counts and sizes), and answers with the macros;
  a `State.texMacros` field passed to `TexMath.layout` with `texCache` cleared when it changes; the start-up
  root and `openRoot` asking for it; the trust policy's line for the new command.

- Enter in the middle of a very long non-ASCII line (19.7 ms at 2,000,000): `Indent.insertNewline` builds
  the character lists of the line's two parts and `opensBlock` trims a list of the left part. A byte-level
  version needs String facts about `dropWhile` and trimming that Lean's library does not state.

## Inventory

In numbers (129 rows): done already 54; fixed in this batch 11 (6 of them in part); not a defect 13; needs the
owner's decision 22; deferred 32 (to the testing round 24, to the fork lane 5, to other lanes or R8-CL1 3); open 1
(row 49, the project TeX macros).

Sources: BUGS (`docs/qa/BUGS.md`), S-WP8-x (that batch's status file), LEFT (the overseer's leftovers list),
IDEAS (the overseer's ideas list), HO (`docs/HANDOFF.md` "Carried to round 8"), P7 (`docs/PLAN-7.md` 3.14), OL
(`docs/qa/round8/OWNER-LIST.md`), D108/D113/D114 (`docs/PLAN-8.md` decisions). The draft was collected by the Sonnet
subagent from those sources and checked against the code; rows 1, 29, 30, 95, 110 and 120 and rows 125-129 are this
batch's.

| # | Item | Sources | Verdict | Evidence, or why |
|---|---|---|---|---|
| 1 | Typing on a very long line: 2,000,000 non-ASCII characters 8.3/37.7/6.4 ms, 20,000,000 ASCII 9.9 ms, 20,000,000 non-ASCII up to 209 ms (budget 8 ms) | S-WP8-I5b (B1), OL 2.5, HO, P7, IDEAS | fixed in this batch (in part) | typing and Backspace mid-line 22.2 -> 5.7 / 6.0 ms at 2,000,000 non-ASCII (`c2661792`); Enter mid-line 19.7 ms stays open (deferred: `Indent.insertNewline`'s lists, see Open); 20,000,000: bounded by the copies (ASCII, 9 ms) and the invisible scan's byte pass (non-ASCII, 40 ms) |
| 2 | Line storage cost on 500,001 lines: a key at line 1 does three linear passes (LineDiff walk, array copy, free) | S-WP8-I5b (B3/B4) | needs the owner's decision | question 7 |
| 3 | First key of an undo step on 500,001 lines (11-13 ms) | HO, P7, S-WP8-I5 (step 3 not done) | done already | `R8-I5b` part B2: history keeps `LineChange`, not snapshots (`Ideil/Core/LineChange`, `LeanTests/UndoSteps.lean`, proofs `undo_record` etc.); 3.8 ms vs 4.4 ms, 200 steps kept instead of 3; BUGS R8-I5b-01. The 11-13 ms was not reproduced on main. |
| 4 | Long-line marker: a press shows the whole line (1.8) | D108, OL 1.8 | done already | `3a0e03c2`; `LeanTests/LongLine.lean` (+ `.timing`); `renderAll` in `Ideil/UI/DisplayMap.lean`/`Update.lean`; decision `WP8-R8-I6a-owner-list.md` item 7. |
| 5 | Cursor line outline drawn over text / left edge erases a glyph overhang; outline in the unfocused group; outline on the text's edge (1.10, 1.11) | LEFT (FX11), D108, OL 1.10-1.11 | done already | FX16b `01edeef7` (four 1-point edges, no glyph covered), then `1203b82e` (left edge on the text's edge, unfocused group); `LeanTests/VisibleDefects.lean`; goldens re-recorded (`d600649e`, `b170fa55`, `f87a439e`); `pane_math` re-baselined `11eee6a9`. |
| 6 | C1 controls: U+0085 only as U+FFFD in the app's editor (1.10) | D108, OL 1.10 | done already | `1203b82e`; terminal UI keeps U+FFFD for all (SECURITY S-14 reason in `WP8-R8-I6a-owner-list.md` item 8); `VisibleDefects`. |
| 7 | Find widget in a narrow group (1.10: may run past the group's edge, cut there) and the earlier QA10-FX1306 | D108, LEFT (FX13), HO, P7, BUGS QA10-FX1306 | done already | `PxFind.fit` (`Ideil/UI/PxFind.lean` line 55: runs past the editor's left edge, clipped to the group, hit targets cut); FX16b `2bfeaaaf` then `1203b82e`; `VisibleDefects` "find: ..."; flow `chrome_v3_mouse` presses the x. |
| 8 | OUTLINE section can be any height (1.6) | D108, OL 1.6 | done already | `09a8fa2a` (sash in points, kept folded and in the session); `LeanTests/OutlineSash.lean`; hit digests re-recorded `be6b34e4`. R8-I2b added the automatic height in points (`State.outlineAutoPt`). |
| 9 | OUTLINE wheel position never returns to following the cursor (FE18) | LEFT | done already | FX16b item 5 `bd96d8f8`: Follow Cursor off as in VS Code (`outlineStays`); pty 44, 45, 73, 95 OK. |
| 10 | OUTLINE wheel position is global, not per document (a new tab keeps the old position clamped; VS Code starts at the top) | LEFT (After FX16a/b), HO, P7 | deferred to the testing round | cosmetic (the OUTLINE section starts at the old wheel position, clamped); no data at risk |
| 11 | OUTLINE section missing a declaration on the external route (scenario 95 fails on content 4 of 12 under load) | LEFT (FX11) | done already | BUGS RV-SC-A4 (FX-SC): the failure was the scenario reading the row the one-time banner covers; the outline held every symbol. Scenario `tests/scenarios/95_outline_external.txt` at 180 columns. Not a product defect. |
| 12 | Scroll bar track press pages, VS Code jumps to the pressed place (FX-FE2 note) | LEFT | done already | FX16b item 6 `387a0cf6`: `Scrollbar.jump`, `trackJump`; flow `targets_mouse`. |
| 13 | SplitView.layout with saved proportions all 0 is path-dependent (TR13) | LEFT | done already | BUGS QA10-RVFE2-TR13 (FX-FE2 `d96b3a76`: `proportionalOf` saves an even split; session-file test). |
| 14 | Page Down from the top moves the caret a page and the view one row | IDEAS (QA-FE2), HO "Feel", P7 | deferred to the testing round | VS Code's record exists (69 px); a feel row for the testing round's comparison, no data at risk |
| 15 | A maximised panel keeps its height when the window grows; the infoview's width changes by a few points across zoom levels | IDEAS (QA-FE2), HO, P7 | needs the owner's decision | question 14 |
| 16 | Config saves cost about 10 ms on the main thread (move `saveConfig` to a job) | LEFT, IDEAS (QA-FE2), HO, P7 | deferred to the testing round | a 10 ms main-thread write on a settings change, not per frame; the durable writer must stay synchronous until a job is shown to keep its order |
| 17 | Markdown preview re-lays its rows every frame while `md.width` differs by one column from the text area's | LEFT (FX-TX2), HO, P7 | deferred to the testing round | read from the code, not reproduced; a measurement first |
| 18 | Ctrl-Cmd-F opens Find instead of full screen (the GUI folds Ctrl and Cmd into one modifier bit) | BUGS QA6-120 | deferred to the testing round | needs a key bit through the C layer and the key map; Ctrl-Cmd-F is also reachable from View > Enter Full Screen |
| 19 | QA3-01: Ctrl-E counter counts warnings and infos ("build 3/3" next to "1 error") | BUGS QA3-01 | deferred to the testing round | a counter's wording; the jump itself is right |
| 20 | QA3-02: build panel is mostly Lake noise on a Mathlib project (module-system warnings push the error out) | BUGS QA3-02 | deferred to the testing round | a filter of Lake's notices needs the testing round's projects to decide what is noise |
| 21 | QA2-09: a panic under the external engine fills the 3 message rows with the backtrace | BUGS QA2-09 | deferred to the testing round | the external engine is not the default; a run on it there |
| 22 | Build output lines appear on the next 2 Hz background frame once input is idle (VS Code: at once) | IDEAS (QA-FE1) | needs the owner's decision | question 8 |
| 23 | Split Editor opens an untitled tab in the new group; closing the last tab leaves an untitled tab; at most two groups (VS Code differs) | BUGS QA8-319 | needs the owner's decision | question 9 |
| 24 | Whole key frame with the chrome on 10.7 ms vs 8; the named-targets file written every frame | IDEAS (FX-END), HO, P7, S-WP8-I5 | done already | `Backend.wantsTargets` (`IdeilGui/Backend.lean:258`, `Script.lean:392`), `LeanTests/TargetsFile.lean` (planted fault caught); key frame 5.65 / 8.34 ms median / p95 at scale 1 (S-WP8-I5). Re-confirm on a quiet machine with row 27. |
| 25 | Idle CPU (M9) | HO, P7, S-WP8-I5 | done already | `LeanTests/IdleFrames.lean`; 0.5 % vs 1.7 % (VS Code), decision `WP8-R8-I5-idle.md`. Figures taken at load 5-9; see row 27. |
| 26 | M5 elaboration and text (Go to File Enter to text) | HO, P7, S-WP8-I5, S-WP8-I5b | done already | `GlyphWarm` (`b8865fa6`, `38233057`): text 11.0 ms vs 38 ms; later-open elaboration 4.1-4.6 s vs 7.8 s; first open 16.0 s = parity; runner starts at Enter (`ac449f4a`). |
| 27 | Parity and timing rows that need a quiet machine: M3 medians and woken input, M6, M10 (goals beside 24 burners 1.26x vs 1.2x), M11, TH18 timing rows, FX16b's embed row, FX7's keys during background lexing, SC1's rest (`PASS-SC1.md`), 50k first frame | LEFT, HO, P7, S-WP8-I5, S-WP8-I5b, S-WP8-FXD | deferred to the testing round | quiet machine |
| 28 | TH18's embed row at the 0.5 ms edge: make the measurement robust | LEFT | done already | FX16b item 8: 160 paired runs, median of differences (`ThBudget.pairedDiffs`), `Support.runUnitNow` (lock, retry, not comparable above the load limit). Only the quiet-machine reading remains (row 27). |
| 29 | Theme designer: `z` after `m` (10 ms), `s` to a new scene (14-15 ms), the frame applying a job's answer (8-17 ms) above the 4 ms rule in the real app | LEFT (After FX-BN), HO, P7 | fixed in this batch (in part) | the rules' slot table (`dd1a5bbd`) cut the Check page's keys (2560 x 1440: 3.58 -> 2.56 ms); the real app's `z`/`s`/answer frames not re-measured (testing round) |
| 30 | Live frame's composition cost during a resize drag could be cut further | S-WP8-I2b ("Not run") | fixed in this batch | shapes batched, one shader through the replay (`5d4ace85`): designer 9.4 -> 2.9 ms at 1500 x 894, 11.0 -> 4.5 ms at 2540 x 1374 |
| 31 | Memory per regeneration of a large generated site | LEFT, HO, P7, BUGS QA10-QABP-05 | deferred to the testing round | memory, not correctness; `Serve.respond`'s type is read by the proofs and three test modules (a change for one owner) |
| 32 | Scroll bars in quick pick, pickers, Library page, designer list (1.7) | D108, OL 1.7, S-WP8-I6a (item 4 "not done") | done already | `2a058c62`, `6ef7e74d` (one `ListSlider` model in points); `LeanTests/ListSliders.lean` (planted faults caught); S-WP8-I3 table. |
| 33 | Restricted banner reads a theme's `banner.*` keys; panel tab overflow menu (1.15b) | D108, OL 1.15, S-WP8-I6a (item 9 "not done") | done already | `3ff752f6` (`chrome.banner`, `chrome.bannerIcon`; `LeanTests/BannerSlots.lean`), `c371e968` (`LeanTests/PanelOverflow.lean`). |
| 34 | Folder git colour = most important child's (1.11) | D108, OL 1.11 | done already | `1203b82e`; `Unit: U6: dirMarksOf`; precedence conflict > deleted > modified > added > untracked (not checked against VS Code's source: decision item 9). |
| 35 | Status bar hidden by default (chrome items) | S-WP8-I3 | done already | `b0694193`..; `StatusBarHidden`, scenario 148, flow `status_bar`, goldens `v3_7`/`v3_8`. Remaining: no check mark on View > Status Bar, list sliders without a fade (see row 36). |
| 36 | Defaults taken pending the owner's review: no View > Status Bar check mark (needs Objective-C), list sliders shown while the pointer is over the list (no fade), a track press centres the thumb; the glyph warm-up block; divider/spacing/animation defaults of blueprint blocks; stay-restricted/Esc/trust defaults; undo 1000 steps | S-WP8-I3, S-WP8-I5b, S-WP8-C1, S-WP8-I6a, S-WP8-I2/I2b, S-WP8-P4, S-WP8-FXD | needs the owner's decision | questions 3 and 5 |
| 37 | Resize flicker: the owner's hand test (drag edges, zoom, full screen; trackpad vs mouse; another display or scale; spaces) | S-WP8-I2, S-WP8-I2b ("Not run", "For the owner") | needs the owner's decision | the owner's hand test |
| 38 | Follow macOS Appearance kept across launches (114f) | D114 | done already | `c900d0b6`; `LeanTests/FollowAppearance.lean`. |
| 39 | Status bar press on its middle does not close an input prompt (QA10-FX1307) | LEFT, HO, P7, BUGS | not a defect | BUGS FX16b: the `Ln, Col` item reopens Go to Line as in VS Code; empty middle closes (`promptOutsidePress`). |
| 40 | Press on the infoview's "All messages" heading does nothing in the GUI (QA10-FX1305) | LEFT, HO, P7, BUGS | not a defect | Did not reproduce (11 + 6 hidden runs, 17 earlier); flow `infoview_click` now expects the expansion and fails with the screen in its log if it returns. |
| 41 | Dark Lean code on a dark panel in generated sites with Verso theme on Auto and IDEiL Dark | BUGS R8-P5-01, S-WP8-P5 | deferred to the fork lane | fork CSS |
| 42 | QA6-102 macOS Documents privacy prompt blocks workers (hint and mitigation in; the prompt itself is the user's) | BUGS QA6-102 | needs the owner's decision | the owner's hand test with a Documents path |
| 43 | Find in Files searches as you type, 300 ms after the last key (1.1) | D108, IDEAS (FE16, QA-FE1), HO, P7, OL 1.1 | done already | `7bfcd61d`; `Search.typeDelayMs = 300` (`Ideil/UI/Search.lean:96`); `LeanTests/SearchOnType.lean`; scenario `147_search_on_type.txt`; `64672c00` Enter always searches again. |
| 44 | Go to Symbol in Workspace waits 200 ms, one search at a time (1.2) | D108, IDEAS (FE16), HO, P7, OL 1.2 | done already | `7bfcd61d`; `wsDelayMs = 200` (`Ideil/UI/QuickPick.lean:218`); `LeanTests/WorkspaceSymbols.lean`, `SymbolTiming.lean`. |
| 45 | Full Unicode case folding in search and smart case (1.9) | D108, OL 1.9 | done already | `2826297f` (generated simple folding table, `Ideil/Core/CaseFold`, `Regex`); `LeanTests/SmartCase.lean`; decision `WP8-R8-I6a-case-folding.md`. |
| 46 | Locale-aware tie-break between equal names | IDEAS (FE16), HO, P7, OL 1.3 | not a defect | Decision 109 keeps 1.3 as IDEiL does it. |
| 47 | Go to File on a file open in the other group focuses that group's tab (VS Code: opens it in the active group) | IDEAS (QA-FE1), HO, P7, S-WP7-FX-FE1b note | needs the owner's decision | question 10 |
| 48 | `Complex.exp` missing from Go to Symbol in Workspace (irreducible_def not in `.ilean`) | IDEAS (QA-FE1) | not a defect | Lean's own server misses it the same way. |
| 49 | Read a project's own TeX prelude (`Contents/TeXPrelude.lean`, `blueprint/src/*.sty`) for the editor, hovers and infoview math (136 of 146 rejected formulas) | IDEAS (QA-TX), HO, P7 | open, see Open | the pinned LeAnTeX takes `Settings.macros`; the reading job was not built in this batch |
| 50 | The math scanner pairs `$` across a closing `$` after a space or a line break and reads code in comments (7 cases) | IDEAS (QA-TX), HO, P7 | deferred to the testing round | seven scanner cases; the preview shows the source when a pairing is wrong (no data at risk) |
| 51 | Unbalanced braces in the source (2 Mathlib formulas) | IDEAS (QA-TX) | not a defect | A source error; rejecting the formula and showing its source is the intended answer. |
| 52a | A large NEGATIVE kern lays a glyph about 4.29e9 hundredths away (LeAnTeX caps from above only) | LEFT (After FX-BN), HO, P7 | deferred to the fork lane | LeAnTeX (private), a pin move |
| 52b | Name LeAnTeX and its KaTeX-derived MIT notice in Credits; publication of LeAnTeX | IDEAS, OL 3.5-3.6 | needs the owner's decision | release audit |
| 52c | LeAnTeX pin not moved after R8-P5 Part B (`b5bf344` on LeAnTeX main) | S-WP8-P5 | needs the owner's decision | pin move |
| 53 | Memory per regeneration of a large generated site: `Serve.respond` reads a file whole and joins head and body into a second copy; the graph page refetches its data | LEFT, HO, P7, BUGS QA10-QABP-05 | deferred to the testing round | as row 31 |
| 54 | A `vbp` crash in the Blueprint QA's runs (crash reports `vbp-2026-11-14-0138*.ips`): find the input | LEFT (FX13), HO, P7 | deferred to the testing round | the reports are in the owner's folder (read-only here); a reproduction needs the QA pass's inputs |
| 55 | Fork follow-up: contents backdrop's click bound from the page script, not an inline handler | LEFT (FX-BP), HO | done already | `docs/research/round8/FORK-INVENTORY.md:86` lists it among the sbs changes (head `cd3f3c51` pinned). Not verified in the fork itself (outside the worktree). |
| 56 | Fork follow-up: a `vbp code-site` option that takes the reason the headline was not compared | LEFT (FX-BP), HO, P7 | deferred to the fork lane | Not in FORK-INVENTORY or any WP8 status; IDEiL still replaces the headline band itself. |
| 57 | Decision 112: the generator switches to PILean's layered layout when ready and measured (`dot` stays optional) | D112 (PLAN-8), S-WP8-P5 | deferred to lane 2 | decision 112: switch when PILean's layout is measured |
| 58 | R8-D1: verso pull request held (`sbs-main` only local, `main` not synced); subverso and verso-blueprint PRs open, not merged | S-WP8-D1, IDEAS (upstreaming) | needs the owner's decision | held by the owner's rule |
| 59 | Fork test and browser runs not done: subverso's full test driver (needs every demo toolchain), verso-blueprint schema check and browser tests, verso browser tests; side-by-side in WebKit/Firefox; print only emulated; screen-reader output | S-WP8-D1, S-WP8-C1, S-WP8-FXD | deferred to the fork lane | fork suites |
| 60 | The manual's blueprint pictures (`manual/static/shots/blueprint-{light,dark}.png`) are stale: they show the home page and the old look, no node | LEFT (DOC5), S-WP8-C1 | deferred to the testing round | needs a built blueprint site for the shots |
| 61 | Fork defaults for the owner: divider, spacing, 200 ms animation, target tint; open question 1 of C1 | S-WP8-C1 | needs the owner's decision | fork defaults |
| 62 | `aria-expanded` on a native `<summary>`: redundant or not (no specification text offline); verso-slides not linked at all (needs a verso-blueprint without its `Slides` modules); cause of 37/90 missing-file reports (explained as the fresh-worktree `LAKE_RESTORE_ARTIFACTS` issue, documented in the fork's `AGENTS.md`) | S-WP8-FXD | deferred to the fork lane | Fork-side; none needs IDEiL code. |
| 63 | Blueprint commands act on the open folder, not the active tab's Lake workspace | S-WP8-L1 | needs the owner's decision | question 1 |
| 64 | A first build of a new blueprint whose project lacks the forks (Lake fetches them) was not run (no network) | S-WP8-L1 | needs the owner's decision | a network fetch (metered) |
| 65 | `Create from Code` (BP6) | HO/P7 "moved by Eric" | done already | `08de19d0` (R8-L1), `LeanTests` stub checks, scenario, GUI flow, `scaffold_build.sh`. |
| 66 | Verso-slides' seven theme fonts out of the bundle (decision 111) | D111, OL 3.2 | done already | `c9ef222c` (`slim_slides` in `scripts/generator-build.sh`, `slide_font_problems` in `scripts/bundle-app.sh`; dylib -1.57 MB). |
| 67 | verso-blueprint's missing LICENSE; Graphviz WASM under EPL; GMP/LGPL; `dot` stays optional | D110, D113, OL 3.1, 3.3, 3.4, 3.7 | needs the owner's decision | release audit |
| 68 | QA10-RVBP-A6: the code-site parsers still use `while` loops | BUGS | deferred to the testing round | loops that advance (no `partial`); a style change, no defect shown |
| 69 | QA8-206: the freshness fingerprint's size+mtime prefilter misses a same-size same-mtime change | BUGS | not a defect | Documented limit (`docs/decisions/WP5-B9-freshness.md`); remedy Blueprint: Rebuild (force). |
| 70 | PV4: per-file hashes of the manual in `BUILD-OUTPUTS.json` so Verify This Build names the changed page | IDEAS (PV4), HO, P7 | deferred to the testing round | Verify This Build names the manual's tree today; per-file hashes are a release-audit refinement |
| 71 | TX7 (build-time HTML in the forks), LB4 (Mathematics in Lean, one fetch and its pin) | IDEAS, HO, P7, PLAN-8 R8-L1/R8-T2 | deferred to lanes 2 and 3 | TX7 and LB4 have their own lanes |
| 72 | Builds started by hand run at normal priority (114a) | D114 | done already | `d000cebd`; `LeanTests/SpawnClass.lean`, `B9Fresh`, engine suite `--spawn-class`. |
| 73 | Infoview says "Waiting for Lean..." (114b) | D114 | done already | `d000cebd`; `LeanTests/GoalsWhileChecking.lean` (supervised and external). |
| 74 | Terminal `lean`/`lake` follow the project's toolchain once trusted (114c) | D114 | done already | `a9182166`; `LeanTests/TermToolchain.lean`; `t1b.sh launch-elan`; non-author security re-check in S-WP8-I6a (fixes `c900d0b6`); SECURITY S-26. |
| 75 | "Stay restricted" remembered per folder (114d) | D114 | done already | `a9182166`, `face628c`, `31ff6c91` (proof `remembers_iff`); `StayRestricted`, `WorkspaceTrust`, fuzz `trust-records`; SECURITY S-27. |
| 76 | Help > Documentation opens the manual with books linked (114e) | D114 | done already | `001b9b27`; `LeanTests/DocsBooks.lean`, `DocsButton.lean`; the links work only where books are served (decision item 5). |
| 77 | A pressed `mailto:` link reloads the tab's page first (the one-condition Objective-C change) | LEFT, HO, P7 | needs the owner's decision | question 11 |
| 78 | Quit request at log-out needs a few lines of Objective-C | IDEAS (TR15), HO, P7 | needs the owner's decision | question 2 |
| 79 | QA10-QATR1-02: Scratchpad input at a quit when no recovery copy can be written (OL 2.2) | OL 2.2, LEFT (QA-TR2 note) | done already | FX16a `State.scratchUnkept` / `quitNames`; `LeanTests/UnsavedWork.lean:91,106`; `t1b.sh hotexit-quit`. Owner list row is stale. |
| 80 | OL 2.1: spaces of other widths in names (hair space) | OL 2.1 | done already | FX16b `Invisible.isOtherSpace`, `Screen.safeText` shows U+00A0, U+2000-U+200A, U+202F, U+205F, U+3000 as `␣` in pixel chrome; `LeanTests/VisibleDefects.lean:295-310`. Cells keep a blank by TR14. Row is stale. |
| 81 | Choosing a menu command while the trust prompt is up closes it without recording | LEFT | done already | FX-TR2c item 8b (`docs/status/WP7-FX-TR2c.md:21,53`). |
| 82 | S-1 (workspace trust chokepoint "off by default until TR8") | BUGS | done already | Later rounds: TR7 prompt and banner, `Ideil/UI/TrustPrompt.lean`, TR9 product build; the BUGS row's text is stale and should read fixed. |
| 83 | SECURITY.md fixed-in rows for S-3, S-4, S-5, S-6, S-8 pointing at FX-TR1 | LEFT | done already | `docs/research/round7/SECURITY.md` rows 104-109 name FX-TR1. |
| 84 | RV-TR1-B7: the flood half of S-6 has no test | LEFT, BUGS | done already | FX16a `ideil_gui_webview_flood` (`c/ideil_gui_testhooks.c`), step `web <id> flood`; `t1b_web_gate.txt`. |
| 85 | QA10-EN7-02: Lake's `setup-file`/`lake env` up-to-date check slows an engine start under disk load | BUGS | not a defect | Mitigated (4 threads, utility class, first file only, retry message); going further means IDEiL judging up-to-dateness itself (stale `.olean` risk): owner's call if wanted. |
| 86 | Verify This Build's limits: it does not protect against someone who can write the app and re-sign it (ad hoc signature); is that the claim the dialog and the manual should make? | LEFT (After FX-BP2), HO, P7 | needs the owner's decision | question 12 |
| 87 | Unplanned ~1.3 MB git lazy fetch by `generator-build.sh` on a partial clone | LEFT (information) | done already | Script skips partial clones and sets `GIT_NO_LAZY_FETCH=1` (`scripts/generator-build.sh:92-94`). |
| 88 | Kept-as-built small defaults (decision 109 and the other fourteen of 114) | D109, D114 | not a defect | Decisions to keep; nothing to build. |
| 89 | `ideil-engine-test --auto-blueprint` red since FX-TR2b (child engine restricted) | LEFT (FX-BP) | done already | FX16a step 2: the check writes the trust record into a scratch `IDEIL_HOME`; 48/0. |
| 90 | Golden `v3_6_find` contains the stray caret | LEFT | done already | FX16a `57986fbc`; BUGS QA10-FE903. |
| 91 | FEATURES rows 1037/973 name renamed flow files; feature-coverage red | LEFT | done already | Main is green on `qa.sh --quick` (S-WP8-I5b Part A item 9 `QA PASS (quick)`); FX-S2 fixed the 12 mis-filed rows. |
| 92 | `t1b.sh mailto` compares the opener's log by order | LEFT | done already | `tests/gui/t1b.sh:113-115` sorts first. |
| 93 | `accept.sh --selftest` not wired into a qa stage | LEFT | done already | `scripts/qa.sh:154` stage `accept-selftest`; also `scripts/batch-gate.sh:208`. |
| 94 | `docs-shots.sh` with no names ends FAIL (runs a gui-smoke flow) | LEFT (DOC5), BUGS QA10-DOC501 | done already | FX16a item 9: mouse-only flows skipped (`scripts/docs-shots.sh:9`). |
| 95 | Crash reports of children IDEiL starts itself (workers, Lean server) still land in the owner's DiagnosticReports during suites | HO, P7, PLAN-8 R8-I6 | fixed in this batch (in part) | test build's `keepCrashPorts` (`e1f382c3`): IDEiL's own children keep a test's quiet handler; QA1-01/QA1-05: 4 crashes answered, reports 331 -> 331. The engine's own children: owner's question 6 |
| 96 | Research probes `docs/research/round7/c/probe/*.lean` (3 files; 15 style violations) | LEFT, HO, P7, S-WP7-CL2 | deferred to the testing round | research probes outside the style gate; move or fix at the clean-up (R8-CL1) |
| 97 | Two `SorryImport` tests of verso-blueprint need GNU coreutils and bash 4+ first on `PATH` | LEFT, HO, P7 | done already | In `docs/AGENT-RULES.md` "Forks". |
| 98 | Suites not run in the round-8 batches: `qa.sh` full, `accept.sh`, GUI smoke/regress as a whole, a visible golden run, stub/unit/engine suites as a whole, `bundle-books`, the product bundle by hand | S-WP8-E1, S-WP8-I1, S-WP8-I2, S-WP8-I3, S-WP8-I6a | deferred to the testing round | the testing round runs them |
| 99 | Two crash reports of an earlier wincap build and ~8 GB of recordings (`/tmp/r8-i1-*`) | S-WP8-I1 | needs the owner's decision | question 13 |
| 100 | `FEATURES.md` / `BUGS.md` union merge does not catch two different edits of one row | S-WP8-E1 | not a defect | Recorded default; the rule "take main's side in a row another batch owns" stands. |
| 101 | The fork's `lake test` failed on a fresh worktree (missing `.olean` of the library) | S-WP8-D1, S-WP8-FXD | not a defect | Cause found: `LAKE_RESTORE_ARTIFACTS=false` in the wrapper; the fork documents `LAKE_RESTORE_ARTIFACTS=true scripts/lean-low-priority lake test` (`AGENTS.md`). |
| 102 | QA10-DOC502: `Screen.putStr` docstring said controls show as spaces | LEFT (DOC5) | done already | FX16a item 9; `Ideil/Term/Screen.lean:571` (no stale text). |
| 103 | `docs/MAC-APP.md` and `docs/QA-GUI.md` carry history and package ids | LEFT (DOC5) | done already | Only decision-file citations remain (`grep` for FX/WP/QA ids shows 3 and 11 hits, all `docs/decisions/WP...` links); no changelog remarks found. |
| 104 | DM2's decision cites reference mock-ups that are not in the repository | LEFT | done already | `docs/decisions/WP7-DM2-blueprint-art.md:4` now says `docs/qa/round8/dm/README.md` tells where they are kept (git-ignored PNGs). |
| 105 | `IDEIL_GENERATOR_SOURCES` documented in the reboot recipe | LEFT (After FX-BN) | done already | `docs/HANDOFF.md:60`, `docs/MAC-APP.md:18`, `docs/PLAN-6.md:362`. |
| 106 | QA evidence in the repository is text only (OL 2.7) | OL 2.7, D113 | not a defect | Decision 113: stays text only. |
| 107 | `docs/AGENT-RULES.md` still says "No global input tap" without the `edgedrag` exception | S-WP8-I1 | done already | `AGENT-RULES.md:233-235` names the guarded exception. |
| 108 | CL3 notes: `pkill -f` not even on a unique scratch path; lane set-up checks the LeAnTeX folders' revision | LEFT | done already | `AGENT-RULES.md:164` and `:67-68`. |
| 109 | QA9-312 (round numbers and package ids in build targets and test names) and CL1 (import narrowing, test renames) | BUGS QA9-312, PLAN-7 3.14 (decision 100), PLAN-8 R8-CL1 | deferred to R8-CL1 | planned alone and last |
| 110 | PV2: the manual's plain spans to checked roles | HO/P7 "moved by Eric", PLAN-8 R8-I6 | fixed in this batch | 869 -> 1 plain spans (the one cfun the ledger lists twice); every chapter gated (`64de727e`) |
| 111 | Docs once at the end of round 8; hand checks of `docs/NIGHT-REPORT-7.md` (g) | HO, P7 | needs the owner's decision | the owner's hand checks |
| 112 | `putSorted` result is sorted | IDEAS (TR13), HO, P7 | deferred to the testing round | a proof candidate; behaviour tested |
| 113 | `link?` acyclic | IDEAS, HO, P7 | deferred to the testing round | a proof candidate; behaviour tested |
| 114 | `translate` composition up to "draws the same" | IDEAS, HO, P7 | deferred to the testing round | a proof candidate; behaviour tested |
| 115 | Split view resize and sash rules | IDEAS, HO, P7 | deferred to the testing round | a proof candidate; behaviour tested |
| 116 | Every response of the site server carries the content policy | LEFT (FX-BP), HO, P7 | deferred to the testing round | a proof candidate; the content policy is tested on every response kind |
| 117 | OL 2.3: only the `#@` recipe lines of a designer-written theme file edited by hand: the recipe wins | OL 2.3 | done already | FX-THb (`Ideil/Project/ThemeFile.lean:46`, `#@ digest` with two digests); `LeanTests/ThFile.lean:142`, `Fuzz/Project.lean:526`. Row is stale. |
| 118 | OL 2.6: freshness fingerprint leaves out the files the stats page reads | OL 2.6 | done already | BP4 `3ec33103` (`BlueprintCache.statsInputs`, `statsChapter`, `Ideil/Project/BlueprintCache.lean:43,305-314`); `LeanTests/BlueprintFreshness.lean:565`, `TreeWalks.lean`. FX-BP kept it. Row is stale. |
| 119 | OL 2.4 (fallback server for a missing toolchain) | OL 2.4, D113 | not a defect | Marked stale by decision 113. |
| 120 | OL 2.5 (long-line key cost) | OL 2.5, D113 | fixed in this batch (in part) | as row 1 |
| 121 | 17 colour slots wait for features IDEiL lacks (peek view, sticky scroll, code lens, rulers, symbol occurrences, dropdowns, notification header, hint diagnostics, ignored files in the tree) | IDEAS (TH12), HO, P7 | needs the owner's decision | new features (peek view, sticky scroll, ...) |
| 122 | QA6-514: a tab switch re-elaborates the file | BUGS QA6-514 | done already | Superseded by EN6 (`Ideil.Engine.Pool`, BUGS QA10-EN6-01, `LeanTests/DocumentPool.lean`); parity M12: 0 of 4 re-elaborations after switches. The BUGS row still reads "deferred" (stale). |
| 123 | "The large-graph view" named in PLAN-8 R8-I6's carry-over | PLAN-8 R8-I6 | deferred to the testing round | needs a built 2,866-node site and a page-timing run in the web view; not measured here |
| 124 | R8-P4: an SVG file still opens as text (no SVG image tab); no play/pause for animated SVG | S-WP8-P4 | needs the owner's decision | an SVG image tab kind |
| 125 | Round-8 upstreaming plan (PRs inside the forks) | IDEAS | done already | `eric-vergo/subverso#1`, `eric-vergo/verso-blueprint#1` open (S-WP8-D1); verso held (row 58). |
| 126 | The 516 small defaults beyond the twenty of 114 | D113 | not a defect | Stay as built (decision 113). |
| 125 | `SymbolTiming` fails in whole-suite runs under load | overseer, the brief | fixed in this batch | its step-4 wait counted `asked.size ≥ 2`, which the opening's empty query and `"f"` already met; it now waits for `"fo"` itself (`SymbolTiming.run`: 8 copies at once, 8 pass, load 10) |
| 126 | TH18's timing unit at its 4 ms edge; fails at load 11-12 | the brief, overseer | fixed in this batch | the profile: two thirds of "Check f" in `ThemeSpec.get?`'s scan under `ThemeRules.declaredPairs`; a slot table built once (3.58/4.04 -> 2.56/2.81 ms); the unit's failures above load 8 not comparable (`capTimingLoad`) |
| 127 | M6 "Go to File Enter to its text" timed from the picker's opening | the brief | fixed in this batch | from a `probe file` step right before Enter: 92.6 ms against VS Code's 113 ms (hidden, load 3.5) |
| 128 | The terminal UI's mouse path to the panel's tabs with the status bar hidden | the brief | fixed in this batch | a right press on the panel header lists the tabs (scenario 149) |
| 129 | `Indent.backspace`, `insertNewline`, `newlineIndent` build the line's character list | overseer (review) | fixed in this batch (in part) | Backspace reads a slice through the hint (`backspace_def`); Enter open (see Open) |

## Run

- `bash scripts/qa.sh --quick` on the branch with main `464c1244` merged (load 4-9): every suite ok (unit 1,085;
  the stub suite's four shards 2,269 + 2,060 + 1,545 + 329, timing 81; terminal suite; engine 683; fuzz;
  auto-blueprint 54); the generated pages and two documentation lines failed (the proofs chapter, the API
  pages, the Non-Lean chapter, a role check that names the buffer's fields, a FEATURES row committed during the
  run). All regenerated or fixed, then the batch gate.
- `bash scripts/batch-gate.sh --id R8-I6 --targets "ideil ideil-gui ideil-test ideil-gui-test ideil-engine-test
  ideil-fuzz ideil-product ideil-gui-product" --units BufferSplit.run,LongLine.run,LongLine.timing,UndoSteps.run,
  SymbolTiming.run,ThCheck.run,ThBudget.timing,GlyphWarm.run --proofs --frames --manual --test
  live_present_check --test gui-regress --test "parity.sh --selftest" --test` (scenarios 149, 148, QA1-01,
  QA1-05): every step ok but `api` and `docs-coverage`; after `api-coverage.sh --update` and the coverage line,
  `batch-gate.sh --id R8-I6 --no-build`: BATCH GATE PASS. Not run there (qa.sh --quick stages, run above):
  auto-blueprint crashdump dmg-build engine-unit fuzz gui-<k> gui-timing provenance pty unit unit-timing.
- The review's differential editor test (`/tmp/r8-rva-report/RvaDiff.lean`) on the final buffer code: 160 runs of
  500 steps, 0 failures (and 480 runs of 500 on the first version of the hint).
- `tests/gui/flicker_check.sh .lake/build/bin/ideil-gui` on the display under the GUI lock, after main was merged:
  `flicker: PASS (25 drags, 2180 frames, 0 affected; control 2 of 2 drags affected)`.
- `tests/gui/live_present_check.sh` hidden: PASS (layer, swap, zoom).
- `scripts/parity.sh --only feel,launch` hidden (load 4.5-7.6; indicative until a quiet machine): every row passes;
  M1 121.8 / 120.8 live frames a second, 100 % one refresh apart; M3 keys p95 6.06 ms, median 4.83 ms; M4 launch
  316.5 ms. `--only big` (load 3.5): M6 open 92.6 ms against VS Code's 113; key work p95 5.55 ms; the
  declarations row at the file's start p95 8.58 ms (median 5.82), a miss reported as before.
- A 120 Hz display (8.3 ms a frame): a live frame's whole time with the theme designer is 7.2 ms median / 8.2 ms
  p95 at 2540 x 1374 points (at the edge), inside at 1500 x 894 (5.3 / 6.0 ms); a Lean file 4.3 / 4.9 ms at
  2540 x 1374.

## Not run

`bash scripts/qa.sh` (full), `accept.sh`, the GUI smoke suite, `parity.sh --rok` (no project run), a quiet-machine
run of the timing rows, the real app by hand.

## Defaults taken, pending the owner's review

- Project TeX macros were not built (see Open).
- The test switch for crash ports covers IDEiL's own children only (question 6).
- TH18's failures above load 8 are reported not comparable.
