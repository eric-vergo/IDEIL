# WP5-F3 status: fixes of the QA-3 real-input pass (round 5)

Branch `wt-f3` (worktree `/Users/eric/Github/IDEIL-wt-f3`), cut from main `46b955f`. Input:
`docs/qa/round6/FINDINGS-3.md`, the `QA8-3xx` rows of `docs/qa/BUGS.md` (each fixed row says
`fixed (F-3 <commit>, <test>)`). Stub checks: `LeanTests/F3Round5.lean` (library `F3R5Tests`, run by
`ideil-gui-test`). Order: QA8-301 → 309 → 302 → 311 → P3s → P4s → visual list; each fix committed with
this file updated, so an interrupted run resumes from the table below.

## Findings

| ID | P | Fix | Commit | Test |
|---|---|---|---|---|
| QA8-301 | P1 | `Setup.lakePackageDirName`: a manifest name is parsed as a `Name` and printed unescaped (`«verso-slides»` → `verso-slides`, Lake's `packagesDir / name.toString (escape := false)`); `manifestEntryDirs`: an entry's own `dir` first (path packages and any entry carrying one), `packagesDir` override, `subDir`. `missingDeps` is now safe: a package is missing only when none of its candidates exists (Lake's directory or the name as written); an unreadable manifest or an entry without name / `dir` never blocks the engine | `acfb300` | `F3Round5` "QA8-301 …" (9 checks, the manifests of `/tmp/rok5` / `/tmp/noper5` as `tests/fixtures/manifests/*.json`); `tests/engine/run.sh` "rok" (guarded: an APFS clone of `/tmp/rok5`, supervised `--diags` on `RokickiConstant/Defs.lean` = zero diagnostics, a scratch file with `norm_num` gets its line-4 error and no import error); nestedpkg checks unchanged |
| QA8-309 | P2 | `c/ideil_gui_titlebar.m`: the title row's left-mouse-down monitor lets a press on a standard window button (close, minimise, zoom; their frames from `standardWindowButton:`) through to AppKit, so the buttons, their hover glyphs and the Option / long-press zoom menu are AppKit's; IDEIL's controls (`nodrag` rectangles) and drag / double-click on the empty row unchanged | `96a8979` | real input (pending) + AX check in `mac-menu-check.sh` (pending) |
| QA8-302 | P2 | `c/ideil_gui_mbtn.c` (new): GLFW's mouse-button callback queues every edge in order with the pointer and modifiers of that moment, the scroll callback sums a frame's offsets (raylib kept only the last); `ideil_gui_mouse` emits the queued presses / releases (drags from the held state as before). Script step `mouse click <col> <row>` / `mouse click @name`: press + release in the same frame, no hover frame first. `mac-drive.sh tap <x> <y> [ms]` | `bb66083` (C), `43440b5` (script, stub) | `F3Round5` "QA8-302 tap …" (8 checks: tab, tab ×, tree row, status item, activity bar, title button, panel pill, editor text, each a press + release in one frame); real input (pending) |
| QA8-311 | P2 | `Layout.pxSidebar`: the side bar's rows run down to the find / message rows beside the panel (whose cells start right of the side bar: VS Code's default `workbench.panel.alignment` = center), capped by the 22-point rows its card holds; the editor area alone shrinks | `43440b5` | `F3Round5` "QA8-311 …" (panel 6 / 20 / 40 / 200 rows: the side bar keeps its rows and the Outline section, the panel card right of the side bar card) |
| QA8-305 | P3 | `Mouse.frac` (the point inside its cell, GUI only) from `Loop.cellFrac`; `Reduce.placeCursor` → `Width.listColNearest`: the caret goes to the nearest glyph boundary (right half → after it; a wide glyph rounds at its middle; combining marks stay with their base); presses and selection drags | `a8fcdf7` | `F3Round5` "QA8-305 …" (4) |
| QA8-313 | P3 | `RunTree.treeMouse`: a single press on a file row opens it and keeps the focus in the tree (`State.treeFocusFor`: when the file arrives, `App` puts the focus back on the side bar); its second press (double click) focuses the editor as before; Enter unchanged. New binding F2 in the side bar = Explorer: Rename… (`KeyMap`, scope `sidebar`; F2 in the editor stays Rename Symbol) | `5773dfe` | `F3Round5` "QA8-313 …" (2: the press opens `b.lean` with the focus in the tree; F2 starts the Explorer rename of `b.lean`, the text unchanged) |
| QA8-307 | P3 | `RunNav.kickSymbols`: a Lean tab whose outline was never shown (terminal without side bar / breadcrumbs) gets the syntactic scan when Ctrl-T opens, so the engine's empty answer (header failed) keeps the scanner's rows (WP5-O1's rule) | `f354b02` | `F3Round5` "QA8-307 …" |
| QA8-320 | P4 | `c/ideil_gui_webview4.m`: the failing URL from `NSURLErrorFailingURLErrorKey` only (the deprecated string key dropped); every project C / Objective-C object (27 `buildO` targets) now builds with `-Werror` — clean across all files | (next) | `scripts/purity-check.sh` "C warnings are errors" (27 of 27 with `-Werror`); `lake build --wfail` + `ideil-gui` + test exes: no warnings |

## Real-project journey (QA8-301)

Pending (GUI on `/tmp/f3-rok`, `/tmp/f3-noper`).
