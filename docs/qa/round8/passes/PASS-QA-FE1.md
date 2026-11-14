# QA pass QA-FE1 of round 7: Feel 1

Pass id: QA-FE1 (round 7 end batch). Tested commit: `9e5ab6b3` (main), test build of
`/Users/eric/Github/IDEIL-wt-qa2` (`lake build --wfail`, the test executables, the product executables).
Display: Apple M2 Ultra, built-in 120 Hz pacing (hidden background instances: `paced_hz` 120). Every GUI
run was a hidden background instance (`IDEIL_GUI_BACKGROUND=1` through `scripts/gui-drive.sh` or
`docs/qa/round7/tools/qa2_run.sh`) with a scratch home; no real input, no GUI lock taken, the VS Code copy
never launched, nothing downloaded. Timed stretches held `/tmp/ideil-timing.lock` (owner `QA-FE1`). The load
average (1 min) on this shared machine was 7 to 52 during the pass; every number taken above load 8 is
"to re-measure on a quiet machine". Evidence: `/tmp/ideil-qa/QA-FE1/` (to move to `docs/qa/round8/qa-fe1/`).

Scope: PLAN-7 3.9 row QA-FE1: the wheel path (FE5, FU1), frame pacing and idle cost (FE6), scroll kept on
resize (FE4), spawn classes and crash ports (FE7), the parity runner's feel rows (FE1, FE2), the Documentation
button, the Welcome mark and the logo (FE14, LG1); search and picker input (FE15) and Go to Symbol in
Workspace (FE16). FE3's harness was not run (by the brief).

## Verdict

Pass with defects: 3 x P2, 4 x P3 (QA10-QAFE1-01 to -07). The feel runner's gate passes; idle cost is
far inside its budget; descriptors and workers are stable over ten rounds of 20 tabs; the crash-port reset
works; cancel ends a build tree at once. The main defect: every menu command and most keys bring a
scrolled-away editor back to its caret (Toggle Panel, Toggle Sidebar, Toggle Infoview, Problems, the palette's
Esc), in the GUI and in the terminal UI, which is exactly the size changes FE4 was to keep the scroll through.

## Answers to the brief's questions

(a) Descriptors of the GUI held by its children (`lsof +fg` by pid, hidden instance on a scratch Lake project,
`a-descriptors/`): the engine worker (`ideil-engine-rt`), the build's `lake` and that build's `lean`
grandchild all hold the GUI's fds 8 and 9 (`AppleMetalOpenGLRenderer.bundle/.../default.metallib`,
`PixelConverter.metallib`, read-only) and 11 and 12 (the per-user Metal shader cache
`.../C/com.apple.metal/16777235_498/functions1.dat` and `functions1.lis`, open read-write with the `LCK`
flag). Nothing else of the GUI's: no pipe, socket, kqueue or the unix socket (those are close-on-exec or the
child's own). So AB1 is confirmed in the GUI too, two levels down, and the leaked files carry a lock.

