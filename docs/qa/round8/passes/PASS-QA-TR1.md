# QA pass QA-TR1 of round 7: Trust on the fixed head (re-check of every Trust finding, then Trust 1)

Pass id: QA-TR1, round 7 end batch. Tested commit: `9dc814c1` (main), QA worktree `IDEIL-wt-qa` moved there
(no tracked change before or after), built with `lake build --wfail`, the test executables and the product
executables (`ideil-product`, `ideil-gui-product`); test bundle `bundle-app.sh --flavour test --no-docs --no-books
--no-generator --out /tmp/qatr1-bundle` (OK, provenance PASS). Packages: TR1, TR2, TR3, TR4, TR5, TR14, FX1, FU1,
FX-TR1, FX-TR2a, FX-TR2b, FX-TR2c. Records re-checked: `RV-TR2-result.json`, `QA-TR2-result.json`,
`RV-TR1-result.json`; the fix packages' status files were read only after the original reproductions had run.

How: hidden GUI instances only (`scripts/gui-drive.sh`, `tests/gui/t1b.sh`, the test bundle's executable with
`IDEIL_GUI_BACKGROUND=1`); the terminal UI under the pty harness; Lean checks with the build's oleans. No real
input, no GUI lock needed, no product GUI launch. A stand-in internet page served by `python3 -m http.server` on
127.0.0.1 only. A stub `ELAN_HOME` whose `bin/lean` only logs. Scratch under `/tmp/qatr1-*`, a scratch home for
every launch. Nothing downloaded (elan's toolchains folder unchanged; the stand-in server's log shows loopback
requests only). Load average 7 to 20.

Verdict: **pass with defects**. Every finding the four fix packages were meant to close is closed on this head
(46 re-checked; one stays open as recorded: RV-TR1-B7). Six new P3 defects, the first of which makes
`ideil-gui-test` (and so `qa.sh` / `accept.sh`) fail on main.

## Part A: the re-check

