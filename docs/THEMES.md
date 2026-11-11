# Themes (WP3-U10a)

IDEiL's colours are data: a `ThemeSpec` (`Ideil/UI/ThemeSpec.lean`) gives every `ThemeSlot`
(`Ideil/UI/ThemeSlot.lean`, 188 slots; 74 before round 5 V2) a style. Built-in presets (round 5
V2): **Dark 2026** (VS Code's default dark theme; the default of the GUI and of a truecolour
terminal), **Dark Modern**, **Dark+** (the default before V2; the GUI uses its own chrome
variant; the default on a 256-colour terminal), **Dark (16 colours)** (picked automatically on a
16-colour terminal), **Light+** and **Light 2026** (VS Code's).

## Choosing a theme

- Palette: `Preferences: Color Theme…` (a list of the presets, plus `Custom (theme.conf)` when
  a theme file was read), `Preferences: Light Theme`, `Preferences: Dark 2026 Theme (Reset)` (the
  built-in default; it was `Preferences: Dark+ Theme (Reset)` before V2), `Preferences: Dark+
  Theme`, `Preferences: Dark Modern Theme`, `Preferences: Light 2026 Theme` (round 5 V2),
  `Preferences: Dark 16-Colour Theme`, `Preferences: Custom Theme (theme.conf)`,
  `Preferences: Save Theme` (writes the current theme to the theme file). Changes apply at once
  to every tab and pane, in both shells.
- `IDEIL_THEME` at launch:
  - unset: `~/.config/ideil/theme.conf` if it exists, else the built-in default (Dark 2026 in the
    GUI and on a truecolour terminal, Dark+ on 256 colours, Dark (16 colours) on 16);
  - `off`: the built-in default, no file is read or written (the test harness default);
  - `dark` / `light`: the built-in default / Light+ (the file is still offered as Custom);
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
  the background (round 4 W5); Ctrl-S saves; Esc closes the tab. "Preferences: Reset Theme" (or
  `[Reset]`) goes back to the built-in default (`State.darkPreset`: Dark 2026 in the GUI and on a
  truecolour terminal, Dark+ on 256 colours, Dark (16 colours) on 16).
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
from the file keep their Dark+ style (so a file saved before V2, without the 114 V2 keys, loads
unchanged and gets Dark+'s values for them). A line with an unknown key, an unknown word or a bad colour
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

## Dark 2026 and the VS Code presets (round 5 V2)

**Dark 2026**, **Dark Modern** and **Light 2026** are VS Code's themes, slot for slot:
`scripts/gen-theme-vscode.py --refresh` reads the VS Code installed on the Mac (the theme files of
`extensions/theme-defaults/themes` with their `include` chain, the colour-registry defaults compiled
into the workbench for keys a theme leaves out, the git extension's colours, and the Lean 4
extension's grammar scopes matched against the themes' TextMate rules the way VS Code does) into a
vendored snapshot, `vendor/vscode-theme/vscode-<version>.json`; the script writes
`Ideil/UI/ThemeVsCode.lean` from the product's snapshot (1.146.0, the same values as 1.145.2) and
`--check` compares the two, so a VS Code update changes nothing until a snapshot is adopted
(`docs/decisions/WP6-X2-theme-sync.md`). Colours with
an alpha (`#RRGGBBAA`) are blended onto the background the role sits on (the editor's for editor
overlays, the sidebar's for list rows, the status bar's for status items; the table's `base`),
because a cell colour is opaque. Sources and deviations: `docs/decisions/WP5-V2-dark-2026.md`.

- Lean tokens get what VS Code shows for Lean in Dark 2026: keywords, `#check`-style commands,
  `Type`/`Prop`/`Sort` and the `{`…`}` of `s!` strings `#FF7B72` (`keyword` / `storage.type`),
  comments and doc comments `#8B949E`, strings and chars `#A5D6FF`, numbers `#B5CEA8`
  (`constant.numeric` from Dark (Visual Studio) is more specific than Dark 2026's `constant`),
  attributes `@[…]` `#569CD6` (`storage.modifier`, also from Dark (Visual Studio)), `sorry` `#FFA198`
  italic (`invalid.illegal`); semantic tokens (on in Dark 2026): functions / constants `#D2A8FF`,
  variables and properties `#C9D1D9`. No token is bold (VS Code draws none bold).
- The slots the old presets have no VS Code value for got one: Dark+ and Light+ take VS Code's
  Dark+ / Light+, but keep IDEiL's yellow cursor and the GUI's former 16 ANSI colours, so they
  draw as before. A role VS Code leaves undrawn in a theme (no colour at all, e.g. Dark Modern's
  `editor.lineHighlightBackground`, Dark+'s `tab.hoverBackground`) is `default` there.
- The terminal (truecolour) starts in its own **Dark 2026**: Dark 2026's token, semantic and
  editor-overlay colours (selection, find, bracket, indent guides, lens, git, diff, accent) on
  Dark+'s terminal structure: the terminal's own editor colours, reverse-video bars, the 16 ANSI
  colours for diagnostics. `Preferences: Color Theme…` still offers the full GUI palette.
- The GUI backend takes its former constants from the theme (`IdeilGui/Palette.lean`): the
  default cell colours and the window's clear colour from `editor.text`, the cursor from
  `editor.cursor`, an undecorated line from `chrome.borderLine`, `std:N` / `bright:N` from
  `terminal.*` (VS Code's `terminal.ansi*`).
- Most V2 slots are for the chrome round 5 V3 draws (activity bar, tab hover and borders, lists,
  inputs, buttons, badges, scrollbar slider states, menus, widgets, notifications, peek, …); they are
  in the file and the theme editor already.

The Dark 2026 table (generated; `LeanTests/V2Theme.lean` checks that this block equals
`ThemeVsCode.markdown ThemeVsCode.dark2026Rows`). `tm:<scope>` is a Lean grammar scope; `reg`
the colour-registry default; an arrow the blended value the preset uses:

<!-- dark2026 table begin -->
| key | VS Code fg / bg | fg | bg | flags | from (fg / bg) |
|---|---|---|---|---|---|
| `editor.text` | `editor.foreground` / `editor.background` | `#BBBEBF` | `#121314` | — | 2026-dark / 2026-dark |
| `editor.gutter` | `editorLineNumber.foreground` / `editorGutter.background` | `#858889` | `#121314` | — | 2026-dark / 2026-dark |
| `editor.gutterCurrent` | `editorLineNumber.activeForeground` / — | `#BBBEBF` | — | — | 2026-dark / — |
| `editor.currentLineBg` | — / `editor.lineHighlightBackground` | — | `#242526` | — | — / 2026-dark |
| `editor.selection` | — / `editor.selectionBackground` | — | `#276782DD` → `#245C73` | — | — / 2026-dark |
| `editor.trailingWsBg` | — / `alpha:errorForeground:40` | — | `#F4877140` → `#4B302B` | — | — / errorForeground (2026-dark) at alpha 40 |
| `editor.bracketMatchBg` | — / `editorBracketMatch.background` | — | `#3994BC55` → `#1F3E4C` | — | — / 2026-dark |
| `editor.findMatchBg` | — / `editor.findMatchHighlightBackground` | — | `#27678280` → `#1D3D4B` | — | — / 2026-dark |
| `editor.findCurrentBg` | — / `editor.findMatchBackground` | — | `#27678290` → `#1E4252` | — | — / 2026-dark |
| `editor.abbrevFg` | `textLink.foreground` / — | `#48A0C7` | — | — | 2026-dark / — |
| `editor.indentGuide` | `editorIndentGuide.background1` / — | `#8384854D` → `#343536` | — | — | 2026-dark / — |
| `editor.currentLineBorder` | `editor.lineHighlightBorder` / — | `#282828` | — | — | reg / — |
| `editor.indentGuideActive` (V2) | `editorIndentGuide.activeBackground1` / — | `#838485` | — | — | 2026-dark / — |
| `editor.bracketBorder` (V2) | `editorBracketMatch.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `editor.selHighlightBg` (V2) | — / `editor.selectionHighlightBackground` | — | `#27678260` → `#1A333D` | — | — / 2026-dark |
| `editor.wordHighlightBg` (V2) | — / `editor.wordHighlightBackground` | — | `#27678250` → `#192D37` | — | — / 2026-dark |
| `editor.inactiveSelBg` (V2) | — / `editor.inactiveSelectionBackground` | — | `#27678260` → `#1A333D` | — | — / 2026-dark |
| `editor.cursor` (V2) | `editorCursor.foreground` / — | `#BBBEBF` | — | — | 2026-dark / — |
| `editor.whitespace` (V2) | `editorWhitespace.foreground` / — | `#8C8C8C4D` → `#373838` | — | — | 2026-dark / — |
| `editor.hoverHighlightBg` (V2) | — / `editor.hoverHighlightBackground` | — | `#FFFFFF13` → `#242526` | — | — / 2026-dark |
| `editor.ruler` (V2) | `editorRuler.foreground` / — | `#848484` | — | — | 2026-dark / — |
| `editor.codeLens` (V2) | `editorCodeLens.foreground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `editor.linkActive` (V2) | `editorLink.activeForeground` / — | `#3A94BC` | — | — | 2026-dark / — |
| `editor.stickyScrollBg` (V2) | — / `editorStickyScroll.background` | — | `#121314` | — | — / 2026-dark |
| `token.keyword` | `tm:keyword.other.lean4` / — | `#FF7B72` | — | — | tm 2026-dark `keyword` / — |
| `token.hashCommand` | `tm:keyword.other.lean4` / — | `#FF7B72` | — | — | tm 2026-dark `keyword` / — |
| `token.comment` | `tm:comment.line.double-dash.lean4` / — | `#8B949E` | — | — | tm 2026-dark `comment` / — |
| `token.docComment` | `tm:comment.block.documentation.lean4` / — | `#8B949E` | — | — | tm 2026-dark `comment` / — |
| `token.string` | `tm:string.quoted.double.lean4` / — | `#A5D6FF` | — | — | tm 2026-dark `string` / — |
| `token.interp` | `tm:string.interpolated.lean4 keyword.other.lean4` / — | `#FF7B72` | — | — | tm 2026-dark `keyword` / — |
| `token.char` | `tm:string.quoted.single.lean4` / — | `#A5D6FF` | — | — | tm 2026-dark `string` / — |
| `token.number` | `tm:constant.numeric.lean4` / — | `#B5CEA8` | — | — | tm dark_vs `constant.numeric` / — |
| `token.attribute` | `tm:storage.modifier.lean4` / — | `#569CD6` | — | — | tm dark_vs `storage.modifier` / — |
| `token.sorry` | `tm:invalid.illegal.lean4` / — | `#FFA198` | — | italic | tm 2026-dark `invalid.illegal` / — |
| `token.symbol` | — / — | — | — | — | — |
| `token.ident` | — / — | — | — | — | — |
| `token.text` | — / — | — | — | — | — |
| `semantic.function` | `tm:entity.name.function` / — | `#D2A8FF` | — | — | tm 2026-dark `entity.name.function` / — |
| `semantic.variable` | `tm:variable.other.readwrite` / — | `#C9D1D9` | — | — | tm 2026-dark `variable.other` / — |
| `semantic.property` | `tm:variable.other.property` / — | `#C9D1D9` | — | — | tm 2026-dark `variable.other` / — |
| `chrome.tabBar` | `tab.inactiveForeground` / `editorGroupHeader.tabsBackground` | `#8C8C8C` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.tabActive` | `tab.activeForeground` / `tab.activeBackground` | `#BFBFBF` | `#121314` | — | 2026-dark / 2026-dark |
| `chrome.tabActiveBg` | — / `tab.activeBackground` | — | `#121314` | — | — / 2026-dark |
| `chrome.tabInactiveBg` | — / `tab.inactiveBackground` | — | `#191A1B` | — | — / 2026-dark |
| `chrome.tabUnderline` | `tab.activeBorderTop` / — | `#3994BC` | — | — | 2026-dark / — |
| `chrome.border` | `panel.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.borderLine` | `sideBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.borderActive` | `focusBorder` / — | `#3994BCB3` → `#2F708C` | — | — | 2026-dark / — |
| `chrome.header` | `sideBarSectionHeader.foreground` / `sideBarSectionHeader.background` | `#BFBFBF` | `#191A1B` | bold | 2026-dark / 2026-dark |
| `chrome.dim` | `descriptionForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.status` | `statusBar.foreground` / `statusBar.background` | `#8C8C8C` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.confirm` | `button.foreground` / `button.background` | `#FFFFFF` | `#297AA0` | — | 2026-dark / 2026-dark |
| `chrome.popup` | `quickInput.foreground` / `quickInput.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.popupSel` | `quickInputList.focusForeground` / `quickInputList.focusBackground` | `#FFFFFF` | `#297AA0` | — | 2026-dark / 2026-dark |
| `chrome.promptBorder` | `widget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.helpBorder` | `widget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.commandBar` | `commandCenter.foreground` / `commandCenter.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.accent` | `panelTitle.activeBorder` / — | `#3994BC` | — | — | 2026-dark / — |
| `chrome.breadcrumbFg` | `breadcrumb.foreground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.success` | `gitDecoration.addedResourceForeground` / — | `#73C991` | — | — | 2026-dark / — |
| `chrome.sidebar` | — / `sideBar.background` | — | `#191A1B` | — | — / 2026-dark |
| `chrome.sidebarFg` (V2) | `sideBar.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.sidebarTitle` (V2) | `sideBarTitle.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.sectionHeader` (V2) | `sideBarSectionHeader.foreground` / `sideBarSectionHeader.background` | `#BFBFBF` | `#191A1B` | bold | 2026-dark / 2026-dark |
| `chrome.sectionBorder` (V2) | `sideBarSectionHeader.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.activityBar` (V2) | `activityBar.foreground` / `activityBar.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.activityInactive` (V2) | `activityBar.inactiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.activityActive` (V2) | `activityBar.activeBorder` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.activityActiveBg` (V2) | — / `activityBar.activeBackground` | — | `#313233` | — | — / 2026-dark |
| `chrome.activityBorder` (V2) | `activityBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.badge` (V2) | `activityBarBadge.foreground` / `activityBarBadge.background` | `#FFFFFF` | `#307E9F` | — | 2026-dark / 2026-dark |
| `chrome.tabBorder` (V2) | `tab.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.tabBarBorder` (V2) | `editorGroupHeader.tabsBorder` / `editorGroupHeader.connectedTabsBackground` | `#2A2B2C` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.tabHover` (V2) | `tab.hoverForeground` / `tab.hoverBackground` | `#BFBFBF` | `#121314` | — | 2026-dark / 2026-dark |
| `chrome.tabInactiveFg` (V2) | `tab.inactiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.tabUnfocusedFg` (V2) | `tab.unfocusedActiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.breadcrumbBg` (V2) | — / `breadcrumb.background` | — | `#121314` | — | — / 2026-dark |
| `chrome.breadcrumbFocusFg` (V2) | `breadcrumb.focusForeground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.statusBorder` (V2) | `statusBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.statusHoverBg` (V2) | — / `statusBarItem.hoverBackground` | — | `#323233` | — | — / 2026-dark |
| `chrome.statusProminent` (V2) | `statusBarItem.prominentForeground` / `statusBarItem.prominentBackground` | `#FFFFFF` | `#3994BC` | — | 2026-dark / 2026-dark |
| `chrome.statusError` (V2) | `statusBarItem.errorForeground` / `statusBarItem.errorBackground` | `#FFFFFF` | `#C72E0F` | — | reg / reg |
| `chrome.statusWarning` (V2) | `statusBarItem.warningForeground` / `statusBarItem.warningBackground` | `#FFFFFF` | `#7A6400` | — | reg / reg |
| `chrome.sliderBg` (V2) | — / `scrollbarSlider.background` | — | `#A8A9AA85` → `#606162` | — | — / 2026-dark |
| `chrome.sliderHoverBg` (V2) | — / `scrollbarSlider.hoverBackground` | — | `#A8A9AA90` → `#676869` | — | — / 2026-dark |
| `chrome.sliderActiveBg` (V2) | — / `scrollbarSlider.activeBackground` | — | `#A8A9AA9C` → `#6E6F70` | — | — / 2026-dark |
| `chrome.scrollbarShadow` (V2) | `scrollbar.shadow` / — | `#191B1D4D` → `#141517` | — | — | 2026-dark / — |
| `chrome.focusBorder` (V2) | `focusBorder` / — | `#3994BCB3` → `#2F708C` | — | — | 2026-dark / — |
| `chrome.widget` (V2) | `editorWidget.foreground` / `editorWidget.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.widgetBorder` (V2) | `widget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.widgetShadow` (V2) | `widget.shadow` / — | `#0000005C` → `#0C0C0D` | — | — | reg / — |
| `chrome.input` (V2) | `input.foreground` / `input.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.inputBorder` (V2) | `input.border` / — | `#333536` | — | — | 2026-dark / — |
| `chrome.inputPlaceholder` (V2) | `input.placeholderForeground` / — | `#555555` | — | — | 2026-dark / — |
| `chrome.dropdown` (V2) | `dropdown.foreground` / `dropdown.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.dropdownBorder` (V2) | `dropdown.border` / — | `#333536` | — | — | 2026-dark / — |
| `chrome.button` (V2) | `button.foreground` / `button.background` | `#FFFFFF` | `#297AA0` | — | 2026-dark / 2026-dark |
| `chrome.buttonHoverBg` (V2) | — / `button.hoverBackground` | — | `#2B7DA3` | — | — / 2026-dark |
| `chrome.buttonBorder` (V2) | `button.border` / — | `#297AA0` | — | — | 2026-dark / — |
| `chrome.buttonSecondary` (V2) | `button.secondaryForeground` / `button.secondaryBackground` | `#CCCCCC` | `#00000000` → `#191A1B` | — | dark_modern / dark_modern |
| `chrome.listActiveSel` (V2) | `list.activeSelectionForeground` / `list.activeSelectionBackground` | `#EDEDED` | `#FFFFFF22` → `#383939` | — | 2026-dark / 2026-dark |
| `chrome.listInactiveSel` (V2) | `list.inactiveSelectionForeground` / `list.inactiveSelectionBackground` | `#EDEDED` | `#2C2D2E` | — | 2026-dark / 2026-dark |
| `chrome.listHover` (V2) | `list.hoverForeground` / `list.hoverBackground` | `#BFBFBF` | `#FFFFFF14` → `#2B2C2D` | — | 2026-dark / 2026-dark |
| `chrome.listFocusOutline` (V2) | `list.focusOutline` / — | `#3994BCB3` → `#2F708C` | — | — | 2026-dark / — |
| `chrome.listHighlight` (V2) | `list.highlightForeground` / — | `#48A0C7` | — | — | 2026-dark / — |
| `chrome.menu` (V2) | `menu.foreground` / `menu.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.menuSel` (V2) | `menu.selectionForeground` / `menu.selectionBackground` | `#BFBFBF` | `#3994BC26` → `#243239` | — | 2026-dark / 2026-dark |
| `chrome.menuBorder` (V2) | `menu.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.menuSeparator` (V2) | `menu.separatorBackground` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.suggest` (V2) | `editorSuggestWidget.foreground` / `editorSuggestWidget.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.suggestSelBg` (V2) | — / `editorSuggestWidget.selectedBackground` | — | `#FFFFFF26` → `#414243` | — | — / 2026-dark |
| `chrome.suggestBorder` (V2) | `editorSuggestWidget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.suggestHighlight` (V2) | `editorSuggestWidget.highlightForeground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.hover` (V2) | `editorHoverWidget.foreground` / `editorHoverWidget.background` | `#BFBFBF` | `#202122` | — | reg / 2026-dark |
| `chrome.hoverBorder` (V2) | `editorHoverWidget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.notification` (V2) | `notifications.foreground` / `notifications.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.notifyBorder` (V2) | `notificationToast.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.notifyHeader` (V2) | `notificationCenterHeader.foreground` / `notificationCenterHeader.background` | `#BFBFBF` | `#242526` | — | 2026-dark / 2026-dark |
| `chrome.peekBorder` (V2) | `peekView.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.peekTitle` (V2) | `peekViewTitleLabel.foreground` / `peekViewTitle.background` | `#BFBFBF` | `#242526` | — | 2026-dark / 2026-dark |
| `chrome.peekEditorBg` (V2) | — / `peekViewEditor.background` | — | `#191A1B` | — | — / 2026-dark |
| `chrome.peekResult` (V2) | `peekViewResult.fileForeground` / `peekViewResult.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.peekMatchBg` (V2) | — / `peekViewEditor.matchHighlightBackground` | — | `#3994BC33` → `#1F323B` | — | — / 2026-dark |
| `chrome.titleBar` (V2) | `titleBar.activeForeground` / `titleBar.activeBackground` | `#8C8C8C` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.titleBarBorder` (V2) | `titleBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.commandBarBorder` (V2) | `commandCenter.border` / — | `#2E3031` | — | — | 2026-dark / — |
| `chrome.editorGroupBorder` (V2) | `editorGroup.border` / — | `#FFFFFF17` → `#272829` | — | — | dark_modern / — |
| `chrome.iconFg` (V2) | `icon.foreground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.toolbarHoverBg` (V2) | — / `toolbar.hoverBackground` | — | `#5A5D5E50` → `#2D2F30` | — | — / reg |
| `chrome.sashHover` (V2) | `sash.hoverBorder` / — | `#3994BCB3` → `#2F708C` | — | — | reg / — |
| `chrome.pickerGroup` (V2) | `pickerGroup.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.pickerGroupBorder` (V2) | `pickerGroup.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `infoview.goal` | `editor.foreground` / — | `#BBBEBF` | — | — | 2026-dark / — |
| `infoview.hyp` | `lean4:lean4.infoView.hypothesisName` / — | `#FFCC00` | — | — | lean4 lean4.infoView.hypothesisName / — |
| `infoview.turnstile` | `lean4:lean4.infoView.turnstile` / — | `#569CD6` | — | — | lean4 lean4.infoView.turnstile / — |
| `infoview.case` | `lean4:lean4.infoView.caseLabel` / — | `#A1DF90` | — | — | lean4 lean4.infoView.caseLabel / — |
| `infoview.stale` | `disabledForeground` / — | `#555555` | — | — | 2026-dark / — |
| `panel.header` | `panelTitle.activeForeground` / `panel.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `panel.selection` | `list.activeSelectionForeground` / `list.activeSelectionBackground` | `#EDEDED` | `#FFFFFF22` → `#383939` | — | 2026-dark / 2026-dark |
| `panel.error` | `errorForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `panel.edge` | `panelTitle.activeBorder` / — | `#3994BC` | — | — | 2026-dark / — |
| `panel.findEdge` | `editorWidget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `panel.progress` | `progressBar.background` / — | `#878889` | — | — | 2026-dark / — |
| `panel.body` (V2) | `foreground` / `panel.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `panel.border` (V2) | `panel.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `panel.titleInactive` (V2) | `panelTitle.inactiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `diag.error` | `editorError.foreground` / — | `#F14C4C` | — | underline | reg / — |
| `diag.warning` | `editorWarning.foreground` / — | `#CCA700` | — | underline | reg / — |
| `diag.info` | `editorInfo.foreground` / — | `#59A4F9` | — | underline | reg / — |
| `diag.messageError` | `errorForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `diag.messageWarning` | `list.warningForeground` / — | `#E5BA7D` | — | — | 2026-dark / — |
| `diag.messageInfo` | `notificationsInfoIcon.foreground` / — | `#3A94BC` | — | — | 2026-dark / — |
| `diag.lensError` | `editorError.foreground` / — | `#F14C4C` | — | italic | reg / — |
| `diag.lensWarning` | `editorWarning.foreground` / — | `#CCA700` | — | italic | reg / — |
| `diag.lensInfo` | `editorInfo.foreground` / — | `#59A4F9` | — | italic | reg / — |
| `diag.hint` (V2) | `editorHint.foreground` / — | `#EEEEEEB3` → `#ACADAD` | — | — | reg / — |
| `git.added` | `editorGutter.addedBackground` / — | `#72C892` | — | — | 2026-dark / — |
| `git.modified` | `editorGutter.modifiedBackground` / — | `#0078D4` | — | — | dark_modern / — |
| `git.deleted` | `editorGutter.deletedBackground` / — | `#F28772` | — | — | 2026-dark / — |
| `git.diffAddedBg` | — / `diffEditor.insertedLineBackground` | — | `#347D3926` → `#17231A` | — | — / 2026-dark |
| `git.diffRemovedBg` | — / `diffEditor.removedLineBackground` | — | `#C93C3726` → `#2D1919` | — | — / 2026-dark |
| `git.diffAddedTextBg` (V2) | — / `diffEditor.insertedTextBackground` | — | `#57AB5A4D` → `#274129` | — | — / 2026-dark |
| `git.diffRemovedTextBg` (V2) | — / `diffEditor.removedTextBackground` | — | `#F470674D` → `#562F2D` | — | — / 2026-dark |
| `git.treeAdded` (V2) | `gitDecoration.addedResourceForeground` / — | `#73C991` | — | — | 2026-dark / — |
| `git.treeModified` (V2) | `gitDecoration.modifiedResourceForeground` / — | `#E5BA7D` | — | — | 2026-dark / — |
| `git.treeDeleted` (V2) | `gitDecoration.deletedResourceForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `git.treeUntracked` (V2) | `gitDecoration.untrackedResourceForeground` / — | `#73C991` | — | — | 2026-dark / — |
| `git.treeIgnored` (V2) | `gitDecoration.ignoredResourceForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `git.treeConflict` (V2) | `gitDecoration.conflictingResourceForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `terminal.text` (V2) | `terminal.foreground` / `terminal.background` | `#CCCCCC` | `#191A1B` | — | dark_modern / 2026-dark |
| `terminal.cursor` (V2) | `terminalCursor.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `terminal.selectionBg` (V2) | — / `terminal.selectionBackground` | — | `#3994BC33` → `#1F323B` | — | — / 2026-dark |
| `terminal.black` (V2) | `terminal.ansiBlack` / — | `#000000` | — | — | reg / — |
| `terminal.red` (V2) | `terminal.ansiRed` / — | `#CD3131` | — | — | reg / — |
| `terminal.green` (V2) | `terminal.ansiGreen` / — | `#0DBC79` | — | — | reg / — |
| `terminal.yellow` (V2) | `terminal.ansiYellow` / — | `#E5E510` | — | — | reg / — |
| `terminal.blue` (V2) | `terminal.ansiBlue` / — | `#2472C8` | — | — | reg / — |
| `terminal.magenta` (V2) | `terminal.ansiMagenta` / — | `#BC3FBC` | — | — | reg / — |
| `terminal.cyan` (V2) | `terminal.ansiCyan` / — | `#11A8CD` | — | — | reg / — |
| `terminal.white` (V2) | `terminal.ansiWhite` / — | `#E5E5E5` | — | — | reg / — |
| `terminal.brightBlack` (V2) | `terminal.ansiBrightBlack` / — | `#666666` | — | — | reg / — |
| `terminal.brightRed` (V2) | `terminal.ansiBrightRed` / — | `#F14C4C` | — | — | reg / — |
| `terminal.brightGreen` (V2) | `terminal.ansiBrightGreen` / — | `#23D18B` | — | — | reg / — |
| `terminal.brightYellow` (V2) | `terminal.ansiBrightYellow` / — | `#F5F543` | — | — | reg / — |
| `terminal.brightBlue` (V2) | `terminal.ansiBrightBlue` / — | `#3B8EEA` | — | — | reg / — |
| `terminal.brightMagenta` (V2) | `terminal.ansiBrightMagenta` / — | `#D670D6` | — | — | reg / — |
| `terminal.brightCyan` (V2) | `terminal.ansiBrightCyan` / — | `#29B8DB` | — | — | reg / — |
| `terminal.brightWhite` (V2) | `terminal.ansiBrightWhite` / — | `#E5E5E5` | — | — | reg / — |
<!-- dark2026 table end -->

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
| `editor.indentGuideActive` | `indentGuideActive` (V2) |
| `editor.bracketBorder` | `bracketMatchBorder` (V2) |
| `editor.selHighlightBg` | `selectionHighlightBg` (V2) |
| `editor.wordHighlightBg` | `wordHighlightBg` (V2) |
| `editor.inactiveSelBg` | `inactiveSelectionBg` (V2) |
| `editor.cursor` | `cursor` (V2) |
| `editor.whitespace` | `whitespace` (V2) |
| `editor.hoverHighlightBg` | `hoverHighlightBg` (V2) |
| `editor.ruler` | `ruler` (V2) |
| `editor.codeLens` | `codeLens` (V2) |
| `editor.linkActive` | `linkActive` (V2) |
| `editor.stickyScrollBg` | `stickyScrollBg` (V2) |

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
| `chrome.sidebarFg` | `sidebarFg` (V2) |
| `chrome.sidebarTitle` | `sidebarTitle` (V2) |
| `chrome.sectionHeader` | `sectionHeader` (V2) |
| `chrome.sectionBorder` | `sectionHeaderBorder` (V2) |
| `chrome.activityBar` | `activityBar` (V2) |
| `chrome.activityInactive` | `activityBarInactiveFg` (V2) |
| `chrome.activityActive` | `activityBarActiveBorder` (V2) |
| `chrome.activityActiveBg` | `activityBarActiveBg` (V2) |
| `chrome.activityBorder` | `activityBarBorder` (V2) |
| `chrome.badge` | `badge` (V2) |
| `chrome.tabBorder` | `tabBorder` (V2) |
| `chrome.tabBarBorder` | `tabBarBorder` (V2) |
| `chrome.tabHover` | `tabHover` (V2) |
| `chrome.tabInactiveFg` | `tabInactiveFg` (V2) |
| `chrome.tabUnfocusedFg` | `tabUnfocusedActiveFg` (V2) |
| `chrome.breadcrumbBg` | `breadcrumbBg` (V2) |
| `chrome.breadcrumbFocusFg` | `breadcrumbFocusFg` (V2) |
| `chrome.statusBorder` | `statusBarBorder` (V2) |
| `chrome.statusHoverBg` | `statusItemHoverBg` (V2) |
| `chrome.statusProminent` | `statusItemProminent` (V2) |
| `chrome.statusError` | `statusItemError` (V2) |
| `chrome.statusWarning` | `statusItemWarning` (V2) |
| `chrome.sliderBg` | `scrollbarSliderBg` (V2) |
| `chrome.sliderHoverBg` | `scrollbarSliderHoverBg` (V2) |
| `chrome.sliderActiveBg` | `scrollbarSliderActiveBg` (V2) |
| `chrome.scrollbarShadow` | `scrollbarShadow` (V2) |
| `chrome.focusBorder` | `focusBorder` (V2) |
| `chrome.widget` | `widget` (V2) |
| `chrome.widgetBorder` | `widgetBorder` (V2) |
| `chrome.widgetShadow` | `widgetShadow` (V2) |
| `chrome.input` | `input` (V2) |
| `chrome.inputBorder` | `inputBorder` (V2) |
| `chrome.inputPlaceholder` | `inputPlaceholder` (V2) |
| `chrome.dropdown` | `dropdown` (V2) |
| `chrome.dropdownBorder` | `dropdownBorder` (V2) |
| `chrome.button` | `button` (V2) |
| `chrome.buttonHoverBg` | `buttonHoverBg` (V2) |
| `chrome.buttonBorder` | `buttonBorder` (V2) |
| `chrome.buttonSecondary` | `buttonSecondary` (V2) |
| `chrome.listActiveSel` | `listActiveSel` (V2) |
| `chrome.listInactiveSel` | `listInactiveSel` (V2) |
| `chrome.listHover` | `listHover` (V2) |
| `chrome.listFocusOutline` | `listFocusOutline` (V2) |
| `chrome.listHighlight` | `listHighlight` (V2) |
| `chrome.menu` | `menu` (V2) |
| `chrome.menuSel` | `menuSel` (V2) |
| `chrome.menuBorder` | `menuBorder` (V2) |
| `chrome.menuSeparator` | `menuSeparator` (V2) |
| `chrome.suggest` | `suggest` (V2) |
| `chrome.suggestSelBg` | `suggestSelBg` (V2) |
| `chrome.suggestBorder` | `suggestBorder` (V2) |
| `chrome.suggestHighlight` | `suggestHighlight` (V2) |
| `chrome.hover` | `hover` (V2) |
| `chrome.hoverBorder` | `hoverBorder` (V2) |
| `chrome.notification` | `notification` (V2) |
| `chrome.notifyBorder` | `notificationBorder` (V2) |
| `chrome.notifyHeader` | `notificationHeader` (V2) |
| `chrome.peekBorder` | `peekBorder` (V2) |
| `chrome.peekTitle` | `peekTitle` (V2) |
| `chrome.peekEditorBg` | `peekEditorBg` (V2) |
| `chrome.peekResult` | `peekResult` (V2) |
| `chrome.peekMatchBg` | `peekMatchBg` (V2) |
| `chrome.titleBar` | `titleBar` (V2) |
| `chrome.titleBarBorder` | `titleBarBorder` (V2) |
| `chrome.commandBarBorder` | `commandBarBorder` (V2) |
| `chrome.editorGroupBorder` | `editorGroupBorder` (V2) |
| `chrome.iconFg` | `iconFg` (V2) |
| `chrome.toolbarHoverBg` | `toolbarHoverBg` (V2) |
| `chrome.sashHover` | `sashHover` (V2) |
| `chrome.pickerGroup` | `pickerGroup` (V2) |
| `chrome.pickerGroupBorder` | `pickerGroupBorder` (V2) |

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
| `panel.body` | `panel` (V2) |
| `panel.border` | `panelBorder` (V2) |
| `panel.titleInactive` | `panelTitleInactive` (V2) |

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
| `diag.hint` | `diagHint` (V2) |

### Git

| key | slot |
|---|---|
| `git.added` | `gitAdded` |
| `git.modified` | `gitModified` |
| `git.deleted` | `gitDeleted` |
| `git.diffAddedBg` | `diffAddedBg` |
| `git.diffRemovedBg` | `diffRemovedBg` |
| `git.diffAddedTextBg` | `diffAddedTextBg` (V2) |
| `git.diffRemovedTextBg` | `diffRemovedTextBg` (V2) |
| `git.treeAdded` | `gitTreeAdded` (V2) |
| `git.treeModified` | `gitTreeModified` (V2) |
| `git.treeDeleted` | `gitTreeDeleted` (V2) |
| `git.treeUntracked` | `gitTreeUntracked` (V2) |
| `git.treeIgnored` | `gitTreeIgnored` (V2) |
| `git.treeConflict` | `gitTreeConflict` (V2) |

### Terminal

| key | slot |
|---|---|
| `terminal.text` | `terminal` (V2) |
| `terminal.cursor` | `terminalCursor` (V2) |
| `terminal.selectionBg` | `terminalSelectionBg` (V2) |
| `terminal.black` | `ansiBlack` (V2) |
| `terminal.red` | `ansiRed` (V2) |
| `terminal.green` | `ansiGreen` (V2) |
| `terminal.yellow` | `ansiYellow` (V2) |
| `terminal.blue` | `ansiBlue` (V2) |
| `terminal.magenta` | `ansiMagenta` (V2) |
| `terminal.cyan` | `ansiCyan` (V2) |
| `terminal.white` | `ansiWhite` (V2) |
| `terminal.brightBlack` | `ansiBrightBlack` (V2) |
| `terminal.brightRed` | `ansiBrightRed` (V2) |
| `terminal.brightGreen` | `ansiBrightGreen` (V2) |
| `terminal.brightYellow` | `ansiBrightYellow` (V2) |
| `terminal.brightBlue` | `ansiBrightBlue` (V2) |
| `terminal.brightMagenta` | `ansiBrightMagenta` (V2) |
| `terminal.brightCyan` | `ansiBrightCyan` (V2) |
| `terminal.brightWhite` | `ansiBrightWhite` (V2) |

## Where the pixel chrome takes its colours (round 5 V3)

`docs/decisions/WP5-V3-chrome.md` draws VS Code's chrome from the V2 slots: the window (shell) is
`chrome.titleBar`'s background, the cards `chrome.activityBar`, `chrome.sidebar`, `editor.text` and
`panel.body`, their borders `chrome.activityBorder`, `chrome.editorGroupBorder`, `panel.border`; the tab
strip `chrome.widget` (VS Code's `editorGroupHeader.connectedTabsBackground`, which has no slot: in
Dark 2026 it is `#202122`, the same as `editorWidget.background`), the tabs `chrome.tabActive`,
`chrome.tabInactiveFg`, `chrome.tabHover`, `chrome.tabBorder`; lists `chrome.listActiveSel`,
`chrome.listInactiveSel`, `chrome.listHover`, `chrome.listFocusOutline`, `chrome.listHighlight`; the
scrollbar sliders `chrome.slider*` (drawn at VS Code's alpha 133 over the text); menus `chrome.menu*`;
the quick pick `chrome.popup`, `chrome.popupSel`, `chrome.input`, `chrome.focusBorder`; toasts
`chrome.notification*`; buttons `chrome.button*`; the status items `chrome.status`,
`chrome.statusHoverBg`. A theme that leaves a slot `default` falls back to the round-4 role.
