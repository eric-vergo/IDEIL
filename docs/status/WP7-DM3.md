# WP7-DM3 status: the designed disk image in the bundle script

Worktree `/Users/eric/Github/IDEIL-wt-dm3`, branch `wt-dm3`, from main `928ce2a2`. Model: Opus. Spec: the task
brief (no PLAN-7 block); design `docs/research/round7/DMG-WINDOW.md`. Scratch `/tmp/dm3-*`.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; preconditions (DM1, DM2, BP4c, LB2, PV3, TR9, EN9) on main.
- [x] 0b. Leftover `/tmp/dm1-probe/mnt` detached; the folder holds an extra `stage/` (a staging copy of the
      study), so it is left in place and reported.
- [ ] 1. `scripts/dmg-build.sh`: the image build and its check, one code path for the bundle and the test.
- [ ] 2. `bundle-app.sh --dmg` calls it; the sha256 recorded beside the image.
- [ ] 3. `tests/build/dmg_build_test.py` (a stand-in app; planted faults); both dmg tests in qa.sh's fast stages.
- [ ] 4. Docs: FEATURES row, coverage.tsv, manual section, MAC-APP.md, Testing chapter stage list, PURITY rows,
      BUGS row, decision file.
- [ ] 5. Light gate; the full `--dmg` once on the product bundle (hidden, under a gate slot), image in /tmp/dm3-dist.
- [ ] 6. Main merged, rebuilt, own tests re-run.
