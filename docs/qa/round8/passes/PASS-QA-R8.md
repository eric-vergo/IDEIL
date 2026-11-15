# QA pass QA-R8 of round 8: what round 8 added to the IDE, as a demanding user meets it

Build: main `a97c7dce`, in the QA worktree `IDEIL-wt-qa8`, both bundles by `scripts/bundle-app.sh` (the Reference from
`/tmp/lb2-books`, the generator from the main checkout's `generator/.lake/packages` at its pins, offline, nothing
fetched; the manual rebuilt by `docs-build.sh`: 528 pages, `docs-coverage: PASS`); the product bundle `provenance:
PASS (the product build, clean tree; manifests match; no home path in 6 binaries)`, identity `IDEiL 0.0.1 (commit
a97c7dcee538, source 9b097fbc6675, inputs 9be0aff6fce9, Lean 4.35.0)`. Frozen copies: the product
`/tmp/qa8-dist/product/IDEiL.app`, the test build `/tmp/qa8-dist/test/IDEiL.app`. Everything scripted ran on the test
bundle's binary as hidden background instances (`scripts/gui-drive.sh`, `GUI_DRIVE_BIN`), the terminal UI through the pty
harness; one short real-input window (13:42-13:44, the owner idle for over four minutes, under the GUI lock, through
`scripts/mac-drive.sh`) ran the product bundle. Test projects: APFS copies `/tmp/rok5-qa8`, `/tmp/noper5-qa8`,
`/tmp/pnt7-qa8`, a site copy of Noperthedron, `tests/fixtures/lakeproj` and `oldtc` copies with added files, and
scratch fixtures under `/tmp/qa8-*`. Date 2026-11-15, 12:52-14:00; load average 3-12 (shared machine). Evidence: the
small text files and three small PNGs in [`qa-r8/`](qa-r8/); large logs and shots in `/tmp/qa8-evidence`, `/tmp/qa8-out`,
`/tmp/qa8-work`.

## Verdict

**Pass with defects.** Nearly everything round 8 added behaves as its batches describe, on the real bundles, in both
front ends. The status bar is hidden at launch and its toggle persists. The tabs show their check state without
shifting. The slim row appears on IDEiL's own sites, and the address on outside and failed pages. Search as you type,
the sliders, the Outline sash, folder git colours, the banner keys, the panel overflow, normal-priority hand builds,
"Waiting for Lean…", remembered Stay restricted, Help > Documentation, Follow macOS, image tabs and the editor core all
hold. Exact undo and redo over 250 to 900 mixed edits on 60-line, 500,001-line and 2,000,000-character-line files, and
editing at the long-line cut, are byte-exact. The whole GUI smoke suite passed on this build (98 jobs, 0 failed).

Four defects, three of them P2:

1. A kernel-rejected file shows a green check, and the hover "accepted by the kernel", as soon as another tab is
   active (both front ends).
2. A real leanblueprint project's `\let` pair, the template's `print.tex` lines, makes the editor reject every formula
   that uses `\mathbb` or a macro built on it, once the folder is trusted. The macro feature then makes PNT's formulas
   worse than in restricted mode.
3. Smart case treats lowercase letters that have a fold (final sigma `ς`, long s `ſ`, …) as capitals. A lowercase
   Greek query ending in `ς` misses matches, and Replace in Files misses them too.
4. The guide still sends a new user to the status bar in many places, and claims site parity for macros where a
   recorded limit differs.

## Findings

