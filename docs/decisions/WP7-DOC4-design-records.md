# WP7-DOC4: how the design records and the plan were written

2026-11-13, DOC4. Documentation only. Status: `docs/status/WP7-DOC4.md`.

## 1. The theme designer's record: a preface above the record, the record verbatim

- **Chosen:** `docs/research/round7/THEME-DESIGNER.md` starts with the record's own title, then an
  unnumbered "Preface (not part of the record)", then the record's text byte for byte (checked with
  `diff` against the design run's file). Package briefs cite the record by section number, so nothing in
  it is renumbered or corrected; where the code departs, the preface lists it from the packages'
  decision files and says the code wins.
- *A second H1 for the preface*: two titles in one file. Rejected.
- *Edit the record to today's state* (drop the colour-blindness view, the new sizes): the brief forbids it,
  and briefs already quote the record's text.

## 2. Two answers numbered 49

The overseer's record numbers the owner's answer "LeAnTeX goes public after the end-of-round review" as
decision 49; in this plan, row 49 was written earlier by DOC1 for "the cap on parallel agents is lifted".
**Chosen:** row 49 keeps its subject (parallel agents) and now states the owner's cap of six; the
publication answer is written into row 28, which it replaces, with its date. The numbers 50 to 93 follow
the overseer's record exactly.

## 3. Sizes of added packages whose briefs give none

Section 3.12's table needs a relative size per package. Where the design records or the overseer's notes
give one (the theme packages, FE9b, the stats and disk-image packages, FX6, FX7, TR15) it is used; for
EN5b, EN9, FE13b, FE17, LG1, FX1 to FX5, FX8, FX9 and DOC4 the size is this package's reading of the
brief and the delivered work.

## 4. The gate slots: two, not five

The brief for this package says five gates may run at once. The helper `/tmp/ideil-gate-slot.py` has
`LIMIT = 2` since 2026-11-13 (three gates side by side timed each other out), with five slot names kept.
**Chosen:** section 5 states the helper's truth (two at once, five names).

## Defaults taken, pending the owner's review

1. The discovery's TH11 (agent refresh after the theme packages) is folded into CL3, which refreshes the
   agent definitions at the round's end; no separate package is listed.
2. TH10 (theme designer documentation and screenshots) stays in the plan as a queued package, after TH7,
   TH8, TH9, TH12 and TH15, and takes LG1's stale Welcome screenshots with it.
3. Disk image, art generation (not asked of the owner): DM2's brief is followed — the art is drawn at
   build time with the version and architecture as arguments, and a default render is committed with a
   drift test.
