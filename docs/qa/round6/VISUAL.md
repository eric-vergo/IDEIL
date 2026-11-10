# Round 5 V4: visual differences from VS Code 1.145.2 (Dark 2026)

Package V4 of `docs/PLAN-5.md`; status `docs/status/WP5-V4.md`. Reference: the running VS Code
1.145.2 on this Mac (passive `screencapture -l` window captures, 2x Retina, an unfocused window with
the editor tabs, the panel and the status bar showing) and its bundled workbench CSS / JS and theme
files (`Contents/Resources/app/out/vs/workbench/workbench.desktop.main.{css,js}`,
`extensions/theme-defaults/themes/2026-dark.json`) for the states the capture does not show. IDEIL:
`scripts/v3-shots.sh` states and the V4 scripts, 1440 × 900 points at 2x. Side-by-side images:
`docs/qa/round6/v4/` (IDEIL left / top, VS Code right / bottom). Measurements in points unless
marked px (device pixels).

Counts (end of round 4): 47 rows — S1 7 (7 fixed), S2 21 (20 fixed, 1 partly fixed with a reason: VIS-033),
S3 19 (13 fixed, 4 accepted with a reason, 2 open: VIS-023, VIS-046).
No open S1 or S2 row.

Counts (round 5, V5): 54 rows — S1 7 (7 fixed), S2 22 (22 fixed), S3 24 (22 fixed, 2 partly fixed with a reason:
VIS-025, VIS-047; none accepted), 1 note (VIS-054, no difference). No open row. V5's rows and status: `docs/status/WP5-V5.md`;
side-by-side images `docs/qa/round6/v5/`.

Counts (round 5, V6): 74 rows — VIS-060…079 added (18 fixed, 2 notes); no open row. V6's status:
`docs/status/WP5-V6.md`; images `docs/qa/round6/v6/`.

Severity: **S1** glaring, **S2** noticeable side by side, **S3** subtle. Status: `fixed (round)`,
`open`, `accepted` (with the reason).

