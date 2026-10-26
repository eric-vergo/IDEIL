# WP3-T2: VT emulator (`Ideil/Term/Vt.lean`)

## Decision

- **One byte state machine, state in the screen.** `VtScreen.parser` holds the parse state, the
  CSI params/intermediates, the OSC payload and a partial UTF-8 sequence, so `feed` can be called
  with any chunking: the fixture tests feed every fixture in chunks of 1, 7, 64, 4096 and whole
  and compare grid, cursor, modes, title, scrollback and replies. `feed` is a `for` loop over the
  `ByteArray` (no `partial`); `step` → `stepByte` (`where stepEsc stepCsi`) is non-recursive.
- **Names.** Everything lives in `Ideil.Term.Vt.VtScreen` (so `vt.feed b`, `vt.render 0` work) and
  `export VtScreen (feed resize takeReplies maxScroll render cursorPos? rowText termModes)` makes
  `Vt.feed` etc. available too. Types exactly as `docs/plan3/terminal.md` §3.1, plus three
  fields: `Parser.curColon` (colon flag of the param being read), `Parser.ignore` (overflowed caps
  → consume without acting) and `VtScreen.lastChar` (REP).
- **`TermModes` is defined here** (`Ideil.Term.TermModes {appCursor, bracketedPaste}`), because
  `Input.lean` has none yet and T2 lands before T1. T1's `Encode.lean` must `import
  Ideil.Term.Vt` (or move the structure to `Encode.lean` and have `Vt.lean` import it) instead of
  declaring a second one.
- **Grid ops** rebuild rows with `extract`/`++` (scroll, IL/DL, ICH/DCH) and run `fixRow`
  afterwards so a wide glyph never loses its `cont` (or a `cont` its glyph). Overwriting either half
  of a wide glyph blanks the other (as `Screen.set`).
- **Scrollback** gets rows only from IND/LF/NEL at the bottom of a full-screen region on the main
  screen. It is trimmed to `scrollbackCap` once it exceeds `cap + 256` (amortised), so its size is
  always ≤ `cap + 256`. SU (`CSI S`) and DL do not feed scrollback (xterm feeds SU on some
  configurations; we pin "region only").
- **Pinned choices where the spec left room:**
  - LF/VT/FF and RI clear `wrapPending` (any cursor motion does); BS with `wrapPending` only clears
    it (the cursor stays on the last column, as pyte/xterm show it).
  - A wide glyph that does not fit at the last column wraps whole (autowrap on) or is drawn at
    `cols-2` (autowrap off); the skipped last cell is left untouched.
  - Width-0 code points (combining marks) are dropped, as in `Screen.putStr`; `e` + U+0301 shows
    `e`.
  - C0 controls are executed inside CSI and ESC sequences. Inside OSC and DCS/APC/PM/SOS strings
    they are ignored (VT500 parser behaviour; executing LF in the middle of a title would be
    wrong), except BEL (terminates OSC), CAN/SUB (abort) and ESC (`ESC \` = ST; ESC followed by
    anything else ends the OSC, dispatches it and starts a new escape).
  - `CSI ? 6 n` replies `CSI ? r ; c R` (no page parameter). DSR 6 is origin-relative under DECOM.
  - `ESC ( 0` / `ESC ( B` switch `cur.graphics`; other G0 designators turn it off; G1–G3
    designations and SO/SI are ignored.
  - DECALN fills `E` in the default style, resets the region and homes the cursor (xterm).
  - DECSTR (`CSI ! p`) is a soft reset (IRM off, DECAWM on, cursor shown, DECCKM off, style,
    origin, graphics, region, saved cursor). `CSI ? 6 h` (DECOM) is supported (it is in `Cursor`).
  - SGR `100-107` → `bg := .idx (8 + n)` as the spec says (fg `90-97` → `.bright n`); `21` →
    underline; `58` (underline colour) is parsed and discarded; `2/5/8/9` ignored.
  - RIS keeps `scrollback`, `title` and unsent `pendingReplies`.
  - `rowText` strips trailing spaces.
- **Resize** keeps the grid anchored top-left (rows/cols truncated or padded at the bottom/right; a
  wide glyph cut at the new right edge is blanked), clamps cursor and saved cursors
  (`wrapPending` cleared), resets the region to the full screen and tab stops to every 8. The main
  grid saved under the alt screen is resized the same way.

## Fixtures

`scripts/gen-vt-fixtures.py` (`python3 -I`; it adds the user site for pyte). Hand cases (`*_hand`)
are authored in the script with their expected rows. Recorded cases (`ls_G`, `git_log`,
`zsh_echo`, `vim_1049`) are recorded with `--record` through a real pty at 80x24 and committed;
without `--record` the committed `.bin` files are reused, so regeneration is deterministic. Their
`.txt` comes from pyte, except `vim_1049` (pyte 0.8 ignores `?1049`; the recording is `sh -c 'echo
before; vim -u NONE -c q; echo after'` and the expectation is `before`/`after`). `zsh_echo`
contains zsh's real PROMPT_SP (`%` + 79 spaces + `\r \r`), which pins the deferred wrap against
pyte.

## Throughput

1 MB of `ESC[3Xm wordN ESC[0m` lines at 80x24: ~63 ms on the M-series Mac (bound: 500 ms).
