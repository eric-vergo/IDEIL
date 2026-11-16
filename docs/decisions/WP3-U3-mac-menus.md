# WP3-U3 (+ U3b): macOS app identity, native menu bar, menu command queue

Design: `docs/plan3/ui.md` section "U3". This records what was built and where it departs from
the design.

## What exists

- `IdeilGui/Menu.lean`: `MenuEntry {title, cmd, key, native}`, `menus` (IDEIL, File, Edit, View,
  Go, Window), `flat` (an entry's id is its index), `keyEquiv c = (KeyMap.guiKeysFor c)[0]?`,
  `keySpec` (a key label becomes a modifier digit, 1 Cmd, 2 Shift, 4 Option, followed by the
  AppKit key-equivalent character: `F8` → U+F70B, arrows U+F700..F703, Enter `\r`), and
  `encode`, which yields lines of the form `menu\ttitle\tkeyspec\tid` (`id` is a number or a
  native selector ending in `:`).
  No key equivalent for chords (`Cmd-K Cmd-P`), `Esc b`, Tab/Space, or the keys macOS owns
  (`Ctrl-H`, `Ctrl-Space`: `KeyMap.macOwned`).
- `c/ideil_gui_menu.m` (90 lines, ObjC + ARC): `ideil_gui_cocoa_activate` (regular activation
  policy + `activateIgnoringOtherApps:`; called from `ideil_gui_init` after `InitWindow` and the
  F-A key hooks), `ideil_gui_menu_build` (builds the `NSMenu` bar on the main thread through
  `ideil_gui_on_main` and sets `mainMenu` and `windowsMenu`), `IdeilMenuTarget -fire:` (pushes
  `[sender tag]` into a 64-slot ring under a mutex), and `ideil_gui_menu_poll` (drains it from
  the Lean thread).
- `Backend.buildMenu` / `Backend.pollMenu` (defaults: no-ops). `IdeilGui.run` builds the menu once
  after `init`. `readInput` maps each id through `Menu.commandOf` to `Event.app (.command c)`.
  `zoomEvents` also accepts `.app (.command zoomIn|zoomOut|zoomReset)`, so View > Zoom works
  even though the reducer has no zoom handler.
- `AppMsg.command c` → `State.menuCommand` (Ideil/UI/Update.lean): sets the mode to normal,
  clears the overlay (palette, quick pick, prompt, popup), the pending chord and the
  hover/completion popups, then runs `c.run`. Afterwards it does `keyEvent`'s clean-up
  (`normalizeFocus.findRefresh.ensureVisible.dropStaleAbbrev`). The find bar stays open.
- Stub: `menuRef` feeds `pollMenu`; `buildMenu` logs `menu build N`.
- Tests: `LeanTests/MacMenuBar.lean`, run by `ideil-gui-test`. Every entry has a title and an
  action and every key resolves. Also: the menu order, Quit maps to `Command.quit`, a `keySpec`
  table, the `encode` format, `.command .save` emits `Cmd.save`, a menu command closes an open
  palette (and the key reference) first, `menu build N` is logged once by `run`, a polled id
  toggles the sidebar (unknown ids are ignored), and a polled Zoom In reloads the font.
- `scripts/mac-menu-check.sh`: checks the exact bar `Apple, IDEIL, File, Edit, View, Go, Window`,
  that IDEIL is frontmost, View > Toggle Sidebar (window shots before/after differ), typing then
  File > Save (the byte reaches the disk), and IDEIL > Quit IDEIL (the process ends). All of
  these use real menu clicks through `mac-drive.sh menu`, which reaches the custom menus.

## Decisions and deviations

1. **Command menus show keys but do not consume them.** Every menu except IDEIL (the app menu)
   and Window has a delegate whose `menuHasKeyEquivalent:forEvent:target:action:` returns NO. Cmd-S
   still reaches the editor as a GLFW key event, exactly as before U3. Otherwise a key
   equivalent would become `AppMsg.command`, which closes overlays first: Cmd-V in the find bar
   or the palette input would close it instead of pasting, and Cmd-Z/Cmd-A inside a prompt would
   change meaning. Verified by hand: Cmd-B toggles the sidebar exactly once, and Cmd-F then Cmd-V
   puts the clipboard into the find query.
   The IDEIL and Window menus keep their native equivalents: Cmd-H (`hide:`), Cmd-Alt-H, Cmd-M
   (`performMiniaturize:`), and Cmd-Q. Cmd-Q goes through the ring as `Command.quit`, so it asks
   first when a tab is dirty (the design: not `terminate:`).
2. **Menu contents** follow the design, with substitutions: no Open Recent, Revert or Find in
   Files (no such commands yet). File gets "Restore from Recovery Copy" in place of Revert. View
   gets "Build Project" (`Command.build`, there is no build-panel toggle) and "Key Reference".
   Go gets Next/Previous Tab. Open… is `quickOpen` (no native panel, as designed).
3. **`-x objective-c` dropped** from the `buildO` flags: Lake puts the flags after the input
   file, where clang ignores `-x` (and warns). The `.m` suffix already selects Objective-C.
   `-Wno-deprecated-declarations` for `activateIgnoringOtherApps:` (deprecated in macOS 14 but
   working; the design names it).
4. **Borrowed items array** (`@& Array String`, `b_lean_obj_arg`) instead of the owned
   `lean_obj_arg` named in the brief: the C side only reads it.

## U3b: implemented

The rename and activation alone (step 1 of the design) were **not enough**. With
`Contents/MacOS/IDEIL-launcher` as `CFBundleExecutable` exec'ing `Contents/MacOS/IDEIL`:

- `open -n IDEIL.app --args f.lean`: the launcher execs at once, Cocoa never starts in the
  launcher, and the GUI's menu bar is complete (`Apple, IDEIL, File, Edit, View, Go, Window`).
- `open -n -a IDEIL.app f.lean` (the document path that Finder and `mac-menu-check.sh` use): the
  launcher runs `[NSApp run]` to receive the Apple Event, then execs. The exec'd GUI is
  frontmost, but System Events reports **no menu bar** for the pid ("Can't get menu bar 1").
  The accessibility/WindowServer registration of the pre-exec NSApplication evidently survives
  the exec, and the new image's menu never attaches to it. `mac-menu-check.sh` failed 4/5 steps.

So U3b was implemented as designed: `mac/launcher.m` became `c/ideil_gui_cocoa.m`
(`ideil_gui_cocoa_prelaunch`, 98 lines), called by `ideil_gui_entry` on the main thread
before the Lean thread starts. Outside a `.app` it returns argv unchanged, so `gui-smoke`,
`gui-regress` and `.lake/build/bin/ideil-gui` are unaffected. Inside the bundle it checks for
elan, sets PATH, and with no file argument runs NSApp until `application:openFiles:` or the
0.3 s Open…/New…/Quit dialog yields a file (`[NSApp stop:]` plus a posted dummy event). Then it
chdirs and builds the Lean `main`'s argv. `CFBundleExecutable = IDEIL`, `bundle-app.sh` no
longer builds a launcher, and `mac/launcher.m` was deleted. Its PURITY ledger row moved to the
"Objective-C shims (macOS menu bar)" group.

Found while doing U3b:

- `application:openFiles:` arrives **before** `applicationDidFinishLaunching:`. Its 0.3 s "ask"
  timer used to be harmless because the launcher exec'd immediately. In one process it fired
  later, inside GLFW's event loop, and put the dialog over the editor. Both
  `applicationDidFinishLaunching:` and `ask` now return early once the file is known.
- Lean's bundled linker stamps the GUI with `minos 99.0`, and LaunchServices refuses such a
  bundle executable (`-10825`). The launcher, built by Apple's `cc`, had hidden this, because
  `execv` does not check `minos`. The GUI now links with `-mmacosx-version-min=26.0`, and
  `LSMinimumSystemVersion` went from 11.0 to 26.0. The real floor was already 26 since F-A's
  static raylib (Homebrew's `libraylib.a` objects are built for 26.0, and the linker warns
  for anything lower; the toolchain's `libuv.a` is 15.0).
- `UniformTypeIdentifiers` joined the GUI's frameworks (the dialog's `.lean` filter).

## Not done / open

- The dialog path (no document) is not in an automated test (`--test` covers the document and
  argv paths). Checked once from this session: `open -n dist/IDEIL.app` shows the alert with
  buttons `Open…, New…, Quit`, and clicking Quit through System Events ends the process.
- A document opened on an already running IDEIL (Apple Event after start-up) is still ignored.
  A second `open -n` starts a second copy, as before.
- `Edit > Undo` etc. are always enabled (no `validateMenuItem:`). An unavailable command answers
  in the message line, as from the palette.
