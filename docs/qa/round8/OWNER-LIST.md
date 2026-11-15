# Round 7: the defaults to go through

The list the owner asked to go through after QA ("let's go through the list after the first round of QA",
2026-11-13): every product-visible choice a package of round 7 made where the plan left it open. Each package took
the option that matches VS Code, the plan's recommendation and the owner's recorded decisions, and wrote it in its
decision file (`docs/decisions/WP7-<package>-*.md`, "Defaults taken, pending the owner's review", with the options
and the reasons). Sources: the overseer's ledger of the packages' questions (exported 2026-11-14, 577 entries; long
entries were cut, marked `…`) and the decision files of the packages that landed after it (FX-PF, DOC6, FX-END,
CL2). Questions that a later decision of the owner already answered are not repeated (the last section names them).

Read the first three sections; the rest are small defaults, ticked only to change one. Each line says what the
product does now, and where it differs from VS Code, what VS Code does (the alternative).

## 1. Where IDEiL differs from VS Code on purpose

| # | Package | What IDEiL does now | VS Code (the alternative) |
|---|---|---|---|
| 1.1 | FE15, QA-FE1 06 | decided: changed to VS Code's behaviour (decision 108): Find in Files searches as you type, 300 ms after the last key (was: when Enter is pressed) | searches as you type, 300 ms after the last key (`search.searchOnType`) |
| 1.2 | FE16 | decided: changed to VS Code's behaviour (decision 108): Go to Symbol in Workspace waits 200 ms after the last key, one search at a time (was: at once on every key) | waits 200 ms after the last key |
| 1.3 | FE16 | ties between equal names broken by a plain comparison of the lower-cased names | a locale-aware comparison (differs only for punctuation and accents) |
| 1.4 | FE16 | the Go menu's Go to Symbol in Workspace sits under Go to Symbol…; in the terminal Ctrl-T stays Go to Symbol in File (the workspace search is `#` in the palette) | the entry above Go to Symbol in Editor; Ctrl-T is the workspace search on Linux |
| 1.5 | FE17 | the smooth-scrolling setting is also a palette command (View: Toggle Smooth Scrolling); keys in lists are never eased | the setting only in the Settings editor |
| 1.6 | FE18 | decided: changed to VS Code's behaviour (decision 108): a sash between the tree and the OUTLINE section sets its height in points (kept while folded and in the session; a double click gives back the automatic height) (was: a whole number of rows, at most half the side bar) | the Outline pane can be any height |
| 1.7 | FX-FE2b | decided: changed to VS Code's behaviour (decision 108): the quick pick, the Library page and the theme designer's list draw VS Code's list slider (one shared model, `ListSlider`; thumb drag and track press in points); the colour pickers have no list to scroll (was: no scroll bar) | draws one |
| 1.8 | FX-FE1c | decided: changed to VS Code's behaviour (decision 108): a press on the marker turns the render limit off for that editor; the rest of a long line is drawn as the scroll reaches it, a frame bounded by a 20,000-codepoint window (was: the press did nothing) | a press on the marker turns the render limit off for the editor |
| 1.9 | FX-FE1b | decided: changed to VS Code's behaviour (decision 108): search folds case by Unicode simple case folding for every script (generated from the local Unicode data); smart case counts every character the folding changes (was: ASCII, Latin-1 and basic Greek) | full Unicode case folding |
| 1.10 | FX16b | decided: changed to VS Code's behaviour (decision 108): in the app's editor only U+0085 shows as U+FFFD, the other C1 controls as the font draws them (the terminal UI keeps U+FFFD for all); the cursor line's outline on the text's edge; the find widget runs past a very narrow group's edge, cut there | U+FFFD for U+0085 only; the outline on the text's edge; the widget runs past the group's edge |
| 1.11 | TH12 | decided: changed to VS Code's behaviour (decision 108): the current line's outline is drawn in the unfocused group for themes without a line background; a folder takes its most important child's git colour (conflict, deleted, modified, added, untracked) | drawn there for themes without a line background; the most important child's colour |
| 1.12 | TR15 | a recovery copy is written 1 s after the last change and at most 3 s apart while typing; a damaged copy is set aside as `<name>.bad` and named once; Cmd-Q still asks when a command runs in the terminal panel | the same 1 s delay without the cap; a damaged backup is dropped silently |
| 1.13 | TR7, LB3 | the trust prompt starts on Stay restricted and the licence dialog on Cancel, so Enter alone trusts or accepts nothing (decision 90's rule) | the primary button is selected |
| 1.14 | FX8 | a permanent delete says "This action is irreversible!"; Retry of a path that vanished fails again with its error; "and its contents" also for a link to a folder | "You can restore this file using the Undo command."; a vanished path is ignored on Retry; not for links |
| 1.15 | FX-TR2c | decided in part (decision 108, 1.15b changed to VS Code's behaviour): the restricted banner reads an imported theme's `banner.background`, `banner.foreground` and `banner.iconForeground` (slots `chrome.banner`, `chrome.bannerIcon`, with the readable fallback); panel tabs that do not fit go into an overflow (`...`) menu (was: the list selection's colours; left out); kept as built (1.15a): Stop Trusting removes every record that covers the folder, a parent's included; recovery copies of a folder that is gone open in a window with no folder | a parent's trust stays; `banner.*` keys are read; an overflow (…) menu |
| 1.16 | FX-ENb | a crashed or killed worker starts again by itself, once per text within 60 s; a stopped file reads `✗ stopped` in the engine item with a note in the infoview | waits for an edit or Restart File; a red bar in the gutter and a Restart File button |
| 1.17 | EN4 | a project on another toolchain gets a one-time notice per project per run | nothing comparable |
| 1.18 | FX-SC | the workspace-symbol query is cut at 1,024 characters | 128 |
| 1.19 | TX6 | formulas in the infoview's messages are drawn as math | messages are plain text |
| 1.20 | TH7, TH8 | the colour pairs a terminal program chooses are listed, not judged; keys a VS Code theme leaves unset stay at IDEiL's default | contrast corrected at draw time; the registry's default shown |
| 1.21 | FX-THb | settings files and exported VS Code themes are created readable by the user only (mode 0600) | the user's default mode |
| 1.22 | FX-BN | a dialog taller than the window scrolls with the wheel and shows a slider | — |
| 1.23 | FX-PF | Library ▸ Remove names the book's tabs with unsaved changes and keeps them open with their changes | a folder delete closes the tabs and says the changes are lost |

## 2. Flagged by a later package, a review or a QA pass

| # | From | What the product does now | The alternative |
|---|---|---|---|
| 2.1 | QA-TR1 06 (TR14's choice 1) | spaces of other widths in names (hair space U+200A, thin space) are drawn as blanks of their own width: `hair<U+200A>x.lean` and `hairx.lean` read almost alike (1 pt at 2×) | mark them like the invisible characters (`␣`), or draw them as a full blank |
| 2.2 | QA-TR1 02 (FX-TR2a's default 4) | at a quit when no recovery copy can be written, the Scratchpad's input is not asked about | ask about it as about an unsaved tab |
| 2.3 | QA-TH | when only the `#@` recipe lines of a theme file the designer wrote are edited by hand, the colour lines win and the slots show as overrides | the recipe wins in exactly that case (the hand edit takes effect) |
| 2.4 | RV-EN B (EN4's default 6) | a project naming a toolchain that is not installed runs the fallback server, whose `lake setup-file` builds the imports with 4.35.0 into the project's `.lake` | run the fallback where no lakefile is (cwd `/`), or start nothing, as for an unresolved toolchain |
| 2.5 | QA-FE1 03, FX-FE1c | typing on a line of 2,000,000 characters takes about 29 ms a key (stub phases of a frame under the timing lock, 28.6–30.5 ms; the 45–60 ms first written here has no recorded measurement, and 11.6 ms is VS Code's key-to-swap p95, not a figure of IDEiL's other lines) | make the edit of a very long line cost what is shown (round 8) |
| 2.6 | BP16 | the blueprint site's freshness fingerprint leaves out the files the stats page reads (README, licence, `comparator.json`, the challenge module); Blueprint ▸ Rebuild (force) is the documented way | add them to the fingerprint |
| 2.7 | DOC6 | the QA evidence in the repository is text only (no screenshots of the passes) | commit the pass images too |

## 3. Licences and release

| # | From | Now | To decide |
|---|---|---|---|
| 3.1 | BP4c | the app ships the blueprint generator, which includes verso-blueprint; verso-blueprint has no `LICENSE` file (upstream neither) | ask its authors for one before a public release, or leave it out |
| 3.2 | BP4c | six reveal.js theme fonts from Google Fonts in verso-slides (Lato, Montserrat, Open Sans, News Cycle, Quicksand, Ubuntu) have no licence text, and League Gothic's licence file names the SIL OFL without its text; Credits names them as such | ship the licence texts, or drop verso-slides' assets from the bundle (generated sites do not use them) |
| 3.3 | BP4c | the app distributes Graphviz as WebAssembly inside d3-graphviz, under the EPL 1.0; the notices name where its source is | confirm that this meets the EPL's object-code terms for a public release |
| 3.4 | BP4b | the generator uses Graphviz `dot` from the PATH when present (a Homebrew install works); without it the page lays the graph out itself; nothing is bundled | bundle a `dot`, or keep it optional |
| 3.5 | DOC2, TX6 | Credits names KaTeX (its fonts under the SIL OFL, its code under MIT); LeAnTeX, which lays out the GUI's formulas as a port of KaTeX's algorithms and tables, is not named in Credits | name LeAnTeX and its KaTeX-derived MIT notice in Credits once it is public |
| 3.6 | decision 28 | LeAnTeX is a private repository | make it public, after the end-of-round review (the KaTeX MIT notices are in place) |
| 3.7 | section 1 of the plan | GMP is linked into the Lean runtime under the LGPL; the release-rights audit (`RELEASE-RIGHTS.md`) is the gate before any public release | the audit, then GMP / LGPL |

## 4. Small defaults — tick to change

### Feel (layout, scrolling, keys, large files)

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | FE7 | A parked worker's reader thread stays at the default class's priority (31) while its other threads drop to 20. The proce | Accept the 31 floor; the reader is idle while parked |
| [ ] | FE7 | Parking uses the signals SIGUSR1/SIGUSR2 instead of a request in the worker protocol. The plan said 'over its protocol'. | Signals, sent only after the worker's hello; a worker restarted while parked starts parked |
| [x] | FE7 | Builds run at utility class always, including a build the user started and is waiting for (the plan's choice). The study | Utility always — decided (decision 114), changed: a build the user starts (F7, the Build and Blueprint commands) runs at the normal priority; the builds IDEiL starts by itself stay at utility |
| [ ] | FE7 | Crash ports are reset only when the spawning process has a crash-reporter handler attached (VS Code terminal). A Finder | Conditional reset |
| [ ] | FE7 | The editor's loop thread asks for user-interactive in the terminal UI too. There the default-class cap makes it equal to | Set it in both |
| [ ] | FE14 | Which codicon should the Documentation item use? | library (Blueprint keeps book; question would read as VS Code's Help menu) |
| [ ] | FE14 | Where should the Documentation item sit? | right under Blueprint |
| [ ] | FE14 | When the manual is already open, should Help: Documentation (menu, palette and button) bring the tab forward on the page | bring forward on the current page, for all entry points |
| [ ] | FE14 | On a window too short for both the logo and every Welcome row, which one is dropped? | drop the logo |
| [ ] | FE15 | Decision 34: should every quick-pick input take the text as typed, including the rename prompt and the commit message? | Every input as typed (as VS Code) |
| [ ] | FE15 | Go to File: when an Enter waited for the scan and nothing matches once it arrives, what happens? | The picker stays open showing 'No matching files' (VS Code's Enter on an empty list) |
| [ ] | FE15 | What should the row after a cut search say? | Results cut at 20,000: refine the query to see the rest |
| [ ] | FE15 | While a search runs, what does the Search tab's label show? | Search (n) from the first hit, the count growing; 'Search' and 'Searching… (query)' before it |
| [ ] | FE15 | The first batch of a search waits (at most 100 ms) until a frame has shown it, so the first hit is drawn before the sear | Keep the wait (costs the search about one frame) |
| [ ] | FE8 | Should the infoview snap (be hideable by layoutFit or by a sash drag)? | No snap, as in the plan. In a 640-pt window with two groups and the infoview the row can still overflow by a few points; FE9 decides. |
| [ ] | FE8 | Should the right editor group keep moving at half the drag speed (a proportional split, as VS Code does)? | Proportional, matching VS Code's editor-group grid. The jump at about 810 pt is what goes away. |
| [ ] | FE8 | Defaults FE8 took for behaviour the spec left open (recorded in docs/decisions/WP7-FE8-point-first.md under 'Defaults ta | VS Code (Code-OSS splitview.ts) behaviour, as recorded in the decision file |
| [ ] | FE2 | M10 'keystroke p95 unchanged by a concurrent build': how much worse may it get? | p95 of scripted keys beside 24 burners at most 1.2 x the p95 without them (decision file, defaults 1) |
| [ ] | FE2 | M4 launch: which ends to compare with VS Code? | the app's exec to its first frame's swap on a hidden instance, against VS Code's process start to first contentful paint |
| [ ] | FE2 | M5 'first diagnostics': where does it end? | the end of elaboration (no progress line left), matching VS Code's fileProgress with nothing left; reached through Go to File |
| [ ] | FE2 | M6 'keystroke work <= 8 ms': which interval counts? | step start to the frame handed to the backend (ft.tl - ft.t0) for scripted keys at the end of the 500,001-line file |
| [ ] | FE2 | M2 precise target | 12.5 pt per GLFW step (1.25 pt per trackpad point, owner decision 48); VS Code measured 1.28 |
| [ ] | FE2 | M9 in the quick set: GUI process only or the whole tree? | quick set: GUI process only (as FE1's idle scenario); with --rok: the whole tree (GUI, workers, Lake), like VS Code's figure |
| [ ] | FE2 | Where does the parity row run in accept.sh? | after the lock-free phase and before the locked tail, quick set only (no /tmp project); --no-mac leaves it out |
| [ ] | FE9b | How many host cells does an embed's preview rectangle cover? Its corner (col, row) is given, its size in cells is not. | Round up, cut at the grid's edge (PxFrame.hostRect). Not visible until the designer uses embeds; see docs/decisions/WP7-FE9b-embeds.md section 2.1. |
| [ ] | FE11 | Rules: each edge on the nearest device pixel and at least one device pixel thick, as browsers draw borders; the alternat | Snap to device pixels, minimum 1 device pixel (docs/decisions/WP7-FE11-sub-point.md section 4.1) |
| [ ] | FE11 | Glyph em sizes are rounded to whole device pixels (the CoreText atlas is keyed by size): 14.52 pt at 2x draws at 29 px i | Round the size to whole device pixels (decision file section 4.2) |
| [ ] | FE11 | Unit of the sub-point ops: hundredths of a point (the unit of UiMetrics' advances) instead of the 1/64 point TEX-RENDERE | Hundredths of a point (decision file section 2.1; not product-visible) |
| [ ] | FE10 | Should the terminal restore a saved split at its right group's width (as now), or apply the saved ratio to the terminal' | The terminal takes the right group's width, which keeps its own split model and its old behaviour. The GUI applies the ratio. |
| [ ] | FE10 | Should the new session format keep `version = 1`, or move to version 2? | `version = 1`. Older IDEiL builds, including the installed app, set a version 2 file aside as `.bad` and lose the session; with version 1 they only fall back to … |
| [ ] | FE10 | In parity row M1, should a side bar that never changed count as met, or should the row be read from `resize-split` again | Never changed counts as met; the row stays report-only because it has a figure in only three runs. |
| [ ] | FE12 | A key with the caret on the first row, partly scrolled under the top, scrolls that row back into full view. This also ha | Yes, reveal it (VS Code reveals the caret's line on a cursor move) |
| [ ] | FE12 | A press on a partly shown row puts the caret there but does not scroll. The next key scrolls that row into full view. Ke | The press does not scroll; the next key reveals the row |
| [ ] | FE12 | Diff tabs, Markdown previews and the other non-text tab kinds still scroll by rows. Should they scroll by points? | Rows for now; a later package can extend pixel scrolling to them |
| [ ] | FX2 | A Lean file over 10,000 lines gets its syntactic outline from a background task, at most every 250 ms while typing, so t | Yes, as in VS Code, which also computes document symbols off the UI thread; files of up to 10,000 lines still scan in the frame as before. |
| [ ] | FX2 | Terminal UI: for a tab over 10,000 lines, the crash handler's text is serialized by a task, so for about 10 ms after eac | Yes. Recovery copies on disk are never older than before; the copy of a large tab is written in a task, in order, and removals wait for it. |
| [ ] | FE13 | Where should the Welcome page's rows go when they scroll up? | They slide under the page's fixed top margin (the cell page already kept that margin). The wheel now reaches the last rows. |
| [ ] | FE13 | Which surfaces stay on whole rows? | Build output and the terminal panel (VS Code's terminal scrolls by lines), the completion list and context menus, image tabs (the wheel zooms), web tabs (the pa … |
| [ ] | FE13 | The infoview's sub-row offset belongs to the first row it was set for. A goals update that moves that first row snaps ba | Yes. |
| [ ] | FX7 | After a far jump in a very large file, should the visible lines be coloured at once from a guess (lexing started 1,000 l | Guess at once, correct in the background (as built) |
| [ ] | FX7 | The line budget and look-back distances (FarLex: 1,000 lines lexed per frame; look-back 1,000 lines for the lexer, 200 f | Fixed constants, no settings (as built; matches the owner's 'no scroll settings' line) |
| [ ] | FX7 | For a Lean file over 10,000 lines, the engine's outline appears once its merge task answers (about 100 ms after the engi | Yes, merge in a task (as built) |
| [ ] | FE13b | A press on a partly visible list row: scroll it into view (the brief's expectation) or not (VS Code's lists, observed in | Do not scroll, as VS Code |
| [ ] | FE13b | The panel's automatic height: a third of the window at every layout (taken), or a third once when the layout is made, th | Follow the window (a third at every layout while no height was set by hand) |
| [ ] | FE13b | Where the editor ends: at the last line's top (VS Code's scrollBeyondLastLine default) while the lists end with their la | Keep that |
| [ ] | FE13b | The quick pick: its list is a whole number of rows high, as VS Code's quick input list, so it shows no partial row at re | Leave it |
| [ ] | FE17 | Are keys in lists eased with smoothScrolling on? (VS Code's list shows a focused row at once) | No: in lists only wheel notches are eased; in the editor keys and jumps are eased |
| [ ] | FE17 | Is any key or command that scrolls the editor eased (an arrow at the edge, a search hit, typing at the bottom)? | Yes, as VS Code's cursor reveals with ScrollType.Smooth |
| [ ] | FE17 | At rest, does the build output show a line cut by the panel's bottom, as VS Code's Output view does? | No: whole lines at rest so no golden moves; scrolled by part of a line, the next line shows in part |
| [ ] | FE17 | Are jumps that arrive as engine answers (Go to Definition) eased? | No: they arrive as messages, not keys or commands |
| [ ] | FX3 | How long must the cursor rest before the goals are asked for when it keeps moving? | 50 ms, VS Code's default lean4.infoview.debounceTime, not a user setting |
| [ ] | FX3 | Should a single move from rest also wait 50 ms, as VS Code does? | No: a move from rest is asked for at once; only a moving cursor waits |
| [ ] | FX3 | How much tolerance should the M7 parity gate allow above VS Code? | None: the median must be at most 91 ms; even if every move waited the rest time the median would be about 65 ms |
| [ ] | FE16 | Include the Lean toolchain's own declarations (Init, Std, Lean, Lake)? | Yes, as Lean's server (and so VS Code) does. |
| [ ] | FE16 | Wait 200 ms after the last key before searching, as VS Code does? | No wait. One search runs at a time and the newest query goes next. |
| [ ] | FE16 | Where should the missing-modules row go? VS Code has no such row. | Above the results, with the selection on the first result. Below 1,000 results it would be out of sight. |
| [ ] | FE16 | What should the picker say when it has no rows? | VS Code's text, "No matching workspace symbols", also for an empty query. While a search runs: "Searching the workspace's declarations…" (VS Code shows a progre … |
| [ ] | FE16 | Defaults taken earlier in this package (see docs/decisions/WP7-FE16-workspace-symbols.md, 'Defaults taken, pending the o | As recorded in the decision file |
| [ ] | FE18 | Should a press on the OUTLINE row shown in part scroll it into view? | No. As in VS Code's lists (FE13b observation 2c), the press jumps to that symbol and the section does not scroll. |
| [ ] | FE18 | Should the scratchpad get a scroll bar? | No. It had none, and VS Code has no scratchpad to follow. Its position is still drawn exactly by points. |
| [ ] | FE18 | Where should the key reference end? | At its end the last row ends at the list's bottom. Before, the last row stopped 4 pt below it, cut by the border (QA10-FE1801). |
| [ ] | FE18 | How should the key reference's keys behave from a position scrolled by part of a row? | They move whole rows: Down shows the next row whole at the top, Up the row before. The keys scroll the list as before; VS Code's list moves a focused row instea … |
| [ ] | FX14 | After a build, should a hidden tab whose imports had failed restart at once? | It restarts when its tab is shown again, so a build does not start every kept worker side by side. |
| [ ] | FX14 | Lean 4.35 drops the header's messages on every edit below the header (Lean's own server reads the same data; not checked | Kept: IDEiL's reporter adds them back. Reporting the bug upstream is your decision. |
| [ ] | FX14 | What should a slow engine start say? | "Engine: still starting: Lake's lookup of this file (lake setup-file) has taken more than 10 s"; on timeout, "…took longer than its 30 s limit; Restart Engine ( |
| [ ] | FX14 | What should happen without a settings folder? | Trust works for the run and says so once; the first change of a toggled setting (side bar, infoview, blueprint auto-rebuild, math preview, smooth scrolling) say … |
| [ ] | FX14 | What should the editor's embedded engine do with a file whose precompiled imports it cannot load? | Refuse it with the reason, rather than switching to the supervised engine (that would override the user's choice or retry what just failed). ideil-engine --engi … |
| [ ] | FX14 | With pixel chrome, where should a long diagnostic at the caret be shown? | No longer written over the editor's last rows; it stays in the error lens and the Problems panel, as in VS Code. |
| [ ] | FX-FE2 | When a list is replaced by a new one (new search, references answered again, an audit or Sorries refresh), where should | At its top, as VS Code shows new results. A list that only shrinks keeps its view, brought within the list. |
| [ ] | FX-FE2 | A wheel ease over a pane other than an editor (infoview, panel lists) whose pane switches to another document mid-ease: | Where it is: it cannot be finished without its pane on screen. Editor eases, including wheel eases over an editor group, finish at their target on their own doc … |
| [ ] | FX-FE2 | After a zoom, how is the editor's position re-expressed in the new row height? | The first line moves on by the whole rows the kept offset now covers (line 10 + 17 pt at 18 pt rows becomes line 11 + 2 pt at 15 pt rows). This is the same form … |
| [ ] | FX-FE2 | What should SplitView.proportionalOf do with all-zero sizes? | Treat them as an even split. The case is not reachable through the app today. |
| [ ] | FX16b | OUTLINE section: VS Code's default is Follow Cursor off, so the section no longer follows the cursor at all (before, it | VS Code's default: no following, no toggle |
| [ ] | FX16b | A press in a scroll bar's track now jumps there and holds the thumb on every scroll bar (VS Code's default, scrollByPage | No setting |
| [ ] | FX16b | Spaces other than U+0020 (VS Code's invisible set) now show as ␣ in all pixel-chrome text and window titles, not only fi | ␣ in chrome text and titles |
| [ ] | FX-FE1b | Pane-size changes (divider drags, the side bar's and infoview's width keys, maximising the panel): keep the editor's scr | Keep the scroll, as a window resize does (only the clamp at the document's end applies). |
| [ ] | FX-FE1b | A wheel turn right after the press, before any drag motion: should it extend the selection? | Yes, as VS Code does (its last mouse event is the press). |
| [ ] | FX-FE2b | The OUTLINE section's slider was drawn but could not be dragged. Should it be draggable? | Made draggable and its track pressable, through the same rule as the other overlay sliders (VS Code's Outline view allows this). |
| [ ] | FX-FE2b | In a scrolled list, when should a selection keep the wheel's view? | A press keeps it whenever the pressed row is drawn, even partly. A key keeps it only while the new row is drawn whole, otherwise it reveals the row (VS Code's l … |
| [ ] | FX-FE2b | Should the Explorer's slider span its whole range, with its track being the view including the header rows? | Yes, so a drag from the top reaches the last row and never moves back when the root header scrolls out. |
| [ ] | FX-FE1a | Which spawns get their own process group that ends with the editor? | Only builds: Build.startWith and the resident blueprint session. git, setup calls and the generators stay in the editor's group, because a placeholder per spawn … |
| [ ] | FX-FE2c | Find bar: search in the background above 20,000 lines, and show the count as "…" or "n…" while it runs? | Yes, 20,000 lines in batches of 20,000; documents below that are still searched within the same frame |
| [ ] | FX-FE2c | Next / Previous while a background search is still running? | Go to a match already found if the search has passed the caret, otherwise wait for the batch that brings one |
| [ ] | FX-FE2c | Replace All: every match of the document, uncapped, in one frame (about 0.4 s for 500,001 lines)? | Yes, in one frame and one undo step, as VS Code replaces a whole model |
| [x] | FX-FE2c | Goals at a position the check has not reached yet? | Show the last goals marked (updating…) and ask again once the check passes that line; ask once more when the check ends — decided (decision 114), changed: the infoview says Waiting for Lean… instead of the last goals until the check passes the line; right after an edit the goals stay marked (updating…) |
| [ ] | FX-FE2c | Should M3's typing scenario run with recovery copies on, as the shipped app does? | Recommended in the decision file but not moved, because FX-FE1 is changing that M3 row at the same time; M6 was moved |
| [ ] | FX-FE2c | Which parity rows should move to the product's defaults (chrome on, recovery on)? | As in docs/decisions/WP7-FX-FE2c-large-files.md from the earlier hand-back: M6 declaration rows with the chrome on and recovery copies on; nothing else changed … |
| [ ] | FX-FE1c | Should a line too long to tokenise (20,000 characters or more) still show semantic colours? | No semantic colours on such lines (laying the tokens over the spans grows quadratically with the token count). |
| [ ] | FX-FE1c | Bracket matching on a line too long to tokenise: how far along it should the search go? | A partner more than 20,000 characters along such a line is not found. |
| [ ] | FX-FE1c | How should infoview messages, hovers and Problems rows cut a quoted line longer than 10,000 characters? | Cut with ' …', because the marker would promise an action these panes do not have. |
| [ ] | FX-FE1c | Diff tabs: how should a very long line be drawn? | Drawn up to the limit, no marker. |

### Trust (workspace trust, hardening, recovery)

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | TR11 | Allow-list: may a theorem use native_decide or bv_decide (which trust compiled code), with a per-theorem mark, as the re | No. Only the three standard axioms, with no exception. TR13's bv_decide plan for the packed mouse and key words needs a decision plus a marked exception added t … |
| [ ] | TR11 | Where the chapter sits and how it renders | A part of its own, "Proved Properties", after the API Reference. The manual requires ../proofs so that each theorem is shown with Verso's {docstring} block (sta … |
| [ ] | TR11 | Should helper lemmas such as keepWithin_go_length be listed in the chapter? | Every public theorem is listed; a helper that should not be shown is made private. |
| [ ] | TR4b | Which TMPDIR does IDEiL use for recovery copies? | $TMPDIR only when its real path is a directory of this user that neither group nor others can write; otherwise the folder confstr names. Stderr logs still take … |
| [ ] | TR4b | What does the open-time message say about the copy? | It ends with '(the copy: <path>)' in both places. In the temporary folder it adds ', in the temporary folder until a restart'. |
| [ ] | TR4b | Should HOME set to an empty string count as 'no home directory'? | Left unchanged (ConfigDir territory): HOME="" gives a relative settings folder .config/ideil, so copies go there, not to the temp folder. |
| [ ] | TR7 | How does the terminal UI ask? I used the same dialog as the app (its confirmations are dialogs too), and the message lin | Dialog plus message line |
| [x] | TR7 | How long is Stay restricted remembered? Only for the session: no record is written, so the next start asks again. The ba | Session only — decided (decision 114), changed: Stay restricted is remembered on disk per folder (trust.restricted beside the trust file) and the prompt is not shown again for it; Manage Trust shows the choice with Forget Choice; Esc is for the session |
| [ ] | TR7 | Should a folder with no lakefile and no .git at or above it ask? I made it ask nothing; its loose Lean files ask one by | No prompt; per-file prompts |
| [ ] | TR7 | What does the banner's Trust… do? It opens the prompt, so trusting from the banner takes two presses. A refused site ope | Banner opens the prompt |
| [ ] | TR7 | Should Workspace: Manage Trust… have a menu entry? It is in the command palette and behind the banner only, and I exempt | Palette and banner only |
| [ ] | TR14 | Which marker glyphs show the characters? | ⇄ / ▯, one cell each. The [U+XXXX] form would need a second width function through the editor's caret, scroll and hit code, including State/Layout.lean, which o … |
| [ ] | TR14 | Which characters are flagged? | The plan's list plus U+061C (the one remaining Bidi_Control) and U+2060–U+2064 (word joiner and invisible maths operators), which VS Code also highlights … |
| [ ] | TR14 | Is a byte-order mark (U+FEFF) at the very start of a file flagged? | Flagged |
| [ ] | TR14 | How severe is the Problems row? | Warning |
| [ ] | TR14 | What does the terminal panel do with these characters? | Drops them |
| [ ] | TR8 | Should workspace trust be on by default in the product? With trust on, an unset IDEIL_TRUST means the settings folder's | On by default (the plan and decision 4). |
| [ ] | TR8 | What should the suites' harness trust file cover? | The fixture roots: /tmp, $TMPDIR and the checkout under test, each by its real path. A list of each suite's own copies was not used, because every new test woul … |
| [ ] | TR8 | What should the core.fsmonitor fixture expect in trusted mode? The plan says 'trusted: marker written', but IDEiL's git | Trusted: git runs and the monitor marker is still not written. 'Marker written' holds for the lakefile/engine marker project only. |
| [ ] | TR5 | The proof's default is the toolchain tests/fixtures/beam436 names (4.36.0-rc2). When it is not installed, the accept row | Default = beam436's toolchain; SKIP with the reason when it is not installed |
| [ ] | TR5 | tests/fixtures/v3review (the golden reference folder) has no lean-toolchain. Adding one adds a row to the explorer in ev | Left without the file; exempt in the check; the golden owner (FE9 or a later re-baseline) may add it |
| [ ] | TR9 | Which variables count as test hooks in the product? | The spec's set (IDEIL_GUI_SCRIPT, IDEIL_GUI_INJECT, IDEIL_OPEN_URL, IDEIL_SHELL, the IDEIL_GUI_BACKGROUND values, IDEIL_TRUST=off) plus the rest of the scripted … |
| [ ] | TR9 | Where does 'test mode' show? | In the native window title and the terminal (OSC 2) title, only while a hook is set. The unified title bar hides the native title, so in the app it shows only i … |
| [ ] | TR9 | What does IDEIL_TRUST=off mean in the product? | Treated as unset: the trust records in the settings folder decide. |
| [ ] | TR9 | Which executables keep the names ideil / ideil-gui? | The test build keeps them, so every suite and every running package's tests stay unchanged. The product is ideil-product / ideil-gui-product and ships under the … |
| [ ] | TR9 | What do the bundle-app.sh flags mean? | --test = build the test bundle in dist/test and run its checks; --flavour test = build the test bundle without checks; the default is the product in dist/. --dm … |
| [ ] | TR9 | Should proofs/ ship in Contents/Resources/src (TR11's question)? | Yes: its Lean files, lakefile, toolchain and manifest are added by identity.sh, so the Proved Properties chapter's source links resolve in the app. |
| [ ] | FX5 | The no-Trash Delete dialog keeps IDEiL's wording ('Delete x and everything in it?' / 'This cannot be undone.') rather th | Wording unchanged (scenarios pin it; outside this fix) |
| [ ] | TR15 | Should the window's close button quit without a dialog whenever copies are kept, even with askToSaveOnQuit = on or a com | Yes: the close request always quits at once and keeps the copies. |
| [ ] | TR15 | What should the setting that brings back the save prompt be called? | askToSaveOnQuit = on/off, off by default, in the settings file only (no command). |
| [ ] | TR15 | What should a restored tab show? | ↺ after the tab name while the restored change is unsaved, plus the message 'Restored unsaved changes from 14:32' (or '12 Nov 14:32' on another day) at start an … |
| [ ] | TR15 | What should happen to recovery copies written before this package (no header)? | Refuse them like damaged copies and set them aside as .bad; they existed only in this round's unreleased builds. |
| [ ] | TR15 | Should an empty File ▸ New File tab come back at the next start? | No: an empty new tab gets no copy and does not come back. |
| [ ] | TR15 | How soon after an edit is the copy written? | 1 s after the last change, and at most 3 s while typing continues. A copy is written only when its buffer changed. Recorded in docs/decisions/WP7-TR15-hot-exit. |
| [ ] | FX8 | Scan order and duplicates: real folders first, then links; each real folder once; a link to a file inside is listed unde | As described; recorded in docs/decisions/WP7-FX8-safety-parity.md |
| [ ] | FX8 | A link into a folder the scan skips by name (.lake, .git, node_modules) is followed when its target is inside the worksp | Followed (ripgrep likewise matches skip rules on the path as reached) |
| [ ] | FX8 | The permanent-delete detail for a single file: VS Code says 'You can restore this file using the Undo command.' | IDEiL says 'This action is irreversible!' for files and folders, since it cannot undo a delete |
| [ ] | FX8 | Box around markers in the pixel chrome | Marker glyph only, without TR14's warning-coloured box (the box stays a cell feature) |
| [ ] | FX8 | Native window title and detached web window titles | Markers shown there too |
| [ ] | FX-TR2a | Dialog for unsaved tabs with no recovery copy: which form? | One form for both cases: the quit dialog's Save All / Discard / Cancel, matching VS Code's save question for the copies it could not back up |
| [ ] | FX-TR2a | Discard in that dialog: what happens to the copies? | Keep the others, remove the named tabs' older copies |
| [ ] | FX-TR2a | The close button and macOS's quit request when a tab has no copy | Ask: losing the text without a word is worse. This narrows TR15's default 1 |
| [ ] | FX-TR2a | Is the scratchpad's input among the tabs a quit asks about? | No |
| [ ] | FX-TR2a | While copies cannot be written at all (folder unwritable, disk full) | As with recovery off |
| [ ] | FX-TR2a | Message wording | As listed |
| [ ] | FX-TR2a | A damaged copy of another workspace whose header still reads | Only when its own workspace opens (follows from reading only headers at start) |
| [ ] | FX-TR2a | Fuzz reach floor for recovery-copy and settings-session | 35 % (the measured share is about 50 %) |
| [ ] | FX-TR2b | The product now ignores IDEIL_WORKER_EXE, IDEIL_GUI_BIN, IDEIL_BLUEPRINT_GENERATOR and IDEIL_TRUST (file and off); only | All four are test-build hooks (TR9's rule: a variable that runs a program is a hook). IDEIL_TOOLCHAIN, LEAN_SYSROOT, ELAN_HOME, IDEIL_DOCS, IDEIL_BOOKS, IDEIL_K … |
| [ ] | FX-TR2b | For the review's note on A4: the trust prompt now has one extra line for folders: 'Trusting a folder also trusts every f | Add the one sentence, for folders only; no checkbox. |
| [ ] | FX-TR2b | A folder whose real path holds a line break, a control character or a blank at its end can no longer be trusted permanen | Refuse such paths (TrustStore.recordable). |
| [ ] | FX-TR2b | The Project Stats fingerprint follows no symbolic link, matching what the stats page itself reads. The brief named the w | Follow no link, with the scan's caps (20000 files, 12 levels). |
| [x] | FX-TR2b | IDEiL.app no longer puts the project's toolchain at the head of PATH. Typing `lean` in the terminal panel of a project o | IDEiL's own toolchain bin first on PATH (the else branch kept); nothing is run at start-up. — decided (decision 114), changed: in a trusted folder a shell opened in the terminal panel has PATH without IDEiL's own toolchain, so elan's shims follow the project's lean-toolchain; restricted folders keep IDEiL's own; nothing runs at start-up |
| [ ] | FX-TR2b | Git's trust subject is now found from the real path. When a folder is opened through a link, the prompt names the physic | Use the physical repository, as git does. |
| [ ] | FX-TR2b | Deletes now refuse folders nested more than 100 levels deep, and the error names the deleted root folder rather than the | A 100-level limit (one open file handle per level). |
| [ ] | FX-TR2c | Workspace: Manage Trust… on a trusted folder shows the trust records that cover it, with Stop Trusting (VS Code's Manage | Built, as in VS Code; Close is the selected button. |
| [ ] | FX-TR2c | After Stop Trusting, does the trust prompt open by itself? | No: only the banner shows, as in VS Code's window after Don't Trust. |
| [ ] | FX-TR2c | Which environment variables does the product still honour? | LEAN_SYSROOT (Lean's own variable, no more reach than ELAN_HOME), IDEIL_DOCS and IDEIL_SOURCE (content only) stay. IDEIL_TOOLCHAIN, IDEIL_GUI_NO_DIALOGS, IDEIL_ |
| [ ] | FX-TR2c | The marked set and control characters. | Added: U+00AD, U+034F, U+115F, U+1160, U+17B4/5, U+180E, U+2028/9, U+3164, U+FFA0 and the tags U+E0000–E007F. C0 controls and DEL show as Control Pictures (as V … |
| [ ] | FX-TR2c | Blueprint Build in restricted mode, on a project with no blueprint of its own. | It opens the trust prompt again, like the other site entry points. The trust flow's stale expect was replaced with that. |
| [ ] | FX-TR1 | Which pages may fill the Scratchpad (lean:scratch/)? | Bundled books only |
| [ ] | FX-TR1 | How does code a page put into the Scratchpad run? | Run button only |
| [ ] | FX-TR1 | Run with a book beside a Lean file: switch to the Lean file's group at the press? | Switch at the Run press |
| [ ] | FX-TR1 | A local file opened in a web tab: may it follow links to other local files, and may Open in Browser open file: addresses | file to file allowed; Open in Browser http(s) only |
| [ ] | FX-TR1 | A redirect of IDEiL's own load of an internet page (e.g. http to https) | Followed in the tab |
| [ ] | FX-TR1 | Emoji presentation selector U+FE0F: mark it like the other variation selectors? | Mark it |
| [ ] | FX-TR1 | Clear git's repository-choosing environment also for the user's own Source Control commands? | Every git call |
| [ ] | FX16a | A pressed mailto: link reloads the tab's page before the address goes to the system. This keeps the fix in Lean, with no | Lean-only fix |
| [ ] | FX16a | A page script's mailto: navigation without a press now opens nothing and says nothing. Before, it showed the refusal mes | Silent |
| [ ] | FX16a | The Scratchpad's input is named in the quit question only when recovery copies are on but cannot be written, not when th | Only when copies are on but not writable |
| [ ] | FX16a | When the quit question names only the Scratchpad's input, Save All saves nothing and IDEiL stays open; Discard quits. | Keep Save All / Discard / Cancel |
| [ ] | FX16a | A message line over the engine's size cap now ends the busy mark, since the status in that line is lost with it. A worke | Clear the busy mark |
| [ ] | FX16a | A request head's size counts its closing blank line: exactly 64 KiB including the blank line is read, one byte more gets | Count the blank line |

### Engine (routes, workers, toolchains)

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | EN8 | Order of rows in the References tab | The open file's rows first (the engine's live answer), then the other files sorted by path, each file by position. |
| [ ] | EN8 | Message after a project-wide answer | 'N references in K files (Enter jumps)', plus '; J files edited since the build (lines may have moved)' and '; U modules not built (their uses are missing)' whe … |
| [ ] | EN8 | Cap on the number of rows for a package declaration used all over Mathlib | No cap; every use is listed, as Lean's server does. |
| [ ] | EN8 | Rows from files edited after their build | Listed at their stored positions and marked '(edited since its build)', not dropped. |
| [ ] | EN8 | Toolchain .ilean files (Init/Std/Lean) | Not read; a core constant falls back to the old text count of other files. |
| [ ] | EN1 | How should EN2 talk to lean-beam: LSP directly to Lean's server with Beam's plugin loaded, through the lean-beam-mcp ser | LSP directly to Lean's server with the plugin. The MCP server and the CLI read only the saved file on disk, have no completion, and the CLI writes .beam/ into t … |
| [ ] | EN1 | The observation shows that the Beam route without its plugin is plain `lean --server`, which already answers hover, defi | Keep older toolchains limited, as decided; recorded in the decision file for the owner to revisit |
| [ ] | EN1 | Which 4.36 toolchain should be used until 4.36.0 is released? | v4.36.0-rc2 now, with routing on 'version 4.36 or newer' |
| [ ] | EN5b | May a later file of a project with precompiled libraries (Rokicki: VersoBlueprint, MD4Lean and lean_vir set precompileMo | No. A project counts as precompiled when a workspace lakefile turns precompileModules on or declares an extern_lib, or when any file's answer lists dynlibs or p … |
| [ ] | EN5b | How is the restart announced? | One message on the message line. Nothing is shown when the answer is the same; a not-built answer shows the existing warning, late. |
| [ ] | EN5b | Scheduling class and timeout of the per-file check | Utility class (FE7's clamp), 30 s timeout; a timed-out check shows a warning. |
| [ ] | EN6 | When does a tab's worker start? | The first time the tab is shown (active in an editor group), not when a session restores tabs in the background. This matches VS Code's Lean extension. |
| [ ] | EN6 | Which kept workers run at the normal priority, and which are parked? | The active tab of each editor group runs normally (both files of a split); every other kept worker is parked at utility priority. |
| [ ] | EN6 | How is worker memory shown? | The label tail is ` (pid N, K workers) rss=TM`, the total in MB. One worker keeps today's ` (pid N) rss=NM`. The window's hover lists each worker. Lean: Show En … |
| [ ] | EN6 | What does a document show while its worker is being replaced? | The diagnostics shown before stay until the new worker has finished checking the file. The label says ` stale`, and the message line says the worker was restart … |
| [ ] | EN6 | Which engines go into the pool? | Only the supervised engine. The embedded engine has one search path per process, and the external engine is re-pointed at each file of its workspace; both stay … |
| [ ] | EN2 | A Lake project with no lean-toolchain: which toolchain does the routing use? | IDEiL's engines; the external engine runs IDEiL's own `lean` by full path (route `own`) |
| [ ] | EN2 | A toolchain whose name names no version (nightly, linked) but carries Beam's plugin | Beam; a toolchain older than 4.36 with a plugin file gets the plain server |
| [ ] | EN2 | Which Beam request feeds the infoview's structured goals? | goalsPrev (the goals before the tactic at the cursor), falling back to plainGoal |
| [ ] | EN2 | How long does a document stay open on the project's server? | Until its last tab closes (decision 32 applied per file through Lean's own workers) |
| [ ] | EN2 | Should IDEiL's 4.35.0 projects change when the external engine is chosen for them? | Unchanged |
| [ ] | EN2 | Which route does a toolchain name without a version (nightly, linked) take? | Beam when its directory carries the plugin dylib, otherwise the plain server; a toolchain older than 4.36 that has a plugin file gets the plain server … |
| [ ] | EN2 | Where do the infoview's structured goals come from on Beam? | $/lean/goalsPrev (goals before the tactic at the cursor), falling back to $/lean/plainGoal text when Beam answers none or an empty list |
| [ ] | EN2 | How long does a document stay open on the server? | While any tab holds it; it closes with its last tab, and the project's server ends with the project's last tab (decision 32 applied per file) |
| [ ] | EN2 | What does the engine label show? | 'external' as before; the engine's status label is 'lean --server + beam (pid N)' on the Beam route; EN4 writes the user-facing messages |
| [ ] | EN3 | When the project's server does not answer a request, how often should IDEiL say so? | One note on the message line the first time the feature is switched off. After that, a request the user makes (F2, F12, Ctrl-Space) shows the same message again … |
| [ ] | EN3 | Scratchpad over lean-beam: lean-beam's `runAt` takes only one command per call. Is running each command on its own accep | Each top-level command runs on its own at the end of the file, so a `def` in one command is not seen by the next. |
| [ ] | EN3 | Scratchpad on the plain route (Lean older than 4.36): should it work at all? | It says it needs lean-beam or a 4.35.0 project. The alternative, re-checking the whole file in a hidden second document on every run, costs the file's full chec … |
| [ ] | EN3 | Beam's goal 'removed' marks: Beam gives no link between the goals before and after a tactic. How should goals be matched | Match by case name, else by position in the list; a goal with no match gets no mark. |
| [ ] | EN3 | Find All References on the external engine: should the server's answer be mixed with IDEiL's own .ilean reader? | Server only. The .ilean reader parses Lean 4.35's format, which other toolchains may change. |
| [ ] | EN3 | The server names files by their real path (/private/tmp/...). Which spelling should rows and tabs show? | The project root's spelling as it was opened (/tmp/...), so a row opens the tab that is already there. |
| [ ] | EN7 | Should IDEiL ship an engine worker linked against the toolchain's shared Lean runtime (libleanshared/libInit_shared/libL | Not done here; the static worker leaves the plugins out silently. The plumbing is in place, so a shared-runtime worker loads them with no further change. |
| [ ] | EN7 | Should the parity baseline include the project's own options (lake setup-file's options) on both lean columns? | Yes: Lean's server elaborates with them and the engine now does too. |
| [ ] | EN7 | Should the lookup's Lake runs use 4 threads unless LEAN_NUM_THREADS is set? | 4 threads; the user's own LEAN_NUM_THREADS wins. |
| [ ] | EN7 | Should the static worker leave plugins out silently? | Silently: the result is the same as Lean's server's, only slower, and the user cannot act on it. Recorded as QA10-EN7-03. |
| [ ] | EN7 | Should precompiled projects start later files from the project record while the engine cannot load plugins? | Yes; a late answer's plugins do not count for such an engine. A late answer with other Lake options restarts the engine once, with a message line saying so. |
| [ ] | EN9 | How does the worker find the toolchain's libraries at run time? | C launcher ideil-engine-rt; the static built-in engine is kept as the fallback. Rejected alternatives and evidence are in docs/decisions/WP7-EN9-shared-runtime- |
| [ ] | EN9 | Start rule for projects with precompiled libraries once plugins load | Full lookup, from the measurements in section 6. A finer per-library rule is left for a later package. |
| [ ] | EN9 | How and when is the fallback shown? | Once per run, on the message line. |
| [ ] | EN9 | What happens when the launcher cannot load a library that passed the check? | Switch that file and the rest of the run, with the message. |
| [ ] | EN9 | Is IDEIL_WORKER_RUNTIME=builtin a user-facing variable or a test hook? | Documented in the User Guide's Environment Variables chapter. |
| [ ] | EN4 | Banner frequency: should the one-time message about another toolchain be shown once per project per run, or remembered a | Once per project per run, as a notification (VS Code's Lean extension shows nothing comparable) |
| [ ] | EN4 | Status-bar tag wording for the external routes | [v4.34.1 · Lean server], [v4.36.0 · lean-beam], [v4.99.0 not installed]; no tag on IDEiL's own toolchain |
| [ ] | EN4 | When elan's default is a channel such as `stable`, which version should IDEiL use? | The newest installed release, never resolved online; online elan could first install a newer one |
| [ ] | EN4 | A request that crashes the server's worker: how long should its feature stay off? | Until Restart Engine, with one message |
| [ ] | EN4 | No lean-toolchain file and elan names a toolchain that is not installed: what should happen? | Start nothing (decision 88). A lean-toolchain file naming a missing toolchain keeps EN2's fallback to IDEiL's Lean with a warning |
| [ ] | EN4 | Should IDEiL honour the ELAN_TOOLCHAIN environment variable first, as elan does? | Yes. The terminal-test harness sets it for loose files, so the test of a project without lean-toolchain unsets it |
| [ ] | EN4 | Kernel and check items for a project whose named toolchain is not installed | They name the project's toolchain, e.g. kernel: cpp (Lean v4.99.0), although IDEiL's own Lean runs it; the tag says not installed |
| [ ] | FX-ENa | When a project's lean-toolchain names a toolchain that is not installed, should IDEiL check the file with its own 4.35.0 | Check it outside the project: the file is checked, project imports show one clear error, nothing of the project is built. The warning says the toolchain is not … |
| [ ] | FX-ENa | An empty, malformed or unreadable lean-toolchain: where should the external engine run? | Same as not installed (route missing, server in /). The embedded and supervised engines still run there without Lake, as before. |
| [ ] | FX-ENa | Control files that are symbolic links (lean-toolchain, elan's settings.toml, the lakefile, lake-manifest.json): read the | Never through a link. A linked lean-toolchain gives route missing with '... is a symbolic link'; a linked settings.toml reads as no settings. elan itself follow … |
| [ ] | FX-ENa | A lean-toolchain above a project that exists but can't be read (FIFO, link, too large): what should happen? | Stop with the reason (route unresolved), as elan itself could not read it. |
| [ ] | FX-ENa | Size limits for control files | lean-toolchain 4 KiB, elan's settings.toml 64 KiB (refused above), lakefile read up to 64 KiB for the package name, lake-manifest.json 1 MiB (counts as none abo … |
| [ ] | FX-ENa | IDEiL's own toolchain not found: fall back to a `lean` on PATH? | No PATH fallback; the engine does not start and the message says what to install. |
| [ ] | FX-ENa | The shared-runtime launcher and DYLD_ variables | Refuse any DYLD_ variable (exit 70); IDEiL starts the worker, the extractor's worker and the code-site generator with all of them cleared. |
| [ ] | FX-ENa | Engine suite when the suite's toolchain is not installed | Fail: nothing in the suite can run without that toolchain, and a bare lake would be elan's proxy. |
| [ ] | FX-ENb | How a stopped file looks: the engine item reads `external ✗ stopped [v4.34.1 · Lean server]` and the infoview says "The | As described; VS Code instead shows a red bar in the gutter and a Restart File button. |
| [ ] | FX-ENb | A killed or crashed worker is started again by itself, once per text within 60 s, with no note. VS Code waits for an edi | Started again by itself, once per text within 60 s, no note (as the QA pass asked). |
| [ ] | FX-ENb | When a request crashes the worker: switch its feature off after two crashes for the same text, for that file only, until | Two crashes, that file only, back on after an edit. |
| [ ] | FX-ENb | How long one write to the external server may wait before the server is stopped and reported. | 10 s |
| [ ] | FX-ENb | Which files ask no trust question: a file whose real path lies in an installed toolchain's src/ folder (elan's toolchain | Only those src/ folders, matched by real path. |
| [ ] | FX-ENb | In the terminal, a message on two or three rows now wraps to the right of the side bar. | Wrap right of the side bar; a one-row message is unchanged. |
| [ ] | FX-ENb | `ideil-engine --engine external` now asks the server for every feature; only --decl-status, --audit and --hover-goal pri | As described. |

### Scale fixes

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | FX-SC | Should a hidden tab reloaded from disk (or left with an unsent edit) send its text to its kept engine right away? | Yes, right away (VS Code sends every document change to the server); the return still compares the full text |
| [ ] | FX-SC | Wording of the engine item's hover and memory total | 'N engine workers, M MB resident in total'; with two or more workers an extra line 'Pages the workers share (the imported .olean files) count in each worker's s … |
| [ ] | FX-SC | How should workspace-symbol rows of a file edited since its build be marked? | Append '(edited since its build)', the References panel's wording |
| [ ] | FX-SC | JSON nesting cap for project files | 512 levels; a deeper file is refused with one message and handled like a malformed file |
| [ ] | FX-SC | What the check item shows after the restart for a late Lake answer | 'check: -', then the after-open check runs again on the new engine |
| [ ] | FX-SC | Scenario 95: fix the scenario or the product? | Fix the scenario (180 columns). The product keeps wrapping long messages upward over the panes; no marker on a covered row |

### Blueprint and the stats page

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | BP3 | Name and place of the user command for the extractor | Blueprint: Extract from Code, palette only (on the menu exemption list); the result goes to the message line. BP4's Blueprint: Open is meant to become the usual … |
| [ ] | BP3 | Which modules count as the project's code | Root package plus path packages; Verso documents left out; a duplicate-name module and its importers skipped, with the reason reported. |
| [ ] | BP3 | What counts as a declaration | Private declarations included; generated companions and structure fields stand for their type. The research view is still available with --compat. |
| [ ] | BP3 | Where the data lives | ~/Library/Caches/ideil/autobp/<hash>/ (IDEIL_AUTOBP overrides it; off keeps the data in memory), never in the project. |
| [ ] | BP8 | Order and look of the node view's Axioms row: sorry first, then other axioms, then compiler-trusted ones, the standard t | As described; each item also has a tooltip naming its class. The shared status tokens planned for later packages may restyle the tags. |
| [ ] | BP8 | Visible wording for the class 'other' (an axiom the project or a dependency declares) | Tag text 'extra axiom'; the markup token stays 'other' |
| [ ] | BP8 | Memoisation design: keep one remembered answer per declaration name on top of Lean's own collectAxioms (which already lo | Remember answers per name, stored with the environment (the fork's existing importedInspectionCache pattern) |
| [ ] | BP9 | What does 'not in the build' mean on the stats page? | Three classes per file, decided by whether a project library directory holds the file's .olean |
| [ ] | BP9 | Which declarations are counted? | The first option |
| [ ] | BP9 | How are lines classified? | cloc style (Noperthedron shows 13,616 lines where wc -l gives 13,615) |
| [ ] | BP9 | Which files are scanned? | Every .lean file under the root outside hidden directories |
| [ ] | BP9 | How is the README description extracted? | Plain text, 600-character cap |
| [ ] | BP9 | How is the licence identified? | The first option |
| [ ] | BP9 | Should the stats re-read README, licence and source files when the generator runs, so edits no Lean module imports still | Yes, refresh at generator start |
| [ ] | BP9 | What are the progress buckets? | The graph's fill statuses |
| [ ] | BP10 | Without comparator.json, which theorems does the headline judge? | Every theorem the challenge states (a proved helper lemma in a challenge would be judged too). lake comparator itself requires theorem_names. |
| [ ] | BP10 | Without comparator.json there is no list of permitted axioms. How should the card judge the axioms? | No list. axiomsPermitted is null; BP13 words the result, for example 'on the three standard axioms'. |
| [ ] | BP10 | When `vbp build` builds the challenge, what should it print? | Errors only. The challenge's sorry warnings are expected; a failed build is reported and the site is still generated. |
| [ ] | BP10 | Should the headline be described as a verdict? | A summary for readers; the fork's MANUAL says lake comparator remains the authority. |
| [ ] | BP11 | Are the dark values of the status tokens right? Pale fills become dark tinted fills: not ready #262c37, definition #1b1f | These values (Tailwind-like steps mirroring the light palette); the light values are unchanged |
| [ ] | BP11 | Group-overview nodes (the tab nodes of the group view, which mix their members' colours) keep the mix of the light value | Keep the light mix in both themes; no test site has groups. Theming them needs a JavaScript pass after each render. |
| [ ] | BP11 | The Summary's status cards ('Ready now', 'Fully closed', 'Ready to formalize', 'Formalized, ancestors open', 'Blocked or | Stripe on those six cards: ready blue, formalized green, fully closed dark green, blocked amber |
| [ ] | BP11 | Token naming: 15 tokens in the existing --bp-color-status-* family, named after the graph's own status names, plus label | Fifteen tokens named after the graph's status names (not-ready, definition, ready, incomplete, formalized, formalized-with-ancestors, unresolved, plus -text and … |
| [ ] | BP13 | Where in the table of contents should the automatic page go? | At the end of the top-level parts, after Ready to Prove, Dependency Graph and Blueprint Summary |
| [ ] | BP13 | Which links does the identity band show? | The sidebar links (Rokicki: GitHub; Noperthedron: GitHub, Upstream), since git data is excluded |
| [ ] | BP13 | Which dependency versions are shown? | Direct requires, for example 'mathlib v4.35.0 · 56a0058' |
| [ ] | BP13 | Should the home-page strip and a link from the Summary to the page (both from the older BP13 spec) be built? | Not built: the owner named the left bar as the way in; there is no IDEiL menu entry |
| [ ] | BP13 | Should the fork's reproducibility test of the generator keep the stats page? | The test passes --no-stats-page: the page reports which modules are compiled, which changes while Lake builds the other tests in parallel (seen once as a flaky … |
| [ ] | BP16 | Should the manual get a screenshot of the Project Stats page (a new docs_blueprint_stats script for scripts/docs-shots.s | No screenshot; the guide describes the page in words, and the WebKit captures in docs/qa/round8/bp13/ remain the visual evidence. |
| [ ] | BP16 | Which way of turning the page off should the guide recommend? | statsPage := false. The guide says --no-stats-page works only on a generator run by hand, because vbp build does not pass flags on. |
| [ ] | BP16 | The freshness fingerprint misses files the stats page shows (README, licence, comparator.json, the challenge module, Lea | Documented only (guide and architecture chapter point to Blueprint: Rebuild (force)); the fix is proposed for a later package. |
| [ ] | BP4 | Blueprint: Open on a project without a Verso blueprint generates the site straight away (the message line says so) inste | Generate without asking |
| [ ] | BP4 | A new palette-only command, Blueprint: Open Site Generated from Code, opens the generated site in any project, including | Palette only, on the menu exemption list |
| [ ] | BP4 | On a project without a Verso blueprint, Blueprint: Build and Rebuild (force) generate the site again (from the changed m | Yes |
| [ ] | BP4 | How are nodes numbered and when does the graph open on the module view? | Numbered the fork's way (theorems as Theorem n.m, every other declaration kind as Definition n.m); the graph opens on the module view above 300 declarations; no … |
| [ ] | BP4 | Generated sites show the headline card as 'not compared', because the generator does not load the Comparator solution's | Shown as not compared |
| [ ] | BP4 | Where should IDEiL look for the generator? | IDEIL_BLUEPRINT_GENERATOR, then a vbp beside IDEiL's executable, then the project's own VersoBlueprint build. Nothing is bundled yet. |
| [ ] | BP7 | Blueprint: Build and Rebuild (force) on a LaTeX (leanblueprint) blueprint: show the message only, or show it and then ge | Show the message first, then generate the site (BP4's behaviour for projects without a Verso blueprint). |
| [ ] | BP7 | Blueprint: Build and Serve on a project without a Verso blueprint (it used to run `lake exe vbp build --serve` and fail) | Serve the generated site in process, generating it first when there is none. |
| [ ] | BP7 | Wording of the import warning | 'imports not built: A.B; run build (F7)' inside the default target; 'imports not built: A.C is outside the default target; run lake build A.C' outside it; 'impo … |
| [ ] | BP7 | Restricted folder: what the trust prompt says for a LaTeX blueprint | Two extra lines at the top ('This project has a LaTeX blueprint (leanblueprint);' / 'IDEiL does not build it.'), then BP4's lines; Trust then runs the command t … |
| [ ] | BP7 | Which line a failed build's summary quotes | The last 'error:' line; Lake's closing 'error: build failed' only if there is no other; otherwise the last output line; cut at 120 characters. |
| [ ] | BP4b | Ego view defaults: opens at 1 hop, page offers up to 3, centre node outlined in the link colour, link labelled "Neighbou | As described |
| [ ] | BP4b | Source excerpts on chapter entries stay folded under "Source" (as BP4 had them). Keep? | Folded |
| [ ] | BP4b | The source link goes to GitHub at the checkout's commit (as Verso blueprint sites do). Without a GitHub origin the file | GitHub link, otherwise plain text |
| [ ] | BP4b | Docstrings render as Markdown with raw HTML shown as text, and links other than web, mail and site-relative ones are dro | Sanitised Markdown |
| [ ] | BP4c | Should the generator ship as a library on the toolchain's shared runtime (53.6 MB, no static fallback in the bundle), ra | Shared-runtime library. If the runtime fails the check, the project's own vbp is used; with none, a message says why. |
| [ ] | BP4c | Is it acceptable that the generator library reuses the launcher and its C entry file unchanged, so the library's exporte | Reused; no new C file and no change to the launcher. |
| [ ] | BP4c | Where may generator-build.sh look for pinned sources without network? | IDEIL_GENERATOR_SOURCES, the main checkout's generator packages, manual/.lake/packages, the fork clones beside the repository, and /tmp/rok5 and /tmp/noper5. Ne … |
| [ ] | BP4c | On a first Blueprint: Open, should the build message (declarations plus the Graphviz clause) replace the web tab's 'Open | Yes, via SiteOpen.note?. |
| [ ] | BP4c | Should BUILD-INPUTS.json record the generator's pins in every bundle, including --no-generator builds? | Always recorded; BUILD-OUTPUTS.json shows whether the library is in the bundle. |
| [ ] | BP5 | When a statement comes from the declaration's own docstring, the Lean side still shows that docstring, so it appears in | Keep it on the Lean side too (BP2: the Lean side always has signature and docstring) |
| [ ] | BP5 | A docstring counts as an informal statement only when it contains math ($…$, $$…$$, \(…\), \[…\]). OK? | Only docstrings with math |
| [ ] | BP5 | The informal proof (TeX proof environment, LeanArchitect proof :=, the manifest's proof) is shown folded in the node vie | Show it |
| [ ] | BP5 | \uses{…} in leanblueprint TeX is read but adds no graph edges; the generated graph keeps the edges of the compiled code. | Edges from the code only |
| [ ] | BP5 | After generating, the message line counts statements per source (e.g. "statements 82 from the blueprint, 5 without"). OK | Counts on the message line |
| [ ] | BP5 | A statement's title (TeX [title], LeanArchitect title :=) is shown in bold before the statement. OK? | Bold title before the statement, read as Markdown |
| [ ] | FX-BP | Inline event handlers are blocked on every served page, so clicking the backdrop behind Verso's contents panel in narrow | Keep script-src-attr 'none', as the brief specifies. |
| [ ] | FX-BP | javascript: addresses are blocked, so the Lean Language Reference's "Live" links (javascript:openLiveLink, 407 of them o | Accept it: script addresses stay blocked. |
| [ ] | FX-BP | No measured site uses frames, so the policy sets frame-src 'none' and frame-ancestors 'none' rather than 'self'. Keep th | 'none' for both. |
| [ ] | FX-BP | When a generated site's challenge does not build, IDEiL runs the generator with --no-comparator and then replaces the pa | Keep IDEiL's replacement; the fork follow-up is noted for the overseer. |
| [ ] | FX-BP2 | The content policy allows only inline scripts in a page's head. Accept? (This changes FX-BP's choice 1. Theorem Proving | Head-only, the same rule for every site |
| [ ] | FX-BP2 | Should the Comparator challenge also be left out when only its solution module is present? (Needed because .ilean files | Yes, left out |
| [ ] | FX-BP2 | How should a generation waiting for another one be stopped? | Build: Cancel stops the wait (no new command or key); IDEiL retries every second |
| [ ] | FX-BP2 | Which saves should trigger the freshness check while the generated site is shown? | Any saved non-Lean file inside the project, debounced 2 s |

### TeX (LeAnTeX in IDEiL)

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | TX5 | Dashed rules (\hdashline, ':' columns) in the display list: which dash pattern? | LeAnTeX's own pattern: dashes three times the thickness, gaps at least twice the thickness, fitted so the line starts and ends with a dash; browsers each have t … |
| [ ] | TX9 | Should docstrings inside attributes get any preview setting of their own? | Same rules as any docstring, no separate setting (defaults 2) |
| [ ] | TX9 | String literals inside attributes are skipped when counting brackets but keep the attribute colour; multi-line strings i | Attribute colour kept, as the plan asks (rest of the attribute's highlighting unchanged) |
| [ ] | TX4 | Engine default: auto uses LeAnTeX for every formula it lays out with KaTeX's own metrics for each glyph. It sends to KaT | auto as described (literal reading of the plan's 'Lean when it accepts and supports the formula') |
| [ ] | TX4 | A colour name the browser does not know: what to draw. | Glyphs, rules and paths take the ink. So an unknown \colorbox colour draws an ink background, where a browser draws none. |
| [ ] | TX4 | Lines broken by a top-level \\: how they are stacked. | Each baseline at least 1.2 em below the one above (KaTeX's line height), with no overlap |
| [ ] | TX4 | TeX glyph faces are rasterised at quarter device pixels instead of FE11's whole pixels (faces 3-31 only). | quarter pixels (closer to WebKit at 1x) |
| [ ] | TX4 | Pixel-comparison tolerances (unmatched ink pixels per formula). | Paths alone: 1.5% at both scales. Paths with their glyphs: 5% at 1x and 3% at 2x. Each 32 px tile may shift by up to one CSS pixel. |
| [ ] | TX4 | IDEIL_KATEX=off now turns off only the web view; with the default engine, formulas are still drawn by LeAnTeX. | web view off only (the m1 flow sets IDEIL_MATH_ENGINE=katex to keep the approximation) |
| [ ] | TX6 | What size and placement should formulas have in the hover? | The prose size × 1.21 (KaTeX's 1.21em). Display formulas are centred, with the 8-point block gap around them and no extra margin. |
| [ ] | TX6 | How tall should infoview rows with formulas be? | Inline formulas keep their row and shrink to fit a row plus a quarter row above and below, as in the editor and the preview. Display formulas take whole rows. T … |
| [ ] | TX6 | What does a hover or the infoview show while a formula's KaTeX bitmap is pending, or when KaTeX rejects it? | Its source. The brief asks for nothing approximated in the GUI; the editor shows its approximation while pending. |
| [ ] | TX6 | Should a theme change re-render an open Markdown preview? | Yes: its rows' colours come from the theme, so it renders again (bug QA10-TX602). |
| [ ] | FX-TX | With the default engine (auto) and the web view still there, does a formula with characters KaTeX's fonts lack still go | Yes, while the web view exists; without it LeAnTeX draws the formula with the measured advances. TX8 then makes LeAnTeX draw all of them. |
| [ ] | FX-TX | How do the Markdown preview and the infoview show a formula both engines reject? | Its source with delimiters, in the error colour, underlined, as the editor marks it (KaTeX itself shows the source in red when it does not throw). |
| [ ] | FX-TX | How is an inline formula wider than the pane handled in the preview and the infoview? | It breaks between its parts as a browser breaks KaTeX output; a display formula, or a piece that still does not fit, stays on its row, flush left, cut at the pa … |
| [ ] | FX-TX | Where does a formula cut by the editor's right edge go? | It starts at its own first cell (flush left) and is clipped before the » overflow mark. |
| [ ] | TX8 | IDEIL_MATH_ENGINE, IDEIL_KATEX and IDEIL_MATH_TRACE after the removal? | All three gone: not read, a value still set is ignored, the harness stops setting them (scripts/gui-smoke.sh m1_math). |
| [ ] | TX8 | tests/gui/math_parity.sh --regen? | Refuses (exit 2) and prints SOURCE.txt. |
| [ ] | TX8 | At 1x, an inline formula too tall for its row (it would shrink below 70 %): keep the Unicode approximation, or draw it s | Keep the approximation; the QA9-107 checks now run on LeAnTeX with a four-row matrix. |
| [ ] | TX8 | The scripted GUI's `math` probe output? | `ready R failed F drawn D`; the `pending` expects in 9 flows updated. |
| [ ] | TX8 | m1_math smoke flow? | Runs on LeAnTeX with the engine off (env IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on). |
| [ ] | FX-TX2 | Are the limit values right? maxSize 100 em, maxTokens 20,000, 10,000 source characters, 1,000 em wide or high, 10,000 it | These values (docs/decisions/WP7-FX-TX2-formula-cost.md, section 2 and 'Defaults taken') |
| [ ] | FX-TX2 | Is the reason text for a rejected formula right? Shown in its hover and on the editor's block row, without the 'KaTeX: ' | This text |
| [ ] | FX-TX2 | A display formula taller than 200 rows is cut at that height in the editor and in the panes, so its lower part cannot be | Cut at 200 rows, as a wide formula is cut at the pane's edge |
| [ ] | FX-TX2 | A hover's formulas beyond its 32,768-op budget show their plain source. Is that acceptable? | Plain source, as a formula LeAnTeX rejects shows in a hover |
| [ ] | FX-TX2 | A path mask over 65,536 px is filled in the background and appears one frame or more after its formula. Until then the f | Background fill; no frame waits for a large mask |

### Library and books

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | LB1 | Should a press on Open in Scratchpad only fill the Scratchpad (Enter runs it), or also run it at once? | Fill only; Enter runs it (a page cannot make IDEiL run code; one press, one action) |
| [ ] | LB1 | With the book beside a Lean file in two editor groups, should the link move focus to the Lean file's group? | Yes: the Lean file's group becomes active so Enter runs in its context; without a Lean file the message says one is needed |
| [ ] | LB1 | How should the link look and where should it go? | Small right-aligned 'Open in Scratchpad' under each example (after its outputs), hidden outside IDEiL's web view |
| [ ] | LB1 | The Reference's tutorials need a package outside the allowed fetches. How should its links into them work? | Its 5 cross-references into the tutorials become plain links to https://lean-lang.org/doc/tutorials/4.35.0/ |
| [ ] | LB1 | Should code that is typed or pasted into the Scratchpad keep its newlines too? | Typing and paste unchanged (one line); only lean:scratch links keep newlines; the history file stores a newline inside a command as U+2028 |
| [ ] | LB3 | Mathematics in Lean has no commit pin: this package may not fetch, so Get fetches the default branch and records the com | ref and commit left empty; the pin is left for LB4 |
| [ ] | LB3 | Update fetches the tag v{lean} (v4.35.0). Whether MIL publishes such tags is unverified; without the tag, Update fails a | update-tag = v{lean} |
| [ ] | LB3 | Update replaces the folder: the old copy, with the user's changes, goes to the Trash, the trust record is dropped and th | fresh copy, old copy to the Trash, trust asked again |
| [ ] | LB3 | Update and Remove each ask first in a dialog; one download runs at a time. | both ask; one download at a time |
| [ ] | LB3 | Until LB2 bundles the books, an included book's Open runs Help: Documentation. | Open = Help: Documentation |
| [ ] | LB3 | Menu and naming: Help ▸ Library, palette 'Help: Library', page heading 'Lean books (community)'. | as stated |
| [ ] | LB3 | The games are listed as two links: the Natural Number Game and the Lean Game Server's page, each with its licences as fo | two game links |
| [ ] | LB3 | The size shown before Get is the catalogue's own statement (MIL: 'about 70 MB', the repository size from the research); | catalogue statement, then measured |
| [x] | LB2 | Help ▸ Documentation now opens a listing of the manual and the Reference (one more click to reach the manual). Keep it? | A listing page at the documentation's root — decided (decision 114), changed: Help ▸ Documentation opens the manual itself; its front page links the bundled books and the listing |
| [ ] | LB2 | What should the listing page look like? | A plain page in the system colours, following macOS light or dark, no logo |
| [ ] | LB2 | Is the Library's note for Theorem Proving in Lean worded right? | "A link for now: it will be bundled when a revision for this Lean version exists" |
| [ ] | LB2 | The Reference's fonts ship in every format the book's build writes (about 40 MB of the 163 MB). Trim them? | Ship them unmodified |
| [ ] | LB2 | Keep the `bundle-app.sh --no-books` option? | Keep it; the default bundles the Reference and fails, naming --no-books, when the Reference cannot be built offline |
| [ ] | LB2 | Where should the Library's Open on the Reference show it? | In the documentation's tab (reused if open) |

### Provenance

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | PV1 | Where should {env} link? | To the User Guide's Environment Variables chapter (tag `environment`); there are no anchors for single variables. |
| [ ] | PV1 | Which {file} paths become links? | Only .lean/.c/.m/.h files, the extensions Ideil.Project.OwnSource accepts, so IDEiL can open the link. Other paths and directories are checked and shown as code … |
| [ ] | PV1 | How should omitted fields show in a fields excerpt? | One `…` line per run of omitted items, at the fields' indentation. |
| [ ] | PV1 | Should a signature excerpt keep docstring and attributes? | No: both are dropped, as an editor hover shows a signature. |
| [ ] | PV1 | Which chapters does the ratchet gate? | Only those listed in manual/ratchet.tsv (now just the new chapter); every other chapter is reported but not gated, per the brief. |
| [ ] | PV1 | Which C functions does the ratchet count? | Only names with an underscore. Ledger helpers like `where` and `find` collide with English and Lean. The {cfun} role itself accepts every function in a C or Obj … |
| [ ] | PV1 | Which page does {env} link to? | The User Guide's Environment Variables chapter (it has no per-variable anchors). |
| [ ] | PV1 | Which files does {file} link to? | Only Lean, C and Objective-C files, the extensions Ideil.Project.OwnSource.relOk accepts, so IDEiL can open the link. Other paths are checked and shown as code. |
| [ ] | PV1 | How does an excerpt show the fields it leaves out? | As one … line at the fields' indentation. |
| [ ] | PV1 | What does a signature excerpt leave out? | The docstring and the attributes, as an editor hover shows a signature. |
| [ ] | PV1 | Do excerpt hovers show proof states, and are excerpt names link targets? | Hovers show proof states; excerpt names are not link targets, because the API reference holds those. |
| [ ] | PV3 | What should a bundle built from a dirty tree link its manual's Source links to? | main; the identity says -dirty and BUILD-INPUTS.json records manual_source_links: blob/main |
| [ ] | PV3 | Should 'no /Users/ string in a shipped binary' allow the Lean release's own CI source paths (/Users/runner/work/lean4/.. | allowed; nothing else is |
| [ ] | PV3 | Should there be an override when a different raylib is installed? | no override |
| [ ] | PV3 | Should the host (macOS version, CPU) count toward the identity's inputs hash? | included; the signing identity is recorded only as 'ad-hoc' or 'named identity', never by name |
| [ ] | PV3 | How should the identity line name the input manifest? | added field; `source` and `identity.sh verify` keep their meaning |
| [ ] | PV4 | How should Verify This Build show its result? | A modal dialog in both UIs; the message line keeps the short verdict. VS Code has no such command. |
| [ ] | PV4 | Where does the command go in the menus? | Help ▸ Verify This Build just above About IDEiL, in the macOS menu bar and the terminal's menu. The native About panel cannot run it. |
| [ ] | PV4 | How should a symbolic link inside the app count? | A difference, not followed. This is stricter than scripts/build-manifest.py. |
| [ ] | PV4 | What if the terminal editor `ideil` is not beside the app? | Absent, not a difference: an app copied to /Applications on its own is still whole. |
| [ ] | PV4 | Where does the link to the engine's runtime check go? | The dialog says it in one line and points at the This Build page, which links the Shared-Runtime Worker section. A dialog can't hold links. |
| [ ] | PV4 | Should a changed manual page be named? | The manual is reported as a whole: BUILD-OUTPUTS.json records it as one tree hash. |
| [ ] | FX-PV | Verify This Build given a symbolic link to the app: which app is checked? | The app the link points to; the report's App: line names its real path, and the terminal editor is looked for beside the real app. |
| [ ] | FX-PV | The Library's record with a repeated key, or with a value that breaks its rule | The first line of a key counts; an invalid value is written and read as empty, so the page shows nothing for it and the book stays listed as downloaded. |
| [ ] | FX-PV | Wording of the Library's Update and Remove dialogs | Remove follows the Explorer's Delete: with a Trash, 'Are you sure you want to delete '<id>' and its contents?' and the button Move to Trash; without one, 'perma … |
| [ ] | FX-PV | Which partial download folders a sweep leaves alone | One whose owner file names a living process other than this one; one naming no process for 60 seconds after it was made; this process's running downloads. Quit … |

### Theme designer

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | TH1 | May IDEiL include the Machado, Oliveira and Fernandes (2009) colour-blindness matrices? The authors' page publishes them | Left out behind a clear stub: `cvdMatrix?` and `simulate?` answer none for protan, deutan and tritan. The machinery (Mat3, simulateWith in linear light) is read … |
| [ ] | TH1 | solveL returns the lightness closest to the background that meets the target (the smallest change of contrast). Is that | Closest to the background on the requested side. For a failing colour this is also the smallest change of lightness, as long as contrast grows steadily with lig … |
| [ ] | TH2 | Tab labels: the brief's words 'Status and Git', 'Info and Panel', 'Terminal', or the mock-up's 'Status+Git', 'Info+Panel | The brief's words in Tab.label; the designer's interface (TH5) may shorten them. |
| [ ] | TH2 | Diagnostics, messages and the error lens: on Status and Git (the severity colours, as the mock-up files them) or on Edit | Status and Git |
| [ ] | TH2 | Where do chrome.header, chrome.accent, editor.linkActive, panel.findEdge, chrome.helpBorder and the list slots go? | header and accent: Workbench > Text and accents; linkActive: Widgets > Hover; findEdge and helpBorder: Widgets > Widgets and find; list slots: Workbench > Lists … |
| [ ] | TH2 | Does a slot read only as the fallback of another (tabActiveBg under an unset chrome.widget, header under an unset infovi | Yes: a theme that leaves the first slot default shows it. |
| [ ] | TH2 | Subheading order on each tab (for example Syntax: Keywords, Names, Literals, Comments, Plain text)? | Written out in ThemeSlot.headings and listed in docs/THEMES.md |
| [ ] | TH3 | IDEiL's default seeds: VS Code Dark 2026's hues picked for the dark mode, with the error (#FF6E69) and attribute (#70B7F | These seeds |
| [ ] | TH3 | In IDEiL Dark and Light every line, guide and border reaches 3:1 against its surfaces (WCAG non-text target), so they ar | 3:1 for every mark |
| [ ] | TH3 | Where do IDEiL Dark and IDEiL Light appear? | Color Theme pick, command palette and View menu, after VS Code's presets |
| [ ] | TH3 | Should Fit link a slot to an exactly equal earlier slot instead of adding an override? This gives fewer overrides, and a | Link |
| [ ] | TH3 | ANSI black and white in the IDEiL presets: per mode, so all sixteen are readable on the terminal background (dark mode: | Readable per mode |
| [ ] | TH3 | The git tree's conflict colour takes the warning hue ('modified' takes info, as you decided). | Warning hue |
| [ ] | TH13 | What the scenes contain: the theme editor's sample text and diagnostics, files Sample.lean, Basic.lean and README.md und | As listed (decision file section 4.1). |
| [ ] | TH13 | The app hides toasts while a dialog is open, so the dialog scene cannot show both. Where should the notification go? | In the split scene: its own 'Moved Basic.lean to the other group' message, shown as a toast in the GUI and on the message line in the terminal. It is on the sam … |
| [ ] | TH13 | The size of the designer's list column and rows, used to derive the GUI reference preview. | A 40-cell list column (the record's 39 plus a divider), 2 header rows, 4 tray rows, 1 hint row and 1 probe row, as in the mock-up. They live in Scene.DesignerFr … |
| [ ] | TH13 | The terminal reference size of 96 × 28 hides the workbench's explorer, because the terminal needs 100 columns for it. | Keep 96 × 28 as the record says and note it; TH5 decides whether the terminal preview should be wider. |
| [ ] | TH13 | How a scene's minimum size is defined. | Per axis: the smallest size from which every region the scene needs is present, not empty and inside the window at every larger size up to 1440 × 900 (136 × 36 |
| [ ] | TH4 | Limits for #@ lines: at most 512 characters per line, at most 4096 #@ lines, names at most 256 characters. | 512 / 4096 / 256 |
| [ ] | TH4 | Bidirectional and invisible characters in theme names: removed (as control characters are) or kept and shown with the ed | removed on read and on save (cleanName); a #@ line holding one is rejected |
| [ ] | TH4 | Is 'edited outside' written to the file? | No: the loader reports it (Contents.editedOutside) for the designer to show; after the next Save the slot is an ordinary override |
| [ ] | TH4 | Do Preferences: Save Theme and today's theme editor write a recipe? | No: ThemeFile.save writes slot lines only, as today; only ThemeFile.saveRecipe (for the designer) writes #@ lines |
| [ ] | TH4 | Which mode do a file's slot lines describe when the recipe holds both? | The recipe's shown mode (`mode`); the other mode's overrides are kept as written |
| [ ] | TH4 | Limits on recipe lines: at most 512 characters per `#@` line, at most 4096 `#@` lines, names of at most 256 characters? | Those limits, as recorded in docs/decisions/WP7-TH4-*.md |
| [ ] | TH4 | Bidirectional and invisible characters in theme names: remove them, or show them with a marker? | Removed, the same way control characters are |
| [ ] | TH4 | Should 'edited outside' be written to the file? | No. The loader only reports it for the designer to show; after the next Save the slot is an ordinary override |
| [ ] | TH4 | Should today's Save Theme (ThemeFile.save) also write the recipe? | No. Only ThemeFile.saveRecipe, which the designer (TH5) uses, writes `#@` lines |
| [ ] | TH14 | Which presets the quick run uses per test | Each test uses the record's quick-gate presets: 8.2.2 on Dark 2026 and Light 2026; 8.2.3 inclusion on Dark+ GUI in the GUI and dark16 in the terminal. Shape, su … |
| [ ] | TH14 | Test 8.2.7: TH13's workbench selection lies under an info diagnostic, so editor.text is never drawn on editor.selection | The check builds a workbench variant with the selection on the plain identifiers `(n : Nat)` of the same line; the pair is found at 3.94 with its place. TH13's … |
| [ ] | TH14 | Test 8.2.1 cannot reach every slot from frozen scenes | An exact exception table of 28 rows, each with its reason, in LeanTests/ThProv.lean (reachExceptions). It covers hover/focus states, states no scene shows, slot … |
| [ ] | TH14 | Where the record's tests run | In a new qa.sh stage `th-provenance` (IDEIL_TH_ONLY=1 ideil-gui-test, 300 s, retried once like the other test binaries) and a new accept.sh row for the full mat … |
| [ ] | TH14 | Screen.blit or PxFrame.blitCells | Keep FE9b's PxFrame.blitCells and do not add Screen.blit, as the brief asked for one of the two. Screen.resolve is added, as Ideil.Term.Screen.resolve in ThemeP … |
| [ ] | TH14 | A pair's size field | `Pair.count` (how many elements show the pair) replaces the record's `area`; `Pair.elems` gives the elements at its first place. |
| [ ] | TH5 | Which page and selection should the designer open on? | Palette page with the Background seed selected (the mock-up's state). |
| [ ] | TH5 | How do Enter and Esc work? | Enter opens the card, Enter again opens the picker; Esc unwinds in that order and finally closes the tab, as the old editor did. |
| [ ] | TH5 | What does `l` link to? | `l` links the slot to the value it follows (the one `g` selects), or unlinks it. |
| [ ] | TH5 | Should the old keys i, u, d, D stay? (`b` now switches between foreground and background; it used to open the background | Kept. |
| [ ] | TH5 | How big must the preview be before list and preview sit side by side? | The record's 60×16 cells, plus 640 points in the GUI. |
| [ ] | TH5 | When is a VS Code preset fitted to seeds (about 150 ms)? | On the first edit, on the main thread; the source column shows `preset` until then. |
| [ ] | TH5 | The record's open questions 1 to 4 | A narrow window shows the scene as the app would at that size, and `v` widens it. Pairs drawn in the terminal's own colours are 'not measurable'. A click select … |
| [ ] | TH5 | What does the Check page show until TH7? | A note. |
| [ ] | TH6 | How should seed targets be named? | By the seed's key: theme.seed:accent |
| [ ] | TH6 | How should a preview region's target be named? | Drop ' bar', lower case, spaces and commas as '-': status bar → theme.preview:status, editor, line 3 → theme.preview:editor-line-3 |
| [ ] | TH6 | What should the page pills do when all nine do not fit with their counts? | Full labels if they fit, else short labels, else the current page alone between ◂ and ▸ |
| [ ] | TH6 | Which colours should the outlines use? | Selection outlines in list.highlightForeground, the hover frame in focusBorder (the mock-up's --mod and --foc) |
| [ ] | TH6 | What should the GUI script expect a press on the status bar to select? | themeslot ~ chrome.status (either channel): the centre of the bar falls on its text or on a blank depending on the host layout; the stub test checks the oracle … |
| [ ] | TH6 | Where do the OKLCH strips go and how do they act? | GUI card rows 2 to 4 (the terminal card keeps its pair lines there); a press sets the component at that point, ◂ ▸ nudge it by 0.01 L / 0.005 C / 2° h … |
| [ ] | TH5b | Edits made before the designer's recipe arrives: show them at once, or keep them and apply them when it arrives? | Keep them and apply in order when the recipe arrives |
| [ ] | TH5b | Preferences: Save Theme outside the designer when the file already holds a recipe: keep it or drop it? | Keep the file's recipe when the file's slot lines are already the theme's |
| [ ] | TH5b | When is a theme file's recipe read? | When the designer opens |
| [ ] | TH5b | The `a` key (fix all on the page), which the architecture record assigns to TH7: bind it now, and how does it fix? | Bind it now; each value against all its pairs together |
| [ ] | TH5b | The note about slots edited outside the designer: how often and in what form? | Once per read of the file, naming the first slot and the count |
| [ ] | TH5b | Fix's message when no lightness reaches the target | Name what white and black reach and suggest changing the surface |
| [ ] | TH5b | Should the page's hint row list `a`? | Not yet: TH7 adds it |
| [ ] | TH15 | When the pointer is over an empty part of the preview, the hover outline frames the scene's window shell, which can be t | Keep it: the outline frames the element that paints the point, as everywhere else. |
| [ ] | TH15 | Which window size stands for 'a Retina-size window' in the timing? | 2560 x 1440 points (a 5K display at 2x), measured beside 1440 x 900. |
| [ ] | TH15 | At 2560 x 1440 points the preview misses four budgets: seed nudge, probes on a value-key change, reach and live resize. | No change: the preview is drawn at full size; the misses are reported here. |
| [ ] | TH16 | How long should the colour-query window be (how long answers are stored and the longest a quick quit waits)? | 500 ms (ColorQuery.limitMs). Start-up never waits either way. |
| [ ] | TH16 | Inside tmux or GNU screen, should IDEiL ask? | Do not ask. Evidence: the system's screen 4.00.03 neither forwards nor answers OSC 10/11/4 and answers the attributes request itself. tmux was not tested (not i … |
| [ ] | TH16 | Where should the 'measured against your terminal's colours' mark appear? | All three: card line, probe line, toolbar. |
| [ ] | TH16 | Should the window app also ask for terminal colours? | No; only the terminal UI asks. |
| [ ] | TH7 | Should border glyphs drawn in cells by a 'mark' slot be judged at 3:1, as the same borders are in pixels? | Yes: such ink is judged at 3:1 (WCAG 1.4.11). |
| [ ] | TH7 | Declared pairs: only for slots no front end draws, and never for shadows? | Yes. This also closes QA10-TH3-01 for the Check page. |
| [ ] | TH7 | Add five surfaces to TH2's table so the rules solve them and IDEiL's presets pass? They are chrome.dim on the inactive a | Added. IDEiL's colours change; chrome.borderLine now follows the accent seed. |
| [ ] | TH7 | What should F (Fit to theme) do? | Refit the recipe to the theme as it is now, in the recipe job, never from the theme file. The colours do not change and z brings the old recipe back. |
| [ ] | TH7 | What should Enter do on the Check page, and should q work on every page? | Enter shows the failure's colour on its own page with its card open. q cycles 24-bit, 256, 16 on every page. The page counts stay at 24-bit while a reduced dept … |
| [ ] | TH7 | Where do the page's controls go, and what about the mock-up's header controls? | Buttons in the page's second row: [q 24-bit] [a Fix all] [F Fit]. The mock-up's header filter and Contrast control are not built (nothing behind them in this pa … |
| [ ] | TH9 | Designer keys for the new functions | m = Mode switch, Shift-M = Follow macOS, o = generate the other mode again, Shift-P = Pair (the record named only P) |
| [ ] | TH9 | When is the other mode generated? | On the first Mode switch of a recipe that is not yet a pair, and on o; afterwards the recipe is a pair (#@ pair = on) and later switches just show it … |
| [ ] | TH9 | Name of a generated mode | Dark and Light swapped in the name unless that gives a built-in theme's name ('Solarized Dark' becomes 'Solarized Light'); otherwise the mode in parentheses ('D … |
| [ ] | TH9 | Layout of the Pair view | Dark mode on the left, light on the right, whichever is edited; a preview narrower than twice 24 cells shows one mode; pointing only in the edited preview … |
| [x] | TH9 | Where following the appearance applies and how it persists | GUI only (in the terminal the command says it needs the GUI). Saved with the theme's recipe (#@ follow = on, via the designer's Save); turned on from the comman … — decided (decision 114), changed: switched on, following and the theme for each appearance are kept in the UI config (autoDetectColorScheme, preferredDarkColorTheme, preferredLightColorTheme) and the next launch follows again |
| [ ] | TH9 | What following pairs when turned on outside the designer | The pair in use (IDEiL Dark/Light, or the pair a designer tab holds); otherwise Dark 2026 / Light 2026 until a theme is picked, as in VS Code. A hand Mode switc … |
| [ ] | TH9 | Launch while following | The first frame shows the file's saved mode; the matching mode is applied after the first appearance read (the next step) |
| [ ] | TH9 | Menu placement | View ▸ Follow macOS Appearance plus a last row 'Follow macOS appearance' (on/off) in the Color Theme list, GUI only |
| [ ] | TH12 | The title bar, status bar and active activity-bar borders: VS Code's default modern layout (modernUI is on by default) d | Group (b), not drawn |
| [ ] | TH12 | Blanks inside the selection: shown as `·` in the GUI only, not in the terminal UI? | GUI only |
| [ ] | TH12 | Status item kinds come from the labels' own marks: `✗` in an engine, kernel or check label is an error item, `check: dec | Keep this mapping |
| [ ] | TH12 | Contrast pairs whose colours the terminal's program chose (256-colour and 24-bit runs, ANSI backgrounds) are not counted | Keep the exclusion |
| [ ] | TH12 | A theme file that sets both `editor.currentLineBorder` and a line background now shows the outline; theme files saved fr | Accept |
| [ ] | TH8 | Preview mode: the imported theme becomes the theme of the whole window while it is previewed (VS Code's Color Theme pick | Whole window; Cancel restores it exactly |
| [ ] | TH8 | Export uses a path prompt pre-filled with <start folder>/<theme-name>-color-theme.json, because there is no native save | Path prompt; overwrite only existing colour themes without asking |
| [ ] | TH8 | Lossless round trip: the export adds an `ideil` object (radius and per-slot styles) that VS Code ignores, but only for t | ideil section written only when needed (Dark 2026 needs none) |
| [ ] | TH8 | Any link in an include path is refused, even one that would stay inside the theme's folder. | Refuse all links |
| [ ] | TH8 | Unset keys stay .default (as the brief asks). VS Code would show its registry default there. The surface an alpha colour | As in the brief |
| [ ] | TH8 | Near-equal links (ThemeRecipe.inferLinks, tolerance 0.02) are not applied after fitting an import, because links would m | Not applied |
| [ ] | TH8 | While the preview is shown, only viewing keys act (pages, rows, scenes, v), and presses act only on the toolbar and the | As taken |
| [ ] | TH18 | Filter behaviour (the design record leaves it open) | `/` or a click on the field starts typing. Every page keeps the slots whose key, heading, group or VS Code key contains the text, ignoring case (a seed by its n … |
| [ ] | TH18 | Contrast control: what it is | The record wins: it is the recipe's existing contrast control (mock-up `Contrast ◂ Normal ▸`). Normal = WCAG AA (text 4.5, large text and marks 3); High = text … |
| [ ] | TH18 | Header order at narrow widths | In this order: seeds and overrides counts go; terminal note shortened; Undo, Redo, Cancel and Follow macOS go (keys stay); Contrast control goes (`C` stays); th … |
| [ ] | TH18 | Reach outline while its background job runs | No outline is drawn until the answer arrives (pending), rather than keeping the previous one. |
| [ ] | FX-THb | String control sequences: an ESC inside a string that is not followed by \ belongs to the string, and an unterminated st | Yes, as described. Corner case left: holding one of those Alt chords with key repeat, so two repeats arrive in one read, swallows the following keys until a ter … |
| [ ] | FX-THb | Settings size caps: 1 MiB (config, commands, scratch, recent, projects, trust), 4 MiB (session, theme.conf), 64 MiB (dat | These caps |
| [ ] | FX-THb | A settings file that is a symbolic link is followed to a regular file and refused when it leads to anything else (a FIFO | Follow links to regular files |
| [ ] | FX-THb | Export onto a symbolic link replaces the link with the new file and leaves its target untouched (the message says so). T | Replace the link |
| [ ] | FX-THb | The export question is asked in both the terminal and the GUI, because neither has a native Save panel. OK? | Ask in both |
| [ ] | FX-THb | Save Theme outside the designer now writes the designer's recipe: a designer tab's recipe if one is open, else the file' | Write the designer's recipe |
| [ ] | FX-THb | The digest line holds two digests (slot colours and recipe lines), so an unedited file costs no derive at launch. When b | Two digests; the 'both edited' note on the launch message |
| [ ] | FX-THa | When the filter hides the selected row, where does the selection go? | To the first row the filter keeps on the page, as VS Code's lists do; a filter that keeps nothing leaves the selection where it is. |
| [ ] | FX-THa | Control text on a themed fill: what colour? | The theme's text colour when it sets one, else white or black, whichever contrasts more with the fill; no new fill fallback. As a result Dark+'s quick-pick sele … |
| [ ] | FX-THa | Import line's contrast count before the preview has been measured? | Show 'contrast problems …' until measured, then the Check page's measured count. |
| [ ] | FX-THa | P in a window too narrow for two previews? | The Pair view stays on, the hint says it needs a wider window, and it appears once the window is wide enough. |
| [ ] | FX-THa | While a heavier edit (m, o, C, M) is being prepared, what do the screen and Save do? | The theme stays as it is and the hint row says '<edit>: being prepared…'; a Save meanwhile saves the theme as shown; z before the answer takes the edit back. |
| [ ] | FX-THa | A click on the preview while its map is being decoded? | It is remembered and the selection is made when the map arrives. |

### Disk image, logo and dialogs

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | LG1 | At 16 and 32 px the 77 px stroke comes out 1.2 px and 2.4 px wide. The existing hinting keeps the true width, so a half- | Kept as drawn; nothing retuned. See docs/qa/round8/logo/contact-sheet-old-new.png (16 x8 and 32 x4 rows). |
| [ ] | LG1 | The drift check compares pixels, not bytes, and runs as a new `icon-sync` stage in qa.sh, which is part of the quick gat | Added as qa.sh stage icon-sync (macOS-only, needs iconutil). |
| [ ] | DM1 | Does WindowBounds hold the window's content size (640x400) or its frame including the title bar? | Content size (`{{200, 120}, {640, 400}}`); if Finder draws the content about 28 pt short, DM3 passes --window 640x428. |
| [ ] | DM1 | Which mount path should the background alias record? | /Volumes/IDEiL |
| [ ] | DM1 | Where does the window open on screen? | (200, 120) |
| [ ] | DM1 | Should a pBBk bookmark and a vstl view-style record be written as well? | No pBBk and no vstl; add a bookmark writer only if the owner's look shows a plain window. |
| [ ] | DM1 | Icon-view options the design leaves open? | Icon previews on, item info off, grid spacing 100, background colour white. |
| [ ] | DM2 | Which lettering should the shipped disk-image art use? Compare docs/qa/round8/dm/stroke-window-{light,dark}.png with dej | Single-stroke drafting letters drawn by the script (committed) |
| [ ] | DM2 | Gold follows the new icon rather than the reference's flat amber: the arrow runs from the turnstile's deep gold at the a | Keep the icon's gold gradient |
| [ ] | DM2 | The digit zero has a slash (like Menlo's), so the version 0.0.1 reads apart from the letter O. Keep it? | Slashed zero |
| [ ] | DM2 | The drift check compares the PNG files byte for byte, as the brief asked. If only the PNG encoding differs (after a Pill | Bytes |
| [ ] | DM3 | Window size: DM1's WindowBounds holds the content size 640x400. If Finder treats it as the frame, the content is about 2 | 640x400, as DM1 writes it (what appdmg and dmgbuild pass). If the owner's look shows it short, change LAYOUT in scripts/dmg-build.sh to --window 640x428. |
| [ ] | DM3 | Compression of the shipped image | UDZO at zlib level 9 (the brief names UDZO; level 9 is the smallest UDZO and only costs build time) |
| [ ] | DM3 | Where the image's sha256 is recorded | A file IDEiL-<version>-arm64.dmg.sha256 beside the image, in shasum's own form (check with `shasum -a 256 -c` in that folder), plus a line in the build log … |
| [ ] | FX-BN | Verify This Build's report (dialog and command line) now adds: 'It finds damage and any change made without signing agai | Show the line |
| [ ] | FX-BN | In the stand-in Trash (IDEIL_TRASH=<dir>), a second item of the same name is called 'a 2.lean' / 'book 2' (Finder-style) | 'name 2', with the number before the extension |
| [ ] | FX-BN | The Library's Update dialog names up to three tabs with unsaved changes, then gives a count. Keep it? | Three names, then 'and N more' |

### Documentation

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | DOC1 | Which decision numbers carry which web-tab and testing texts? The brief gave 36 and 47 for web tabs and 40 to 43 for tes | 36 is the page path in the toolbar, no Copy Link, and the limits staying. 47 is percent-decoding with the raw fallback, plus the status messages. For 40 to 43: … |
| [ ] | DOC1 | The FU1 scope in section 3.11 is my reading of the brief. Is it right? | FU1 owns the wheel choices of decision 48, applied on FE5's merged wheel path. FE5's status shows it did not do the 1.25 factor, Option in the terminal, or the … |
| [ ] | DOC1 | Decision 48 says over an unfocused editor group the wheel scrolls that group without moving focus. Is this new behaviour | Treated as new, assigned to FU1. I did not check the code for it. |
| [ ] | DOC1 | The FE3 download folder `/Users/eric/ideil-scratch/` conflicts with the new rule against scratch under the owner's home. | The Never rule in AGENT-RULES allows an exception for a folder the brief names, and PLAN-7's downloads bullet is left unchanged as instructed. |
| [ ] | DOC2 | Which Credits wording names the KaTeX fonts? | Credits.html lists the code as MIT and the fonts as '(c) Design Science, Inc. and Khan Academy, SIL Open Font License 1.1 (Reserved Font Names KaTeX_*)'; the fu … |
| [ ] | DOC2 | Should bundle-app.sh --test also check that Credits.html names the OFL? | No, because the brief allows documentation and licence files only; the existing check still requires the name 'KaTeX' in Credits.html. Left as a possible later … |
| [ ] | DOC4 | The overseer's record and PLAN-7 both use number 49 for different decisions: the overseer's 49 is 'LeAnTeX goes public a | Row 49 keeps its subject and now states the owner's cap of six. The publication answer is written into row 28, which it replaces. Rows 50 to 93 use the overseer … |
| [ ] | DOC4 | The discovery's TH11 (refreshing the agent files after the theme work) has no package in the plan. Where does it go? | It is folded into CL3, which refreshes the agent definitions at the end of the round. TH10 (theme docs and screenshots) stays in the plan as a queued package an … |
| [ ] | DOC4 | Disk image: the owner was never asked how the background art is generated. What should the plan say? | It follows DM2's brief: the art is drawn at build time with the version and architecture as arguments, and a default render is committed with a test that fails … |
| [ ] | DOC4 | Many added packages had no size in their briefs (EN5b, EN9, FE13b, FE17, LG1, FX1 to FX5, FX8, FX9, DOC4). What sizes sh | Sizes based on my reading of each brief and of the work delivered, recorded as such in docs/decisions/WP7-DOC4-design-records.md. |
| [ ] | DOC5 | I regenerated every manual screenshot except the blueprint ones, not only the theme-editor and Welcome shots the brief n | Keep all regenerated shots (docs/decisions/WP7-DOC5-first-pass.md section 1) |
| [ ] | DOC5 | docs/THEMES.md was rewritten as a maintainers' reference without history. It points to the manual's guide and architectu | Reference form (decision file section 2) |
| [ ] | DOC5 | The new FEATURES rows put the package id in the matrix's existing Package column, as every row of that section does. Is | Package ids in the Package column, as the existing rows have |
| [ ] | DOC5b | IdeilGui.pxEvents and IdeilGui.pxPass in UiChrome.lean stay plain code spans, not checked {name} references, because the | Left them as plain spans, as the old text had them (smallest true wording). |
| [ ] | DOC5b | IDEIL_GOALS_DELAY_MS is a test hook with no automated test; the FEATURES row lists none in every test column. Is that ac | Added the row with `none` in every test column, as other timing hooks are listed, and described it in Guide/Environment.lean. |

### Tests and gates

| Tick | Package | Question | What the product does now (the default) |
|---|---|---|---|
| [ ] | FX6 | The scenario-number check tolerates the two older pairs 12_tabs and 12_tabs_engine_follows, and 62_terminal_resize_scrol | Tolerated through SHARED_NUMBERS in tests/pty/test_scenarios.py; only 112_bidi_markers was renumbered, because older documents cite the other four by name. |
| [ ] | FX6 | th-provenance was not named in the brief. Should its limit also be raised? | Raised from 300 s to 600 s: it needs 261 s alone at load 14-20 and timed out twice in a gate, retry included. |
| [ ] | FX9 | How many shards for the stub suite? | 4 (IDEIL_GUI_SHARDS). The 33 s R6F2Misc unit sets each shard's floor, so more shards would only wait on it. |
| [ ] | FX9 | At what load is a timing failure reported not comparable? | Above the core count (24 here; IDEIL_TIMING_MAX_LOAD). The checks' own limit of 33 let R6M2, TH14 and TH5 fail at load 26. |
| [ ] | FX9 | What if another run holds the timing lock for a long time? | Wait at most 120 s in all (IDEIL_TIMING_LOCK_WAIT), then measure without the lock and report a failure as not comparable (timing lock busy). |
| [ ] | FX9 | Should FarJump's checks become one timing unit with LargeFileKeys? | Yes, as FarJump.timingWithKeys: most of its checks are time ratios on the same 500,001-line file. |
| [ ] | FX12 | The designer test terminal went from 140 to 170 columns so the header's 'measured against your terminal's colours' is no | Widened the test terminal in tests/pty/test_th16.py; no product change. |
| [ ] | FX11 | How long may stdin stay silent inside a bracketed paste before the text received so far is delivered as the paste? | 5 s: a writer that pauses still delivers one paste, and a terminal that never sends the end marker costs 5 s (decision file WP7-FX11-test-hygiene.md, Defaults t … |
| [ ] | FX13 | What should Quit (Cmd-Q / Ctrl-Q) do while a dialog is open? | (b): what VS Code does with the dialogs a macOS user gets by default, and it keeps decision 80 (quit writes the copies and does not ask). Recorded in docs/decis … |
| [ ] | FX-ACC | A theme that leaves editor.currentLineBorder unset, and also leaves the editor and line backgrounds unset, now draws no | Keep (no outline without a border colour; U10a names the one difference) |
| [ ] | FX-ACC | To keep the two books flows from drifting apart: a lint rule in gui-flow-check (any page fill that later expects result | Lint rule (as done) |

## 5. Already answered by later decisions

These packages asked questions that the owner's decisions answered afterwards; they are not repeated above: TR6
(the folder trust checks, what a trusted folder covers, what restricted mode still allows: decisions 66–69), FX5
(symbolic links in the workspace scan, the delete dialogs' selection and Retry: decisions 84 and 90), FE12 and FE13
(the partly visible row at rest and a press on it: decision 78; smooth scrolling: decision 83), FE8 (narrow windows:
decision 76), EN2 (a project without `lean-toolchain`: decision 88), TR15 (quit without a prompt: decision 80), TX5
(the LICENSE appendix, the dash pattern, colour names, display tags: decision 59), TX9 (decision 61), TR10 (decision
63), FU1 (decision 64), PV5 (decision 60) and LB1's Theorem Proving in Lean build (decision 86).
