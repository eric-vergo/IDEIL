# WP3-U3 (+ U3b) status: macOS app identity, menu bar, menu command queue

Done. Decision file: `docs/decisions/WP3-U3-mac-menus.md` (U3b was needed and is implemented).

## Built

- `IdeilGui/Menu.lean` (table, `keyEquiv`, `keySpec`, `encode`), `c/ideil_gui_menu.m` (activation,
  NSMenu bar, id ring), `Backend.buildMenu/pollMenu`, `AppMsg.command` → `State.menuCommand`.
  View > Zoom goes through the GUI loop's zoom path.
- U3b: `c/ideil_gui_cocoa.m` (was `mac/launcher.m`, now deleted) runs from `ideil_gui_entry`
  before the Lean thread; `CFBundleExecutable = IDEIL` = the GUI; no launcher in the bundle.
  The GUI links with `-mmacosx-version-min=26.0` (Lean's linker stamped `minos 99.0`, which
  LaunchServices refuses); `LSMinimumSystemVersion` 26.0.
- `scripts/purity-check.sh` globs `c/*.m`; PURITY.md group "Objective-C shims (macOS menu bar)".
- `scripts/mac-menu-check.sh`: exact menu bar, frontmost, View > Toggle Sidebar (shots), typed
  edit + File > Save (on disk), IDEIL > Quit IDEIL (process ends).
- Tests: `LeanTests/MacMenuBar.lean` (in `ideil-gui-test`, 131 checks pass in total).

## mac-menu-check.sh (dist/IDEIL.app, 2026-10-26)

```
menu bar of pid 66289 (…/dist/IDEIL.app):
  Apple
  IDEIL
  File
  Edit
  View
  Go
  Window
  menus: PASS (Apple, IDEIL, File, Edit, View, Go, Window)
  frontmost: PASS
  sidebar: PASS (/tmp/ideil-menu-shots/sidebar-before.png -> /tmp/ideil-menu-shots/sidebar-after.png)
  save: PASS (File > Save wrote the typed Z (try 1))
  quit: PASS
mac-menu-check: PASS
```

(One earlier run lost the typed Z to a focus change; the script now re-activates the app before
typing and retries once. Three consecutive runs then passed on try 1.)

Before U3b (launcher `IDEIL-launcher` exec'ing `IDEIL`), the same script printed
`(none: the process has no menu bar)` for the document launch, while the argv launch had the
full bar. See the decision file.

## Manual checks (real input via mac-drive.sh, PNGs read)

- Raw `ideil-gui`: View > Toggle Sidebar hides the tree; Cmd-B toggles it back exactly once (the
  key is not doubled by the menu); View > Command Palette… opens the palette; View > Toggle
  Sidebar with the palette open closes it and toggles; Cmd-F then Cmd-V pastes the clipboard
  into the find query.
- Bundle: File > Save after typing saves (mac-menu-check `save`); the no-document dialog shows
  Open…/New…/Quit and Quit exits.
