# Themes (WP3-U10a)

IDEIL's colours are data: a `ThemeSpec` (`Ideil/UI/ThemeSpec.lean`) gives every `ThemeSlot`
(`Ideil/UI/ThemeSlot.lean`, 74 slots) a style. Built-in presets: **Dark+** (the default; the GUI
uses its own chrome variant), **Dark (16 colours)** (picked automatically on a 16-colour
terminal) and **Light+** (VS Code Light+).

## Choosing a theme

- Palette: `Preferences: Color Theme…` (a list of the presets, plus `Custom (theme.conf)` when
  a theme file was read), `Preferences: Light Theme`, `Preferences: Dark+ Theme (Reset)`,
  `Preferences: Dark 16-Colour Theme`, `Preferences: Custom Theme (theme.conf)`,
  `Preferences: Save Theme` (writes the current theme to the theme file). Changes apply at once
  to every tab and pane, in both shells.
- `IDEIL_THEME` at launch:
  - unset: `~/.config/ideil/theme.conf` if it exists, else Dark+;
  - `off`: Dark+, no file is read or written (the test harness default);
  - `dark` / `light`: that preset (the file is still offered as Custom);
  - a path: that file instead of `~/.config/ideil/theme.conf` (read at launch, written by Save).

## Theme editor (WP3-U10b)

`Preferences: Color Theme Editor` (palette; "Edit theme…" at the end of the Color Theme list;
View > Color Theme Editor in the macOS menu bar) opens a read-only `Color Theme` tab:

- **Left: the slots**, under their group headers, one row each: `key ■ #569CD6 ■ #264F78 BIUR`
  (foreground swatch and colour, background swatch and colour, `·` for the terminal default; the
  lit flags Bold / Italic / Underline / Reverse). The top row has `[Save] [Reset] [Light+]` and
  the theme's name. Up / Down / PgUp / PgDn move (the status bar's `Ln N` is the slot's number).
- **Right: a live sample** (`tests/fixtures/theme_sample.lean`: a docstring, an attribute,
  keywords, a comment, a string with interpolation, a number, a char, a `sorry`, an error, an
  `#eval`) drawn by the editor's own row renderer with a selection, git marks, a warning and an
  error (markers, underlines, error lens), then a mini infoview (a goal with coloured terms) and
  a status strip. Every change shows at once there and in every other tab.
- **Keys on the list**: Enter opens the colour picker on the foreground, `b` on the background;
  `i` / `u` toggle italic / underline; `d` sets the foreground to the terminal default, `D`
  the background (round 4 W5); Ctrl-S saves; Esc closes the tab. "Preferences: Reset Theme" (or `[Reset]`) goes back to the
  built-in Dark+.
- **The picker** (a box under the slot): a 24-cell hue strip (`▲` marks the hue), a 16 × 8
  saturation (left → right) / lightness (white on top, black at the bottom) grid (`◆` marks the
  colour), `R G B #hex` fields, the flags and new / old swatches. Tab moves between the parts;
  Left / Right adjust the focused one (hue: 15°, Shift 1°; grid: one column, Shift 1 %; R / G / B:
  ±1, Shift ±16; flags: choose one, Space toggles it); Up / Down move in the grid or between parts;
  typing six hex digits sets the colour; Enter keeps the colour and closes, Esc puts back the
  colour the picker opened with. With the mouse: click or drag on the strip and the grid, click
  a field or a flag; a click outside the box closes it (keeping the colour).
