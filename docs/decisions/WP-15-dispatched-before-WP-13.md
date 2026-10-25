# Decision: WP-15 started before WP-13 merged

**What.** The plan lists WP-13 (QA round 2) as a dependency of WP-15 (Mathlib project check).
At 00:48 EDT slot B became free when WP-14 merged, WP-13 had about an hour left in its box, and
WP-16 cannot start before both. WP-15 was dispatched into the free slot with instructions to keep
code changes minimal.

**Why.** The Mathlib flow exercises WP-05's project code path, which is merged and green; the
QA-round-2 fixes are about crash paths, status bar and help, which do not change how a project
opens. Waiting would have idled a slot for an hour on the critical path to the report.

**Consequence.** If WP-13 changes something WP-15 relies on, the merge of the second one to land
re-runs `scripts/mathlib-check.sh --reuse-preflight`; a conflict there is resolved by hand.
