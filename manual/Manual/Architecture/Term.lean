/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import IdeilGui.Render
import Ideil.UI.Launch
import Ideil.Term.Screen
import Ideil.Term.Width
import Ideil.Term.Ansi
import Ideil.Term.Base64
import Ideil.Term.Input
import Ideil.Term.ColorQuery
import Ideil.Term.Encode
import Ideil.Term.Vt
import Ideil.Term.Raw
import Ideil.Project.Recovery
import Ideil.UI.Event

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Terminal Layer" =>
%%%
tag := "arch-term"
htmlSplit := .never
%%%

`Ideil.Term` is everything between IDEiL and a character grid: the `Screen` a frame is drawn into,
the display width of characters, the escape sequences that put a frame on a terminal, the decoder
that turns a terminal's input bytes into events, and — for the integrated terminal panel — an
xterm-compatible emulator and the key encoder that talks back to the program running in it. Only
{api}`Ideil.Term.Raw` (raw mode, the window size, the crash-recovery shim) and
{name}`Ideil.Term.Ansi.write`
touch the outside world; the rest is pure, and most of it is tested byte for byte.

The layer serves both shells. The terminal editor `ideil` renders a `Screen` as escape sequences;
the macOS app `ideil-gui` renders the same `Screen` with its own pixel renderer, which also draws
the GUI-only layers described below. One frame description, two back ends: that is what lets the
editor's views be written once.

# The Screen
%%%
tag := "arch-term-screen"
%%%

A {name}`Ideil.Term.Screen` is a grid of {name}`Ideil.Term.Cell`s — a character, a
{name}`Ideil.Term.Style` (foreground and background {name}`Ideil.Term.Color`, bold, italic,
underline, reverse) and a continuation flag — plus the cursor. Colours are the terminal's own
vocabulary: the default colour, the 16 ANSI colours, an index of the xterm 256-colour palette, or
24-bit RGB.

Wide characters are part of the model, not an afterthought. {name}`Ideil.Term.charWidth` gives the
number of cells a character occupies: 0 for combining marks and zero-width characters, 2 for East
Asian wide and full-width characters and emoji, 1 otherwise — including the ambiguous-width
symbols Lean is full of (`∀ ⊢ ℕ ⟨⟩ α`), which Terminal.app and `wcwidth` draw one cell wide. The
table is a sorted array of ranges searched by bisection. A wide character takes its cell and a
*continuation* cell to its right; {name}`Ideil.Term.Screen.set` maintains the invariant that the
grid never holds a wide glyph without its continuation or a continuation without its glyph
(overwriting either half blanks the other), and {name}`Ideil.Term.Screen.putStr` writes text with
these rules, dropping zero-width characters and writing a space for a wide glyph that would not
fit.

```lean (name := termScreenEx)
open Ideil.Term in
#eval
  let s := (Screen.blank 8 1).putStr 0 0 "a漢b∀"
  (s.rowText 0, (s.get 0 2).cont, charWidth '∀')
```

```leanOutput termScreenEx
("a漢b∀   ", true, 1)
```

# Layers for the GUI
%%%
tag := "arch-term-layers"
%%%

A cell grid cannot express everything a desktop editor draws, so a `Screen` carries further
layers that the terminal ignores and the GUI draws, in this order, over the cells:

: Decorations (`decos`)

  {name}`Ideil.Term.Deco`: one-point lines on a cell's edge, box outlines and filled rounded boxes,
  in cell units — the underline of a tab, the frame of a pop-up.

: Images (`images`)

  {name}`Ideil.Term.ImageDraw`: an image file (an image tab) placed in a rectangle of cells (or
  of window points), fitted or scaled. Formulas do not come this way: their paths are masks drawn
  by chrome operations (below).

: Web views (`webs`)

  {name}`Ideil.Term.WebDraw`: the rectangle a native web view covers this frame (a blueprint or the
  manual in a tab) and the URL a new view loads.

