# WP3-U8: VS Code chrome and declaration marks

Status: accepted (U8)

Design: docs/plan3/ui.md §U8. This file records where the implementation differs or had to choose.

## Chosen

1. **Gating.** `ChromePrefs` lives in `Layout.lean` (`LayoutPrefs.chrome`, all `false`). `State.withChrome env`
   (`RunBounds.lean`, one line in each shell after `withBar`) sets every part from `chromeOn`:
   `IDEIL_CHROME=on|off` wins, then `UIConfig.chrome` (applied now; it was stored only), then the
   shell (GUI on, terminal off). There are no per-part palette toggles. `IDEIL_CHROME=on` in the
   terminal still turns on the U9 command bar (≥ 100 columns), as before.
2. **Geometry.** Only the breadcrumbs change the layout: one row (`Layout.breadcrumbs`,
   `Region.breadcrumbs`) under the tab bar, shown even with one document, dropped when the pane
   is shorter than tab bar + 4 rows. With `chrome := {}` and with every other part on, `compute` is
   identical to before (unit check over five window shapes, including with the command bar).
3. **Declaration marks are not gated** and use the gutter's cell 0, which is always blank (the
   number is padded to `numW ≥ digits + 1`). The glyph comes from `Chrome.declGlyph`: `✗` error or
   kernel failed > `?` sorry > `!` warning > `⟳` pending > `✓✓` accomplished + verified > `✓`
   accomplished, or `ok` + verified; a plain `ok` declaration (a `def` the kernel did not check)
   has no mark. `✓✓` needs two blank cells (line numbers below 100 at the default width),
   otherwise `✓`. The mark is on the declaration's start line (`UIDeclStatuses.atLine`, the stale
   index) and only when every line of the declaration (first 400) still maps to its old index, so
   an edit inside the body clears it until the next status.
4. **Colour: `✓` uses `chrome.success` (`#89D185`, VS Code's green), no new `declProved` slot.**
   `?`/`!` use the warning diagnostic's foreground, `✗` the error's, `⟳` `dim`. `Theme` gained the
   fields `breadcrumbFg` and `indentGuide` for the existing slots. The GUI's Dark+ status bar is
   `#CCCCCC` on `#181818` (so `guiOverlay` has 8 slots, the test was updated).
5. **Breadcrumbs.** Path from `FileTree.relTo root (absOf cwd path)`, then the enclosing symbols
   outermost first. `UISymbol` gained a defaulted `range` (filled from the engine's symbol range in
   the bridge), since the selection alone cannot tell what encloses the cursor. A press on a
   directory opens quick open with `dir/`, on a symbol `Command.outline` (the `@` quick pick).
6. **Symbols request.** `RunChrome.kick` (hook in `update`) asks once per `editGen` while the
   breadcrumbs or the outline are shown, as an `auto` navigation request that waits for a free
   slot (E3's rule; its own unanswered request counts as free). Requests made before the bridge
   knows the document are dropped by the bridge, and an engine still elaborating answers no
   symbols, so an empty answer is not cached and the request is repeated every 3 s (`retryMs`)
   until it gets symbols. Not for the external engine, read-only or diff tabs.
7. **Outline section.** The tree gets `h - outlineRows`; the section is at most half the sidebar
   (folded: the header only). It reacts to the mouse (header folds, row jumps with `pushNav`);
   there is no keyboard selection inside it: Ctrl-T (outline quick pick) is the keyboard way.
8. **Tab `×`.** The label is ` name × `; `tabAt` returns `(i, onClose)`, true on the label's last
   two cells. The `‹ ›` overflow markers and QA6-119's box geometry are unchanged (the labels are
   just wider).
9. **Status items.** `statusText` = `statusPlain` (the old function, unchanged) or `statusChrome`:
   `IDEIL  ⑂ main  ⊗ E ⚠ W  <old text without the branch>  Spaces: 2  UTF-8  LF  {} lean4 | F1 help`.
   The right items are dropped Spaces → UTF-8 → LF → `{} lean4` while the file name would be
   shortened; then the old rules apply. Counts are over `State.problems`. Clicks (only with
   `statusItems`): `Ln …` → Go to Line, `⊗ … ⚠ …` → Problems, `⑂ …` → Git: Refresh.
10. **Infoview.** `InfoviewState` gained `buttons`, `file` (copied by `State.infoState`) and
    `paused`; `Toggle` gained `pin | pause | restart`. The title row has no row toggle (it carries two
    buttons): `Infoview.titleButtonAt` maps the column. `[ Restart File ]` is the last row with the
    `.restart` toggle; press and Enter on it run `Command.restartEngine` (handled in `RunChrome`
    before U11's handlers, so it never lands in `collapsed`). `‖` sets `paused`;
    `State.goalsAllowed` is false then and the bridge's `wanted` includes it (no goal requests).
    With buttons on, the header reads `▾ Tactic state  2 goals` (count in `accent`) instead of
    `Tactic state (2 goals)`.
11. **Panel.** ` ⤢ ×` in the last four header cells; `⤢` sets `panelRows := some (rows - 5)` and
    remembers the old value in `State.panelRowsPrev`. Hit-tested in `RunChrome.mouse`, which runs
    before `boundaryMouse` and `p4Mouse`. GUI: the active panel tab gets a bottom `accent` line.
12. **Tests.** The pty harness sets `IDEIL_CHROME=off`; `scripts/gui-drive.sh` (so `gui-smoke.sh`
    and `gui-regress.sh`) passes `IDEIL_CHROME=off` before `GUI_DRIVE_ENV`, which can turn it on.
    `64_boundaries` drops `env IDEIL_CHROME=on` (keeps `IDEIL_COMMAND_BAR=on`). Scenarios with an
    engine whose rows start at the gutter now allow a mark in column 0.

## Open

- The GUI font has no `⤢` (it draws a filled box); `⌖` renders small. A font fallback or other
  glyphs would fix it.
- The outline has no keyboard focus; the tree's own scroll still assumes the full sidebar height,
  so keyboard selection near the tree's bottom can sit under the outline section.
- A symbol answer that is genuinely empty is asked again every 3 s while shown.