(b) AB8 (`ab8/`): two tabs, two supervised workers, the shown tab switched every 6 s; thread priorities read
with `proc_pidinfo` every 3 ms (CLOCK_MONOTONIC_RAW, the frame trace's clock). From the press frame to every
thread of the newly shown worker (main thread excluded) at 37: with 32 default-class burners (each limited to
50 s), load 28 to 52: 86, 123, 142, 193, 215 ms and 103, 129, 179, 182, 241 ms (two runs); without burners,
load 26 to 44: 79, 137, 147, 148, 180 ms. No starvation of the 100 ms loop thread at the parked priority was
seen; the delay is the 100 ms period plus the GUI's own send. The old worker is parked 185 to 418 ms after the
press, so both run at 37 for about 100 ms. A first switch to a tab spawns its worker: active about 1.2 s
after the press.

(c) AB2 in the real app (`ab2/`, timing lock, load 15 to 25, scale 1, 1500 x 900 pt): frame work per
horizontal wheel frame (40 notches right, 40 back, 30 ms apart) and per live-resize frame (right edge -600 pt
and back, 60 steps 8 ms apart):

| first line | hwheel frame work (median / p95 / max) | live-resize frame work (median / p95) | live frame interval median |
|---|---|---|---|
| 200 characters | 4.3 / 5.2 / 6.0 ms | 5.3 / 14.0 ms | 6.6 ms |
| 200,000 | 28.5 / 31.4 / 33.5 ms | 25.0 / 30.9 ms | 26.3 ms |
| 2,000,000 | 411.5 / 662 / 662 ms (80 notches drawn in 11 frames) | 194.7 / 200.9 ms | 196.3 ms |

The cost is not only the clamp: with the 2,000,000-character line on screen a plain Down key costs 149 ms
(median, p95 454 ms) and a typed character 338 to 531 ms; with a 200-character line 4.8 ms. That part is
QA10-QAFE1-03.

## Findings

| Id | Sev | Title |
|---|---|---|
| QA10-QAFE1-01 | P2 | Menu commands and editor keys snap a scrolled view back to the caret (panel, side bar, infoview, Problems, palette Esc); terminal UI too |
| QA10-QAFE1-02 | P2 | Smart case ignores non-ASCII capitals: `Γ`, `Δ`, `Ω` also find `γ`, `δ`, `ω`; Replace in Files rewrites them |
| QA10-QAFE1-03 | P2 | A very long line makes every frame that shows it slow (keys, typing, wheel, resize, search rows) |
| QA10-QAFE1-04 | P3 | Go to Symbol in Workspace: two 100 ms polls between key and row (median 200 ms, up to 303) for a 7-28 ms search |
| QA10-QAFE1-05 | P3 | A killed editor leaves its build (lake and lean) running to its end |
| QA10-QAFE1-06 | P3 | Find in Files searches only on Enter (VS Code searches as you type) |
| QA10-QAFE1-07 | P3 | Wheel during a drag selection: the selection follows only on the next pointer move; a release snaps the view back |

Steps, expected, actual and evidence for each are in the structured result of this pass.

## Verdicts per area

A. Wheel and trackpad: pass with QA10-QAFE1-07. `scripts/parity.sh --only feel --gate`: `parity: PASS (8
failing rows checked, 12 reported, 13 not run)` (load 9.6 to 16). Through GLFW's input (`wheel` inject lines):
5 notches = 250 pt; nothing scrolls behind the command palette, Go to File, an open context menu or a dialog;
20 notches during a live resize = 1000 pt, all delivered; a tab switch then 10 notches scroll the new tab 500 pt
and leave the other at its place; 512 alternating notches (the hook's per-line limit) end where they began;
posted = delivered everywhere. Not run: Option and Shift with the wheel (the hook cannot hold a modifier), web
tab, momentum reversal on real hardware (owner's checks).

B. Pacing and idle: pass. M1 live frames 117.8 / s (c5) and 113.1 / s (c200), 75 to 80 % one refresh apart;
M2 a 120 Hz notch stream draws 116 / s; M3 input to swap 5.97 ms median, 10.74 ms p95 (n 53). Idle, 60 s each
under the lock, load 7 to 18: Lean file checked 0.47 %, infoview open 0.47 %, a web tab 0.30 %, the terminal
panel with a quiet `/bin/sh` 0.45 % of a core; 0 frames drawn in every minute; workers 0.07 to 0.10 %. The
terminal UI: 0.73 % of a core, 0 bytes written. Wakes: a goals answer wakes the loop; a build line shows on
the next 2 Hz background frame (8 to 463 ms after lake printed it; the documented `bgFrameMs` hold); a
workspace-symbol answer waits for the 100 ms poll (QA10-QAFE1-04).

C. Scroll kept on resize: window resize keeps the top line at start, middle, end and past the end, both
directions, with a split; zoom keeps the top line. Fails for the panel, side bar and infoview toggles and other
commands (QA10-QAFE1-01).

D. Spawned processes: pass with QA10-QAFE1-05. GUI 46, shown worker 37 (all threads but the main thread),
parked worker 20 (reader 31), `lake` and its `lean` children 20, the Lake lookup and `pgrep` 31. Cancel Build:
the tree is gone within 0.4 s (150 ms poll); quit with a build running: gone within 0.2 s. SIGKILL of the
editor with a build and two workers: both workers gone within 0.14 s, the build tree reparented to launchd and
ran to its end (about 38 s here, its `.olean` and `.trace` written). 20 tabs: 21 workers (with the base tab),
GUI descriptors 16 with one worker and 76 with 21 in each of ten rounds, no growth. The crashing stand-in
(`tests/pty/test_spawn_attrs.py` under `scripts/crashdump-check.sh run`): OK, 0 new dumps in Code's Crashpad
(48 before and after), no new report, nothing under the scratch homes.

E. Search and pickers: pass with QA10-QAFE1-02 and -06. Every regex metacharacter, a trailing backslash, an
unbalanced bracket, a 76-character Unicode query and a 100,000-character paste are taken literally; counts equal
`search_truth.py` on the pnt7 copy (up to the 20,000 cap) except the non-ASCII capitals. Regex mode: invalid
patterns are named (`missing ]`, `trailing \`, `bad (? group`); `(a+)+$` finishes in about 2 s. An older search
never shows under a newer one (six races, 0 to 300 ms apart). Files deleted and changed during a search: no
error, sane counts. Links: a link to a file inside is followed, nothing outside is listed or written; NUL files
skipped. Replace in Files: the open file in its buffer (undo works), a line changed on disk since the search is
skipped, other lines and appended text kept. Pickers: a 100,000-character paste costs 20 to 52 ms a frame.

F. Go to Symbol in Workspace: pass with QA10-QAFE1-04. Lands on the name in a never-opened file
(`Rectangle.lean` 40:5) and in the toolchain (`Nat.add_comm`, `Basic.lean` 158:19, read-only, no trust
question); 4.34.1 and 4.36 fixtures answer through the server (`source=server`, 154:19 and 158:19); the
missing-modules row says 130 on the copy (as recorded); a query with a space and one with dots work; at most
1,000 rows. Index load 5.1 to 10.0 s at load 14 to 22 (recorded 0.94 to 3.8 s). Restricted folder: the trust
prompt, then the index's rows are listed (no server runs).

G. Documentation button and Welcome mark: pass. At 640 x 420, 1440 x 900, 2560 x 1440 in all eight presets the
activity bar shows the item; with the side bar hidden at 640 x 420 a press opens the manual's tab; the mark
is dropped at the minimum size (as decided). `python3 -I scripts/mac-icon.py --check`: `icon-sync: PASS`. Flow
`docs_button`: pass. The manual on disk (`manual/_out/html-multi`, 04:54) predates this head's manual commits.

## Not covered

Option-wheel, Shift-wheel and real trackpad momentum (hook limits); wheel over a web tab (no real scroll reaches
a WKWebView in a hidden instance); wheel routing over the side bar, infoview, image tab and terminal (stub
checks and the feel pane scenarios cover them; not re-run here); the visible-window checks
(`a4_live_check.sh`, vsync); M10 on a quiet machine; git and generator scheduling classes (too short-lived for
the 150 ms poll); FE3's VS Code harness; `accept.sh` and `qa.sh` (not asked).

## Independent re-check

By an agent that neither found these defects nor wrote the code, on the same build: the test build of
`/Users/eric/Github/IDEIL-wt-qa2` at `9e5ab6b3` (no modified tracked files; `lake build --no-build ideil ideil-gui
ideil-engine`: all targets up to date, nothing rebuilt). Every GUI run was a hidden background instance, each under the GUI
lock (released between flows) with a fresh scratch home: `scripts/gui-drive.sh`, or `docs/qa/round7/tools/qa2_run.sh`
with `BIN` = the test build where a file had to open in place inside its project. The terminal UI ran through the pty
harness with `home_isolate.isolate()`. Test copy `/tmp/pnt7-qafe1` (APFS copy of `/tmp/pnt7`), scratch
`/tmp/qafe1-rc`; both removed at the end. Every project named the installed v4.35.0, and nothing was downloaded.
Evidence: `/tmp/ideil-qa/QA-FE1/recheck/d01` to `d07` (scripts, results, small shots, trace excerpts).

| Id | Verdict | Sev | Seen |
|---|---|---|---|
| QA10-QAFE1-01 | CONFIRMED | P2 | GUI: 2 of 2 for each of the 6 commands, the end case 2 of 2; terminal UI 3 of 3 |
| QA10-QAFE1-02 | CONFIRMED | P2 | 3 of 3 (search, Replace with the file closed, Replace with it open); the find bar too |
| QA10-QAFE1-03 | CONFIRMED | P2 | 2 of 2 key runs, 1 of 1 search-list run |
| QA10-QAFE1-04 | CONFIRMED | P3 | 1 run of 21 queries; 11 of 21 over 200 ms |
| QA10-QAFE1-05 | CONFIRMED | P3 | 2 of 2 |
| QA10-QAFE1-06 | NOT A DEFECT | (P3 as a feature) | as described, 1 of 1; the Enter-to-search prompt is the planned design |
| QA10-QAFE1-07 | CONFIRMED (selection), view jump not reproduced | P3 | selection 5 of 5; the jump back after release 0 of 3 |

**QA10-QAFE1-01.** The script of the steps (`resize 1440 900 pt`, `key C-Home`, `mouse wheel 60 15 40`, the command,
`probe message`), on big5k.lean: `sl` 111 → 0 (`sp` 200000 → 0) after Toggle Panel, Toggle Sidebar, Toggle Infoview,
View Problems, `C-j`, and the palette followed by Esc, in both tries of each. The caret on the last line: Toggle Panel moves
`sl` from 4958 to 4972 (2 of 2). The same snap also follows a bare Esc with nothing open and Cmd-C with nothing selected
(`Nothing selected`). Controls keep the scroll: a window resize (`sl` 111 → 111) and a zoom (`sl` 111). Shots
`d01/before-panel-small.png` (lines 112-155) and `d01/after-panel-small.png` (the panel open, line 1 at the top). Terminal
UI at 120 x 40 on a copy of big5k.lean: 10 SGR wheel-down events move row 0 to line 31, and Ctrl-B brings it back to line 1
(3 of 3). Read: `menuCommand` ends in `ensureVisible` on both arms (`Ideil/UI/Update.lean:404`, `:409`), and
`revealAfterKey` (`:342-346`) reveals after every key unless the focus was outside the editor both before and after. Not
part of this confirmation: the cell-path sash drags (`Ideil/UI/Reduce.lean:748`, `:756`, `:761`), which
`docs/decisions/WP7-FE4-resize-scroll.md` already records as left out. The pixel path (`State.sashDragTo`) does not
reveal.

**QA10-QAFE1-02.** On the pnt7 copy with README.md open: `probe search` gives `Ω 48`, `Δ 1403`, `Γ 502`, and `ω 48`. The truth
(`search_truth.py`, smart case): Ω 11, Δ 21, Γ 304; the lowercase ω 48, δ 1403, γ 502. Replace in Files `Γ` → `G` on
`-- Γ and γ`: the dialog reads `Replace 2`, and the file becomes `-- G and G`, both with the file closed (the disk path, no
undo in the app) and open (the buffer path, then saved). The find bar shares it: `Γ 1/2`, also with `.*` on, and `Ω 1/2`.
Cause, read and run: `SearchQuery.caseOn` (`Ideil/UI/Find.lean:86-88`) tests `Char.isUpper`, and the regex path tests
`Regex.hasUpperLiteral` (`Ideil/Core/Regex.lean:532`, `c.isUpper`). Lean 4.35's `Char.isUpper` is ASCII-only (`Ω Δ Γ É`
→ false, `d02/isupper.lean`), while `foldCase` (`Ideil/Core/Regex.lean:51`) folds Latin-1 and basic Greek. So a Greek or
Latin-1 capital leaves the search case-insensitive and folded. That breaks the rule of `docs/decisions/WP6-A3-regex.md`
("a capital letter in the query makes it case-sensitive"); VS Code's smart case also detects capitals by Unicode
(`toLowerCase() !== text`).

**QA10-QAFE1-03.** Files from `d03/gen.py`: line 1 is a comment of generated words, 2,000,000 or 200 characters long,
followed by 200 short lines. The steps' script ran at 1 px/pt, 1500 x 900 pt. Work = `ftc.w - ft.t0` of frames with input,
under the timing lock 07:38:54-07:39:40, load 11.9 to 14.7 (to re-measure on a quiet machine):

| Run | Key frames (n 40): median / p95 / max | Typing frames |
|---|---|---|
| 2,000,000 characters, run 1 | 151.9 / 226.7 / 332.9 ms | 525.5, 535.6 ms |
| 2,000,000 characters, run 2 | 151.5 / 225.5 / 344.0 ms | 520.8, 544.7 ms |
| 200 characters (control) | 4.8 / 5.3 / 5.5 ms | 7.5, 4.8 ms |

The search list: Find in Files `omega` in a folder with a 200,000-character line (3,613 hits on it), then 12 wheel frames
of 3 notches over the results: 215.4 to 243.3 ms each (median 220.4). Where the time goes, from a `sample` of my own
instance moving the caret on the 2,000,000-character file (`d03/sample-summary.txt`): several whole-line passes per frame.
These are lexing in `State.prepareFrameGroup` (`Lang.Scan.scanLine`), the math hit rectangles (`State.mathCellRects`,
`PxTargets.mathHits`, `VM.Hit.Map.lines`), `drawEditorLine`, `LineMap.identity` / `toBuffer`, `Brackets.matchAt` and
`Chrome.indentOf`, plus on keys `abbrevFresh`, `vertMove`, `ensureVisible` and `editorCellOff?`. The leaves are
UTF-8-to-list conversion, `List.length`, `toArray`, `charWidth` and allocation. `maxScrollCol` and `scrollColAllowed`,
which QA-FE1 named, run only for the horizontal wheel and the resize clamp. Such lines are met in practice: the rok5 copy
has 11 files outside `.lake` and `.git` with a line of 100,000+ characters (its built `blueprint-manifest.json`: 3,129,757).

**QA10-QAFE1-04.** On the pnt7 copy, Cmd-T, then a warm-up query that returns only after the index load (9.2 s here). Then
3 rounds of the 7 queries: BS, `probe tab`, type, `expect picksel = <top row>`. Stamps from `qa2_run.sh`, under the GUI
lock and the timing lock 07:42:21-07:42:52, load 22.8 to 24.3 (to re-measure on a quiet machine). Key to row: 106-301 ms,
median 201, and 11 of 21 over 200 ms. Key to request start: 0-102 ms, median 92. Search: 10-110 ms, median 19. Answer to
row: 25-102 ms, median 89. In every query, search time plus answer-to-row is about 100-110 ms. The answer is collected at
the poll tick 100 ms after the tick that started it, and the start waits for the next tick after the key, so totals fall at
about 105, 200 and 300 ms. Read: `hooks.poll` runs only when `now ≥ lastPoll + pollMs` (`Ideil/UI/App/Loop.lean:157-160`,
`pollMs` 100 from `IdeilGui/Loop.lean:739`). `pollWsSymbols` both starts and collects inside it
(`Ideil/UI/EngineBridge/Poll.lean:755`). `startWsSymbols` (`Ideil/UI/EngineBridge/Symbols.lean:76-122`) never calls
`answerWake`. The FE16 evidence README records the answer-to-row step (57-110 ms) as "frame pacing of a hidden instance";
the 100 ms poll is the cause.

**QA10-QAFE1-05.** A scratch Lake project, `d05/proj` (no dependencies, v4.35.0): `Fd.S1` and `Fd.S2` each run
`#eval IO.sleep 40000`, with A.lean and B.lean beside them. A hidden instance shows B (two workers), then Lean ▸ Build
Project; `d05/poll.py` sends SIGKILL to the GUI pid only, 2 s after `lake build` appears. In both runs the two workers were
gone at the first poll (+0.19 s). `lake build --no-ansi` (now ppid 1) and its two `lean` children ran to +38.4 and +38.5 s,
then wrote `Fd/S1`, `Fd/S2` and the root `Fd` (`.olean`, `.ilean`, `.trace`; `d05/outputs-after.txt`). Read: the build
is spawned with `stdin := .null` (`Ideil/Project/Build.lean:310-312`). Nothing in it notices the parent's death; the
workers end on EOF of their stdin, as QA9-604's fix intended ("children end with the app").

**QA10-QAFE1-06.** Observed as described. Typing `and` in Find in Files and waiting 1.5 s leaves `probe search` empty
(0 hits, panel hidden), and Enter then gives 2 hits (`d06/typed-no-enter-small.png`). Verdict NOT A DEFECT: this is the
planned design. `docs/PLAN-3.md` row U5 specifies "QuickPick input prompts" for project search, and
`docs/decisions/WP3-U5-search.md` records "a QuickPick input titled `Find in Files (Enter searches, Esc cancels)` … Enter
starts the search". PLAN-7's FE15 "input as typed" is decision 34 (no abbreviation expansion in inputs), not searching on
each key. VS Code's `search.searchOnType` (on by default, 300 ms) is a real difference. It is a feature for the owner to
decide, not a fault in what was planned; QA-FE1's "no decision records the difference" is half right, because the design
is recorded but VS Code's behaviour was never weighed.

**QA10-QAFE1-07.** On big5k.lean at 1 px/pt: `mouse press 60 8`, `mouse drag 60 9`, then five notches through GLFW
(`wheel 700 400 l 30` with five `0,-1` deltas; the hook has no `x5` form). The view moves 250 pt (`sp` 0 → 25000), the caret
stays at 8:10, and it stays there after `mouse release 60 9` (3 of 3). A drag to the same cell after the wheel gives 21:11
(1 of 1). The scripted wheel at the drag's own cell (`mouse wheel 60 9 5`) also leaves 8:10 (2 of 2), so it does not depend
on where GLFW's pointer was moved. Not reproduced: the view jumping back after the release (`sp` stayed 25000 in 3 of 3).
Read: the wheel arm (`Ideil/UI/Reduce.lean:775-796`) only scrolls; only the `.drag` arm (`:763-768`) places the caret
from `dragAt?`, and `.release` (`:737`) only clears the drag. VS Code's `MouseDownOperation.onScrollChanged` re-dispatches
the last mouse position when the editor scrolls during a mouse-down (from memory of Code-OSS; not checked here).

### Owner's hand-checks (real input; none were run here)

1. Wheel away from the caret in a long Lean file, then press Cmd-J, Cmd-B, Esc, or open and close the palette. In IDEiL the
   view snaps back to the caret; check that VS Code keeps it.
2. In the terminal UI (`ideil big5k.lean` in a real terminal), scroll with the trackpad, then press Ctrl-B: the first line
   jumps back to the caret.
3. Search for `Γ` (or `É`) in a file holding both `Γ` and `γ`: the find bar counts both.
4. Open rok5's `_out/site/html-multi/-verso-data/blueprint-node-views.json`, then move the caret and type. Judge whether
   the editor is usable.
5. Cmd-T on a quiet machine: type a few queries and judge whether the rows arrive late.
6. In VS Code, start "Lean 4: Build" (or `lake build` in a task), then force-quit VS Code from Activity Monitor and watch
   whether `lake` keeps running. This tells whether IDEiL's behaviour differs from the reference.
7. Drag-select with the mouse and scroll the wheel while holding the button, in IDEiL and in VS Code. In VS Code the
   selection follows.
8. Decide whether Find in Files should search as you type, like VS Code (300 ms after the last key), or keep Enter.

Not covered by this re-check: the horizontal-wheel and live-resize figures of -03 (the steps name only keys, typing and
the search list); VS Code itself (not launched, by the rules of this pass); real trackpad input.
