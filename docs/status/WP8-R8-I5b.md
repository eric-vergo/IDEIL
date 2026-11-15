# WP8-R8-I5b status: main green again (FX-S2); long-line editing, undo cost, warm reopen

Seat O2, branch `wt-r8-i5b`, worktree `/Users/eric/Github/IDEIL-wt-r8-i5b`, from main `a92db35f`. Scratch
`/tmp/r8-i5b-*`. Part A (FX-S2) lands on its own first.

## Part A (FX-S2): the quick gate's five failures and their class

- [x] 1. Normal theme digests: only the two new slots moved. Evidence: `ThemePreview.specHash` of IDEiL Dark
      and IDEiL Light with `chrome.banner` and `chrome.bannerIcon` filtered out equals the old pins exactly
      (12745164017942923044, 12909883661200814675); the banner slot is the list's active selection (fg and bg),
      the icon its fg. Pins updated in `LeanTests/ThFixes.lean` with that note.
- [x] 2. `TH8_theme_import.txt`: the count follows the slot table (`[0-9]+ at default` in the scenario;
      `ThImport` checks `ThemeSlot.all.size - 17`).
- [x] 3. `ProvedProperties.lean` regenerated (153 theorems); the batch gate runs `proofs-check.sh` when the
      branch changed `proofs/` or a module the proofs import.
- [x] 4. Docstrings on the four `LeanTests/Scaffold.lean` checks.
- [x] 5. 12 FEATURES errors: all mis-filed rows, no unrun test (SearchOnType is a stub module: moved to the
      stub column; `147_search_on_type` is a pty scenario; `live_present` is the smoke arm run by
      `tests/gui/live_present_check.sh`; three renamed checks; `statusBarVisible` added to the feature dump's
      config).
- [x] 6. Also stale on main `a92db35f`: four API pages (`api-coverage.sh --update`).
- [x] 7. The class: `batch-gate.sh` now always runs every fast static and documentation check of
      `qa.sh --quick`, the pinned units, the proofs when needed, and prints the stages it did not run; its
      self-test fails on a `qa.sh` stage it does not name (planted stage caught).
- [ ] 8. `qa.sh --quick` on the branch with main merged: QA PASS; land.
