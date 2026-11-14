# WP7-DOC6 status: the documentation pass at the end of round 7

Branch `wt-doc6` in `../IDEIL-wt-doc6`, from main `2a19be00`. Model: Opus. Includes the plan's CL3 (the agent
definitions and AGENT-RULES) and what is left of TH10 (the theme designer's documentation and screenshots).
Preconditions DOC5d, FX-FE1c, FX-FE2c: markers present in `/tmp/ideil-merged/`.

## Steps

- [x] 0. Worktree set up (two symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`; the three LeAnTeX
      folders at the pinned `856cb93b`).
- [x] 1. API pages regenerated (`api-coverage.sh --update`).
- [ ] 2. The packages' "Docs to write" (worklist below).
- [ ] 3. Known stale places.
- [ ] 4. SECURITY.md.
- [ ] 5. Screenshots.
- [ ] 6. docs/PLAN-7.md as the record of the round.
- [ ] 7. Review and QA records into the repository.
- [ ] 8. CL3: agent definitions and AGENT-RULES.
- [ ] 9. Main merged; the manual build and the documentation checks on the merged head.

## Worklist: the packages' "Docs to write"

One line per package; ticked when every item of its list is written (or answered in "Not done" below).

- [ ] FX-ENa  - [ ] FX-FE2  - [ ] FX-TR1  - [ ] FX13  - [ ] FX-ENb  - [ ] FX-SC  - [ ] FX16a  - [ ] FX16b
- [ ] FX-TX2  - [ ] FX-BP2  - [ ] FX-PV  - [ ] FX-THa  - [ ] FX-THb  - [ ] FX-ACC  - [ ] FX-BN  - [ ] FX-FE1a
- [ ] FX-FE1b  - [ ] FX-FE1c  - [ ] FX-FE2b  - [ ] FX-FE2c  - [ ] FX-PF (when it lands)
