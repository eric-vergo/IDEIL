# WP6-F5: the macOS app's keys are VS Code for Mac's (QA9-505)

2026-11-12, F-5. Owner's direction: the macOS app follows VS Code for Mac's default keybindings
(the project's goal is VS Code's look and feel). This overrules F-2's choice to keep `Cmd-O` for
Go Back (`docs/decisions/WP6-F2-keys.md`). The terminal editor keeps its terminal keys: every
change is a `Binding.mac := some true` row (the macOS app only) or a `mac := some false` row (the
terminal and another platform's GUI keep it). `KeyMap.tuiKeysFor` is unchanged for every command
(checked: the registry dump's terminal rows before and after are identical).

## Rules applied

1. A key IDEiL bound that VS Code for Mac binds to another command: off in the app. If IDEiL has
   VS Code's command, the key goes to it (`Cmd-O` Open File…, `Cmd-G` Find Next, `Cmd-]` Indent
   Line); if not, the key does nothing (`Cmd-L`, `Cmd-E`, `Cmd-D`, `Cmd-T`, `Cmd-0`, F4, F5, F7,
   F9, F10, `Cmd-Shift-D`, `Control-H`, `Cmd-K Cmd-P` / `Cmd-C` / `Cmd-U` / `Cmd-F`, `Cmd-K O`).
2. A command VS Code has a default key for and IDEiL has without it: VS Code's key added (Save
   All, New File, Close Other Tabs, Open Recent, New Terminal, Change Language Mode, Color Theme,
   Keyboard Shortcuts = IDEiL's key reference, Copy Path, Close Folder, Next / Previous Editor).
3. Three small editing commands VS Code binds and IDEiL had the machinery for were added: Copy Line
   Up (`Option-Shift-Up`), Indent Line (`Cmd-]`), Outdent Line (`Cmd-[`); Duplicate Line is VS
   Code's Copy Line Down (`Option-Shift-Down`). `Cmd-[` needed one decoder line
   (`IdeilGui.Keys.ofKeyCode`: KEY_LEFT_BRACKET with Cmd is `.char '['`, since `.ctrl '['` would be
   Esc).
4. A Lean-specific command whose key collided moved to the Lean extension's or VS Code's analogue
   where one exists (Toggle Infoview: `Cmd-Shift-Enter` only; Build Project: `Cmd-Shift-B` only;
   Problems: `Cmd-Shift-M` only; Show Hover: `Cmd-K Cmd-I` only), else to no key (Open
   Documentation, Pin / Unpin, Infoview Wider / Narrower, Sidebar: Refresh: menus, palette, the
   buttons).
5. Physical Control keys (`Binding.control`, F-2) for VS Code's Control keys: Go to Line
   (`Control-G`), Open Recent (`Control-R`), New Terminal (`Control-Shift-\``). A Control row comes
   before the Cmd row of the same letter, because a `.ctrl` row without `control` matches both.

The VS Code defaults were read from VS Code's installed workbench bundle where the key codes could
be decoded (Cmd-D, Cmd-L, Cmd-T, Cmd-Y, Cmd-] / Cmd-[, Cmd-0, Option-Shift-Up / Down, Cmd-Option-
Left / Right, Control-H, Control-Shift-\`, the `Cmd-K` chords `Cmd-P` / `Cmd-C` / `Cmd-U` / `Cmd-F`
/ `O` / `Cmd-I`); the rest (Cmd-O, Cmd-G / Cmd-Shift-G, Control-G, Cmd-E, F8, F9, F10, F12, Option-
Cmd-S / T, Cmd-N, Control-R, Cmd-K M / Cmd-T / Cmd-S / P / F) are VS Code for Mac's documented
defaults; they are registered through constants the bundle does not show by number.

## Before and after (the macOS app; every command that has an app key in either column)

| Command | id | before | after | |
|---|---|---|---|---|
| Change Language Mode | `changeLanguage` | — | Cmd-K M | changed |
| Close Other Tabs | `closeOtherTabs` | — | Cmd-Option-T | changed |
| Close Tab | `closeTab` | Cmd-W | Cmd-W |  |
| Copy | `copy` | Cmd-C | Cmd-C |  |
| Copy Line Up | `copyLineUp` | — | Option-Shift-Up | changed |
| Cursor Word Left | `wordLeft` | Option-Left | Option-Left |  |
| Cursor Word Right | `wordRight` | Option-Right | Option-Right |  |
| Cut | `cut` | Cmd-X | Cmd-X |  |
| Delete Word Left | `deleteWordLeft` | Option-Backspace | Option-Backspace |  |
| Delete Word Right | `deleteWordRight` | Option-Delete | Option-Delete |  |
| Duplicate Line | `duplicateLine` | Cmd-D | Option-Shift-Down | changed |
| Explorer: Rename… | `treeRename` | F2 | F2 |  |
| File: Close Folder | `closeWorkspace` | — | Cmd-K F | changed |
| File: Copy Path | `copyPath` | — | Cmd-K P | changed |
| File: New File | `newFile` | — | Cmd-N | changed |
| File: Open File… | `openFileDialog` | — | Cmd-O | changed |
| File: Open Recent… | `openRecent` | — | Ctrl-R | changed |
| File: Save | `save` | Cmd-S | Cmd-S |  |
| File: Save All | `saveAll` | — | Cmd-Option-S | changed |
| Find | `find` | Cmd-F | Cmd-F |  |
| Find All References | `references` | Shift-F12 | Shift-F12 |  |
| Find Next | `findNext` | F3 | F3, Cmd-G | changed |
| Find Previous | `findPrev` | Shift-F3 | Shift-F3, Cmd-Shift-G | changed |
| Find: Toggle Match Case | `findToggleCase` | Cmd-Option-C | Cmd-Option-C |  |
| Find: Toggle Regular Expression | `findToggleRegex` | Cmd-Option-R | Cmd-Option-R |  |
| Find: Toggle Whole Word | `findToggleWord` | Cmd-Option-W | Cmd-Option-W |  |
| Focus Next Pane | `focusNext` | F6 | F6 |  |
| Focus Previous Pane | `focusPrev` | Shift-F6 | Shift-F6 |  |
| Go Back | `back` | Ctrl--, Cmd-O | Ctrl-- | changed |
| Go Forward | `forward` | Ctrl-Shift-- | Ctrl-Shift-- |  |
| Go to Definition | `gotoDefinition` | F12, Cmd-] | F12 | changed |
| Go to File… | `quickOpen` | Cmd-P | Cmd-P |  |
| Go to Line… | `gotoLine` | Cmd-G | Ctrl-G | changed |
| Go to Symbol in File… | `outline` | Cmd-T, Cmd-Shift-O | Cmd-Shift-O | changed |
| Go: Open Documentation | `openDocs` | Cmd-Shift-D | — | changed |
| Help: Key Reference | `help` | — | Cmd-K Cmd-S | changed |
| Indent Line | `indentLines` | — | Cmd-] | changed |
| Infoview: Narrower | `infoviewNarrower` | Cmd-Option-Right | — | changed |
| Infoview: Pin/Unpin | `pinInfoview` | Cmd-K Cmd-P | — | changed |
| Infoview: Wider | `infoviewWider` | Cmd-Option-Left | — | changed |
| Lean: Build Project (lake build) | `build` | F7, Cmd-Shift-B | Cmd-Shift-B | changed |
| Lean: Restart Engine | `restartEngine` | Cmd-R | Cmd-R |  |
| Lean: Toggle Infoview | `toggleInfoview` | F9, Cmd-Shift-Enter | Cmd-Shift-Enter | changed |
| Markdown: Open Preview | `mdPreview` | Cmd-Shift-V | Cmd-Shift-V |  |
| Markdown: Open Preview to the Side | `mdPreviewSide` | Cmd-K V | Cmd-K V |  |
| Move Line Down | `moveLineDown` | Option-Down | Option-Down |  |
| Move Line Up | `moveLineUp` | Option-Up | Option-Up |  |
| Next Problem | `nextDiag` | F8, Cmd-E | F8 | changed |
| Next Tab | `nextTab` | Cmd-PgDn | Cmd-Option-Right | changed |
| Outdent Line | `outdentLines` | — | Cmd-[ | changed |
| Paste | `paste` | Cmd-V | Cmd-V |  |
| Preferences: Color Theme… | `colorTheme` | — | Cmd-K Cmd-T | changed |
| Previous Problem | `prevDiag` | Shift-F8 | Shift-F8 |  |
| Previous Tab | `prevTab` | Cmd-PgUp | Cmd-Option-Left | changed |
| Quick Fix… | `quickFix` | Option-Enter, Cmd-. | Option-Enter, Cmd-. |  |
| Quit | `quit` | Cmd-Q | Cmd-Q |  |
| Redo | `redo` | Cmd-Y, Cmd-Shift-Z | Cmd-Y, Cmd-Shift-Z |  |
| Redraw Screen | `redraw` | Cmd-L | — | changed |
| Rename Symbol | `rename` | F2 | F2 |  |
| Replace | `findReplace` | Cmd-Option-F, Ctrl-H | Cmd-Option-F | changed |
| Replace All | `replaceAll` | Cmd-Option-Enter | Cmd-Option-Enter |  |
| Search: Find in Files… | `findInFiles` | Cmd-Shift-F, Cmd-K Cmd-F | Cmd-Shift-F | changed |
| Search: Replace in Files… | `replaceInFiles` | Cmd-Shift-H | Cmd-Shift-H |  |
| Select All | `selectAll` | Cmd-A | Cmd-A |  |
| Show All Commands | `palette` | F1, Cmd-Shift-P | F1, Cmd-Shift-P |  |
| Show Context Menu | `contextMenu` | Shift-F10 | Shift-F10 |  |
| Show Hover | `hover` | F4, Cmd-K Cmd-I | Cmd-K Cmd-I | changed |
| Sidebar: Refresh | `refreshTree` | F5 | — | changed |
| Terminal: New Shell | `newTerminal` | — | Ctrl-Shift-` | changed |
| Toggle Line Comment | `toggleComment` | Cmd-/, Cmd-K Cmd-C, Cmd-K Cmd-U | Cmd-/ | changed |
| Trigger Completion | `completion` | Ctrl-Space | Ctrl-Space |  |
| Undo | `undo` | Cmd-Z | Cmd-Z |  |
| View: Focus First Editor Group | `focusGroup1` | Cmd-1, Cmd-K 1 | Cmd-1, Cmd-K 1 |  |
| View: Focus Other Editor Group | `focusOtherGroup` | Cmd-K O | — | changed |
| View: Focus Second Editor Group | `focusGroup2` | Cmd-2, Cmd-K 2 | Cmd-2, Cmd-K 2 |  |
| View: Join Editors | `joinEditors` | Cmd-K J | Cmd-K J |  |
| View: Problems | `problems` | F10, Cmd-Shift-M | Cmd-Shift-M | changed |
| View: Reset Zoom | `zoomReset` | Cmd-0 | — | changed |
| View: Split Editor Right | `splitEditor` | Cmd-\ | Cmd-\ |  |
| View: Toggle Panel | `togglePanel` | Cmd-J | Cmd-J |  |
| View: Toggle Sidebar | `toggleSidebar` | Cmd-B | Cmd-B |  |
| View: Toggle Terminal | `toggleTerminal` | Option-`, Ctrl-` | Option-`, Ctrl-` |  |
| View: Zoom In | `zoomIn` | Cmd-= | Cmd-= |  |
| View: Zoom Out | `zoomOut` | Cmd-- | Cmd-- |  |

(`Ctrl-` here is the Control key, as the app shows it; `Option-` is Alt.)

## Deliberate departures from VS Code for Mac

* **`Option-\`` toggles the terminal** as well as VS Code's `Control-\``: VS Code leaves it unbound
  (on a US layout it is the grave dead key; IDEiL's decoder already handles that, F-2), so it
  collides with nothing.
* **`Cmd-R` restarts the Lean engine** (Lean-specific): VS Code for Mac has no editor default on
  it (its `Cmd-R` bindings are in its terminal, chat and test views, which IDEiL does not have).
* **`Cmd-Shift-Enter` toggles the infoview**: the Lean 4 extension's key in VS Code (VS Code
  without it: Insert Line Above, which IDEiL does not have).
* **`Option-Enter` is Quick Fix** besides VS Code's `Cmd-.`: VS Code binds `Option-Enter` only
  inside its find widget (select all matches, which IDEiL does not have) and in views IDEiL does not
  have; IDEiL's terminal and status bar name `Alt-Enter` for Quick Fix.
* **Explorer rename stays `F2`**: VS Code for Mac renames with `Enter` and opens with
  `Cmd-Down`. IDEiL's Explorer opens the selected file with `Enter` in both shells (one tree
  code), and that is kept.
* **`Cmd-K 1`, `Cmd-K 2`, `Cmd-K J`, `Cmd-K V`** stay (IDEiL's; no VS Code default on them).
* **Reset Zoom has no key**: VS Code's is `Cmd-Numpad0`; the decoder does not tell the keypad's 0
  from the main row's, and `Cmd-0` is VS Code's Focus Side Bar.
* **`Cmd-Shift-[` / `Cmd-Shift-]`** (VS Code's second keys for the previous / next editor) are not
  added: the key event for a shifted bracket is layout-dependent; `Cmd-Option-Left / Right` are.
* **`Cmd-,` does nothing**: IDEiL has no settings editor (its settings are in the gear's menu and
  `~/.config/ideil/`).
* **Copy Line Up / Down and Indent / Outdent are not in a menu** (VS Code has them in its Selection
  menu, which IDEiL does not have): the palette and the keys.

## Where it shows

The key map is the only source: the menus' key equivalents (`Menu.keyEquiv`), the palette's hints,
Help ▸ Key Reference (`KeyMap.helpLines`) and the manual's generated Key and Command References
(`scripts/docs-reference.sh`) follow it. The User Guide's prose, `docs/FEATURES.md` (19 new key
rows, 3 command rows) and the GUI scripts (`F9` → `s-S-Enter`, `F10` → `s-S-m`, `F4` → `s-k s-i`,
the infoview pin from the palette) were updated by hand. The registry dump (`ideil-features`) now
merges rows that share a label and a command (Go to Line's `Ctrl-G` is a macOS Control row and the
terminal's row), so the Key Reference shows the terminal's `Ctrl-G` again.

## Tests

`LeanTests/WebToolbarKeyRegressions.lean` "the macOS app's keys": each key typed as the app receives it (Cmd sets
Ctrl and Cmd; Control alone sets Ctrl) reaches its command or nothing (59 keys); the terminal's
keys; the labels and the menu key specs (`⌘O`, `⌃G`, `⌘G`, `⌃R`); Copy Line Up, Indent, Outdent on
buffers; `Option-Shift-Down` and `Cmd-]` through the reducer (not taken by the text keys); the
`Cmd-[` decoding. The real-input confirmation on the bundled app is in `docs/status/WP6-F5.md`.
