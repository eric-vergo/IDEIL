# IDEiL.app: the GUI as a macOS application

`bash scripts/bundle-app.sh [--test] [--dmg] [--install]` builds `dist/IDEiL.app` from the
WP-14 raylib editor (`lake exe ideil-gui`). `--test` opens it twice on a copy of
`tests/fixtures/ok.lean` (as a document and with arguments) and checks that each run drew a
canvas; `--dmg` adds `dist/IDEiL-<version>-arm64.dmg`; `--install` copies the app to
`/Applications`. `scripts/mac-smoke.sh` runs the `--test` variant as one of its steps.

The disk image (`--dmg`, the product build only) is a compressed (UDZO) image of an HFS+ volume
`IDEiL` holding `IDEiL.app` and an `Applications` link to drag it onto, in a designed window: the
Blueprint drafting sheet as the background (`.background/background.tiff`), both icons 128 points at
(170, 168) and (470, 168) in a 640 x 400 window with every bar off, labels 14 points, and the app icon
as the volume's icon (`.VolumeIcon.icns` with the custom-icon bit on the volume's root). It carries
the same ad hoc signature and the same elan requirement as the app (below). `scripts/dmg-build.sh`
builds it from the finished, signed bundle without Finder: the art for the build's version and
architecture, a read-write HFS+ image attached under `/tmp` with `-nobrowse -noautoopen`, the hidden
flags and the custom-icon bit set by `chflags` and `xattr`, the layout written by
`scripts/dmg-layout.py`, then the compressed image, which `dmg-build.sh check` attaches read-only
and checks as shipped (the items, the link, the picture, the volume icon, the app's signature, the
layout read back by `scripts/dmg-layout-read.py`); a trap detaches every image on every exit. Beside
the image it writes `IDEiL-<version>-arm64.dmg.sha256` (`shasum -a 256 -c` in that folder checks a
copy). `BUILD-OUTPUTS.json` describes the bundle inside the image, not the image. The layout file and
the picture are the same for the same sources; the image as a whole is not byte-reproducible: HFS+
records the build's clock in the volume header and in every file's dates, and the compressed chunks
follow from those bytes. Finder's own rendering of the window (the picture's fit, label colours in
Light and Dark appearance, whether the window's content is the full 640 x 400 points) is checked by
eye by the owner, since no tool or test opens a Finder window. Round 3's final build (R, 2026-10-26):
`dist/IDEiL.app` 354 MB (`Contents/MacOS/IDEiL` 190 MB, `Contents/MacOS/ideil-engine` 181 MB),
`dist/IDEiL-0.0.1-arm64.dmg` 109 MB (113,916,757 bytes); see `docs/NIGHT-REPORT-3.md` (a), (f).

The background of the mounted window (the Blueprint design: a drafting sheet in the icon's colours)
is drawn by `scripts/dmg-art.py` at 640 x 400 points, once at 1 and once at 2 pixels per point, with
the version and the architecture as arguments; `mac/dmg-background.png` and `@2x` are its default
render for the current version, and `--check` (the `dmg-art-sync` stage of `scripts/qa.sh`) fails
when they are not what the script draws; the build draws its own pair for the version it ships and
joins them into the image's Retina TIFF (`tiffutil -cathidpicheck`). Its lettering is drawn by the script (single-stroke
drafting letters), so no font is involved. Icons sit at (170, 168) and (470, 168), 128 points, labels
14 points, on plates 132 x 24 points from y 235.

## What is inside

