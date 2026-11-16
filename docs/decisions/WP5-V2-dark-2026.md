# WP5-V2: Dark 2026 as the GUI default — sources and deviations

Package V2 of `docs/PLAN-5.md`. Status: `docs/status/WP5-V2.md`. The user-facing description is
`docs/THEMES.md` ("Dark 2026 and the VS Code presets"), which also carries the generated table of
every slot.

## Where every value comes from

No colour was typed by hand. `scripts/gen-theme-vscode.py` reads the VS Code installed on this Mac
(`/Applications/Visual Studio Code.app`, **1.145.2**, read-only) and writes
`Ideil/UI/ThemeVsCode.lean`, one row per slot and preset (`dark2026Rows`, `darkModernRows`,
`light2026Rows`, `darkPlusVsRows`, `lightPlusVsRows`) with the VS Code key, the value as VS Code
writes it, its source, the alpha base and the blended value. `--check` regenerates and diffs it
against the installed VS Code (run it after a VS Code update; round 6 X2: against the vendored
snapshot instead, `docs/decisions/WP6-X2-theme-sync.md`); `--dump <theme.json>` and
`--contrast <theme.json>` print the rows and the contrast ratios.

1. **Theme files** (`Contents/Resources/app/extensions/theme-defaults/themes/`): `2026-dark.json`
   includes `dark_modern.json`, which includes `dark_plus.json`, which includes `dark_vs.json`. The
   chain is merged as VS Code merges it: the colours of the including theme win; the token rules
   are concatenated (included first). Source column: the file the value came from (`2026-dark`,
   `dark_modern`, …). `2026-light.json` includes `light_modern.json` the same way.