| ID | Area | What | IDEIL (before) | VS Code | Sev | Status |
|---|---|---|---|---|---|---|
| VIS-001 | Tabs | The active tab is not connected: square top, no caps, no shoulders | square box, 1 pt sides | caps r7 (`cornerRadius.medium` + stroke) under the card border, shoulders r7 where the strip's bottom border bends into the sides | S1 | fixed (1) |
| VIS-002 | Tabs | The first tab active: its 1 pt side next to the card's border, a 2 pt band with a notch at the corner | doubled border | no side: the card's border is the edge (`.tab.active:first-child`) | S1 | fixed (1) |
| VIS-003 | Rendering | Rounded corners stair-stepped, 1 pt rounded outlines broken at the arc (raylib's 8-triangle fans, no AA) | every card, menu, pill, pick | exact arcs, 1 px coverage AA | S1 | fixed (1): SDF shader, `WP5-V4-rendering.md` |
| VIS-004 | Tabs | Hover on an inactive tab | the whole tab on the editor background #121314, square | a pill r4, inset 2, `color-mix(fg 6 %, strip)` #2A2B2C | S2 | fixed (1) |
| VIS-005 | Tabs | Hovered inactive tab's label | #8C8C8C | `list.hoverForeground` #BFBFBF | S3 | fixed (1) |
| VIS-006 | Tabs | Tab widths rounded up to whole editor cells | 0–7 pt extra at the right, uneven between tabs | natural width (padding 8, icon 16 + 6, label, actions 28) | S2 | fixed (1): packed at the natural width, points mapped to the tab's cells |
| VIS-007 | Text | UI text lighter and differently spaced (stb, SFNS default instance, no smoothing) | thinner stems; Helvetica Neue for bold | CoreText, SF Pro Text at 13, font smoothing; SF Semibold / Bold | S1 | fixed (1): CoreText atlas, `WP5-V4-text.md` |
| VIS-008 | Text | Editor text (Menlo) lighter; bold drawn twice 1 px apart | thin; fake bold | CoreText Menlo with smoothing; Menlo Bold | S2 | fixed (1) |
| VIS-009 | Icons | Codicons rasterised by stb | thinner strokes | CoreText-rasterised font glyphs | S3 | fixed (1) |
| VIS-010 | Title bar | Two title rows: the native 28 pt bar above IDEIL's 32 pt row | 60 pt of title | one 32 pt row with the traffic lights inset | S1 | fixed (1): full-size content view, transparent title bar, the lights centred in the row, drags / double presses off the controls (`WP5-V4-titlebar.md`); `IDEIL_TITLEBAR=native` keeps V3's |
| VIS-011 | Quick pick | Modifier order in key caps | ⌘ ⇧ M | ⇧ ⌘ M (macOS's ⌃ ⌥ ⇧ ⌘) | S2 | fixed (1) |
| VIS-012 | Quick pick | Group label (`recently used`, `other commands`) on every row | every row | first row of the group only, a 1 pt `pickerGroup.border` line above each group but the first | S2 | fixed (1) |
| VIS-013 | Quick pick | The row's × (remove from recent) on every recent row | always | only on the focused / hovered row | S2 | fixed (1) |
| VIS-014 | Quick pick | Key caps: an outline only | 1 pt `widget.border` | `keybindingLabel.background` #80808044, border #33333399, bottom border #44444499, r3 | S3 | fixed (1) |
| VIS-015 | Shadows | Stepped shadows (4 outlines 1 pt apart) | visible steps, heavier | CSS blurs: xl `0 0 20px` 15 %, lg `0 0 12px` 14 %, menus `0 0 8px 2px` #0000005C | S2 | fixed (1) |
| VIS-016 | Find widget | Flush with the editor's top, radius 4 at the bottom, 33 high | y = editor top | 4 below (`margin-top: 4px`), radius 8 all round, 34 high (`.find-widget`) | S2 | fixed (1) |
| VIS-017 | Dialogs | Dialog radius | 8 | 12 (`.monaco-dialog-box`: `cornerRadius.xLarge`), `shadow-xl` | S3 | fixed (1) |
| VIS-018 | Panel | An empty Problems / References tab: the message in the monospace cell font at the body's left edge | Menlo 12, x + 1 cell | UI font 13, 22 high, 20 in (`.message-box-container`) | S2 | fixed (1) |
| VIS-019 | Side bar | Part title `EXPLORER` 11 regular at 20 | 11 / 400 uppercase | modern UI: `Explorer`, 12 semibold, 8 in (`.modern-ui .part>.title>.title-label h2`; `modernUIUppercaseViewHeaders` defaults to false) | S2 | fixed (1) |
| VIS-020 | Side bar | Section headers (`REVIEW`, `OUTLINE`) 11 bold uppercase | 11 / 700 uppercase | modern UI: 12 semibold, capitalised (`Outline`; the folder's name as it is), 28 high (`applyPaneHeaderSize`: 28), no border, a 4 inset top line, r4, hover `list.hoverBackground` | S2 | fixed (1): type, 28 point headers (row hit testing by the rows' heights) |
| VIS-021 | Window | The shell does not follow the window's focus | always `titleBar.activeBackground` #191A1B | an inactive window's shell is `titleBar.inactiveBackground` #121314 (seen on the capture) | S2 | fixed (1) (scripted shots stay "focused"; `IDEIL_GUI_UNFOCUSED=1` for the inactive look) |
| VIS-022 | Side bar | Empty OUTLINE: `No symbols found in this docu…` cut | ellipsised | VS Code wraps the message | S3 | fixed (1): wraps onto the empty row below |
| VIS-023 | Status bar | `{}Lean 4`: the braces icon touches the label | 0 gap | the language status `{ }` codicon, 4 gap | S3 | fixed (5): the `bracket` codicon, its label's space after it; every icon–label gap from one table (`Ideil/UI/IconGap.lean`, `WP5-V5-spacing.md`) |
| VIS-024 | Tabs | Overflow by whole tabs with `‹ ›` | chevrons at the strip's ends | a 3 pt horizontal scrollbar on hover, no chevrons | S3 | fixed (5): the strip scrolls by points (wheel / trackpad deltas), a 3 pt scrollbar on hover, the active tab revealed, the actions pinned, drag auto-scroll (`WP5-V5-tabs.md`) |
| VIS-025 | Animations | No fades (scrollbar fade-out, menu fade-in, find widget slide) | instant | 0.2 s transitions | S3 | partly fixed (5): the scrollbar slider fades out in 800 ms (frames only while it fades, idle 0 % after); menu / quick pick / find animations not done (`WP5-V5-animations.md`) |
| VIS-026 | Welcome | The Welcome tab is the monospace cell page (a full-width selection bar, cell headings) | Menlo 12 rows | VS Code's getting-started page: a large title and dim subtitle, `Start` / `Recent` headings (18), actions as links with codicons, recent entries as link + dim folder | S1 | fixed (1): `PxWelcome` over the cell page (each row its cell row) |
| VIS-027 | Panel | A non-empty Problems list: `file:line:col severity: message` monospace rows | Menlo cells | 22 pt rows: the severity codicon, the message, dim the file and `[Ln, Col]` | S2 | fixed (1): pixel rows (a window that holds the selection; a point → its cell row) |
| VIS-028 | Activity bar | The active item's square and the item colours | `activityBar.activeBackground` #313233, icons at x 12 | modern UI: `list.inactiveSelectionBackground` #2C2D2E, the active icon #EDEDED, hover `list.hoverBackground` / #BFBFBF, icons at x 14 (lane 4 + (36 − 24) / 2) | S3 | fixed (1) |
| VIS-029 | Scrollbars | List slider width and corners | 10, square | modern UI: 8 (`applyScrollbarSize`), r4 (`.modern-ui .scrollbar>.slider`) | S3 | fixed (1) |
| VIS-030 | Quick pick | Corner radius; group label size | 12; 12 pt | modern UI: 8 (`.modern-ui .quick-input-widget`); the separator label `bodyFontSize.xSmall` 11 | S3 | fixed (1) |
| VIS-031 | Tabs / panel | The active tab's and the active panel pill's label colour | #BFBFBF (`tab.activeForeground`), the unfocused group's active tab #8C8C8C | modern UI: `modernTab.activeForeground` = `list.inactiveSelectionForeground` #EDEDED in both groups (sampled on the capture: the Terminal pill's label #EDEDED) | S2 | fixed (1) |
| VIS-032 | Editor | Indent guides | a `│` glyph from column 2 (centred in the cell) | a 1 point line at the left edge of every indent level from column 0 (`editorIndentGuide.background1`) | S2 | fixed (1) |
| VIS-033 | Hover / completion | Cell-drawn popups: no shadow; content in the editor font | 1 pt outline only | `.monaco-hover`: r8, `shadow-lg`, markdown in the UI font, code in the editor font | S2 | fixed (5): `PxHover`: the hover (UI font prose, editor-font signature and code, rule, status row, r8, shadow) and the suggest widget (editor font rows of the line height, kind codicons, bold matches, focus outline, details panel) on the pixel layer (`WP5-V5-popups.md`) |
| VIS-034 | Web tabs (F-12) | A toast (and the find widget, a menu, the quick pick, a dialog) over a docked web page is hidden under the native view (`blueprint/f12-split-blueprint-g1-v3.png`); the quick pick and menus hid the page instead | under the page / the page gone | VS Code's overlays are above its webviews | S1 | fixed (1): the page's host view gets a hole (a `CAShapeLayer` mask, even-odd) under every pixel overlay box (`PxChrome.overlayRects`) and passes presses there to the GL view (`hitTest`); a modal overlay also takes the keyboard back; the page stays shown under the quick pick and menus |
| VIS-035 | Web tabs (F-12) | A failed page has no failed state in the toolbar or the tab | the URL dim as usual, the globe | — (IDEIL's own toolbar) | S2 | fixed (1): `⚠ Cannot load` and the URL in the error colour in the toolbar, the `warning` codicon in the error colour on the tab |
| VIS-036 | Title bar (F-12) | The infoview toggle while the infoview yields to a split (QA8-103) looks off | dim, like off | — | S3 | fixed (1): the filled icon, dim (on, not shown); off is the `-off` outline |
| VIS-037 | Title bar | The layout toggles' icons | always the filled icons, dim when off | the filled icon while shown, the `layout-*-off` outline while hidden (both in the title bar's foreground) | S3 | fixed (1) |
| VIS-038 | Title bar | The traffic lights' spacing | centres 21, 41, 61 | 17, 40, 63 (the capture) | S3 | fixed (1) |
| VIS-039 | Tabs | The first tab of the second group, active: a left cap and side next to the groups' border | cap + side | no left side or cap (`.tab.active:first-child` in every group) | S3 | fixed (1) |
| VIS-040 | Web tabs | The toolbar is a monospace cell row (`◀ ▶ ⟳`, bold accent labels) | Menlo cells | Simple Browser's bar: codicon buttons, the URL in an input box, labelled actions | S2 | fixed (2): `PxWeb` (each item inside its own cells; presses keep the cell rules) |
| VIS-041 | Panel | The panel's body on the editor background | #121314 | `panel.background` #191A1B (the capture: the terminal's body) | S2 | fixed (2) |
| VIS-042 | Quick pick | Match highlights scattered (`Ligh**t** **Theme**`) | first occurrence of each character | a contiguous occurrence, a word start preferred (`matchesContiguousSubString`) | S2 | fixed (2) |
| VIS-043 | Tabs (light) | The connected strip in Light 2026 | `editorWidget.background` #FAFAFD (strip and active tab nearly the same) | `editorGroupHeader.connectedTabsBackground` #EAEAEA | S2 | fixed (2): the `tabBarBorder` slot's bg (generated) |
| VIS-044 | Dialogs | Secondary buttons' border | `button.border` (accent) | `button.secondaryBorder` #333536 | S3 | fixed (2) |
| VIS-045 | Tabs | At 1024 points with a split, the `›` overflow chevron sits right against the group's split button | chevron + split icon touching | (VS Code: no chevron, a thin scrollbar) | S3 | fixed (5) with VIS-024: no chevron; the tabs are clipped under the group actions |
| VIS-046 | Side bar | Editor zoom (Cmd-= / Cmd--) changes the side bar's width (its width is in cells) | the side bar narrows / widens with the editor font | VS Code's side bar keeps its width | S3 | fixed (5): pane sizes in points (`LayoutPrefs.*Pt`, new config / session keys); the side bar and panel cards identical at zoom −2, 0, +3 (gui-smoke probe) (`WP5-V5-panes.md`) |
| VIS-047 | Theme editor, key reference | Still the cell pages inside their tiles | Menlo cells | — (no VS Code counterpart: VS Code's settings / keyboard shortcuts editors are different pages) | S3 | partly fixed (5): the key reference and the theme editor's slot list in pixels (`PxHelp`, `PxThemeEd`); the theme sample, the colour picker, Find in Files, references, the sorry tracker, the scratchpad / terminal headers stay cells |
| VIS-048 | Side bar | Tree geometry (V4 took it from CSS without a capture): the twistie's chevron at the indent, the label 42 after it | chevron 3 left, icon and label 2 left of VS Code | `TreeRenderer`: padding 8 + 8 × (depth − 1), chevron `translate(3px)` in its 16 box, twistie 22, icon 16 + 6, guides at 16 + 8k | S3 | fixed (5) |
| VIS-049 | Breadcrumbs | Icon–label gap | 16 + 3 | 16 + 6 (`.monaco-icon-label:before`), a symbol 1 + 16 + 6 | S3 | fixed (5) |
| VIS-050 | Inputs | The palette's / find widget's caret 2 points wide (the editor's cursor) | 2 pt | the browser's 1 px caret in UI inputs (the editor's `cursorWidth` 2 stays) | S3 | fixed (5) |
| VIS-051 | Welcome | A breadcrumbs row (`⌂ Welcome`) under the tab | 22 pt row | none (no resource) | S3 | fixed (5) |
| VIS-052 | Suggest | Theorems and constants had no kind (`other`) | the text icon | Lean's `event` / `constant` kinds: `symbol-event` #EE9D28, `symbol-constant` | S3 | fixed (5): engine kinds `theorem` / `constant` |
| VIS-053 | Editor gutter | The diagnostic marker letters `E` / `W` / `I` and `✦` in the cell right before the text (`Wtheorem`) | letters glued to the code | glyph-margin style icons, no letters | S2 | fixed (5): codicons `error` / `warning` / `info` / `light-bulb` 9 pt over the blank cell (`PxGutter`) |
| VIS-054 | Window | The command centre text checked against VS Code's default `window.title` on macOS (`${activeEditorShort}${separator}${rootName}…`, separator ` — `) | `nav.lean — folder` | the same | — | no difference |
| VIS-060 | Infoview | The body in cells: `▾ Tactic state` bold Menlo with a text triangle, the goal in cyan bold, names uncoloured, `[ Restart File ]` as bracket text | cell page | the Lean 4 extension's infoview: UI-font `<summary>` heads, the goal count, `.goal-hyp` #FFCC00, `.goal-vdash` #569CD6, `.goal-case` #A1DF90, severity codicons, a primary `vscode-button` | S2 | fixed (6): `PxInfoBody` + `InfoviewState.gui` (`WP5-V6-infoview.md`; `v6/01_infoview.png`) |
| VIS-061 | Breadcrumbs | The Color Theme tab had a breadcrumbs row (`Color Theme`) | 22 pt row | none (no resource, like the Welcome page) | S3 | fixed (6) |
| VIS-062 | Panel: Search, References | Flat Menlo rows `Review/Basic.lean:5:9  text` | cell list | the search view's tree: file rows (chevron, file icon, name, folder dim, count badge), match rows with the match on `editor.findMatchHighlightBackground`, 22 pt rows | S2 | fixed (6): `PxPanelList` (`v6/02_search.png`) |
| VIS-063 | Panel: Sorries, Audit | `? A.lean:2:3  a1` with text glyphs `? ○ ✓ ✗` | glyphs as icons | codicons (`warning`, `circle-large-outline`, `check`, `error`), the name, the place dim | S3 | fixed (6) |
| VIS-064 | Panel buttons | `[Refresh]`, `[Run] [Clear] [History]`, `[Cancel]` as bracket text in body row 0 | ASCII buttons | view actions in the title bar (`refresh`, `play`, `clear-all`, `history`); Cancel a secondary button | S2 | fixed (6): `PxPanel.bodyButtons` |
| VIS-065 | Scratchpad | `λ>` prompt, `› ✓ ✗` marks, Menlo hint | terminal-ish | the Debug Console's look: UI-font hint, codicon marks, the input under a rule with a `chevron-right` | S3 | fixed (6) |
| VIS-066 | Panel body | The terminal / build / scratchpad text flush against the card's left edge | 0 pt | VS Code pads the terminal and the output views | S3 | fixed (6): the panel tile 12 pt in (`VsM.panelPad`); the terminal's columns leave the cells it takes |
| VIS-067 | Image tab | `[Fit] [1:1] [+] [−]  fit` and the info row in Menlo | ASCII toolbar | toolbar actions (`screen-full`, `1:1`, `zoom-in`, `zoom-out`), the scale and info in the UI font | S3 | fixed (6): `PxImage`; no checkerboard (see the status' remaining list) |
| VIS-068 | Theme editor | The colour picker a cell box (`◂R 187▸`, `[OK]`, `[B]old`) | cell widget | a VS Code widget: hue strip, swatch grid, inputs with chevron nudges, toggle buttons, OK primary | S2 | fixed (6): `PxPicker` (`v6/03_picker.png`) |
| VIS-069 | Diff tab | `│` between the halves, `- + ~` in the gutter | glyphs | the diff editor's 1 px split, `+` / `−` indicators, an overview ruler | S3 | fixed (6): `PxDiff` |
| VIS-070 | Editor gutter | The declaration marks `✓ ✓✓ ✗ ? ! ⟳` as text in the number column | glyphs | codicons (`check`, `check-all`, `error`, `question`, `warning`, `sync`) | S3 | fixed (6): `PxGutter` |
| VIS-071 | Input prompts | Find in Files / New File / Rename: the accept row `[Search]`, the query shown as key caps (`new` `file.lean`) | bug | VS Code's input box message: `Press 'Enter' to confirm or 'Escape' to cancel` | S2 | fixed (6): `PxPick` |
| VIS-072 | Toasts | No close button; one toast at a time | — | `codicon-close` on each toast; notifications stack | S3 | fixed (6): close buttons, older messages (shown ≥ 2 s) stack for 10 s, at most 2 |
| VIS-073 | Icon buttons | No tooltip on icon-only controls | — | the action's title after `workbench.hover.delay` (1500 ms on macOS) | S3 | fixed (6): `PxTargets.tooltipOps` (a frame when the delay passes; none otherwise) |
| VIS-074 | Hover | Below the line first | below | `editor.hover.above` (default on): above, below when it does not fit | S3 | fixed (6) (the suggest widget stays below-first) |
| VIS-075 | Tab strip | The 3 point scrollbar neither draggable nor fading (V5) | static | draggable, fades in 800 ms | S3 | fixed (6): `PxTabs.thumbEvents`, `tabBarFade?` |
| VIS-076 | Infoview | Its width moved by up to half a cell with the zoom (V5) | ±3.6 pt | fixed width | S3 | fixed (6): the tile point-exact (`Layout.infoPt`), the cells inside take what fits; the split ratio is still cells (≤ half a cell) |
| VIS-077 | Theme editor | Under an open quick pick the slot list showed its cell page | bug | — | S2 | fixed (6) |
| VIS-078 | 1x | Never rendered (no 1x display) | — | — | — | note (6): `IDEIL_GUI_SCALE=1` (1x backing store); at 1x the card borders are 1 px, text and codicons crisp (`v6_1x`, `v6/05_1x.png`); nothing to fix |
| VIS-079 | Presses | T1b's T5-02: a press with no prior pointer motion might be lost on pixel widgets | — | — | — | note (6): every widget hit-tests the press point (`toCell` / `actionAt?`; the hover state only draws); checked in the real app (`@!target`: a press with no hover first on a panel pill and a status item acted) and by stub checks per widget class (`V6 press without a prior move`) |
| VIS-080 | Explorer | New File / New Folder / Rename asked in the centred quick input (title, `[Create]` row), the place as a toast | quick input | VS Code edits inline in the tree: the input at the row's place and indent (new file after the sub-folders, new folder under the folder, rename on the row), 20 pt box with a 1 pt `focusBorder`, the icon following the typed name, `validateFileName`'s messages in a box under it (`inputValidation.error*` / `warning*`), Enter validates first, Esc cancels, blur commits a valid name | S2 | fixed (7): `RunTreeOps.treeInline?`, `PxSide` (`WP5-V7-tree.md`; `v7/01_tree_input.png`) |
