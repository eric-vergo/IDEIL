# WP7-TH12: drawing the slots nothing painted

2026-11-13, TH12. The theme file, the theme designer and the VS Code mapping knew 41 slots that no view
painted ("Not drawn yet."). Each was put in one of two groups:

- **(a)** the element exists in IDEiL, or drawing it is an addition to an existing view from state the
  app already has: **drawn**, in every front end that has the element, with VS Code's default behaviour
  as the reference for when it shows. 24 slots.
- **(b)** the slot belongs to a feature IDEiL does not have: **not drawn**, no half-feature invented.
  17 slots; they stay "Not drawn yet." and the designer treats them as before.

## How VS Code's behaviour was established

From the VS Code test copy's own code (`/tmp/ideil-vscode`, VS Code 1.145.3, `workbench.desktop.main.js`
and `workbench.desktop.main.css`; never the installed VS Code), read with a Python search over the
bundle, and the colour registry already in `vendor/vscode-theme/vscode-1.146.0.json`. Facts that decided
groups:

- `workbench.experimental.modernUI` defaults to `true` (floating panels, the layout IDEiL's GUI
  follows, `docs/decisions/WP5-V3-chrome.md`). In it the title bar border is not set
  (`modernUI === true ? undefined : titleBar.border`), the status bar's top border is hidden
  (`.floating-panels .part.statusbar:not(:focus).status-border-top:after{display:none}`) and the active
  activity bar item has no left border (`.modern-ui .activitybar … .active-item-indicator:before
  {border-left:none!important}`).
- The current line: the background only in the focused editor; the 2 px border
  (`current-line-exact`) only `if (!lineHighlight || lineHighlight.isTransparent() ||
  theme.defines(lineHighlightBorder))`, and only while the selection is empty
  (`_shouldRenderInContent`).
