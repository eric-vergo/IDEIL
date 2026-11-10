# WP5-V5 status: polish after the visual review (VS Code 1.145.2, Dark 2026)

Branch `wt-v5` (worktree `/Users/eric/Github/IDEIL-wt-v5`, cut from main `b29b139`). Rows:
`docs/qa/round6/VISUAL.md` (VIS-023…054); side-by-side images `docs/qa/round6/v5/`. Decisions:
`docs/decisions/WP5-V5-{popups,tabs,panes,spacing,animations,pages}.md`. Not merged, not pushed.
Resume: read the items below, continue at the first one not `done`.

## Items

| # | Item | State | Where |
|---|---|---|---|
| 1 | VIS-033 editor popups in pixels | done: hover (UI prose, editor-font signature / code blocks, rule, Go to Definition status row, r8, shadow-lg, scroll + slider), suggest widget (editor font, line-height rows, kind codicons + colours, bold matches, focus outline, details panel, slider); targets `hover`, `hover.link`, `suggest`, `suggest.row:<k>`, `suggest.item:<label>`, `suggest.details`; signature help / inline rename / diagnostic hover actions do not exist in IDEIL (rename = quick pick, code actions = `PxMenu`) | `Ideil/UI/PxHover.lean`, `c/ideil_gui_uitext.c` (font 1 in chrome) |
| 2 | VIS-046 pane sizes in points | done: side bar / panel cards exact across zoom (probe), infoview and split derived (≤ half a cell), point-precise sash drags, `sidebarWidthPt`, `infoWidthPt`, `panelHeightPt`, `splitWidthPt` in config and session, cells written at Menlo 12 | `State.syncPanePts`, `Layout.compose`, `PxFrame.fitGrid` |
| 3 | VIS-023 icon gaps | done: one table `IconGap`; status `{}` = `bracket` codicon; breadcrumbs 16 + 6 / 1 + 16 + 6; tree twistie / indent per `TreeRenderer` | `Ideil/UI/IconGap.lean` |
| 4 | VIS-024/045 tab overflow | done: scroll by points (OS deltas, `Mouse.amount`), 3 pt scrollbar on hover, reveal on activation, actions pinned / tabs clipped, drag auto-scroll, `@tab:` scrolled into view first | `State.pxTabScroll`, `PxTabs` |
| 5 | carets, Welcome crumbs, command centre, tree | done: UI input carets 1 pt (editor 2); Welcome without breadcrumbs; command centre text already VS Code's macOS default (VIS-054); tree re-derived from VS Code's JS / CSS (VIS-048), checked at depth 5 (`v5_tree_mouse`) | `PxChrome.caretOps`, `State.layout` |
| 6 | VIS-025 animations | partly: the slider fade-out (800 ms, frames only while it runs, idle 0 % after); others not done (`WP5-V5-animations.md`) | `PxScroll`, `Loop.present` |
| 7 | VIS-047 cell pages | partly: key reference (`PxHelp`) and the theme editor's slot list (`PxThemeEd`) in pixels; the remaining cell pages listed in VISUAL.md | |
| 8 | 1x / small window sweep | see "Sweep" | |
| + | VIS-053 gutter letters | done: `PxGutter` codicons | `Ideil/UI/PxGutter.lean` |

## Timings (`ideil-gui-test`, `V1Pixel.timing`, 3 runs)

| Measure | Before (V4, `b29b139`) | After |
|---|---|---|
| 50k-line frame, first | 305–323 ms | 307–315 ms (543 ops) |
| keystroke frame | 7–9 ms (161 ops, chrome 91) | 8–9 ms (163 ops, chrome 93) |
| chrome ops (87) | — | 2.4–2.6 ms |
| idle CPU (gui-regress) | 20 ms / 10 s | see Acceptance |

## Reference states for T1 part 2 (golden images)

`scripts/v3-shots.sh` states **all change pixels** with V5 (compared with V4's at > 8 per channel):
`v3_1_project` (tree twistie / icon / label offsets, breadcrumbs gap, status `{}` codicon),
`v3_2_split_tabs` (no `›` chevron: the strip scrolls; the tab under the actions is clipped),
`v3_3_problems`, `v3_4_palette` (the caret now 1 pt), `v3_5_tab_menu`, `v3_6_find` (caret), `v3_0_empty`
(no Welcome breadcrumbs). Goldens must be regenerated after the V5 merge.
