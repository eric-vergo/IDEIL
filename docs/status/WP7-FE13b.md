# WP7-FE13b status: scrolling and layout details as VS Code

Branch `wt-fe13b` (worktree `/Users/eric/Github/IDEIL-wt-fe13b`), cut from main `c5d22788` (FE9, FE10, FE12,
FE13, LB3 merged). Model: Opus. Spec: the task brief; decisions 78 and 85. Decision and observation record:
`docs/decisions/WP7-FE13b-vscode-scrolling.md`.

## Plan

0. Observe VS Code (harness session `scrollobs`), record per case.
1. Layout details: a sash drag measured from the press; the panel's automatic height a third of the window.
2. The editor: a press on a partly shown line reveals it whole (lists keep their rule: VS Code's do not scroll).
3. The partly visible row at rest: the editor and every FE13 surface (one clip and one maximum per surface).
4. Point scrolling for the completion list, the build output and the Library list.
5. The Welcome page's top margin scrolls with the page; the infoview keeps its point position across updates.
6. Feel runner M2 rows (completion, build output, Library); click tests at every part-row offset.
7. Goldens and digests re-baselined once; docs; gate; main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `5f11c857` | the `scrollobs` session, three runs, the observation record |
| 1 | (this commit) | sash drags from the press point (`State.pressPt?`), panel a third of the window; `PointLayout` checks (`sashFromPress`, `panelThird`); `IDEIL_SCROLL_ONLY` |

## Evidence so far

- `IDEIL_SCROLL_ONLY=1 ideil-gui-test`: 100 passed, 0 failed. Planted faults (the drag from the sash's
  position, the old 10-row panel): 12 checks fail, among them all four `pressed anywhere on it` checks and both
  panel-height checks; restored.
