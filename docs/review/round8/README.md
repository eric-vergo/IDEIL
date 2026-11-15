# Round 8: the independent reviews

The independent reviews of what round 8 changed, run on main beside the batches. The reports are the record
of what was found at the head named; the product has changed since, as the fix batches' status files say.

| Area | Head | Verdict | Findings (severity) | Fixed by | Files |
|---|---|---|---|---|---|
| The IDE's round-8 changes (RV-A) | `b93ca9dc` | sound with changes; the image source line not sound as shipped | F1 (P1); F2 (P2); F3 (P2); P3 notes | FX-A (`docs/status/WP8-FX-A.md`) | [REVIEW-RV-A.md](REVIEW-RV-A.md) |

The reproductions RV-A names (`RvaDiff.lean`, `fifo_probe.sh`) are not kept here: the differential editor
test is `LeanTests/EditDiff.lean`, the FIFO case is in `LeanTests/UserFileOpen.lean`.
