# WP7-FX-TR1 status: fixes from the Trust 1 review

Branch `wt-fx-tr1` in `../IDEIL-wt-fx-tr1`, from `2afb5fbd`. Model: Opus. Preconditions TR3, LB1,
FX-BP, FX-TR2c: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-review/RV-TR1-result.json`,
`RV-TR1-A.md`, `RV-TR1-B.md`, `RV-TR1-verdicts.md`; the verifier's probes `/tmp/rev-rv-tr1-verify/`.

## Plan

1. A1: `lean:scratch/` only from a page of a bundled book served by the documentation server;
   `lean:decl`, `lean:source`, `ideil:` only from IDEiL's own served sites; a fill moves no focus
   and raises no window; a page-filled input is shown from its start with its lines, runs only on
   the Scratchpad's Run, and is not kept in recovery copies.
2. B5 and A8: page addresses outside IDEiL only for http, https, mailto; inside a tab only http,
   https and IDEiL's own addresses; a page's own navigation to another origin follows the rule for
   links.
3. A3: a worker diagnostics push over the line cap is never silent.
4. A4 and B8: `scripts/env.sh` and `home_isolate.py` fail closed; the elan-default proof with the
   network denied.
5. A2 and B3: the stderr log in a private per-user folder, a fresh name, `O_EXCL`.
6. A5, A6: literal pathspecs; git's environment cleared for IDEiL's automatic calls.
7. A9, A12, B11, A11, B7: the site server's accept loop, nosniff, a non-UTF-8 head; the S-3 and S-6
   tests.
8. A10, B4, B6: the site token off command lines; the viewer's Lean button.
9. B9, B10, A7: the git theorems, `decodePart` without a loop, the invisible set.
10. Light gate; main merged; Docs to write.

## Steps

- [ ] 1. A1
- [ ] 2. B5, A8
- [ ] 3. A3
- [ ] 4. A4, B8
- [ ] 5. A2, B3
- [ ] 6. A5, A6
- [ ] 7. A9, A12, B11, A11, B7
- [ ] 8. A10, B4, B6
- [ ] 9. B9, B10, A7
- [ ] 10. Gate, merge

## Docs to write

(filled in as the steps land)