| Id | Sev | Title | Re-check | Evidence |
|---|---|---|---|---|
| R8-QAR8-01 | P2 | With the status bar hidden, a file the verified re-check (or a kernel) rejected shows `✓` in the success colour and the hover "Checked: no errors or warnings, accepted by the kernel" once another tab is active; the active tab showed the rejection correctly. The same in the terminal UI (`K.lean ✓` after `K✗`) | confirmed (independent Sonnet re-check: shot and code) | `qa-r8/kernel_inactive_gui.flow.txt`, `/tmp/qa8-evidence/png/kernel_inactive_tabs.png` (git-ignored), `/tmp/qa8-evidence/png/tabstates_all.png` (git-ignored), `kernel_inactive_tui.scenario.txt`, `kernel_inactive_tui.log.txt` |
| R8-QAR8-02 | P2 | Project TeX macros: `\let\A\B` is kept as a macro `\A` ↦ `\B` (a reference, not a copy of `\B`'s meaning), so the leanblueprint template's `\let\oldmathbb\mathbb` / `\let\mathbb\oldmathbb` makes `\mathbb` expand in a loop: in a trusted folder every formula with `\mathbb`, `\R`, `\C`, … is rejected (PNT copy: 3 rejected trusted against 1 restricted; minimal fixture: `$\R$` and `$\mathbb{Z}$` rejected, `$x^2$` drawn) | confirmed (both controls: without the `\let` lines, and with a restricted folder: ready 3 failed 0) | `qa-r8/texmacros.txt`, `/tmp/qa8-evidence/png/texlet_editor.png` (git-ignored) |
| R8-QAR8-03 | P2 | Smart case counts every character the simple fold changes as a capital, so lowercase `ς` (and `ſ`, `ϐ`, `ϑ`, `ϕ`, `ϖ`, `ϰ`, `ϱ`, `ϵ`, …) makes a query case-sensitive: Find in Files for `σίσυφος` finds 1 of the 3 lines that fold to it; Replace in Files rewrites 1 of 3; `ſ` finds only itself. VS Code's search (ripgrep's smart case) treats them as lowercase | confirmed (same probe lines; code read) | `qa-r8/casefold.txt` |
| R8-QAR8-04 | P3 | The guide disagrees with the app for a new user: many pages tell the reader to look at the status bar (engine state, counts, fixes, kernel and check labels, image size, the own-source notice, troubleshooting) without saying it is hidden by default or where that information is then; the macros section says formulas are typeset "as the blueprint's site does", while a definition with unused arguments takes fewer in the editor | confirmed (by reading) | the lines named in the BUGS row; `qa-r8/texmacros.txt` (last line) |

Suspected locations (short reads, not fixes):

- **01**: `Ideil/UI/State/TabCheck.lean` `otherKernel` takes a rejection only from the declarations' kernel verdicts
  (`declKernel`); the re-check's verdict (`checkRun`) and a replay's (`kernelRun`), which `activeKernel` reads for the
  active tab, are the engine's current values and are not kept per document, so the tab falls back to `checked :=
  decl?.isSome` and shows `passed`. A fix keeps the last kernel and re-check verdict with the document, as its
  diagnostics are kept.
- **02**: `Ideil/Project/TexMacros.lean` `macroOf?`, the `\let` branch, returns `(\A, "\B")`. TeX's `\let` copies the
  meaning `\B` has at that point. In `macrosOf`, `\A` could take `\B`'s current body when `\B` is a user macro, and a
  definition whose body is then its own name could be dropped. That handles the template's pair: `\oldmathbb` ↦
  `\mathbb` and the identity `\mathbb` ↦ `\mathbb` dropped.
- **03**: `Ideil/Core/Regex.lean` `isCapital c := foldCase c != c`. With "and `c` is not a lowercase letter" (the
  Unicode `Lowercase` property, which `scripts/gen-casefold.py` could emit beside the fold table), `ς`, `ſ` and the
  Greek symbol variants stop counting as capitals. The decision file names the Cherokee small letters as a known case
  of the same rule.

## What held (as a user would meet it)

**1. Chrome.**

- The product bundle by real input: no status bar at launch; View > Status Bar from the real menu showed it ("Status
  bar shown" toast); after Cmd-Q and a relaunch it was still shown; the menu hid it again (`statusBarVisible = on`,
  then `off`).
- The test bundle: three launches on one settings folder: hidden, then shown by the menu, then hidden by the palette
  command, each kept across the restart.
- Tab states against the real engine on real files: checking `⟳` with the line in the hover; clean `✓`; the false
  theorem `1` in the error colour; the warnings file `2` in the warning colour; the verified re-check's rejection while
  the tab is active (red name, error icon, hover with the reason, the engine, kernel and check items and the workers
  with their memory).
- More states: `IDEIL_KERNEL=skip` gives the unverified mark ("not checked by the kernel: the kernel check is switched
  off"), also on the inactive tab; `IDEIL_KERNEL=lean4lean` gives "kernel: lean4lean ✓ 1" or an error count after its
  rejection; restricted gives the shield with "Restricted mode: not checked until the folder is trusted".
- Read-only gives the lock (toolchain source by Go to Definition). Another toolchain (4.34.1, Lean server) gives a
  warning count or `✓`, with the hover naming the route and version.
- The tabs did not shift between checking and checked (tab rectangles identical in three samples).
- Killing the engine mid-check restarted it with the "diagnostics shown are from before" hover; no lasting stopped
  state could be produced by killing.

**2. Slim web row.**

- The Noperthedron site: Back, Forward, Reload and a dimmed Lean only; no `web:url`. The manual by Help >
  Documentation: slim, in the product too (real-input shot). A local `file:` page and a failed `http://127.0.0.1:9`
  page keep the address, the failed one with "⚠ Cannot load".