: Pixel chrome (`chrome`, `tiles`, `cursorPt`)

  {name}`Ideil.Term.ChromeOp`: drawing operations in window points — rectangles, strokes, lines,
  text in the UI font, icons, shadows, clipping — which the GUI replays after the cells. `tiles`
  lets the GUI draw the cell canvas in pieces at arbitrary window positions (the editor, the
  sidebar and the panels are separate tiles of one grid), and the `tiles` chrome operation marks
  which operations go under them; `cursorPt` places the cursor at a window point.

  Five operations place things finer than a point: a rule (a filled rectangle), a glyph (one
  character of a glyph face: the UI font, the editor font, the Codicons, or a font file the backend
  was given, such as a KaTeX face), a tile (a block of the canvas drawn in operation order, so a
  clip cuts it), a shift (any whole-point operation moved) and a bitmap (a mask the backend stores,
  tinted when drawn: a rendered formula's path). Their coordinates are signed hundredths of a point,
  the unit of the UI text's advances, so a position may be fractional or lie left of or above the
  window; the GUI puts each on the nearest device pixel, and a rule of non-zero size is at least one
  device pixel thick, as a browser draws a border. They serve pixel scrolling (a tile at a sub-row
  offset under a clip) and the TeX renderer's display lists (glyphs, rules and paths at the
  positions the layout gives: a frame's `formulas`, which the composed frame turns into these
  operations, {ref "arch-ui-math-lean"}[Math Laid Out in Lean]).
  {name}`Ideil.Term.ChromeOp.translate` moves any operation by a signed offset: one wholly outside
  the window is dropped (judged by {name}`Ideil.Term.ChromeOp.bounds`, which may overstate an
  operation's extent but never understates it), one partly outside is kept for the clip to cut, a
  clip is moved and never dropped, so its matching unclip still pairs with it. Coordinates are
  bounded before they reach the backend ({name Ideil.Term.ChromeOp.fitSub}`ChromeOp.fitSub`, with
  {name Ideil.Term.ChromeOp.subBound}`ChromeOp.subBound`): an operation
  past 2^30 hundredths of a point is dropped and a rule is cut to the bound;
  {name}`IdeilGui.drawChrome`
  applies it, again after a `shift` moves an operation in its fields, and `subWord` saturates.

  Cells written from text IDEiL did not write go through {name}`Ideil.Term.Screen.safeChar` (a C0
  or C1 control as its picture or `�`, a bidirectional or invisible character as its marker), and
  the pixel chrome's text through {name Ideil.Term.Screen.safeTextChar}`Screen.safeTextChar`, which
  also shows the spaces other than
  U+0020 that VS Code boxes as `␣`
  ({name Ideil.Core.Invisible.isOtherSpace}`Invisible.isOtherSpace`,
  {name Ideil.Core.Invisible.spaceMarker}`Invisible.spaceMarker`).
  {name Ideil.Term.Screen.putStr}`Screen.putStr`, `Layout.ellipsize` and
  {name Ideil.UI.UiMetrics.ellipsize}`UiMetrics.ellipsize` read their text once, and only up to
  what they write, so a very long line costs what is shown.

The terminal shell renders the cells and the cursor and nothing else, so a view that draws its
chrome as `ChromeOp`s must also draw a cell version of itself — which every view does, since the
same code serves the terminal editor. How the views produce these layers is the subject of the
{ref "arch-ui"}[user interface] chapters.

# Terminal Output
%%%
tag := "arch-term-ansi"
%%%

{name}`Ideil.Term.Screen.diff` compares two frames and returns the runs of cells that changed,
row by row; runs separated by fewer than four unchanged cells are merged (one cursor movement costs
about as much as four cells), and a run never starts or ends inside a wide glyph, so the terminal
always redraws whole glyphs. A change of size repaints everything.

{name}`Ideil.Term.Ansi.frame` turns the runs into one string: cursor hidden, then for each run a
cursor position and the cells with a style change only where the style changes, the cursor shown
at the end. Every cell's character goes through {name}`Ideil.Term.Screen.safeChar` there (the
controls below U+0020 and DEL become spaces, those from U+0080 to U+009F become U+FFFD, the
bidirectional and invisible characters of {name}`Ideil.Core.Invisible.kind?` their one-cell
marker), so no text in a cell, whoever wrote it, can send a control sequence to the terminal or
change the direction of the row. {name}`Ideil.Term.charWidth` gives those characters one cell, and
the VT emulator of the terminal panel drops them, as terminals that give them no width do. The
GUI draws the texts outside the cells the same way: {name}`Ideil.Term.Screen.safeText` maps a
string through `safeChar`, and the GUI applies it to every text op of the pixel chrome as it draws
it, to the window's title and to a detached web window's title, while the UI font's metrics
({name Ideil.UI.UiMetrics.advance}`UiMetrics.advance`,
{name Ideil.UI.UiMetrics.width}`UiMetrics.width`) measure each character as `safeChar` shows it, so
a
measured width stays the drawn width. The shell writes that string with a single `putStr` and a
flush ({name}`Ideil.Term.Ansi.write`), so a frame never appears half-drawn.

