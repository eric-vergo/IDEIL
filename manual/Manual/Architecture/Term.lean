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

`Ideil.Term` is all that is between IDEiL and a character grid. It holds these items:

* the `Screen` into which IDEiL draws a frame
* the display width of characters
* the escape sequences that put a frame on a terminal
* the decoder that changes the input bytes of a terminal into events
* for the integrated terminal panel, an xterm-compatible emulator and the key encoder that sends
  keys back to the program that runs in it.

Only {api}`Ideil.Term.Raw` (raw mode, the window size, the crash-recovery shim) and
{name}`Ideil.Term.Ansi.write` touch the outside world. The remaining part is pure, and tests check
most of it byte for byte.

The layer serves the two shells. The terminal editor `ideil` renders a `Screen` as escape
sequences. The macOS app `ideil-gui` renders the same `Screen` with its own pixel renderer. This
renderer also draws the layers for the GUI only, which this chapter describes below. There is one
frame description and two back ends. Because of this, the views of the editor are written only one
time.

# The Screen
%%%
tag := "arch-term-screen"
%%%

A {name}`Ideil.Term.Screen` is a grid of {name}`Ideil.Term.Cell`s and the cursor. A cell has these
parts:

* a character
* a {name}`Ideil.Term.Style`: foreground and background {name}`Ideil.Term.Color`, bold, italic,
  underline, reverse
* a continuation flag.

Colors use the vocabulary of the terminal. A color is the default color, one of the 16 ANSI colors,
an index of the xterm palette of 256 colors, or 24-bit RGB.

Wide characters are part of the model from the start. {name}`Ideil.Term.charWidth` gives the number
of cells that a character uses:

* 0 for combining marks and zero-width characters
* 2 for East Asian wide and full-width characters and emoji
* 1 for all other characters. This includes the ambiguous-width symbols that Lean uses frequently
  (`∀ ⊢ ℕ ⟨⟩ α`), which Terminal.app and `wcwidth` draw one cell wide.

The table is a sorted array of ranges, and a search by bisection reads it. A wide character uses its
cell and a *continuation* cell to its right. {name}`Ideil.Term.Screen.set` keeps an invariant. The
grid never holds a wide glyph without its continuation, or a continuation without its glyph. A write
over one half makes the other half blank.

{name}`Ideil.Term.Screen.putStr` writes text with these rules. It drops zero-width characters, and
it writes a space for a wide glyph that does not fit.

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

A cell grid cannot show all that a desktop editor draws. Thus a `Screen` holds more layers, which
the terminal ignores and the GUI draws over the cells, in this order:

: Decorations (`decos`)

  {name}`Ideil.Term.Deco`: lines of one point on the edge of a cell, box outlines and filled rounded
  boxes, in cell units. Examples are the underline of a tab and the frame of a pop-up.

: Images (`images`)

  {name}`Ideil.Term.ImageDraw`: an image file (an image tab) in a rectangle of cells (or of window
  points), fitted or scaled. Formulas do not come this way. Their paths are masks that chrome
  operations draw (below).

: Web views (`webs`)

  {name}`Ideil.Term.WebDraw`: the rectangle that a native web view covers in this frame, and the
  URL that a new view loads. The view shows a blueprint or the manual in a tab.

