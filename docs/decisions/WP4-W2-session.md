# WP4-W2: session restore per project

## What

- **Text** (`Ideil/UI/SessionText.lean`, pure): `SessionTab {path line col scrollLine}`,
  `Session {version root tabs active sidebar infoview sidebarWidth infoWidth panelRows panelVisible
  panelTab splitWidth}`, `toLines/toText/ofLines/ofText` in the `UIConfig` grammar (value = all
  after the first `=`, so paths may hold `=`; `tab = <path>\t<line>\t<col>\t<scroll>`; unknown keys
  and comments skipped; another `version` or no `root` → `none`).
- **Reducer** (`Ideil/UI/Session.lean`, pure): `Session.ofState` (none without a root; text tabs
  with a path, not untitled, no `loadError`, not `roByWorkspace`; a dirty tab by path; the F-4
  QA6-408 infoview rule), `State.applySessionPrefs`, `State.applySession sess keepActive (prefs :=
  true)`, `State.takeSessionScroll`, `State.sessionKick quitting` (`configKick` clone, 2000 ms),
  `sessionLoadedMsg`, `sessionSavedMsg` (quiet unless failed), `restoreSession`, `missingMessage`.
- **IO** (`Ideil/Project/Session.lean`): `dirFor env home` (`IDEIL_SESSION=<dir>|off`, default
  `~/.config/ideil/sessions`), `disabled`, `testDir` (tests only), `fileName/fileIn/fileFor`
  (hex of `root.toString.hash`), `loadFrom` (rejects another root's file), `saveTo`, `load`,
  `save`, `prune` (drops missing files, the active index follows), `loadPruned`.
- **Hot spots**: `AppJob.loadSession/saveSession`, `AppMsg.sessionLoaded/sessionSaved`, `State`
  fields `sessionOn sessionSaved sessionPending? sessionRestored? sessionScrolls`, `Command.restoreSession`
  ("View: Reopen Session Tabs", handled in `RunWorkspace.handle`), View menu line, `Update`: the two
  `.app` arms and the `sessionKick` line after `configKick` (its save goes before `.quit`), `App`:
  two synchronous job arms, `initialState` restore, the `pickPath` root computation, one
  `takeSessionScroll` line in `.openFile`; `IdeilGui/Loop.run`'s sidebar line prefers the session.
- **Triggers**: launch with a folder / a file (`initialState`: session tabs first, then the given
  files not among them, the first given file active, missing ones → `Session: N file(s) no longer
  exist(s), skipped` appended to the open message); `setWorkspace` (every folder path: dialog,
  prompt, Welcome/Open Recent project rows, Open as Workspace) saves the old root's session and asks
  `.io (.loadSession root)`; `pickPath` with a file picked and no root: the shell pushes
  `pathPicked .folder (rootOfDir file.parent)` before the file's answer; `closeWorkspace` saves
  first. Saves: debounced after every event, immediately on quit / switch / close.
- **Tests**: `LeanTests/W2Session.lean` (39 checks, own `lean_lib W2Tests`, run by
  `ideil-gui-test`), `tests/scenarios/84_session_restore.txt`, `tests/gui/session_mouse_1.txt` +
  `session_mouse_2.txt` via `scripts/gui-session-check.sh` (run by `gui-smoke.sh` as `r7`; also
  asserts the session file: two tabs, `infoview = on`, `sidebarWidth = 36`, before and after run 2).

## Deviations

1. **Two modules**: the types/grammar are `Ideil/UI/SessionText.lean` (below `AppJob`/`AppMsg`,
   which carry a `Session`); `Ideil/UI/Session.lean` holds the state functions (it needs `State`).
2. **Widths are `Option Nat`** (as PLAN-4's brief), so an unset width keeps the config's.
3. **Active tab on a runtime load**: `sessionLoadedMsg` keeps the current tab active when it is a
   text file inside the root (the file of an Open File that set the root, Open as Workspace on its
   folder); else (Welcome, a tab of another root) `keepActive := false` and the session's tab is
   selected. This is how trigger (c) gets "the file opens active" with the session arriving after it.
4. **Reopen Session Tabs** re-applies the session as restored at load (`sessionRestored?`, else the
   last saved one), only the tabs not open, without touching the layout, the active tab re-selected
   (`keepActive`, `prefs := false`). The debounced save would otherwise already have forgotten a
   closed tab after 2 s.
5. **Scroll**: `openFile` has no scroll argument; `applySession` leaves `sessionScrolls` and the
   shell's `openFile` arm applies one with `takeSessionScroll` (one line). `initialState` sets it
   directly.
6. **Tabs outside the root** (`roByWorkspace`) are not saved; a tab already open keeps its cursor
   (its `goto` is its own cursor, so Back/Forward stays clean).
7. **IO tests run in `ideil-gui-test`** (W3's pattern: one `W2Session.lean`, with the stub runs),
   not `ideil-test`; `testDir` lets them use a temp sessions dir while `disabled` is set.
8. Switching roots also saves the old root's session (not in the plan; otherwise up to 2 s of
   changes were lost). `closeWorkspace`/`setWorkspace` clear the session fields for the new root.
9. Scripts: run 1 *shows* the infoview (the engine is off, so it starts hidden) rather than hiding
   it; the restored run shows it on. The path prompt (no dialogs) does not set a root for a file
   accepted with no folder open (only the native dialog answer goes through the shell).
10. The Markdown preview kind (C2) is not in the `ofState` filter test because it is not merged
   yet; `Session.ofState` keeps only `kind == .text`, so it is excluded anyway.
