# IDEiL night report, round 7 (2026-11-12 → 2026-11-14)

**For Eric, to be read cold.** Written by the closing package CL2 (Opus, branch `wt-cl2`, 2026-11-14) from the
round's records, each named where it is used: the plan [`docs/PLAN-7.md`](PLAN-7.md) (decisions 1–104 in section
1, the end of the round in sections 3.13 and 3.14), one status file per package `docs/status/WP7-*.md` (146), the
decision files `docs/decisions/WP7-*.md` (133), the reviews [`docs/review/round7/`](review/round7/README.md), the QA
passes [`docs/qa/round8/passes/`](qa/round8/passes/README.md), the acceptance runs
[`docs/qa/round8/accept/`](qa/round8/accept/README.md), the scale re-measure
[`docs/qa/round8/PASS-SC1.md`](qa/round8/PASS-SC1.md), the time-spent report
[`docs/TIME-SPENT-ROUND-7.md`](TIME-SPENT-ROUND-7.md) and the bug rows in [`docs/qa/BUGS.md`](qa/BUGS.md). Round 6's
report is [`NIGHT-REPORT-6.md`](NIGHT-REPORT-6.md).

Words used below: a **package** is one unit of work given to one agent (FE9, TR15, FX-SC, …); **main** is the
branch `claude/ideil-research-scope-az6yia`; **accept** is `bash scripts/accept.sh`, which builds both builds and
runs every suite and gate; the **light gate** is a package's own check since 13 Nov 16:00 (build with warnings as
errors, its own tests, the fast static checks); a **review** is two reviewers and a verifier reading a track's
diff; a **QA pass** is an agent attacking a finished track, re-checked by a second agent; **P1 / P2 / P3** are the
severities (P1: data loss, a security boundary, a wrong result shown as right).

---

## (a) Verdict

**Round 7 is done, with five packages moved to round 8 by your decision and a list of things only your hands and
eyes can confirm.** 145 packages are merged on main (CL2, this one, lands after it). The final acceptance run on
`b15e8c45` passed 22 of its 24 checks; both failures were one stale test fixture (a GUI flow that pinned a line
number of a source file another package had changed), which CL2 fixed with a gate rule so it cannot recur, and the
full GUI smoke suite then passed (92 flows, 0 failed). Every confirmed finding of the eleven reviews and the nine
QA passes was fixed by a fix package and re-run closed on the final head by an independent closing re-check;
the four new defects that re-check found were fixed by FX-END. The elaboration-parity gate passes on the three
large PrimeNumberTheoremAnd files (0.86–0.99 × `lean` run as VS Code runs it, memory 1.00 ×); a two-folder rebuild
of the shipped binaries is identical; the home guard reported no change to your settings in every run.

What is not done or not verified is in (f), plainly; what is ready for your hands is in (g); the defaults that
wait for you are in [`docs/qa/round8/OWNER-LIST.md`](qa/round8/OWNER-LIST.md). Nothing was installed into
`/Applications` (installs happen on your request).

**Was the slowdown you felt real?** Yes by the calendar and by effort, no per package: round 7 ran 53.1 hours and
used about 2.4 times round 6's agent effort per line of code, but it landed three times as many packages (144
against 47 by the time analysis's count) at 2.71 landings an hour against 1.16. Its time went mostly into
verification inside packages until the light gate of 13 Nov, which cut a package's median from 109 to 59 minutes
([`docs/TIME-SPENT-ROUND-7.md`](TIME-SPENT-ROUND-7.md), summary first).

## (b) What round 7 delivered, by track

