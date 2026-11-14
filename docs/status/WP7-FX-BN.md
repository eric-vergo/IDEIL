# WP7-FX-BN status: fixes from the bundle QA pass (QA-BN) and acceptance run 1b

Branch `wt-fx-bn` in `../IDEIL-wt-fx-bn`, from main `94a73b00`. Model: Opus. Preconditions PV4, LB3,
DM3, FX-PV: merged (`/tmp/ideil-merged/`). Sources: `/tmp/ideil-qa/QA-BN-result.json`,
`/tmp/ideil-qa/PASS-QA-BN.md`, `/tmp/ideil-qa/QA-BN/`; `/tmp/ideil-accept/run1b/`.

## Steps

- [x] 0. Worktree, symlinks, APFS clones of `.lake`, `manual/.lake`, `proofs/.lake`; build green.
- [x] 1. (item 8) `tests/fixtures/web/web-mailto.html`: the title script moved into the head;
      `scripts/gui-flow-check.py` refuses an inline script that would run in a served page's body
      (`served-policy.html` allowed, on purpose). `t1b.sh mailto` hidden: PASS 7 expects; the old
      fixture is caught by the check.
- [ ] 2. (item 9) accept.sh lock wait; `--only mac-locked` hand-over; mac-smoke bundle row from PASS.
- [ ] 3. (item 6) rebuild-compare every shipped binary; policy flow on a bundle; IDEIL_TRASH unique
      names; DM2 lettering mock-ups.
- [ ] 4. (item 5) unreadable catalogue is an error; other key-value readers.
- [ ] 5. (item 2) `ideil --verify-build` output made safe.
- [ ] 6. (item 1) the terminal editor: identity slot, nothing after the signature, its signature.
- [ ] 7. (item 4) dmg-build without /Volumes; the `.DS_Store` race.
- [ ] 8. (item 3) dialog bodies wrapped by measured width; the Verify table.
- [ ] 9. (item 7) Update dialog names tabs with unsaved changes.
- [ ] 10. Light gate; main merged; digests re-recorded.

## Docs to write

(filled in as the steps land)