- The editor's scroll shadow: `.monaco-editor .scroll-decoration` 6 px, `box-shadow:
  scrollbar.shadow 0 6px 6px -6px inset`, shown while scrolled down.
- Status bar items of kind `prominent`: Restricted Mode (`$(shield) Restricted Mode`), Tab Moves
  Focus, column selection; `error` / `warning` kinds get their backgrounds.
- `editor.renderWhitespace` defaults to `selection`; `editor.selectionHighlight`,
  `editor.matchBrackets` (`always`), `editor.guides.highlightActiveIndentation`,
  `explorer.decorations.colors` and `editor.stickyScroll.enabled` default on; `editor.rulers` is empty;
  `terminal.integrated.cursorStyle` is `block`.

## The table

Front ends: G the GUI with pixel chrome, C the GUI in cells (`IDEIL_PX_CHROME=off`), T the terminal UI.
"Click" is `LeanTests/ThDraw.lean`'s per-slot check (`TH12 click: <key> is drawn in the <scene> scene …
and a click in the <region> names it`, through the owner probe, in the GUI and, where the cells show it
at 96 × 28, in the terminal); "(b)" rows are covered by `TH12: the undrawn slots are group (b)`.

| Slot | VS Code key | VS Code's default behaviour | Group | Drawn in | Scene, region | Test |
|---|---|---|---|---|---|---|
| `editor.currentLineBorder` | `editor.lineHighlightBorder` | 2 px box around the cursor line while nothing is selected, only when the theme gives the line no background or defines the border (Dark Modern, Dark+, Light+; not the 2026 themes) | a | G C | hover (Dark Modern), editor, line 6 | click G; `TH12: dark2026` / `light2026` look; `Dark Modern: … lineHighlightBorder` |
| `editor.indentGuideActive` | `editorIndentGuide.activeBackground1` | the guide of the block around the cursor | a | G C T (cells: when the indent guides are on) | workbench, editor, line 3; terminal scene's inner block | click G |
| `editor.bracketBorder` | `editorBracketMatch.border` | 1 px box around both brackets of the pair at the cursor | a | G C | workbench, editor, line 2 | click G |
| `editor.selHighlightBg` | `editor.selectionHighlightBackground` | the other occurrences of a one-line selection | a | G C T | menu, editor, line 16 | click G T |
| `editor.wordHighlightBg` | `editor.wordHighlightBackground` | occurrences of the symbol at the cursor, from the language server's document highlights | b | — | — | (b) |
| `editor.inactiveSelBg` | `editor.inactiveSelectionBackground` | the selection of an editor without the focus | a | G C T | terminal (focus in the terminal), editor, line 5 | click G T |
| `editor.whitespace` | `editorWhitespace.foreground` | blanks inside the selection as `·` (`renderWhitespace: selection`) | a | G C | workbench, editor, line 2 | click G |
| `editor.hoverHighlightBg` | `editor.hoverHighlightBackground` | the range a hover is shown for | a | G C T | hover, editor, line 6 | click G T |
| `editor.ruler` | `editorRuler.foreground` | nothing (`editor.rulers` empty) | b | — | — | (b) |
| `editor.codeLens` | `editorCodeLens.foreground` | code lens lines from the language server | b | — | — | (b) |
| `editor.stickyScrollBg` | `editorStickyScroll.background` | the sticky scroll header | b | — | — | (b) |
| `chrome.sectionHeader` | `sideBarSectionHeader.*` | the side bar's pane headers (folder, Outline) | a | G C T (cells: the folder row and `OUTLINE`) | workbench, explorer | click G |
| `chrome.activityActive` | `activityBar.activeBorder` | hidden in the modern layout (classic: 2 px bar left of the active item) | b | — | — | (b) |
| `chrome.statusBorder` | `statusBar.border` | hidden in the modern layout (classic: 1 px line above the bar) | b | — | — | (b) |
| `chrome.statusProminent` | `statusBarItem.prominent*` | prominent items (Restricted Mode) | a | G C T | split (a restricted folder's engine label), status bar | click G T |
| `chrome.statusError` | `statusBarItem.error*` | error items | a | G C T | dialog (a failed kernel check), status bar | click G T; flow |
| `chrome.statusWarning` | `statusBarItem.warning*` | warning items | a | G C T | split (a check that declined), status bar | click G T |
| `chrome.scrollbarShadow` | `scrollbar.shadow` | the editor's 6 px inset shadow while scrolled down | a | G | dialog (editor scrolled 2 lines), editor | click G |
| `chrome.dropdown` | `dropdown.*` | select boxes (settings editor, Output channel picker) | b | — | — | (b) |
| `chrome.dropdownBorder` | `dropdown.border` | the select boxes' border | b | — | — | (b) |
| `chrome.menuSeparator` | `menu.separatorBackground` | 1 px line between a menu's groups | a | G | menu, context menu | click G; flow |
| `chrome.notifyHeader` | `notificationCenterHeader.*` | the notification centre's header (not the toasts) | b | — | — | (b) |
| `chrome.peekBorder` | `peekView.border` | the peek view | b | — | — | (b) |
| `chrome.peekTitle` | `peekViewTitle*` | the peek view | b | — | — | (b) |
| `chrome.peekEditorBg` | `peekViewEditor.background` | the peek view | b | — | — | (b) |
| `chrome.peekResult` | `peekViewResult.*` | the peek view | b | — | — | (b) |
| `chrome.peekMatchBg` | `peekViewEditor.matchHighlightBackground` | the peek view | b | — | — | (b) |
| `chrome.titleBarBorder` | `titleBar.border` | not set in the modern layout (classic: 1 px line under the title bar) | b | — | — | (b) |
| `chrome.pickerGroup` | `pickerGroup.foreground` | a quick pick group's label (`recently used`) | a | G | search (the palette), quick pick | click G |
| `diag.hint` | `editorHint.foreground` | three dots under a hint diagnostic | b | — | — | (b) |
| `git.diffAddedTextBg` | `diffEditor.insertedTextBackground` | the inserted text of a line (all of an added line) | a | G C T | diff, editor | click G T |
| `git.diffRemovedTextBg` | `diffEditor.removedTextBackground` | the removed text of a line | a | G C T | diff, editor | click G T |
| `git.treeAdded` | `gitDecoration.addedResourceForeground` | an added file's name and letter in the explorer | a | G C T (cells: explorer hidden at 96 columns) | workbench, explorer | click G |
| `git.treeModified` | `gitDecoration.modifiedResourceForeground` | a modified file, and a folder holding changes | a | G C T | workbench, explorer | click G; flow |
| `git.treeDeleted` | `gitDecoration.deletedResourceForeground` | a deleted file | a | G C T | workbench, explorer | click G |
| `git.treeUntracked` | `gitDecoration.untrackedResourceForeground` | an untracked file | a | G C T | workbench, explorer | click G |
| `git.treeIgnored` | `gitDecoration.ignoredResourceForeground` | ignored files greyed | b | — | — | (b) |
| `git.treeConflict` | `gitDecoration.conflictingResourceForeground` | a conflicting file | a | G C T | workbench, explorer | click G |
| `terminal.text` | `terminal.foreground` / `.background` | the terminal's default text and background | a | G C T | terminal, terminal | click G T; flow |
| `terminal.cursor` | `terminalCursor.foreground` | a block cursor | a | G | terminal, terminal | click G |
| `terminal.selectionBg` | `terminal.selectionBackground` | the terminal's selection | a | G C T | terminal, terminal | click G T |

The hidden GUI flow (`tests/gui/th12_slots_mouse.txt`, `scripts/gui-smoke.sh --flow th12_slots`)
presses five of them in the real app's designer: `git.treeModified`, `editor.indentGuideActive`,
`chrome.statusError`, `terminal.text` (background) and `chrome.menuSeparator`.

## Group (b): what each feature would take

| Feature | VS Code's default | What IDEiL would need | Size | Slots |
|---|---|---|---|---|
| Peek view | Peek Definition / References open an inline editor with a result list | an embedded editor pane inside the editor, its list, keys and layout; a `peek` scene | large | `chrome.peekBorder`, `peekTitle`, `peekEditorBg`, `peekResult`, `peekMatchBg` |
| Sticky scroll | on: the enclosing declarations' header lines stay at the top | header rows from the outline above the text area (both layouts), clicks on them | medium | `editor.stickyScrollBg` |
| Code lens | shown when a language server sends lenses (Lean's does not) | `textDocument/codeLens` requests, rows between lines | medium | `editor.codeLens` |
| Rulers | none (`editor.rulers: []`) | a setting and vertical lines at its columns | small | `editor.ruler` |
| Symbol occurrences | on: the language server's document highlights | `textDocument/documentHighlight` on cursor moves, debounced, in the state | medium | `editor.wordHighlightBg` |
| Dropdown controls | select boxes in the settings editor and panels | a select widget (IDEiL has none) | medium | `chrome.dropdown`, `chrome.dropdownBorder` |
| Notification centre | the list of past notifications with its header, from the bell | the list view, its header and the bell item | medium | `chrome.notifyHeader` |
| Hint diagnostics | three dots under a hint | the hint severity carried from the engine (its boundary reads LSP hints as information; Lean's server sends none) and a dotted mark | small | `diag.hint` |
| Ignored files in the explorer | greyed | `git status --ignored` (or `check-ignore`) results in the git state | small | `git.treeIgnored` |
| VS Code's classic layout | off (`modernUI` is on by default) | a second, non-floating workbench layout | large | `chrome.titleBarBorder`, `chrome.statusBorder`, `chrome.activityActive` |

## Choices between real alternatives

- **The current line's outline by VS Code's rule in the data, not in the painter.** The painter draws
  the box whenever the focused group's cursor line shows and nothing is selected, in
  `editor.currentLineBorder`, falling back to the line's own background. Which presets show it is VS
  Code's rule applied to the generated tables (`ThemeSpec.ofRows`, `ThemeVsCode.drawsLineBorder`: a
  table whose line background is set and whose border is the registry default leaves the slot unset),
  and IDEiL Dark / Light leave it unset (`ThemeRules.rule`). *Rejected:* the painter testing whether the
  line background is `.default`: the owner probe makes every slot explicit, so the box's owner would
  always be `editor.currentLineBg` and no click could name the border; and leaving the box out where it
  does not show would change the frame's shape between the real and the probe frames (TH14's shape
  gate).
- **An outline in its surface's colour is no pair.** `Paint.SlotMap.pairs` skips ink whose drawn colour
  is the very slot channel of the surface under it; otherwise Dark 2026 and IDEiL Dark would count an
  invisible 1.0:1 failure for the current line's outline.
- **The terminal panel's slots follow the panel on the Dark+ family** (`darkExtras`: `{}`), so the
  terminal UI keeps the terminal's own colours there and Dark+ looks as before; the VS Code 2026 and
  Modern presets and IDEiL Dark / Light give them their colours.
- **The terminal's block cursor only with pixel chrome.** The cell GUI keeps the backend's caret (its
  colour is the frame palette's, one per frame); the terminal UI keeps the hardware cursor.
- **Status item kinds from the labels' own vocabulary** (`statusItemSlot?`): `✗` in an engine, kernel or
  check label is an error, `check: declined` a warning, `engine: - (restricted)` prominent (VS Code's
  Restricted Mode item).
- **The current line's outline is 1 point** (the decorations' box), VS Code's is 2 px.
- **Whitespace dots are measured as glyphs** (4.5:1); `editor.whitespace` is text on the selections in
  TH2's table and IDEiL's rule solves it as secondary text.

## Defaults taken, pending the owner's review

1. The three modern-layout borders (`chrome.titleBarBorder`, `chrome.statusBorder`,
   `chrome.activityActive`) are group (b): VS Code's default layout does not draw them.
2. Blanks in the selection are shown as `·` in the GUI only (VS Code's `renderWhitespace:
   selection`); the terminal UI keeps blanks, because the terminal's own selection copies the screen's
   characters.
3. The current line's outline is not drawn in the unfocused group of a split (VS Code draws it there
   for themes without a line background).
4. Folders holding changes take the modified colour (VS Code takes the most important child's).
5. Pairs with a colour the terminal's program chose (its 256-colour and 24-bit runs, its ANSI
   backgrounds) are not counted against IDEiL Dark / Light; VS Code raises them at run time
   (`terminal.integrated.minimumContrastRatio`, a feature IDEiL does not have).
6. A user's theme file that sets `editor.currentLineBorder` together with a line background now shows
   the outline (theme files written from the 2026 presets before this change carry both).
