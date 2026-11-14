# WP7-FX-PV status: fixes from the provenance, Library and disk-image review (RV-PV)

Branch `wt-fx-pv` in `../IDEIL-wt-fx-pv`, from `7cd3723f`. Model: Opus. Preconditions PV4, LB3, DM1,
PV1: merged (`/tmp/ideil-merged/`). Source: the review RV-PV (`/tmp/ideil-review/RV-PV-result.json`,
`RV-PV-AB.md`, `RV-PV-verdicts.md`), findings AB1 (confirmed by running) to AB9 (minor, unverified).

## Steps

- [x] 0. Worktree, symlinks, APFS clones of `.lake` and `manual/.lake`; the build is current.
- [ ] 1. AB1: Verify This Build with a trailing slash; the folder argument one step wider.
- [ ] 2. AB2: exceptions inside the verification become a report; the job's exception the error.
- [ ] 3. AB3: the Library record: bounded `lean-toolchain` read, validated values, repeated keys.
- [ ] 4. AB4: stale partial folders removed; quit cancels a running fetch.
- [ ] 5. AB5: Update / Remove dialogs worded by the Trash; trust dropped after the move.
- [ ] 6. AB6: the layout reader's records of the wrong type.
- [ ] 7. AB7: the checked excerpt's staleness test against the current range.
- [ ] 8. AB8: `findSpec?`, `walk`, `sizeOf`, `scanJson`, `firstNewline` per STYLE.
- [ ] 9. AB9: one git filter read with one failure rule.
- [ ] 10. Light gate, main merged, re-run.

## Notes

## Docs to write