| Track | Delivered | Numbers (load at the time in the status files) |
|---|---|---|
| **Feel** (VS Code parity) | The GUI's layout is point-first, ported from VS Code's split view (Code-OSS, MIT, credited): panes, groups, dividers and narrow windows as VS Code (decisions 3, 76, 85). Scrolling by points everywhere, 50 points a notch, Option five times faster, the trackpad factor 1.25, a press on a scrolled list keeping it, the partly visible row as VS Code (decisions 5, 48, 78); smooth scrolling as one setting, off by default (83); 120 Hz while something moves and no frames while idle; very large files (500,001 lines) and very long lines (drawn to 10,000 characters with VS Code's marker); a parity runner against VS Code's recorded figures (M1–M12) | final parity run: M1 frames 104–117 a second, M2 50 pt a notch, M3 keys p95 8.2–8.6 ms against VS Code's 10.9, launch 283 ms against 800, goals 39.7 ms against 91, memory 3.5 GB against 5.2 GB, 0 re-elaborations on tab switches; the misses are in (f) |
| **Trust** | Workspace trust with a prompt on first open, on by default, checking the folder where code runs (decisions 4, 66–69); every suite migrated; the security findings of the research and of the reviews fixed with tests (`docs/research/round7/SECURITY.md`, S-2 to S-17); recovery as VS Code: copies written durably, restored after a crash or a quit without a prompt (decisions 53, 80); the product build without test hooks beside the test build; a fuzz stage (seed 7, 2,000 inputs per target); the proofs package | 152 theorems in 33 modules about what the product calls, only the three standard axioms, replayed by the toolchain's kernel checker (`scripts/proofs-check.sh`); the product build has none of the 29 hook names |
| **Engine** | Elaboration as fast as `lean` run with the language server's options (`Elab.async` on); a worker per open tab, kept until the tab closes, its memory in the status bar (decisions 32, 33); the supervised worker on the installed toolchain's shared runtime, checked against recorded hashes, with a fallback (77); projects on other toolchains through lean-beam (4.36+) or plain `lean --server` (older), with the language server's requests (75); a project without `lean-toolchain` on elan's default (88); references project-wide and never "none" while checking | `elab-parity.sh --gate` 0.86–0.99 × wall, 1.00 × memory on Wiener, Erdos392, ZetaAppendix; Back to a checked file 0.25 s with the same worker |
| **Scale** (PrimeNumberTheoremAnd) | SCALE-PNT's twelve findings each given a package (EN5–EN8, FE15, FE16, BP7, TX9) and fixed; workspace symbol search; attribute docstrings' math | ZetaAppendix's first check 23.5 s (58–69 s before); the symbol index 0.9 s warm, queries 5–93 ms; 20 open tabs 29.9 GB (no budget, decision 33) |
| **Blueprint** | The black box gone in IDEiL's web view; the dependency graph's node view (a panel, decision 44); a generated blueprint site for any built project behind trust (auto-blueprint), with the graph laid out at generation, neighbourhood views, highlighted sources, search; the blueprint generator shipped in the app (`libideil_vbp.dylib`); the Project Stats page on every site | the fork pins: verso-blueprint `0d3ba8fd`, verso `ea2e2ab3`, subverso `7202fb62` |
| **TeX** | LeAnTeX, a pure-Lean TeX renderer at KaTeX parity in your private repository (decisions 9, 27, 46), drawing the formulas of the editor, the Markdown preview, hovers and the infoview without the web view; bounds on what a formula may cost | all 11,242 claimed formulas of the corpus laid out as KaTeX does (TX5); a 24-character formula that cost gigabytes now 0.4–1.8 MB of masks |
| **Library** | The Lean Language Reference bundled and offline; the Library page gets, updates and removes books from a local source with licence gating and trust; Theorem Proving in Lean a link until a matching revision exists (decision 86) | the Reference: 235 pages |
| **Provenance** | Excerpts and checked roles in the Architecture chapters with a ratchet; build manifests in the bundle; Help ▸ Verify This Build; the manual's source links to the build's commit in the private repository | rebuild-compare identical; Verify This Build "matches" on a fresh bundle |
| **Theme** | The theme designer in both UIs, "Preview first" (decision 70): a large preview drawn by the app's own code from sample scenes, pointing at everything it draws, a value's card with its contrast on every surface, seeds and a ladder, the Check page with Fix and Fix All, VS Code import and export, a light and dark pair following macOS, the terminal asked for its colours (82), the 41 undrawn slots drawn | every designer key and job answer within its 4 ms budget in the stub at both window sizes (the slowest 3.26 ms median) |
| **Disk image** | A designed disk-image window (the Blueprint drafting sheet, stroke lettering), built without mounting under `/Volumes`, read back by the build | image 196 MB; the app bundle 784 MB |
| **Documentation** | The manual written once at the end (decision 99): every package's "Docs to write" list, the theme designer's chapters and screenshots, SECURITY's rows, the review and QA records in the repository | 514 pages |

**The round in numbers.** 1,940 commits on main from round 6's head `fb090bb9` to the final acceptance's
`b15e8c45` (271 merges). 145 packages merged (the record is git history and `docs/status/`; the markers in `/tmp/ideil-merged/` are a working aid that a restart wipes); FEATURES rows: 1,013 with CL2's,
each with a test. Checks at the end: the unit suite 1,083,
the GUI stub suite 5,849 in four shards plus 74 timing units, the engine unit modes 680 (default), the terminal
suite 326 tests, the engine suite 457, the fuzz stage at seed 7; 152 theorems in 33 modules; the manual 514 pages;
the app bundle 784 MB, the disk image 196 MB. Where the time and tokens went: [`docs/TIME-SPENT-ROUND-7.md`](TIME-SPENT-ROUND-7.md).

## (c) The end batch

The round's second half ran under the light gate with a sentinel agent running the quick gate on main (eight runs),
then the end batch (`docs/PLAN-7.md` section 3.13):

- **Eleven reviews** (`docs/review/round7/README.md`), each two reviewers and a verifier told to refute: every
  verdict "sound with changes" except one reviewer's "not sound" (RV-TR2: a quit could lose unsaved work);
  10 confirmed P1 and 37 P2 findings, all fixed (FX-TR1, FX-TR2a/b/c, FX-PF, FX-ENa/b, FX-SC, FX-BP, FX-THa/b,
  FX-TX2, FX-PV, FX-FE1a, FX-FE2).
- **Nine QA passes** (`docs/qa/round8/passes/README.md`), each re-checked by a second agent: 2 P1, 24 P2 and 38 P3
  defects, fixed by FX-FE1a/b/c, FX-FE2b/c, FX-ACC, FX16a/b, FX-TR2b/c, FX-ENb, FX-BP2, FX-THa/b, FX-TX and FX-BN;
  one P3 left as a recorded design (Find in Files searches on Enter; it is in the owner's list).
- **The closing re-check** (QA-CLOSE, on `a20bda25`): every confirmed finding of the reviews and passes re-run on the
  final head and found **closed**; it found four new defects (the stub suite red on main, a trust table missing ten
  job kinds, a display formula vanishing from the preview once its first row scrolled out, one test module in no
  gate), all fixed by FX-END.
- **Two acceptance runs** (`docs/qa/round8/accept/`): run 1 on `f5a895b5` failed 5 of 16 checks (stale tests and
  recorded digests, one product defect, the documentation coverage owed) and its follow-up 1b failed 2 of 12 (a stale
  books flow, a fixture whose script the content policy no longer ran), all fixed by FX-ACC and FX-BN; **run 2, the
  final run on `b15e8c45`, passed 22 of 24**, the two failures one stale fixture, fixed by CL2 (CL2-01) and followed
  by a full hidden GUI smoke run that passed. Its figures of record (parity at both display scales, elaboration
  parity, the designer's budgets, rebuild-compare) are in the acceptance README.

CL2 also fixed the "Python quit unexpectedly" dialogs that test runs raised (the crash-ports test aborted a Python
child on purpose; CL2-02) and a stale `supervised ✓` for the first frame after switching to a file without a
worker (CL2-03).

## (d) The forks and LeAnTeX

The forks (`/Users/eric/Github/{verso,subverso,verso-blueprint}`, `origin` your forks) carry this round's work on
`sbs`, pushed to `origin` only; nothing was sent upstream. The manual, the generator and the test sites build
against verso-blueprint `0d3ba8fd`, verso `ea2e2ab3`, subverso `7202fb62`. Two of verso-blueprint's own tests need
GNU coreutils and bash 4 first on `PATH`. LeAnTeX is pinned at `856cb93b` in the root, `manual/` and `proofs/`
manifests; it stays private (its publication is your decision, after the end-of-round review, decision 28).

## (e) Incidents

- **12 Nov about 18:05, a power loss**: `/tmp` wiped; the test projects rebuilt; two measurement waits stayed blocked
  until 23:15 (10.4 agent-hours).
- **14 Nov, three interruptions**: the account's weekly limit stopped every running agent at about 08:55 (six
  agents mid-work; their commits survived in the worktrees); the machine rebooted at 10:02 (`/tmp` wiped again: the
  test projects, the built Reference, the ledgers and the VS Code test copy); the network was down from about 10:30
  to 11:40. The test projects were rebuilt without large downloads and the Reference restored from a kept copy
  (decision 102); the VS Code copy was not fetched again (decision 103). Nothing landed half-done. 2.8 hours of
  calendar gave one landing.
- My own experiments for CL2-02 ran the Command Line Tools' Python once, which macOS kills for setting crash ports:
  three small Python crash reports at 17:53–17:54 on 14 Nov, possibly with a "Python quit unexpectedly" dialog each.

## (f) Not done, or not verified

**Moved to round 8 by your decision 100** (briefs kept, nothing dropped): PV2 (the manual's plain spans to checked
roles), CL1 (narrowed imports and topical test names), TX7 (build-time HTML math in the forks), LB4 (the one fetch
of Mathematics in Lean and its pin), BP6 (Create from Code).

**Performance rows still missed** (measured on a quiet machine unless said):

- The whole-frame keystroke with the chrome on is about 10.7 ms on a small file at display scale 1 (9.3 ms at
  scale 2) against the 8 ms budget; the Lean side is about 7 ms, a quarter of it the named-targets file the frame
  writes for the test driver (FX-END's sample). The first performance item of round 8.
- Typing on a line of 2,000,000 characters costs about 29 ms a key (stub phases of a frame, compiled, under the timing lock: the median frame 28.6-30.5 ms; not measured in the running app after the change) (other lines of that file stay within the
  budget; very long lines are drawn only as far as shown).
- The first key of an undo step in a 500,001-line file takes 11–13 ms.
- The parity rows that are reported, not gated, and miss (final run): M3 keys median 5.9–6.4 ms against VS Code's
  5.3 and the woken-input p95 12.5–12.6 ms against 12; M5 text 53 ms against 38 and elaboration of PartialSums
  16.3 s against VS Code's recorded 7.8 s; M6 declarations' key work at the file's start p95 8.4–8.5 ms against 8;
  M9 idle CPU 1.6–2 % against 1; M10 goals 1.38 × and keys 1.6 × beside 24 burners against 1.2; M11 1.36 × on
  ZetaConj, a small file, right after M10's burners (the three large files are at 0.86–0.99 ×).
- The theme designer's `z` after `m` and `s` to a new scene, and the frames that apply a job's answer, are above
  the 4 ms rule in the real app (8–17 ms); the stub rows pass.

**Never verified by real input or by your eyes** (agents use hidden instances and in-process presses; no Finder,
no second display, no real trackpad): the disk image in Finder and its lettering; the theme designer's look and
Follow macOS with the real appearance switch; the trust prompt on a fresh folder in the installed app; hot exit and
Quit at log-out; the Library and the books in the bundle; Verify This Build on the installed app; scrolling,
thumb drags and trackpad momentum by feel; very large files and long lines by feel; goals while a file is checked
on your projects; math on a real display at 1× and 2×; projects on other toolchains in one window; the terminal UI
in real terminals (the colour query). Section (g) has a recipe for each.

**SC1 only in part**: the scale re-measure measured elaboration, jump and Back, memory with 5, 10 and 20 tabs and
workspace symbols; the rest of SCALE-PNT's catalogue (references while checking, attribute math, the LaTeX
blueprint folder, the abbreviations in Find in Files, a killed worker, the interactive budgets, the soak) was not
re-measured on the project (`docs/qa/round8/PASS-SC1.md` names each).

**The VS Code test copy** was lost in the reboot and not fetched again (decision 103): the parity figures compare
with VS Code's recorded numbers (`docs/qa/round8/parity/VSCODE.md`); new VS Code observations wait for a download you
allow.

**Test children's crash reports**: a test that crashes its own child on purpose now leaves no report; the crashes of
children IDEiL starts itself (workers, Lean's server in the external route's crash tests) still leave the system's
small reports in your `~/Library/Logs/DiagnosticReports` (most of the 40-odd an acceptance run left before), none
with a dialog. Removing
them needs a test-build switch in the C spawn (round 8). Nothing there was deleted.

## (g) Ready for your hands

Each item is a short recipe; reply item by item. "From a checkout" means
`cd /Users/eric/Github/IDEIL && source scripts/env.sh && source scripts/home-isolate.sh` first (a scratch home, so
nothing touches your settings); "the bundle" is `bash scripts/bundle-app.sh --dmg` (builds `dist/IDEiL.app` and
`dist/IDEiL-0.0.1-arm64.dmg`; nothing is installed unless you ask).

1. **The disk image in Finder and the lettering.** Double-click `dist/IDEiL-0.0.1-arm64.dmg`. Check: the window
   shows the Blueprint drafting sheet, the app and Applications icons on it, the arrow between them, nothing cut at
   the bottom (if about 28 points are missing, the window's content size needs `--window 640x428`). The lettering is
   the script's stroke letters; the font version is in the DM2 decision's mock-ups: pick one.
2. **The theme designer.** From a checkout, `.lake/build/bin/ideil-gui`, then View ▸ Color Theme Editor. Check: the
   preview, pointing at a part of it selects its value, a seed nudge recolours at once, the Check page's `f` and
   `a`, Export and Import of a VS Code theme (a light theme without `button.*` keys stays readable, in light and dark
   system appearance). **Follow macOS**: View ▸ Follow macOS Appearance, then change System Settings ▸ Appearance
   between Light and Dark: the app's theme pair follows within a second.
3. **Trust prompt and launch on a fresh folder.** Copy a project folder to `/tmp`, open it with the bundle's app.
   Check: the prompt names the Lake root, Enter alone keeps it restricted, the banner offers Trust…; no `lake`,
   `lean` or `git` runs before you trust (Activity Monitor); after Trust the file is checked.
4. **Hot exit and quit.** In the bundle's app type into two files without saving, Cmd-Q: no question; start again:
   both reopen with the text and a ↺ on their tabs. Then log out of macOS with unsaved text (only if convenient): the
   copies come back after logging in (a proper answer to macOS's quit request is a round-8 item).
5. **The Library and the books.** In the bundle's app, Help ▸ Documentation: the Language Reference opens offline
   (Wi-Fi off), a link inside it works, Open in Scratchpad fills the Scratchpad and Run runs it; the Library page:
   Get, Update and Remove a book (the licence dialog starts on Cancel).
6. **Verify This Build.** In the bundle's app, Help ▸ Verify This Build: "This build matches its build manifests";
   then on a copy of the app with one byte of `Contents/MacOS/ideil` changed: the dialog names the terminal editor.
7. **Scrolling, thumb drag and trackpad feel.** From a checkout:
   `IDEIL_GUI_TRACE=1 .lake/build/bin/ideil-gui tests/fixtures/big5k.lean 2> /tmp/wheel.log`; single notches, a fast
   spin, a slow trackpad drag, a fling, a click while the text still moves; drag the scroll bar's thumb slowly; a
   long page in Help ▸ Documentation with both. Quit, then `python3 -I scripts/trace-stats.py /tmp/wheel.log`:
   `travel_per_step` near 50 (mouse) and 12.5 (trackpad), `posted` = `delivered`, `paced_hz` 120. By feel: no missed
   notches, no jump at the end of a fling, the thumb stays under the pointer, the caret lands where you clicked.
   Optional: View: Toggle Smooth Scrolling and the same again.
8. **Very large files and long lines.** Open a file of 500,001 lines (`python3 -c "print('\n'.join(f'theorem t{i} : True := trivial' for i in range(500001)))" > /tmp/big.lean`): open, typing in the middle, Cmd-End,
   Go to Line, Find and Replace All. Then a line of 2,000,000 characters: moving across other lines stays smooth;
   typing on it is slower (about 29 ms a key in the stub measurement, in (f)).
9. **Goals while checking.** On your Rokicki project (a copy), open `RokickiConstant/PartialSums.lean` fresh and put
   the cursor in its first proof while the status bar still shows progress below: the goals appear before the file
   is done.
10. **Math.** From a checkout, open `tests/fixtures/math/Cost.lean` and a Mathlib file with `‖` and `•` at 1× and 2×
    (drag the window between displays if you have two): the formulas' spacing, the CJK text, nothing cut; a colour
    drag in the theme designer with formulas on screen: they follow every step.
11. **Other toolchains.** Two projects on different toolchains in one window (a 4.34.1 project and one on 4.35.0):
    switch tabs; the status bar's toolchain tag and kernel item follow each tab; F12 on `Nat` opens Lean's own
    `Prelude.lean` read-only with no trust question, and Ctrl-- returns.
12. **Real terminals.** `.lake/build/bin/ideil tests/fixtures/ok.lean` in Terminal.app, iTerm2 and VS Code's
    terminal: the theme designer's "terminal" presets read the terminal's own colours where it answers (a terminal
    that does not answer says "not measurable"); keys, mouse and resize work.

## (h) Round 8

Round 8 starts from decision 104 and section 3.14 of the plan: three Opus agents at once, each with one Sonnet
subagent; several tasks per batch with one gate at the end of a batch; the time analysis's recommendations. First:
the fork pull requests inside your forks (never upstream), then the blueprint UI's polishing, the five moved
packages and the performance items above. The hand-off for the next session is [`docs/HANDOFF.md`](HANDOFF.md).

## How to run and verify

```sh
cd /Users/eric/Github/IDEIL && source scripts/env.sh
bash scripts/accept.sh                 # both builds, every suite and gate, the GUI checks, crash dumps, home guard
bash scripts/bundle-app.sh --dmg       # dist/IDEiL.app and dist/IDEiL-0.0.1-arm64.dmg (the product build)
bash scripts/proofs-check.sh           # the 152 theorems, replayed by the kernel checker
```
