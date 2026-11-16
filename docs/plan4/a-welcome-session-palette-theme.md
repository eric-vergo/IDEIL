<!-- Round 4 design notes, written by the planning agents on 2026-10-27; PLAN-4.md is the contract and wins where they differ. -->

I have what I need. Below is the plan for round 4 part A, built from the facts in the brief and verified against the code I read (`Ideil/UI/App.lean`, `Update.lean`, `Reduce.lean`, `RunBounds.lean`, `QuickPick.lean`, `Fuzzy.lean`, `ThemeEditor.lean`, `ColorPicker.lean`, `RunTree.lean`, `Commands.lean`, `State.lean`, `View.lean`, `IdeilGui/{Main,Loop,Menu,Script,Backend,Stub}.lean`, `c/ideil_gui_cocoa.m`, `c/ideil_gui_menu.m`, `c/ideil_gui_main.c`, `lakefile.lean`, `mac/Info.plist`, `tests/pty/harness_py.py`, `scripts/gui-drive.sh`, `scripts/gui-smoke.sh`, `LeanTests/Gui.lean`).

# IDEIL round 4, part A: work packages W1–W5

## Cross-package conventions (apply to all five)

**Hot-spot append rules** (PLAN-3 "Hot spots", unchanged): `Ideil/UI/State.lean` append-only blocks (new `AppJob` constructors at the end of the inductive, new `State`/`EditorDoc` fields at the end of the structure, all defaulted); `Ideil/UI/AppMsg.lean` append constructors; `Ideil/UI/Commands.lean` one block per package (constructors at the end of `Command`, the same names appended to `Command.all`, `title` arms at the end); `Ideil/UI/Update.lean` one hook line per package at a named position; `Ideil/UI/View.lean` one dispatch line per package (`drawEditor`, cursor rule, `decorations`); `Ideil/UI/Run.lean` one handler line; `Ideil/UI/App.lean` job arms inserted before `| .io _ => pure ()`; `IdeilGui/Loop.lean:shapeAt` one line per package; `IdeilGui/Backend.lean` defaulted fields only; `tests/pty/harness_py.py` env defaults block (lines 126–147); `scripts/gui-drive.sh:38` env line; test mains `LeanTests/Gui.lean:45-47` and `LeanTests/Unit.lean:3351-3353` get one `disabled.set true` per new home file.

**Purity**: UI core stays free of `Lean.*`, `IO.FS`, `IO.Process`; all new file IO goes in `Ideil/Project/*.lean` over `Ideil.Rt.IO` (pattern: `Ideil/Project/Config.lean`: `pathFor env home`, `initialize disabled`, `load`, `save`). Every new `~/.config/ideil/*` file gets an env override, a `disabled` ref, a `scripts/home-leak-check.sh` run (already generic: throwaway HOME) and the harness default `off`.

