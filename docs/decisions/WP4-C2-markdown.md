# WP4-C2: Markdown preview tab and hover markdown

Round 4, package C2 (`docs/PLAN-4.md` "Markdown (C2)", design
`docs/plan4/c-languages-markdown-image-split.md` C2).

## What landed

- `Ideil/UI/Markdown.lean` (pure): `Block | heading | para | code | list | quote | rule | table |
  image`, `parse` (ATX and setext headings, paragraphs, fenced and 4-space code, bullet / ordered
  lists with nesting by indentation, lazy continuation lines, blank lines inside a list, task
  boxes `☐`/`☑`, block quotes, rules, GFM tables with alignment, a lone image, HTML comments
  skipped), `decodeEntities` (named set + `&#NN;` / `&#xHH;`), `render`, `renderPlain`,
  `headingToggles`, plus `rowLines`, `plainOf`, `slug`, `anchorBlock?`, `headingLevels`.
  Inline Markdown is `MarkdownLex.inlines` (C1's tokenizer), recursively inside `**…**` / `*…*`
  / link text.
- `Infoview.Toggle.mdHeading i`; `Infoview.layoutLines ls width : Built` factored out of
  `buildAll` (which now calls it; the infoview goldens are unchanged).
- `Theme.mdHeading/mdEmph/mdCode/mdLink/mdQuote/mdRule` (structure defaults derived from
  `token .keyword` + bold, `token .attribute` + italic, `token .string`, `accent` + underline,
  `dim`, `borderLine`; `Theme.ofSpec` maps the same slots explicitly; no new `ThemeSlot`).
- `Ideil/UI/MarkdownState.lean`: `MarkdownView {collapsed srcGen dueAt width rows text}`,
  `DocKind.markdownSrc?` / `isMarkdown`. `DocKind.markdown (src)` (Diff.lean),
  `EditorDoc.previewOf`, `EditorDoc.md` (appended).
- `Ideil/UI/RunMarkdown.lean`: `previewPath`, `displayName`, toolbar `buttons` / `buttonAt`,
  `rowAt`, `headingAt?`, `linkAt?`, `headingRow?`, `decos`; `State.openPreview side`,
  `refreshPreviews`, `mdRender`, `mdToggle`, `followLink`, `mdActivate`, `mdKey`, `mdMouse`,
  `mdPointer?`; `RunMarkdown.handle` (`mdPreview`, `mdPreviewSide`).
- Commands `Markdown: Open Preview` (Ctrl-Shift-V, shown Cmd-Shift-V in the GUI; the terminal
  cannot tell Ctrl-Shift-V from Ctrl-V, so it uses the palette or the menus there) and
  `Markdown: Open Preview to the Side` (Ctrl-K V). View menu entries; text context menu and tab
  context menu `Open Preview` / `Open Preview to the Side` on Markdown tabs
  (`ContextMenu.forText/forTab` `markdown` flags; tab items use the new
  `MenuAction.previewTab i side`, which switches to tab `i` first).
- `Cmd.openUrl url`; `App.openUrl` spawns `/usr/bin/open <url>` (`xdg-open` elsewhere) through
  `Ideil.Rt.IO.spawn`, reaped by a task.
- View: `drawMarkdown` (blank gutter, toolbar, rows from `scrollLine`, the cursor row in the
  selection colour while focused), one dispatch line, cursor hidden, `RunMarkdown.decos` (GUI
  `hline … bottom` under H1/H2 rows). `IdeilGui.Loop.shapeAt`: a hand over the toolbar
  buttons, heading rows and links.
- Hover: `HoverState.doc` (appended); `Hover.layoutLines` renders the docstring with
  `Markdown.renderPlain` (code spans without backticks, no `**`, bullets, blank rows between
  blocks) inside the same `maxRows` / `…` budget; `View.drawHover` styles every docstring row
  whose rich text equals the plain row with `Markdown.render`'s cells (code in `mdCode`, bold,
  links), the plain row otherwise.
- Tests: `LeanTests/MarkdownPreview.lean` (lean_lib `C2Tests`, run by `ideil-gui-test`), fixtures
  `tests/fixtures/md/{basic,lists,code,table,links}.md` with `*.expected.txt` (width 60) and
  `basic.30.expected.txt`, pty `tests/scenarios/83_markdown_preview.txt`, GUI
  `tests/gui/markdown_mouse.txt` (+ the `r6` line in `scripts/gui-smoke.sh`).

