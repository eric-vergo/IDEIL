# WP7-TH16: ask the terminal for its colours

Spec: the theme designer's architecture record, package "TH16 Terminal colours" and section 6.4,
with the owner's decisions 81 (no colour-blindness view this round) and 82 ("Ask the terminal").
Status: `docs/status/WP7-TH16.md`. Code: `Ideil/Term/ColorQuery.lean` (query, parser, store,
window), the decoder's OSC arm in `Ideil/Term/Input.lean`, the terminal shell in
`Ideil/UI/App.lean` (`run`, `drainAnswers`), `State.termColors?` and `AppMsg.termColors`, the
terminal sides of `Paint.Pair.ratio` (`termRgb?`, `Pair.termMeasured`), the designer's scoring
(`ThemePreview.score`, `kick`) and its marks (`ThemeEditor.renditionTerm`, `termMark`). Tests:
`LeanTests/ThTermColors.lean`, `tests/pty/test_th16.py`, fuzz targets `color-reply` and
`input-answers` (`LeanTests/Fuzz/Term.lean`).

## 1. Choices between alternatives

1. **Start-up does not wait.** The record allowed a short wait at start-up. The query is sent once
   raw mode is on and the normal input loop takes the answers out of the input as they come; the
   first frame is drawn at once. The time limit (`ColorQuery.limitMs`, 500 ms) only bounds the
   window in which answers are stored and how long a quick quit waits for outstanding answers.
   Measured (pty, medians of three launches, load average 8 to 27): first screen 0.287 s with the
   query off, 0.286 s with a silent terminal, 0.244 to 0.252 s with an answering one.
2. **A device attributes request closes the window.** `CSI c` follows the colour queries.
   Terminals answer in order, and nearly all answer this one, so its answer means every colour
   answer that is coming has arrived: the window closes early, and a quit need not wait. Without
   it a quit within the first half second would always wait for the whole window.
3. **The palette words carry "unanswered" as alpha 0.** `Pair.ratio`'s `term?` stays
   `Option (Array UInt32)` (the record's interface; the Check page reads it); an entry the
   terminal did not answer is 0, which no answered colour is (alpha `0xFF`). Terminals that answer
   OSC 10 and 11 but not OSC 4 still get their default-colour pairs measured.
4. **No query inside a multiplexer.** Evidence: the system's GNU screen (4.00.03), driven in a
   pseudo-terminal by a fake outer terminal that answers everything, forwarded none of the three
   colour queries to the outer terminal, answered none of them itself, and answered the attributes
   request itself (`ESC [ ? 1 ; 2 c`). A colour answer from a multiplexer would describe its own idea
   of the colours, and its attributes answer is not ordered with the outer terminal's colour
   answers, so it does not guarantee that nothing arrives late. tmux is not installed on this
   machine and was not tested; it is treated like screen (`TMUX`, `STY`, a `TERM` of `screen…` or
   `tmux…`). `IDEIL_TERM_COLORS=off` switches the query off; `TERM=dumb` never asks.
5. **Answers are never typed, also split.** The decoder recognises `ESC ]` followed by a digit as an
   OSC string, reads it up to BEL or ST, a control, or 64 bytes, and turns it into nothing; a
   colour answer is stored only while the window is open. A read timeout does not flush an
   unterminated string that may still become an answer. While the attributes answer is outstanding
   (`hold`), a bare `ESC ]` and an unfinished `ESC [ ?` are kept across a timeout as well, and when a
   timeout has already delivered an answer's `ESC` as the Esc key, the next read is decoded behind a
   virtual `ESC` that only ever completes an answer (it is dropped otherwise, and the bytes are
   decoded as typed). Alternatives were to drop anything that looks like a reply only during the
   window (late answers would then be typed) or to hold every bare `ESC` while an answer is
   outstanding (the Esc key would be delayed for the whole session with a silent terminal).
6. **Exit drains.** A quit while the attributes answer is outstanding reads stdin for the rest of
   the window (ending at that answer) before raw mode is left, and `tcsetattr(TCSAFLUSH)` discards
   whatever is still unread. The pty test shows bytes left for the next program without the drain
   and none with it.

## 2. Defaults taken, pending the owner's review

1. The time limit is 500 ms. VS Code's integrated terminal draws with its own theme colours, so it
   never asks; the value follows common practice for terminal colour queries over a local or a
   nearby remote link.
2. The query is not sent inside tmux or GNU screen (section 1.4), so the designer reports those
   pairs as not measurable there.
3. The mark reads "measured against your terminal's colours" and is shown on the card (one line
   after the pairs), on the probe line after the ratio, and in the toolbar after the counts.
4. Only the terminal UI asks; the window app (whose terminal rendition stands for no terminal in
   particular) keeps those pairs not measurable.

## 3. What remains

- The one key a split answer can still produce is the Esc key: an answer split right after its
  leading `ESC` with a read timeout (50 ms of silence) between the two reads. Its rest is never
  typed. When the attributes answer is outstanding and a timeout falls both after the `ESC` and
  after the next single byte, that byte (`]` or `[`) is typed; no terminal splits an answer twice
  within its first two bytes with pauses between.
- With a terminal that never answers, `hold` lasts the session: an Alt-] typed alone waits for the
  next key, and Alt-] followed after a pause by a digit is read as the start of an answer.
- A colour-blindness view is not built (decision 81).
