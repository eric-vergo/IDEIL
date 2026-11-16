# WP6-F2: the keys the macOS app advertises are the keys that run (QA9-201)

> Superseded in part by `docs/decisions/WP6-F5-keys.md` (2026-11-12): the app now follows VS Code
> for Mac's defaults throughout; Cmd-O opens a file, Go Back is Control-minus only.

2026-11-11, F-2. Found by the User Guide writer (`docs/status/WP6-D2.md` "Product bugs" 1).

## Problem

Round 5 F-3 (`docs/decisions/WP5-F3-mac-keys.md`) gave the GUI editor VS Code's macOS text keys in
`Update.macTextKey`, ahead of the key map. The key map could not tell Cmd from the Control key (the
GUI decodes Cmd as `ctrl` plus `Mods.cmd`), so its `Ctrl-` rows were still shown as `Cmd-` keys in
the menus, the palette and Help ▸ Key Reference while `macTextKey` did something else with them:
Cmd-Left / Right (Cursor Word Left / Right), Cmd-Backspace / Delete (Delete Word Left / Right),
Cmd-Shift-Up / Down (Move Line Up / Down), Cmd-Shift-Left / Right (Sidebar Narrower / Wider) and
Option-Left / Right (Go Back / Forward, which moved by word in the editor). Control-minus /
Control-Shift-minus (Go Back / Forward) worked only in the reducer and were in no table; the
shell's zoom keys took a physical Control-minus first (it zoomed out). Option-<letter> rows
(`Esc b`, `Alt-D`, `Alt-Shift-F`) and the legend's `Alt-1..9` were shown, but Option composes a
character on macOS (Option-1 typed `¡`).

## Decision

Follow VS Code's macOS default keybindings and make the key map say so. A `Binding` has two new
fields (`Ideil/UI/KeyMap.lean`): `mac : Option Bool` (`some true`: the macOS GUI only; `some false`:
every shell but the macOS GUI, so the terminal and another platform's GUI keep it) and `control`
(the Control key itself in the macOS GUI: the label keeps `Ctrl-`, the row matches only without
Cmd). `KeyMap.lookup` / `lookupChord` take the shell (`KeyMap.macGui s.isGui`); the reducer, the
shell's zoom keys (`IdeilGui.Loop.zoomEvents`) and the terminal's pass-through pass it.
`guiKeysFor`, `guiBindingFor`, the menu key equivalents and `KeyMap.appLabel` (the dump the manual's
Key / Command Reference are generated from) show only the rows the macOS app has. The menu bar's key
spec gained a Control bit (8), so Go ▸ Back shows ⌃- and fires on it. `macTextKey` keeps only the
keys that are not commands (Cmd-arrows, Cmd-Backspace / Delete, Option-Shift-arrows) and is limited
to the macOS GUI.

## The table

| Command | macOS app (as VS Code on macOS) | in the editor | other panes (Explorer, panel, infoview, web) | terminal `ideil` (unchanged) |
|---|---|---|---|---|
| Cursor Word Left / Right | Option-Left / Option-Right (`cursorWordLeft` / `cursorWordEndRight`) | moves by word; + Shift selects | — (editor only) | Ctrl-Left / Ctrl-Right, Esc b / Esc f |
| line start / end (text key) | Cmd-Left / Cmd-Right (`cursorHome` / `cursorEnd`) | first non-blank toggling with column 0 / end; + Shift selects | — | Home / End |
| file top / bottom (text key) | Cmd-Up / Cmd-Down | + Shift selects | — | Ctrl-Home / Ctrl-End |
| Delete Word Left / Right | Option-Backspace / Option-Delete (`deleteWordLeft` / `deleteWordRight`) | deletes a word | — | Alt-Backspace, Alt-D / Alt-Delete |
| delete to line start / end (text key) | Cmd-Backspace / Cmd-Delete (`deleteAllLeft` / `deleteAllRight`) | | — | — |
| Move Line Up / Down | Option-Up / Option-Down (`editor.action.moveLinesUpAction`) | moves the lines | — | Alt-Up / Alt-Down, Ctrl-Shift-Up / Ctrl-Shift-Down |
| Go Back / Go Forward | Control-minus / Control-Shift-minus (`workbench.action.navigateBack` / `Forward`), also Cmd-O (Go Back, kept), the title bar's arrows | goes back / forward | the same from every pane; the terminal tab passes the key to the shell | Alt-Left / Alt-Right, Ctrl-O |
| Sidebar Narrower / Wider | no key (VS Code has none): the command palette, a drag on the sash | Cmd-Shift-Left / Right select to the line's start / end | Cmd-Shift-Left / Right do nothing | Ctrl-Shift-Left / Ctrl-Shift-Right |
| Zoom Out | Cmd-minus (unchanged) | | | — |
| tab 1..9 (legend line) | Control-1..9 (`workbench.action.openEditorAtIndex1..9`); Option-<digit> types its character | | any pane | Alt-1..9 |
| Focus First / Second Group | Cmd-1 / Cmd-2 (unchanged); Cmd-3..9 do nothing | | | Ctrl-K 1 / Ctrl-K 2 |
| Find in Files | Cmd-Shift-F, Cmd-K Cmd-F (Option-Shift-F types `Ï`, no longer shown) | | | Alt-Shift-F, Ctrl-K Ctrl-F |
| find bar's field (text keys) | Cmd-Left / Right start / end, Option-Left / Right by word, Cmd- / Option-Backspace and -Delete (`Find.macFieldKey`) | | | arrows, Home / End |

Unchanged: the terminal UI's keys (`KeyMap.tuiKeysFor` drops only the macOS rows), Cmd-O
(Go Back, round 2's Ctrl-O; VS Code's Cmd-O opens a file, IDEiL keeps Ctrl-O's meaning), Cmd-Home /
Cmd-End, the infoview's Cmd-Option-Left / Right.

## Tests

`LeanTests/MacAppKeys.lean` (QA9-201, run by `ideil-gui-test`): every row the macOS app shows is typed
as the app receives it and must reach its command without `macTextKey` taking it first; every
terminal row still looks up; the shown labels per command; the menu key specs (Control bit) and the
key-equivalent round trip; the legend; the behaviours in the editor, the Explorer and the find bar;
the decoding of Control-3..9. `Unit: lookup round trip` and `T1Coverage`'s menu round trip use each
row's shell. GUI scripts gained the `s-` (Cmd) key prefix (`C-` is the Control key):
`IdeilGui.Script.demo` zooms with `s-=` / `s--`.
