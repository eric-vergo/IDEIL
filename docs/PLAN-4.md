# IDEIL round 4: opening experience, blueprint, viewers, split editor, mouse parity

## Context

Round 3 (`docs/NIGHT-REPORT-3.md`, HEAD `62b6951`) made IDEIL look and behave like VS Code with the Lean
extension: chrome, terminal, supervised engine, themes, git, diff, Comparator, code actions. The user ran
this session from inside IDEIL's own terminal and asked for round 4:

1. **Opening experience like VS Code**: launch the GUI with nothing open and ask for a folder/project
   (today a prelaunch NSAlert with a files-only panel runs before the Lean thread; folders are not even a
   declared document type; the tree root never changes after launch; no welcome or empty state exists).
2. **Build and view the Verso blueprint** with an integrated HTML renderer (the Rokicki project builds
   its blueprint with `lake exe vbp build`; the output needs JavaScript for KaTeX math and the d3 graph
   and must be served, not opened from `file://`). User decision: **both** a pure-Lean reader tab in
   both shells and a native WKWebView window in the GUI.
3. **Recently used commands** in the command palette (today no history exists; `Command` has no key).
4. **Other file viewers/editors.** User decision: per-type language handling, a Markdown preview tab,
   an image viewer (GUI). Git log was not chosen.
5. **Punch up the colour page with mouse control** (today the picker, swatches, flags and buttons are
   clickable; wheel, OK/Cancel, field nudges, `d`/`b`/`i`/`u` and the Color Theme pick are not).
6. **Ten ideas**; the user chose for this round: split editor, Mathlib docs lookup + a `#eval`/`#check`
   scratchpad, blueprint work queue + project-wide sorry tracker. Also: session restore per project
   (folded into the folder flow). Not chosen now (listed in R's next steps): per-tab elaboration state,
   single-instance app, project-wide rename, regex find/replace, unknown-identifier auto-import.

**Round-wide rule (user, 2026-10-27): besides directly editing text, every interaction must also be
reachable with the mouse or a GUI control** (menu item, button, clickable row, context-menu entry,
wheel). Every package ships a mouse-only GUI script proving it, and a dedicated package (M1–M3) closes
today's gaps, found by an inventory: the quick pick ignores the mouse entirely (every chooser flows
through it); quit/close/overwrite/replace-all confirmations are keyboard-only message-line prompts;
no scrollbar exists in either shell; the find bar has no buttons; gutter marks, most status-bar items,
the Key Reference, the completion popup and the hover box are inert; the tab strip has no wheel,
middle-click, drag or `‹ ›` clicks; Build rows do not jump on click; the tree has no New/Rename/Delete;
a dozen commands (Git: Commit/Stash, Comparator: Audit, Compare With, Revert File, the theme commands,
Error Lens, Replace One/All, Completion, Toggle Abbreviations) are in no menu; the TUI has no mouse path
to the menu-bar commands at all. `Overlay.prompt` is dead code and is revived as the shared dialog.

