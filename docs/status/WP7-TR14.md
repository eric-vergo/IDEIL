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

- [x] 1-4. Code (builds with `--wfail`)