: Pixel chrome (`chrome`, `tiles`, `cursorPt`)

  {name}`Ideil.Term.ChromeOp`: drawing operations in window points, which the GUI does again after
  the cells. Examples are rectangles, strokes, lines, text in the UI font, icons, shadows and
  clipping. `tiles` lets the GUI draw the cell canvas in pieces at any window position. The editor,
  the sidebar and the panels are separate tiles of one grid. The `tiles` chrome operation marks
  which operations go under the tiles. `cursorPt` puts the cursor at a window point.

  Five operations put things at positions finer than a point:

  * a rule: a filled rectangle
  * a glyph: one character of a glyph face. The face is the UI font, the editor font, the
    Codicons, or a font file that the backend received, for example a KaTeX face.
  * a tile: a block of the canvas drawn in operation order, so that a clip cuts it
  * a shift: any whole-point operation, moved
  * a bitmap: a mask that the backend stores and tints when it draws it, for example the path of a
    rendered formula.

  Their coordinates are signed hundredths of a point, which is the unit of the advances of the UI
  text. Thus a position can be fractional, or to the left of or above the window. The GUI puts each
  position on the nearest device pixel. A rule of a size that is not zero is at least one device
  pixel thick, as in the border of a browser.

  These operations are for pixel scrolling (a tile at a sub-row offset under a clip). They are also
  for the display lists of the TeX renderer: glyphs, rules and paths at the positions that the
  layout gives. These are the `formulas` of a frame, which the composed frame changes into these
  operations ({ref "arch-ui-math-lean"}[Math Laid Out in Lean]).

  {name}`Ideil.Term.ChromeOp.translate` moves an operation by a signed offset:

  * It drops an operation that is fully outside the window. {name}`Ideil.Term.ChromeOp.bounds`
    decides this. It can make the extent of an operation too large, but never too small.
  * It keeps an operation that is partly outside, and the clip cuts it.
  * It moves a clip and never drops it, so that its unclip still pairs with it.

  Coordinates are bounded before they get to the backend
  ({name Ideil.Term.ChromeOp.fitSub}`ChromeOp.fitSub`, with
  {name Ideil.Term.ChromeOp.subBound}`ChromeOp.subBound`). An operation past 2^30 hundredths of a
  point is dropped, and a rule is cut to the bound. {name}`IdeilGui.drawChrome` applies the bound,
  and applies it again after a `shift` moves an operation in its fields. `subWord` saturates.

  Cells written from text that IDEiL did not write go through {name}`Ideil.Term.Screen.safeChar`. A
  C0 or C1 control shows as its picture or as `�`, and a bidirectional or invisible character shows
  as its marker. The text of the pixel chrome goes through
  {name Ideil.Term.Screen.safeTextChar}`Screen.safeTextChar`. This function also shows the spaces
  other than U+0020 that VS Code puts in a box as `␣`
  ({name Ideil.Core.Invisible.isOtherSpace}`Invisible.isOtherSpace`,
  {name Ideil.Core.Invisible.spaceMarker}`Invisible.spaceMarker`).
  {name Ideil.Term.Screen.putStr}`Screen.putStr`, `Layout.ellipsize` and
  {name Ideil.UI.UiMetrics.ellipsize}`UiMetrics.ellipsize` read their text one time, and only up to
  what they write. Thus a very long line costs only what is shown.

The terminal shell renders only the cells and the cursor. Thus a view that draws its chrome as
`ChromeOp`s must also draw a cell version of itself. Each view does this, because the same code
serves the terminal editor. The chapters of the {ref "arch-ui"}[user interface] tell how the views
make these layers.

# Terminal Output
%%%
tag := "arch-term-ansi"
%%%

{name}`Ideil.Term.Screen.diff` compares two frames and returns the runs of cells that changed, row
by row. It merges runs with fewer than four unchanged cells between them, because one cursor
movement costs about as much as four cells. A run never starts or ends in a wide glyph. Thus the
terminal always draws whole glyphs again. A change of size paints all cells again.

{name}`Ideil.Term.Ansi.frame` changes the runs into one string. It hides the cursor first. Then,
for each run, it writes a cursor position and the cells, with a style change only where the style
changes. At the end it shows the cursor. There, the character of each cell goes through
{name}`Ideil.Term.Screen.safeChar`:

* The controls below U+0020 and DEL become spaces.
* The controls from U+0080 to U+009F become U+FFFD.
* The bidirectional and invisible characters of {name}`Ideil.Core.Invisible.kind?` become their
  one-cell marker.

Thus no text in a cell, from any writer, can send a control sequence to the terminal or change the
direction of the row. {name}`Ideil.Term.charWidth` gives those characters one cell. The VT emulator
of the terminal panel drops them, as terminals that give them no width do.

The GUI draws the texts outside the cells in the same way. {name}`Ideil.Term.Screen.safeText` maps
a string through `safeChar`. The GUI applies it to these texts when it draws them:

* each text operation of the pixel chrome
* the title of the window
* the title of a detached web window.

IDEiL also prints some names that it did not write to its standard output and standard error,
which the terminal of the user reads. Each name in the report of `ideil --blueprint-status` and in
the messages of the recovery copies goes through `safeText`, so a line break in a name shows as
`␊`. {name}`Ideil.Term.Screen.safeLines` maps a text as `safeText` does, but it keeps the line
breaks and the tabs. The line of an internal error and each line that `ideil-engine` prints on its
command line (but the NDJSON of `--export`) go through it. The NDJSON of `--export` is a format for
files: JSON escapes its C0 controls, and `ideil-engine` writes each DEL and C1 control as its `\u`
escape too, so that the terminal gets none of these bytes.

