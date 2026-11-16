# QA passes of rounds 7 and 8

One independent QA pass per track, run beside the packages on a pinned main commit (the owner's decision 100),
by an agent other than the one that built the track. Each pass file states what was run, the verdict, the
defects (rows `QA10-QA<track>-nn` in `docs/qa/BUGS.md`), what was not covered and the owner's hand checks; a
second agent re-checked every defect before the fix packages took them. The evidence folders keep the passes'
small text files (logs, tables, notes); screenshots, scripts and archives stayed out. The files are the record
of what was found at the head named.

| Pass | Head | Verdict | Defects (severity) | Fixed by | Files |
|---|---|---|---|---|---|
| QA-FE1 | `9e5ab6b3` | pass with defects | QAFE1-01 (P2); QAFE1-02 (P2); QAFE1-03 (P2); QAFE1-04 (P3); QAFE1-05 (P3); QAFE1-06 (P3); QAFE1-07 (P3) | FX-FE1a, FX-FE1b, FX-FE1c, none (a recorded design: VS Code searches as you type; IDEiL on Enter) | [PASS-QA-FE1.md](PASS-QA-FE1.md), [QA-FE1/](QA-FE1/) |
| QA-FE2 | `f5a895b5` | pass with defects | QAFE2-02 (P2); QAFE2-03 (P2); QAFE2-04 (P2); QAFE2-05 (P2); QAFE2-06 (P2); QAFE2-07 (P3); QAFE2-08 (P3); QAFE2-09 (P3); QAFE2-01 (P3) | FX-ACC, FX-FE2b, FX-FE2c | [PASS-QA-FE2.md](PASS-QA-FE2.md), [QA-FE2/](QA-FE2/) |
| QA-TR1 | `9dc814c1` | pass with defects | QATR1-01 (P3); QATR1-02 (P3); QATR1-03 (P3); QATR1-04 (P3); QATR1-05 (P3); QATR1-06 (P3) | FX16a, FX16b | [PASS-QA-TR1.md](PASS-QA-TR1.md), [QA-TR1/](QA-TR1/) |
| QA-TR2 | `3e0ddb44` | fail | P1: 1, P2: 1, P3: 6 | FX-TR2c | the pass file and its evidence are held by the owner |
| QA-EN | `1e100b1b` | pass with defects | QAEN-01 (P1); QAEN-02 (P2); QAEN-03 (P2); QAEN-04 (P3); QAEN-05 (P3); QAEN-06 (P3); QAEN-07 (P3) | FX-ENb | [PASS-QA-EN.md](PASS-QA-EN.md), [QA-EN/](QA-EN/) |
| QA-BP | `4bdc1d2c` | pass with defects | P2: 5, P3: 4 | FX-BP2 | the pass file and its evidence are held by the owner |
| QA-TH | `91db8396` | pass with defects | QATH-01 (P2); QATH-02 (P2); QATH-03 (P2); QATH-04 (P3); QATH-05 (P3); QATH-06 (P3); QATH-07 (P3); QATH-08 (P3); QATH-09 (P3) | FX-THa, FX-THb | [PASS-QA-TH.md](PASS-QA-TH.md), [QA-TH/](QA-TH/) |
| QA-TX | `4f24d848` | pass with defects | QATX-01 (P2); QATX-02 (P2); QATX-03 (P2); QATX-04 (P2); QATX-05 (P3); QATX-06 (P3); QATX-07 (P3) | FX-TX | [PASS-QA-TX.md](PASS-QA-TX.md), [QA-TX/](QA-TX/) |
| QA-BN | `91db8396` | pass with defects | QABN-01 (P2); QABN-02 (P2); QABN-03 (P3); QABN-04 (P3); QABN-05 (P3); QABN-06 (P3) | FX-ACC, FX-BN | [PASS-QA-BN.md](PASS-QA-BN.md), [QA-BN/](QA-BN/) |
| QA-I2 | `2b533d39` | pass with defects | R8-QAI2-01 (P2); R8-QAI2-02 (P2); R8-QAI2-03 (P3); R8-QAI2-04 (P3); R8-QAI2-05 (P3); R8-QAI2-06 (P3); R8-QAI2-07 (P3); R8-QAI2-08 (P3); R8-QAI2-09 (P2); R8-QAI2-10 (P2); R8-QAI2-11 (P3) | R8-I2b (01-08, 11), FX-S2 (09), R8-I3 (10) | [PASS-QA-I2.md](PASS-QA-I2.md), [QA-I2/](QA-I2/) |
| QA-R8 | `a97c7dce` | pass with defects | R8-QAR8-01 (P2); R8-QAR8-02 (P2); R8-QAR8-03 (P2); R8-QAR8-04 (P3) | FX-QA8 (`docs/status/WP8-FX-QA8.md`) | [PASS-QA-R8.md](PASS-QA-R8.md), [qa-r8/](qa-r8/) |
| X2 | `46a098a3` (test build, worktree) | pass with defects | R8-X2-01 (P1); R8-X2-02 (P1); R8-X2-03 (P2); R8-X2-04 (P2); R8-X2-05 (P2); R8-X2-06 (P3); R8-X2-07 (P3) | R8-X2 (01), R8-X5 (02-07; `docs/status/R8-X5.md`) | [PASS-X2-EXAMPLE.md](PASS-X2-EXAMPLE.md), [x2/](x2/) |

## The defects

**QA-FE1** (Feel 1: wheel and trackpad, frame pacing and idle cost, scroll kept on resize, spawned processes and their priorities, search as typed with streamed results, Go to Symbol in Workspace, the Documentation button and the logo):

- QA10-QAFE1-01 (P2): Menu commands and editor keys bring a scrolled-away editor view back to the caret (Toggle Panel, Toggle Sidebar, Toggle Infoview, Problems, Ctrl-J, Esc out of the palette); the terminal UI does the same. Fixed by FX-FE1b.
- QA10-QAFE1-02 (P2): Smart case ignores non-ASCII capitals: Find in Files for `Γ`, `Δ` or `Ω` also matches `γ`, `δ` and `ω`, and Replace in Files rewrites those lowercase letters too. Fixed by FX-FE1b.
- QA10-QAFE1-03 (P2): A very long line makes every frame that shows it slow: with 2,000,000 characters a Down key costs about 150 ms, a typed character up to 0.5 s, and a horizontal wheel frame 0.4 s; Search result rows from a 200,000-character line cost 145 ms a frame. Fixed by FX-FE1c.
- QA10-QAFE1-04 (P3): Go to Symbol in Workspace: the request and its answer each wait for the 100 ms engine-hook poll, so rows appear 108 to 303 ms after the key (median 200) while the search itself takes 7 to 28 ms; 6 of 21 queries miss the 200 ms budget. Fixed by FX-FE1b.
- QA10-QAFE1-05 (P3): An editor killed with SIGKILL leaves its build (lake and its lean children) running, reparented to launchd, until the build ends. Fixed by FX-FE1a.
- QA10-QAFE1-06 (P3): Find in Files searches only on Enter; VS Code's Search view searches as you type (search.searchOnType, on by default, 300 ms after the last key), and no decision records the difference. Fixed by none (a recorded design: VS Code searches as you type; IDEiL on Enter).
- QA10-QAFE1-07 (P3): Wheel during a mouse drag selection: the selection does not follow the scroll until the pointer moves again; releasing without a move leaves the selection at the old line and the view jumps back. Fixed by FX-FE1b.

**QA-FE2** (Feel 2: the point-first layout and its sessions, scrolling by points on every surface, smooth scrolling, typing and far jumps in very large files, goals after a cursor move):

- QA10-QAFE2-02 (P2): Scroll bar thumb drag (and a track press) moves the view in whole track rows, not with the pointer: 18 pt steps in the editor, 22 pt in the Explorer. Fixed by FX-FE2b.
- QA10-QAFE2-03 (P2): Quick pick scrolled by part of a row: a press in the lower part of a drawn row opens the row above it; a press on the top partly shown row does nothing. Fixed by FX-FE2b.
- QA10-QAFE2-04 (P2): Keystroke cost in a very large file grows with the caret's line while the OUTLINE section shows: 8.4 ms at line 250,000, 10.5 ms at line 400,000 (budget 8 ms). Fixed by FX-FE2c.
- QA10-QAFE2-05 (P2): Find widget in a 500,001-line file: every key typed into the query blocks the window for about 0.8 s. Fixed by FX-FE2c.
- QA10-QAFE2-06 (P2): No goals while the file is being checked, also at lines already elaborated: the infoview stays empty until the whole file is done. Fixed by FX-FE2c.
- QA10-QAFE2-07 (P3): A press on a Problems or Search row after the wheel moves the list to whole rows (by the sub-row part) under the pointer. Fixed by FX-FE2b.
- QA10-QAFE2-08 (P3): A press in the same frame as a wheel event lands on the next frame's row, not on the row drawn under the pointer. Fixed by FX-FE2b.
- QA10-QAFE2-09 (P3): Replace All in the find widget replaces only the first 10,000 matches of a large file. Fixed by FX-FE2c.
- QA10-QAFE2-01 (P3): Stub check SubPoint 'limits: a glyph millions of points away is not drawn (no wrapped coordinate)' fails at f5a895b5. Fixed by FX-ACC.

**QA-TR1** (Trust 1: the site server, git, toolchain names, web tabs, logs and caps, invisible characters, the shown site path):

- QA10-QATR1-01 (P3): ideil-gui-test fails 4 checks on main: tests of web-page jumps still use pages that FX-TR1's source rule now refuses (so qa.sh / accept.sh fail). Fixed by FX16a.
- QA10-QATR1-02 (P3): When recovery copies cannot be written, the quit dialog names the files but not the Scratchpad's unrun input, which is then lost without a word. Fixed by FX16a.
- QA10-QATR1-03 (P3): A pressed mailto: link in a web tab is refused as an in-tab load instead of being opened outside. Fixed by FX16a.
- QA10-QATR1-04 (P3): A C1 control character (U+0080-U+009F) in editor text draws as a blank in the GUI; the terminal UI and file names show U+FFFD. Fixed by FX16b.
- QA10-QATR1-05 (P3): Workspace: Manage Trust… lists the same Lake project twice, and Stop Trusting says 'Stopped trusting proj, proj'. Fixed by FX16a.
- QA10-QATR1-06 (P3): A hair space (U+200A) in a file name is nearly invisible in the GUI's pixel chrome, so 'hairsp<U+200A>x.lean' reads as 'hairspx.lean'. Fixed by FX16b.

**QA-EN** (Engine: the 4.36 route, the plain lean --server route on older toolchains, elan's default, the shared-runtime worker):

- QA10-QAEN-01 (P1): On the external engine, a killed or crashed file worker leaves the file marked checked (✓, 0 errors) with stale goals; nothing recovers until an edit, a build or Restart Engine. Fixed by FX-ENb.
- QA10-QAEN-02 (P2): With projects on different routes in one window, the route tag, kernel item and one-time banner belong to the previous external project. Fixed by FX-ENb.
- QA10-QAEN-03 (P2): Go to Definition into the toolchain's sources opens a trust prompt for the read-only file, which eats the next key. Fixed by FX-ENb.
- QA10-QAEN-04 (P3): Rename Symbol on Lean 4.3.0 says 'Nothing to rename' instead of the server-lacks note. Fixed by FX-ENb.
- QA10-QAEN-05 (P3): An elan override recorded on a parent folder by its real path is missed when the project is opened through a symbolic link (/tmp). Fixed by FX-ENb.
- QA10-QAEN-06 (P3): The shared runtime's launch-failure message cuts dyld's reason inside the path. Fixed by FX-ENb.
- QA10-QAEN-07 (P3): Engine-suite check 'pool: Back shows the first file's diagnostics again, without elaborating it' (lane oldtclsp) fails every run. Fixed by FX-ENb.

**QA-TH** (Theme designer: the Color Theme Editor in the terminal and the GUI - preview and pointing, pages, card, tray, Check and Fix, the filter and the Contrast control, import and export of VS Code themes, the light and dark pair, the terminal's colours, saving):

- QA10-QATH-01 (P2): The designer's filter hides the selected row, but keys still act on it (p, f, i, Enter change a value the user cannot see). Fixed by FX-THa.
- QA10-QATH-02 (P2): The reach outline leaves out places painted by values that follow the selection through a link; the edit changes them anyway. Fixed by FX-THa.
- QA10-QATH-03 (P2): Import preview of a light VS Code theme that leaves the button colours unset: the Accept button is white on near-white. Fixed by FX-THa.
- QA10-QATH-04 (P3): Export for VS Code writes through a symbolic link and replaces the link's target. Fixed by FX-THb.
- QA10-QATH-05 (P3): Export prompt: an absolute path typed after the prefilled file name is appended, so the export fails. Fixed by FX-THb.
- QA10-QATH-06 (P3): The import line's 'contrast problems' count disagrees with the pills and the Check page. Fixed by FX-THa.
- QA10-QATH-07 (P3): A theme.conf that is a link to /dev/zero takes 4 GB of memory within half a second at launch; a FIFO blocks launch. Fixed by FX-THb.
- QA10-QATH-08 (P3): IDEiL Dark and IDEiL Light at Contrast High have 2 failures each. Fixed by FX-THa.
- QA10-QATH-09 (P3): Hand-editing a #@ seed line of a saved theme has no visible effect: every slot the seed feeds turns into an 'edited outside' override at its old colour. Fixed by FX-THb.

**QA-TX** (TeX: math in the editor, the preview, hovers and the infoview):

- QA10-QATX-01 (P2): When formulas fill the 4,096-op drawing store, the command palette, hovers, status bar, breadcrumbs and sidebar are silently not drawn. Fixed by FX-TX.
- QA10-QATX-02 (P2): Markdown preview and infoview draw a formula wider than the pane once for every wrapped row: stacked copies, start cut off, text drawn over it. Fixed by FX-TX.
- QA10-QATX-03 (P2): Editor: an inline formula cut by the right edge is centred in the cells left and drawn over the text before it. Fixed by FX-TX.
- QA10-QATX-04 (P2): LeAnTeX engine draws glyphs outside KaTeX's metrics (‖ • ₀ CJK emoji) at the wrong advance, so they overlap their neighbours. Fixed by FX-TX.
- QA10-QATX-05 (P3): Without the KaTeX web view, formulas both engines reject lose their red source colour and squiggle in the editor. Fixed by FX-TX.
- QA10-QATX-06 (P3): The partly visible bottom row of the editor shows the TeX source of its formulas, not the formulas. Fixed by FX-TX.
- QA10-QATX-07 (P3): The Markdown preview shows a formula both engines reject as its Unicode approximation, with no sign that it failed. Fixed by FX-TX.

**QA-BN** (What the bundle carries: the offline books and the Library, the designed disk image (DM4), build manifests and Verify This Build, the bundled generator and engine worker):

- QA10-QABN-01 (P2): t1b.sh bundle-books fails on main: the flow still expects the old focus and Enter behaviour of Open in Scratchpad. Fixed by FX-ACC.
- QA10-QABN-02 (P2): Verify This Build says 'matches' for a changed terminal editor beside the app (identity bytes re-signed, or bytes appended after the signature). Fixed by FX-BN.
- QA10-QABN-03 (P3): ideil --verify-build prints file names from the app raw: escape sequences reach the terminal. Fixed by FX-BN.
- QA10-QABN-04 (P3): The disk-image build mounts its new volume under /Volumes (here '/Volumes/IDEiL 1'), contrary to dmg-build.sh's 'nothing is mounted under /Volumes'. Fixed by FX-BN.
- QA10-QABN-05 (P3): Dialog body lines are cut with '…' instead of wrapped: Update's 'goes to the Trash', the identity's inputs hash, the toolchain line. Fixed by FX-BN.
- QA10-QABN-06 (P3): A Library catalogue that is not valid UTF-8 shows an empty Library page with no error. Fixed by FX-BN.

**QA-I2** (the window-resize flicker fix: real drags of every kind, profile and scenario against controls, the measure's blind spots, the hand-over, memory over a long run, regressions around the change, golden images, the quick gate):

- R8-QAI2-01 (P2): While the live layer is shown, anti-aliased text and icons are drawn brighter (mid-tones +12.4 of 255), so text thickens during a drag and thins again at the hand-over. Fixed by R8-I2b.
- R8-QAI2-02 (P2): The zoom animation (Window ▸ Zoom) shows the previous frame scaled up for about 20 frames: no live frame is drawn during it. Fixed by R8-I2b.
- R8-QAI2-03 (P3): One slow-start drag of 244: the window snapped to its minimum width at the press and the window frame moved against the content for 11 frames. Fixed by R8-I2b.
- R8-QAI2-04 (P3): The measure's `--aggregate` drops frames with no anchor fit, so an empty or black frame is never counted there. Fixed by R8-I2b.
- R8-QAI2-05 (P3): The measure does not see a black or missing strip at the growing right edge below the title row. Fixed by R8-I2b.
- R8-QAI2-06 (P3): In the `web` scenario WebKit's reflow of the page counts as `pane`, because only the page's horizontal edges are excluded. Fixed by R8-I2b.
- R8-QAI2-07 (P3): `flicker_run.sh` plans each drag against a fixed fake frame, so left, top and top-left drags of more than about 100 pt are refused. Fixed by R8-I2b.
- R8-QAI2-08 (P3): `mac-drive.sh edgedrag` with no on-screen window prints a shell arithmetic error before refusing the zone. Fixed by R8-I2b.
- R8-QAI2-09 (P2): `qa.sh --quick` on main fails `doc-check` (undocumented public definitions in `LeanTests/Scaffold.lean`) and `feature-coverage` (FEATURES rows naming tests that do not exist). Fixed by FX-S2.
- R8-QAI2-10 (P2): Golden capture on the 2x display: hidden instances that grow their window after it settled read back a framebuffer of the initial size, the rest black. Fixed by R8-I3.
- R8-QAI2-11 (P3): The side bar's Outline section header jumps back by one row every 45 pt of height during a vertical resize (app layout, the same with the control). Fixed by R8-I2b.

## The acceptance runs

See [accept/README.md](../accept/README.md).

**QA-R8** (round 8's additions to the IDE as a user meets them: the hidden status bar and tab check states, the slim web row, the owner's-list behaviours, the editor core after the buffer and undo rewrite, blueprint, images, project TeX macros, regressions, the manual):

- R8-QAR8-01 (P2): A kernel-rejected file shows a green check and "accepted by the kernel" on its tab once another tab is active (both front ends).
- R8-QAR8-02 (P2): Project TeX macros keep `\let` as a reference; the leanblueprint template's `\let` pair makes every `\mathbb` formula rejected in a trusted folder.
- R8-QAR8-03 (P2): Smart case counts lowercase `ς`, `ſ` and other folded lowercase letters as capitals; Greek queries ending in `ς` miss matches.
- R8-QAR8-04 (P3): The guide sends a new user to the hidden status bar; the macros section claims site parity that a recorded limit breaks.
