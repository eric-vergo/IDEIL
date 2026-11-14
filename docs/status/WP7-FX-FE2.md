# WP7-FX-FE2 status: fixes from the Feel 2 review

Branch `wt-fx-fe2` in `../IDEIL-wt-fx-fe2`, from `cfbcbcad`. Model: Opus. Preconditions FE17, FE18, FX7,
FX-TX: merged (`/tmp/ideil-merged/`). Spec: the task brief (no block in `docs/PLAN-7.md`). Record:
`/tmp/ideil-review/RV-FE2-result.json`, `RV-FE2-A.md`, `RV-FE2-B.md`, `RV-FE2-verdicts.md`; the reviewers'
scratch programs `/tmp/rev-rv-fe2-{verify,lean,work}`. Scratch of this package: `/tmp/fx-fe2-*`.

## Plan

1. A1 with B6: the panel lists' stored wheel view brought back in one place when the list changes under it
   (normal form against the current list; the tab's cell scroll at the same first row).
2. B1: background answers (lexer catch-up, big-file outline, outline merge) keyed by a nonce that is never
   reused; fuzz target edit-caches with more than one document per case.
3. B2 with A2, A3, B5: a press during an ease is tested against what is drawn; an ease ends when its
   surface closes, loses its document or is left (the editor's at its target).
4. A4 with B3: the sub-row offsets normalised on a change of the row height (editor, infoview, build output).
5. A5 with B9: sub-point coordinates outside the signed 32-bit range dropped or clipped before the C store.
6. A6 with B4: a background tab reloaded from disk compared once, not on every tick.
7. A7: Save As (a path change) while a catch-up runs no longer blocks the next one.
8. B7: the point pass's state kept structurally; the stub tests through the same step.
9. B8: the far-jump check presses the scroll bar.
10. `SplitView.proportionalOf` with all-zero sizes: reachability decided, repaired, session-file test.
11. Light gate; main merged; Docs to write.

## Steps

- [x] 0. worktree, symlinks, `.lake` clones; status file
- [x] 1. `29cdb84c` panel lists: `State.panelViewNorm` in `prepareFrame`; a replaced list drops the view
- [x] 2. `2ebb8224` job numbers (`State.jobSeq`, `nextJob`) for the catch-up and both outline tasks,
      answers matched by job only (also A7); fuzz edit-caches reopens the file (planted fault: caught after
      536 inputs, case kept in `tests/fixtures/fuzz/edit-caches/`)
- [x] 3. `22750a16` eases: due at the tick, advanced after the batch (`State.afterEvents`, called by
      `applyEvents`); runs checked by `postRun` (routing and `surfaceOwner`); the editor's ease keyed by
      (group, path), ended at its target on its document (planted fault: advance at the tick fails both press
      checks)

- [x] 4. `83716961` `State.normRowSubs` in `prepareFrame`: editor (every tab), infoview, build output,
      completion list re-split after a change of the row height
- [x] 5. `f93b4c9b` `ChromeOp.fitSub` (bound 2^30 hundredths) in `IdeilGui.drawChrome`; `subWord` saturates
- [x] 6. `bfb6f53a` `refreshInvisible` skips a tab whose scan holds its very lines (`samePtr`); the scan
      keeps the lines it was brought to. 200,001-line reloaded background tab: 674–699 µs a tick before
      (the whole-text comparison each tick made), 1 µs after; first frame 9.0 ms (timing lock, load 8.4)
- [x] 7. A7 folded into step 2 (answers matched by job only)
- [x] 8. `b16c466a` `IdeilGui.pxPass` replaces `pxSame` (whole state kept; frame when an event was taken
      or the state is not the very state given); stub helpers drive it; shell-step checks for the
      twisties, the tab strip's thumb, the toasts. No existing behaviour found broken by the stricter
      path: every field the four steps change was in the old list (read, and each step through
      `IdeilGui.step`)
- [x] 9. `1d03a590` `FarJump.Jump.thumb` presses the editor's thumb and drags it nine tenths down
      through the reducer; a check that the view lands there
- [x] 10. `d96b3a76` `proportionalOf` saves all-zero sizes as an even split; not reachable through the app
      (decision file); session files with `splitRatio = 0 0`, `splitWidthPt = 0`, `splitWidth = 0` restore
      an even split
- [x] 11. bug rows (block FX-FE2), decision file `docs/decisions/WP7-FX-FE2-view-ownership.md`; main
      `0e2d422a` merged (`a566daed`, BUGS.md: both blocks kept)

## Gate (light), on the merged head

- `LEAN_NUM_THREADS=8 lake build --wfail` (885 jobs) and `--wfail ideil-test ideil-gui-test ideil-fuzz
  ideil-product ideil-gui-product ideil-gui ideil` (1313 jobs): pass.
- `IDEIL_FXFE2_ONLY=1 ideil-gui-test` (ViewConsistency, SubPoint, InvisibleChars, Wheel, PixelScroll,
  PaneScroll, SmoothScroll, FarJump, OutlineHelpScratch, R6B5aHit digests, PxEmbed, SessionPoints,
  O1Outline): 442 passed, 0 failed. `IDEIL_FE17_ONLY=1`: 567 passed, 0 failed. `IDEIL_FE18_ONLY=1`: 898
  passed, 0 failed. Units `SplitViewTests.run`, `SessionPoints.run`, `FarJump.timingWithKeys`: 64 passed.
  `ideil-test`: 1081 passed, 0 failed. `ideil-fuzz --no-selftest`: FUZZ PASS (48 targets, 94,000 inputs,
  25 cases replayed). `IDEIL_FXTR2C_ONLY=1` (TrustFixes, before the merge): 379 passed.
- style, brand, purity, layer, local_headers, trust-suites, toolchain-suites, proofs-check: PASS.
- Not run (light gate): `qa.sh`, `accept.sh`, the pty suite, the goldens and hidden GUI flows, the feel
  runner (`wheel-smooth`), the engine suite.

## Docs to write

- Architecture, `manual/Manual/Architecture/UiChrome.lean` (smooth scrolling, around line 194): "The
  shell's tick advances the eases" is no longer true. Now: the tick marks the eases due
  (`SmoothScroll.SmoothState.due`) and they advance after the batch's events (`State.easeFrame`, through
  `State.afterEvents`, which `App.applyEvents` calls once per batch), so a press in the batch meets the
  state that was drawn. An ease belongs to one surface and one document: the editor's ease is keyed by
  (group, path) (`EditorRun.path`, was the tab index) and ends at its target on its own document when
  another is shown; a wheel run is posted only while the reducer routes its point to its surface and the
  surface shows what it showed at the notch (`State.postRun`, `State.surfaceOwner`); an editor group's
  run then moves its document by what is left.
- Architecture, `UiChrome.lean` line 172-173: the shell no longer keeps the point pass's state by a field
  list (`IdeilGui.pxSame` is gone). Now: `IdeilGui.pxPass` (one step shared by the shell and the stub
  tests) returns the whole state, the events left and whether it changed anything; the shell keeps the
  whole state.
- API page `manual/Manual/Api/IdeilGui/Loop.lean` line 74: `{apiDecl IdeilGui.pxSame}` names a removed
  declaration (the manual build fails on it); `IdeilGui.pxPass` is new. Regenerate with `api-coverage.sh
  --update`; new public declarations elsewhere: `State.panelViewNorm`, `PanelState.withListScroll`,
  `PanelState.dropView`, `State.nextJob`, `State.jobSeq`, `State.normRowSubs`, `State.resplit`,
  `State.surfaceOwner`, `State.postRun`, `State.easeFrame`, `State.afterEvents`, `ChromeOp.subBound`,
  `ChromeOp.fitSub`; changed signatures: `AppJob.leanOutline`/`AppMsg.leanOutline` and
  `AppJob.outlineMerge`/`AppMsg.outlineMerge` take a job number, `RunLexAhead.kickDoc`/`answerDoc`,
  `RunChrome.outlineAnswer`, `State.outlineMergeAnswer`, `LexAhead.rebase` (a job number),
  `LexAhead.Seed.job`, `LexAhead.Answer.job`, `SmoothScroll.WheelRun.owner`.
- Architecture, `manual/Manual/Architecture/UiViews.lean` (the guessed window and the catch-up, lines
  305-318): the catch-up's answer is taken by the tab that asked for it by its job number
  (`State.jobSeq`, never given twice in a run), whatever the tab's path is now; the same for a large
  file's outline tasks. A tab closed and opened again, or a reused `untitled-1.lean`, never takes the
  closed text's answer; Save As during a catch-up no longer waits 30 s for the next.
- Architecture (panel lists, FE13's section on the panel's wheel view): the wheel's view of a list is
  brought to its normal form against the list before every frame (`State.panelViewNorm` in
  `prepareFrame`: within the body's deepest position, the tab's cell scroll at its first row); a list
  replaced by a new one (a new search, references answered again, an audit or Sorries refresh) is shown
  from its top (`PanelState.dropView`).
- Architecture (pixel scrolling, FE12's section on `scrollSub`'s normal form): every position kept as a
  row and a part of it (each tab's editor position, its infoview's, the build output's, the completion
  list's) is brought below the row height before every frame (`State.normRowSubs`), so a zoom out keeps
  the normal form: the line moves on by the whole rows of the offset.
- Architecture (sub-point ops, FE11's section): sub-point coordinates are bounded before the back end
  (`ChromeOp.fitSub`: an op past 2^30 hundredths of a point dropped, a rule cut to it; applied by
  `IdeilGui.drawChrome`, again after a `shift` moves an op in its fields); `subWord` saturates.
- Architecture (invisible characters, TR14's section): a tab's scan is skipped when it holds the tab's
  very lines (`Invisible.Scan.update` always ends with the lines it was brought to), so a background tab
  reloaded from disk is compared once.
- Architecture (the split view, FE8's section): `SplitView.proportionalOf` of all-zero sizes is an even
  split (the layout's path independence holds for every split view it builds).
- FEATURES rows (each with its test): "A panel list that shrinks or is replaced under a scrolled view is
  drawn from a whole row; a press selects the row drawn" (`LeanTests/ViewConsistency.lean`
  `panelShrink`); "With smooth scrolling on, a press during an ease lands on what is drawn; an ease ends
  with its surface or document" (`ViewConsistency` `easeOwnership`); "A zoom keeps every scrolled pane in
  its normal form" (`ViewConsistency` `zoomOut`); "A large file reopened during its catch-up keeps its own
  colours" (`ViewConsistency` `sameFileJobs`, fuzz `edit-caches`). Coverage rows for
  `LeanTests/ViewConsistency.lean` in `manual/coverage.tsv` if the docs gate asks for them.
- User guide (smooth scrolling setting): nothing a user sees changes except that a click during an ease
  lands where the pointer is and closing a popup or switching tabs during an ease no longer leaves a
  position nobody chose; a sentence there is optional.
- No screenshot is stale (frames at rest are unchanged).