The metrics of the UI font ({name Ideil.UI.UiMetrics.advance}`UiMetrics.advance`,
{name Ideil.UI.UiMetrics.width}`UiMetrics.width`) measure each character as `safeChar` shows it.
Thus a measured width stays equal to the drawn width. The shell writes the frame string with one
`putStr` and a flush ({name}`Ideil.Term.Ansi.write`). Thus a frame never shows half-drawn.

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

IDEiL writes only a conservative subset of escape sequences:

* cursor position
* SGR 0/1/3/4/7 with the 16 colors, and the 256-color and 24-bit forms when the terminal supports
  them
* erase to end of line, the alternate screen, cursor visibility
* bracketed paste, mouse (SGR 1006) and focus reporting
* OSC 52 for the clipboard (base64, {api}`Ideil.Term.Base64`)
* OSC 2 for the title ({name}`Ideil.Term.Ansi.osc2`). The title text goes through
  {name}`Ideil.Term.Screen.safeText`. Bidirectional and invisible characters show as markers, and a
  control shows as its Control Pictures glyph ({name}`Ideil.Core.Invisible.controlShown`).

{name}`Ideil.Term.Ansi.Caps` tells what the terminal can show. It comes from {env}`IDEIL_COLORS`,
or if not set, from `COLORTERM`, or if not set, from `TERM` ({name}`Ideil.Term.Ansi.Caps.ofEnv`).
IDEiL quantizes a color that a terminal cannot show to the nearest color that it can show. Thus
themes written in 24-bit color work on a terminal with 16 colors.

# Input Decoding
%%%
tag := "arch-term-input"
%%%

{api}`Ideil.Term.Input` changes the bytes that a terminal sends into
{name}`Ideil.Term.InputEvent`s:

* keys ({name}`Ideil.Term.Key` with {name}`Ideil.Term.Mods`). These include the xterm modifier
  parameters `CSI 1;<m>X`, `CSI Z` for Shift-Tab, and `ESC <char>` for Alt.
* SGR 1006 mouse reports ({name}`Ideil.Term.Mouse`): press, release, drag, the vertical and
  horizontal wheel
* focus reports
* bracketed pastes, as one `paste` key.

IDEiL gives chunks to the decoder ({name}`Ideil.Term.Input.Decoder`) when they arrive. If a
sequence is not complete at the end of a chunk, the decoder keeps it and the next chunk completes
it. A read that times out with no new bytes flushes it ({name}`Ideil.Term.Input.Decoder.timeout`,
the read-timeout entry of the main loop). An empty chunk flushes all bytes, at the end of input.
Thus the decoder sends a single Esc as Esc. It does not wait forever for it to become an Alt chord.

The decoder collects a paste whose end marker has not arrived in a byte array. It searches only
the new bytes for the marker. Thus it decodes a paste of many megabytes in linear time. The paste
stays open across timeouts until {name}`Ideil.Term.Input.pasteQuietMs` of silence. Thus a terminal
that pauses in the middle of a paste still sends one paste, and not the remaining part as typed
keys.

The decoder also takes the answers of the terminal out of the input. At start-up, the terminal
shell asks the terminal for its colors ({api}`Ideil.Term.ColorQuery`). It sends these queries:

1. `OSC 10 ; ?` and `OSC 11 ; ?`, for the default foreground and background
2. `OSC 4 ; n ; ?`, for the 16 palette entries, each ended by ST
3. a device attributes request (`CSI c`). Almost all terminals answer it in order, after the
   colors.

The shell sends the queries after raw mode is on, because in cooked mode the tty echoes the
answers. It sends them only when both ends are a terminal and no multiplexer is between them. GNU
screen does not forward or answer the color queries, and it answers the attributes request itself.
The color answer of a multiplexer describes its own idea of the colors. Start-up does not wait.

An answer never becomes an event. `ESC ]` followed by a digit starts an OSC string. The decoder
reads it up to BEL or ST, a control, or {name}`Ideil.Term.ColorQuery.maxBody` bytes. The parser
reads the body strictly ({name}`Ideil.Term.ColorQuery.parse`).

