# Themes (WP3-U10a)

IDEiL's colours are data: a `ThemeSpec` (`Ideil/UI/ThemeSpec.lean`) gives every `ThemeSlot`
(`Ideil/UI/ThemeSlot.lean`, 188 slots; 74 before round 5 V2) a style. Built-in presets (round 5
V2): **Dark 2026** (VS Code's default dark theme; the default of the GUI and of a truecolour
terminal), **Dark Modern**, **Dark+** (the default before V2; the GUI uses its own chrome
variant; the default on a 256-colour terminal), **Dark (16 colours)** (picked automatically on a
16-colour terminal), **Light+** and **Light 2026** (VS Code's), and IDEiL's own **IDEiL Dark** and
**IDEiL Light**, derived from a recipe (below, "Theme recipes").

## Choosing a theme

- Palette: `Preferences: Color Theme…` (a list of the presets, plus `Custom (theme.conf)` when
  a theme file was read), `Preferences: Light Theme`, `Preferences: Dark 2026 Theme (Reset)` (the
  built-in default; it was `Preferences: Dark+ Theme (Reset)` before V2), `Preferences: Dark+
  Theme`, `Preferences: Dark Modern Theme`, `Preferences: Light 2026 Theme` (round 5 V2),
  `Preferences: Dark 16-Colour Theme`, `Preferences: IDEiL Dark Theme`, `Preferences: IDEiL Light
  Theme` (also in View), `Preferences: Custom Theme (theme.conf)`,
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
- 17 slots are in the theme file, the theme editor and the VS Code snapshot mapping but no view
  draws them: they wait for features IDEiL does not have (`docs/decisions/WP7-TH12-undrawn-slots.md`;
  their docstrings in `Ideil/UI/ThemeSlot.lean` say "Not drawn yet."):
  `editor.wordHighlightBg`, `editor.ruler`, `editor.codeLens`, `editor.stickyScrollBg`,
  `chrome.activityActive`, `chrome.statusBorder`, `chrome.dropdown`, `chrome.dropdownBorder`,
  `chrome.notifyHeader`, `chrome.peekBorder`, `chrome.peekTitle`, `chrome.peekEditorBg`,
  `chrome.peekResult`, `chrome.peekMatchBg`, `chrome.titleBarBorder`, `diag.hint`,
  `git.treeIgnored`. Every other slot is drawn.
- Which front end draws a slot is part of its metadata (`ThemeSlot.drawnIn`, see "The theme
  designer's metadata" below). Drawn by the terminal only: `chrome.border`, `chrome.borderActive`,
  `chrome.helpBorder` (cell borders the GUI leaves blank). Drawn only by the GUI in cells
  (`IDEIL_PX_CHROME=off`): `panel.edge` and `panel.findEdge` (the pixel chrome draws the panel and
  the find widget as cards). Drawn by the GUI only: `infoview.goal`, `infoview.hyp`,
  `infoview.turnstile`, `infoview.case` (the terminal keeps its own goal styles), `editor.cursor`
  and the sixteen `terminal.*` ANSI colours (the terminal shows its own), and the chrome the pixel
  painters draw.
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
the colour-registry default; an arrow the blended value the preset uses; `(extra)` marks a slot
outside the original 74, which older `theme.conf` files do not list:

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
| `editor.indentGuideActive` (extra) | `editorIndentGuide.activeBackground1` / — | `#838485` | — | — | 2026-dark / — |
| `editor.bracketBorder` (extra) | `editorBracketMatch.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `editor.selHighlightBg` (extra) | — / `editor.selectionHighlightBackground` | — | `#27678260` → `#1A333D` | — | — / 2026-dark |
| `editor.wordHighlightBg` (extra) | — / `editor.wordHighlightBackground` | — | `#27678250` → `#192D37` | — | — / 2026-dark |
| `editor.inactiveSelBg` (extra) | — / `editor.inactiveSelectionBackground` | — | `#27678260` → `#1A333D` | — | — / 2026-dark |
| `editor.cursor` (extra) | `editorCursor.foreground` / — | `#BBBEBF` | — | — | 2026-dark / — |
| `editor.whitespace` (extra) | `editorWhitespace.foreground` / — | `#8C8C8C4D` → `#373838` | — | — | 2026-dark / — |
| `editor.hoverHighlightBg` (extra) | — / `editor.hoverHighlightBackground` | — | `#FFFFFF13` → `#242526` | — | — / 2026-dark |
| `editor.ruler` (extra) | `editorRuler.foreground` / — | `#848484` | — | — | 2026-dark / — |
| `editor.codeLens` (extra) | `editorCodeLens.foreground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `editor.linkActive` (extra) | `editorLink.activeForeground` / — | `#3A94BC` | — | — | 2026-dark / — |
| `editor.stickyScrollBg` (extra) | — / `editorStickyScroll.background` | — | `#121314` | — | — / 2026-dark |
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
| `chrome.sidebarFg` (extra) | `sideBar.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.sidebarTitle` (extra) | `sideBarTitle.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.sectionHeader` (extra) | `sideBarSectionHeader.foreground` / `sideBarSectionHeader.background` | `#BFBFBF` | `#191A1B` | bold | 2026-dark / 2026-dark |
| `chrome.sectionBorder` (extra) | `sideBarSectionHeader.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.activityBar` (extra) | `activityBar.foreground` / `activityBar.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.activityInactive` (extra) | `activityBar.inactiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.activityActive` (extra) | `activityBar.activeBorder` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.activityActiveBg` (extra) | — / `activityBar.activeBackground` | — | `#313233` | — | — / 2026-dark |
| `chrome.activityBorder` (extra) | `activityBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.badge` (extra) | `activityBarBadge.foreground` / `activityBarBadge.background` | `#FFFFFF` | `#307E9F` | — | 2026-dark / 2026-dark |
| `chrome.tabBorder` (extra) | `tab.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.tabBarBorder` (extra) | `editorGroupHeader.tabsBorder` / `editorGroupHeader.connectedTabsBackground` | `#2A2B2C` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.tabHover` (extra) | `tab.hoverForeground` / `tab.hoverBackground` | `#BFBFBF` | `#121314` | — | 2026-dark / 2026-dark |
| `chrome.tabInactiveFg` (extra) | `tab.inactiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.tabUnfocusedFg` (extra) | `tab.unfocusedActiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.breadcrumbBg` (extra) | — / `breadcrumb.background` | — | `#121314` | — | — / 2026-dark |
| `chrome.breadcrumbFocusFg` (extra) | `breadcrumb.focusForeground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.statusBorder` (extra) | `statusBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.statusHoverBg` (extra) | — / `statusBarItem.hoverBackground` | — | `#323233` | — | — / 2026-dark |
| `chrome.statusProminent` (extra) | `statusBarItem.prominentForeground` / `statusBarItem.prominentBackground` | `#FFFFFF` | `#3994BC` | — | 2026-dark / 2026-dark |
| `chrome.statusError` (extra) | `statusBarItem.errorForeground` / `statusBarItem.errorBackground` | `#FFFFFF` | `#C72E0F` | — | reg / reg |
| `chrome.statusWarning` (extra) | `statusBarItem.warningForeground` / `statusBarItem.warningBackground` | `#FFFFFF` | `#7A6400` | — | reg / reg |
| `chrome.sliderBg` (extra) | — / `scrollbarSlider.background` | — | `#A8A9AA85` → `#606162` | — | — / 2026-dark |
| `chrome.sliderHoverBg` (extra) | — / `scrollbarSlider.hoverBackground` | — | `#A8A9AA90` → `#676869` | — | — / 2026-dark |
| `chrome.sliderActiveBg` (extra) | — / `scrollbarSlider.activeBackground` | — | `#A8A9AA9C` → `#6E6F70` | — | — / 2026-dark |
| `chrome.scrollbarShadow` (extra) | `scrollbar.shadow` / — | `#191B1D4D` → `#141517` | — | — | 2026-dark / — |
| `chrome.focusBorder` (extra) | `focusBorder` / — | `#3994BCB3` → `#2F708C` | — | — | 2026-dark / — |
| `chrome.widget` (extra) | `editorWidget.foreground` / `editorWidget.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.widgetBorder` (extra) | `widget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.widgetShadow` (extra) | `widget.shadow` / — | `#0000005C` → `#0C0C0D` | — | — | reg / — |
| `chrome.input` (extra) | `input.foreground` / `input.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.inputBorder` (extra) | `input.border` / — | `#333536` | — | — | 2026-dark / — |
| `chrome.inputPlaceholder` (extra) | `input.placeholderForeground` / — | `#555555` | — | — | 2026-dark / — |
| `chrome.dropdown` (extra) | `dropdown.foreground` / `dropdown.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.dropdownBorder` (extra) | `dropdown.border` / — | `#333536` | — | — | 2026-dark / — |
| `chrome.button` (extra) | `button.foreground` / `button.background` | `#FFFFFF` | `#297AA0` | — | 2026-dark / 2026-dark |
| `chrome.buttonHoverBg` (extra) | — / `button.hoverBackground` | — | `#2B7DA3` | — | — / 2026-dark |
| `chrome.buttonBorder` (extra) | `button.border` / — | `#297AA0` | — | — | 2026-dark / — |
| `chrome.buttonSecondary` (extra) | `button.secondaryForeground` / `button.secondaryBackground` | `#CCCCCC` | `#00000000` → `#191A1B` | — | dark_modern / dark_modern |
| `chrome.listActiveSel` (extra) | `list.activeSelectionForeground` / `list.activeSelectionBackground` | `#EDEDED` | `#FFFFFF22` → `#383939` | — | 2026-dark / 2026-dark |
| `chrome.listInactiveSel` (extra) | `list.inactiveSelectionForeground` / `list.inactiveSelectionBackground` | `#EDEDED` | `#2C2D2E` | — | 2026-dark / 2026-dark |
| `chrome.listHover` (extra) | `list.hoverForeground` / `list.hoverBackground` | `#BFBFBF` | `#FFFFFF14` → `#2B2C2D` | — | 2026-dark / 2026-dark |
| `chrome.listFocusOutline` (extra) | `list.focusOutline` / — | `#3994BCB3` → `#2F708C` | — | — | 2026-dark / — |
| `chrome.listHighlight` (extra) | `list.highlightForeground` / — | `#48A0C7` | — | — | 2026-dark / — |
| `chrome.menu` (extra) | `menu.foreground` / `menu.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.menuSel` (extra) | `menu.selectionForeground` / `menu.selectionBackground` | `#BFBFBF` | `#3994BC26` → `#243239` | — | 2026-dark / 2026-dark |
| `chrome.menuBorder` (extra) | `menu.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.menuSeparator` (extra) | `menu.separatorBackground` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.suggest` (extra) | `editorSuggestWidget.foreground` / `editorSuggestWidget.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.suggestSelBg` (extra) | — / `editorSuggestWidget.selectedBackground` | — | `#FFFFFF26` → `#414243` | — | — / 2026-dark |
| `chrome.suggestBorder` (extra) | `editorSuggestWidget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.suggestHighlight` (extra) | `editorSuggestWidget.highlightForeground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.hover` (extra) | `editorHoverWidget.foreground` / `editorHoverWidget.background` | `#BFBFBF` | `#202122` | — | reg / 2026-dark |
| `chrome.hoverBorder` (extra) | `editorHoverWidget.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.notification` (extra) | `notifications.foreground` / `notifications.background` | `#BFBFBF` | `#202122` | — | 2026-dark / 2026-dark |
| `chrome.notifyBorder` (extra) | `notificationToast.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.notifyHeader` (extra) | `notificationCenterHeader.foreground` / `notificationCenterHeader.background` | `#BFBFBF` | `#242526` | — | 2026-dark / 2026-dark |
| `chrome.peekBorder` (extra) | `peekView.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.peekTitle` (extra) | `peekViewTitleLabel.foreground` / `peekViewTitle.background` | `#BFBFBF` | `#242526` | — | 2026-dark / 2026-dark |
| `chrome.peekEditorBg` (extra) | — / `peekViewEditor.background` | — | `#191A1B` | — | — / 2026-dark |
| `chrome.peekResult` (extra) | `peekViewResult.fileForeground` / `peekViewResult.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.peekMatchBg` (extra) | — / `peekViewEditor.matchHighlightBackground` | — | `#3994BC33` → `#1F323B` | — | — / 2026-dark |
| `chrome.titleBar` (extra) | `titleBar.activeForeground` / `titleBar.activeBackground` | `#8C8C8C` | `#191A1B` | — | 2026-dark / 2026-dark |
| `chrome.titleBarBorder` (extra) | `titleBar.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `chrome.commandBarBorder` (extra) | `commandCenter.border` / — | `#2E3031` | — | — | 2026-dark / — |
| `chrome.editorGroupBorder` (extra) | `editorGroup.border` / — | `#FFFFFF17` → `#272829` | — | — | dark_modern / — |
| `chrome.iconFg` (extra) | `icon.foreground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `chrome.toolbarHoverBg` (extra) | — / `toolbar.hoverBackground` | — | `#5A5D5E50` → `#2D2F30` | — | — / reg |
| `chrome.sashHover` (extra) | `sash.hoverBorder` / — | `#3994BCB3` → `#2F708C` | — | — | reg / — |
| `chrome.pickerGroup` (extra) | `pickerGroup.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `chrome.pickerGroupBorder` (extra) | `pickerGroup.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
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
| `panel.body` (extra) | `foreground` / `panel.background` | `#BFBFBF` | `#191A1B` | — | 2026-dark / 2026-dark |
| `panel.border` (extra) | `panel.border` / — | `#2A2B2C` | — | — | 2026-dark / — |
| `panel.titleInactive` (extra) | `panelTitle.inactiveForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `diag.error` | `editorError.foreground` / — | `#F14C4C` | — | underline | reg / — |
| `diag.warning` | `editorWarning.foreground` / — | `#CCA700` | — | underline | reg / — |
| `diag.info` | `editorInfo.foreground` / — | `#59A4F9` | — | underline | reg / — |
| `diag.messageError` | `errorForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `diag.messageWarning` | `list.warningForeground` / — | `#E5BA7D` | — | — | 2026-dark / — |
| `diag.messageInfo` | `notificationsInfoIcon.foreground` / — | `#3A94BC` | — | — | 2026-dark / — |
| `diag.lensError` | `editorError.foreground` / — | `#F14C4C` | — | italic | reg / — |
| `diag.lensWarning` | `editorWarning.foreground` / — | `#CCA700` | — | italic | reg / — |
| `diag.lensInfo` | `editorInfo.foreground` / — | `#59A4F9` | — | italic | reg / — |
| `diag.hint` (extra) | `editorHint.foreground` / — | `#EEEEEEB3` → `#ACADAD` | — | — | reg / — |
| `git.added` | `editorGutter.addedBackground` / — | `#72C892` | — | — | 2026-dark / — |
| `git.modified` | `editorGutter.modifiedBackground` / — | `#0078D4` | — | — | dark_modern / — |
| `git.deleted` | `editorGutter.deletedBackground` / — | `#F28772` | — | — | 2026-dark / — |
| `git.diffAddedBg` | — / `diffEditor.insertedLineBackground` | — | `#347D3926` → `#17231A` | — | — / 2026-dark |
| `git.diffRemovedBg` | — / `diffEditor.removedLineBackground` | — | `#C93C3726` → `#2D1919` | — | — / 2026-dark |
| `git.diffAddedTextBg` (extra) | — / `diffEditor.insertedTextBackground` | — | `#57AB5A4D` → `#274129` | — | — / 2026-dark |
| `git.diffRemovedTextBg` (extra) | — / `diffEditor.removedTextBackground` | — | `#F470674D` → `#562F2D` | — | — / 2026-dark |
| `git.treeAdded` (extra) | `gitDecoration.addedResourceForeground` / — | `#73C991` | — | — | 2026-dark / — |
| `git.treeModified` (extra) | `gitDecoration.modifiedResourceForeground` / — | `#E5BA7D` | — | — | 2026-dark / — |
| `git.treeDeleted` (extra) | `gitDecoration.deletedResourceForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `git.treeUntracked` (extra) | `gitDecoration.untrackedResourceForeground` / — | `#73C991` | — | — | 2026-dark / — |
| `git.treeIgnored` (extra) | `gitDecoration.ignoredResourceForeground` / — | `#8C8C8C` | — | — | 2026-dark / — |
| `git.treeConflict` (extra) | `gitDecoration.conflictingResourceForeground` / — | `#F48771` | — | — | 2026-dark / — |
| `terminal.text` (extra) | `terminal.foreground` / `terminal.background` | `#CCCCCC` | `#191A1B` | — | dark_modern / 2026-dark |
| `terminal.cursor` (extra) | `terminalCursor.foreground` / — | `#BFBFBF` | — | — | 2026-dark / — |
| `terminal.selectionBg` (extra) | — / `terminal.selectionBackground` | — | `#3994BC33` → `#1F323B` | — | — / 2026-dark |
| `terminal.black` (extra) | `terminal.ansiBlack` / — | `#000000` | — | — | reg / — |
| `terminal.red` (extra) | `terminal.ansiRed` / — | `#CD3131` | — | — | reg / — |
| `terminal.green` (extra) | `terminal.ansiGreen` / — | `#0DBC79` | — | — | reg / — |
| `terminal.yellow` (extra) | `terminal.ansiYellow` / — | `#E5E510` | — | — | reg / — |
| `terminal.blue` (extra) | `terminal.ansiBlue` / — | `#2472C8` | — | — | reg / — |
| `terminal.magenta` (extra) | `terminal.ansiMagenta` / — | `#BC3FBC` | — | — | reg / — |
| `terminal.cyan` (extra) | `terminal.ansiCyan` / — | `#11A8CD` | — | — | reg / — |
| `terminal.white` (extra) | `terminal.ansiWhite` / — | `#E5E5E5` | — | — | reg / — |
| `terminal.brightBlack` (extra) | `terminal.ansiBrightBlack` / — | `#666666` | — | — | reg / — |
| `terminal.brightRed` (extra) | `terminal.ansiBrightRed` / — | `#F14C4C` | — | — | reg / — |
| `terminal.brightGreen` (extra) | `terminal.ansiBrightGreen` / — | `#23D18B` | — | — | reg / — |
| `terminal.brightYellow` (extra) | `terminal.ansiBrightYellow` / — | `#F5F543` | — | — | reg / — |
| `terminal.brightBlue` (extra) | `terminal.ansiBrightBlue` / — | `#3B8EEA` | — | — | reg / — |
| `terminal.brightMagenta` (extra) | `terminal.ansiBrightMagenta` / — | `#D670D6` | — | — | reg / — |
| `terminal.brightCyan` (extra) | `terminal.ansiBrightCyan` / — | `#29B8DB` | — | — | reg / — |
| `terminal.brightWhite` (extra) | `terminal.ansiBrightWhite` / — | `#E5E5E5` | — | — | reg / — |
<!-- dark2026 table end -->


## Importing and exporting VS Code colour themes

`Preferences: Import VS Code Color Theme…` (View menu; `I` in the designer) reads a VS Code colour
theme file through the same slot map the presets were generated with (`ThemeVsCode.keyMap`, emitted
by `scripts/gen-theme-vscode.py`; `Ideil/Project/ThemeImport.lean`): comments and trailing commas
are allowed; `include` is followed only to `.json` files below the theme's folder (no absolute
path, no `..`, no link, at most four deep, 2 MiB per file, nesting at most 64 levels); `#RRGGBBAA`
colours are blended onto the slot's `base` as in the tables above; `tokenColors` rules are matched
to the Lean scopes as VS Code matches them, then to generic fallbacks (`tokenAlt`); a key the file
leaves unset leaves the slot `default`. The theme is shown in the designer's preview with the counts
(keys read and ignored, slots set and at default, contrast problems) until it is accepted (Enter,
Accept: its recipe is fitted by the recipe job) or cancelled (Esc, Cancel: nothing changed).

`Preferences: Export Color Theme for VS Code…` (`E` in the designer) writes the theme in use with
`colors` and `tokenColors`, and an `ideil` object (`radius`, `styles`: slot key to a style in this
file's format) for the slots VS Code's keys cannot carry exactly; VS Code ignores it, and IDEiL's
import reads it, so an export imports back slot for slot (Dark 2026 needs no `ideil` object). The
colours of an imported theme belong to its author. Decision: `docs/decisions/WP7-TH8-vscode-import.md`.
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
| `editor.indentGuideActive` | `indentGuideActive` (extra) |
| `editor.bracketBorder` | `bracketMatchBorder` (extra) |
| `editor.selHighlightBg` | `selectionHighlightBg` (extra) |
| `editor.wordHighlightBg` | `wordHighlightBg` (extra) |
| `editor.inactiveSelBg` | `inactiveSelectionBg` (extra) |
| `editor.cursor` | `cursor` (extra) |
| `editor.whitespace` | `whitespace` (extra) |
| `editor.hoverHighlightBg` | `hoverHighlightBg` (extra) |
| `editor.ruler` | `ruler` (extra) |
| `editor.codeLens` | `codeLens` (extra) |
| `editor.linkActive` | `linkActive` (extra) |
| `editor.stickyScrollBg` | `stickyScrollBg` (extra) |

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
| `chrome.sidebarFg` | `sidebarFg` (extra) |
| `chrome.sidebarTitle` | `sidebarTitle` (extra) |
| `chrome.sectionHeader` | `sectionHeader` (extra) |
| `chrome.sectionBorder` | `sectionHeaderBorder` (extra) |
| `chrome.activityBar` | `activityBar` (extra) |
| `chrome.activityInactive` | `activityBarInactiveFg` (extra) |
| `chrome.activityActive` | `activityBarActiveBorder` (extra) |
| `chrome.activityActiveBg` | `activityBarActiveBg` (extra) |
| `chrome.activityBorder` | `activityBarBorder` (extra) |
| `chrome.badge` | `badge` (extra) |
| `chrome.tabBorder` | `tabBorder` (extra) |
| `chrome.tabBarBorder` | `tabBarBorder` (extra) |
| `chrome.tabHover` | `tabHover` (extra) |
| `chrome.tabInactiveFg` | `tabInactiveFg` (extra) |
| `chrome.tabUnfocusedFg` | `tabUnfocusedActiveFg` (extra) |
| `chrome.breadcrumbBg` | `breadcrumbBg` (extra) |
| `chrome.breadcrumbFocusFg` | `breadcrumbFocusFg` (extra) |
| `chrome.statusBorder` | `statusBarBorder` (extra) |
| `chrome.statusHoverBg` | `statusItemHoverBg` (extra) |
| `chrome.statusProminent` | `statusItemProminent` (extra) |
| `chrome.statusError` | `statusItemError` (extra) |
| `chrome.statusWarning` | `statusItemWarning` (extra) |
| `chrome.sliderBg` | `scrollbarSliderBg` (extra) |
| `chrome.sliderHoverBg` | `scrollbarSliderHoverBg` (extra) |
| `chrome.sliderActiveBg` | `scrollbarSliderActiveBg` (extra) |
| `chrome.scrollbarShadow` | `scrollbarShadow` (extra) |
| `chrome.focusBorder` | `focusBorder` (extra) |
| `chrome.widget` | `widget` (extra) |
| `chrome.widgetBorder` | `widgetBorder` (extra) |
| `chrome.widgetShadow` | `widgetShadow` (extra) |
| `chrome.input` | `input` (extra) |
| `chrome.inputBorder` | `inputBorder` (extra) |
| `chrome.inputPlaceholder` | `inputPlaceholder` (extra) |
| `chrome.dropdown` | `dropdown` (extra) |
| `chrome.dropdownBorder` | `dropdownBorder` (extra) |
| `chrome.button` | `button` (extra) |
| `chrome.buttonHoverBg` | `buttonHoverBg` (extra) |
| `chrome.buttonBorder` | `buttonBorder` (extra) |
| `chrome.buttonSecondary` | `buttonSecondary` (extra) |
| `chrome.listActiveSel` | `listActiveSel` (extra) |
| `chrome.listInactiveSel` | `listInactiveSel` (extra) |
| `chrome.listHover` | `listHover` (extra) |
| `chrome.listFocusOutline` | `listFocusOutline` (extra) |
| `chrome.listHighlight` | `listHighlight` (extra) |
| `chrome.menu` | `menu` (extra) |
| `chrome.menuSel` | `menuSel` (extra) |
| `chrome.menuBorder` | `menuBorder` (extra) |
| `chrome.menuSeparator` | `menuSeparator` (extra) |
| `chrome.suggest` | `suggest` (extra) |
| `chrome.suggestSelBg` | `suggestSelBg` (extra) |
| `chrome.suggestBorder` | `suggestBorder` (extra) |
| `chrome.suggestHighlight` | `suggestHighlight` (extra) |
| `chrome.hover` | `hover` (extra) |
| `chrome.hoverBorder` | `hoverBorder` (extra) |
| `chrome.notification` | `notification` (extra) |
| `chrome.notifyBorder` | `notificationBorder` (extra) |
| `chrome.notifyHeader` | `notificationHeader` (extra) |
| `chrome.peekBorder` | `peekBorder` (extra) |
| `chrome.peekTitle` | `peekTitle` (extra) |
| `chrome.peekEditorBg` | `peekEditorBg` (extra) |
| `chrome.peekResult` | `peekResult` (extra) |
| `chrome.peekMatchBg` | `peekMatchBg` (extra) |
| `chrome.titleBar` | `titleBar` (extra) |
| `chrome.titleBarBorder` | `titleBarBorder` (extra) |
| `chrome.commandBarBorder` | `commandBarBorder` (extra) |
| `chrome.editorGroupBorder` | `editorGroupBorder` (extra) |
| `chrome.iconFg` | `iconFg` (extra) |
| `chrome.toolbarHoverBg` | `toolbarHoverBg` (extra) |
| `chrome.sashHover` | `sashHover` (extra) |
| `chrome.pickerGroup` | `pickerGroup` (extra) |
| `chrome.pickerGroupBorder` | `pickerGroupBorder` (extra) |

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
| `panel.body` | `panel` (extra) |
| `panel.border` | `panelBorder` (extra) |
| `panel.titleInactive` | `panelTitleInactive` (extra) |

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
| `diag.hint` | `diagHint` (extra) |

### Git

| key | slot |
|---|---|
| `git.added` | `gitAdded` |
| `git.modified` | `gitModified` |
| `git.deleted` | `gitDeleted` |
| `git.diffAddedBg` | `diffAddedBg` |
| `git.diffRemovedBg` | `diffRemovedBg` |
| `git.diffAddedTextBg` | `diffAddedTextBg` (extra) |
| `git.diffRemovedTextBg` | `diffRemovedTextBg` (extra) |
| `git.treeAdded` | `gitTreeAdded` (extra) |
| `git.treeModified` | `gitTreeModified` (extra) |
| `git.treeDeleted` | `gitTreeDeleted` (extra) |
| `git.treeUntracked` | `gitTreeUntracked` (extra) |
| `git.treeIgnored` | `gitTreeIgnored` (extra) |
| `git.treeConflict` | `gitTreeConflict` (extra) |

### Terminal

| key | slot |
|---|---|
| `terminal.text` | `terminal` (extra) |
| `terminal.cursor` | `terminalCursor` (extra) |
| `terminal.selectionBg` | `terminalSelectionBg` (extra) |
| `terminal.black` | `ansiBlack` (extra) |
| `terminal.red` | `ansiRed` (extra) |
| `terminal.green` | `ansiGreen` (extra) |
| `terminal.yellow` | `ansiYellow` (extra) |
| `terminal.blue` | `ansiBlue` (extra) |
| `terminal.magenta` | `ansiMagenta` (extra) |
| `terminal.cyan` | `ansiCyan` (extra) |
| `terminal.white` | `ansiWhite` (extra) |
| `terminal.brightBlack` | `ansiBrightBlack` (extra) |
| `terminal.brightRed` | `ansiBrightRed` (extra) |
| `terminal.brightGreen` | `ansiBrightGreen` (extra) |
| `terminal.brightYellow` | `ansiBrightYellow` (extra) |
| `terminal.brightBlue` | `ansiBrightBlue` (extra) |
| `terminal.brightMagenta` | `ansiBrightMagenta` (extra) |
| `terminal.brightCyan` | `ansiBrightCyan` (extra) |
| `terminal.brightWhite` | `ansiBrightWhite` (extra) |

## The theme designer's metadata

`Ideil/UI/ThemeSlot.lean` gives every slot (`ThemeSlot.info`, read off the painters):

- **Tab** (`tab`): Editor, Syntax, Workbench, Widgets, Status and Git, Info and Panel, Terminal,
  by what the slot paints (`panel.progress` is on Editor, `chrome.success` on Info and Panel,
  `editor.abbrevFg` on Syntax). Palette (the seeds) and Check (the audit) hold no slot.
- **Subheading** (`heading`) inside the tab, in the designer's order (`headings`): Editor has Text
  and gutter, Current line and selection, Highlights, Guides and whitespace, Overlays; Syntax has
  Keywords, Names, Literals, Comments, Plain text; Workbench has Title and command bar, Activity
  bar, Side bar, Tabs, Breadcrumbs, Lists, Borders, Scrollbars, Toolbars, Text and accents; Widgets
  has Popups and quick pick, Widgets and find, Inputs, Buttons, Menus, Completion, Hover,
  Notifications, Peek; Status and Git has Status bar, Diagnostics, Messages, Error lens, Git
  marks, Diff, Git tree; Info and Panel has Infoview, Panel; Terminal has Terminal, ANSI colours,
  Bright ANSI colours.
- **What it paints** (`paints`): text, a mark (a line, border, guide, icon or caret: a 3:1 contrast
  target instead of 4.5:1), a surface, or text or a mark on its own surface.
- **Surfaces** (`surfaces`, `surface`): the backgrounds its foreground is drawn on, the usual one
  first; a slot with its own surface lists itself first. Code text lists the editor, the current
  line, the selection, find and bracket matches and the diff lines.
- **Front ends** (`drawnIn`, `drawn`, `guiOnly`, `terminalOnly`): the GUI with its pixel chrome,
  the GUI in cells, the terminal. A slot read only as the fallback of another (`tabActiveBg` under
  an unset `chrome.widget`) counts as drawn.

## Theme recipes

`Ideil/UI/ThemeRules.lean` and `Ideil/UI/ThemeRecipe.lean` describe a theme by **seeds and rules**.

- **Seeds** (`Seed`): `background` (one per mode), `accent`, `error`, `warning`, `info` (also git's
  "modified"), `success` (also "added"), `keyword`, `string`, `number`, `function`, `attribute`,
  `variable`. The hues are picked in the recipe's `native` mode; in that mode a seed is used as
  picked wherever it meets its target, in the other mode its lightness is solved so that it keeps
  its own contrast (hue and chroma kept).
- **Controls**: `contrast` (`normal`: text 4.5, marks 3; `high`: text 7, marks 4.5), `tint` (per
  cent of the background's chroma the neutrals carry), `spread` (per cent of the ladder's distances).
- **Ladder** (`Step`): `S0` is the background; `S1` 1.06 (side bar, panel, status bar, tabs), `S2`
  1.12 (popups, menus, widgets), `S3` 1.18 (current line), `S4` 1.30 (hover rows, selection), `S5`
  1.55 (selected rows), `S6` 1.85, `K1`–`K3` 2.4 / 2.7 / 3.0 (scrollbar), `SH` 1.12 on the
  background's own side (shadows): WCAG ratios from `S0`, away from it.
- **Tiers** (`Tier`): text (design 9), strong (12), muted (5), comment (5.5), mark (3.2), a seed as
  text, a seed's bright variant (its own contrast × 1.25); the minimum is the WCAG target above.
- **Rules** (`Rule`, one for the foreground and one for the background of every slot, `rule`): a
  ladder step, a neutral tier solved on every surface the slot is drawn on, a seed in a tier, a
  solid fill that carries white text, a seed's tint at a ladder step, a link to another slot, a fixed
  colour, the default, or one rule per mode. Text on a tinted surface is solved against the tint's
  step times 1.05, so a seed's hue never moves the text around it.
- **Overrides** (per mode, a slot's whole style), **pins** (frozen: an override in both modes that
  Fix never moves), **links** (a slot's colours follow another slot's; a cycle is refused).
- **Fit** (`ThemeRecipe.fit`): any spec becomes seeds (from the anchor slots `Seed.anchor`),
  controls (grid search) and the fewest overrides, with links where an equal slot reproduces a slot;
  deriving the result reproduces the spec exactly. The shipped presets fit to 110–144 overrides;
  IDEiL Dark to none.
- **Contrast**: every declared pair of IDEiL Dark and IDEiL Light (each foreground against every
  surface `surfaces` lists) meets its target, except the two shadows (`chrome.scrollbarShadow`,
  `chrome.widgetShadow`), which no colour below a dark background can make 3:1.
  `ThemeRules.failuresOnTab` counts the failing declared pairs per designer page.

The recipe is kept in `theme.conf` as `#@` lines after the slot lines; a build that does not know
them skips them as comments. The header line is required; every other line is `#@ key = value`:

```
#@ recipe 1
#@ native = dark
#@ mode = dark
#@ name.dark = IDEiL Dark
#@ name.light = IDEiL Light
#@ radius = 6
#@ seed.background.dark = #14161A
#@ seed.background.light = #FCFCFD
#@ seed.accent = #3994BC
#@ contrast = normal
#@ tint = 100
#@ spread = 100
#@ override.light.token.keyword = #010203 bold
#@ pin = editor.gutter
#@ link.editor.codeLens = chrome.dim
```

The other seeds (`seed.error`, …, `seed.variable`) follow `seed.accent`. A line the reader does not
understand is reported by number and skipped.

A recipe made in both modes (a light and dark pair: the designer generated or edited its other
mode) adds `#@ pair = on`; one that follows the macOS appearance adds `#@ follow = on`; both take
`on` or `off`. A recipe of one mode writes neither line, so its file is as before, and a file
without them reads as one mode that does not follow. A build from before the pair reports the two
lines as not understood and reads the rest. The slot lines are those of the mode the theme was
saved in (`#@ mode`); the designer takes the file's recipe in the other mode when that is the theme
in use (`ThemeFile.designerRecipe`), and a pair that follows starts following at launch
(`ThemeFile.loadFollow`).

Reading and writing the whole file (`Ideil/Project/ThemeFile.lean`):

- **Save** (`ThemeFile.toText sp (some r)`, `ThemeFile.saveRecipe`) writes the complete slot lines
  exactly as without a recipe, then the `#@` lines. The designer's Save (`AppJob.saveThemeHome`
  with its recipe) writes the whole recipe: seeds, controls, both modes' overrides, pins, links,
  names, radius. *Preferences: Save Theme* outside the designer (`ThemeFile.save`) writes the slot
  lines and keeps the file's recipe only when the file's slot lines are already the theme's
  (`ThemeFile.keptRecipe`): a theme never opened in the designer gets no recipe. `IDEIL_THEME=off`
  (and the test executables) write nothing, as for every save.
- **Load** (`ThemeFile.ofText`, `ThemeFile.readContents?`) gives the slot lines' spec (exactly what
  `ThemeSpec.ofText` gives), the recipe, the slots edited outside and every ignored line. The slot
  lines win: one that disagrees with what the recipe derives in its shown mode becomes an override
  (seeds kept, no link inferred), its slot is listed as edited outside, and the shown mode's name
  and the radius are taken from the `name` and `radius` lines.
- **Rejected `#@` lines**, each by its 1-based number in the one launch message about ignored
  lines: longer than 512 characters; holding a control character (C0, DEL, C1), a line or
  paragraph separator, or a bidirectional or invisible format character; after the first 4096
  `#@` lines; or not understood. The rest of the file still loads.
- **No header, no recipe**: a file without `#@ recipe 1` reads exactly as before; its `#@` lines are
  comments and none is reported.
- **When it is read**: start-up reads the slot lines only (`ThemeFile.choose`), as before. The
  designer asks for its recipe in a job (`AppJob.themeRecipe`) when it shows a theme without one:
  the file's (`ThemeFile.designerRecipe`, reconciled with the slot lines) when the theme in use is
  the file's, else IDEiL Dark's or IDEiL Light's own, else the theme fitted to seeds. The slots
  edited outside are named once on the designer's hint row.
- Names are kept without those characters and at most 256 characters long, so that what is written
  reads back the same.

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