| Finding | Result on 9dc814c1 | How |
|---|---|---|
| RV-TR2 A2 / B1, QA-TR2 A2 (quit with an uncopyable buffer) | closed | terminal UI Ctrl-Q and GUI close button and Cmd-Q, with `recover/` at 0500, a regular file in its place, `notes.lean ` (trailing blank), a 140 MB buffer: each asks, naming the buffer and the reason (`No recovery copy could be written for big.lean … larger than a recovery copy can hold (128 MiB)`); Cancel keeps the tabs dirty. Control restores. Gap: the Scratchpad's input (QA10-QATR1-02) |
| RV-TR2 A1, QA10-QATR2-01 (bundle runs elan in the folder) | closed | test bundle, stub `ELAN_HOME`: folder's `lean-toolchain`, parent's only, none: no stub call, no child but the app. Terminal panel: no folder-chosen PATH entry; `lean` typed by the user reaches `$ELAN_HOME/bin/lean` in the folder, as in any terminal |
| RV-TR1 A1 (`lean:scratch/` from any page) | closed | loopback page in Open URL in Web View: script click and pressed click refused with "Only the books that come with IDEiL can put code into the Scratchpad…", focus stays; stand-in bundled book (IDEIL_BOOKS): fills, shows the code from its start with its lines, focus stays (editor), Enter does not run (docked, split, detached) |
| RV-TR2 A5 (stats walk) | closed | `statsInputs`: `out -> ../outside` + `self -> .` gives `[A.lean]`; `a -> .`, `b -> .` returns at once; Blueprint: Build on a self-linked stats project: typed text drawn at once, CPU 0.3 % |
| RV-TR2 A6, QA-TR2 A6 (Replace in Files through a link to .git) | closed | `x -> .git`, `h -> .git/hooks`, `r -> .git/refs/heads/../..`, `sub/up -> ../.git`: no listed file under them; a planted hit through `h/` is refused; `.git/HEAD` unchanged |
| RV-TR2 B3 (delete with unsaved changes) | closed | VS Code's wording ("You are deleting a.lean with unsaved changes…", folder form "…in 1 file"), Cancel keeps the tab dirty and its copy |
| RV-TR2 A7 / B6, QA10-QATR2-02 (program-naming variables in the product) | closed | names absent from `ideil-product` / `ideil-gui-product`; product terminal UI with `IDEIL_WORKER_EXE` and `IDEIL_TOOLCHAIN` stubs: the real worker and con-leche ran, no stub |
| QA10-QATR2-04 (Restart Engine after a folder swap) | closed | the swap itself drops the engine to restricted; Restart asks "Trust evil?" |
| QA10-QATR2-03 (banner contrast) | closed | all eight presets: 9.90, 11.99, 11.99, 11.99, 6.11, 11.23, 11.27, 12.03 : 1 |
| Stop Trusting (FX-TR2c) | works | record removed (comment and other records kept), worker stopped, edits no longer run, next start prompts; cosmetic: QA10-QATR1-05 |
| RV-TR2 A3 | closed | branch 1: Ctrl-S asks, newer bytes kept; branch 2: the copy kept and named, Save refused |
| RV-TR2 B4 | closed | reach 998 / 2000 (49 %) and 1038 / 2000 (51 %) |
| RV-TR2 A8, A9, A10/B7, A11/B8, A12, A13, B5, B9, B10 | closed | A8: `proj ` cannot be recorded, said so, stays restricted; A10: a swap mid-delete stopped the delete, victim 400/400; A11: terminal title `IDEiL - ⇄rcod.lean`; A12: start 0.290 → 0.294 s; A13: new inode, whole copy; others by reading |
| QA10-QATR2-05 | closed as decided | the set is marked in names and text; a tab stays a blank (decided) |
| QA10-QATR2-06, -07, -08 | closed | close request under the prompt quits; `t1b.sh trust` PASS; 700 × 450 pt: tabs left out, no overlap |
| RV-TR1 A2 / B3, A3, A4 / B8 | closed | log in the private folder (planted hard links untouched); 17.5 MB `#eval` shown cut with a later type error; env.sh status 1, no proxy on PATH; `elan-default --probe` PASS |
| RV-TR1 A5, A6 | closed | `c[ab].lean`, `*.lean`, `-dash.lean`, `:(glob)*.lean` commit alone; with GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE, GIT_CONFIG_COUNT (fsmonitor), GIT_EXTERNAL_DIFF, GIT_PAGER, GIT_EDITOR set, the folder's repository is used, the other untouched, nothing of those ran |
| RV-TR1 A7, A8, B5, A12, B11, A10/B4, B6, B9, B10, A11, A9 | closed | see `answers` of the result |
| RV-TR1 B7 | still open, as recorded (BUGS RV-TR1-B7) | — |

## Part B: Trust 1 as a user and an adversary

1. Site server (blueprint site and documentation server at once, curl and raw sockets): no token, wrong token,
   upper-case token, 31-character prefix, `..` in seven encodings, links to `/etc/hosts` and out of the site, Host
   `evil.example` / `127.0.0.2` / no port, foreign and `null` Origin, `Sec-Fetch-Site: cross-site`, the other
   server's Origin: 403 / 404 / 400 as fitting; POST, PUT, DELETE, OPTIONS, TRACE, CONNECT 405; HEAD 200; CSP and
   `nosniff` on every answer; a non-UTF-8 head 400 at once; a trickle closed at 10.7 s; a head with no end closed at
   10.0 s; 60 idle connections: 503 until the 10 s deadline frees them, then 200. The token is not in the stderr log,
   the toolbar shows the site path, the viewer gets the address on standard input.
2. Web tabs: no press, nothing; three browser opens then "This page opened too many links…"; a script's
   navigation to another origin and `window.open('file:///etc/hosts')` reported and not loaded; data:, ssh:, a
   custom scheme refused with a message; vnc: and file: links do nothing; a download link is not saved; a
   same-origin pop-up loads in the tab; mailto: refused (QA10-QATR1-03); an internet page's location shows
   percent-encoded. `lean:decl` and `ideil:` from the stand-in page refused; from IDEiL's own pages they work
   (`t1b.sh web lean gate policy books ownsrc` PASS).