The body must be `10;`, `11;` or `4;n;` with `n` below 16, then `rgb:` and three channels of 1 to 4
hex digits. While the query window is open (`accept`), the decoder stores a color answer. It drops
all other answers. It notes a device attributes answer (`CSI ? … c`, `CSI > … c`) and drops it, and
this answer closes the window.

A read timeout does not flush answers that arrive in pieces as keys:

* The decoder keeps an OSC string without an end that can still become an answer.
* While the attributes answer is not in (`hold`), it also keeps a bare `ESC ]` and an unfinished
  `ESC [ ?`.
* If a timeout already sent the `ESC` of an answer as the Esc key, the decoder decodes the next
  read behind a virtual `ESC`. This `ESC` only completes an answer.

Thus the one key that a split answer can still make is that Esc. The window closes at the attributes
answer or after {name}`Ideil.Term.ColorQuery.limitMs`. The shell then gives the answers to the state
as an {name Ideil.UI.AppMsg.termColors}`AppMsg.termColors` message. Later answers change nothing.

Assume that you quit while the attributes answer is not in. Then IDEiL reads the input for the
remaining part of the window before it leaves raw mode. Thus no answer gets to the shell after IDEiL
exits.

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

The reducer gets a wider type, the {name}`Ideil.Term.Event` of the shells. In addition to what a
terminal can send, it has a resize, a window close, a clock tick and `app`. The `app` case is the
answer of an asynchronous job, and it holds the message type of the user interface. Thus
{name}`Ideil.Term.Event` is defined one layer up, in {api}`Ideil.UI.Event`, and the name keeps the
`Ideil.Term` namespace. {name}`Ideil.Term.Event.ofInput` puts a decoded event in it. This layer
imports nothing of the user interface.

# The Terminal Emulator
%%%
tag := "arch-term-vt"
%%%

The terminal panel runs a shell in a pseudo-terminal ({ref "arch-rt-pty"}[Pseudo-Terminals]). It
shows the output of the shell through {name}`Ideil.Term.Vt.VtScreen`, a pure xterm-compatible
emulator. {name}`Ideil.Term.Vt.VtScreen.feed` reads the bytes that the program wrote and updates
these items:

* a cell grid of the same {name}`Ideil.Term.Cell`s
* the scrollback: at most 2000 rows at each moment (`scrollbackCap`). The scrollback is a ring. When
  it is full, a new row replaces the oldest row, at the same cost for each row.
* the cursor
* the modes. These are auto-wrap with the deferred wrap of xterm, insert mode, application cursor
  keys and bracketed paste. They are also the alternate screen, mouse and focus reporting, and the
  shape and visibility of the cursor.
* the title, scroll regions and tab stops
* the replies that the program asked for (cursor position and device attributes).
  Then the owner collects them with {name}`Ideil.Term.Vt.VtScreen.takeReplies` and writes them
  back to the pty.

The parser is a byte-level state machine. Its state is in the screen value, and this includes a
partial UTF-8 sequence. Thus the boundaries of chunks are never important. An escape sequence or a
character can be split at any point between two reads.

Each sequence has caps: at most 16 parameters, each one saturating, and at most 4096 bytes of an OSC
payload. The parser reads an overlong or malformed sequence without effect. Thus a program that does
not behave correctly cannot make the emulator grow without a limit.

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

A resize follows xterm. On the main screen, the rows follow the cursor. A smaller screen moves the
top rows into the scrollback, and a larger screen brings them back. The alternate screen of a
full-screen program stays anchored at the top left, and the program draws again.
{name}`Ideil.Term.Vt.VtScreen.render` returns the rows to draw, scrolled back by any number of
rows.

The opposite direction is {name}`Ideil.Term.Encode.key`. It changes a decoded key with its
modifiers back to the bytes that an xterm sends:

* cursor keys in normal or application mode
* the modifier parameter of xterm, `1 + shift + 2·alt + 4·ctrl`
* an `ESC` prefix for Alt on keys without a parameter form
* pastes in bracketed-paste markers, when the program asked for them. In both modes, each `ESC` of
  the text becomes `␛`, and each C1 control (U+0080 to U+009F) is removed
  ({name}`Ideil.Term.Encode.pasteChar?`, {name}`Ideil.Term.Encode.pasteText`). In bracketed paste,
  each other C0 control but a tab and the line breaks becomes its picture, and DEL becomes `␡`.
  The line discipline of the pty changes Ctrl-C, Ctrl-\ and Ctrl-Z into signals and removes its
  input. Thus without the pictures, these controls could end the paste. With them, the text has no
  end marker or escape sequence. With the default signal keys, the paste sends no signal.
  If you set a different signal key with `stty`, that key can still send a signal in a paste.
  Without bracketed paste, each line break becomes `\r`
  ({name}`Ideil.Term.Encode.pasteLineEnds`). The chapter of proved properties states these rules
  for each character of the text, in both modes.