Design facts verified in code during planning (file:line in the agents' reports, re-verify before use):
- `initialState` (Ideil/UI/App.lean:631) with no paths builds an untitled tab; `Tree.rootFor` /
  `Workspace.find?` (Ideil/Project/Workspace.lean:81) starts at `abs.parent`, so a folder containing its
  own lakefile roots the tree at its parent (bug). `c/ideil_gui_cocoa.m` is 98 lines (prelaunch alert
  at 60–74 to delete), `c/ideil_gui_menu.m` 98, `c/ideil_gui_idle.m` 30, `c/ideil_gui.c` 92,
  `c/ideil_gui.h` 37, `c/ideil_gui_win.c` 76. All Cocoa work runs on the main thread via
  `ideil_gui_on_main` (`c/ideil_gui_main.c`); `GetWindowHandle`/`glfwGetCocoaWindow` are reachable;
  the menu shim's ring-buffer + poll is the pattern for reporting native events back to Lean.
- `DocKind` (Ideil/UI/Diff.lean:35) = `text | diff | themeEditor`; special tabs are `EditorDoc`s with
  `readOnly := true, kind, gitHunks := some #[]` (`ThemeEditor.openThemeEditor`, `RunDiff.openDiffDoc`);
  `View.drawEditor` (View.lean:473) dispatches per kind; `DiffData` keeps view lines in `buf` so
  movement keys work; the infoview `Line {segs, fill, toggle, target, indent, spans}` + `buildAll` +
  `rowToggles/rowTargets` (Infoview.lean:153–541) is the collapsible-lines model to reuse for Markdown,
  the blueprint reader and the welcome page. `Deco` (Screen.lean:69) draws GUI outlines only.
- Every file today is Lean-lexed, engine-attached and abbreviation-enabled regardless of extension
  (`prepareFrame` State.lean:908, `noEngineFor` EngineBridge.lean:493, `statusRightParts` Chrome.lean:216
  always `{} lean4`); the tree hides `.png .jpg .jpeg .gif .icns` and dims every non-`.lean` row.
- Palette: `Command` is a plain inductive (Commands.lean:13) with `Command.all`; accept choke points
  `quickPickAccept` (Update.lean:60–72) and `menuCommand` (Update.lean:281); `Fuzzy.rank` keeps the
  input order for an empty query and breaks equal scores by length then index. Mouse while a quick
  pick is open is ignored at Reduce.lean:558.
- Build runner `Ideil/Project/Build.lean` (`Run`, `start ws args` with `"build"` hard-coded at :129,
  no `Child` kept → no cancel; `Rt.IO.Child.kill` and `descendants` exist); `EngineBridge.onBuild` /
  `buildData` / poll step 4c; `BuildPanel`; `PanelTab = build | problems | references | terminal | search
  | audit`. Blueprint: `lake exe vbp build [--output d] [--pdf] [--verbose] [--serve] [--port n]`,
  output `_out/site/html-multi/` + `-verso-data/{blueprint-manifest.json, blueprint-html-cache.json}`,
  `--serve` prints `Preview URL: http://127.0.0.1:<port>/`; `vbp query labels|work-queue`, `vbp check`
  print JSON. Pages load `marked` from a CDN, math as `<span class="bp_math">TeX</span>` + KaTeX, boxes
  `div.bp_wrapper/.bp_heading/.bp_content` with `<details>`, graph via d3 from a CDN (network).
- raylib 6.2 static has `LoadTexture/DrawTexturePro/UnloadTexture` (PNG BMP QOI GIF DDS; JPG
  uncertain; no SVG/PDF) but nothing exposes them to Lean; `packDeco` has no string slot.

Test project: `/Users/eric/Documents/GitHub/Rokicki-s-Constant` (Lean v4.35.0, uncommitted bump; never
modified by agents). **GUI runs must use a full copy outside `~/Documents`** (`/tmp/rok4`, `cp -a`, no
symlink into Documents) or the macOS privacy prompt blocks the engine (QA6-102). TUI runs may use the
real repo read-only. The agents never answer the privacy prompt.

## Protocol (as round 3, `docs/PLAN-3.md`)

Two Opus agent slots in worktrees (`git merge --ff-only` the branch first, symlink `vendor/lean4lean` and
`tests/harness/node_modules`, never add them, `source scripts/env.sh`), acceptance on the merged tree
before merge, push after every merge, decision file per deviation (`docs/decisions/WP4-*.md`), status file
per package (`docs/status/WP4-*.md`), heartbeat cron, resume point `docs/NIGHT-LOG-4.md`, commit trailer
`Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>` + the `Claude-Session` line. Common acceptance:
`lake build --wfail && ideil-test && ideil-gui-test && ideil-engine-test && purity-check.sh &&
home-leak-check.sh (ideil-test, ideil-gui-test, ideil-engine-test) && pty suite (IDEIL_MATHLIB_DIR=
/tmp/ideil-preflight-mathlib) && gui-smoke.sh && gui-regress.sh` (+ `tests/engine/run.sh` for engine
packages, `bundle-app.sh --test` + `mac-menu-check.sh` for GUI/menu packages). Engine field checklist:
Req/Resp + Worker case + Supervised line + `--flag` + fixture, embedded == supervised in `run.sh`. UI core
free of `Lean.*` and direct `IO.FS`/`IO.Process` (`Ideil.Rt.IO`, `Ideil/Project/*`). Every new
`~/.config/ideil/*` file gets an env override, a `disabled` ref set by the test mains, harness defaults
`off`, and the home-leak check. Hot spots (append-only / one line per package): `State.lean` (`AppJob`,
`State`, `EditorDoc` fields at the end), `AppMsg.lean`, `Commands.lean` (constructors + `all` + `title`),
`KeyMap.lean`, `Run.lean` handler list, `Update.lean` hook lines (named positions), `View.lean` one draw
function + one dispatch line per package, `App.lean` job arms, `IdeilGui/Menu.lean` (U3Menus pins the
layout: update its expected list once per package that touches it), `IdeilGui/Loop.lean` `shapeAt`,
`tests/pty/harness_py.py` keys/env, `scripts/gui-drive.sh` env line, `scripts/gui-smoke.sh` script list,
`docs/PURITY.md` rows. Scenario numbers from 78 (check `ls tests/scenarios` first). **Manual QA passes
and fix passes run solo** (one agent, no worktree, real input via `scripts/mac-drive.sh`, real captures
read with the Read tool, `IDEIL_PID` pinned, never type into or kill anything they did not start, `open
-n` with `--env IDEIL_CONFIG=/tmp/qa/config --env IDEIL_RECENT=off --env IDEIL_THEME=off --env
IDEIL_SESSION=off`, `~/.config/ideil/` left exactly as found: it holds the user's own `config` and
`recent`). QA agents never change code; fix agents never change behaviour beyond the filed bugs.
No drop order: run until every package is merged and report R is written.

**Mouse-only proof per package**: a GUI script `tests/gui/<pkg>_mouse.txt` run by `scripts/gui-smoke.sh`
containing only `wait move mouse menu resize shot quit` steps (the smoke script FAILs a `*_mouse.txt`
with a `key`/`type` step); the new `menu <Menu> <Item>` script step produces the same event as the macOS
menu bar. Cell coordinates in scripts are pinned by a unit check that computes `layout` for the script's
window size (U9 precedent). Acceptance of every package includes "every feature in this package is
exercised by a mouse-only GUI script".

## Interface contract (names pinned; briefs use these)

**Shared test infrastructure (P1)**: `IdeilGui/Script.lean` `Step.menu (menu item : String)` resolved via
`IdeilGui.Menu.menus` titles → `Event.app (.command c)`; `scripts/gui-smoke.sh` `*_mouse.txt` lint;
`scripts/gui-drive.sh` `GUI_DRIVE_NOFILE=1`, `GUI_DRIVE_WORK=<dir>`, a directory argument passed through
as the folder argument, env line gains `IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off`; harness key
`<C-Backslash>` (`\x1c`), `open - WxH` (no path), `S-F10-VT` exists.

**Quick pick mouse (P1)**: `QuickPick.PickGeo {box inputRow firstItem nRows inner x0}`,
`QuickPickState.geometry q cols rows anchor?`, `rowAt … : Option (Nat × Bool)` (item index, on the `×`
cell), `scrollBy`, `PickItem.closeAction : Option PickAction := none`, `Layout.barAnchor?`;
`State.quickPickMouse (m : Mouse) : Option (State × Array Cmd)` hooked in `Update.updateCore` right after
`menuMouse`: left press on a row selects + accepts, press on `×` runs `closeAction` keeping the pick open,
wheel scrolls, right press inside opens a context menu (`State.openMenuWith items col row from`), press
outside closes (Esc state) and the event continues; hand pointer over rows. The command bar box right
press (TUI too) opens `Command Palette… / Go to File… / Go to Symbol… / Go to Line…`.

**Welcome / workspace (W1)**: `DocKind.welcome`; `Ideil/UI/Welcome.lean` (`Row | title | blank | header
| action (c) | project (p) | file (p)`, `rows`, `items`, `doc`, `draw`, `rowAt`, `clickable`, trailing
`×` on recent rows); `State.openWelcome/refreshWelcome/welcomeActivate/welcomeKey/welcomeMouse`;
`Ideil/UI/RunWorkspace.lean`: `PickKind | folder | file`, `PickResult | picked p | cancelled |
unsupported`, `State.setWorkspace root`, `openFolderPick`, `openFilePick`, `pathPrompt k` (quick-pick
input with directory listing: rows `[Open this folder]`, `..`, entries; click on a directory descends;
Tab completes), `openRecentPick`, `pathPicked k r`, `closeWorkspace`; `Platform.pickPath : PickKind →
FilePath → IO PickResult`; `Backend.pickPath/hasDialogs` (`IDEIL_GUI_NO_DIALOGS=1` → prompt fallback);
`AppJob.pickPath/recordProject/saveRecent/saveProjects`, `AppMsg.pathPicked/projectRecorded`;
`State.recentProjects`, `EditorDoc.roByWorkspace`; `Ideil/Project/Tree.lean` `projectsFile/readProjects/
addProject/writeRecent/writeProjects/rootOfDir` (`~/.config/ideil/projects`, governed by `IDEIL_RECENT`);
`Workspace.find?` fixed to start at the path itself when it is a directory; `FileTree.readOnlyUnder` (used
by `EngineBridge.readOnlyTarget`); `Launch.splitArgs` (first existing directory = root); both mains accept
no args (Welcome instead of usage); `c/ideil_gui_open.m` (≈45 lines, NSOpenPanel on `ideil_gui_on_main`,
`ideil_gui_pick_path(folder, startDir) → String`); `c/ideil_gui_cocoa.m` loses the prelaunch alert
(→ ≈88 lines; no document → Lean main with no args; folder argument `chdir`s into it);
`mac/Info.plist` adds `public.folder`; menus File `Open File… / Open Folder… / Open Recent… / Close
Folder`, View `Welcome`; tree directory context menu `Open as Workspace` (`MenuAction.openFolder`).
Workspace switch rule: tree re-rooted, scan reset, clean tabs outside the root become read-only
(`roByWorkspace`, flipped back when inside again), dirty ones stay writable until saved, git state reset,
`.docSwitched`, session load (W2), bar box shows `file — <root>`.

**Session (W2)**: `Ideil/UI/Session.lean` `SessionTab {path line col scrollLine}`, `Session {version root
tabs active sidebar infoview sidebarWidth infoWidth panelRows panelVisible panelTab splitWidth}` with
`toText/ofText` (UIConfig grammar), `Session.ofState`, `State.applySession sess keepActive`,
`State.sessionKick quitting` (2 s debounce, synchronous write before `.quit`);
`Ideil/Project/Session.lean` (`IDEIL_SESSION=path|off`, `~/.config/ideil/sessions/<hash-of-root>`,
`load/save/prune`); `AppJob.loadSession/saveSession`, `AppMsg.sessionLoaded/sessionSaved`; per project:
tabs, cursors, scroll, active tab, layout; global (UIConfig): layout fallback, theme, command MRU.
Restore on: launch with a folder, launch with a file inside a known project (that file active), Welcome
project row, Open Folder/Recent, `Open as Workspace`; missing files skipped with one message; untitled and
diff/theme/preview tabs never restored. `View: Reopen Session Tabs` command.

**Palette MRU (W3)**: `Command.key : String` (constructor name via `Repr`, uniqueness pinned),
`Command.ofKey?`, `Command.hidden`; `QuickPick.commandItems gui mru` (MRU first with detail `… recently
used`, first other row `… other commands`; no scoring change: MRU wins equal scores by order);
`State.commandMru : Array String` (≤ 10), recorded only in `quickPickAccept` (`.command`) and
`menuCommand`; `~/.config/ideil/commands` beside `config` (`IDEIL_CONFIG` governs; `Config.loadCommands/
saveCommands`); `AppJob.saveCommandMru`; commands `Palette: Clear Recently Used`; MRU rows carry a `×`
(`PickAction.forgetMru key`); right press in the palette → `Clear recently used` / `Forget "<title>"`.

**Theme page mouse (W5)**: `ColorPicker`: R/G/B fields drawn `◂R 86 ▸` (nudge glyphs, Shift ±16), row 13
`[OK] [Cancel] [Default]` (`PickButton`), title-row `✓`/`✗` buttons (also in the compact 13-row box, which
keeps the flags row), `Picker.wheel` (hue ±15°, grid lightness/saturation, fields ±1/±16),
`Picker.clickable` extended; `ThemeEditorState.wheelTop?` (wheel scrolls the slot list; cleared by
selection changes); slot action row `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]` (`SlotAction`,
`ThemeEditor.actionCells`); `SampleGeo`, `slotAtSample` (re-derived from the sample state's layers:
diag > git > gutter > lens > selection > bracket > trailing ws > semantic > token via new
`ThemeSlot.ofToken` > current line > editor; infoview/status cells mapped) so a click on the sample
selects the slot drawn there and a double click opens its picker; hand pointer over rows, sample,
controls.

**Languages (C1)**: `Ideil/Lang/Lang.lean` `Lang | lean | markdown | toml | json | yaml | shell | python |
text` (`ofPath` incl. `lakefile.lean → lean`, `lakefile.toml → toml`, `lake-manifest.json → json`,
`lean-toolchain → text`; `name`, `hasEngine` (lean), `abbrevs` (lean, markdown), `commentPrefix`,
`isProjectConfig`); `Ideil/Lang/Scan.lean` `LineState` per language + `scanLine lang st line`, `Cache`
(mirrors `Lex.LexCache`); scanners `Ideil/Lang/{Markdown,Toml,Json,Yaml,Shell,Python}Lex.lean` producing
existing `Lex.Kind`s (`MarkdownLex.inlines` shared with C2); `Ideil/UI/Outline.lean` `Outline.symbols
lang lines : Array UISymbol` (Markdown headings, TOML tables, Python defs, shell functions, YAML keys);
`HighlightCache.lex : Scan.Cache`, `.lang`, `startOfLean`; `EditorDoc.lang` (set at open, load, Save As);
`State.abbrevOn`; `noEngineFor` adds `!lang.hasEngine` (tab stays editable; goals pane `(Markdown file;
no engine)`, status `engine: -`); `infoState.restart` gated; `RunChrome.kick` fills symbols purely for
non-engine languages; status item `{} <Lang.name>` clickable → `Command.changeLanguage` quick pick
(`Ideil/UI/RunLang.lean`); View menu `Change Language Mode…`; tree dims only `Lang.text` rows;
saving a project config file shows `project config changed: Restart Engine (Ctrl-R) to reload the
search path` once (`State.projectConfigNoticed`).

**Markdown (C2)**: `Ideil/UI/Markdown.lean` `Block | heading | para | code | list | quote | rule | table |
image`, `parse`, `decodeEntities`, `render text width th collapsed : Array Infoview.Line`, `renderPlain`,
`headingToggles`; `Infoview.Toggle.mdHeading i`, `Infoview.layoutLines ls width : Built` (factored from
`buildAll`); `Theme.mdHeading/mdEmph/mdCode/mdLink/mdQuote/mdRule` (mapped from existing slots, no new
`ThemeSlot`; emphasis keeps `italic := true` for the TUI, colour carries it in the GUI); `DocKind.markdown
(src)`, `EditorDoc.previewOf`, `EditorDoc.md : MarkdownView {collapsed srcGen dueAt width rows}`
(`Ideil/UI/MarkdownState.lean`); `Ideil/UI/RunMarkdown.lean` `openPreview side`, `refreshPreviews`
(300 ms debounce after an edit of the source tab, re-render on resize), toolbar row `[Edit source] [Open
to the side]`, `mdKey` (Esc closes, Enter toggles/follows), `mdMouse` (toolbar, heading rows, link
spans, wheel), `followLink` (relative → `.openFile`, `#anchor` → scroll, `http(s)/mailto` → `Cmd.openUrl`
via `/usr/bin/open` in App.lean; B3 may route it to the web window), `decos` (hline under H1/H2);
commands `Markdown: Open Preview` (Ctrl-Shift-V / Cmd-Shift-V), `Markdown: Open Preview to the Side`
(Ctrl-K V; uses C4's `openInOtherGroup`, a second tab until C4 lands); View menu + text/tab context-menu
items; hover box renders the docstring through `Markdown.render` (code spans, bold, bullets).

**Image (C3)**: `Ideil/UI/Image.lean` `ImageInfo {w h format bytes}`, `Image.isImagePath`, `Image.probe?`
(PNG/GIF/BMP/JPEG headers, 128 KB probe), `ImageView {scalePct offX offY}`, `ImageInfo.sizeText`;
`DocKind.image (info)`, `EditorDoc.img`; `Screen.images : Array ImageDraw {path x y w h scalePct}` beside
`decos` (terminal ignores); `Backend.imageClear/drawImage`, `Op.imageClear/image`, resend on change, stub
logs `image <path> x y w h s<scale>`; `Raylib.rlImageClear/rlImage`; `c/ideil_gui_image.c` (≈58 lines:
8-entry LRU texture cache, per-frame list ≤ 64, replay after decos inside `ideil_gui_end`, scissored,
fit-or-scale centred, unload on close) + 1 call line in `c/ideil_gui.c` (→ 94) + 2 declarations in
`c/ideil_gui.h` (→ 39) + lakefile target + PURITY rows; `State.openImageDoc path info? bytes`
(`Ideil/UI/RunImage.lean`), routed in `App.lean` `.openFile`/`initialState` before `Document.load`;
tree shows `.png .jpg .jpeg .gif` (keep `.icns` hidden); `View.drawImage` (toolbar `[Fit] [1:1] [+] [−]`
+ indicator, status line `name 640×480 PNG 12 KB`, TUI centred `[image 640×480 PNG]` box);
`View.images s l`; zoom steps 25 50 75 100 150 200 300 400 via Cmd-=/−/0 (`zoomEvents` skips font zoom on
image tabs), wheel, toolbar; `.svg` opens as text with `SVG preview is not supported`; `.pdf` refused.

**Split editor (C4)**: `EditorGroup {docs active}`, `State.other? : Option EditorGroup`,
`State.activeGroup`; `docs/active/cur` always the focused group; `State.swapped`, `allDocs`, `isSplit`,
`focusGroup g`, `focusOtherGroup`, `splitEditor` (new group opens with an untitled tab + message),
`joinEditors`, `moveTabToOther i`, `openInOtherGroup d` (`Ideil/UI/RunSplit.lean`); `Layout.compute`
split argument, rects `gutter2 text2 tabBar2 breadcrumbs2 splitBorder`, `Region.*2/splitBorder`,
`splitMinCols := 80`, `LayoutPrefs.splitWidth` + `UIConfig.splitWidth`; `Drag.splitBorder | tab i`;
inactive group drawn through the real draw functions on `s.swapped.inactiveLook`; `prepareFrame` for
both; same file never open twice (open focuses the group that has it); last tab closed → join; infoview
and engine follow the focused group; F6 cycles both groups; mouse: press/wheel in the other group
focuses it and re-dispatches once, border drag/double-click reset, tab drag-and-drop between groups
(required), status `G1/G2` marker when split; commands `View: Split Editor Right` (Ctrl-\ / Cmd-\),
`Join Editors`, `Focus First/Second Editor Group` (Ctrl-1/2 GUI; Ctrl-K 1/2 TUI), `Focus Other Group`
(Ctrl-K O), `Move Tab to Other Group`, tab menu `Open to the Side` / `Move to Other Group`; View menu
items; `IDEIL_CHROME` unaffected; split refused below 80 editor columns.

**Blueprint (B1–B6)**: see the "Blueprint and tools" section below (pinned there).

**Mouse parity (M1–M3)**: `Overlay.prompt` revived as the shared dialog `Dialog {title body buttons :
Array (String × DialogAction) sel}` drawn centred with rounded `Deco.box` and clickable buttons (hooked
before the `mode == .normal` checks); confirmations quit/close/overwrite/replace-all/delete become
dialogs in both shells (`[Save All] [Discard] [Cancel]`, `[Overwrite] [Revert] [Cancel]`, …), keys as
today; Key Reference: `[×]`, wheel, click outside; completion popup rows clickable + wheel; hover box:
wheel, `Go to Definition` link; find bar buttons `[↑][↓][Aa][×]` and replace row `[Replace] [All]`;
drag-select auto-scroll; Shift-wheel / horizontal wheel (`MouseKind.wheelLeft/wheelRight` from the GUI);
GUI scrollbars (chrome on) for editor, tree, infoview, panel, terminal: 1-cell track at the right edge,
`Deco.boxFill` thumb, drag + click-in-track paging (`Scrollbar.lean`, `Layout.scrollbars`); gutter clicks
(diagnostic → message + Quick Fix list, lightbulb → Quick Fix, decl mark → status popup / Problems, git bar
→ hunk menu `Show diff / Revert hunk / Diff with HEAD`); status bar items all clickable (engine → Restart
Engine, kernel, `N fixes` → Quick Fix, language → pick, `F1 help` → Key Reference, file name → `Reveal in
Sidebar / Copy Path / Revert`, branch → `Commit… / Stash / Diff with HEAD / Refresh`); tab strip wheel,
middle-click close, drag reorder, `‹ ›` clicks, tab menu + `Copy Path / Reveal in Sidebar / Revert /
Diff with HEAD / Compare With… / Open to the Side`; breadcrumbs file segment menu; panel rows single-click
jump (Problems/References/Audit/Build), panel header `+` (new shell) / `⟳` (re-run build or search);
tree context `New File… / New Folder… / Rename… / Delete…` (dialog-confirmed; commands added too) and
`Open as Workspace`; outline wheel + keyboard focus; **menus everywhere**: macOS menu bar gains `Lean`
(Build, Cancel Build, Restart Engine, Quick Fix…, Comparator: Audit, Compare With…, Scratchpad), `Git`
(Commit…, Stash, Refresh, Diff with HEAD), `Blueprint` (B), `Terminal` (New Shell, Kill Shell, Toggle),
`View` additions (Error Lens, Abbreviations, Color Theme…, Dark+/Dark 16/Light+/Custom, Change Language,
Split…, Scrollbars), `Edit` additions (Replace One/All, Trigger Completion, Duplicate Line, Move Line
Up/Down); a unit test enforces every `Command` is in a menu or context menu except an explicit
editing/cursor exemption list; TUI mouse path: the command bar gains a `≡` button (both shells; shown
whenever the bar is) opening the whole menu tree as a two-level context menu, and a right press on the
status bar opens the panel menu (Problems / Build / Terminal / Search / Audit / Scratchpad) and `Key
Reference`, so every menu-bar command is reachable by mouse in the terminal; `IDEIL_CHROME` default
stays (GUI on, TUI off) but `IDEIL_COMMAND_BAR` defaults on in the TUI at ≥ 100 columns (decision for
the user; recorded).

## Blueprint and tools (B1–B6)

Verified facts: the VersoBlueprint manifest (`-verso-data/blueprint-manifest.json`, schema version 10 on
4.35; `PreviewManifest.lean:916-1046`) has `previews : Array Entry {key "<label>--statement|proof", label,
kind definition|proposition|lemma|theorem|corollary, title, href "<chapterDir>/#<anchor>", uses/usedBy,
sourceLocation {ok, location? {path, range}}, codeData? {literateDeclarations, externalDecls {canonical,
provedStatus}}, foldProofBlock}`, `graphs[].nodes {label, statementStatus blocked|ready|formalized|mathlib,
proofStatus none|ready|incomplete|formalized|…}`; `ProvedStatus` = `"proved" | "missing" | "axiomLike" |
{incomplete : {knownSorry, unverified}}`; `blueprint-html-cache.json` = statement/proof HTML fragments per
key; chapter prose only in `html-multi/<dir>/index.html`; `vbp query work-queue` is derived purely from the
manifest (**decision: read the manifest file, never call `vbp query`**); `--serve` runs python as a
*grandchild* of `lake exe vbp` (cancel kills descendants). Tests fake `lake` via `ELAN_HOME=$TMP/elan` +
`lean-toolchain` + shell scripts at `toolchains/leanprover--lean4---v4.35.0/bin/{lean,lake}` (`binDir`
resolves there; `IDEIL_ENGINE=off`). Free keys: Ctrl-Shift-D; `NavKind` tags 9 (docs) and 10 (scratch).

**Shared (B-common)**: commands `blueprintBuild | blueprintServe | blueprintStop | blueprintOpen |
blueprintOpenWeb | blueprintOpenBrowser | blueprintWorkQueue | buildCancel | closeWebView | openDocs |
sorryTracker | scratchpad` (titles `Blueprint: Build`, `Blueprint: Build and Serve`, `Blueprint: Stop
Server`, `Blueprint: Open`, `Blueprint: Open in Web View`, `Blueprint: Open in Browser`, `Blueprint: Work
Queue`, `Build: Cancel`, `View: Close Web View`, `Go: Open Documentation`, `Lean: Sorry Tracker`, `Lean:
Scratchpad`; `guiOnly`: the two web ones); macOS menu `Blueprint` (Build, Build and Serve, Stop Server |
Open, Open in Web View, Open in Browser | Work Queue, Sorry Tracker, Scratchpad) between Go and Window
(`mac-menu-check.sh` bar list updated), Go gains `Open Documentation`, View gains `Close Web View`, `Cancel
Build`; **panel button row**: `Panel.PanelButton {label cmd}`, `Panel.buttons : PanelTab → Array
PanelButton` (`build` → `[Cancel]` while running, `workQueue/sorries` → `[Refresh]`, `scratch` → `[Run]
[Clear] [History]`), `Panel.buttonAt tab col`, drawn as body row 0 in accent, hit in `p4Mouse`, hand
pointer; `Run.lean` handlers `RunBlueprint.handle`, `RunScratch.handle`, `RunDocs.handle`.

**B1 build + serve + cancel**: `Ideil/Project/Build.lean` `BuildKind | lake | blueprint | blueprintServe`,
`Run` gains `kind`, `child? : Option Rt.IO.Child`, `url : IO.Ref (Option String)`; `startWith ws kind sub`
(`start` kept as a wrapper), `vbpArgs` (`exe vbp build --verbose` [+ `--serve`]), `parsePreviewUrl?`,
`isBlueprintProgress`, `Run.cancel` (descendants + child: SIGTERM, 300 ms, SIGKILL; exit 130, line
`cancelled`), `Snapshot.url?`; `Workspace.blueprint? : IO (Option BlueprintInfo {root mainFile outDir})`
(`BlueprintMain.lean`/`VbpMain.lean`/`blueprint/` or `VersoBlueprint` in the manifest); `BlueprintOp |
build | serve | stop | cancelBuild`, `Cmd.blueprint op` (additive), `Hooks.onBlueprint`,
`EngineBridge.Shared.blueprintInfo/serve`, `onBlueprint` (build shares the lake single-flight slot; serve
has its own `Run`), poll 4c mirrors `BlueprintUpdate {detected? url? serving? building? exit? outExists?}`
into `EngineUpdate.blueprint`, `onQuit` cancels the server; `State.blueprint : BlueprintState {detected
url? serving building lastExit? outExists page? pendingOpen}`; `Ideil/UI/RunBlueprint.lean` commands +
status item `📘 blueprint [:port]` (GUI `statusLeft`, TUI `| blueprint`, clickable → `blueprintOpen`);
`BuildData.kind` (summary `vbp build: …`, progress lines dimmed, `[Cancel]` button). Tests: unit
(`vbpArgs`, URL parse, progress, `parseOutput` on a vbp error, `blueprint?` per marker, reducer); pty
`87_blueprint_build` (fake lake prints progress, an error, a Preview URL, sleeps; serve → status `:8123`,
stop, cancel → `cancelled`, `pgrep` shows no orphan via `run`); `tests/gui/blueprint_build_mouse.txt`.

**B2 reader tab (both shells)**: `Ideil/Project/Html.lean` (non-UI, plain string parsing) `HBlock |
heading | para | list | code | box (kindCss heading folded body) | details | table | rule`, `HInline |
text | em | strong | code | link (href text) | math (display tex)`, `parse` (tolerant tokenizer; entities;
script/style/nav/header/footer/svg dropped), `texToUnicode` (Greek, relations, `\sum \prod \infty \to
\times \pm \sqrt \mid \equiv \pmod`, super/subscript digits, `\frac{a}{b}` → `a/b`; unknown macros kept),
`tocLinks`; `Ideil/Project/Blueprint.lean` `readSite info : IO (Except String UIBlueprintSite)` (manifest
+ cache + index + chapter pages; hand-written tolerant JSON decoding); `Ideil/UI/Blueprint.lean` (pure):
`BpStatus | proved | sorry | missing | axiom | unknown` (`✓ ? ○ ✓ᵃ ·`), `BpDecl {name status path? line?}`,
`BpNode {label kind title anchor chapter status decls uses usedBy statementHtml proofHtml statementStatus
proofStatus foldProof}`, `BpChapter {dir title blocks}`, `UIBlueprintSite {title chapters nodes builtAt}`,
`RowAction | fold | gotoLabel | gotoLean | chapter | url | rebuild | openWeb | openBrowser | back`, `BpRow
{segs fill action box plain actions : Array (Nat × Nat × RowAction)}`, `BlueprintPage {site chapter?
collapsed width rows query}` with `layout th width`, `toggle id`, `bufferLines` (the tab's `buf`, so
Ln/scroll/find work); `DocKind.blueprint (page)`; TOC page (title, build metadata, `[Rebuild] [Open in Web
View] [Open in Browser]`, one `▸ Chapter N title (k nodes, ✓ a ? b ○ c)` row per chapter); chapter page
(`◀ Contents`, headings, prose, theorem boxes `▾ Theorem 2.3 (label) ✓ Lean: Name [uses: a, b]` with
per-segment actions, body rows with `Deco.box` in the GUI / `│` in the TUI, `▸ Proof` folded by default
when `foldProof`); `openBlueprintDoc`, `blueprintOpen` (no `_out` → `pendingOpen` + build; else
`AppJob.readBlueprint` → `AppMsg.blueprintRead`), `press` (mouse hook next to `themeEditorMouse`), keys
(Esc closes, Enter = action under the cursor, Left/Right fold, F5 rebuild, Ctrl-F find in page), `gotoLean`
(location known → `gotoLocation`; else `AppJob.findDecl root name` via `Project.Search.findDecl` →
`AppMsg.declFound`), `gotoLabel` scrolls/switches chapter, re-layout on resize; `View.drawBlueprintRow`
+ `decorations` boxes; hand pointer over action segments. Fixture `tests/fixtures/blueprint/_out/site/
html-multi/{index.html, chap-a/index.html, -verso-data/*.json}` (two nodes: proved with a location,
`incomplete.knownSorry`; a `uses` edge; inline + display math; a `<details>` proof). Tests: unit Html
(blocks, entities, nested lists, table, stripped script/nav, `texToUnicode` ×10, `tocLinks`), Blueprint
(nodes/statuses/decls/uses, layout at 40/100, fold, Enter on `Lean:` → `openFile` + goto, Esc, open-builds-
then-opens, glyph cells, TUI `│`); stub `deco box` once per change + hand over `uses:`; pty
`88_blueprint_reader` (fixture `_out` copied, open, fold, jump `Ln 3`, find, Esc);
`tests/gui/blueprint_reader_mouse.txt` (status item, chapter row, fold arrow, `uses:` link, `[Rebuild]`,
wheel). Risk: Verso HTML drift → parser tolerant, manifest is the source of truth; fallback shows cached
fragments only.

**B3 web window (GUI)**: `c/ideil_gui_web.m` (≈88 lines, ARC, `#ifdef __APPLE__`): `ideil_gui_web_open(url,
title, x, y, w, h)` (NSWindow beside the main window, 24-pt strip with `◀ ▶ ⟳` NSButtons bound to
`goBack:/goForward:/reload:` and a `Lean` button, `WKWebView`, `IdeilWebDelegate` pushing `nav\t<url>` /
`done\t<url>` / `jump\t<url>` / `closed` into a 16-slot ring; `lean:`/`ideil:` schemes cancelled and
pushed), `ideil_gui_web_load`, `ideil_gui_web_close` (orders out, keeps the object), `ideil_gui_web_poll →
Array String`, `ideil_gui_web_frame → [x y w h]`; lakefile target + `-framework WebKit`; `Info.plist`
`NSAppTransportSecurity/NSAllowsLocalNetworking`; PURITY row (text in the Plan B design). Lean:
`Backend.webOpen/webLoad/webClose/webPoll/webFrame` (defaults no-op; stub logs `web open <url>` etc. and
feeds `webPoll` from `webRef`), `Platform.web : Option WebOps`, `AppJob.webOpen/webLoad/webClose/openUrl`
(`/usr/bin/open <url>` via Rt.IO for both shells; C2's `Cmd.openUrl` routes here), `AppMsg.webEvent kind
url`, `State.web : WebState {open url frame?}`, `UIConfig.webFrame`; `Loop.readInput` polls web events;
idle wait 16 ms while the window is open; `blueprintOpenWeb` (serving → open; else `pendingOpen` + serve;
TUI message), `closeWebView`; `jump`/`nav ideil://…` → `RunBlueprint.jumpFromUrl` (anchor → node → first
decl → `gotoLean`); `closed` clears `web.open`; frame saved on close/quit; `mac-drive.sh webwindow`.
Tests: stub (`web open http://127.0.0.1:8123/`, a `jump` line moves the cursor to the fixture
declaration, `closed`, `web close`, `webFrame` round trip); `tests/gui/web_view_mouse.txt` (`menu Blueprint
Open in Web View` with the fake server); QA: load time with 16 ms vs 100 ms idle recorded, Cmd-W, frame
persists, graph page with network, `Lean` button jumps, WebKit XPC processes exit with the window. Fallback:
Open in Browser always works.

**B4 docs lookup**: `Ideil/UI/DocsUrl.lean` `docsBase`, `moduleOfPath root path` (`.lake/packages/mathlib/
Mathlib/A/B.lean` → `Mathlib/A/B`; batteries/aesop/plausible/proofwidgets/Qq; toolchain `src/lean/{Init,
Std,Lean,Lake}`; project-local → none), `docsUrl? root path fullName`, `fullNameOfSignature`; `NavKind.docs`
(tag 9) → definition + hover → `EngineUpdate.docs (id, loc?, name)`; `Ideil/UI/RunDocs.lean` `openDocs`
(GUI → `webOpen url "Documentation"`, TUI → `openUrl`; none → `No hosted docs for <name> (project-local)`);
Ctrl-Shift-D / Cmd-Shift-D (GUI), palette, Go menu, text context menu `Open Documentation` over an
identifier. Tests: unit 8 path cases + signature parsing + reducer; stub `web open https://…#Nat.add_comm`;
`tests/gui/open_docs_mouse.txt` (right-click → item); QA on `Chi4.lean` (Mathlib lemma anchor correct;
verify Init/Std/Lean anchors once and keep the table in one place).

**B5 work queue + sorry tracker**: `PanelTab | workQueue | sorries` (+ `scratch`; the first package to land
adds all three arms in every exhaustive match in `Panel.lean`), `AuditRow` lists via `setList`, labels
`Work Queue (N)` / `Sorries (N)`, Enter/click jumps, `[Refresh]`; `Blueprint.workQueueRows site` (nodes
with `statementStatus = ready` or `proofStatus ∈ {ready, incomplete}`, ready first; `○ statement … needs:
a, b` / `? proof …`; jump to the first located decl); `Project/Search.lean` `SorryHit {path line col
text}`, `sorryHits root` (`Tree.walk`, whole-word `sorry`, skip after `--`, inside `"…"` and `/- -/`),
`AppJob.scanSorries`, `AppMsg.sorriesScanned`; `Ideil/UI/Sorries.lean` `declBefore`, `mergeSorries root
disk docs` (open buffers win; `UIDeclStatuses` sorry decls), `sorryCount`; `State.sorries : SorryState
{rows scanned pending wanted}`; `blueprintWorkQueue` (site loaded → list, else read/build first; refreshed
after each blueprint build), `sorryTracker` (list + scan; re-scan on `[Refresh]`, F5 and every save via
`sorryKick`); status `? N sorries` (TUI after git, GUI `statusLeft` clickable → tracker). Tests: unit (rows
from the fixture manifest; `sorryHits` on a temp tree: comments/strings/block comments skipped,
`sorry_lemma` not matched; merge: buffer wins; `declBefore`; status; Enter; `[Refresh]` → job); pty
`89_sorry_tracker` (3 files, 4 sorries → `(4)`, jump, fix one + save → `(3)`), `90_work_queue` (fixture
`_out`); `tests/gui/work_queue_mouse.txt`, `tests/gui/sorry_tracker_mouse.txt`; QA count vs `grep -rw
sorry` minus comments on the Rokicki copy.

**B6 scratchpad**: engine field `Engine.evalScratch (text : String) : IO (Array Diagnostic)` (LAST field;
Embedded: elaborate the text in the current file's last command state (header state when empty), messages
→ diagnostics with scratch positions, `#eval` in-process (killable in the worker); Protocol `Req.evalScratch
| Resp.scratch`; Worker; Supervised; External `#[]`; `EngineMain --scratch TEXT FILE` prints `L:C severity:
message`; fixture `tests/engine/fixtures/scratch.lean` + `scratch.scratch.in` (`#eval two + two`, `#check
Nat.add_comm`, `#eval (1 : Nat) / 0`) + `.expected`, `run.sh` scratch section embedded == supervised);
`Ideil/UI/Scratch.lean` `ScratchState {input cursor history histIdx rows : Array ScratchRow {text kind
cmd|ok|err|info} pending? scroll}`, `PanelTab.scratch` (button row `[Run] [Clear] [History]`, output rows
oldest first with `›` and `✓`/`✗`, input line `λ> ` last with the cursor there); `Ideil/UI/RunScratch.lean`:
keys captured when the panel/scratch tab is focused (same pass-through set as the terminal): edit keys,
Enter → `navRequest (.scratch input)` (tag 10) → `EngineUpdate.scratch (id, diags)` → rows, Up/Down history,
Ctrl-L clear, Esc leaves; mouse: buttons, click on the input row focuses, click on an output row re-runs it,
`[History]` list rows fill the input; read-only/external → message; history persisted in
`~/.config/ideil/scratch` (`IDEIL_SCRATCH_HISTORY=path|off`, harness off, last 200; if W2 lands first, under
the session's `scratch` key); runaway `#eval` covered by the stuck-worker rule + goal timeout + Ctrl-R;
"file still elaborating, try again" when the command state is not ready. Tests: engine (run.sh section,
`ideil-engine-test` JSON round trip); unit (history, Up/Down, Enter → nav request, answer rows, Ctrl-L,
`[Run]`, file round trip); pty `91_scratchpad` (embedded on `ok.lean`: `#eval 2+2` → `✓ 4`, `#check` →
`Nat.add_comm`, Up, Ctrl-L); `tests/gui/scratchpad_mouse.txt`; QA: Mathlib term `#eval`, runaway stopped
by Ctrl-R.

Hot-spot additions for part B: `State.lean` one `-- B<n>` block per package (`State`/`EditorDoc`/
`EngineUpdate`/`AppJob`/`NavKind`/`NavAnswer` appended; `applyEngineUpdate` and `queueNavAnswers` one line
each); `Update.lean` (`.app m` chain `blueprintMsg/scratchMsg/sorriesMsg` before `appMsg`; `update` gains
`blueprintKick/sorryKick` after `comparatorKick`; `baseKey` blueprint line before the diff Esc line;
`dispatchKey` `scratchKey` after `termKey`; mouse chain `RunBlueprint.press` after `themeEditorMouse`);
`EngineBridge.lean` (`Shared` appended, `startNav` arms `docs`/`scratch`, poll 4c, `onBlueprint`);
`Protocol/Worker/Supervised/Types/EngineMain/run.sh` append-only (B6 only); `harness_py.py` default
`IDEIL_SCRATCH_HISTORY=off` + README recipe for the fake toolchain.

## Work packages

| # | Slot | Package | Needs | Acceptance (beyond common) |
|---|---|---|---|---|
| P1 | A | **Quick pick mouse + mouse-script infrastructure**: `PickGeo/rowAt/scrollBy`, `quickPickMouse` hook (rows, `×`, wheel, right-press menu, outside closes), bar-box right-press menu, hand pointer; `Script.menu` step, `*_mouse.txt` lint in gui-smoke, gui-drive `GUI_DRIVE_NOFILE/WORK`, harness `<C-Backslash>` and `open -`; `tests/gui/quickpick_mouse.txt` | — | unit geometry == drawn rows at 80×24 and 140×40; press row accepts; outside closes and places the cursor; stub `cursor-shape pointing-hand`; pty `78_quickpick_mouse`; lint FAILs a script with `key` |
| C1 | B | **Per-type languages**: `Lang`, `Scan`, six scanners, `Outline.symbols`, `HighlightCache` generalisation, `EditorDoc.lang`, `abbrevOn`, no engine for non-Lean (editable), status item + `Change Language Mode…` pick, tree dim rule, project-config notice, fixtures `tests/fixtures/lang/*` | P1 (pick mouse) | unit per scanner + outline + `ofPath`; pty `79_language_modes` (`.md`: `engine: -`, no worker; `\alpha` literal in `.toml`; config notice); `tests/gui/lang_mouse.txt` |
| W1 | A | **Welcome + Open Folder/File/Recent + workspace switch** (both shells; `c/ideil_gui_open.m`, cocoa trim, Info.plist folder type, menus, tree `Open as Workspace`, path prompt fallback, recent projects, `Workspace.find?` fix, Close Folder) | P1 | unit: no-arg state is a Welcome tab; folder with its own lakefile is its own root; switch rule (clean outside tab read-only, dirty stays); stub `pick folder` log; pty `80_welcome_tui`; `tests/gui/welcome_mouse.txt`; `bundle-app --test`, `mac-menu-check` (File menu updated), real: Finder double-click → Welcome, Open Folder panel → Rokicki copy tree |
| C3 | B | **Image viewer**: `Image.probe?`, `DocKind.image`, `Screen.images`, `c/ideil_gui_image.c`, toolbar/zoom/wheel, tree shows images, SVG message, fixtures `tests/fixtures/img/*` (script `scripts/gen-img-fixtures.py`) | — | unit probes; stub `image …` line resent only on change; pty `81_image_tab`; `tests/gui/image_mouse.txt` run by gui-smoke with a shot; purity PASS (gui.c ≤ 99) |
| W3 | A | **Palette MRU**: `Command.key`, `commandItems mru`, record at the two choke points, `~/.config/ideil/commands`, `Clear Recently Used`, `×` on MRU rows, palette right-press menu | P1 | unit keys unique, MRU first, `sa` ranks `save` first, menu records, keys do not; pty `82_palette_mru`; `tests/gui/palette_mru_mouse.txt`; existing palette tests unchanged |
| C2 | B | **Markdown preview + hover markdown**: `Markdown.lean`, `DocKind.markdown`, live preview, toolbar, folding, links, `Cmd.openUrl`, hover upgrade, fixtures `tests/fixtures/md/*` + expected dumps | C1 | unit dumps at widths 60/30; fold/links; preview flow + 300 ms refresh; hover shows `foo` without backticks; stub `deco hline`; pty `83_markdown_preview`; `tests/gui/markdown_mouse.txt` |
| W2 | A | **Session restore per project**: `Session.lean`, `Project/Session.lean`, kick/debounce, restore triggers, `Reopen Session Tabs`, `Close Folder` saves | W1 | unit round trip, `ofState` filters, debounce, quit-save ordering; pty `84_session_restore`; `scripts/gui-session-check.sh` two mouse-only runs; home-leak clean |
| C4 | B | **Split editor**: `EditorGroup`, `other?/activeGroup`, Layout split rects, draw via swapped state, join on last close, mouse focus/re-dispatch, border drag + config, tab drag-and-drop, F6, commands/keys/menus/tab menu, C2 `to the side` wiring | C2 (wiring only) | unit split/join/move/focus/layout invariants/dirty in other group blocks quit/resize hide-show; pty `85_split_editor`; stub `deco vline` + `resize-ew`; `tests/gui/split_mouse.txt`; all existing scenarios unchanged |
| W5 | A | **Theme page mouse**: wheel (list, hue, grid, fields), `◂ ▸` nudges, `[OK] [Cancel] [Default]`, title `✓ ✗`, slot action row, sample click → slot, hand pointer, compact box keeps flags | P1 | unit per control + `slotAtSample` table + `ofToken` exhaustive; stub lines; pty `86_theme_mouse` (SGR wheel/click); `tests/gui/theme_mouse.txt` (replaces f4_theme for mouse); ThemeEdT/F4Fixes/72 green |
| QA-1 | solo | **Manual QA pass 1: opening, palette, theme, viewers** (after P1, W1, W2, W3, W5, C1, C2, C3): real app from Finder (no args → Welcome), Open Folder panel on the Rokicki copy, Open Recent, Close Folder, folder drag on the Dock icon, launch with a folder/file; session restore across relaunches and two projects; palette MRU across relaunch; every theme-page control by mouse at 140×40 and 100×24; `.md/.toml/.json/.yml/.sh/.py` highlighting, status language item, no worker; Markdown preview of README and a blueprint README with links; images from the tree, zoom, SVG message; TUI equivalents incl. the path prompt by mouse; the infoview checklist (PLAN-3) stays mandatory; `docs/qa/round5/PASS-1.md`, BUGS `QA7-1xx` | the eight packages | findings; each bug reproducible |
| F-1 | solo | **Fix pass 1** | QA-1 | qa.sh PASS |
| B1 | A | **Blueprint build + serve + cancel**: `BuildKind`, `Run.child?/url/cancel`, `startWith`, `Workspace.blueprint?`, `Cmd.blueprint op`, bridge `onBlueprint` + poll mirror + quit cleanup, `BlueprintState`, commands, `Blueprint` menu + panel button row (B-common), status item, Build panel `[Cancel]` | W1 (workspace switch re-detects) | unit (`vbpArgs`, URL/progress parsing, `blueprint?`, reducer); pty `87_blueprint_build` with a fake toolchain (serve → `:8123`, stop, cancel → `cancelled`, no orphan python/lake); `tests/gui/blueprint_build_mouse.txt`; `mac-menu-check` lists `Blueprint` |
| B3 | B | **Web window** (GUI): `c/ideil_gui_web.m` ≤ 99 lines (NSWindow + `◀ ▶ ⟳ Lean` + WKWebView + event ring), `-framework WebKit`, ATS local networking, `Backend/Platform.web`, `AppJob.webOpen/webLoad/webClose/openUrl`, `AppMsg.webEvent`, `State.web`, `UIConfig.webFrame`, 16 ms idle while open, `blueprintOpenWeb/closeWebView`, Jump to Lean from `jump`/`ideil://` events | B1 (serve URL; `openUrl` arm serves C2 too) | stub `web open/close`, `jump` moves the cursor, frame round trip; purity PASS with the row; `bundle-app --test`; `tests/gui/web_view_mouse.txt` (fake server); real: site loads with math + graph, Cmd-W, frame persists, WebKit processes exit, load time recorded |
| B2 | A | **Blueprint reader tab** (both shells): `Project/Html.lean` (+ `texToUnicode`), `Project/Blueprint.lean` `readSite`, `UI/Blueprint.lean` (`BpNode/BpRow/BlueprintPage`, actions), `DocKind.blueprint`, TOC + chapter pages, boxes (`Deco.box` / `│`), folds, `Lean:`/`uses:` links, `gotoLean` via location or `Project.Search.findDecl`, F5 rebuild, find in page, fixture `_out` | B1 | unit Html + Blueprint + render; stub `deco box` + hand; pty `88_blueprint_reader` (fold, jump `Ln 3`, find, Esc); `tests/gui/blueprint_reader_mouse.txt`; no `Lean.*` under `Ideil/UI` |
| B4 | B | **Mathlib docs lookup**: `DocsUrl.lean` mapping, `NavKind.docs` (tag 9), `RunDocs`, Ctrl-Shift-D/Cmd-Shift-D, Go menu, context-menu item, web window (GUI) / browser (TUI) | B3 | unit 8 path cases + signature parsing; stub `web open https://…#Name`; `tests/gui/open_docs_mouse.txt`; QA anchors verified on Mathlib/Init/Std |
| B5 | A | **Work queue + sorry tracker**: `PanelTab.workQueue/sorries` (+ `scratch` arms), `Blueprint.workQueueRows`, `Project.Search.sorryHits` + `AppJob.scanSorries`, `Sorries.mergeSorries/declBefore`, `State.sorries`, `[Refresh]`, re-scan on save/F5, status `? N sorries` clickable | B2 (site reader) | unit rows/statuses/skips/merge; pty `89_sorry_tracker` (4 → 3 after a save), `90_work_queue`; `tests/gui/work_queue_mouse.txt`, `tests/gui/sorry_tracker_mouse.txt`; QA count vs `grep -rw sorry` |
| B6 | B | **Scratchpad**: `Engine.evalScratch` (field checklist: Types/Protocol/Worker/Supervised/External/EngineMain `--scratch` + fixture + run.sh section), `PanelTab.scratch`, `ScratchState`, `RunScratch` keys/mouse/history, `[Run] [Clear] [History]`, history file `IDEIL_SCRATCH_HISTORY`, not-ready/external messages | — | `scratch.scratch.expected` embedded == supervised; engine-unit JSON round trip; unit history/rows; pty `91_scratchpad` (`#eval 2+2` → `✓ 4`); `tests/gui/scratchpad_mouse.txt`; home-leak clean |
| QA-2 | solo | **Manual QA pass 2: blueprint, web, tools, split** (after B1–B6, C4): full blueprint build on the Rokicki copy from the menu (first build timing, cancel mid-build, serve, stop), reader tab on every chapter (folds, links to Lean, status glyphs vs `lake build`), web window (math typeset, graph with network, navigation back to Lean, Cmd-W), Open Documentation on Mathlib/core/project symbols, work queue vs the blueprint summary page, sorry tracker vs `grep -rn sorry`, scratchpad `#eval`/`#check`/runaway/timeout/history, split editor (drag tab, border, infoview follows, preview to the side), TUI equivalents (reader tab, browser hand-off); infoview checklist; `PASS-2.md`, `QA7-2xx` | B1–B6, C4 | findings |
| F-2 | solo | **Fix pass 2** | QA-2 | qa.sh PASS |
| M1 | A | **Dialogs, popups, find bar**: revived `Overlay.prompt` dialog with buttons (quit/close/overwrite/replace-all/delete), Key Reference `[×]`/wheel/outside, completion click/wheel, hover wheel + definition link, find bar buttons, drag-select auto-scroll, horizontal/Shift wheel | P1 | unit per dialog button; stub; pty `92_dialogs_mouse`; `tests/gui/dialogs_mouse.txt`; every former message-line confirmation keeps its keys |
| M2 | B | **Scrollbars, gutter, status, tabs, panel, tree**: GUI scrollbars (5 panes), gutter clicks, status items, tab wheel/middle/drag/`‹ ›`/menu, breadcrumbs file menu, panel single-click jumps + `+ ⟳`, tree New/Rename/Delete (+ commands), outline wheel/focus | M1 (dialogs for Delete) | unit per target; stub `deco boxFill` thumb; pty `93_mouse_targets`; `tests/gui/targets_mouse.txt`; real: scrollbar drag in the app |
| M3 | A | **Menus everywhere**: Lean/Git/Blueprint/Terminal menus, View/Edit additions, coverage unit test with exemption list, `≡` bar button → two-level context menu (both shells), status-bar right-press panel menu, `IDEIL_COMMAND_BAR` on by default in the TUI ≥ 100 cols (decision) | M1, M2, B1 (Blueprint menu) | U3Menus updated; `mac-menu-check` lists the new menus; coverage test green; pty `94_tui_menus` (right press on the bar → menu → command); `tests/gui/menus_mouse.txt` |
| QA-3 | solo | **Manual QA pass 3: mouse parity audit** (after M1–M3): a mouse-only walk through every feature of rounds 1–4 in the real app (no keyboard except typing text), the TUI with `IDEIL_COMMAND_BAR` default at 120 cols (mouse through the `≡` menu), the dialog buttons, scrollbars at 40×12 and 300×80, every status item, every gutter mark, tab drag, tree New/Rename/Delete with confirmations; the inventory table from planning re-run row by row with pass/fail; infoview checklist; `PASS-3.md`, `QA7-3xx` | M1–M3 | findings; every inventory row closed or filed |
| F-3 | solo | **Fix pass 3** | QA-3 | qa.sh PASS |
| Q | solo | **Final QA round** (both shells, whole product): 40+ scenarios across every round-4 feature, Rokicki end to end on the copy incl. the blueprint build + web view + work queue, a 20-min supervised soak with RSS incl. scratchpad use, every mouse-only script re-run by hand, `docs/qa/round5/FINDINGS.md`, QA7 table consolidated, infoview checklist | F-3 | findings |
| F | solo | **Final fix round** | Q | qa.sh PASS; BUGS rows updated |
| R | A | **Final regression + report**: qa.sh, engine (3 engines), gui tests (all `*_mouse.txt`), purity, mac-smoke, mathlib-check, `bundle-app --dmg --install`, `docs/NIGHT-REPORT-4.md` (feature table, key map, menus incl. the new ones, mouse-parity table, measurements incl. blueprint build time, web window load time, worker RSS, scratchpad latency, decisions to review, open bugs, next steps incl. the unchosen ideas), HANDOFF/MAC-APP/THEMES/QA-GUI updates, memory, delete the heartbeat cron, app reinstalled | F | report complete, pushed, app reinstalled |

Order per slot. **A**: P1 → W1 → W3 → W2 → W5 → [QA-1 → F-1, solo] → B1 → B2 → B5 → [QA-2 → F-2, solo]
→ M1 → M3 → [QA-3 → F-3 → Q → F → R, solo]. **B**: C1 → C3 → C2 → C4 → B3 → B4 → B6 → M2.
Cross-slot needs are explicit; when a slot would wait, the orchestrator pulls the next package whose
needs are met. Expected: two to three nights.

## Verification (end of round)

1. `bash scripts/qa.sh`, `bash tests/engine/run.sh` (embedded == supervised incl. the scratchpad fixture),
   `bash scripts/gui-smoke.sh` (every `*_mouse.txt`), `bash scripts/mac-smoke.sh`, `bash
   scripts/mac-menu-check.sh` (menus `Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal,
   Window`), `bash scripts/bundle-app.sh --dmg --install` all PASS.
2. In `/Applications/IDEIL.app` launched from Finder with nothing: the Welcome tab lists recent projects;
   File > Open Folder… picks the Rokicki copy; the tree, git marks and session come back; the command
   palette lists recently used commands first and every row is clickable; Blueprint > Build and Serve
   builds the blueprint with progress in the Build panel, Blueprint > Open shows the reader tab with
   chapters, theorem boxes with ✓/? status and links that jump to the Lean declaration, Blueprint > Open in
   Web View shows the typeset site with the dependency graph in a native window; Go > Open Documentation
   opens the Mathlib docs page for the symbol under the cursor; the Work Queue and Sorry Tracker panels
   list rows that jump; the Scratchpad evaluates `#eval 2+2` with history; `README.md` opens highlighted
   with a live Markdown preview, `lakefile.toml` as TOML with no engine, a PNG from the tree as an image
   with zoom; View > Split Editor Right shows two groups, a tab can be dragged across; the theme editor is
   fully driven by the mouse (wheel, OK/Cancel, nudges, clicking the sample); every dialog has buttons;
   scrollbars drag; every status item, gutter mark and tab responds to a click; nothing in the inventory
   is keyboard-only.
3. Terminal `ideil` at 120x40 in Terminal.app with no arguments: the Welcome tab, the path prompt by mouse,
   the `≡` menu reaching every command, the reader tab, the Markdown preview, the split editor, dialogs
   with clickable buttons.
4. Memory: 20-minute soak under `supervised` with scratchpad use stays under 400 MB in the parent; the web
   window's WebKit processes exit with the window; `--header-cycles 6` unchanged.
5. Language bar still ≥ 90 % Lean; `docs/PURITY.md` lists `c/ideil_gui_open.m`, `c/ideil_gui_image.c`,
   `c/ideil_gui_web.m`, each under 100 lines; `c/ideil_gui.c` and `c/ideil_gui_cocoa.m` under 100.
