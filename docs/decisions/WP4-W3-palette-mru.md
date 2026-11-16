# WP4-W3: recently used commands in the command palette

## What

- `Ideil/UI/Commands.lean`: `Command.key` (constructor name from `Repr`; the part before the first
  space, so `setLanguage "Lean 4"` → `setLanguage`), `Command.ofKey?` (over `all`), `Command.noMru`
  (`clearCommandMru`, `palette`, `quit`, `setLanguage _`), new command `clearCommandMru`
  ("Palette: Clear Recently Used"). W1's `Command.hidden` now also covers `setLanguage _`
  (it already covered `acceptPathPick`); hidden commands are neither listed nor recorded.
- `Ideil/UI/QuickPick.lean`: `commandItems gui (mru := #[])` (MRU first in MRU order, detail
  `<keys>  recently used` and `closeAction := some (.forgetMru key)`; the others in `Command.all`
  order, the first with `<keys>  other commands`; with an empty or unknown MRU the list is the old
  one, pinned by a unit check); `QuickPickState.mru` (set by `openQuickPick`, so quick open's `>`
  mode gets it too; `refresh` passes it); `PickAction.forgetMru key`. No `Fuzzy.rank` change: the
  MRU wins equal scores by order (`sa` → `File: Save` before `File: Save All` with `save` recorded).
- `Ideil/UI/RunMru.lean` (new): `recordCommand`, `recordThen` (the choke-point wrapper),
  `forgetMruKey`, `forgetMruInPick` (the `×`: the pick stays open, query kept, `sel` clamped; the
  handler sets the overlay itself, as P1 asks), `forgetMruReopen`, `clearCommandMru` (empties,
  saves, reopens the palette), `withCommandMru`, `RunMru.handle` (one line in `Run.lean`).
- Choke points (`Update.lean`, one line each): `quickPickAccept`'s `.command c` arm records only
  when the pick is in commands mode (the Color Theme and language picks do not count), plus the
  `.forgetMru` arm; `menuCommand` records through a first line `s.recordThen c true fun s =>`.
  Keys never record (the GUI turns menu key equivalents back into keys before `menuCommand`);
  context-menu entries never record (`runMenuAction` calls `run` directly).
- `State.commandMru` (≤ 10), `State.mruOn`; `AppJob.saveCommandMru keys` (written synchronously in
  `App.runCmd`), `AppMsg.commandMruSaved ok` (ignored by the reducer's fallback arm).
- `Ideil/Project/Config.lean`: `commandsPathFor` (sibling of the config file), `commandsPath`
  (`IDEIL_CONFIG=off` and `disabled` turn it off; no new env var), `parseCommands` (known keys, no
  duplicates, ≤ 10), `loadCommandsFrom/saveCommandsTo` (explicit path), `loadCommands/saveCommands`.
  `initialState` loads it.
- Palette right press (`RunPick`, P1's hook): `ContextMenu.forPalette forget?` → `Clear recently
  used` (`.command .clearCommandMru`), `Forget "<title>"` on an MRU row (`MenuAction.forgetMru key`),
  `Close`. Both reopen the palette.

## Deviations

1. **`palette` and `quit` are never recorded** (`Command.noMru`). `View ▸ Command Palette…` from
   the menu bar would otherwise put "Command Palette" at the top of the palette it opens (and the
   mouse script's row 0 would not be `File: Save`); a menu-bar Quit would top the list at every
   relaunch.
2. **`mruOn := commandsPath.isSome`** rather than `configOn` (the same condition, "config files in
   use"; `configOn` is set by `withConfig` and tracks the config file).
3. **Palette menu order**: `Clear recently used`, `Forget "…"`, `Close`. P1's test
   (`LeanTests/QuickPickMouse.lean` §6) now expects `#["Clear recently used", "Close"]` and clicks
   `Close` on the second row: the only change to an existing test.
4. **IO round trip** in the unit test uses `saveCommandsTo/loadCommandsFrom` on a temp file: the test
   main sets `Config.disabled` and Lean has no `setenv`. The `IDEIL_CONFIG=<tmp>` integration is
   covered by pty `82_palette_mru` (file content asserted after a palette accept, unchanged after
   Ctrl-S, reloaded after a relaunch, emptied by Clear) and `palette_mru_mouse.txt` (IDEIL_CONFIG
   under the gui-drive work dir), plus the real-input check.
5. **Not in the menu bar**: `Palette: Clear Recently Used` is reachable from the palette (as a row
   and in the right-press menu); `Edit` stays as U3Menus pins it.
6. The mouse script also exercises `Forget "<title>"` and presses `Redraw Screen` (row 4) rather
   than "row 1": once the `×` emptied the MRU, row 1 is `Quit`.
7. A command is recorded **before** it runs (its save job precedes the command's own jobs).
8. Commit trailer: the harness's attribution (`Claude Opus 5.5`) was used instead of the brief's
   `Claude Fable 5.1`.
