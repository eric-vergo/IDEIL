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
| VIS-023 | Status bar | `{}Lean 4`: the braces icon touches the label | 0 gap | the language status `{ }` codicon, 4 gap | S3 | open |
| VIS-024 | Tabs | Overflow by whole tabs with `‹ ›` | chevrons at the strip's ends | a 3 pt horizontal scrollbar on hover, no chevrons | S3 | accepted: the chevrons are the cell strip's markers (click targets, keyboard-free scrolling); VS Code's needs a trackpad / wheel scroll the strip does not have |
| VIS-025 | Animations | No fades (scrollbar fade-out, menu fade-in, find widget slide) | instant | 0.2 s transitions | S3 | accepted: IDEIL draws only when something changes (idle CPU 0 %); timers for fades would cost that |
| VIS-026 | Welcome | The Welcome tab is the monospace cell page (a full-width selection bar, cell headings) | Menlo 12 rows | VS Code's getting-started page: a large title and dim subtitle, `Start` / `Recent` headings (18), actions as links with codicons, recent entries as link + dim folder | S1 | fixed (1): `PxWelcome` over the cell page (each row its cell row) |
| VIS-027 | Panel | A non-empty Problems list: `file:line:col severity: message` monospace rows | Menlo cells | 22 pt rows: the severity codicon, the message, dim the file and `[Ln, Col]` | S2 | fixed (1): pixel rows (a window that holds the selection; a point → its cell row) |
| VIS-028 | Activity bar | The active item's square and the item colours | `activityBar.activeBackground` #313233, icons at x 12 | modern UI: `list.inactiveSelectionBackground` #2C2D2E, the active icon #EDEDED, hover `list.hoverBackground` / #BFBFBF, icons at x 14 (lane 4 + (36 − 24) / 2) | S3 | fixed (1) |
| VIS-029 | Scrollbars | List slider width and corners | 10, square | modern UI: 8 (`applyScrollbarSize`), r4 (`.modern-ui .scrollbar>.slider`) | S3 | fixed (1) |
| VIS-030 | Quick pick | Corner radius; group label size | 12; 12 pt | modern UI: 8 (`.modern-ui .quick-input-widget`); the separator label `bodyFontSize.xSmall` 11 | S3 | fixed (1) |
| VIS-031 | Tabs / panel | The active tab's and the active panel pill's label colour | #BFBFBF (`tab.activeForeground`), the unfocused group's active tab #8C8C8C | modern UI: `modernTab.activeForeground` = `list.inactiveSelectionForeground` #EDEDED in both groups (sampled on the capture: the Terminal pill's label #EDEDED) | S2 | fixed (1) |
| VIS-032 | Editor | Indent guides | a `│` glyph from column 2 (centred in the cell) | a 1 point line at the left edge of every indent level from column 0 (`editorIndentGuide.background1`) | S2 | fixed (1) |
| VIS-033 | Hover / completion | Cell-drawn popups: no shadow; content in the editor font | 1 pt outline only | `.monaco-hover`: r8, `shadow-lg`, markdown in the UI font, code in the editor font | S2 | partly fixed (1): the shadow; the content stays cells (Lean's hover is code and goals: the editor font is the right font for most of it) |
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
| VIS-045 | Tabs | At 1024 points with a split, the `›` overflow chevron sits right against the group's split button | chevron + split icon touching | (VS Code: no chevron, a thin scrollbar) | S3 | accepted with VIS-024 |
| VIS-046 | Side bar | Editor zoom (Cmd-= / Cmd--) changes the side bar's width (its width is in cells) | the side bar narrows / widens with the editor font | VS Code's side bar keeps its width | S3 | open (the side bar width is a cell preference; points would need a preference migration) |
| VIS-047 | Theme editor, key reference | Still the cell pages inside their tiles | Menlo cells | — (no VS Code counterpart: VS Code's settings / keyboard shortcuts editors are different pages) | S3 | accepted: IDEIL-only tools; their text now has CoreText's weight |
