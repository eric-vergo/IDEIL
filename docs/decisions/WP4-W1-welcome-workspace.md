# WP4-W1: Welcome tab, Open Folder / File / Recent, runtime workspace switch

## What

- **Welcome tab** (`DocKind.welcome`, `Ideil/UI/Welcome.lean`): `Row | title | blank | header |
  note | action c | project p | file p`, `rows`, `items` (buffer line i = item i, so
  Up/Down/PgUp/PgDn/`Ln N` move the selection: the ThemeEditor idiom), `doc`, `area`, `draw`
  (product line `IDEIL — an IDE for Lean, in Lean`, `Start` with `Open Folder…`, `Open File…`,
  `New File`, `Recent projects`, `Recent files`, a hint row; every recent row ends in ` ×`),
  `rowAt`, `onClose`, `clickable`; `State.refreshWelcome/openWelcome/forgetRecent/forgetProject`.
  The layout hides the infoview on it (tight messages in `toggleInfoview` and the bar glyph),
  breadcrumbs show `Welcome`, no cursor, hand pointer over rows and `×` (`IdeilGui.Loop.shapeAt`).
- **Reducer** (`Ideil/UI/RunWorkspace.lean`): `State.setWorkspace root` (rule below),
  `closeWorkspace`, `openFolderPick` / `openFilePick` (`.io (.pickPath kind startDir)`),
  `pathPrompt k` (the path prompt), `pathPicked k r`, `openRecentPick`, `welcomeActivate/
  welcomeKey/welcomeMouse` (take `Command.run` as an argument, like `menuMouse`),
  `workspacePickAccept?` (hook in `quickPickAccept`), `pathPickKey?` (Tab/Right, hook in
  `quickPickKeyPlain`), `pathKick` (after each key in a quick pick, next to `kickSymbols`),
  `workspaceMsg` (`.pathPicked`, `.projectRecorded`, the prompt's `.dirLoaded`; the tree still
  gets every listing), `acceptTypedPath`, `RunWorkspace.handle` (commands `openFolder`
  "File: Open Folder…", `openFileDialog` "File: Open File…", `openRecent` "File: Open Recent…",
  `showWelcome` "View: Welcome", `closeWorkspace` "File: Close Folder", `acceptPathPick`
  palette-hidden via `Command.hidden`).
- **Types**: `Ideil/UI/PickKind.lean` (`PickKind | folder | file`, `PickResult | picked |
  cancelled | unsupported`, below `AppMsg`, `State` and `QuickPick`); `AppJob.pickPath /
  recordProject / saveRecent / saveProjects`; `AppMsg.pathPicked / projectRecorded`;
  `PickAction.openFolder / descend / forgetRecent`; `QuickPickState.pathDir? / pathKind /
  pathEntries`; `MenuAction.openFolder` (tree folder rows: `Open as Workspace`);
  `EditorDoc.roByWorkspace`; `State.recentProjects`, `State.pathPickKind`.
- **Shells**: `Platform.pickPath` (default `.unsupported` → the prompt; the terminal);
  `Backend.pickPath` / `hasDialogs` (raylib: `IDEIL_GUI_NO_DIALOGS=1` → no dialogs; stub:
  `pickRef`, logs `pick folder <dir>` / `pick file <dir>`, no dialogs unless a test sets
  `hasDialogs := pure true`); `App.runCmd` arms (`pickPath` synchronous then
  `pathPicked`; `recordProject` writes `recentProjects`; `saveRecent` / `saveProjects`).
  `c/ideil_gui_open.m` (36 lines, ARC, `ideil_gui_pick_path` → `NSOpenPanel` inside
  `ideil_gui_on_main`), lakefile `ideil_gui_open_o`, `Raylib.rlPickPath`, PURITY row.
  `c/ideil_gui_cocoa.m` 98 → 82 lines: the prelaunch Open…/New…/Quit alert is gone, no document
  → the Lean main with no argument, a folder argument `chdir`s into the folder.
  `mac/Info.plist`: `public.folder` (Viewer, Alternate).
- **Project side** (`Ideil/Project/Tree.lean`): `writeList`, `writeRecent` (out of `addRecent`),
  `projectsFile` (`~/.config/ideil/projects`; `IDEIL_RECENT=off` disables, a path → its
  sibling `projects`, `recentDisabled` honoured, so the test mains need no new ref),
  `readProjects` (existing dirs, no temp paths, ≤ 20), `writeProjects` (temp paths left out),
  `addProject`, `rootOfDir`. `Workspace.find?` starts at the path itself when it is a
  directory. `FileTree.readOnlyUnder` (`EngineBridge.readOnlyTarget` delegates).
