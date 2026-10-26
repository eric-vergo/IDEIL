# WP3-T2 status: VT emulator

**Done.** `Ideil/Term/Vt.lean` (pure): `VtScreen.new/feed/resize/takeReplies/maxScroll/render/
cursorPos?/rowText/termModes` plus `Ideil.Term.TermModes`. Full §3.2 command set, UTF-8 across
chunks, wide glyphs, deferred wrap, IRM, BCE, regions, scrollback (cap 2000, ≤ cap + 256), alt
screens 47/1047/1048/1049, DSR/DA/window-size replies, OSC title (4096-byte cap), DCS/APC/PM/SOS
consumed, DEC graphics, DECALN, RIS, caps.

Files: `Ideil/Term/Vt.lean`, `scripts/gen-vt-fixtures.py`, `tests/fixtures/vt/*` (11 hand + 4
recorded fixtures), `LeanTests/Unit.lean` (`VtT` section: fixtures × chunk sizes 1/7/64/4096/whole,
~50 semantic checks, 1 MB throughput ≈ 63 ms). Decision: `docs/decisions/WP3-T2-vt.md`.

For T3: `TermModes` lives in `Vt.lean` (T1's `Encode.lean` should import it, not redeclare it).
`Vt.lean` is not imported by `Ideil.lean`; T3's `Ideil/UI/Terminal.lean` import pulls it into the
main build.