## Decisions and deviations

- **Escapes**: the brief says "backslash escapes via `Hover.unescapeMd`". The inline tokenizer
  (`MarkdownLex.inlineToks`) already turns `\*`, `\(`, … into the character, so the renderer
  and the hover pass the raw docstring; running `unescapeMd` first would turn `\*x\*` into
  emphasis. `Hover.unescapeMd` stays (QA6-523 tests pass: the rendered rows are the same).
- **Soft line breaks join** (Markdown paragraphs): a docstring whose lines were shown one per
  row now flows as one paragraph. `LeanTests/Unit.lean` "hover at most 8 rows" now separates
  its 20 lines by blank lines (one character changed).
- **`MarkdownView.text`** added beside the pinned fields: the last rendered source text, so
  folding, resizing and `#anchor` links still work after the source tab closes.
- **`refreshPreviews` takes no `cmds`** (the source's `editGen` already records the edit).
  Timing: the edit sets `dueAt := nowMs + 300` (`nowMs` is the last tick's clock); the first
  tick at or after it re-renders. `App.applyEvents` gains one line: a tick while a preview has a
  pending `dueAt` asks for a frame (ticks do not otherwise redraw).
- **Layout**: a preview tab hides the infoview (like the theme editor and diff tabs) and
  `State.editorRows` is one less on a preview (the toolbar row), so `ensureVisible` keeps the
  cursor row on screen. Both are one-line edits in `State.lean`.
- **Preview tab language** is `Lang.text` (no engine, cheapest scanner); the status bar says
  `Plain Text`.
- **"To the side"**: the split editor (C4) does not exist yet. `openPreview true` opens the same
  second tab as `openPreview false`; the C4 hook is the comment line in `State.openPreview`
  (`if side then s.openInOtherGroup doc`). The toolbar's `[Open to the side]` button opens the
  source as a tab for now (comment line in `State.mdButton`); C4 should open the source in the
  other group there.
- **Mouse**: a left press on a heading row folds it (anywhere on the row); on a link cell it
  follows the link; elsewhere it moves the preview's cursor row. Drag / release are consumed
  (no text selection in the preview). The wheel and the right button go to the editor (scroll,
  context menu).
- **Links**: `http(s)://` and `mailto:` → `Cmd.openUrl`; `#anchor` → GitHub slug match of a
  visible heading (cursor and scroll to it; a folded one says so); anything else → `.openFile`
  of `src.parent / path` (the `#fragment` dropped, `%20` decoded, absolute paths kept).
- **GUI script size**: `tests/gui/markdown_mouse.txt` starts with `resize 100 32` (gui-drive's
  window opened at 140 × 40 on this machine, which moves every cell).
- **Lists**: a nested list is drawn with `◦` / `▪`; only the top level is numbered (the block
  keeps one `ordered` flag, as pinned). A change of bullet or delimiter starts a new list.
- **Tables** wider than the pane: the last column is not padded and has no closing border, its
  cells wrap with continuation rows indented to the column, the separator is cut at the pane
  width (real-input finding on the Rokicki README; no horizontal scroll).
- **Theme changes** do not re-render an open preview until its next render (edit, fold,
  resize).
- **Merge fix**: merging main at `217bac8` showed `Reduce.markSaved` without the `let s :=`
  that C1 had (W1's merge dropped it); fixed here and identically on main (`423e0d2`).
- Verso blueprint chapters are `.lean` files: out of scope (they stay Lean tabs); only
  Markdown files (`README.md`, `blueprint/README.md`) preview.

## Not built

Scroll sync between the source and the preview; inline images (C3 could draw them later, the
row says `[image: alt]`); syntax colours for fences other than `lean`; HTML beyond `<br>` and
`<img alt>`; nested block quotes.

## What later packages can reuse

- B2 (blueprint reader): `Markdown.render` (styles from the `Theme.md*` fields, link spans with
  `kind := "link"`), `Infoview.layoutLines` for any collapsible-line page, `RunMarkdown`'s
  pattern (toolbar row + rows from `scrollLine` + `editorRows` minus the toolbar).
- B3: the `App.lean` `.openUrl` arm is the single place to route links into the web window.
- C4: the two hook lines named above.
