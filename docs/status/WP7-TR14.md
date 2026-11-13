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
- [ ] 7. Gate: `qa.sh --quick`; merge main