2. **Colour registry** (keys no theme of the chain sets; source `reg`): the defaults compiled into
   `Contents/Resources/app/out/vs/workbench/workbench.desktop.main.js` (`registerColor`, minified
   `ue("key", {dark: …, light: …}, …)`), evaluated like `colorUtils.resolveColorValue`: a literal,
   a reference to another key (resolved against the theme first), `transparent` / `darken` /
   `lighten` (VS Code's HSLA arithmetic, `Color.darken(f)` = `l − l·f`), `oneOf`,
   `ifDefinedThenElse`, `opaque`, the `Color.white/black/…` constants, and constant `new Color(new
   RGBA(…))` variables (`diffEditor.insertedLineBackground`'s `#9BB95533`). The terminal's 16 colours
   are the bundle's `ansiColorMap`; the git decoration colours come from
   `extensions/git/package.json` (`contributes.colors`). This is the installed 1.145.2, which is
   what the reference screenshots of V4 will show — not GitHub `main`.
3. **Lean tokens** (source `tm <file> \`<selector>\``): the Lean 4 extension's grammar
   (`~/.vscode/extensions/leanprover.lean4-0.0.240/syntaxes/lean4.json`) gives each token its
   scope; the generator matches `source.lean4 <scope>` against the merged token rules like
   vscode-textmate (the most specific selector wins — more dot segments, then parent selectors —
   the later rule on a tie; foreground and font style resolved separately). Semantic tokens use
   VS Code's default semantic token scopes (`function` → `entity.name.function`, `variable` →
   `variable.other.readwrite`, `property` → `variable.other.property`; the extension maps
   `keyword` → `keyword.other`); Dark 2026 has `semanticHighlighting: true` and no
   `semanticTokenColors` of its own.

| IDEIL kind | Lean scope | Dark 2026 | winning rule |
|---|---|---|---|
| keyword (`def`, `theorem`, `by`, `fun`, `Type`, …) | `keyword.other.lean4`, `keyword.other.definitioncommand.lean4`, `storage.type.lean4` | `#FF7B72` | 2026-dark `keyword`, `storage.type` |
| hashCommand (`#check`, `#eval`) | `keyword.other.lean4` | `#FF7B72` | 2026-dark `keyword` |
| comment / docComment | `comment.line.double-dash.lean4` / `comment.block.documentation.lean4` | `#8B949E` | 2026-dark `comment` |
| string / char | `string.quoted.double.lean4` / `string.quoted.single.lean4` | `#A5D6FF` | 2026-dark `string` |
| interp (`{` `}` in `s!"…"`) | `string.interpolated.lean4 keyword.other.lean4` | `#FF7B72` | 2026-dark `keyword` |
| number | `constant.numeric.lean4` | `#B5CEA8` | dark_vs `constant.numeric` (more specific than 2026's `constant`) |
| attribute (`@[simp]`) | `storage.modifier.lean4` | `#569CD6` | dark_vs `storage.modifier` (more specific than 2026's `storage`) |
| sorry | `invalid.illegal.lean4` | `#FFA198` italic | 2026-dark `invalid.illegal` |
| text / ident / symbol | (none) | editor fg `#BBBEBF` (slot left `default`: inherits `editor.text`) | — |
| semantic function | `entity.name.function` | `#D2A8FF` | 2026-dark |
| semantic variable / property | `variable.other.readwrite` / `variable.other.property` | `#C9D1D9` | 2026-dark `variable.other` |
| (no slot) `true`/`false` | `constant.language.lean4` | `#569CD6` | dark_vs `constant.language` |
| (no slot) string escapes | `constant.character.escape.lean4` | `#D7BA7D` | dark_plus |
| (no slot) `«…»` names | `entity.name.lean4` | `#FFA657` | 2026-dark `entity.name` |

`private`, `noncomputable`, `partial`, … are `storage.modifier.lean4` in VS Code (`#569CD6`) but
IDEIL's lexer classes them as keywords (`#FF7B72`); Lean's semantic `keyword` tokens on tactic
names are `#FF7B72` in both. No token is bold (no rule of the chain sets bold); Dark+'s bold
keywords were an IDEIL choice and stay in the Dark+ preset.

## Deviations from PLAN-5's table (and why)

PLAN-5's table was written from memory of `main`; the installed VS Code differs, and the values
here are the installed ones.

- `tokNumber` `#B5CEA8` (plan `#79C0FF`) and `tokAttribute` `#569CD6` (plan `#FF7B72`), true/false
  `#569CD6` (plan `#79C0FF`): the more specific `dark_vs` rules win over Dark 2026's `constant` /
  `storage` (TextMate specificity, above).
- `diagInfo` / `lensInfo` `#59A4F9` (plan *reg* `#3794FF`): `editorInfo.foreground`'s 1.145.2
  default. Dark Modern's `msgInfo` (`notificationsInfoIcon.foreground`) is `#59A4F9` too, its
  `findEdge` (`editorWidget.border`) `#CCCCCC33` (plan `#454545`).
- The other *reg* values of the plan are confirmed by the registry: `editor.lineHighlightBorder`
  `#282828`, `editorError.foreground` `#F14C4C`, `editorWarning.foreground` `#CCA700`; Dark Modern's
  selection `#264F78`, bracket match `#0064001A`, find highlight `#EA5C0055`, breadcrumb
  `#CCCCCCCC`, lists `#04395E` / `#37373D` / `#2A2D2E`, disabled `#CCCCCC80`, diff `#9BB95533` /
  `#FF000033`, git `#81B88B`.
- `trailingWsBg`: `errorForeground` at alpha `0x40` = `#F4877140` (the plan's `#F4877240` is a
  typo), blended `#4B302B`.
- `accent` = `panelTitle.activeBorder` `#3994BC` (the solid accent the plan names); `borderActive`
  = `focusBorder` `#3994BCB3`, blended on the sidebar `#2F708C`.
- Flags: Dark 2026 draws no bold token and no bold tab; `chrome.header` / `chrome.sectionHeader`
  keep bold (VS Code's section headers are bold), diagnostics underlined, the error lens italic
  (IDEIL's own role).
- Slot names: the plan's list (`activityBarBg`, `activityBarFg`, `tabHoverBg`, `inputBg`, `buttonBg`,
  `scrollbarSlider`, …) became one slot per VS Code fg/bg *pair* where VS Code has a pair
  (`activityBar`, `tabHover`, `input`, `button`, `badge`, `listHover`, …: a `Style` carries both, as
  `chrome.status` always did) and `…Bg` / `…Fg` / `…Border` slots for single colours (`*Bg`
  slots are background-only in the theme editor). Every text-format key is at most 24 characters
  (the theme editor's list is as wide as the longest key: longer keys would have moved the
  editor's sample and every pinned cell of `tests/gui/theme_mouse.txt`), so some keys are shorter
  than their constructors: `chrome.activityActive` (`activityBarActiveBorder`),
  `chrome.sliderHoverBg` (`scrollbarSliderHoverBg`), `terminal.brightRed` (`ansiBrightRed`), …
  (`docs/THEMES.md`, Keys).
- **114 new slots** (188 in all), appended at the end of their groups as the plan says, plus a new
  last group *Terminal* (`terminal.text`, `terminal.cursor`, `terminal.selectionBg` and the 16
  ANSI colours). Twelve of them are in the *Editor* group, before *Tokens*: in the theme editor
  `token.keyword` moved from line 13 to line 25. The pinned tests and scripts follow
  (`tests/gui/theme_mouse.txt`: the wheel 3 → 7 notches and the title `✗` row 19 → 16;
  scenarios 72 and 86; `LeanTests/ThemeDesignerMouse.lean`, `F4Fixes`, `GuiFeatures`, `Unit`).
- **Alpha**: a cell `Color` has no alpha, so every `#RRGGBBAA` is blended onto its role's base
  (`ThemeVsCode.blend`: `(c·a + b·(255 − a) + 127) / 255` per channel; the base is the editor
  background for editor overlays, the sidebar for list rows / focus borders, the status bar for its
  items, the tab strip for tabs, the panel, widget, menu, quick input or terminal background
  otherwise: the `base` column). The raw value and the base stay in the row, so V3 can draw the
  VS Code alpha with V1's pixel primitives (`ThemeVsCode.rowOf? ThemeVsCode.dark2026Rows sl`) where
  the base under a rect is not the documented one (e.g. a list hover over a selection). A user's
  `theme.conf` stays `#RRGGBB`.
- **Roles VS Code does not draw** in a theme (the registry gives `null`, e.g. Dark Modern's
  `editor.lineHighlightBackground`, Dark+'s `tab.hoverBackground`) are `default` in that preset.
  For four keys whose `null` means "same as" in VS Code's own code, the generator follows that
  (`NULL_FALLBACK`: `terminal.background` → `panel.background`, `terminalCursor.foreground` →
  `terminal.foreground`, `editorGutter.background` / `breadcrumb.background` → editor,
  `sideBarSectionHeader.background` → sidebar, `commandCenter.background` → title bar).
- The older presets keep every colour they had (pinned: `Theme.ofSpec .darkPlusGui == Theme.gui`
  field for field, the same frame and draw log). Their 114 new slots come from VS Code's Dark+ /
  Light+ (`darkPlusVsRows` / `lightPlusVsRows`), except `editor.cursor` (IDEIL's yellow `#FFC800`)
  and the 16 ANSI colours (the GUI's former xterm-like table), so Dark+, Light+ and Dark (16
  colours) draw exactly as before V2. A `theme.conf` saved before V2 (74 keys) loads unchanged;
  the 114 keys it lacks take Dark+'s values (unit-checked).

## Hard-coded colours routed through the theme

`c/ideil_gui.c` (`BG {30,30,30}` clear colour, the `{255,200,0}` cursor), `c/ideil_gui_win.c`
(the canvas clear on a cell resize) and `IdeilGui/Raylib.lean` (`defaultFg #D4D4D4`, `defaultBg
#1E1E1E`, the decoration line `#474747`, the 16-colour palette) now read the theme:
`IdeilGui/Palette.lean` builds 20 words from it (`editor.text` fg/bg — the bg is also the clear
colour —, `editor.cursor`, `chrome.borderLine`, `terminal.*` for `std:N`/`bright:N`/`idx:0..15`);
`Backend.setPalette` takes them, `IdeilGui.Loop.present` sends them when they change; the raylib
backend keeps them in a ref and passes the clear and cursor colours to C
(`ideil_gui_set_colors`, globals `g_clear` / `g_cursor`). `Backend.resolveColor` is in `IO` now
(it reads the palette for `default` and the 16 colours of pixel-chrome ops). A theme that leaves
`editor.text` at `default` (Dark+) keeps the former constants. `grep -n '(Color){\|0x1E1E1E\|30, 30,
30' c/ IdeilGui/` now only finds the `WHITE` texture tints (no colour), and the `legacy` table in
`IdeilGui/Palette.lean` (the Dark+ values).

## The terminal

`State.darkPreset`: the GUI → `dark2026`; a truecolour terminal → `dark2026Term`; 256 colours →
`darkPlus`; 16 colours → `dark16` (unchanged; the pty harness forces `IDEIL_COLORS=16`).
`dark2026Term` = `darkPlus` with Dark 2026's colours for the slots that sit on the editor text
(`ThemeSpec.termOverlaySlots`: tokens, semantic, selection, find, bracket, trailing whitespace,
abbreviation, indent guides, accent, the border being dragged, breadcrumbs, success, progress, error
lens, git, diff); everything else keeps the terminal's look: the terminal's own editor colours
(`editor := {}`, the "plain cell" tests), reverse-video bars, the `idx 236` popups, and the 16
ANSI colours for diagnostics (`Theme.diagDefault`, which the pty tests read as colour names). The
alpha colours were blended onto `#121314`; on a terminal with another dark background they are
close, not exact. Picking "Dark 2026" from `Preferences: Color Theme…` in the terminal gives the
terminal's variant (the reset command); the GUI's full spec is the GUI's. 256 colours keep Dark+
because Dark 2026's greys quantise poorly to the 6×6×6 cube (the plan: "the 16/256-colour
fallbacks keep working").

## Light 2026

Cheap (same generator, `2026-light.json`), so it is a preset: `Preferences: Light 2026 Theme`,
View ▸ Light 2026 Theme, the Color Theme list. The window gets the light title bar
(`themeIsLight`: the active tab background is bright).

## Contrast

`LeanTests/Dark2026Theme.lean` checks every text role (91 slots whose foreground is text) at ≥ 4.5:1 on
its background (its own, else its base) for Dark 2026, Dark Modern and Light 2026, with VS Code's
own exceptions listed and pinned: Dark 2026 `statusBarItem.prominent*` (white on `#3994BC`, 3.4),
`input.placeholderForeground` and `disabledForeground` `#555555` (2.3 / 2.5); Dark Modern's line
numbers `#6E7681` (3.6), disabled text and the registry's deleted-file `#C74E39`; Light 2026's
prominent item, placeholder, disabled text, `editorWarning.foreground` `#BF8803` and the ignored-file
grey. Lines, borders, guides and shadows are not text (most borders are ~1.2:1 by design).

## For V3 / V4

- Read any slot with `Theme.get sl` (`Theme.slots`, quantised for the terminal); the raw VS Code
  value with alpha with `ThemeVsCode.rowOf?`. The V2 slots V3 will want: `activityBar*`, `badge`,
  `tabBorder` / `tabBarBorder` / `tabHover` / `tabInactiveFg`, `breadcrumbBg`, `sectionHeader*`,
  `statusBorder` / `statusHoverBg` / `statusProminent` / `statusError`, `slider*Bg`, `focusBorder`,
  `widget*`, `input*`, `button*`, `list*`, `menu*`, `suggest*`, `hover*`, `notify*`, `peek*`,
  `titleBar*`, `editorGroupBorder`, `iconFg`, `toolbarHoverBg`, `sashHover`, `panel.body` (the
  panel's own `#191A1B`: panel bodies are still painted with the editor background in V2), `panel.border`,
  `panel.titleInactive`, `terminal.*`.
- In Dark 2026 the sidebar edge, tab borders and panel border are `#2A2B2C` on `#191A1B` /
  `#121314`: barely visible by design (1.2–1.3:1), as in VS Code.
- V4 should confirm against a VS Code screenshot: the infoview colours (`infoview.hyp` `#C9D1D9`,
  `infoview.turnstile` `#FF7B72`, `infoview.goal` = editor fg: the Lean infoview is a web view with
  its own CSS, not a theme role; these were not checkable without driving VS Code), and whether
  Lean's semantic tokens recolour more than `function` / `variable` / `property` / `keyword` in the
  real editor (e.g. `leanSorryLike`, which the extension does not declare, so VS Code ignores it).
