# WP7-FX-PF status

Package FX-PF: fixes from the review RV-PF of the proofs package, and the round's small leftovers.
Worktree `/Users/eric/Github/IDEIL-wt-fx-pf`, branch `wt-fx-pf`, from main at 238fb74b.
Record of the review: `/tmp/ideil-review/RV-PF-result.json`, `RV-PF-verdicts.md`.

## Steps

Part 1, the gate:
- [ ] 1. A2 kernel replay (`leanchecker` by full path), SkipKernel plant, text check for
  `debug.skipKernelTC` / `addDecl`.
- [ ] 2. A4/B7 the forbidden tactics refused in examples too (`bv_decide`, `native_decide`,
  `sorry` with `warn.sorry` off), plants; chapter sentence; A5 public theorems by kind and origin.
- [ ] 3. A3/B9 pinned lake by full path, fail when env.sh fails (proofs-check, qa.sh); nested
  `lean-toolchain` and LeAnTeX pins checked; rule A text; B10 theorems in product modules.

Part 2, theorems about what the product runs (statements first, own commit; proofs second):
- [ ] 4. A1 Enter/Backspace: `Edit.Indent` functions.
- [ ] 5. B2 Recovery: the called function; B6 test-only split-view functions.
- [ ] 6. B3 split view from the app's start.
- [ ] 7. The theorem-to-call-site table; A8 check for `implemented_by` / `extern` / `csimp`.
- [ ] 8. A6/B5, A7/B8, A9, A10/B4, A8 intro.
- [ ] 9. Style A11/B11/B12.

Part 3, leftovers: (a) W5ThemeMouse, (b) t1b mailto set compare, (c) Library Remove dialog,
(d) `accept.sh --selftest` in qa, (e) fractional sleeps, (f) DM2 mock-ups, (g) research probes'
style, (h) PLAN-6 reboot recipe.

## Log

## Docs to write
