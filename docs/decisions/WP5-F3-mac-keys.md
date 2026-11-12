# WP5-F3: the macOS text-navigation keys (QA8-312)

QA-3 found Cmd-Up / Cmd-Down moving one line. The GUI decodes Cmd as Ctrl plus a `cmd` flag
(WP3-T1), so the key map's Ctrl bindings fire for Cmd too: Cmd-Left was word-left, Cmd-Shift-Left
narrowed the side bar, Option-Left was Go Back (the Linux / Windows meaning of Alt-Left).

Chosen: VS Code's macOS defaults, in the GUI editor only (`Update.macTextKey`, ahead of the key map;
the terminal and the other panes keep their keys):

| key | action (VS Code command) |
|---|---|
| Cmd-Left / Cmd-Right | line start, first non-blank toggling with column 0 (`cursorHome`) / line end (`cursorEnd`) |
| Cmd-Up / Cmd-Down | top / bottom of the file (`cursorTop` / `cursorBottom`) |
| Option-Left / Option-Right | word left / right (`cursorWordLeft` / `cursorWordEndRight`) |
| + Shift | the same, extending the selection |
| Cmd-Backspace / Cmd-Delete | delete to the line's start / end (`deleteAllLeft` / `deleteAllRight`) |
| Ctrl-- / Ctrl-Shift-- (Control, not Cmd) | Go Back / Go Forward (`workbench.action.navigateBack` / `Forward`), any pane |

Unchanged: Option-Backspace / Option-Delete (word delete), Cmd-Home / Cmd-End, Ctrl-O (Go Back),
the title bar's arrows. Alt-Left / Alt-Right still go back / forward outside the editor and in
the terminal `ideil`. These keys are not `KeyMap.table` rows (a binding cannot tell Cmd from Ctrl),
so they have no `docs/FEATURES.md` rows of their own; the stub checks are `F3Round5` "QA8-312 …".

Round 6 F-2 (QA9-201): the key map now has the macOS GUI's own rows (Option-Left / Right word moves,
Control-minus Go Back), the shadowed `Ctrl-` rows are left out of the app's menus, palette and key
reference, and `macTextKey` keeps only the text keys: `docs/decisions/WP6-F2-keys.md`.
