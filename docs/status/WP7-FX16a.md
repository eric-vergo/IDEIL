# WP7-FX16a status: main green for acceptance, small Trust and web items

Branch `wt-fx16a` in `../IDEIL-wt-fx16a`, from `31a5740b`. Model: Opus. Preconditions FX-TR1, FX-TR2c,
FX-BP, FX13, FX14: merged (`/tmp/ideil-merged/`). Sources: QA-TR1 (`/tmp/ideil-qa/PASS-QA-TR1.md`,
`QA-TR1-result.json`, evidence `QA-TR1/`), BUGS rows RV-TR1-B7, QA10-DOC501, QA10-DOC502.

## Steps

- [ ] 1. QA10-QATR1-01: F12Round5 and R6D4Source register their page's server as IDEiL's own.
- [ ] 2. `ideil-engine-test --auto-blueprint` plugins check: trust for the child engine.
- [ ] 3. Golden `v3_6_find` re-baselined (own commit).
- [ ] 4. Whole suites once under a gate slot; each failure classified.
- [ ] 5. QA10-QATR1-03: a pressed `mailto:` link goes to the system.
- [ ] 6. QA10-QATR1-05: Manage Trust lists a Lake project once.
- [ ] 7. QA10-QATR1-02: the quit question names the Scratchpad's input when no copy is written.
- [ ] 8. RV-TR1-B7: the queue-flood test entry and its test.
- [ ] 9. QA10-DOC501, QA10-DOC502, the 64 KiB head, the busy mark after a lost report.
- [ ] 10. Light gate, main merged.

## Docs to write

(filled as the steps land)