```lean (name := termAnsiEx)
open Ideil.Term in
#eval
  let a := (Screen.blank 6 1).putStr 0 0 "hello"
  let b := a.putStr 0 4 "!"
  Ansi.frame (some a) b Ansi.Caps.c16
```

```leanOutput termAnsiEx
"\x1b[?25l\x1b[1;5H\x1b[0m!\x1b[0m"
```

Only a conservative subset of escape sequences is emitted: cursor position, SGR 0/1/3/4/7 with the
16 colours, the 256-colour and 24-bit forms when the terminal supports them, erase to end of line,
the alternate screen, cursor visibility, bracketed paste, mouse (SGR 1006) and focus reporting,
OSC 52 for the clipboard (base64, {api}`Ideil.Term.Base64`) and OSC 2 for the title, whose text
goes through {name}`Ideil.Term.Screen.safeText` ({name}`Ideil.Term.Ansi.osc2`: bidirectional and
invisible characters shown as markers, a control as its Control Pictures glyph,
{name}`Ideil.Core.Invisible.controlShown`).
{name}`Ideil.Term.Ansi.Caps` describes what the terminal can show; it comes from
{env}`IDEIL_COLORS`, else `COLORTERM`, else `TERM` ({name}`Ideil.Term.Ansi.Caps.ofEnv`), and colours
a
terminal cannot show are quantised to the nearest one it can, so themes written in 24-bit colour
work on a 16-colour terminal.

# Input Decoding
%%%
tag := "arch-term-input"
%%%

{api}`Ideil.Term.Input` turns the bytes a terminal sends into {name}`Ideil.Term.InputEvent`s: keys
({name}`Ideil.Term.Key` with {name}`Ideil.Term.Mods` — xterm's `CSI 1;<m>X` modifier parameters,
`CSI Z` for Shift-Tab, `ESC <char>` for Alt), SGR 1006 mouse reports ({name}`Ideil.Term.Mouse`:
press, release, drag, the vertical and horizontal wheel), focus reports, and bracketed pastes as
one `paste` key.

The decoder ({name}`Ideil.Term.Input.Decoder`) is fed chunks as they arrive. A sequence that is
incomplete at the end of a chunk is kept and completed by the next one; a read that times out with
no new bytes flushes it ({name}`Ideil.Term.Input.Decoder.timeout`, the main loop's read-timeout
entry; feeding an empty chunk flushes everything, the end of input), so a lone Esc is delivered as
Esc rather than waiting forever to become Alt-something. A paste whose end marker has not arrived
yet is accumulated in a byte array and only the new bytes are searched for the marker, so a
multi-megabyte paste is decoded in linear time; it stays open across timeouts until
{name}`Ideil.Term.Input.pasteQuietMs` of silence, so a terminal that pauses in the middle of a paste
still delivers one paste rather than the rest as typed keys.

The decoder also takes the terminal's answers out of the input. At start-up the terminal shell
asks the terminal for its colours ({api}`Ideil.Term.ColorQuery`): `OSC 10 ; ?` and `OSC 11 ; ?`
(the default foreground and background) and `OSC 4 ; n ; ?` for the 16 palette entries, each ended
by ST, then a device attributes request (`CSI c`) which nearly every terminal answers, in order,
after the colours. The shell sends them once raw mode is on (in cooked mode the tty would echo the
answers) and only when both ends are a terminal and no multiplexer is in between: GNU screen
neither forwards nor answers the colour queries and answers the attributes request itself, and a
multiplexer's colour answer would describe its own idea of the colours. Start-up does not wait.