- **Mouse (round 4 W5)**: everything on the page also works by mouse.
  - The wheel scrolls the slot list (the selection stays where it is; a movement key brings it
    back into view). A click anywhere on a slot row selects it; a double click (or a click on a
    swatch) opens its picker; a click on a `BIUR` letter toggles that flag.
  - The list's last row is the **slot action row** for the selected slot:
    `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]` (pick the foreground / background, set it to
    the terminal default, toggle a flag; lit flags in the accent colour). On a background-only
    slot the two foreground controls are dim and do nothing. A list narrower than 44 columns
    shows the controls that fit.
  - A click on the **sample** selects the slot that paints the cell under the pointer (a keyword
    → `token.keyword`, `oops` → `diag.error`, the selection → `editor.selection`, the gutter's
    `W` → `diag.warning`, `⊢` → `infoview.turnstile`, the status strip → `chrome.status`, …;
    the message says `<slot> — from the sample`); a double click opens its foreground picker.
    The pointer is a hand over every clickable cell (rows, sample cells, controls) in the GUI.
  - In the picker: the R / G / B fields read `◂R 86 ▸`: a click on `◂` / `▸` takes 1 off / adds 1
    (Shift: 16). Row 14 has `[OK]  [Cancel]  [Default]` (apply; put back the colour the picker
    opened with; set this colour to the terminal default and close). The title row ends in
    `[✓][✗]` (OK / Cancel), also in the 13-row compact box of a small window, which keeps the
    flags row and drops the buttons row. The wheel adjusts what is under it: the hue strip by
    15° (Shift 1°), the grid by one lightness row (Shift: one saturation column), an R / G / B
    field by 1 (Shift 16); wheel down acts as Right / Down.
