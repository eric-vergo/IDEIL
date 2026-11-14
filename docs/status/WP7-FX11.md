# WP7-FX11 status: test and gate hygiene

Branch `wt-fx11` in `/Users/eric/Github/IDEIL-wt-fx11`. Scratch: `/tmp/fx11/`, logs `/tmp/fx11-*`.
Preconditions FX9, FX6, FE18, TH18 merged (markers in `/tmp/ideil-merged/`).

## Steps

- [x] 0. The stale TH15 guard digest: `tests/th/screen-digests.txt` re-recorded (`8ebf2e75`): `key-reference`
      (FE16's Cmd-T row, FE18's end and thumb by points) and `theme-editor` (TH18's header; written, not compared).
      Then the four stub shards, `gui-timing`, `th-provenance` and the unit suite once (load 8-11): 1569 + 704 +
      1110 + 1429 passed in the shards (141 units claimed), 48 timing, 229 TH, unit 1078, no failure: no other
      recorded digest or pinned text is stale.
- [x] 1. `B6 evalScratch` (`5e7242f3`): the check asked at once after `openDoc` with the app's 5 s goal timeout;
      under load the fresh engine's first elaboration outlasted two timeouts and the product answered "file still
      elaborating, try again" as specified (sentinel's `engine-unit.first.stderr.log`). Goal timeout a minute in the
      test; selector `--scratch`.
- [x] 2. Unit suite in units (`36eca634`): `coreChecks` + timing units `pasteTiming`, `lexTiming`, `abbrevTiming`,
      `VtT.timing`, `HighlightTests.timing`; qa.sh `unit` (`IDEIL_TEST_SHARD=1/1`) and `unit-timing` (late, timing
      lock, not comparable above the core count). 1078 = 1071 + 7, same names. The 50k first frame is now 10 ms CPU
      (FX7's frame budget), against its 150 ms bound.
- [x] 3. WebJumpTrust (`c70e7fa6`): the waits counted shell steps, which take about 1 ms in the stub (measured), so
      they were about 0.1 s: wall-clock waits of 60 s, failures name their state. Big paste (`595d1999`): a REAL
      PRODUCT DEFECT - a read timeout inside a bracketed paste ended it and the rest arrived as typed keys (265-361 s
      CPU in FE14/FX7/BP16, text altered); `Decoder.timeout` keeps a paste open up to 5 s of silence. LB3 cancel
      (`91dcb34c`): a REAL PRODUCT RACE - a child git started while Cancel listed its children escaped; `killTree`
      stops before listing; the 1 s bound is the timing unit `Library.cancelTiming`. EN6 pool bridge (`2770ad5a`):
      latencies (Back 1 s, respawn 5 s) as `loadBoundCheck`s apart from functional checks; reactivation polled
      through the bridge; the killed elaboration sleeps 8 s.
- [x] 4. par.py ends each job's process group (kqueue exit note before the reap); qa.sh's retry through par.py;
      `tests/build/par_groups.sh` (stage `par-selftest`) (`5a7e87d5`).
- [ ] 5. Golden `pane_math` 4 px.
- [x] 6. `v7_theme` asserts `Tactic state` and no `terminal rendition` (`1dcd125e`); all flows hidden: running.
- [x] 7. raylib (`b847fb38`): the link arguments are fixed at configuration time (`run_io`), which Lake keeps until
      `-R` (shown on a scratch Lake project); a build whose prefix differs is refused naming both and `lake build -R`.
- [x] 8. Disk-image stages print `FAIL: <case>` (`2d9d4702`); both pass 11 + 11.
- [ ] 9. `th-provenance` folded or shrunk.
- [x] 10. Scenario alarm = max(90 s, 3 x the longest `timeout` step) (`aa73e269`); timing units' bounds near the `ps`
      resolution: only `WorkspaceSymbols.timing` (16 ms) is near it and already reads 10 repetitions per reading;
      the others are 50 ms or more.
- [ ] 11. Evidence series, main merged, light gate.

## Docs to write