- Open in Browser from the View menu and from the palette reached the browser hook with the site's URL. The tab menu
  holds Open in Browser and Move to New Window. Detach and Dock work from the palette and from the menu.
- The figures, codesite, books, docs (with the Reference) and noper web flows passed on this build.

**3. Owner's-list behaviours.**

- Find in Files as you type on the PNT copy (235 Lean files; `.lake` with Mathlib):
  - a search starts 250-350 ms after the last key;
  - an emptied box cancels and clears;
  - newer text replaces the running query;
  - results equal `grep -r` (8 and 54 matches);
  - frames stayed at 16.4-16.6 ms while it searched.
- Folding: Cyrillic, sharp s (`straße` matches `Straße` and `STRAẞE`, not `STRASSE`), Turkish (`istanbul` finds
  `istanbul` and `ISTANBUL`, not `İstanbul` or `ıstanbul`) and the Kelvin sign all follow the decision file. Replace
  in Files changed exactly the matching lines and left the other files byte-identical, except as in R8-QAR8-03.
- The palette's slider: the track press moves the thumb, and dragging it scrolls. The Outline sash: dragged 250 pt;
  the height is kept in the session and restored.
- Folder git colours: a modified file's folder is orange with a dot; an untracked folder is green with U.
- The banner reads `banner.*` from an imported VS Code theme: background and text exact, the icon yellow. Low-contrast
  imported colours are replaced by the contrast rule, as designed.
- The panel overflow menu appears at 640 pt with six panel tabs (Problems, References, Terminal, Scratchpad).
- A build by Lean > Build Project ran `lake` and `lean` at priority 31, nice 0 (normal).
- "Waiting for Lean…" shows while the check is above the caret.
- Stay restricted is remembered (`.restricted` file, no prompt on the next launch). Manage Trust offers Forget Choice;
  after it the prompt returns.
- In a trusted 4.34.1 project the terminal's `lean` is elan's proxy, which follows the project's toolchain; it was not
  run, by the no-elan rule.
- Help > Documentation opens the manual. Follow macOS Appearance stays on across a restart and follows the appearance
  the script sets.
- "Show more" on a 2,000,000-character line shows the whole line, and End reaches its real end.

**4. Editor core.**

- Undo to the beginning and redo to the end, byte-exact by md5, on: the 60-line file; the 500,001-line file (250 and
  900 operations); the 2,000,011-character non-ASCII line (250 operations, the long line itself edited).
- At the cut (column 10,000) of that line, these edits gave exactly the expected lines: Ж typed and deleted, Enter
  then Backspace, Backspace and Delete across the cut, typing, Enter.
- CRLF and LF files edited, quit (hot exit), relaunched: "Restored unsaved changes", saved with their own line
  endings.
- Memory over the sessions: the 500,001-line file 327-550 MB, the long line 358-363 MB.

**5. Blueprint.**

- The smoke suite's `t1b_scaffold` (Create from Code on an APFS clone of `/tmp/rok5`, `Create in blueprint-2`, then
  Blueprint: Build and Open on the new folder, offline) passed, as did `t1b_web_nodeview` (runs, one toggle on a
  Rokicki chapter, in a page that is not visible), `blueprint_fresh` and `t1b_fresh`.