An answer never becomes an event. `ESC ]` followed by a digit starts an OSC string, read up to BEL
or ST, a control, or {name}`Ideil.Term.ColorQuery.maxBody` bytes; the body is parsed strictly
({name}`Ideil.Term.ColorQuery.parse`: `10;`, `11;` or `4;n;` with `n` below 16, then `rgb:` and
three channels of 1 to 4 hex digits), and a colour answer is stored in the decoder while the query
window is open (`accept`); everything else is dropped. A device attributes answer (`CSI ? … c`,
`CSI > … c`) is noted and dropped; it closes the window. Answers that arrive in pieces are not
flushed as keys by a read timeout: an unterminated OSC string that may still become an answer is
kept, and while the attributes answer is outstanding (`hold`) so are a bare `ESC ]` and an
unfinished `ESC [ ?`; when a timeout has already delivered an answer's `ESC` as the Esc key, the
next read is decoded behind a virtual `ESC` that only ever completes an answer. The one key a split
answer can still produce is that Esc. The window closes at the attributes answer or after
{name}`Ideil.Term.ColorQuery.limitMs`; the shell then hands what was answered to the state as an
{name Ideil.UI.AppMsg.termColors}`AppMsg.termColors` message, and later answers change nothing. A
quit while the attributes answer
is outstanding reads the input for the rest of the window before leaving raw mode, so no answer
reaches the shell after IDEiL exits.

```lean (name := termInputEx)
open Ideil.Term in
#eval do
  let evs := Input.decodeStringEv "a\x1b[1;5A\x1b[Z"
  for e in evs do
    match (e : InputEvent) with
    | .key k m =>
      IO.println s!"{reprStr k} ctrl={m.ctrl} sh={m.shift}"
    | _ => IO.println "other"
```

```leanOutput termInputEx
Ideil.Term.Key.char 'a' ctrl=false sh=false
Ideil.Term.Key.up ctrl=true sh=false
Ideil.Term.Key.tab ctrl=false sh=true
```

The reducer is fed a wider type, the shells' {name}`Ideil.Term.Event`: besides what a terminal can
say it has a resize, a window close, a clock tick and `app`, the answer of an asynchronous job,
which carries the user interface's message type. It is therefore defined one layer up, in
{api}`Ideil.UI.Event` (the name keeps the `Ideil.Term` namespace), and
{name}`Ideil.Term.Event.ofInput`
embeds a decoded event in it; this layer imports nothing of the user interface.

# The Terminal Emulator
%%%
tag := "arch-term-vt"
%%%