- **Saving**: `[Save]`, Ctrl-S on the tab, or `Preferences: Save Theme` while the tab is active
  write `~/.config/ideil/theme.conf` (the `IDEIL_THEME` path when it is one), even when
  `IDEIL_THEME=off` (only the editor's Save does; elsewhere `off` still writes nothing). Nothing
  is written until you save.

## File format

One `key = value` per line; blank lines and lines starting with `#` are ignored; slots missing
from the file keep their Dark+ style. A line with an unknown key, an unknown word or a bad colour
(`#GGGGGG`, `#12345`, `idx:` above 255, `std:`/`bright:` above 7, a negative `radius`) is ignored
as a whole, and the editor says so once at launch: `theme.conf: N lines ignored (first: line K)`
(F-4). An edited theme is named `<preset> (edited)`.

```
name = Dark+
radius = 6
token.keyword = #569CD6 bold
editor.selection = fg:default bg:#264F78
chrome.status = reverse
editor.text = default
```

- `name`: the theme's name; `radius`: GUI corner radius in points (0 = square).
- A style is a list of words: a bare colour (the foreground), `fg:<colour>`, `bg:<colour>`,
  and the flags `bold`, `italic`, `underline`, `reverse`. `default` alone is the plain style.
- Colours: `#rrggbb` (24-bit; quantised on 256/16-colour terminals), `idx:N` (xterm 256
  palette), `std:N` / `bright:N` (the 16 ANSI colours, N = 0..7), `default` (the terminal's or
  the GUI's own colour).
- Colour-only slots read one component: the **background** of `editor.currentLineBg`,
  `editor.trailingWsBg`, `editor.bracketMatchBg`, `editor.findMatchBg`, `editor.findCurrentBg`,
  `chrome.tabActiveBg`, `chrome.tabInactiveBg`, `chrome.sidebar`, `git.diffAddedBg`,
  `git.diffRemovedBg`; the **foreground** of `editor.abbrevFg`, `chrome.borderLine`,
  `chrome.tabUnderline`, `panel.edge`, `panel.findEdge`, `diag.message*`.
- When `editor.text` has explicit colours (Light+), every cell left at the default colours is
  painted with them, so no pane shows the terminal's own background.
- WP3-U9 draws three of the former *later* slots (no new slot): `chrome.borderActive` (a border
  being dragged, terminal), `chrome.commandBar` (the command bar's centre box) and `chrome.accent`
  (the bar's active layout glyphs; the GUI's thick line on a dragged border); `radius` is the corner
  radius of the GUI's rounded boxes (tabs, hover, completion, quick pick, context menu, bar; 0 = square).
- Slots marked *later* are in the file (and the theme editor) but not drawn yet: `editor.indentGuide`,
  `editor.currentLineBorder`, `chrome.borderActive`, `chrome.commandBar`, `chrome.accent`,
  `chrome.breadcrumbFg`, `chrome.success`, `infoview.*`, `git.*`.
- Drawn since WP3-U4: `panel.progress` (the gutter's `▎` from the line elaboration is at down to
  the end of the file; Dark+ `#E09030`, 16 colours `std:3`, Light+ `#B86E00`) and `diag.lens*`
  (the error lens text after a line: the whole style is used, italic included; Dark+
  `#F14C4C`/`#CCA700`/`#3794FF italic`, 16 colours `bright:1`/`std:3`/`std:4 italic`, Light+
  `#C72E0F`/`#9A6E00`/`#1A85FF italic`). A theme file saved before U4 keeps its (non-italic,
  blue progress) values for these slots.
- Drawn since WP3-U6: `git.added` (tree ` A` / ` ?`, gutter `▎` on added lines), `git.modified`
  (tree ` M` / ` R`, gutter `▎` on modified lines) and `git.deleted` (tree ` D` / ` !`, gutter
  `▔` where lines were deleted); only the foreground is used. Dark+ `#81B88B` / `#E2C08D` /
  `#C74E39`, 16 colours `std:2` / `std:3` / `bright:1`, Light+ `#587C0C` / `#895503` / `#AD0707`.
- Drawn since WP3-U7: `git.diffAddedBg` (the right line of added / changed rows of a diff tab) and
  `git.diffRemovedBg` (the left line of removed / changed rows); only the background is used.
  Dark+ `#373D29` / `#4B1818`, 16 colours `std:2` / `std:1`, Light+ `#E6F2CA` / `#FFCCCC`.
  `editor.currentLineBorder`, `chrome.breadcrumbFg`, `chrome.success`, `infoview.*`, `panel.progress`, `diag.lens*`, `git.*`.
- Since WP3-E2b the infoview's goal text is coloured by the delaborator's spans, with the
  existing token slots (no new slot): a constant (`Nat`, `Nat.succ`, the head of `f x`) is
  `semantic.function`, a local (`n`, `h`, bound variables) `semantic.variable`, a keyword (`∀`, `fun`,
  `let`…) and a sort (`Prop`, `Type u`) `token.keyword`, a numeric literal `token.number`, a
  metavariable (`?m.5`) the foreground of `infoview.stale`; other text (`=`, `+`, parentheses)
  keeps the row's style (targets stay bold `⊢` cyan). Only the foreground (and bold/italic) of a
  token slot is used, so the selected row's reverse video still works. `chrome.success` is the
  `Goals accomplished ✓` row. `infoview.goal`/`hyp`/`turnstile`/`case` are still *later*. The
  16-colour terminal quantises these colours through the theme like the editor's tokens.

- Drawn since WP3-U8 (no new slot): `chrome.breadcrumbFg` (the breadcrumbs row's directories and
  separators; the file name and symbols use `editor.text`; Dark+ `#A9A9A9`, 16 colours grey,
  Light+ `#616161`), `editor.indentGuide` (the `│` guides; Dark+ `#404040`, 16 colours grey,
  Light+ `#D3D3D3`), `chrome.success` (also the gutter's `✓` declaration mark, bold; `?`/`!` use
  `diag.warning`'s and `✗` `diag.error`'s foreground, `⟳` `chrome.dim`), `chrome.accent` (the
  infoview's `n goals`, its active `⌖ ‖` buttons and `[ Restart File ]`, the current OUTLINE row,
  the GUI's active panel tab underline). The GUI's Dark+ status bar is now `#CCCCCC` on `#181818`
  (`chrome.status`, part of the GUI overlay; the terminal keeps reverse video).
- Round 5 V1 (pixel chrome): the GUI's status bar is drawn in points (`Ideil/UI/PxChrome.lean`) with
  the same slot: `chrome.status` gives the band's background and the text and icon colour
  (`reverse` swaps them, as in cells); the strip between the last cell row and the band takes
  `editor.text`'s background. The pixel primitives take an alpha (`ChromeOp`, 0–255), so a VS Code
  `#RRGGBBAA` colour can be drawn as is there (V2); cell colours stay opaque.

`Preferences: Save Theme` writes every slot, so a saved file is the complete theme.

## Keys

### Editor

| key | slot |
|---|---|
| `editor.text` | `editor` |
| `editor.gutter` | `gutter` |
| `editor.gutterCurrent` | `gutterCurrent` |
| `editor.currentLineBg` | `currentLineBg` |
| `editor.selection` | `selection` |
| `editor.trailingWsBg` | `trailingWsBg` |
| `editor.bracketMatchBg` | `bracketMatchBg` |
| `editor.findMatchBg` | `findMatchBg` |
| `editor.findCurrentBg` | `findCurrentBg` |
| `editor.abbrevFg` | `abbrevFg` |
| `editor.indentGuide` | `indentGuide` |
| `editor.currentLineBorder` | `currentLineBorder` |

### Tokens

| key | slot |
|---|---|
| `token.keyword` | `tokKeyword` |
| `token.hashCommand` | `tokHashCommand` |
| `token.comment` | `tokComment` |
| `token.docComment` | `tokDocComment` |
| `token.string` | `tokString` |
| `token.interp` | `tokInterp` |
| `token.char` | `tokChar` |
| `token.number` | `tokNumber` |
| `token.attribute` | `tokAttribute` |
| `token.sorry` | `tokSorry` |
| `token.symbol` | `tokSymbol` |
| `token.ident` | `tokIdent` |
| `token.text` | `tokText` |

### Semantic

| key | slot |
|---|---|
| `semantic.function` | `semFunction` |
| `semantic.variable` | `semVariable` |
| `semantic.property` | `semProperty` |

### Chrome

| key | slot |
|---|---|
| `chrome.tabBar` | `tabBar` |
| `chrome.tabActive` | `tabActive` |
| `chrome.tabActiveBg` | `tabActiveBg` |
| `chrome.tabInactiveBg` | `tabInactiveBg` |
| `chrome.tabUnderline` | `tabUnderline` |
| `chrome.border` | `border` |
| `chrome.borderLine` | `borderLine` |
| `chrome.borderActive` | `borderActive` |
| `chrome.header` | `header` |
| `chrome.dim` | `dim` |
| `chrome.status` | `status` |
| `chrome.confirm` | `confirm` |
| `chrome.popup` | `popup` |
| `chrome.popupSel` | `popupSel` |
| `chrome.promptBorder` | `promptBorder` |
| `chrome.helpBorder` | `helpBorder` |
| `chrome.commandBar` | `commandBar` |
| `chrome.accent` | `accent` |
| `chrome.breadcrumbFg` | `breadcrumbFg` |
| `chrome.success` | `success` |
| `chrome.sidebar` | `sidebar` |

### Infoview

| key | slot |
|---|---|
| `infoview.goal` | `infoGoal` |
| `infoview.hyp` | `infoHyp` |
| `infoview.turnstile` | `infoTurnstile` |
| `infoview.case` | `infoCase` |
| `infoview.stale` | `infoStale` |

### Panel

| key | slot |
|---|---|
| `panel.header` | `panelHeader` |
| `panel.selection` | `panelSel` |
| `panel.error` | `panelError` |
| `panel.edge` | `panelEdge` |
| `panel.findEdge` | `findEdge` |
| `panel.progress` | `progress` |

### Diagnostics

| key | slot |
|---|---|
| `diag.error` | `diagError` |
| `diag.warning` | `diagWarning` |
| `diag.info` | `diagInfo` |
| `diag.messageError` | `msgError` |
| `diag.messageWarning` | `msgWarning` |
| `diag.messageInfo` | `msgInfo` |
| `diag.lensError` | `lensError` |
| `diag.lensWarning` | `lensWarning` |
| `diag.lensInfo` | `lensInfo` |

### Git

| key | slot |
|---|---|
| `git.added` | `gitAdded` |
| `git.modified` | `gitModified` |
| `git.deleted` | `gitDeleted` |
| `git.diffAddedBg` | `diffAddedBg` |
| `git.diffRemovedBg` | `diffRemovedBg` |
