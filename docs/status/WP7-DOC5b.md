# WP7-DOC5b: keep the manual building

Package DOC5b of round 7: regenerate the generated API pages and repair the hand-written chapters that
named things the fix packages removed or renamed. Nothing else (the rest of those packages' "Docs to
write" lists belongs to the second documentation pass).

## Steps

- [x] 1. `bash scripts/api-coverage.sh --update`: 27 generated pages changed, none to delete (no module
      was removed). Committed alone.
- [x] 2. Manual build under a gate slot; repaired, with no history in the text:
  - `manual/Manual/Architecture/UiChrome.lean`: the point pass is `IdeilGui.pxPass` (whole state kept; the
    old field filter `pxSame` is gone); the eases are marked due at the tick and advance after the batch's
    events (`State.easeFrame`, `State.afterEvents`); an ease belongs to one surface and one document
    (`State.postRun`, `State.surfaceOwner`).
  - `manual/Manual/Architecture/Sites.lean`: a page's code is run by the Scratchpad's Run button, not by
    Enter; the fill keeps the focus where it was.
  - `manual/Manual/Architecture/Engine.lean`: route `own` runs IDEiL's `lean --server` by full path;
    route `missing` (toolchain not installed, or a `lean-toolchain` that is empty, malformed or not read)
    runs it in `/`, outside the project, with the warning.
  - `docs/FEATURES.md`: the flow names `th12_slots`, `golden_pane_math` (renamed files); the Books row's
    check names and wording (the book stays active in a split; Run runs, Enter does not); a row for the
    test hook `IDEIL_GOALS_DELAY_MS`.
  - `manual/Manual/Guide/Environment.lean`: `IDEIL_GOALS_DELAY_MS` described.
- [x] 3. Finish: `docs-build.sh` PASS (508 pages), `docs-coverage.sh`, `feature-coverage.sh`,
      `api-coverage.sh` PASS on the merged head (main had nothing new to merge); style, brand, purity PASS.

## Found while doing it

- `Ideil.Project.elanHome` was named by no hand-written chapter any more: the regenerated Workspace API
  page no longer lists it, so no hand edit was needed. `manual/coverage.tsv` named neither renamed flow.
- `{name}` of an `IdeilGui` declaration does not resolve in UiChrome (the chapter imports `Ideil.UI.App`
  only), so `IdeilGui.pxEvents` / `IdeilGui.pxPass` stay plain code spans as before.
- `style-check.sh` reports 15 violations in 4 files that are not in the enforced list (pre-existing; the
  enforced list has 0).

## Docs to write

Not repaired here (second documentation pass): the remaining "Docs to write" items of FX-ENa (Guide
Toolchains and Troubleshooting, Architecture Project, Rt, Testing, new API declarations' prose), FX-FE2
(UiViews catch-up and job numbers, panel lists, normal forms, `fitSub`, invisible-character scan, split
view; FEATURES rows for `ViewConsistency`), FX-TR1 (web tab guide text, scratchpad, Sites server section,
engine message cuts, git `callEnv`, logs, SECURITY.md rows) and FX13.
