# WP4-F3: fix pass for QA-3 of round 4 (QA7-301..311)

Fix agent F-3, solo in the main checkout, on `8f6f476` (QA-3's `docs/qa/round5/PASS-3.md`,
`docs/qa/BUGS.md` section "Round 4: QA pass 3"). Fixes + tests: `fbdaaa2`; docs in the following
commit. Rule: no behaviour change beyond the filed rows; every fix has a regression check
(`LeanTests/PlaceholderMenuRegressions.lean`, lib `F3R4Tests`, run by `ideil-gui-test`; `scratchRssCapTests` in
`LeanTests/Engine.lean`; `tests/pty/test_f3r4.py` with real SGR mouse input;
`tests/gui/input_picks_mouse.txt` run by `gui-smoke`). Real re-checks ran through the TUI pty
harness and `gui-drive.sh`; macOS Automation is still not granted (`osascript … System Events`
times out), so `mac-menu-check.sh` stays blocked.

## QA7-301 / QA7-306 (P3): the Close Tab placeholder is an untitled tab

`closeTabNow` leaves `({} : EditorDoc)` when the last tab closes: path `untitled.lean`, but
`untitled := false` (that flag is File > New File's). Two rules keyed on `untitled` therefore
treated the placeholder as a file named `untitled.lean` in the process's cwd: the workspace
rule (`EditorDoc.underRoot`) made it read-only after Open Folder, and `Chrome.breadcrumbParts`
(F-2's QA7-207 fix) resolved it against the cwd.

Fix: `EditorDoc.isUntitled d := d.untitled || (d.kind == .text && !d.doc.existed &&
d.doc.path.toString == "untitled.lean")`, used by `underRoot`, `breadcrumbParts` and
`pickStartDir`. **Decision:** the predicate rather than `untitled := true` on the placeholder,
because the flag also changes Save (a Save As prompt instead of writing `./untitled.lean`),
the session filter and the split's "blank tab" rule: out of scope for the two rows. A
nonexistent relative `untitled.lean` given on the command line is now treated the same way
(no directory, writable across a workspace switch): acceptable.

## QA7-302 (P3): menus taller than the screen scroll

`showMenu` / `openSubmenu` cut the items to the box (`items.extract 0 rc.h`), so the View
menu's tail was unreachable on a 24-row terminal (7 items) and a 30-row GUI window (6).

Fix in `ContextMenu` (the smaller change consistent with `QuickPick.scrollBy`): a `scroll`
field; when the items outnumber the box's rows the first and last rows are the indicator rows
`▲ N more` / `▼ N more` (dim when nothing is that way) and `bodyRows = h - 2` items are shown
from `scroll`. `move` / `select` keep the selection in the window (Up/Down past the edge, Home,
End); the wheel scrolls by a row; a press on an indicator row scrolls by one; `rowAt` maps a
cell to the item through the scroll and returns none on the indicator rows. The parent level of
a submenu (8 names) never overflows. Menus that fit are drawn exactly as before (no indicator
rows). M3's "120×12 clip" check now asserts the scrolling box.

## QA7-303 (P3): the menu tree below 100 columns

With the command bar hidden (`IDEIL_COMMAND_BAR` off, or fewer than 100 columns / 8 rows) the
`≡` goes with it and nothing opened File/Edit/View/… by mouse.

**Decision:** the status bar's right-press panel menu (M3's `forStatusPanel`) gains a first row
`Menu ▸` (`MenuAction.menuTree col row` → `RunMenu.openMenuBar`, the two-level tree hanging
from the pressed cell, so it opens upwards above the bar) **only while the bar is hidden**
(`(layout s).commandBar.isEmpty`). With the bar the menu is unchanged (M3's pins, scenario 94
and `menus_mouse.txt` keep their cells). Alternative not taken: always showing a lone `≡` in the
top-left when the bar is off, which costs a row (or a text cell) on the very screens that are
short of them. The GUI with the chrome bar off has the macOS menu bar, so it never shows the row.

## QA7-304 (P3): accept rows for the `.input` prompts

B3's URL prompt and M2's Explorer prompts already had `QuickPickState.inputRow?` (one item row
whose label is the button and whose detail is the query; a click accepts as Enter does, the
hand pointer comes from the item-row rule). The other `.input` prompts never set it.

Fix: `State.withInputRow` at the five sites: Find in Files… `[Search]`, Replace in Files…
`[Replace]` (both its prompts), Rename Symbol `[Rename]`, Git: Commit… `[Commit]`, Save of an
untitled tab `[Save]`. Go to Line… is `.line` mode: its `Go to line N` row was already
clickable (pinned now). The Replace-all dialog is therefore reachable by mouse. GUI proof:
`tests/gui/input_picks_mouse.txt` (Rename Symbol → `[Rename]`, Find in Files… → `[Search]`;
mouse-only scripts cannot type, so the prefilled rename and the empty-query search are used),
cells pinned by `F3Round4.part7`.

## QA7-305 (P3): `[Save]` on the Close Tab dialog closes the tab

M1 deviation 3 kept the tab open after `[Save]`. **Decision:** the dialog is titled Close Tab,
so `[Save]` saves and then closes (VS Code's behaviour), as Ctrl-S then Ctrl-W would;
`[Discard]` / `[Cancel]` unchanged, the button labels unchanged.

Mechanism: `dialogRun .save` in `confirmClose i` switches to the tab, sets
`EditorDoc.closeAfterSave` and asks `Cmd.save`; the shell's save answer (`App.runCmd .save` →
`markSaved`, then `hooks.onSaved`) calls `State.closeAfterSaved`, which closes the active tab
when the flag is set and the document is clean (`closeTabNow`; `hooks.onDocSwitched` is told).
A save that does not happen drops the flag (`clearCloseAfterSave`): Esc or a press outside the
Save As prompt, an empty Save As answer, the overwrite dialog's `[Cancel]` / `[Revert]`;
`[Overwrite]` keeps it (the save then closes). The flag lives on the tab, so tab reorders
cannot close the wrong one. The unit test fakes the save answer (`markSaved` then
`closeAfterSaved`); the pty test clicks `[Save]` and checks the file and the tab bar.

## QA7-307 (P3): the panel's size message

`Layout.panelHeight` needs 12 rows **under the command bar** (`compute` lays out `rows - 1`
with the bar), so at 40×12 with the bar the panel cannot show while the message said
`at least 12 rows (now 12)`. Fix: `State.panelTooSmallMsg` (12, or 13 with the bar shown) at
the eight sites that produced the text. The threshold itself is unchanged.

## QA7-308 (P3): the scratchpad on a non-Lean tab; the split placeholder's language

`scratchBlocked?` tested the engine label first; a TOML / Markdown / read-only tab shows
`engine: -`, which starts with `engine:`, so the message was "engine off" although the
project's worker was alive. **Decision:** the hint, not the fallback: the tab test comes first
(`needsLeanTabMsg`: "open a writable .lean tab first"). Evaluating in "the last Lean tab's
engine" would need the bridge to route a scratch request to a document other than the active one
(the request carries `s.doc.path`): more than a fix, and B6's design is "the file's context".

The split placeholder (`RunSplit.blankTab`) was `lang := .text` ("no engine for a
placeholder"); it now is `.lean` like File > New File's untitled tab, so the status bar reads
`Lean 4`. The engine opens an empty untitled buffer when that group is focused, as it does for
New File.

## QA7-309 (P3): Quick Fix… without an engine

`quickFixCmd` always asked (`Looking for code actions…`) and nothing ever answered with the
engine off. Fix: before asking, a tab without an engine (read-only, load error, a language
without one) answers `No code actions (no engine for this tab)`, and the label `engine: …`
(off, or `-`) answers `No code actions (engine off)`; with an engine the request goes out as
before. The default label before the first engine update is `engine: off`, so the three E3
unit checks that press Alt-Enter on a synthetic state now set an engine label (the same
heuristic `scratchBlocked?` has used since B6).

## QA7-310 (P3): the Open Folder… prompt's start directory

Not reproduced: `pickStartDir` already starts at the root, then the active file's folder, then
the start directory, and the terminal's `≡ ▸ File ▸ Open Folder…` (the native dialog answers
`.unsupported` → `pathPrompt`) showed `> /tmp/f3/ws/` for a folder argument and for a file
argument under a project (pty harness, cwd = this repository). The only paths that reach the cwd
are a session with **no root** whose active tab is not a text file (Welcome, the blueprint
reader, a preview: the F-1 rule "the directory IDEIL was started in") or the Close Tab
placeholder, which `pickStartDir` now treats as untitled (`isUntitled`, QA7-301). QA's dump
came from the rok4 session after the reader steps; a `Close Folder` earlier in that session
would explain it. Pinned by unit checks (root / file folder / placeholder / `pathPicked
.unsupported` → `> /w/`) and by `test_qa7_301…` (the prompt starts at the temp workspace, not
this repository). Left as "not reproduced" in BUGS.

## QA7-311 (P3): a memory cap for scratch evaluations; the other group's scrollbar

F-2 replaced the worker after the 10 s budget; QA saw 44 GB RSS inside that window.
`Supervised.evalScratch` now sends the request and polls: every `IDEIL_SCRATCH_RSS_POLL_MS`
(500) it checks the promise, then samples the worker's RSS (`ps -o rss=` through `Rt.IO.run`,
the watchdog's `sample`). **Decision — the cap is growth:** the worker is replaced when its RSS
exceeds **its RSS at the start of the evaluation + `IDEIL_SCRATCH_RSS_MB`** (default 8192 MB;
`off` / `0` disables), not an absolute figure: a Mathlib worker idles at ~0.9 GB and a test
worker at ~0.2 GB, so an absolute cap would have to know the import, while "8 GB allocated by
one scratch command" is a runaway on any project. The row reads
`scratch evaluation stopped: the worker exceeded N MB of growth (RSS M MB) and was restarted`
(`scratchRssRestartedMsg`), the status note `worker restarted (a scratch evaluation exceeded
N MB of growth)`; the respawn is F-2's (`respawn` under `mutLock`, the document replayed, skipped
after shutdown). The time budget stays as the second rule. The overshoot is one poll's worth of
allocation (≈ 2.5 GB/s on the preflight project: the real check tripped a 2048 MB cap at
3.5 GB RSS, 0.8 s after `[Run]`). `Supervised.create` takes `scratchRssCapMb?` so the engine
test uses 64 MB on `#eval (List.range 1000000000).length`; `IDEIL_SCRATCH_RSS_MB` is read once at
`create`. The embedded engine is unchanged (B6: Ctrl-R).

Follow-up (M2 deviation 5): the second group's thumb was cheap — `Layout.ScrollPane.editor2`
with a track at `text2`'s last column, `scrollInfo` / `setScrollTop` on the other group's active
tab (`otherCur?`, scrolled in place: the focus does not move), the press / drag / pointer rules
are the generic ones. No track without a split.