- **Launch**: `Launch.splitArgs` (first existing directory → root, the rest files);
  `Launch.chooseEngine` short-circuits on no paths (no guard on `""`); both mains accept no
  arguments; `initialState … (root? := none)`: `rootOfDir` for a folder, no paths → the Welcome
  tab and the root = cwd unless `/` (then `""`: no tree), the sidebar shown when there is a
  root; `recentProjects ← readProjects`, a non-temp root recorded with `addProject`.
  `App.run` / `IdeilGui.run` take `root?`.
- **Menus**: File `New File, Open File…, Open Folder…, Open Recent…, Close Folder, —, Save, …`
  (`Open…` = Go to File… left File; Go keeps it), View `… Color Theme Editor, Welcome`.
  `LeanTests/MacMenuBar.lean` pins the File list.
- **Tests**: `LeanTests/WelcomeTab.lean` (50 checks), `tests/scenarios/80_welcome_tui.txt`,
  `tests/gui/welcome_mouse.txt` (mouse-only, in `scripts/gui-smoke.sh`), cells pinned by
  `W1Welcome.ScriptCells` (the script replayed on the pure state).

## Workspace switch rule (`setWorkspace`)

Tree re-rooted (`FileTree.ofRoot`), scan reset (rescans on demand), sidebar shown; text tabs
with a path: outside the root (`readOnlyUnder`, `.lake` included) a clean tab becomes read-only
with `roByWorkspace`, a modified one keeps writing with `roByWorkspace` (`markSaved` re-applies
the rule, so it turns read-only once saved); a tab with `roByWorkspace` inside the new root is
writable again; P7's read-only definition targets (`readOnly && !roByWorkspace`) never flip.
Git state reset (`root?`, marks, branch, pending ids dropped, `want`). `recentProjects` gets the
root first; commands `#[.io (.recordProject root), .docSwitched, .redraw]`; message
`Workspace: <name>  (N tab(s) outside it … read-only; M modified one(s) … editable until saved)`.
The bar box shows `file — <root name>` by itself.

**W2 hook point**: `RunWorkspace.setWorkspace` ends with
`-- W2 hook: .io (.loadSession root) goes here`; every folder path (dialog, prompt, Welcome /
Open Recent project rows, `Open as Workspace`) goes through it. `closeWorkspace` is where
"Close Folder saves the session first" belongs. Launch with a folder: `initialState`'s `root`.

## Deviations

1. **The active Welcome tab gives its place to the document opened from it** (`openDoc`):
   "closes the welcome tab when a file tab opens" without tracking async opens; New File, a
   recent file, the tree, Open File all replace it in place. Opened elsewhere (Welcome inactive)
   it stays.
2. **Rows**: `Row` has a `note` constructor (the "No recent …" and hint rows). `rowAt` returns
   the item index (`Option Nat`); the `×` is `Welcome.onClose`.
3. **Path prompt**: `[Open this folder]` and `..` are shown only while no name is typed after the
   last `/` (so Enter on a typed prefix takes the first matching entry); Enter / a press on a
   folder row descends (it does not accept). Enter with no row accepts the typed path
   (`acceptPathPick`, kind from `State.pathPickKind`). Typing a new directory part re-lists it
   (`pathKick`). `PickAction.descend` and `.forgetRecent` were added (P1's suggestion).
4. **Folder picks are used as chosen** (`pathPicked .folder (.picked p)` → `setWorkspace p`);
   only a launch folder argument goes through `rootOfDir` (a subfolder of a project roots at
   the project, as the plan says).
5. **NSOpenPanel for files accepts any type** (no `.lean` content-type restriction:
   `allowedContentTypes` would hide Markdown/TOML/images that the round-4 viewers open;
   `allowsOtherFileTypes` has no effect on an open panel).
6. **A directory argument is a workspace now**: `QA1-14` and `QA2-02` scenarios expected
   "Cannot open … directory"; they now expect the Welcome tab (QA2-02 still checks
   `engine: off` and no `lake setup-file failed`).
7. `tests/pty/harness_py.py` `type` substitutes `$TMP` (path prompts); `scripts/gui-drive.sh`
   gained `GUI_DRIVE_CWD` (the Welcome script needs a deterministic working directory) and
   runs the binary by absolute path; gui-smoke builds the script's work dir (`start/`,
   `proj/A.lean`) and runs it with `IDEIL_CHROME=on IDEIL_ENGINE=off`.
8. `recordProject` writes `sh.st.recentProjects` (the reducer already pushed the root), not
   `addProject` on a re-read list.

## Open issues

- Opening a file from Open File… while no folder is open keeps the root empty (W2 decides
  whether a file inside a known project sets the workspace).
- With no root the sidebar is empty (no "Open Folder" button there; the Welcome tab, the menu
  and the palette are the controls).
- After `Open Folder…` the native panel can still show the macOS privacy prompt for protected
  folders (`~/Documents`); not answered by agents (QA6-102).
