# WP7-DM1 status: the disk-image layout file and its read-back

Worktree `../IDEIL-wt-dm1`, branch `wt-dm1` (from `15a5d488`, main merged at `74fa5f68`). New
files only: `scripts/dmg-layout.py` (writer), `scripts/dmg-layout-read.py` (independent reader),
`tests/build/dmg_layout_test.py` (the test); ledger rows in `docs/PURITY.md` (one DM1 block), the
regenerated `manual/Manual/NonLean.lean`, `docs/decisions/WP7-DM1-dmg-layout.md`.
`scripts/bundle-app.sh` is not touched (DM3 integrates).

## Outcome

The writer makes the volume's `.DS_Store` (8196 bytes: buddy allocator, DSDB, one leaf of six
records: bwsp, icvl, icvp, vSrn and two Iloc) with the background's version-2 alias. The test
(`python3 -I tests/build/dmg_layout_test.py`, 11 cases) passes: read-back of every field, Finder's
order, planted faults, writer refusals, every truncation, oversize, crafted input, 4000 seeded
mutations, and a scratch HFS+ image under /tmp where the alias equals the one macOS's Alias Manager
makes for the same file (header byte for byte, every tag but the mount path and the image's own
alias, which ours leaves out).

## Steps

1. Worktree, status. 2. Writer. 3. Reader. 4. Test (and the alias aligned with macOS's own record).
5. Ledger, chapter, decision file. 6. Light gate; main merged; rebuilt; test and checks re-run.
All done.

## Left for others

- DM3: run the writer in `bundle-app.sh` and the reader's check (`--volume`) on the built image;
  wire the test into the quick gate.
- Not verified without Finder: that Finder shows the picture and the layout (owner's look).
