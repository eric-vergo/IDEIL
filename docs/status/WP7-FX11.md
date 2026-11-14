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
- [x] 5. Golden `pane_math` (`acd9c2e4`): the 4 px are x = 291 pt, y = 185-188, the left edge of `def` on the
      cursor line, not the status bar (the 1,110 px of the path there are masked). TH12's cursor-line outline
      (`editor.currentLineBorder`, drawn in the line's background when the theme leaves it unset) covers the
      glyph's overhang. Re-baselined once from the merged tree's shot; the golden flow then 0 px for it.
- [x] 6. `v7_theme` asserts `Tactic state` and no `terminal rendition` (`1dcd125e`). Every other flow once, hidden
      (`--flow` each, four at a time, load about 40): 49 of 52 pass; `point_layout` (step 22: `tile:infoview` height
      802, the flow expects 792), `session` (`gui-session-check: FAIL (run 1 session file)`) and `blueprint_build`
      (step 9: freshness stays `building` past 20 s) fail, again alone at load 17: for FX13 (flows) / FX14. The
      whole `gui-smoke.sh` run stops before any flow: `tests/gui/golden_pane_math_mouse.txt` is mouse-only by
      name but has `key` / `type` steps (TX6's golden script).
- [x] 7. raylib (`b847fb38`): the link arguments are fixed at configuration time (`run_io`), which Lake keeps until
      `-R` (shown on a scratch Lake project); a build whose prefix differs is refused naming both and `lake build -R`.
- [x] 8. Disk-image stages print `FAIL: <case>` (`2d9d4702`); both pass 11 + 11.
- [x] 9. `th-provenance` folded into the shards (`6949c565`): 201 of its 229 checks ran nowhere else; their lines
      are units of the stub suite now; names before and after 5,057 = 5,057; shards 54-56 s each at load 40-47.
- [x] 10. Scenario alarm = max(90 s, 3 x the longest `timeout` step) (`aa73e269`); timing units' bounds near the `ps`
      resolution: only `WorkspaceSymbols.timing` (16 ms) is near it and already reads 10 repetitions per reading;
      the others are 50 ms or more.
- [x] 11. Evidence series, main merged twice (`d1387f01`, `e3e14f5c`), light gate (below).

## Evidence: 20 consecutive runs beside a heavy job

The heavy job: a scratch copy of the tree rebuilt after a new declaration in `Ideil/Core/Text.lean`, round after
round (`LEAN_NUM_THREADS=8 lake build ideil-gui-test ideil-engine-test`), plus ten busy loops for part of the
time; other agents' work besides. Load average (1 min) at the runs as shown.

| Series (command) | Result | Load |
|---|---|---|
| `ideil-engine-test --scratch` (B6 evalScratch and the other scratch checks) | 20/20 | 17.9-35.1 |
| `IDEIL_TEST_SHARD=timing ideil-test` (the unit suite's timing units) | 20/20, none not comparable | 28.7-33.0 |
| `IDEIL_TEST_UNITS=WebJumpTrust.run ideil-gui-test` | 20/20 (and 40 earlier at load 7-17) | 27.2-28.7 |
| `IDEIL_TEST_UNITS=Library.run ideil-gui-test` (LB3 cancel, functional) | 20/20 | 25.3-28.8 |
| `IDEIL_TEST_UNITS=Library.cancelTiming` (the 1 s latency, without the lock) | 20/20 after `cd87921c`; 20/20 at load 10.6-11.5 on the final head | 33.0-34.8 |
| `ideil-engine-test --document-pool` (EN6's pool bridge) | 20/20, no latency not comparable | 19.4-35.2 |
| `test_fa.py` (the 2 MB paste and the paused paste) | 20/20 | 23.9-25.0 |
| `run_par.py -k 95_outline_external` | 8/12 (stopped there): 4 fail on content, none on time | 24.9-47.7 |

An earlier cancel-latency series failed once with 30 s (the child left running): `pgrep -P` ran past its 2 s
limit beside a rebuild, so `stopTree` saw no children; fixed in `cd87921c` (30 s, one retry). Eleven runs of that
series were void (the binary was being rebuilt: exit 127).

`95_outline_external`: the alarm change removed the 90 s cut-off (no run hit it), but four of twelve runs (and one
on the final head) fail on content: the OUTLINE section ends with `{} Slow`, `ƒ even`, `ƒ odd` and never shows
`ƒ after` within the step's 90 s, at line 20 (before `external ✓` is expected) or line 25 (after it). The section
has 1 + its symbol count rows (`Chrome.outlineRows`), so the tab's symbols hold three entries: the outline lost a
declaration, not a row of space. Lean 4.34.1's `documentSymbol` waits for the whole file (`cmdSnaps.waitAll`), and
`Outline.mergeLean` adds the scanner's declarations an answer lacks, so where `after` is lost is not found here: a
product defect for FX14 (logs `/tmp/fx11/series-outline95/run-{1,5,9,10}.log`).

## Gate (light) on the final head `e3e14f5c` + status

- Build: `LEAN_NUM_THREADS=8 lake build --wfail`, then `ideil-test ideil-gui-test ideil-engine-test ideil-fuzz
  ideil-gui ideil-product ideil-gui-product ideil`: built.
- Stub suite as the gate runs it (four claiming shards + `gui-timing`): 5,096 + 49 passed (one TH18 timing budget,
  0.504 ms against 0.5 at load 13, failed in the first `gui-timing` run and passed alone); unit 1,074 + 7 timing;
  `--scratch` 28/0, `--document-pool` 29/0; `test_fa.py` OK; scenario inventory OK; `-k paste` OK; fuzz PASS;
  `provenance.sh` PASS; `dmg_layout_test.py` 11/0, `dmg_build_test.py` 11/0 (before the second merge; untouched
  since); `v7_theme` flow PASS hidden; golden flow PASS, `pane_math` 0 px after its re-baseline (`v3_6_find` 18 px:
  FX14's stray caret, from main).
- Static: style, brand, purity, layer, local headers, trust-suites, toolchain-suites, `qa_first_failures.sh`,
  `par_groups.sh`: PASS.
- Not run: `qa.sh`, `accept.sh` (rule), the manual and docs checks (rule 8), `proofs-check.sh` (no proved module
  touched), the pty suite as a whole.

## Docs to write

- Guide, terminal UI (editing / paste): a bracketed paste stays one paste when the terminal pauses in the
  middle; after 5 s of silence the text received so far is pasted (`Input.pasteQuietMs`).
- Guide, Library: Cancel ends git and every process under it, also one git starts while the cancel runs.
- Architecture, runtime (`Ideil.Rt.IO`): `stopTree` / `killTree` (stop each process before listing its
  children, then SIGKILL the stopped tree) beside `descendants` / `killAll`.
- Architecture, terminal input (`Ideil.Term.Input`): `Decoder.timeout silentMs` is the read-timeout entry of
  the main loop; `feedEvents` with an empty chunk still flushes everything (end of input).
- Testing chapter / AGENT-RULES (gates): `qa.sh` stages `unit` (`IDEIL_TEST_SHARD=1/1`) and `unit-timing`
  (the unit suite's timing units under the timing lock, not comparable above the core-count load);
  `par-selftest` (`tests/build/par_groups.sh`); the `th-provenance` stage is gone (its checks are shard units;
  `IDEIL_TH_ONLY=1` and `accept.sh`'s row unchanged); `par.py` ends each job's process group with the job and
  `qa.sh`'s retry goes through `par.py`; `ideil-engine-test --scratch`; `loadBoundCheck` for a latency check
  outside a timing stage; a terminal scenario's alarm is max(90 s, 3 x its longest `timeout`); the disk-image
  stages print `FAIL: <case>`.
- Build chapter (raylib pin): a build whose `RAYLIB_PREFIX` is not the prefix Lake's configuration holds is
  refused; after changing `RAYLIB_PREFIX` run `lake build -R`.
- Manual text now wrong: `manual/Manual/Architecture/UiThemes.lean` lines 623-624 say the `th-provenance` stage
  of `scripts/qa.sh` runs the quick-gate presets: they are units of the stub suite's shards now (`ThProv.runAll`
  and the designer's `runAll` lines in `LeanTests/Gui.lean`); the `accept.sh` row is unchanged.