**6. Images.**

- A PILean PNG shows "Generated by Example.divisorGraph — Example/Figures.lean:120 · fingerprint 2f80f12cb8f5 ·
  verified". A GIF with changed bytes is `stale`; a renamed copy is `not in manifest`.
- An APNG opens as an image (named PNG in its message, no source row). An SVG opens as text with "SVG preview is not
  supported".
- A FIFO is refused at once ("not a regular file"); a 300 MiB file is refused at once ("too large … the limit is 64
  MiB"); no hang.
- `g` to the declaration is covered by the figures flow (passed).

**7. Project TeX macros.**

- The fixture flow passed. A restricted PNT copy read nothing (its formulas behaved as plain KaTeX), in the GUI. A
  macro added and saved in the app takes effect without a restart (`tex_macros`).
- An unused-argument definition: the editor draws `ab` for `\first{a}{b}` (`\newcommand{\first}[2]{#1}`); TeX draws
  `a` (R8-QAR8-04).

**8. Regressions.**

- A restored session of 42 tabs (one unsaved, one 2,000,000-character line) came back with the unsaved buffer
  restored.
- Quit with unsaved buffers: the question, then a recovery copy.
- `tests/gui/live_present_check.sh` passed hidden (layer, swap, zoom).
- Idle CPU after the restore: 0.4 % for the app and 0.1 % for the engine over 50 s.
- No new crash report from IDEiL's processes in `~/Library/Logs/DiagnosticReports` during the pass, and none in the
  editor's Crashpad folder from this checkout.
- The home guard: I wrote nothing under `~/.config/ideil` or `~/Library/Caches/ideil`. The owner's own IDEiL wrote
  there at 13:33-13:37, on his playground project; that was not this pass.

**9. The manual.** The Window chapter's status bar section and the Blueprint chapter's web-tab section match the app;
for the disagreements, see R8-QAR8-04.

## Measurements

From `qa-r8/measurements.txt`: hidden instances of the test bundle, load average 4-10.

- Idle CPU over 50 s: 0.20 s of CPU time for the app, 0.05 s for the engine.
- Frames during search as you type on PNT: 310 frames, median 16.4 ms, p95 16.5 ms, max 16.6 ms (vsync-paced).
- Debounce: the search starts between 250 and 350 ms after the last key.
- Build priority: 14 samples of lake and lean, all 31/0.
- Memory: see 4 above.

## Not covered, and why

- A lasting "stopped" tab state: killing the engine restarts it. The kernel's pending clock was never caught in a
  frame.
- The workspace-symbol delay: not measured in the GUI; only its stub tests ran, in the smoke suite.
- The stale-badge on a real site: a rebuild would run Lake on the copy, a heavy build; only the flows with a fake
  toolchain ran. Labels with odd characters: only through the scaffold tests in the suites.
- The proof toggle's animation in a visible page: hidden pages are not visible, so the script opens proofs at once.
- A macro changed on disk by another program, read when the window gains the focus: a hidden instance never gains
  the focus. The in-app save path passed.
- The network was not switched off: there was no tool for it, and nothing fetched (the builds say offline). Light
  theme only where flows set it (figures, Follow macOS); most runs in Dark 2026. Large windows above 1700 × 1000 pt
  were not tried.
- `accept.sh`: not asked.
- The real-display flicker check: not this pass.

## Hand checks only the owner can do

1. A Rokicki blueprint chapter in IDEiL: Proof [show] opens the prose and Lean proofs together with a smooth
   animation; with Reduce Motion on, at once.
2. Edit a leanblueprint project's `macros/common.tex` in another editor while IDEiL shows a formula using it, then
   switch back to IDEiL: the formula follows.
3. In a trusted project on another installed toolchain, open the terminal panel: `lean --version` names the project's
   version.
4. Open in Browser (View menu, tab menu) opens the real browser on the page.
5. With the bar hidden, rest the pointer on a Lean tab: the hover is readable and placed well.
6. Follow macOS Appearance on, quit, reopen, switch the system appearance: the theme follows.
7. Drag the Outline sash and the palette slider with the trackpad; press Show more on a very long line.