The GUI handles Cmd chords before the panel sees a key, so the encoder ignores Cmd.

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

{api}`Ideil.Term.Raw` binds the small C shim {file}`c/ideil_term.c`. The shim gives these
functions:

* raw mode on and off: no echo, no line buffering, no signals from keys
* the window size
* if a `SIGWINCH` arrived.

Raw mode sets `VMIN=0, VTIME=1`. Thus a read of standard input returns after at most 100 ms, with
or without input. The main loop of the terminal editor uses this as its clock tick.

The shim also installs the signal handlers that restore the terminal if the process is killed. The
handlers also write a crash-recovery copy of a modified buffer ({name}`Ideil.Term.Raw.setRecovery`),
at the path that {name}`Ideil.Project.Recovery.path?` selected. A signal handler cannot run Lean
code, so this is the one place where C is necessary. The shell gives the handler the text after
each edit. For a tab of more than 10,000 lines, a task serializes the text and gives it when it is
ready. Thus the handler can hold the text of an edit that is a few milliseconds older.

While the terminal is raw, standard error goes to `ideil-stderr-<pid>.log` in `$TMPDIR` or in the
temporary folder of the user. {file}`c/ideil_errlog.c` opens it with mode 0600, never through a
link, and never in the shared `/tmp`. The file is always created new (`O_EXCL`). If the name is
taken, IDEiL uses the next free `ideil-stderr-<pid>-<k>.log`. The clean-up of the files of a killed
run reads the process id of the two forms
({name Ideil.UI.Launch.processFilePid?}`Launch.processFilePid?`).

# Testing
%%%
tag := "arch-term-tests"
%%%

The unit suite checks these items:

* the wide-glyph invariant of the screen
* the diff and the escape output, byte for byte
* the color quantization
* the decoder on each key form, mouse report and focus report, split sequences and long pastes.

The emulator tests use fixtures in {file}`tests/fixtures/vt/`. Each fixture is raw program output
and the screen that it must give. Some fixtures are hand-written for the most important semantics.
These are scroll regions, the alternate screen, deferred wrap, insert mode and device-status
replies. They are also colon-separated colors, and OSC split across reads.

Other fixtures are recordings of real programs (`ls -G`, `git log`, `zsh`, `vim`). Their expected
screens come from the `pyte` terminal model. {file}`scripts/gen-vt-fixtures.py` writes them. It uses
the recordings in the repository again, so the fixtures are deterministic.

A round trip tests the key encoder. IDEiL encodes each key with each combination of modifiers, in
the
two cursor-key modes. The decoder must read the bytes back as the same key. The pty suite
({file}`tests/pty/`) then runs the real terminal editor through a pseudo-terminal, and this tests
the layer from end to end.

# Modules
%%%
tag := "arch-term-modules"
%%%

: {api}`Ideil.Term.Screen`

  Colors, styles, cells. The GUI layers: decorations, images, web views, pixel chrome. `Screen` and
  its diff.

: {api}`Ideil.Term.Width`

  The display width of characters, and the column and width conversions that use it.

: {api}`Ideil.Term.Ansi`, {api}`Ideil.Term.Base64`

  Escape-sequence output, terminal capabilities and color quantization. Base64 for OSC 52.

: {api}`Ideil.Term.Input`

  Keys, modifiers, mouse and the `InputEvent` of the decoder. The incremental input decoder.

: {api}`Ideil.Term.ColorQuery`

  The start-up query for the colors of the terminal, the strict parser of its answers, the stored
  colors and the query window.

: {api}`Ideil.Term.Vt`, {api}`Ideil.Term.Encode`

  The terminal emulator of the terminal panel. The key encoder back to the pty.

: {api}`Ideil.Term.Raw`

  Raw mode, the window size, `SIGWINCH` and the crash-recovery shim.
