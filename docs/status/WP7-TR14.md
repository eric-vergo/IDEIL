# WP7-TR14 status: visible bidirectional and invisible characters (SECURITY S-10)

Branch `wt-tr14` in `../IDEIL-wt-tr14`, from `e5c2be6d`. Model: Opus.

## Plan

1. `Ideil.Core.Invisible`: the set (Unicode `Bidi_Control`; U+200B–200D, U+2060–2064, U+FEFF), the
   markers (`⇄` bidirectional, `▯` invisible), names, a per-line scan cache with a summary.
2. Width: every flagged character one cell (`charWidth`); `Screen.safeChar` maps them to their marker
   (one line in `Screen.lean`); the VT emulator drops them (as terminals that give them no width).
3. Editor: marker in the warning colour, boxed with pixel chrome; diff halves show the marker.
4. Problems: one warning row per open text tab holding any, at the first one; cache refreshed in
   `prepareFrame` (only changed lines rescanned).
5. Tests: unit (`LeanTests/InvisibleChars.lean`, failing on the parent), pty scenario (terminal UI),
   hidden GUI flow (`t1b.sh trojan`).
6. Docs: SECURITY S-10 row, FEATURES row, BUGS row, decision file, guide, architecture.
7. Gate: `lake build --wfail`, test executables, own tests, `qa.sh --quick`; merge main.

## Steps

- [x] 1-4. Code (`38f5a342`, scan reworked to unboxed per-line counts in `cae66228`)
- [x] 5. Tests (`90a5ac33` and after): `LeanTests/InvisibleChars.lean` passes on the branch; on the parent
      `e5c2be6d` (throw-away worktree, parts 1-3 copied in) all 8 behaviour checks fail (raw U+202E in rows
      and in the terminal frame, no markers, no Problems row). `112_bidi_markers` passes (the first try timed
      out opening under load 70+; passed alone). `t1b.sh bidi` PASS (4 expects; shot looked at: boxed markers,
      one Problems row, status bar ⚠ 1).
- [x] 6. Docs: SECURITY S-10, BUGS, FEATURES, decision file `docs/decisions/WP7-TR14-markers.md`, guide
      (Editing), architecture (Term, UiViews), API pages
- [x] 6b. Cost: the scan keeps no per-line counts for a document without flagged characters; a byte check
      without allocation before the character scan. Unit `highlight: 50k lines` row, parent build (refresh
      off) against the branch, same minutes, load 42-47: first frame 127-134 ms wall (130 ms CPU) both;
      frame after a keystroke 0-1 ms both. Ten first scans of 50k lines 70 ms CPU (load 44).
- [x] 7. Gate: main merged twice (`668e6d1e`, `ebbb252e`; ledgers, test rows and t1b flows of both sides
      kept; NonLean chapter and API pages regenerated). Build `--wfail` with the test executables;
      `ideil-gui-test` 0 failed, `112_bidi_markers` and `t1b.sh bidi` pass on the merged branch.
      `qa.sh --quick` on `ebbb252e`: every stage ok except `engine-unit` FAIL(124) (the 120 s stage limit
      under load 25-50; alone afterwards 363 passed in 67 s); `unit` ok on its retry (the load-sensitive
      `50k first frame < 150 ms`, which the parent build also misses under load, 1 of 5 runs).

- [x] 8. Main merged again (`1435eb46`, TR7; test rows of both sides kept); build `--wfail` with every test
      executable; own tests pass; `qa.sh --quick` → QA PASS (quick, 631s) (`engine-unit` ok on its retry).

Not run (end-of-round batch): `accept.sh`, the golden suite (no golden fixture holds any of the
characters: `grep` over `tests/` finds them only in `tests/fixtures/bidi.lean`), the other `t1b.sh` flows.
