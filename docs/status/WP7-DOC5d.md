# WP7-DOC5d: keep the manual building on main

Outcome: the manual builds again (`docs-build.sh` PASS, 511 pages) and the coverage checks pass, on
the head named in the hand-back.

## What was done

1. API pages regenerated (`api-coverage.sh --update`); no module page was removed.
2. `manual/Manual/Architecture/UiThemes.lean`: the Fix passage names `ThemeRecipe.fixOn` (Fix of
   one measured pair), `fixJointOn` (Fix all) and `fixJointIn` (the same for declared pairs); the
   removed `fixPairIn` is gone. No other name in `manual/Manual` pointed at a removed Fix function.
3. `docs/FEATURES.md` rows for `exportVsCodeTheme` and the colour theme export: the stub column names
   the four export checks that exist in `LeanTests/ThImport.lean` (refusals, asks before replacing,
   a link, a failing write), the wording says an existing colour theme is replaced only after the
   question is answered yes, and the GUI flow `th8_export` is listed.
4. The manual build failed on the generated page of `Ideil.UI.State.Cmd` ("maximum recursion depth",
   at `{apiDecl Ideil.UI.AppJob}`): the block term of a type with many constructors grew past the
   default limit when FX-THa added two `AppJob` constructors. `scripts/api-coverage.sh` now puts
   `set_option maxRecDepth 32768` before `#doc` on a page whose module has a type with 40 or more
   constructors (four pages: `AppMsg`, `Commands`, `State.Cmd`, `ThemeSlot`). The limit that works
   is between 8192 and 16384 for `AppJob`; 32768 leaves room.

## Checks run

`docs-build.sh`, `docs-coverage.sh`, `feature-coverage.sh`, `api-coverage.sh`, `style-check.sh`.

## Docs to write

Nothing new for the documentation pass beyond what FX-THa and FX-THb listed; the two repairs above
(UiThemes line 157, the export rows) were taken out of those lists. The wording of the themes
chapter for Export (asks "<name> already exists. Replace it?", replaces a link not its target) is
still in FX-THb's list.