| Path | Origin |
|---|---|
| `Contents/MacOS/IDEiL` | `lake build ideil-gui`, renamed; the bundle's only executable (`CFBundleExecutable`, WP3-U3/U3b). Its start-up Cocoa code (`c/ideil_gui_cocoa.m`) replaced the old `mac/launcher.m` |
| `Contents/MacOS/ideil-engine` | `lake build ideil-engine` (WP3-E4b): the worker of the supervised engine, the default (`ideil-engine --serve`; `Engine.Supervised.findWorker` looks next to the running program first). Without it the editor falls back to the embedded engine and says so. `bundle-app.sh --test` runs it once (`--engine supervised --goals`), `mac-smoke.sh` checks it is there |
| (no `Contents/Frameworks/`) | raylib 6.2 is linked statically into `ideil-gui` since F-A (Homebrew's `libraylib.a`; its other dependencies are system frameworks) |
| `Contents/Resources/IDEiL.icns` | `mac/IDEiL.icns` (`CFBundleIconFile`; the Dock, Finder and the About panel show it), drawn by `scripts/mac-icon.py`: a turnstile in a gold gradient on a teal-to-navy tile (the values: `IDEIL_BACKGROUND` and `IDEIL_TURNSTILE` in the script, `docs/decisions/WP7-LG1-logo.md`); `python3 scripts/mac-icon.py` redraws it, `--check` (the `icon-sync` stage of `scripts/qa.sh`) fails when the committed file is not what the script draws |
| `Contents/Resources/logo.png` | `mac/logo.png` (the icon at 256 px, `python3 scripts/mac-icon.py --logo mac/logo.png`; also the manual's logo), the mark above the title on the Welcome page; `IdeilGui.Raylib.logoPath` finds it next to the executable or in the source tree (`IDEIL_LOGO=<file>\|off` overrides; without it the page shows the title alone) |
| `Contents/Resources/codicon.ttf` | round 5 V1: `vendor/codicons/codicon.ttf` (Codicons 0.0.46-24, © Microsoft, CC BY 4.0), the pixel chrome's icons; `IdeilGui.Raylib.codiconPath` finds it next to the executable (`IDEIL_CODICONS=<file>\|off` overrides; without it the status bar shows its text glyphs) |
| `Contents/Resources/katex/` | `vendor/katex/`: KaTeX's twenty font files and its `LICENSE` (MIT), the fonts the formulas are drawn in; the formulas themselves are laid out in Lean by LeAnTeX, so no KaTeX page, script or style sheet is shipped |
| `Contents/Resources/Credits.html` | round 5 V1: `mac/Credits.html`, the credits About IDEiL shows (the Codicons attribution) |
| `Contents/Info.plist` | `mac/Info.plist` with the version from `Ideil/Core/Version.lean`; declares the `.lean` document type so the app appears under Open With |
| `Contents/Resources/BUILD-INPUTS.json`, `BUILD-OUTPUTS.json` | `scripts/build-manifest.py` (`docs/decisions/WP7-PV3-build-manifests.md`): what went into the build (flavour, commit, tree, dirty flag, source hash, toolchain and its key files' hashes, vendored dependencies, raylib as pinned in `lakefile.lean`, compilers, linkers, SDK, settings, host) and the hash of every file that came out (executables with the signature cut off and the identity slot reset); the identity's `inputs` field is the hash of the first; `bundle-app.sh` checks the signed bundle against both and refuses a binary holding a `/Users/` path other than the Lean toolchain's own |

The app is signed ad hoc (`CODESIGN_IDENTITY` for a real identity). It runs on the Mac that
built it; a copy downloaded or built on another Mac is not notarized, so Gatekeeper refuses its
first launch: on recent macOS versions the user allows it in System Settings ▸ Privacy & Security
▸ Open Anyway, on older ones with a right click and Open (`spctl -a` rejects the bundle either
way). Not verified here on a quarantined copy.

## What is not inside

The Lean toolchain. The app needs elan at `~/.elan` with Lean 4.35.0 (`elan default
leanprover/lean4:v4.35.0`), exactly as the terminal `ideil` does, and it finds project
toolchains the same way (`docs/decisions/WP-05-lake-subprocess.md`). The embedded engine
imports the toolchain's `.olean` files, the external engine runs its `lean --server`, and the
check badge runs its `con-leche`. If elan is missing the app says so in a dialog and
exits. Bundling the toolchain is a few hundred MB more and a later decision.

## How a launch works

Finder starts an application with no arguments and delivers the file to open as an Apple
Event, which the Lean `main` and raylib never see. Since WP3-U3b the GUI binary handles it
itself, on the main thread, before the Lean thread starts (`c/ideil_gui_cocoa.m`, called from
the entry point `ideil_gui_entry`; only when the binary runs from inside a `.app`):

1. With arguments (`open /Applications/IDEiL.app --args f.lean`, or
   `IDEiL.app/Contents/MacOS/IDEiL --engine external f.lean` from a shell) Cocoa is not started
   here.
2. Otherwise it runs `NSApplication`. An open-document event (`open -a IDEiL f.lean`, Open
   With, a file dropped on the Dock tile; WP4-W1: a folder too, `public.folder` is a declared
   document type) arrives through `application:openFiles:` before launching finishes. When
   `applicationDidFinishLaunching:` comes without one, nothing is asked any more (WP4-W1: the
   0.3 s Open… / New… / Quit alert is gone): `[NSApp stop:]` ends that run loop.
3. It puts the toolchain on `PATH` in the order `scripts/env.sh` uses (the real toolchain
   `bin`, `~/.elan/bin`, Homebrew), changes to the folder (or the file's directory), and starts
   the Lean `main` with the document as its argument, or with none. raylib's GLFW then finds
   `NSApplication` already finished launching and keeps it.
   F-1 (QA7-101): from the first frame on, `c/ideil_gui_open.m` is the handler of the
   open-documents Apple Event, so a document sent to the **running** app (`open -a IDEiL x`, a
   Dock or Finder drop, Open With) is queued and read each frame (`Backend.pollOpen` →
   `AppMsg.openPaths`): a folder becomes the workspace, a file opens as a tab (with no folder
   open, its project or folder first). Before F-1 such an event went to `NSDocumentController`,
   whose error alert ran modally inside the idle wait and froze the window.
4. WP4-W1, in Lean: no argument → the **Welcome** tab (Open Folder…, Open File…, New File, the
   recent projects and files); the workspace root is the working directory, except `/` (a
   Finder launch): no folder until one is opened. A folder argument is the workspace root
   (`Tree.rootOfDir`: its Lake workspace when it is inside one) with the Welcome tab and the
   tree. `File > Open Folder…` / `Open File…` show the native `NSOpenPanel`
   (`c/ideil_gui_open.m`); `File > Open Recent…`, `Close Folder` and `View > Welcome` complete
   the cycle. Recent projects live in `~/.config/ideil/projects` (`IDEIL_RECENT` governs it
   too: `off`, or a path whose sibling `projects` is used).

Before U3b, `Contents/MacOS/IDEiL` was a separate launcher that did the same and then
`exec()`ed `ideil-gui`. A process that had run `NSApplication` and then exec'd had no menu bar
System Events could see (docs/decisions/WP3-U3-mac-menus.md), so the launcher was folded in.

## Menu bar and activation (WP3-U3)

After the window opens, the app sets the regular activation policy and activates itself, and
builds the menu bar from `IdeilGui/Menu.lean` (`c/ideil_gui_menu.m`): the native **IDEiL** menu
(About IDEiL, Hide IDEiL Cmd-H, Hide Others, Show All, Quit IDEiL Cmd-Q), then the shared command
menus of `Ideil/UI/MenuTree.lean` — **File**, **Edit**, **View**, **Go**, **Lean**, **Git**,
**Blueprint**, **Terminal** — the native **Window** menu (Minimize Cmd-M, Zoom, Bring All to Front),
and **Help** (Documentation, Key Reference, the native About IDEiL; AppKit adds the search field).
AppKit adds Enter Full Screen to View. The entries of each command menu are `MenuTree.menus`; the
manual's Command Reference ("The Menus", generated by `scripts/docs-reference.sh`) lists them all.
Each item shows the GUI's first key for its command. Choosing an item closes any
open palette, prompt, popup or the key reference, then runs the command as its key would.
Quit asks first when a tab has unsaved changes, like Cmd-Q.

AppKit fires a command item on its key equivalent before GLFW sees the key (F-1, QA6-101/105),
so such a firing is marked and turned back into the key itself (`IdeilGui.Menu.eventOf`): the
editor sees exactly what it would without the menu, so Cmd-V in the find bar pastes into the
query, Cmd-K chords and the Cmd-Q confirmation work, and the terminal panel gets its keys. Hide,
Hide Others and Minimize keep their native key equivalents; Quit IDEiL runs IDEiL's own quit
(it asks first when a tab is dirty or a terminal command is running). The full table with every
item's key and command is `docs/NIGHT-REPORT-3.md` (d). `scripts/mac-menu-check.sh [app]` launches the app and checks the menu
bar, View > Toggle Sidebar, File > Save, and IDEiL > Quit through real menu clicks.

The GUI then behaves as documented in `IdeilGui/Main.lean`: `IDEIL_ENGINE`,
`IDEIL_KERNEL`, `IDEIL_CHECKER`, `IDEIL_GUI_FONT`, `IDEIL_GUI_SIZE` and the `#eval` guard all
apply (`open --env NAME=value ...` passes them through). With `IDEIL_GUI_STDERR=log` stderr goes
to `$TMPDIR/ideil-gui-stderr-<pid>.log`, removed at exit when nothing was written (round 6 F-6:
no longer by default for a Finder launch; the terminal `ideil` keeps `ideil-stderr-<pid>.log`
while raw the same way); unset, the inherited stderr stays. The per-process files
(`ideil-gui-targets-<pid>.txt`, `ideil-gui-geometry-<pid>.txt`) go at every exit, and at start
those of a dead process older than a day (`Launch.cleanStale`, exact names only). Both mains pick the engine with the same
rules (`Ideil/UI/Launch.lean`: the `#eval`/line-count guard message, no engine for a single
unreadable file).

## In the window (round 2: WP2-P6, P8, F1a, F1b)

- **Command bar and boundaries (WP3-U9).** The top row is the command bar: `◀ ▶` (back /
  forward, dim when there is nowhere to go), a centred box `file — workspace` that opens quick
  open (Cmd-P) and holds its input while it is open, and `▯ ▭ ▯` on the right toggling the
  sidebar, the panel and the infoview (shown ones in the accent colour). `IDEIL_COMMAND_BAR=off`
  hides it. Round 4 M3: the bar also has `≡` after the arrows, which opens the whole menu tree
  (the same menus as the macOS bar, minus the native IDEiL / Window ones) as a two-level menu, and
  the terminal shows the bar by default at 100+ columns too (`docs/decisions/WP4-M3-command-bar-default.md`);
  a right press on the status bar opens the panel menu (Problems … Scratchpad, Key Reference). The sidebar and infoview borders can be dragged (the pointer turns into a
  left-right arrow a cell either side of the line; the line turns thick blue while dragging),
  the panel by its header row (up-down arrow); a double click on a border resets it (sidebar
  28, infoview 40 columns, panel automatic). Widths, the panel height and which panes are shown
  are saved 2 s after a change (and on quit) to `~/.config/ideil/config` (`key = value` lines;
  `IDEIL_CONFIG=<path>` uses another file, `IDEIL_CONFIG=off` neither reads nor writes one).
- **Default layout.** 140x40 cells (`IDEIL_GUI_SIZE=COLSxROWS` overrides), with the file
  tree sidebar on (Cmd-B hides it) rooted at the file's Lake workspace (else its folder). Tabs
  appear once a second file is open (tree click, Cmd-P, go to definition). The infoview opens
  by itself on a document's first goals when the editor keeps 60 columns (F9 toggles it,
  `IDEIL_INFOVIEW_AUTO=off` disables auto-show). The palette (F1 or Cmd-Shift-P) lists every
  command with its GUI keys (`Cmd-…`).
- **Context menus (WP3-U2).** A right-click (two-finger click) opens a menu for what is under
  the pointer: in the text Cut / Copy / Paste, Go to Definition, Show Hover, Find All
  References, Rename Symbol (on an identifier), Toggle Line Comment, Select All (the cursor moves
  to the click unless it is inside the selection, which is kept); on a tree row Open, Reveal in
  Sidebar, Copy Path, Refresh; on a tab Close, Close Others, Save; on a panel row Jump, Hide
  Panel; in the infoview Pin / Unpin, Toggle Infoview. Shift-F10 opens it at the cursor. Click a
  row (or Up/Down and Enter); Esc or a click elsewhere closes it. Ctrl-click stays Go to
  Definition, as before.
- **Terminal (WP3-T3).** Ctrl-` (or Alt-`; palette "View: Toggle Terminal") opens the panel's
  Terminal tab with your login shell (`$SHELL -l`, `TERM=xterm-256color`) in the workspace root
  and gives it the keys; pressed again it hides the panel. Every key goes to the shell (Ctrl-C is
  SIGINT, Esc, Tab, arrows) except Cmd chords (Cmd-C / Cmd-V copy and paste), F6 / Shift-F6 (leave),
  Ctrl-Q and zoom. The wheel scrolls back (`[-N]` in the header); `exit` shows `[process exited N]`
  and Enter restarts; right-click → Kill Shell. Quitting the app ends the shell.
- **Find in Files (WP3-U5).** Cmd-Shift-F (palette "Search: Find in Files…", Edit menu) asks for
  the text and lists every match in the workspace in the panel's Search tab (`Search (N)`); Enter
  or a click jumps there. Cmd-Shift-H ("Search: Replace in Files…") asks for the replacement and
  confirms `Replace N matches in M files?`; open tabs change as one undo step each, other files
  are written on disk.
- **Git marks (WP3-U6).** In a git repository the sidebar shows ` M` / ` A` / ` ?` / ` D` after
  changed files (a dim ` •` on folders with changes inside), the gutter shows `▎` on changed lines
  (green added, modified colour) and `▔` where lines were deleted (as of the last save), and the
  status bar ends in `⑂ branch` when it fits. Marks refresh on save, on F5, when the app regains
  focus (terminal) and via the palette ("Git: Refresh"); "Git: Commit…" (the active file only: `add -- <file>`, then `commit -m <msg> -- <file>`; F, QA6-508) and
  "Git: Stash" run git for you. `IDEIL_GIT=off` turns it off.
- **Diff view and Comparator (WP3-U7).** "Git: Diff with HEAD" (palette, Go menu) opens a
  read-only side-by-side tab `a.lean ⇄ HEAD` (left HEAD on the removed colour, right the buffer on
  the added colour); "Compare: Active File with…" picks another file in quick open; Esc closes a
  diff tab. "Comparator: Audit Challenge vs Solution" audits the `Challenge.lean` /
  `Solution.lean` pair (names and types of every declaration, sorries, axioms beyond `propext` /
  `Classical.choice` / `Quot.sound`) in the panel's Audit tab and opens their diff; it needs the
  embedded or supervised engine.
- **Code actions (E3).** When the cursor line has code actions (Lean's `Try this:` suggestions,
  `#guard_msgs` updates, IDEiL's "Prefix unused variable `x` with `_`") the marker cell shows
  `✦` (when no diagnostic, progress or git mark is there) and the status bar
  `N fixes (Cmd-.)`. Cmd-. / Ctrl-. / Alt-Enter (Edit menu and palette "Quick Fix…", right-click
  "Quick Fix…") lists them, preferred first, unavailable ones with their reason; Enter applies
  one as a single undo step. With the replace row of the find bar open, Alt-Enter still replaces
  all. The external engine has none.
- **Theme editor (WP3-U10b).** View > Color Theme Editor (also the palette's "Preferences: Color
  Theme Editor" and "Edit theme…" in the Color Theme list) opens a `Color Theme` tab: every slot
  with its swatches and flags on the left, a live sample file, mini infoview and status strip on
  the right. Enter (or a double-click / a click on a swatch) opens the colour picker: click or drag
  on the hue strip and the saturation / lightness grid, type a hex, toggle bold / italic /
  underline / reverse; changes apply live to every tab. `[Save]` / Ctrl-S writes
  `~/.config/ideil/theme.conf`, `[Reset]` restores Dark+, `[Light+]` applies Light+, Esc closes.
- **VS Code chrome (WP3-U8).** The app shows a breadcrumbs row under the tabs (`dir › File.lean ›
  Namespace › decl`; a click on a folder opens quick open with it, on the symbol the outline), `×`
  on every tab (a click closes it; a dirty tab asks first), an OUTLINE section under the file tree
  (the file's symbols, the current one highlighted; a click jumps, a click on the header folds it;
  WP5-O1: for Lean a syntactic outline shows at once, also on read-only tabs, with the engine off
  and under the external engine, e.g. for a project on another toolchain, and the engine's answer
  replaces it when it arrives, keeping the declarations Lean's server omits (inside `mutual`,
  Mathlib's `lemma`; WP5-O1b); Ctrl-T lists the same),
  indent guides, status items (`⑂ main  ⊗ 2 ⚠ 0` on the left: a click on `⑂` refreshes git, on
  `⊗` opens Problems, on `Ln …` goes to a line; `Spaces: 2  UTF-8  LF  {} lean4` on the right,
  dropped first when the bar is narrow), `⌖ ‖` in the infoview title (pin; pause the goal
  requests), `n goals` after `▾ Tactic state`, `[ Restart File ]` at the bottom of the infoview
  (restarts the engine), and ` ⤢ ×` in the panel header (maximise / restore, hide).
  `IDEIL_CHROME=off` (or `chrome = off` in `~/.config/ideil/config`) turns all of it off; the
  terminal has it with `IDEIL_CHROME=on`.
- **Declaration marks (WP3-U8).** The gutter's first cell marks each declaration's first line:
  `✓` proved (`Goals accomplished`; `✓✓` when the kernel check also verified it and the cell
  next to it is free), `?` uses `sorry`, `!` a warning, `✗` an error or a kernel failure, `⟳`
  still elaborating. An edit inside a declaration clears its mark until the engine's next status.

- **HiDPI.** The window is created with `FLAG_WINDOW_HIGHDPI`. The canvas, the cells and the
  mouse coordinates are in physical pixels (`GetRenderWidth/Height`); the font is loaded at
  its point size × the window's DPI scale and the cell size comes from its metrics
  (`MeasureTextEx` of `M`, rounded up). Round 5 V1: the editor font is VS Code's macOS default,
  **Menlo 12** (`/System/Library/Fonts/Menlo.ttc` face 0; the size is the em, as in CSS) with a
  line height of **18** (`round(size × 1.5)`); on a Retina display a cell is 14 × 36 px (7 × 18
  pt; VS Code advances 7.22 pt, IDEiL cells are whole pixels) and 140x40 cells are 980 × 724 pt
  (39 rows of cells + the 22 pt status bar).
- **Pixel chrome (round 5 V1).** The status bar is drawn in window points, not cells: VS Code's 22 pt
  band at the bottom, its text in the system UI font (SF Pro 12), the branch / error / warning
  glyphs as Codicons. Its items and click targets are the same as before (each item starts at the
  column its text had). `IDEIL_PX_CHROME=off` brings back the cell status bar. The other chrome
  moves to pixels in round 5's V3 (`docs/decisions/WP5-V1-pixel-chrome.md`).
- **VS Code's chrome (round 5 V3).** The window is composed like VS Code 1.145.2's floating
  panels: a 32 pt title bar row (the command bar: ≡, ← →, the command center, the layout toggles),
  the activity bar card (Explorer, Search, Source Control with its badge, Blueprint, the gear), the
  side bar card (EXPLORER, 22 pt tree rows, OUTLINE), the editor card (32 pt tab strips with icons,
  close and dirty dots, 22 pt breadcrumbs, the text in Menlo cells, the infoview with its own tab),
  the panel card (title-case tab pills, icon actions), the status bar on the window colour, overlay
  scrollbars, the quick pick, menus, dialogs, the find widget and message toasts in pixels. The grid
  of cells the editor uses is fitted to the window (fewer rows than the window would hold in plain
  cells). `IDEIL_PX_CHROME=off` gives the round-4 cell chrome back
  (`docs/decisions/WP5-V3-chrome.md`).
- **Zoom.** Cmd-= (or Cmd-+) / Cmd-- / Cmd-0, or View > Zoom In/Out/Reset Zoom, change the font
  by 1 pt between 6 and 40 pt and reset it to 12 (round 5 V1; was 2 pt steps from 16); the line height follows (`round(size × 1.5)`); the grid is recomputed for the same window and everything is repainted.
  The sidebar and infoview keep their pixel widths, so they lose columns with the editor
  (QA5-15).
  The palette entries "View: Zoom In/Out/Reset" still answer "Not available yet" (see
  `docs/decisions/WP2-P8-gui.md`).
- **Title.** `name — IDEiL`, with ` •` after the name while the active tab has unsaved
  changes; it follows tab switches.
- **Closing.** The window's close button is the same as Ctrl-Q: with unsaved changes the
  message line asks first (press Ctrl-Q or close again to quit, Esc to stay).
- **Recovery.** 2 s after the last edit of an unsaved tab, its recovery copy is written into the
  settings folder's `recover/` (`~/.config/ideil/recover/`, mode 0600; never beside the file;
  every dirty tab); saving removes it, and so does quitting normally. It survives a crash or
  `kill -9`, and the next open of the file mentions it; the palette command "File: Restore from
  Recovery Copy" loads it into the buffer as one undoable edit, and the save that follows removes
  the copy. Read-only tabs never get one.
  `IDEIL_RECOVERY=off` turns it off (the terminal shares this, plus its signal handler).
- **Pointer.** An I-beam over text and the find bar, a left-right arrow over the sidebar and
  infoview borders, an up-down arrow over the panel header, a hand over the tab bar and
  infoview toggles (QA passes saw them through real input; not yet checked by the user).
- **Mouse.** Click, drag-select, double/triple click, wheel, click on tabs and tree rows,
  Cmd-click (Ctrl-click) for go to definition; resting the pointer 600 ms on an identifier
  shows the hover (F1a, not yet checked by a human).
- **Library sources.** Go to definition into the toolchain, `.lake/packages/…` (Mathlib) or
  anything outside the workspace opens a read-only tab with no engine.
- **Glyphs.** SF Mono first, then Apple Symbols and Arial Unicode for missing glyphs; code
  points no loaded font has are loaded on demand from SFNS, Arial Unicode, AppleGothic and STIX
  Two Math (F-A, F-3: math alphanumerics such as `𝔽`, `𝓝` now draw), then Courier New (final fix
  round, QA7-403: the U+1D00–1DBF modifier letters `ᵏ ᵢ ᵀ ᵒᵈ ᵐᵒᵖ`, which none of the others has).
- **Untitled tabs** (File > New File, the split's placeholder, the Close Tab placeholder) get no
  engine until Save As names them (final fix round, QA7-406: status `engine: - (untitled)`); before,
  they were checked as `<cwd>/untitled-N.lean`, which ran `lake setup-file` in the app's working
  directory. Switching from a Lean tab to a non-Lean one and back keeps the engine's document and
  the supervised worker (QA7-405).

## Web tabs and the blueprint viewer (round 5 B8; was the round-4 web window)

Web pages open in **tabs of the main window** (`docs/decisions/WP5-B8-webview-embed.md`): a native
`WKWebView` covers the tab's page area under a toolbar row `◀ ▶ ⟳ │ url │ Lean │ Open in Browser │
⧉ Detach`. They behave like other tabs: one per editor group is shown (two pages side by side in a
split), they follow window resizes, Cmd-W / the tab's `×` / **View ▸ Close Web View** close them.
While a quick pick, the palette, a menu drawn in the window or a dialog is open the page is hidden
(the overlay is drawn where it was).

- **Keys with the page focused** (after a click in it): Cmd-C/V/X/A/Z/Shift-Z act on the page
  (copy page text, select all); **Cmd-F** opens a find bar at the page's top right (type to mark every
  match, Enter / Shift-Enter for the next / previous one, Esc closes it; folded proofs are not searched); Cmd-W, Cmd-P, Cmd-Shift-P, Cmd-B and the other IDEiL keys work
  as in the editor; Cmd-Q, Cmd-H, Cmd-M, Cmd-, go to the menu bar. A click on the editor gives the keys
  back to it.
- **Move to its own window** (`⧉ Detach`, **View ▸ Move Web Page to New Window**): the same page (its
  history and scroll) moves into a window with `◀ ▶ ⟳ Lean Dock`; **Dock** (or **View ▸ Dock Web
  Page**) brings it back as a tab; closing that window (red button, Cmd-W) closes the page.
- **Blueprint ▸ Open** (also the status item `▤ blueprint`, **Open in Web View**): the built site
  (`_out/site/html-multi`) served by IDEiL itself on `http://127.0.0.1:<port>/` (the same port for the
  same site in every run when it is free, so the page's own settings such as light / dark stay; no `vbp
  --serve`, no python process) in a web tab, reused when one shows the site; no site yet: the build
  runs first. **Build and Serve** builds and serves in process (`▤ blueprint :<port>`); **Stop
  Server** stops it; **Open in Browser** opens the same URL in the browser. (Round 4's text reader
  and the native work queue are gone since round 5 B7: the site is the blueprint UI.)
- **Freshness** (round 5 B9, `docs/decisions/WP5-B9-freshness.md`): IDEiL keeps a fingerprint of
  everything the site is built from (generator, document, chapters and the workspace Lean modules they
  import, toolchain, `lake-manifest.json`, lakefiles, flags) per project in
  `~/Library/Caches/ideil/blueprint/` (`IDEIL_BLUEPRINT_CACHE=<dir>|off`). **Open** shows the built site at
  once and checks it (1 ms when nothing changed): up to date → no `vbp`, no `lake`; out of date → the status
  item says `· rebuilding: Cayley, Main`, the page shows a small banner, the site rebuilds in the
  background and only the tabs whose page changed reload, at the same place. **Build** skips `vbp` when the
  site is up to date (the Build panel says so); **Rebuild (force)** always builds. Saving a `.lean` or Lake
  file while the site is served rebuilds it 2 s later (one build at a time; **Blueprint: Toggle Rebuild on
  Save**, config key `blueprintAutoRebuild`). Clicking the status item while stale lists the stale
  chapters and the rebuild commands. `ideil --blueprint-status <folder>` prints the fingerprint, the record
  and the verdict; `IDEIL_BLUEPRINT_TRACE=<file>` logs every check and build.
- **Blueprint ▸ Ready to Prove** (also the palette, and the terminal through its viewer / browser):
  the site's "Ready to Prove" page, which sites built with the verso-blueprint fork have when the
  blueprint uses `{blueprint_work_queue}`; for a site without one a message says so. The site must be
  built (Blueprint ▸ Build) first.
- **Jumps**: the verso-blueprint fork's `Lean` links (`lean:decl/<Name>`) and source links
  (`lean:source/<path>:<line>:<col>`) open the declaration in the editor (in the other group when the
  window is split); IDEiL marks every page `<html data-lean-links>` so the fork shows them. Pages
  built with upstream verso-blueprint have no such links (the toolbar's `Lean` then only says so;
  round 4's manifest lookup went with the reader).
- **Reveal in Blueprint** (Blueprint menu, the editor's context menu on a Lean file, the palette): the
  node of the declaration at the cursor (the fork's `data-lean-decls` anchors, else the manifest) in
  the blueprint tab.
- **Documentation** (Go ▸ Open Documentation) and **View ▸ Open URL in Web View…** open web tabs too
  (the documentation tab is reused).
- **The terminal `ideil`**: Blueprint: Open shows the site in a standalone viewer window
  (`ideil-gui --viewer <url>`: one page, `◀ ▶ ⟳ Lean`, Quit and Close in its menu bar) when a window
  server is there (`launchctl managername` is `Aqua`, not over ssh); its `Lean` links jump in the
  terminal. Otherwise (or with `IDEIL_VIEWER=off`) the browser opens and the message says why
  (F-12, QA8-105: `Viewer disabled (IDEIL_VIEWER=off); …` or `No window server for the viewer; …`).
- A page that cannot load (F-12, QA8-107): the tab keeps its URL, the message says
  `Cannot load <url>: <reason> (⟳ tries again)`, the view shows an error page (WebKit answers a refused
  port such as 9 with an empty page instead) and ⟳ loads the URL again. A `Lean` / `open in editor` link
  in a detached page's window brings the main window to the front (QA8-104).
  `IDEIL_GUI_BIN` names the viewer binary (default: `ideil-gui` beside `ideil`, else
  `/Applications/IDEiL.app`).

WebKit's helper processes end with the app. `IDEIL_WEB_TRACE=1` logs every view call and page event
with timestamps on stderr (`web <ms> show 1 <url> x y w h`, `done 1 <url>`, `jump 1 lean:decl/…`).
Load time (fixture site, M2 Ultra): `show` → `done` 190 ms for the first page (in-process server,
cold WebKit); a page change ~0–100 ms. QA: scripted shots composite the page snapshot at the tab's
rect (`ideil_gui_shot_overlay`), so `IDEIL_GUI_SHOT` / `gui-drive.sh` shots show page content;
`scripts/mac-drive.sh webwindow` / `webshot` find a detached page's window or the viewer.

## Privacy prompts and the terminal (F-1, QA6-102)

macOS asks once per app identity before a process reads `~/Documents`, `~/Desktop`,
`~/Downloads`, removable volumes or network shares ("“IDEiL” would like to access files in your
Documents folder"). The shell in the terminal panel runs as part of IDEiL, so a command such as
`ls ~/Documents` (or opening a project there) waits inside `open()` until the prompt is answered:
the terminal looks hung and IDEiL cannot tell (the kernel just has not returned yet). The prompt
is shown by UserNotificationCenter, sometimes on another display or behind other windows. Answer
it (Ctrl-C in the terminal ends the waiting command); System Settings > Privacy & Security >
Files and Folders lists the grant afterwards. The engine worker (`ideil-engine`) is covered by
the same identity, so a project under `~/Documents` (or a `.lake` symlink into it) can stall the
worker too: since F-4 the status bar says `supervised ○ (worker not responding: a macOS
permission prompt may be open)` after `IDEIL_WORKER_HELLO_MS` (10 s) (QA6-102, still open).

The grant belongs to the code signature. `bundle-app.sh` signs ad hoc (`codesign --sign -`), and
every build has a new cdhash, so every reinstall asks again. To keep the grant across rebuilds,
sign with a stable identity: create a code-signing certificate (Keychain Access > Certificate
Assistant > Create a Certificate…, type Code Signing, e.g. `IDEiL Dev`) and build with
`IDEIL_SIGN_IDENTITY="IDEiL Dev" bash scripts/bundle-app.sh --install` (`CODESIGN_IDENTITY` works
too). `security find-identity -v -p codesigning` lists the identities; on the F-1 machine there
were none, so the default stays ad hoc. Keeping projects outside the protected folders (e.g.
`~/src`) avoids the prompt altogether.

## Config and theme files

- `~/.config/ideil/config` (`key = value`): sidebar / infoview widths, panel height, which panes
  are shown and the `chrome` switch; written 2 s after a change and on quit, clamped on
  load. `IDEIL_CONFIG=<path>` uses another file, `IDEIL_CONFIG=off` neither reads nor writes one.
- `~/.config/ideil/theme.conf`: the colour theme, written by the theme editor's Save; read at
  launch unless `IDEIL_THEME` names a preset, another file or `off` (`docs/THEMES.md`).
- `~/.config/ideil/recent`: recent files for quick open (`IDEIL_RECENT=<path>|off`).
- `~/.config/ideil/projects`: recent project folders (round 4 W1; `IDEIL_RECENT` governs it).
- `~/.config/ideil/commands`: the palette's recently used commands, newest first, at most 10 (round 4
  W3; a sibling of the config file, so `IDEIL_CONFIG=off` disables it too).
- `~/.config/ideil/sessions/<hash>`: one session per project folder (round 4 W2: tabs with cursor and
  scroll, the active tab, pane widths and visibility, the split width), saved 2 s after a change and
  before quit, restored when the folder opens; keyed on the folder's realpath since F-V (QA7-501), a
  corrupt file is moved aside with a message (`IDEIL_SESSION=<dir>|off`).
- `~/.config/ideil/scratch`: the scratchpad's command history (round 4 B6; one command per line,
  oldest first, last 200), read when the Scratchpad tab first opens and written after every run
  (`IDEIL_SCRATCH_HISTORY=<path>|off`). A scratch `#eval` that does not finish in two goal timeouts (10 s) is
  reported as `✗ … the worker was restarted`: the supervised worker that ran it is replaced at once
  (F-2, QA7-202). With `IDEIL_ENGINE=embedded` (the engine runs inside the app, where a runaway
  cannot be stopped: V measured ≈ 5 GB/s of app growth, and Ctrl-R does not stop it) the scratchpad
  refuses code-running commands at once (F-V, QA7-502: `#eval`, `#eval!`, `run_cmd`, `run_elab`,
  `run_meta`, `#guard`) with `✗ #eval is not available with the embedded engine (use the default
  supervised engine); #check/#print/#reduce work`; `#check`, `#print`, `#reduce` run as before.
  F-3 (QA7-311): while a scratch evaluation is pending the supervised engine samples the worker's RSS
  every 500 ms (`IDEIL_SCRATCH_RSS_POLL_MS`) and replaces it as soon as it has grown by more than
  `IDEIL_SCRATCH_RSS_MB` (default 8192; `off` disables) over its RSS at the start, with the row
  `✗ scratch evaluation stopped: the worker exceeded N MB of growth (RSS M MB) and was restarted`,
  so a runaway `#eval` no longer swaps the machine inside the time budget.
- `~/Library/Caches/ideil/blueprint/<hash>.json`: the blueprint fingerprint record per project (round 5
  B9; `IDEIL_BLUEPRINT_CACHE=<dir>|off`; with `IDEIL_CONFIG=<file>` it is `<that directory>/blueprint-cache/`,
  with `IDEIL_CONFIG=off` memory only).
- The web tabs' website data (localStorage — e.g. a blueprint site's light/dark choice —, cookies, the
  HTTP cache): WebKit's default persistent store, `~/Library/WebKit/<bundle id>/` and
  `~/Library/Caches/<bundle id>/` (`io.github.eric-vergo.ideil` for the app, `ideil-gui` for the bare
  binary). F-12 (QA8-109): a run with `IDEIL_CONFIG` set (`off` or a file: QA, tests, `gui-drive.sh`) uses
  a non-persistent store instead, so nothing of an isolated run lands there and its choices are not the
  user's; WebKit offers no public API for a store in a chosen directory on macOS, so there is no store
  beside the config file (`c/ideil_gui_webview4.m`). `scripts/gui-smoke.sh` fails if any web script changed
  a file under those two `ideil-gui` directories.
- The test executables and the pty harness switch all of these off, so tests never write under
  `~/.config` (F, QA6-506; `scripts/home-leak-check.sh`).

## Limits

- One window per process. Files opened from the window become tabs; a second document from
  Finder (or `open -a`) goes to the running copy (F-1: it opens there; `open -n` starts a second copy). Keys
  are the shared key map (Cmd acts as Ctrl, `docs/decisions/WP2-P1-keymap.md`); Replace is
  Cmd-Alt-F, since Cmd-H hides the app.
- The dialog path (no document) was exercised by hand only; `--test` covers the document and
  argument paths.
- raylib is pinned: `lakefile.lean` takes it from `RAYLIB_PREFIX` (Homebrew's prefix by default)
  and Lake keeps the link arguments it worked out when the package was configured. A build whose
  `RAYLIB_PREFIX` is not the prefix that configuration holds is refused, naming both; after changing
  `RAYLIB_PREFIX` run `lake build -R` to configure again.
- macOS 26 or later (`LSMinimumSystemVersion`): Homebrew's static `libraylib.a` is built for
  26.0, and the binary is linked with `-mmacosx-version-min=26.0` (WP3-U3b).
- The link uses Lean 4.35's bundled `ld64.lld`, which cannot read the TAPI stubs of the macOS 27
  SDK (Command Line Tools 27, target `arm64e.x1-macos`). `macSdkPath` in `lakefile.lean` then
  links against the newest older `MacOSX*.sdk` installed beside it (26.5 on CLT 27); an
  explicit `SDKROOT` is honoured first (`docs/decisions/mac-sdk-tapi.md`).
- `Contents/MacOS/IDEiL` (190 MB) and `ideil-engine` (181 MB) each link the Lean toolchain's
  runtime, elaborator and kernel statically. Stripping was not attempted.
- Apple Silicon only (`LSArchitecturePriority`), as is the rest of the Mac build.