**Per package**: a decision file `docs/decisions/WP4-W<n>-*.md`, a status file, tests in a new per-package file `LeanTests/W<n>*.lean` registered in the `GuiFeatures` lib roots (`lakefile.lean:213`) and imported from `LeanTests/Gui.lean` (U9's pattern), plus pure checks in `LeanTests/Unit.lean` only where the file's existing section is touched.

**Scenario numbers**: 78–82 proposed; `ls tests/scenarios` before creating (77 is the highest today).

**Slot order / dependencies**: W3 → W4 → W5 (one slot: W5 needs W4 for the Color Theme pick's mouse); W1 → W2 (other slot: W2 restores on the folder/recent-project paths W1 creates). W1 should land before W2 and before the final QA pass; W3 is independent of everything.

---

## W1. Welcome tab + Open Folder/File + workspace switch (both shells) — size **L**

### Interface contract

`Ideil/UI/Diff.lean` (append constructor):
```lean
inductive DocKind | text | diff (d : DiffData) | themeEditor | welcome
```
Exhaustive-match fallout to fix: `State.layout` (`State.lean:633`: hide the infoview for `.welcome` like `.themeEditor`), `RunCore.toggleInfoview` and `RunCore.commandBarMouse` `.infoview` tight messages ("The infoview is hidden on the Welcome tab"), `View.drawEditor` (`View.lean:473`), the cursor rule (`View.lean:994`), `RunDisk.decide` (already ignores non-text kinds; verify).

New pure file `Ideil/UI/Welcome.lean` (imports `Ideil.UI.RunTree`, nothing above):
```lean
namespace Ideil.UI.Welcome
inductive Row | title | blank | header (t : String) | action (c : Command) | project (p : FilePath) | file (p : FilePath)
def rows (s : State) : Array Row            -- title, blank, actions, "Recent projects", s.recentProjects, "Recent files", s.recent
def items (s : State) : Array Row            -- the selectable rows (action/project/file), in order; buffer line i = items[i]
def doc (s : State) : EditorDoc              -- { buf := Buffer.ofLines (items.map label), doc := { path := "<Welcome>", displayName := "Welcome" }, readOnly := true, kind := .welcome, gitHunks := some #[] }
def area (l : Layout) : Rect                 -- = ThemeEditor.area l (gutter + text)
def rowAt (s : State) (l : Layout) (row : Nat) : Option Nat   -- selectable item index under a screen row
def draw (scr : Screen) (s : State) (l : Layout) : Screen
def clickable (s : State) (col row : Nat) : Bool
end Welcome
namespace Ideil.UI.State
def openWelcome : State → State × Array Cmd           -- push or switch to the tab (ThemeEditor.openThemeEditor pattern)
def refreshWelcome : State → State                    -- rebuild the buffer when recent lists change
def welcomeActivate (i : Nat) : State → State × Array Cmd   -- action → Command.run; project → setWorkspace; file → openPath; closes the welcome tab when a file tab opens
def welcomeKey (k : Key) (m : Mods) : State → Option (State × Array Cmd)     -- Enter activates, Esc closes (when another tab exists)
def welcomeMouse (m : Mouse) : State → Option (State × Array Cmd)           -- left press on an item row selects+activates; wheel scrolls (scrollLine)
```
`Welcome.draw` uses `th.header` for headers, `{ th.accent with bold }` for actions, `th.dim` for the path detail, `th.popupSel` for the selected row (selection = `s.buf.cur.line`, exactly the ThemeEditor idiom so Up/Down/PgUp/PgDn/`Ln N` work for free). Product line: `IDEIL — an IDE for Lean, in Lean` (no `Ideil.version` import in the UI core; optional `State.version : String := ""` set by the mains if the version is wanted).

New pure file `Ideil/UI/RunWorkspace.lean`:
```lean
namespace Ideil.UI
inductive PickKind | folder | file deriving Repr, BEq, Inhabited          -- in State.lean (AppJob needs it), or AppMsg.lean
inductive PickResult | picked (p : FilePath) | cancelled | unsupported      -- AppMsg.lean
namespace State
def setWorkspace (root : FilePath) : State → State × Array Cmd
def openFolderPick : State → State × Array Cmd      -- (s, #[.io (.pickPath .folder startDir)])
def openFilePick : State → State × Array Cmd        -- (s, #[.io (.pickPath .file startDir)])
def pathPrompt (k : PickKind) : State → State × Array Cmd   -- TUI / fallback: QuickPick input with directory completion
def openRecentPick : State → State × Array Cmd      -- quick pick: projects (detail "project") then files (detail "recent")
def pathPicked (k : PickKind) (r : PickResult) : State → State × Array Cmd
end State
def RunWorkspace.handle : Command → State → Option (State × Array Cmd)   -- openFolder | openFileDialog | openRecent | showWelcome
```
`State.lean` appends: `recentProjects : Array FilePath := #[]`, `pathPick? : Option (PickKind × FilePath × Array (String × Bool)) := none` (the directory whose listing the prompt shows), `EditorDoc.roByWorkspace : Bool := false`.
`AppJob` appends: `pickPath (kind : PickKind) (startDir : FilePath)`, `recordProject (root : FilePath)`.
`AppMsg` appends: `pathPicked (kind : PickKind) (r : PickResult)`, `projectRecorded (ok : Bool)`.
`PickAction` (`QuickPick.lean:46`) append: `openFolder (p : FilePath)`; `QuickPickState` append: `pathDir? : Option FilePath := none` (input prompt with completion).
`Commands.lean` append: `openFolder` ("File: Open Folder…"), `openFileDialog` ("File: Open File…"), `openRecent` ("File: Open Recent…"), `showWelcome` ("Help: Welcome").
`Platform` (`App.lean:79`) append: `pickPath : PickKind → FilePath → IO PickResult := fun _ _ => pure .unsupported`.
`Backend` (`IdeilGui/Backend.lean`) append: `pickPath : (folder : Bool) → (startDir : String) → IO (Option String) := fun _ _ => pure none` plus `hasDialogs : IO Bool := pure false`; `IdeilGui.platformOf` maps them (`none` with `hasDialogs = true` → `.cancelled`, `hasDialogs = false` → `.unsupported`). Raylib backend returns `hasDialogs := (← IO.getEnv "IDEIL_GUI_NO_DIALOGS") != some "1"` so scripted runs get the prompt fallback. Stub: `pickRef : IO.Ref (Option String)`, logs `pick folder <dir>`.

`Ideil/Project/Tree.lean` append (mirrors `recentFile`/`readRecent`/`pushRecent`/`addRecent`, lines 73–126):
```lean
def projectsFile : IO (Option FilePath)        -- IDEIL_RECENT governs it too (off / path's sibling "projects"); default ~/.config/ideil/projects; recentDisabled honoured
def readProjects : IO (Array FilePath)         -- existing directories only, no temp paths (isTempPath), ≤ recentMax
def addProject (xs : Array FilePath) (p : FilePath) : IO (Array FilePath)
def rootOfDir (d : FilePath) : IO FilePath     -- Workspace.find? d → root, else d (absolute, normPath)
```
`Ideil/Project/Workspace.lean:102` fix: `go (if (← abs.isDir) then abs else abs.parent.getD (← IO.currentDir)) 64` (a folder with its own lakefile is its own root). `Ideil/UI/FileTree.lean` append `readOnlyUnder (root p : FilePath) : Bool` = the pure body of `EngineBridge.readOnlyTarget` (`EngineBridge.lean:850`), which then calls it (one implementation).
`Ideil/UI/Launch.lean` append `splitArgs : List String → IO (Option FilePath × List String)` (first existing directory → the root; the rest → files) and `chooseEngine` returns `(requested, "")` for an empty path list (today `guardEngine requested ""` is never reached: verify it is harmless, else short-circuit).

`c/ideil_gui_open.m` **new, ≈ 45 lines**: `LEAN_EXPORT lean_obj_res ideil_gui_pick_path(uint8_t folder, b_lean_obj_arg start_dir, lean_obj_arg w)` → a Lean `String` (`""` = cancelled). Inside `ideil_gui_on_main(^{ @autoreleasepool { NSOpenPanel … canChooseDirectories = folder, canChooseFiles = !folder, allowedContentTypes = @[UTType lean] when !folder, directoryURL from start_dir, [p runModal] } })`. Same flags as `ideil_gui_menu_o` (`-fobjc-arc`, lean include); new lakefile target `ideil_gui_open_o` added to `moreLinkObjs` (`lakefile.lean:189`); `UniformTypeIdentifiers` is already linked. PURITY ledger: one row in "Objective-C shims" plus the C-files table. Raylib.lean: `@[extern "ideil_gui_pick_path"] opaque rlPickPath (folder : Bool) (dir : @& String) : IO String`.

`c/ideil_gui_cocoa.m` (98 lines) **net −10 lines → ≈ 88**: delete `ask` (lines 60–74) and the `performSelector … afterDelay:0.3` (line 52); `applicationDidFinishLaunching:` becomes `activate; if (!g_files) [self done:@[]];` (no document → run the Lean `main` with no args → Welcome). `openFiles:` keeps `files.firstObject`; the chdir (line 91) becomes `chdir(isDir ? file : parent)` using `[NSFileManager.defaultManager fileExistsAtPath:isDirectory:]` (+2 lines). The `noToolchain` alert stays (the only prelaunch dialog left). The `UniformTypeIdentifiers` import can go from this file.

`mac/Info.plist`: add a second `CFBundleDocumentTypes` dict `{ CFBundleTypeName = Folder; CFBundleTypeRole = Viewer; LSHandlerRank = Alternate; LSItemContentTypes = [public.folder] }` so `open -a IDEIL.app <dir>` and Finder drag-to-Dock deliver the folder through `application:openFiles:`.

`IdeilGui/Menu.lean` File menu: `New File`, `Open File…` (.openFileDialog), `Open Folder…` (.openFolder), `Open Recent…` (.openRecent), sep, `Save`, … ; Go keeps `Go to File…` (.quickOpen). **Decision (deviation from "Open Recent submenu")**: `Open Recent…` is a plain item opening a quick pick, not a native submenu: the encoding `menu\ttitle\tkeyspec\tid` has no submenu form, `c/ideil_gui_menu.m` is at 98 lines, and a native submenu would have to be rebuilt on every recent change while `buildMenu` runs once. `LeanTests/MacMenuBar.lean` pins the File menu: update its expected list.

`Main.lean:parseArgs` and `IdeilGui/Main.lean:30`: `[] => some (flags, [])` (no usage exit); both mains call `Launch.splitArgs`; `initialState` gets `(root? : Option FilePath)`: `root ← match root? with | some d => Tree.rootOfDir d | none => if paths.isEmpty then (if cwd == "/" then "" else cwd) else Tree.rootFor paths[0]?` (Finder launches have cwd `/`: no tree until a folder is opened); `docs := #[Welcome.doc …]` when `paths.isEmpty`; `recentProjects ← Tree.readProjects`; the root is recorded with `addProject` when non-empty and not a temp path.

### Workspace switch rule (`State.setWorkspace root`)
1. `tree := FileTree.ofRoot root s.tree.cwd`; `scan := none, scanPending := false, scanTruncated := false` (quick open rescans on demand via `requestScan`); `treeKick` (already in `update`) lists the new root.
2. Tabs: for every `kind == .text`, non-untitled, non-dirty tab: `readOnly := FileTree.readOnlyUnder root (absPath path)`, `roByWorkspace := readOnly`; a tab previously made read-only by a switch (`roByWorkspace`) and now inside the root becomes writable again; definition-target tabs opened read-only by P7 (`roByWorkspace = false`) never flip. **Dirty tabs outside the root stay writable** (edits must not be lost); the message says `Workspace: <name>  (N tabs outside it are read-only; M modified ones stay editable until saved)`. `markSaved` re-applies the rule to that tab.
3. `git := { s.git with root? := none, branch := "", marks := #[], dirs := #[], want := true }` (verify the field `gitKick` keys on at `RunGit.lean:37-53`).
4. `recentProjects := Tree.pushRecent s.recentProjects root`; `refreshWelcome` if a welcome tab exists.
5. Commands: `#[.io (.recordProject root), .docSwitched, .redraw]`. The engine needs nothing else: `EngineBridge.switchOp` (`EngineBridge.lean:447`) keys on `Project.find? path` of the *active file*, so the per-tab search path is unchanged; tabs that became read-only are `noEngineFor` → no engine on switch. Setup cache (`Project.invalidate`) is per (root, file): untouched.
6. Terminal: the running shell keeps its cwd (new shells use `termCwd` → new root). Search tab: hits keep their absolute paths; a new search uses the new root (`RunSearch.lean:36`).
7. The command bar box redraws `file — <root name>` by itself (`View.drawCommandBar` reads `s.tree.root.fileName`).
8. W2 hook: `setWorkspace` also emits `.io (.loadSession root)`.

### TUI / fallback path prompt
`State.pathPrompt k`: `openQuickPick (.input "Open folder (Tab completes, Enter opens, Esc cancels)" (fun _ => some .acceptPathPick))` with `pathDir? := some startDir`, query := startDir ++ "/", and `#[.io (.listDir startDir)]`. Items (set in `State.appMsg`'s `.dirLoaded` arm when `dirLoaded p` matches `pathDir?`): the entries (dirs `name/`, files only for `.file`), filtered by the basename typed (`Fuzzy.rank`). Keys added to `quickPickKeyPlain` for this mode only: `Tab`/`Right` completes the selected entry into the query (and re-lists when it is a directory), `Enter` with an entry selected accepts that entry, else the typed path. `acceptPathPick` is a new `Command` (palette-hidden: add `Command.hidden : Command → Bool` and filter in `commandItems`, like `guiOnly`) whose handler reads `s.pickAccepted?` (P7 rename idiom, `Update.lean:65`) and ends in `pathPicked k (.picked p)`.

### Steps
1. `Workspace.find?` fix + unit test. `FileTree.readOnlyUnder` + `EngineBridge.readOnlyTarget` delegating.
2. `DocKind.welcome`, `Welcome.lean` (rows/doc/draw/key/mouse/clickable), hooks: `Update.commandKey` after `themeEditorKey`; `Update.updateCore` mouse after `themeEditorMouse`; `View.drawEditor`; `shapeAt`; `layout`.
3. `Tree.projectsFile/readProjects/addProject/rootOfDir`; `State.recentProjects`; `initialState` changes; both mains' `parseArgs` and `splitArgs`.
4. `setWorkspace` + `RunWorkspace.handle` + Commands + `Run.handlers` line + `PickAction.openFolder` arm in `quickPickAccept`.
5. `Platform.pickPath`, `AppJob.pickPath` arm in `App.runCmd` (synchronous: `pf.pickPath` then `pushEvent (.app (.pathPicked k r))`), `AppJob.recordProject` arm (`Tree.addProject`, answer `projectRecorded`), `pathPicked` reducer (`.unsupported` → `pathPrompt`).
6. Path prompt mode (`pathDir?`, `.dirLoaded` hook, Tab completion, `acceptPathPick`).
7. `c/ideil_gui_open.m`, lakefile target, `Raylib.backend.pickPath/hasDialogs`, `IDEIL_GUI_NO_DIALOGS`, PURITY rows.
8. `c/ideil_gui_cocoa.m` trim, `Info.plist` folder type, `bundle-app.sh --test` run.
9. Menu entries + U3Menus update; `gui-drive.sh` env gets `IDEIL_GUI_NO_DIALOGS=1`.
10. Docs: decision file, `docs/MAC-APP.md` (launch flow), `docs/QA-GUI.md` (dialog-free scripting).

### Tests
- Unit (`LeanTests/WelcomeTab.lean`, pure + stub): `Workspace.find?` on a temp dir containing a lakefile returns that dir (regression); `initialState #[]` gives one `.welcome` tab, read-only, items = 3 actions (no recents); Down ×2 + Enter runs `newFile` (a tab opens, welcome closes); a `project` row Enter → `tree.root` changes, `cmds` contain `.io (.recordProject _)` and `.docSwitched`; `setWorkspace` makes a clean outside tab read-only and leaves a dirty one writable; `markSaved` flips it; the bar box text ends in the new root name (`render`, `l.barBox` row); `pathPicked .folder .unsupported` opens the input prompt; `.dirLoaded` fills its items; Tab completes `Ma` → `Mathlib/`; Enter → `tree.root`. Stub: a hand over a welcome row (`cursor-shape pointing-hand`), a press on the `Open Folder…` row logs `pick folder` (stub `hasDialogs := true`), `pickRef := some "/tmp/x"` → `tree.root == /tmp/x`; `Menu.encode` has `Open Folder…`.
- Pty scenario `78_welcome_tui.txt`: `open` with **no path** (harness `do_open` needs an empty-path form: `open - 100x30` → `App([])`; one harness change, `tests/pty/harness_py.py:497`), `expect Welcome`, `expect Open Folder`, `key Down Down Enter` (New File) → `expect untitled-1.lean`; second scenario part: palette `File: Open Folder…` → prompt, type `$TMP/proj<Tab><Enter>` → `expect proj` in the bar/tree; `ideil $TMP/proj` (folder arg) → `expect proj` tree and `Welcome`.
- GUI script `tests/gui/welcome.txt` (gui-drive with no file: today it creates `scratch.lean`; add `GUI_DRIVE_NOFILE=1`): shot of the welcome page, `mouse press` on `New File` row, shot.
- Real-input QA (`mac-drive.sh`): `open -n IDEIL.app` → window with Welcome (no alert); `File > Open Folder…` → real NSOpenPanel → pick Rokicki → tree, bar box, git marks, `Open Recent…` lists it; `open -a IDEIL.app ~/Documents/GitHub/Rokicki-s-Constant` opens with that root; Finder drag of a folder onto the Dock icon; TUI `ideil` with no args in a project dir shows Welcome with the tree.
### Acceptance
`lake build --wfail`, `ideil-test`, `ideil-gui-test`, `purity-check.sh` (all `.m` < 100 lines, ledger rows), pty suite, `bundle-app.sh --test`, `mac-menu-check.sh` (menu list updated), `home-leak-check.sh` (projects file never written by tests), the four scenarios/scripts above green.
### Risks
`runModal` inside `ideil_gui_on_main` while GLFW owns the event loop (same pattern as native-file-dialog libraries on GLFW; the Lean thread blocks in `on_main` so no frames are drawn, which is the intended modal behaviour; verify the window repaints after the panel closes, and that a Cmd-key during the panel does not leak into the ring). `Launch.chooseEngine` with no paths. `EngineBridge.new cfg ""` with `path := ""` before any tab (`onOpen` sees the read-only welcome → `noEngine`). Finder launch cwd `/`. Many exhaustive matches on `DocKind`. U3Menus layout pin.

---

## W2. Session restore per project — size **M** (needs W1)

### Interface contract
New pure `Ideil/UI/Session.lean`:
```lean
structure SessionTab where path : String; line col : Nat := 0; scrollLine : Nat := 0
structure Session where
  version : Nat := 1; root : String; tabs : Array SessionTab := #[]; active : Nat := 0
  sidebar infoview : Option Bool := none; sidebarWidth : Nat := 28; infoWidth : Nat := 40
  panelRows : Option Nat := none; panelVisible : Bool := false; panelTab : String := ""
def Session.toLines / toText / ofLines / ofText       -- UIConfig's `key = value` grammar; tabs as `tab = <path>\t<line>\t<col>\t<scroll>`; unknown keys skipped
def Session.ofState (s : State) : Option Session      -- none when root empty; only kind == .text, non-untitled, loadError-free tabs (dirty ones by path: content comes from disk)
def State.applySession (sess : Session) (keepActive : Bool) : State × Array Cmd   -- layout prefs, then `.openFile p (goto := some ⟨line,col⟩)` per tab (missing ones already filtered by the shell), active tab last
def State.sessionKick (quitting : Bool) : State × Array Cmd                          -- configKick clone over `sessionPending? : Option (Session × Nat)`
```
New IO `Ideil/Project/Session.lean`: `dirFor env home` (`IDEIL_SESSION=path|off`, default `~/.config/ideil/sessions`), `initialize disabled`, `fileFor root : IO (Option FilePath)` = dir / `Nat.toDigits 16 root.toString.hash.toNat` (String.hash is UInt64), `load root : IO (Option Session)`, `save sess : IO (Bool × String)`, `prune sess : IO (Session × Nat)` (drops tabs whose file is missing, returns the count).
`State` appends: `sessionOn : Bool := false`, `sessionSaved : Option Session := none`, `sessionPending? : Option (Session × Nat) := none`.
`AppJob` appends: `loadSession (root : FilePath)`, `saveSession (sess : Session)`. `AppMsg` appends: `sessionLoaded (root : FilePath) (sess? : Option Session) (missing : Nat)`, `sessionSaved (ok : Bool) (path : String)`.

**Decision: per project vs global.** Per project (session): open tabs, cursors, scroll, active tab, sidebar/infoview on-off and widths, panel rows/visibility/tab. Global (`UIConfig`, unchanged): the same layout fields as today's fallback when no session exists for the root, plus theme (theme.conf) and the command MRU. Precedence on open: session over config. `configKick` keeps saving the global copy (last layout wins globally), so a fresh project starts from the last used layout.

**Restore triggers**: (a) `initialState`: root non-empty → `Session.load` → `prune` → the session's tabs are opened in order, then the files given on the command line (if not already among them); the **given file is active** (user decision); missing files → one message `Session: N files no longer exist, skipped` (combined with the open message). (b) runtime `setWorkspace` (W1) → `.io (.loadSession root)` → `sessionLoaded` → `applySession` with `keepActive := false`; the welcome tab closes when the session opens tabs. (c) `AppMsg.pathPicked .file` of a file inside a known project with no root yet (welcome from Finder): `setWorkspace (rootOfDir file.parent)` first (the shell computes the root in the `pickPath` arm: `Tree.rootFor (some p)`), then the file opens active. Untitled/dirty buffers are never restored (recovery copies exist); dirty-by-path tabs restore from disk.
**Save triggers**: `sessionKick` after `configKick` in `State.update` (2 s debounce on a changed `Session.ofState`; immediate when the events carry `.quit`, inserted before it like `configKick`), and the `saveSession` arm in `App.runCmd` writes **synchronously** (as `saveConfig` does, `App.lean:~335`) so the save before `.quit` lands.

### Steps
1. `Session.lean` pure + round-trip unit tests.
2. `Project/Session.lean` IO + `disabled` set in both test mains; harness/gui-drive/bundle-app/mac-menu-check env `IDEIL_SESSION=off`.
3. State fields, `sessionKick` in `update`, job arms in `App.runCmd`, `AppMsg` arms in `updateCore` (`sessionLoaded` → `applySession`; `sessionSaved` quiet unless failed).
4. `initialState` restore path; W1's `setWorkspace`/`pathPicked` hooks.
5. Decision file; `docs/HANDOFF.md` env table (`IDEIL_SESSION`).

### Tests
Unit: `Session.ofText (toText s) == s`; `ofState` skips untitled/diff/theme/welcome tabs and keeps a dirty path tab; `applySession` emits one `.openFile` per tab with `goto`, sets prefs, picks the active tab; `sessionKick` debounce (changed → pending → after 2000 ms one `.io (.saveSession _)`; quit → immediate and before `.quit`). IO (ideil-test, temp HOME via `IDEIL_SESSION=<tmp>`): `save` then `load` round trip; `fileFor` stable for the same root; `prune` drops a deleted file and counts it. Pty `79_session_restore.txt`: `env IDEIL_SESSION=$TMP/sessions`, `open $TMP/proj/A.lean 100x30`, open `B.lean` via Ctrl-P, move cursor to line 3, `key C-q` (clean), reopen `open $TMP/proj/A.lean` → `expect B.lean` tab and `Ln 3` on B when switched; delete B, reopen → `expect no longer exist, skipped`. Stub: `IdeilGui.run` on a folder with a session restores two tabs (title shows the active one). Real-input QA: Rokicki open two files, drag the infoview border, quit; relaunch via Open Recent → same tabs, widths; launch a different project → its own layout.
### Acceptance
Common gate + scenario 79 + `home-leak-check` (no `sessions/` under a throwaway HOME) + no change to any existing scenario (harness default off).
### Risks
Ordering of `.openFile` commands versus `.docSwitched` to the engine (one `onDocSwitched` per open: acceptable; or set `active` after all opens and emit one `.docSwitched`); `openFile`'s `goto` path records nav history (`App.lean:~262`: `goto.isNone → recordNav`), restored tabs should not pollute Back (pass `goto` always, which skips the record). Hash collisions are irrelevant (same root string → same file).

---

## W3. Recently used commands in the palette — size **S**

### Interface contract
`Commands.lean` append:
```lean
def Command.key (c : Command) : String := ((repr c).pretty.splitOn ".").getLast!   -- "save", "openThemeEditor"
def Command.ofKey? (k : String) : Option Command := Command.all.find? (·.key == k)
| clearCommandMru   -- "Palette: Clear Recently Used"
```
(`deriving Repr` prints `Ideil.UI.Command.save`; a unit check pins uniqueness and `ofKey? c.key == some c` for every `c` in `all`.)
`QuickPick.lean`: `commandItems (gui : Bool) (mru : Array String := #[]) : Array PickItem` — MRU commands first (in MRU order, `detail := "<keys>  recently used"`), then the others in `Command.all` order, the first of them with `detail := "<keys>  other commands"`; `QuickPickState.mru : Array String := #[]` (set by `openQuickPick` from `s.commandMru`; `refresh` passes it). **Ranking decision**: no change to `Fuzzy.rank`'s scoring; because the items are ordered MRU-first and `rank` breaks equal scores by shorter candidate then original index (`Fuzzy.lean:85-89`), an MRU command wins over an equal-score, equal-length other command. The spec allowed "ordering of equal scores"; a score bonus would reorder genuinely better matches and is not recommended.
`State` appends: `commandMru : Array String := #[]`, `mruOn : Bool := false`. `AppJob` append: `saveCommandMru (keys : Array String)`. `AppMsg` append: `commandMruSaved (ok : Bool)`.
`Ideil/Project/Config.lean` append: `commandsPath : IO (Option FilePath)` (`~/.config/ideil/commands`; governed by `IDEIL_CONFIG` and `Config.disabled`, no new env var: `IDEIL_CONFIG=off` already means "no config files"), `loadCommands : IO (Array String)` (≤ 10 valid keys), `saveCommands`.
Choke points: `State.recordCommand (c : Command) : State × Array Cmd` = `if c == .clearCommandMru || c.hidden then (s, #[]) else ({ s with commandMru := (#[c.key] ++ s.commandMru.filter (· != c.key)).extract 0 10 }, if mruOn then #[.io (.saveCommandMru …)] else #[])`, called in `quickPickAccept`'s `.command c` arm (`Update.lean:60-72`) and in `menuCommand` (`Update.lean:281`) **only** (keys never count; context-menu actions do not count: they are mouse shortcuts for keys). `RunCore.handle` gets `| .clearCommandMru => some ({ s with commandMru := #[], message := "Recently used commands cleared" }, #[.io (.saveCommandMru #[])])`.
Load: `initialState` reads `Config.loadCommands` (`mruOn := configOn`).

### Steps
1. `Command.key/ofKey?/hidden`, `clearCommandMru`; unit pins.
2. `commandItems mru`, `QuickPickState.mru`, `openQuickPick` wiring (also the `>` mode of quick open: same `effMode .commands` path).
3. `recordCommand` at the two choke points; job arm in `App.runCmd` (synchronous write, tiny file); `initialState` load.
4. Decision file; `docs/HANDOFF.md`.
### Tests
Unit (`LeanTests/CommandMru.lean`): keys unique; palette with `mru = ["toggleSidebar"]` lists `View: Toggle Sidebar` first with detail ending `recently used`, the second item's detail ends `other commands`; accepting a palette command puts its key first and emits `.io (.saveCommandMru …)` when `mruOn`; `menuCommand .save` records; `KeyMap`-driven `.key (.ctrl 'b')` does not; `clearCommandMru` is not recorded; with query `"sa"`, `save` (MRU) ranks before `saveAll`; `loadCommands` round trip with `IDEIL_CONFIG=<tmp>`. Pty `80_palette_mru.txt`: `env IDEIL_CONFIG=$TMP/config`… (note: `pathFor` treats `IDEIL_CONFIG` as the config file path; `commandsPath` = its sibling `commands`), run `View: Toggle Sidebar` from F1, reopen F1 → first row is it with `recently used`; `Palette: Clear Recently Used` → gone. Real-input QA: run three commands via menu and palette, quit, relaunch, F1 shows them in MRU order.
### Acceptance
Common gate + scenario 80; `commandItems gui #[]` identical to today (existing palette tests unchanged).
### Risks
Palette-order tests that index rows (`LeanTests/Unit.lean` palette sections) when a test state has a non-empty MRU: keep `commandMru := #[]` default. `Repr` output format of Lean 4.35 for a plain inductive (pinned by the unit test).

---

## W4. Mouse in the quick pick and palette — size **S/M**

### Interface contract
`QuickPick.lean`:
```lean
structure PickGeo where box : Rect; inputRow : Nat; firstItem : Nat; nRows : Nat; inner : Nat; x0 : Nat
def QuickPickState.geometry (q) (cols rows : Nat) (anchor : Option (Nat × Nat × Nat)) : Option PickGeo
    -- centred: rect (:212) → inputRow y+2, firstItem y+3, nRows h-4; anchored (:251): inputRow = bar row, firstItem y+1+titleRows, nRows h-1-titleRows
def QuickPickState.rowAt (q) (g : PickGeo) (col row : Nat) : Option Nat   -- filtered index under a cell (q.scroll + (row - firstItem)), none on the input/title rows or outside
def QuickPickState.scrollBy (q) (d : Int) (rows : Nat) : QuickPickState   -- wheel: scroll clamped to [0, filtered.size - rows], sel kept inside the window
```
`drawCursor`/`drawAnchored` are refactored to take their rows from `geometry` (behaviour identical: pinned by the existing palette rendering tests and `anchoredTitleRows`).
`Ideil/UI/RunBounds.lean` (or new `RunPick.lean`) `State.quickPickMouse (m : Mouse) : Option (State × Array Cmd)`:
- only when `s.overlay = some (.quickPick q)` and `mode = .normal`; `g := q.geometry s.cols s.rows (barAnchor (layout s))` (`View.barAnchor` must move to `Layout`/`State` so Reduce can see it: `Layout.barAnchor? : Option (Nat × Nat × Nat)`);
- `.press .left` on an item row k → `{ q with sel := k }` then `quickPickAccept` (the `.command` arm records the MRU, W3); on the input/title rows → `(s, #[])`; `.press .right`, `.drag`, `.release` inside the box → swallowed `(s, #[])` (no text selection starts under the box);
- `.wheelUp/.wheelDown` inside the box → `scrollBy ±wheelLines`;
- press outside the box → **close and go on**: returns `none` after the caller replaced `s` by `s.closeQuickPick` (`{ s.restorePreview q with overlay := none, compareFrom? := none }`, Esc's exact state); anchored mode: a press on the bar's centre box is the input row (nothing), elsewhere on the bar closes and `commandBarMouse` acts (its `pick` branch stays as dead-code safety).
**Reduce ordering** (`Update.updateCore` mouse branch, `Update.lean:~297`): insert right after `menuMouse` and before `closeMenu`/`navMouseClose`:
```lean
let (s, picked) := s.quickPickMouseStep m   -- (state, Option result): handled → return; outside press → closed state, continue
match picked with | some r => r | none =>
```
`Reduce.mouseEvent`'s `| some (.quickPick _) => (s, #[])` stays as the net for anything that slips through (motion events).
`IdeilGui/Loop.shapeAt`: first line `if let some (.quickPick q) := s.overlay then (if (q.rowAt …).isSome then .pointingHand else .default) else …` (the hand only over rows; the Color Theme pick and input prompts get it automatically since they are `QuickPickState`s). Optional `×`: skipped (Esc/press-outside cover it; the bar box has no spare cell).
### Steps
1. `PickGeo`, `rowAt`, `scrollBy`, draw refactor; `Layout.barAnchor?`.
2. `quickPickMouse` + hook line; `shapeAt` line.
3. Tests, decision file.
### Tests
Unit (`LeanTests/W4PickMouse.lean`): geometry equals the drawn rows for 80×24 centred and 140×40 anchored (compare `drawCursor`'s cursor row with `inputRow`, a selected row's `popupSel` fill with `firstItem + sel`); press on row 1 of the palette runs the second command (`toggleSidebar` after sorting? use a known query `>Toggle Sidebar`, one row); wheel-down on a 74-item list moves `scroll` by 3 and keeps `sel` visible; press on the input row leaves the pick open; press outside closes it **and** places the text cursor (both shells); right press inside is swallowed; input prompt (rename) press on the prompt row does nothing; Color Theme pick press on `Light+` row applies the light spec. **GUI stub lines** (GuiFeatures style, `IdeilGui.step` with `tr.events`/`tr.pointerRef`): `log.contains "cursor-shape pointing-hand"` with the pointer on an item row; `"cursor-shape default"`/`ibeam` elsewhere; after a press on row 0 the palette is gone and the stub frame shows the command's effect (`run … "▸ OUTLINE"` no longer present after Toggle Sidebar). Pty `81_quickpick_mouse.txt` (80×24, `click` is 1-based SGR press+release, `harness_py.py:528`): F1 → the box is x=5..74, y computed from `rect` (12 rows → h=16, y = (23-16)/2 = 3 → items on screen rows 7.. ; the scenario comments must show the arithmetic), `click 10 8` → `expect` the second command's effect (`Quit` asks? choose a row whose command is visible: type `>Toggle Line` to shrink to one row and click it → `expect --`), `raw \e[<65;10;8M` wheel-down with an empty query → first visible row changes, `click 2 2` outside → `expect_not IDEIL commands`. GUI script `tests/gui/quickpick_mouse.txt` (optional, run by gui-smoke if cheap): `key F1`, `mouse wheel 70 3 2`, shot, `mouse press 70 4`, shot.
### Acceptance
Common gate + scenario 81 + stub lines; `tests/scenarios/*` using F1/Ctrl-P unchanged.
### Risks
`View.barAnchor` location (currently `View.lean`, private?) — move it below `Reduce`; draw refactor regressions (pinned by `QA6-504` title rows test in `LeanTests/EditorFileRegressions.lean`). Verify `Ideil.Term.Input` decodes SGR buttons 64/65 as `.wheelUp/.wheelDown` (used by the pty scenario).

---

## W5. Theme page mouse — size **M** (needs W4)

### Interface contract (`Ideil/UI/ColorPicker.lean`, pure)
- Row layout change: `fieldCells := #[(.r, 1, 7), (.g, 9, 7), (.b, 17, 7), (.hex, 25, 8)]`, each R/G/B field drawn `◂R 86 ▸` (glyphs dim, value right-padded); `invalid` moves to column 33 (7 cells, fits in 40). `flagRow := 12` unchanged; row 13 becomes `[OK]  [Cancel]  [Default]   Tab ←→` (`buttonCells : Array (PickButton × Nat × Nat)`, `PickButton | ok | cancel | dflt`); `hexErr` replaces only the hint part (cols 28..39) and stays at `(fieldRow, 33)`. `compactH := flagRow + 1` (= 13: **flags kept, hint/buttons row dropped**; Enter/Esc still work there).
- `Picker.press` extended: `fieldRow`: `◂`/`▸` cell of R/G/B → `bumpComp f (∓1, Shift ∓16 via a new `shift : Bool` parameter)` live; digits → focus (as today); row 13 buttons: `ok` → `{ picker? := none, style? := some p.current }`, `cancel` → `… p.orig` (Esc), `dflt` → close with `fg/bg := .default` per `p.field`.
- `Picker.wheel (p) (fc) (rx ry : Nat) (up shift : Bool) : Option Step`: hue strip rows (1–2) → `setHue ± 15°` (one cell: the keyboard's step; Shift ± 1°); grid rows → lightness one grid row up/down (`gridL (gj∓1)`), Shift → saturation one column; R/G/B field → ±1 (Shift ±16); hex/flags/elsewhere → `none`.
- `Picker.clickable` adds the nudge glyphs and the button cells.

`Ideil/UI/ThemeEditor.lean`:
- `ThemeEditorState.wheelTop? : Option Nat := none` (in `ColorPicker.lean` where the struct lives): an explicit first list row set by the wheel; `listTop` returns it (clamped) when set; any key or press that changes the selection clears it (fixes "listTop snaps back").
- `structure SampleGeo where rx ry rw sh gw ivH : Nat; side : Bool; rule : Rect; status : Rect`; `sampleGeo (a : Rect) : Option SampleGeo` factored out of `draw` and reused by `draw`, `slotAtSample`, `clickable`.
- `slotAtSample (s : State) (l : Layout) (col row : Nat) : Option ThemeSlot` — **re-derivation, not a recorded map** (decision: `drawEditorRow` is private to `View` and the sample is drawn through it; a per-cell slot `Screen` would need a parallel buffer threaded through every layer; re-deriving from the same inputs is pure, cheap and unit-testable). Priority, top layer first, using `ss := sampleState s` (already `prepareFrame`d) and the sample line under the row: gutter marker cell → `diagError/diagWarning` (`sampleDiags`), else git mark → `gitAdded/gitModified`, number cells → `gutterCurrent` on the cursor line else `gutter`; text cells: a `sampleDiags` span → `diagError/diagWarning`; the error-lens text after the line end on a diagnostic line → `lensError/lensWarning`; selection (`sampleDoc.anchor`..cursor) → `selection`; bracket pair (`ss.cur.hl.bracket?`) → `bracketMatchBg`; trailing whitespace → `trailingWsBg`; semantic span → `semFunction/semVariable/semProperty`; lexer span → `ThemeSlot.ofToken kind` (new inverse of `ThemeSpec.lean:60-80`'s slot→`t.token kind` table; same file, unit-checked against it); else the cursor line → `currentLineBg` else `editor`. Mini infoview rows: `⊢` cell → `infoTurnstile`, hypothesis name → `infoHyp`, `case` → `infoCase`, goal text → `infoGoal`, the message row → `msgWarning`; the rule → `dim`; the status strip → `status`.
- `themeEditorMouse` additions: `.wheelUp/.wheelDown`: inside the picker → `Picker.wheel` (live); over the list → `wheelTop? := some (clamp (top ± wheelLines))`; over the sample → scroll nothing (the sample is fixed). `.press`: on the sample → `slotAtSample` → cursor line := slot index, message `<slot.key> — from the sample`, double-click opens the fg picker; a press on a slot row anywhere (not only swatches) already selects; `[OK]/[Cancel]/[Default]` through `Picker.press`. `clickable`: whole slot rows, sample cells with a slot, buttons, nudge glyphs.
- Hint row of the page: unchanged text; the compact picker's missing buttons are covered by Enter/Esc.

### Steps
1. ColorPicker row layout + `press`/`wheel`/`clickable`/`draw` changes; `compactH`; update `LeanTests/Unit.lean` ThemeEdT geometry checks that index field columns (verify `:2233-2344`) and `F4Fixes.pickerFits` (`compactH`).
2. `wheelTop?`, `listTop` change, wheel arms.
3. `SampleGeo`, `slotAtSample`, `ThemeSlot.ofToken`, sample press, `clickable`.
4. Tests: `tests/gui/theme_mouse.txt`, scenario 82, `gui-smoke.sh` runs the new script on `tests/fixtures/theme_sample.lean` with `GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_GUI_NO_DIALOGS=1"`.
5. Decision file (row layout, compact rule, re-derivation choice).
### Tests
Unit (`LeanTests/ThemeDesignerMouse.lean`): wheel-down ×3 over the list moves the first visible row and keeps `Ln`; a Down key then clears `wheelTop?` and the selection is visible; picker open: wheel on hue cell → `hslNat.1` +15; wheel on grid → lightness to the next `gridLs` row; wheel on `G` ±1, Shift ±16; press `▸` of `B` → +1; `[Cancel]` → `orig` restored and picker closed; `[OK]` → kept; `[Default]` → `fg == .default`; compact box (`placeBox` with 13 free rows) has the flags row and no button row; `slotAtSample` on the sample's `theorem` cell → `.tokKeyword`, on `oops` → `.diagError`, on the gutter `!` of line 12 → `.diagWarning`, on `⊢` → `.infoTurnstile`, on the status strip → `.status`, on `answer`'s selected cells → `.selection`; `ofToken` agrees with `ThemeSpec.get`/`Theme.token` for every `Lex.Kind`; a press on `theorem` selects `token.keyword` (`Ln 13`); `clickable` is true on a slot row's key cell and on a sample cell. Stub (GuiFeatures section 23): hand over a slot row and over the sample; a wheel event over the list changes the first `run` row text; `mouse press` on `[Cancel]` restores `#569CD6`. GUI script `tests/gui/theme_mouse.txt`: `resize 140 40`, `key C-p`, `type >Color Theme Editor`, `key Enter`, `mouse wheel <listcol> <listrow> 3`, `shot tm_wheel.png`, `mouse press <slotcol> <slotrow>`, `key Enter`, `mouse press <okcol> <okrow>`… — the cell coordinates are pinned by a unit check that computes `layout` for the GUI state (140×40, sidebar 28, bar on, chrome on) and asserts the script's numbers (the U9 precedent: scripts moved one row when the bar arrived). Pty `82_theme_mouse.txt` (120×40, `IDEIL_COLORS=24`, `IDEIL_THEME=off`): open the editor, `raw \e[<65;10;20M` ×3 → the first visible slot changes (`expect_not editor.gutter` on its old row via `expect_cell_re`), `click 6 14` → `expect Ln N`, `click` on the fg swatch → picker, `click` on `[Cancel]` cell → `expect_not foreground`, `click` on the sample's `theorem` cell → `expect token.keyword`. Real-input QA: wheel over list/picker in the real app, click OK/Cancel/Default, click `◂ ▸`, click the sample's `sorry`, hand pointer over rows and sample; Light+ legibility of the new glyphs; 100×24 window compact box shows flags.
### Acceptance
Common gate; `tests/scenarios/72_theme_editor.txt`, `tests/gui/f4_theme.txt`, ThemeEdT and `F4Fixes.themeTests` green after the geometry updates; `gui-smoke.sh` PASS with two scripts.
### Risks
Field-column constants are pinned in several tests (`fieldCells` indices in ThemeEdT, GuiFeatures hue cell `pr0.x + 1 + 8` unchanged); `ThemeSlot.ofToken` must cover every `Lex.Kind` (exhaustive match, no wildcard, so a new kind fails the build); the sample mapping ignores find/abbrev layers (not drawn in the sample); `wheelTop?` must be cleared on `openPicker` and tab switch.

---

## Dependency and size summary

| Pkg | Size | Needs | New C/ObjC | New Lean files |
|---|---|---|---|---|
| W1 Welcome/Open Folder/switch | L | — | `c/ideil_gui_open.m` ≈45 lines (new); `c/ideil_gui_cocoa.m` 98 → ≈88 | `Ideil/UI/Welcome.lean`, `Ideil/UI/RunWorkspace.lean` |
| W2 Session | M | W1 | none | `Ideil/UI/Session.lean`, `Ideil/Project/Session.lean` |
| W3 Palette MRU | S | — | none | (additions to `Commands.lean`, `QuickPick.lean`, `Project/Config.lean`) |
| W4 Quick pick mouse | S/M | — (W3 records MRU on mouse accept automatically) | none | optional `Ideil/UI/RunPick.lean` |
| W5 Theme mouse | M | W4 | none | none |

### Critical Files for Implementation
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Update.lean (hook lines: `quickPickMouse` ordering, `welcomeKey`/`welcomeMouse`, MRU choke points in `quickPickAccept`/`menuCommand`, `sessionKick` in `update`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/App.lean (`Platform.pickPath`, `initialState` root/welcome/session logic, job arms `pickPath`/`recordProject`/`loadSession`/`saveSession`/`saveCommandMru`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/ThemeEditor.lean (wheel, `wheelTop?`, `SampleGeo`, `slotAtSample`, buttons; with Ideil/UI/ColorPicker.lean for the row layout)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/QuickPick.lean (`PickGeo`/`rowAt`/`scrollBy`, `commandItems mru`, `PickAction.openFolder`, `pathDir?`)
- /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui_cocoa.m (prelaunch trim: no-args → Lean main, folder chdir) together with the new /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui_open.m and /Users/eric/Documents/GitHub/IDEIL/Ideil/Project/Tree.lean (projects list, `rootOfDir`; `Workspace.find?` fix in Ideil/Project/Workspace.lean)

---

Confirmed: `Ideil/Term/Input.lean:136` decodes SGR buttons 64/65 as `.wheelUp/.wheelDown` (the pty mouse scenarios in W4/W5 work as written), `MenuAction.command c` exists for a palette context-menu entry, and `State.openContextMenu col row` (`RunMenu.lean:71`) is where a custom item list can be hung.

# Addendum: "every interaction reachable by mouse or a GUI control"

This amends the plan above; everything not restated stands. Each package gets (a) the missing mouse/GUI controls, (b) a **mouse-only GUI script** `tests/gui/<pkg>_mouse.txt` run by `scripts/gui-smoke.sh`, (c) the acceptance line *"every feature in this package is exercised by a mouse-only GUI script in tests/gui/\*.txt"*.

## Shared test infrastructure (one small package-neutral step, land it with W4)

- `IdeilGui/Script.lean`: new step `menu <Menu> <Item title>` (e.g. `menu View Command Palette…`) → `Event.app (.command c)` resolved through `IdeilGui.Menu.menus` titles (the same event the macOS menu bar produces, `Menu.eventOf`). Parse error on an unknown title. This is the only way a script reaches menu-bar commands; it counts as a GUI control, not a key. Unit check in the Script parser tests (`GuiFeatures` section on `Script.parse`).
- "Mouse-only" definition, enforced by `scripts/gui-smoke.sh`: a script named `*_mouse.txt` may contain only `wait`, `move`, `mouse`, `menu`, `resize`, `shot`, `quit`; the smoke script greps for `^(key|type) ` in them and FAILs. `quit` is the window close button (mouse).
- `scripts/gui-drive.sh`: `GUI_DRIVE_NOFILE=1` (launch with no arguments: the Welcome tab), `GUI_DRIVE_WORK=<dir>` (reuse a work directory across two runs: session restore), a directory argument is passed through as the folder argument (not copied); env line gains `IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off`.
- `scripts/gui-smoke.sh` runs, after `qa_smoke.txt`: `welcome_mouse.txt` (no file), `session_mouse.sh` (two runs, below), `palette_mru_mouse.txt`, `quickpick_mouse.txt`, `theme_mouse.txt` (on `tests/fixtures/theme_sample.lean`, `IDEIL_CHROME=on`). Each script's cell coordinates are pinned by a unit check that computes `layout` for the GUI state the script resizes to (140×40, sidebar 28, bar and chrome on) and asserts the numbers used (U9 precedent).

## W1 additions (Welcome, Open Folder/File/Recent, workspace switch)

Controls:
- Welcome rows are all clickable (already: actions, projects, files). Add on every recent row a trailing ` ×` cell (`Welcome.Row.project/file` get `closeCol`): press forgets that entry (`State.forgetRecent p` / `forgetProject p` → `recentProjects`/`recent` without it, `#[.io (.recordProject …)]`-style write jobs `AppJob.saveRecent (files : Array FilePath)` and `AppJob.saveProjects`; `Tree.writeRecent/writeProjects` factored out of `addRecent`). Hand pointer over rows and `×`.
- Menu bar: `File > Open File…`, `Open Folder…`, `Open Recent…` (quick pick; its rows and `×` from W4/W3), `Help > Welcome` (new Help menu is not needed: put `Welcome` at the end of `View`), `File > Close Folder` (`.closeWorkspace`: root → `""`, tabs keep their state, welcome reopens) — keeps the whole lifecycle mouse-driven.
- Tab bar: the welcome tab's `×` (chrome `tabClose`) closes it; right-click on any tab: existing U2 items.
- Workspace switch confirmation messages need no input. The read-only tabs that result can be reopened writable only by switching back (menu/Welcome click).
- **Path prompt (fallback, both shells) fully mouse-navigable**: items are `[Open this folder]` (row 0, `.folder` kind only; accepts the directory shown), `..` (parent), then the entries. A left press on a directory row **descends** (re-lists; Tab keeps completing from the keyboard), on a file row accepts it (`.file` kind), on `[Open this folder]`/`..` acts; the wheel scrolls (W4); a press outside cancels (W4). So a folder can be chosen with clicks alone from the start directory.
- Context menu on a file-tree directory row (U2 `RunMenu` tree builder): add `Open as Workspace` (`MenuAction.openFolder p`, one new constructor at the end of `MenuAction`, run through `State.setWorkspace`): a second mouse path to switch roots without a dialog.

Script `tests/gui/welcome_mouse.txt` (`GUI_DRIVE_NOFILE=1`, `IDEIL_GUI_NO_DIALOGS=1` so Open Folder shows the prompt): `resize 140 40`, shot of Welcome; `move` over a row (hand) ; `mouse press` on `New File` (tab opens, welcome closes), `menu View Welcome` (reopens), `mouse press` on `Open Folder…` → prompt rows; `mouse press` on `..`, `mouse press` on the work directory row, `mouse press` on `[Open this folder]` → tree in the sidebar and the bar box shows `— <dir>`; `mouse press` on a tree file row (opens), `mouse press right` on the tree's root row → `Open as Workspace`; `menu File Close Folder` → Welcome again with the project under "Recent projects"; `mouse press` on its `×` → gone; `quit`. Shots after each phase.

Stub additions: press on a recent row's `×` removes it and logs the job; `Open as Workspace` menu item present in the tree directory context menu; `menu View Welcome` step resolves.

## W2 additions (session restore)

Controls: restore has no UI of its own; it is triggered by mouse paths only (Welcome project row, `File > Open Recent…` row, `Open Folder…`, `Open as Workspace`, launch with a folder, Finder/Dock drop) and the message needs no answer. Add one visible control so the user can act on it with the mouse: `View > Reopen Session Tabs` (`.restoreSession`: re-run the restore for the current root, useful after `Close Other Tabs`) and `File > Close Folder` (W1) which saves the session first (`sessionKick quitting := true` semantics on close).

Script: `scripts/gui-session-check.sh` (run by gui-smoke): run 1 = `tests/gui/session_mouse_1.txt` on a work dir with `A.lean`/`B.lean` and `IDEIL_SESSION=$out/sessions` (via `GUI_DRIVE_ENV`, overriding the default off): `mouse press` on two tree rows (two tabs), `mouse press` on the bar's infoview glyph (hides it), `mouse drag` the sidebar border to a new width, `quit` (close button; clean buffers → no prompt). Run 2 = `tests/gui/session_mouse_2.txt` with the same `GUI_DRIVE_WORK` and the folder as the argument: shot must show both tabs, no infoview, the dragged width; `mouse press` on the tab bar's `×` of B; `menu View Reopen Session Tabs` → B is back; `quit`. The check script compares the two shots' tab-bar rows with `IDEIL_GUI_SHOT_CANVAS=1` PNGs being present (presence + exit 0, as gui-smoke does today; pixel assertions stay in the stub tests).

Stub additions: `IdeilGui.run` on a folder with a session file restores tabs with no events injected; `.restoreSession` from `menuRef` (menu id) reopens a closed session tab.

## W3 additions (palette MRU)

Controls:
- Every MRU row is clickable (W4). Each MRU row ends in a ` ×` cell (`PickItem.closeAction : Option PickAction := none`; for MRU rows `some (.forgetMru key)`, a new `PickAction` constructor); `QuickPickState.rowAt` returns `(k, onClose)`; a press on `×` runs `State.forgetCommandMru key` (removes the key, writes the file, rebuilds the items **keeping the pick open** with `sel` clamped). Drawn as `×` in `th.dim` at `x + w - 3`, bold on the selected row; the detail text is shortened by 2 cells on those rows. Hand pointer over `×` as over the row.
- "Clear recently used" as a context-menu item on the palette: a **right press inside the palette box** (`quickPickMouse` `.press .right`) closes the pick and opens a `ContextMenu` at the pointer with items `Clear recently used` (`.command .clearCommandMru`) and, when the press was on an MRU row, `Forget "<title>"` (`MenuAction.forgetMru key`, new constructor), `from := .text`; `State.openMenuWith (items) (col row) (from)` is factored out of `openContextMenu` (the placement part). Both handlers end by **reopening the palette** (`openQuickPick .commands`), so the user sees the result; `clearCommandMru` from the palette itself (as a row) reopens it too. The Color Theme pick and input prompts have no menu (right press swallowed).
- `Edit > Clear Recently Used Commands` is not added to the menu bar (U3Menus pins Edit; the context menu covers it); note in the decision file.

Script `tests/gui/palette_mru_mouse.txt`: `menu View Command Palette…`, `mouse press` on row 0 (`File: Save`, harmless on the scratch file), `menu View Command Palette…`, shot (`File: Save` first with `recently used`), `mouse press` on its `×` (row stays open, label gone), `mouse press` on row 1, `mouse press right` inside the box → `Clear recently used` row → `mouse press` on it, shot (palette reopened, no section label), `mouse press` outside (closes), `quit`.

Stub additions: `rowAt` on the `×` cell returns `onClose = true`; a press there emits `.io (.saveCommandMru …)` and leaves `overlay` a quick pick; right press → `overlay = contextMenu` with the two titles; menu row press → palette reopened with `commandMru = #[]`.

## W4 additions (quick pick mouse)

Already mouse-complete for rows/wheel/outside; the additions above (`×` cells, right-press menu, path-prompt row semantics) live in `quickPickMouse`. One more control so the pick itself is reachable without keys in every shell: the **command bar's centre box** opens quick open (exists); the palette is reached by `View > Command Palette…` (GUI) and, in the TUI with the bar on, by a right press on the bar box → context menu `Command Palette…`, `Go to File…`, `Go to Symbol…`, `Go to Line…` (items via `MenuAction.command`), so the TUI has a mouse path too (`commandBarMouse` gets a `.right` arm → `openMenuWith`).

Script `tests/gui/quickpick_mouse.txt`: `mouse press` on the bar centre box (quick open), `mouse wheel` ×2 (recent/scan list), `mouse press` outside (closes, cursor placed), `mouse press right` on the bar box → `Command Palette…` row press → palette, `mouse wheel 3`, `move` over a row (hand), `mouse press` on the `Preferences: Color Theme…` row (position pinned by the unit geometry check after wheel), Color Theme pick: `mouse press` on `Light+` (shot: light theme), `mouse press right` on the bar box → palette → `Preferences: Dark+ Theme (Reset)` row press, `quit`.

## W5 additions (theme page mouse)

Controls (every slot action gets a visible control):
- The hint row (`listRect` last row) becomes a **slot action row** for the selected slot: `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]` (44 cells ≤ `listFullW` = keyW + 28 ≥ 48): `[fg…]` = Enter (fg picker), `[bg…]` = `b`, `[fg=dflt]` = `d`, `[bg=dflt]` = bg → `.default` (new, keyboard `D`), `[B][I][U][R]` = the flags (`i`/`u` and the two others); lit flags in `accent`, bg-only slots dim `[fg…]`/`[fg=dflt]` (QA6-410 rule). `ThemeEditor.actionCells : Array (Nat × Nat × SlotAction)` drives drawing, `themeEditorMouse` and `clickable`; the per-row `BIUR` letters and swatches keep working. When the list is narrower than 44 the row is cut (the controls that fit stay usable).
- Picker: `[OK] [Cancel] [Default]` row 13 (plan W5) and the `◂ ▸` nudges; in the compact box (13 rows) OK/Cancel are missing, so the **title row** also gets `✓`/`✗` glyph buttons at columns 37–39 (`[✓][✗]` = 6 cells; the title is cut to 30 cells with `ellipsize`), present in both box sizes; mapping in `Picker.press` row 0.
- `[Save] [Reset] [Light+]` exist; the tab closes by its `×` (chrome) or `File > Close Tab`; the editor is opened by `View > Color Theme Editor`.
- Wheel: list, hue, grid, fields (plan W5). Sample click selects the slot; double-click opens its fg picker.

Script `tests/gui/theme_mouse.txt` (replaces the W5 plan's script; mouse-only): `resize 140 40`, `menu View Color Theme Editor`, shot; `mouse wheel` ×3 over the list, shot; `mouse press` on a slot row (`token.keyword`, coordinates pinned), `mouse press` on `[fg…]` → picker, `mouse press` on hue cell 8 → green, `mouse press` on `▸` of `B` twice, `mouse wheel` over the grid, `mouse press` on `[OK]`, shot (sample keywords recoloured); `mouse press` on `[bg…]`, `mouse press` on `[Cancel]`; `mouse press` on `[fg=dflt]`, `mouse press` on `[I]`, shot; `mouse press` on the sample's `sorry` cell (selects `token.sorry`: status `Ln`), `mouse press` twice (double) on `theorem` → picker on `token.keyword`, `mouse press` on `✗` (title-row cancel); `mouse press` on `[Reset]`; `mouse press` on the tab's `×`; `quit`.

Unit/stub additions: `actionCells` press mapping (each of the 8 controls changes the expected state: picker open on fg/bg, fg/bg `.default`, each flag toggled), title-row `✓`/`✗` in the compact box, the geometry pin for the script's coordinates, and `clickable` true on every control.

## Acceptance (added to each package)

- W1: every feature in this package is exercised by a mouse-only GUI script in tests/gui/*.txt (`welcome_mouse.txt`).
- W2: every feature in this package is exercised by a mouse-only GUI script in tests/gui/*.txt (`session_mouse_1.txt` + `session_mouse_2.txt` via `scripts/gui-session-check.sh`).
- W3: every feature in this package is exercised by a mouse-only GUI script in tests/gui/*.txt (`palette_mru_mouse.txt`).
- W4: every feature in this package is exercised by a mouse-only GUI script in tests/gui/*.txt (`quickpick_mouse.txt`).
- W5: every feature in this package is exercised by a mouse-only GUI script in tests/gui/*.txt (`theme_mouse.txt`).
- Common: `scripts/gui-smoke.sh` PASS with the `*_mouse.txt` lint (no `key`/`type` steps) and every shot present.

## Interface deltas introduced by this addendum (append-only, for the hot-spot files)

- `Ideil/UI/QuickPick.lean`: `PickItem.closeAction : Option PickAction := none`; `PickAction.forgetMru (key : String)`; `rowAt … : Option (Nat × Bool)`.
- `Ideil/UI/ContextMenu.lean`: `MenuAction.openFolder (p)`, `MenuAction.forgetMru (key)` (end of the inductive; `runMenuAction` arms in `RunMenu.lean`).
- `Ideil/UI/RunMenu.lean`: `State.openMenuWith (items : Array MenuItem) (col row : Nat) (from : Region) : State`.
- `Ideil/UI/State.lean` `AppJob`: `saveRecent (files)`, `saveProjects (dirs)`; `Ideil/Project/Tree.lean`: `writeRecent`, `writeProjects`.
- `Ideil/UI/Commands.lean`: `closeWorkspace` ("File: Close Folder"), `restoreSession` ("View: Reopen Session Tabs"), `forgetCommandMru` is **not** a command (it carries a key: menu/pick action only).
- `IdeilGui/Menu.lean`: File `Open File…`, `Open Folder…`, `Open Recent…`, `Close Folder`; View `Reopen Session Tabs`, `Welcome` (U3Menus expected lists updated once, in W1).
- `Ideil/UI/ThemeEditor.lean`: `SlotAction | pickFg | pickBg | dfltFg | dfltBg | flag (j)`, `actionCells`, `State.slotAction`; `ColorPicker.lean`: title-row `✓`/`✗` cells, `PickButton`.
- `IdeilGui/Script.lean`: `Step.menu` (`menu <Menu> <Item>`), parser + `wrap` injection.
- Sizes: W1 L (unchanged, +½ day for the prompt rows and `×`), W2 M, W3 S→S/M (`×` + context menu), W4 S/M (+bar right-press menu, `menu` step), W5 M (+action row, title glyphs). Dependencies unchanged; the Script `menu` step and the `*_mouse.txt` lint must land with the first package merged (W4 or W3).

### Critical Files for Implementation
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Update.lean (mouse-branch hook order: `quickPickMouse` before `closeMenu`; `welcomeKey/welcomeMouse`; MRU choke points; `sessionKick`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/QuickPick.lean (`PickGeo`/`rowAt` with the `×` cell, `commandItems mru`, `pathDir?` prompt rows, `PickAction.openFolder/forgetMru`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/ThemeEditor.lean (slot action row, wheel/`wheelTop?`, `SampleGeo`/`slotAtSample`; with Ideil/UI/ColorPicker.lean for `◂ ▸`, `[OK] [Cancel] [Default]`, title `✓`/`✗`, `compactH`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/App.lean (`Platform.pickPath`, `initialState` root/welcome/session, job arms `pickPath/recordProject/saveRecent/saveProjects/loadSession/saveSession/saveCommandMru`)
- /Users/eric/Documents/GitHub/IDEIL/IdeilGui/Script.lean (`menu` step) together with /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui_cocoa.m (prelaunch trim) and the new /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui_open.m (≈45 lines, NSOpenPanel on `ideil_gui_on_main`)