3. Git, a trusted repository with `core.fsmonitor`, clean / smudge / process filters with `required`, textconv,
   `diff.external`, a diff driver command, `core.pager`, `core.editor`, `commit.gpgsign` + `gpg.program`, a
   credential helper, `core.sshCommand` and eight hooks: the tree marks and the gutter run none of them. The user's
   commit and stash run hooks and the clean filter (decided: the user's own commands keep the repository's
   configuration). Names with glob characters, a leading dash or `:(glob)` commit alone; the gutter of `q?.lean`
   shows nothing while `qa.lean` is changed.
4. Logs and caps: a 17.5 MB `#eval` shows its message cut with "… more bytes … not shown", and a later error shows;
   a child process writing a 40 MB line into the worker's output gives "The engine's report for this file was larger
   than 16 MiB and was lost", the parent's RSS stays at 192 MB, a later error shows (the status stays ⟳).
5. Marked characters: every character of the set in file names (Explorer, tabs, Find in Files, toasts, window
   title in both UIs) and editor text (one Problems row: 16 characters); C0 as control pictures. Two gaps:
   QA10-QATR1-04 (a C1 control draws as a blank in the GUI editor) and QA10-QATR1-06 (a hair space in a name is
   nearly invisible in the GUI's chrome).

## Defects

| Id | Sev | Title | Evidence |
|---|---|---|---|
| QA10-QATR1-01 | P3 | `ideil-gui-test` fails 4 checks on main (F12Round5 QA8-103, QA8-104, F-12 stale; R6D4Source D4): their pages are not IDEiL's own sites under FX-TR1's rule | `QA-TR1/logs/gui-test-failures.txt` |
| QA10-QATR1-02 | P3 | With recovery copies unwritable, the quit dialog names the files but not the Scratchpad's input, which is then lost | `QA-TR1/logs/scratch-no-copy.txt` |
| QA10-QATR1-03 | P3 | A pressed mailto: link is refused ("tried to load a mailto: address in the tab") instead of opened outside | `QA-TR1/logs/mailto-web-trace.txt` |
| QA10-QATR1-04 | P3 | A C1 control in editor text draws as a blank in the GUI (the terminal UI shows U+FFFD) | `QA-TR1/b-editor-controls-crop.png`, `logs/c1-gui-cells.txt` |
| QA10-QATR1-05 | P3 | Manage Trust lists the same Lake project twice; Stop Trusting says "Stopped trusting proj, proj" | `QA-TR1/logs/manage-trust-duplicate.txt` |
| QA10-QATR1-06 | P3 | A hair space (U+200A) in a file name is nearly invisible in the GUI's chrome | `QA-TR1/b-hairspace-tree-crop.png` |

## Measurements

| What | Value | Load |
|---|---|---|
| terminal UI start, empty recovery folder (n=7) | min 0.283, median 0.290, max 0.295 s | 11.4 (re-measure quiet) |
| same with 3 × 96 MiB copies of other roots (n=7) | min 0.290, median 0.294, max 0.345 s | 12.4 (re-measure quiet) |
| quit right after editing 20 buffers (n=5) | min 0.076, median 0.090, max 0.148 s | 14.6 (re-measure quiet) |
| site server: trickle / head without end / idle-connection release | 10.66 s / 10.0 s / 10.2 s | 7-20 |

## Suites run

`t1b.sh web lean gate policy interrupt recover recover-off recover-nohome hotexit hotexit-quit trust trust-fsmonitor
bidi launch-elan books`: PASS. pty `test_unsaved_work test_trust_restart test_hot_exit test_b8 test_b1`: 24 OK.
`ideil-gui-test`: 5374 passed, 4 failed (QA10-QATR1-01). `ideil-fuzz` targets recovery-copy and
settings-session: PASS. `elan-default-check.sh --probe`: PASS.

## Independent re-check

By a second agent that neither found these defects nor built the code. Build `9dc814c1` in the QA worktree
`IDEIL-wt-qa` (no tracked change before or after; `lake build ideil-gui-test` and `lake build ideil ideil-gui`
reported up to date, binaries unchanged). Every launch from a fresh scratch home (`home-isolate.sh`, the pty
harness's own isolation, `gui-drive.sh`); GUI runs hidden through `gui-drive.sh`, each under the GUI lock, released
between runs; no real input. Nothing downloaded (elan's toolchains folder: 10 entries before and after; the
supervised-engine run's Lake project has no dependency). No crash dump or crash report from these runs; nothing
under the owner's settings changed. Load average 3.4 to 7. Evidence and the scripts: `QA-TR1/recheck/`.

| Id | Verdict | Sev | Tries | What I saw |
|---|---|---|---|---|
| QA10-QATR1-01 | CONFIRMED | P3 | 2 of 2 | `ideil-gui-test`: 5374 passed, 4 failed, the same four checks; tests stale, product right |
| QA10-QATR1-02 | NOT A DEFECT | P3 | 2 of 2 (+ control) | as reported, and as FX-TR2a's decision default 4 says (pending the owner's review) |
| QA10-QATR1-03 | CONFIRMED | P3 | 2 of 2 | pressed `mailto:` link refused as an in-tab load; a `target=_blank` `mailto:` link too |
| QA10-QATR1-04 | CONFIRMED | P3 | 1 GUI run + cell probe + terminal | U+009B, U+0085, U+009F blank in the GUI editor; U+0080 a stray `€`-like glyph |
| QA10-QATR1-05 | CONFIRMED | P3 | 3 of 3 | the project listed twice; "Stopped trusting proj, proj" (terminal twice, GUI once) |
| QA10-QATR1-06 | CONFIRMED | P3 | 1 GUI run (tree, tab, title, search) | `hairsp<U+200A>x.lean` reads exactly as its twin `hairspx.lean` |

**QA10-QATR1-01.** Steps as written; two runs from fresh scratch homes (03:25 and 03:28), each `gui stub: 5374
passed, 4 failed`: `F-12 stale: Looking for t…` (message "Only IDEiL's own pages … this page's link was ignored"),
`QA8-104 … (webTabGo id main)` (`#[]`), `QA8-103 open in editor from the page…`, `D4 an ideil:source link …`
(`#[]`). Cause checked with a probe (`recheck/01-Probe01.lean`, `lake env lean`; `01-probe-site-registered.txt`):
replayed as written, all four get the refusal; with the page's server registered as IDEiL's own
(`site.url? := "http://127.0.0.1:9/"`, `"https://127.0.0.1:9/"` for webFail's page, `site.docsUrl? :=
"http://127.0.0.1:9/"` for D4) all four pass ("Looking for t in the project…", `webTabGo 1 main`, the Lean group
focused with the split kept, `findOwnSource` asked). FX-TR1 (`5f931636`, `ecbde01c`) changed the rule and touched
neither test file; its status records a light gate of 20 stub modules. `qa.sh` runs `ideil-gui-test` (its stage
after `gui-test-build`) and `accept.sh` runs `qa.sh`, so both will fail on main until the tests are updated (derived
from the scripts; neither was run in this pass, by the brief).

**QA10-QATR1-02.** Steps as written (`recheck/02-scratch-quit-variants.txt`, `02-quit-dialog-mode500.png`). recover
at 0500: while typing "Recovery copies cannot be written (permission denied…)"; Cmd-Q: `dialog Quit [Save All,
Discard, Cancel]`, "Unsaved changes in ok.lean, untitled-1.lean…" while `probe scratch` = `#eval 6 * 7`; Cmd-Q again
quits; restart after `chmod 700`: tabs `ok.lean`, not dirty, Scratchpad empty, no file under the case folder holds the
text. A regular file at `recover`: the same (error 17). Control (writable): no dialog; the restart restores all three,
the Scratchpad's with "Restored the unsent input from 03:30". Intended by the package:
`docs/decisions/WP7-FX-TR2a-unsaved-work.md`, "Defaults taken, pending the owner's review", 4: "The scratchpad's input
line is not among the tabs a quit asks about (it was never part of a quit question; its copy is still written)", and 5
(while copies cannot be written the quit asks as the copies-off mode always did); `docs/status/WP7-FX-TR2a.md`'s guide
text for exactly this case ("When copies cannot be written at all … The scratchpad's input is not asked about"); the
docstring of `Files.uncopied`. For the owner's review of default 4: its reason "its copy is still written" does not
hold when no copy can be written, which is this case; the unrun input is then lost without a word.

**QA10-QATR1-03.** Steps as written, twice (`recheck/03-mailto-runs.txt`, `03-mailto-toast.png`; page on
127.0.0.1:18741 by `python3 -m http.server`, a logging opener, `IDEIL_WEB_TRACE=1`). `web 1 click #mail`: trace `nav 1
mailto:x@example.invalid`, the page reloaded, message "The page tried to load a mailto: address in the tab; only http
and https pages load there", the opener's log empty. Same run: the pressed link to another origin opened ("Opening
http://localhost:18741/other.html in the browser", in the opener's log). Beyond the steps: a `target=_blank`
`mailto:` link (the new-window path, which the decision routes outside) also arrives as `nav` and is refused, in both
runs, so no pressed `mailto:` address reaches the system at all. Expected by `WP7-FX-TR1-page-trust.md` "Addresses a
page asks for" and FX-TR1's guide text ("… and new windows open the browser after a press in the page (http, https,
mailto)").

**QA10-QATR1-04.** Steps as written (`recheck/04-c1-gui-cells.txt`, `04-c1-gui-editor-crop.png`,
`04-c1-gui-u0080-cell.png`, `04-c1-tui-rows.txt`, `04-c1-cells-probe.txt`), with three more C1 code points beside the
finder's U+009B. GUI: the cell grid holds the raw U+009B, U+0085, U+0080, U+009F (C0 and DEL as their pictures);
U+009B, U+0085 and U+009F draw as a blank; U+0080 draws as a `€`-like glyph overlapping the next character (worse than
reported: a misleading character, not a blank). The tree's name holding U+0085 shows U+FFFD. Terminal UI: U+FFFD for
all four. A Lean probe of `render` shows the raw code points in the cells of both a GUI and a terminal state; the
terminal hides them only at output, where `Screen.safeChar` maps C1 to U+FFFD.

**QA10-QATR1-05.** Steps as written in the terminal UI twice (engine off, then supervised) and in the GUI once
(`recheck/05-manage-trust.txt`, `05-manage-trust-gui-dialog.png`): started as `ideil <proj> <proj>/A.lean` (GUI: the
folder with A.lean active), trust file with a comment, another folder and `<proj>`. All three: the dialog lists `Lake
project: …/proj` twice; after Stop Trusting "Stopped trusting proj, proj: restricted mode"; the behaviour itself is
right (the record removed, the comment and the other record kept; supervised: the worker stopped, `engine: -
(restricted)`). Control: started on the folder alone (Welcome tab) the dialog lists it once and says "Stopped trusting
proj: restricted mode", so the trigger is the root and the active file naming the same project.

**QA10-QATR1-06.** Steps as written, with a twin `hairspx.lean` (no space) and plain, no-break, thin and ideographic
space names beside it (`recheck/06-hairspace-tree-crop.png`, `06-hairspace-search-crop.png`,
`06-hairspace-measure.txt`, `06-hairspace-tui.txt`). GUI (2 pixels per point): the Explorer shows two rows reading
`hairspx.lean`; the tab, the window title, the breadcrumb, the status bar's path and the two Find in Files groups read
the same; the chrome labels hold the raw U+200A. Measured: the twin's row is 142 px wide, the hair-space row 144 px
(the hair space adds 2 px = 1 pt, no gap wider than the glyph spacing); a regular or no-break space is a 10 px gap, the
ideographic space 29 px; the thin space (U+2009) 6 px against 3 to 5 px of ordinary glyph spacing, barely visible.
Terminal UI: U+200A takes a full cell. TR14's choice 1 left "spaces of other widths" unmarked because IDEiL
"already draws [them] as blanks of their own width"; in the proportional chrome that blank is 1 pt for U+200A, so a
name reads as another name, which the marked set for names (FX-TR2c, "characters … that show as nothing in a name")
is there to prevent. Marking it or drawing it as a full blank is the owner's call; the defect stands either way.

### Fix notes and the tests that should come with them

- **01**: `LeanTests/WebPageRegressions.lean` `gui` (line 34) serves no site, so its pages (lines 47, 247:
  `http://127.0.0.1:9/`; line 185: `https://127.0.0.1:9/nothing`) are `elsewhere`; `LeanTests/OwnSourceLinks.lean`
  `state` (line 32) the same for line 47. Register the page's server (`site.url?`, `site.docsUrl?`) as the probe did.
  Test: the whole `ideil-gui-test` green; the refusal from an unregistered page stays covered by `WebLinkSource`.
- **03**: `c/ideil_gui_webview5.m:52`: only another http(s) origin is pushed as `open`; any main-frame `mailto:`
  navigation (a link, a `target=_blank` link, whose action has no target frame) is pushed as `nav` and Lean's `nav`
  arm (`Ideil/UI/RunWebTab.lean:352`) refuses it, so `WebScheme.verdict` never sees it. One line: push `open` and
  cancel for a main-frame `mailto:` too (`main && (external(v, u) || [s isEqualToString:@"mailto"])`). Test: a `gate`
  flow step pressing a plain and a `target=_blank` `mailto:` link (opener log gets the address, "Opening mailto:… in
  the browser"); a script's `mailto:` navigation without a press still opens nothing.
- **04**: `Ideil/UI/View/Editor.lean:364` (`drawEditorLine`) and `:489` (`drawDiffHalf`) map through
  `Invisible.controlShown` (C0, DEL) and the marked set only. One line: a C1 branch in `Invisible.controlShown`
  (`0x80 ≤ n < 0xA0 → U+FFFD`, as `Screen.safeChar`), which covers both painters, or `Screen.safeChar` at both sites.
  Test: `render` of a line holding U+0080 and U+009B gives U+FFFD cells (`InvisibleChars` or `LocalHardening`
  `controls`); a `t1b.sh bidi` expect on `probe screen`.
- **05**: `Ideil/UI/RunTrust.lean:131-132` (`trustManage`) and `:152-153` (`trustRevokedMsg`'s `gone`) concatenate
  the root's and the file's subjects; merge by path as `TrustView.restricted` does (`Ideil/UI/TrustState.lean:134-136`).
  Test: a reducer check with the same Lake-project subject in `root?` and `doc?` (body lists it once; "Stopped trusting
  proj: restricted mode"); a pty test started as `ideil <proj> <proj>/A.lean`.
- **06**: `Ideil.Term.Screen.safeText` (chrome text, `IdeilGui/Render.lean:150`) passes U+2000–U+200A to the
  proportional font. Either map them to U+0020 for chrome text or add the narrow ones to `Invisible.kind?` (U+200A and
  U+2009 measured here; U+2006, U+2008 and U+202F are as narrow in most fonts, not measured). Test: `safeText` of a
  name with U+200A; a `t1b.sh bidi` shot or expect.
- **02** (only if the owner's review changes default 4): `Files.uncopied` (`Ideil/UI/App/Files.lean:306`) skips the
  Scratchpad's copy; name "the Scratchpad's input" in the quit dialog when its copy is not current. Test: `t1b.sh
  hotexit-quit` nocopy with Scratchpad input.

### For the owner's hands and eyes

1. **03, after the fix**: View ▸ Open URL in Web View… a page with a `mailto:` link, click it: the mail application
   opens (the runs here used a logging stand-in for the system opener).
2. **06**: on your display (at 1x the hair space adds about one pixel), a folder holding `hairsp<U+200A>x.lean` and
   `hairspx.lean`: do the two Explorer rows read the same? Decide: mark such spaces, or draw them as a full blank.
3. **02**: FX-TR2a default 4 (the Scratchpad's input not asked about at a quit) when no copy can be written.
