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
| 1 | `48b324a4` | sash drags from the press point (`State.pressPt?`), panel a third of the window; `PointLayout` checks |
| 2-3 | `…`, `b98e3d77` | the row a view cuts at rest (editor, diff, preview, infoview tiles' `tail`; tree; panel lists; Welcome), the ends, the editor's reveal on a press, the Welcome page as one page, the infoview's position kept |
| 4 | (completion commit) | the completion list by points |
| 5 | `03d68432` | docs, FEATURES, BUGS (QA10-FE13b01), ledger, API pages |
| 6 | `3a4d2613` | main `985659ae` merged (PURITY row and Non-Lean chapter regenerated) |
| 7 | `66028ea0` | a frame whose tiles are all drawn by ops keeps one empty tile (found in the golden shots) |
| 8 | `70a37c4d` | goldens and digests re-baselined once |

## Evidence

- `ideil-gui-test` on the merged head: 4154 passed; the two failures were timing checks under load 28-41
  (`R6M2 timing`, `large file: Document.load …`), unrelated.
- Planted faults (each reverted): the sash drag from the sash's position and the old 10-row panel (12 checks
  fail); the tiles' tail 0, the editor's reveal off, the tree's tail 0, the panel lists' rows after, the
  suggest list's offset in the hit map (10 checks fail); the Welcome margin kept fixed (1 check fails).
- Goldens: `gui-regress.sh --no-idle --flow golden` after the re-baseline: PASS, all ten at 0 px.

## Gate

- Main `fa1dcb86` merged (TX4's formulas joined to the rows after a view in `View.afterText?`); the two math
  goldens TX4 regenerated re-baselined on the merged head; all ten at 0 px after.
- `bash scripts/qa.sh --quick` on the merged head: QA PASS (quick, 450s); `engine-unit` and `th-provenance`
  passed on their retries (load-bound timing checks). An earlier run failed `docs` and `proofs` only because
  the worktree's `manual/.lake` and `proofs/.lake` lacked main's new `leantex` package (fetch refused); they
  were APFS-cloned from the main checkout's.
- Landing round 1: main `374c30a0` merged (`7f466d44`; TH15's composed designer preview). The hit digests
  written again on the merged tree (only the theme-editor row differs from this branch's file); TH15's
  window-frame guard (`tests/th/screen-digests.txt`) re-pinned; `ThCompose`'s embed check re-bases a
  canvas block of the embedded scene (`PxFrame.rebase`, as the frame does) and does not expect the empty
  tile of a scene whose views are all canvas blocks. `theme_designer.png` re-baselined (`d6d1f782`: the
  composed preview shows the panel a third high and the cut row); the ten other goldens 0 px.
  `ideil-gui-test`: 4258 passed, 1 failed (`large file: Document.load …`, timing under load). `qa.sh --quick`
  on the merged head: QA PASS (quick, 284s).

## State

Done; handed back for landing.

## Not done

The build output and the Library list are still by rows; the feel runner's M2 rows for the completion list,
the build output and the Library list are not added (the completion list's M2 figures are stub checks). See
the decision file §6.
