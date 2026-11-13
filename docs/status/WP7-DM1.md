# WP7-DM1 status: the disk-image layout file and its read-back

Worktree `../IDEIL-wt-dm1`, branch `wt-dm1` (from `15a5d488`). New files only:
`scripts/dmg-layout.py` (writer), `scripts/dmg-layout-read.py` (independent reader),
`tests/build/dmg_layout_test.py` (the test). `scripts/bundle-app.sh` is not touched (DM3 integrates).

## Steps

1. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`). Status file. (this commit)
2. Writer: buddy allocator, DSDB, one B-tree leaf, records, classic alias. (pending)
3. Reader and the test (read-back, hostile input, scratch HFS+ image under /tmp). (pending)
4. Ledger rows, decision file, light gate, merge main. (pending)
