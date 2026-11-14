# WP7-FX-BP2 status: fixes from the Blueprint QA pass

Worktree `../IDEIL-wt-fx-bp2`, branch `wt-fx-bp2` (from `91db8396`). Spec: the task brief (the QA
pass QA-BP's defects QA10-QABP-01 to -06, -08, -09 and two follow-ups of FX-BP). Preconditions
FX-BP, BP5, BP4c, FX-TR2b: all in `/tmp/ideil-merged/`. Scratch `/tmp/fx-bp2/` (tools, states),
copies `/tmp/rok5-fx-bp2` (and others named `/tmp/<project>-fx-bp2`).

## Steps

- [x] 0. Worktree, the two links, `.lake`, `manual/.lake`, `proofs/.lake` cloned; `leantex` at the
      pinned `c2a35fad` in all three. Warm build of the test executables: 1261 jobs, PASS.
- [x] 1. Reproductions before any change:
      - QA10-QABP-01: `ideil-engine --code-site /tmp/rok5-fx-bp2` (64 s): `skipped` holds
        `Comparator.Solution` ("declares rho as Comparator.Challenge does"), the Project Stats page
        reads "98% fully proved" and "sorry of its own".
      - QA10-QABP-03: inventory of the inline executable script elements of every served site
        (below, "The content policy").
- [ ] 2. The generation lock names its owner (QA10-QABP-04).
- [ ] 3. The Comparator challenge left out of a clash (QA10-QABP-01).
- [ ] 4. The content policy allows only the site's own scripts (QA10-QABP-03).
- [ ] 5. Display names without tag-like sequences in the generator's input.
- [ ] 6. Memory per regeneration (QA10-QABP-05).
- [ ] 7. A statements source saved while the generated site is shown (QA10-QABP-06).
- [ ] 8. Fork: module docstrings (raw HTML as text, display math), the stats page after the
      opt-out, the contents backdrop bound from a script, the not-compared reason.
- [ ] 9. Pins moved; IDEiL's headline replacement removed.
- [ ] 10. Light gate; main merged.

## The content policy: what the served sites carry

Inline executable script elements (no `src`, a JavaScript type or none), per site, measured on the
built files:

| Site | Pages | Distinct inline scripts | In the head | In the body |
|---|---|---|---|---|
| The manual | 363 | 6 | all | none |
| Lean Language Reference | 235 | 10 | all | none |
| Rokicki Verso blueprint (with Project Stats) | 26 | 11 | all | none |
| Noperthedron Verso blueprint | 17 | 11 | all | none |
| Rokicki site generated from code (with Project Stats) | 13 | 11 | all | none |
| Theorem Proving in Lean (not bundled; a Library link) | 15 | 570 | 4 | 566 (copy buttons) |