The terminal panel runs a shell in a pseudo-terminal ({ref "arch-rt-pty"}[Pseudo-Terminals]) and
shows its output through {name}`Ideil.Term.Vt.VtScreen`, a pure xterm-compatible emulator.
{name}`Ideil.Term.Vt.VtScreen.feed` consumes the bytes the program wrote and updates a cell grid
of the same {name}`Ideil.Term.Cell`s, the scrollback (2000 rows by default), the cursor, the modes
(auto-wrap with xterm's deferred wrap, insert mode, application cursor keys, bracketed paste, the
alternate screen, mouse and focus reporting, the cursor's shape and visibility), the title, scroll
regions and tab stops, and the replies the program asked for (cursor position and device
attributes), which the owner collects with {name}`Ideil.Term.Vt.VtScreen.takeReplies` and writes
back to the pty.

The parser is a byte-level state machine whose state lives inside the screen value, including a
partial UTF-8 sequence. Chunk boundaries therefore never matter: an escape sequence or a character
may be split anywhere between two reads. Every sequence has caps (at most 16 parameters, each
saturating; at most 4096 bytes of an OSC payload), and an overlong or malformed one is consumed
without effect, so a misbehaving program cannot make the emulator grow without bound.

```lean (name := termVtEx)
open Ideil.Term in
#eval
  let vt := (Vt.VtScreen.new 10 3).feed
    "hi\r\nthere\x1b[2;3H!\x1b[6n".toUTF8
  let (_, reply) := vt.takeReplies
  (vt.rowText 0, vt.rowText 1, String.fromUTF8! reply)
```

```leanOutput termVtEx
("hi", "th!re", "\x1b[2;4R")
```

Resizing follows xterm: on the main screen the rows follow the cursor (shrinking moves the top rows
into the scrollback, growing brings them back), while the alternate screen of a full-screen program
stays anchored at the top left and the program redraws. {name}`Ideil.Term.Vt.VtScreen.render`
returns the rows to draw, scrolled back by any number of rows.

The opposite direction is {name}`Ideil.Term.Encode.key`: a decoded key with its modifiers back
to the bytes an xterm sends — cursor keys in normal or application mode, xterm's modifier
parameter `1 + shift + 2·alt + 4·ctrl`, an `ESC` prefix for Alt on keys without a parameter form,
and pastes wrapped in bracketed-paste markers when the program asked for them (with any end marker
inside the text removed, so a paste cannot end itself early). The GUI handles Cmd chords before the
panel sees a key, so the encoder ignores Cmd.

```lean (name := termEncodeEx)
open Ideil.Term in
#eval
  [Encode.key .up { ctrl := true },
   Encode.key .up {} { appCursor := true },
   Encode.key (.char 'c') { ctrl := true }].map
    (String.fromUTF8! ·)
```

```leanOutput termEncodeEx
["\x1b[1;5A", "\x1bOA", "\x03"]
```

# Raw Mode
%%%
tag := "arch-term-raw"
%%%

{api}`Ideil.Term.Raw` binds the small C shim {file}`c/ideil_term.c`: raw mode on and off (no echo,
no line
buffering, no signals from keys), the window size, and whether a `SIGWINCH` arrived. Raw mode sets
`VMIN=0, VTIME=1`, so a read of standard input returns after at most 100 ms with or without input;
the terminal editor's main loop uses that as its clock tick. The shim also installs the signal
handlers that restore the terminal and write a crash-recovery copy of a modified buffer
({name}`Ideil.Term.Raw.setRecovery`, at the path {name}`Ideil.Project.Recovery.path?` chose) if
the process is killed — the one place where a signal handler, which cannot run Lean code, needs C.
The shell hands the handler the text after every edit; the text of a tab over 10,000 lines is
serialized by a task and handed over when ready, so the handler may hold the text of an edit a
few milliseconds older.
While raw, standard error goes to `ideil-stderr-<pid>.log` in `$TMPDIR` or the per-user temporary
folder, opened by {file}`c/ideil_errlog.c` (mode 0600, never through a link, never in the shared
`/tmp`).
The file is always created new (`O_EXCL`): when the name is taken, the next free
`ideil-stderr-<pid>-<k>.log` is used, and the clean-up of a killed run's files reads the process id
of either form ({name Ideil.UI.Launch.processFilePid?}`Launch.processFilePid?`).

# Testing
%%%
tag := "arch-term-tests"
%%%

The unit suite checks the screen's wide-glyph invariant, the diff and the escape output byte for
byte, the colour quantisation, and the decoder on every key form, mouse report, focus report, split
sequences and long pastes. The emulator is tested against fixtures in {file}`tests/fixtures/vt/`:
raw
program output and the screen it must produce. Some are hand-written for the semantics that matter
most (scroll regions, the alternate screen, deferred wrap, insert mode, device-status replies,
colon-separated colours, OSC split across reads); others are recordings of real programs (`ls -G`,
`git log`, `zsh`, `vim`) whose expected screens come from the `pyte` terminal model.
{file}`scripts/gen-vt-fixtures.py` writes them; the committed recordings are reused, so the fixtures
are
deterministic. The key encoder is tested by round trip: every key, with every combination of
modifiers and in both cursor-key modes, must encode to bytes that the decoder reads back as the same
key. The pty suite ({file}`tests/pty/`) then drives the real terminal editor through a
pseudo-terminal,
which tests this layer end to end.

# Modules
%%%
tag := "arch-term-modules"
%%%

: {api}`Ideil.Term.Screen`

  Colours, styles, cells; the GUI layers (decorations, images, web views, pixel chrome); `Screen`
  and its diff.

: {api}`Ideil.Term.Width`

  The display width of characters and the column/width conversions built on it.

: {api}`Ideil.Term.Ansi`, {api}`Ideil.Term.Base64`

  Escape-sequence output, terminal capabilities and colour quantisation; base64 for OSC 52.

: {api}`Ideil.Term.Input`

  Keys, modifiers, mouse and the decoder's `InputEvent`; the incremental input decoder.

: {api}`Ideil.Term.ColorQuery`

  The start-up query for the terminal's colours, the strict parser of its answers, the stored
  colours and the query window.

: {api}`Ideil.Term.Vt`, {api}`Ideil.Term.Encode`

  The terminal emulator of the terminal panel; the key encoder back to the pty.

: {api}`Ideil.Term.Raw`

  Raw mode, the window size, `SIGWINCH` and the crash-recovery shim.
