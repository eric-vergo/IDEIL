# WP2-P1: commands, key map, quick pick

What was built against docs/PLAN-2.md ("Key map") and docs/plan2/editor.md section 3, and where
it differs.

## Moved keys

| key | before | now | replacement for the old meaning |
|---|---|---|---|
| Ctrl-G | toggle goals pane | Go to Line… (QuickPick line mode) | F9 (Toggle Infoview) |
| Ctrl-B | lake build | Toggle Sidebar (WP-B's `toggleSidebar`) | F7 (GUI also Ctrl-Shift-B) |
| F1 | toggle help box | Command palette (GUI also Ctrl-Shift-P) | palette entry "Help: Key Reference" |
| Ctrl-H (0x08) | toggle help box | Backspace (TUI decoder, QA2-08) | F1, then "Help: Key Reference" |
| Ctrl-E / F8 | next build error | Next Problem (`nextDiag`; still the next build error until P4) | unchanged |
| Ctrl-PgUp/PgDn | `modKey` (WP2-C) | `KeyMap` → `prevTab`/`nextTab` | unchanged behaviour |
| Ctrl-Left/Right | `modKey` word motion | `KeyMap` → `wordLeft`/`wordRight` | unchanged behaviour |
| Ctrl-Shift-Left/Right | select by word (WP2-C) | sidebar narrower/wider; select by word while the sidebar is hidden | (below 100 columns, i.e. today's default, unchanged) |
| Shift-F6 | focus backwards (`updateCore` special case) | `KeyMap` → `focusPrev` | unchanged behaviour |
| ESC b / ESC f | Esc, then the letter | word left / right (Terminal.app's Option-arrows) | |
| ESC d, ESC Backspace, Alt-Delete | Esc, then the key | delete word right / left | |
| ESC Enter (Alt-Enter) | Esc, then Enter | Replace All (not available until P4) | |
| Alt-Up/Down, Ctrl-Shift-Up/Down | plain Up/Down (modifiers dropped) | Move Line Up/Down (not available until P2) | |
| Alt-Left/Right, Ctrl-O | plain Left/Right / nothing | Go Back / Forward (not available until P7) | |
| Ctrl-K | nothing | chord prefix (`Ctrl-K Ctrl-P` pin, `Ctrl-K Ctrl-I` hover, `Ctrl-K Ctrl-C/U` comment) | |
| F2, F3, Shift-F3, F4, F5, F10, F12, Shift-F12, Shift-F8, Ctrl-F, Ctrl-P, Ctrl-T, Ctrl-D, Ctrl-], Ctrl-Space, Ctrl-/ | nothing | the commands of the PLAN-2 key map | |

Unchanged: Ctrl-S/Q/Z/Y/X/C/V/A/W/L/R, F6, Alt-1..9 (still `modKey`, only with 2+ tabs), the
movement keys, Esc (closes the topmost thing: quick pick / popup, a pending chord, then
selection → build panel → message; P4/P7 add their layers in front).

## Deviations

1. **Four extra constructors** in the closed `Command`: `saveAll` (WP2-C's `Cmd.saveAll` had no
   command; palette only, no key), `focusPrev` (Shift-F6), `sidebarNarrower`/`sidebarWider`
   (Ctrl-Shift-Left/Right; editor.md's table has the binding but no constructor).
2. **Where `Command.run` lives.** `Commands.lean` only declares the inductive, `all`, `title`
   (no imports, so `State` can refer to commands). `Ideil/UI/Run.lean` defines
   `Command.run c s` = the first `some` of `Command.handlers : List CommandHandler`, else
   `message := "Not available yet: <title>"`. Core handlers are `RunCore.handle`
   (`Ideil/UI/RunCore.lean`). A later package writes its own `handle` in its `Run*.lean` and adds
   one line (import + list entry) to `Run.lean`; a handler earlier in the list overrides a later
   one (P4's `nextDiag` goes before `RunCore.handle`).
3. **`Update.lean` split.** The reducer's building blocks (edits, tabs, focus, `paneKey`,
   `promptKey`, `normalKey`, mouse, `modKey`) moved to `Ideil/UI/Reduce.lean` (a `git mv`, so
   history follows), because command handlers need them and `Update.lean` needs
   `Command.run`. `Update.lean` keeps the module name and the public `update`/`updateKey`, and
   now holds the dispatch: capturing modes → overlay → chord / `KeyMap.lookup` → `modKey` →
   `normalKey`/`paneKey`. `updateKey s k` is `keyEvent s k {}`.
4. **`normalKey` lost its bound cases** (Ctrl-S/Q/A/C/X/V/W/Z/Y/L/R, F6, Ctrl-G, Ctrl-H, F1,
   Ctrl-B, Ctrl-E, F8): they are commands now. It keeps the text-editing keys and Esc.
5. **Key matching.** For `.ctrl c` keys only Shift and Alt are compared (the terminal sends a
   bare control byte, the GUI sets `mods.ctrl` too). GUI-only rows (`gui := true`) are in the
   same table; `keysFor` marks them "(GUI)", `tuiKeysFor` leaves them out (palette and key
   reference in the TUI show terminal keys).
6. **GUI Ctrl-- is zoom out**, not "back" (editor.md lists both; PLAN-2's "GUI Ctrl-= / - / 0
   zoom" wins). Zoom keys need P8's Ctrl-symbol decoding to arrive at all.
7. **Decoder additions** beyond 0x08 (`Ideil/Term/Input.lean`): 0x00 → `.ctrl ' '`
   (Ctrl-Space), 0x1d → `.ctrl ']'`, 0x1f → `.ctrl '/'`, `ESC DEL` → Backspace+Alt, `ESC CR` →
   Enter+Alt. Like `ESC <char>` (WP2-A), Esc followed by Backspace/Enter inside one read is
   now one Alt key; the pty harness pauses after a bare Esc.
8. **Implemented beyond the brief's list:** `wordLeft/Right` and `deleteWordLeft/Right` use
   WP-C's `Buffer.wordLeft/Right` (P2 may swap in the Lean-identifier rules). `outline` opens
   quick open with `@` (symbols mode: "Outline: not available yet").
9. **Key reference.** `KeyMap.helpLines` (re-exported as `View.helpLines`) is generated from
   the table: title row `IDEIL keys (Esc closes, Up/Down scroll)`, one `keys  title` row per
   command with terminal keys, then the legend. It no longer fits 24 rows, so it scrolls
   (`State.helpScroll`; Up/Down/PgUp/PgDn/Home); the title row stays. `helpLinesCompact` is
   gone (QA1-17 is covered by the title row plus `Ctrl-R` being in the first rows).
10. **Quick pick.** `Overlay.quickPick (q : QuickPickState)` is a new constructor next to WP-B's
    `prompt` (kept, with `promptKey`, for P4's find bar). The box: centred, `min 70 (cols-4)`
    wide, top border, title row, `> query` row, up to 12 item rows. Mode switching on `>`/`@`/`:`
    is computed from the query (`effMode`) when the box was opened as quick open, so Backspace
    over the prefix returns to files. Line mode previews the cursor as you type; Esc restores
    `previewOrigin?`; Enter on an item that does not jump also restores it. While the box is open
    only Ctrl-Q (quit) and F1 (toggle palette) act outside it; other keys are ignored.
11. **Fuzzy.** Empty query keeps `Command.all` order (no length tie-break), so the palette opens
    with File: Save, Quit, Undo, ...
12. **Strings mentioning Ctrl-B** were updated to F7: `BuildPanel` header (`F7 rebuild, Esc
    hides`), the "No build output (F7 builds)" message, and `Ideil/Project/Setup.lean`'s
    `imports not built: run build (F7)` (`tests/pty/test_project.py` follows).

## Not done / for later packages

- `IdeilGui/Main.lean`'s `IDEIL_GUI_DEMO` keys still end with Ctrl-G, which now opens the
  go-to-line box in the demo screenshot (P8 owns the demo; it should send F9).
- The palette and the key reference show `tuiKeysFor` (terminal keys) in both shells; P8 may
  show `keysFor` (with the GUI extras) in the GUI.
- `tests/harness/keys.mjs` (Playwright) got the same new key names as `harness_py.py`.
