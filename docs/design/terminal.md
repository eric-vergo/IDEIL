# The integrated terminal

The terminal panel runs the user's shell on a pseudo-terminal, emulates the terminal the shell writes
to, and shows it as a tab of the bottom panel in both front ends (the terminal UI and the GUI). Three
layers do the work: the pty and `poll(2)` shim (`c/ideil_pty.c`, `Ideil/Rt/Pty.lean`), the pure VT
emulator and key encoder (`Ideil/Term/Vt.lean`, `Ideil/Term/Encode.lean`), and the panel's state,
reducer and shell side (`Ideil/UI/Terminal.lean`, `Ideil/UI/RunTerminal.lean`,
`Ideil/UI/App/Terminal.lean`). How the terminal is drawn on the split view is in
`split-view-layout.md`; its colours, and the terminal UI's query of its host terminal's colours
(`Ideil/Term/ColorQuery.lean`), in `theme-designer.md`.

## The problem

1. Run the user's login shell with a controlling terminal, so that job control works (Ctrl-C in the
   line discipline is SIGINT to the foreground job), and resize it when the panel changes size.
2. Never block the UI thread: not on a read, and not on a write to a program that is not reading (a
   large paste into a busy program).
3. Interpret what programs write (cursor motion, colours, the alternate screen, scrolling regions,
   bracketed paste, device status reports) as xterm does, for any split of the byte stream into
   reads.
4. Send keys as an xterm would, so that programs on the pty see the bytes they expect; a paste must
   not be able to end itself and inject keys.
5. Keep the editor's own keys (pane moves, quit, the toggle, zoom, the palette, every Cmd chord in the
   GUI) while the terminal has the focus; send everything else, Control chords included, to the
   shell.
6. Start nothing in an untrusted folder without the user's own action.

## The design

### The pty and the poll shim

`c/ideil_pty.c` does only what has no Lean binding: open a pty pair (`posix_openpt`, close-on-exec,
`grantpt`, `unlockpt`, `ptsname_r`), set the window size (`TIOCSWINSZ`), set `IUTF8` and the erase
character, and fork a child that calls `setsid`, takes the slave as its controlling terminal
(`TIOCSCTTY`), duplicates it onto descriptors 0 to 2, clears the signal mask, restores the default
handlers of the job-control and termination signals, changes directory and calls `execve` (exit 127
when it fails); plus `tcgetpgrp` and `poll(2)`. A fork is used because `posix_spawn` cannot give the
child a controlling terminal.

Everything else is Lean (`Ideil/Rt/Pty.lean`): the `PATH` lookup (`resolveProgram`: a name with `/` is
taken as is when it is a regular file, else searched in `PATH`; the execute bit is not checked, a
failing `execve` exits 127), the environment, the write queue, end of stream and the close sequence.

- **Readiness comes only from `poll`.** `Ideil.Rt.Pty.poll` packs a descriptor and its requested
  events into one word and returns one `Bool` per descriptor; hang-up, error and invalid descriptor
  count as ready, so a reader sees the end of stream; an interrupted `poll` reports nothing ready.
  `readAvailable` polls before it reads, so a read never waits; an empty read or `EIO` (what the
  master reports once the last slave descriptor is closed) is the end of stream (`none`).
- **The master is non-blocking for writes.** A write larger than the free space of the slave's input
  queue would wait for the child to read, even after `poll` reported the master writable, so the
  master is opened `O_NONBLOCK`. Written bytes go to a queue (`outQ`); `flush` polls before each write,
  and a short write or an error (`EAGAIN` when the queue is full, `EIO` when the child is gone) ends
  the round with the rest kept in the queue.
- **Close.** `close graceMs` closes the master (the kernel sends SIGHUP to the session), polls
  `tryWait` every 5 ms for `graceMs`, then sends SIGKILL and reaps. A crash of IDEiL closes the master
  with the process, which hangs the shell up too.
- `busy` says whether a program other than the shell holds the terminal (the foreground process group
  is not the shell's own); the quit prompt asks only then.
- `spawnUngated` starts the shell without asking workspace trust: the shell is the user's own program.
  What the trust level changes is the shell's start folder and `PATH` (below).

### The VT emulator

`Ideil.Term.Vt.VtScreen.feed` consumes the bytes a program writes and updates a cell grid
(`Ideil.Term.Cell`), the scrollback, the cursor, the modes, the title and the replies the program
asked for (device status and attributes, read with `takeReplies`). It is pure. Semantics follow
xterm.

- **One byte state machine whose state lives in the screen.** `Parser` holds the state (`PState`:
  ground, escape, intermediates, CSI, OSC, the ignored DCS / SOS / PM / APC strings and their
  terminator states), the CSI parameters and intermediates, the OSC payload and a partial UTF-8
  sequence. So chunk boundaries never matter: escape sequences and UTF-8 may be split anywhere. `feed`
  is a loop over the byte array with a non-recursive step, so it cannot exhaust the stack.
- **Caps on what a program can make the parser hold**: at most 16 parameters, each saturating at
  65535; at most two intermediates; at most 4096 OSC bytes kept. A sequence that overflows a cap or is
  malformed is consumed without acting (`Parser.ignore`). Scrollback is trimmed to `scrollbackCap`
  (2,000 rows by default) once it exceeds the cap by 256, so its size is at most `cap + 256`.
- **Grid operations** (scroll, insert and delete lines and characters) rebuild rows and repair them,
  so a wide glyph never loses its continuation cell or a continuation its glyph; overwriting either
  half of a wide glyph blanks the other.
- **Scrollback** receives rows only from a line feed (IND, LF, NEL) at the bottom of a full-screen
  scrolling region on the main screen; `CSI S` and DL do not feed it.
- **Choices where xterm's behaviour leaves room**, pinned by tests:
  - any cursor motion, LF, VT, FF and RI clear the pending wrap; BS with a pending wrap only clears
    it, and the cursor stays on the last column;
  - a wide glyph that does not fit at the last column wraps whole (autowrap on) or is drawn at
    `cols - 2` (autowrap off);
  - width-0 code points (combining marks) and the bidirectional and invisible characters of
    `Ideil.Core.Invisible` are dropped;
  - C0 controls are executed inside CSI and ESC sequences and ignored inside OSC and the other
    strings, except BEL (ends an OSC), CAN and SUB (abort) and ESC (`ESC \` is the string
    terminator; ESC followed by anything else ends and dispatches the OSC and starts a new escape);
  - `CSI ? 6 n` replies `CSI ? r ; c R`; DSR 6 is relative to the origin under DECOM;
  - `ESC ( 0` and `ESC ( B` switch the line-drawing set; other G0 designators turn it off; G1–G3 and
    SO / SI are ignored;
  - DECALN fills the screen with `E`, resets the region and homes the cursor; DECSTR is a soft reset;
    RIS keeps the scrollback, the title and unsent replies;
  - SGR 90–97 and 100–107 are the bright colours, 21 is underline, 58 (underline colour) is parsed and
    discarded, 2 / 5 / 8 / 9 are ignored;
  - modes 47 / 1047 / 1049 (alternate screen, 1049 with the saved cursor), 2004 (bracketed paste),
    DECCKM (application cursor keys) and the mouse modes (1000 / 1002 / 1003 / 1006) are tracked.
- **Resize** keeps the grid anchored at the top left (rows and columns cut or padded at the bottom and
  right; a wide glyph cut at the new right edge is blanked), clamps the cursor and the saved cursors,
  resets the region and the tab stops (every 8). The main grid saved under the alternate screen is
  resized the same way.
- `render off` returns the rows to draw with `off` rows scrolled back; `rowText` strips trailing
  spaces.

### The key encoder

`Ideil/Term/Encode.lean` is the inverse of the terminal UI's input decoder (`Ideil.Term.Input`): a
decoded `Key` with its `Mods` back to the bytes an xterm sends, given the emulator's `TermModes`
(DECCKM, bracketed paste). Conventions (xterm, `modifyCursorKeys` default): the modifier parameter is
`1 + shift + 2·alt + 4·ctrl`; keys with a CSI form carry Alt in the parameter, the others get an `ESC`
prefix; with DECCKM, unmodified arrows, Home and End are sent as SS3. A character with Ctrl is its
control byte when it has one (letters, Space, `[ \ ] ^ / _`); Alt-Esc is `ESC ESC`; Shift-Tab is
`CSI Z`. `Mods.cmd` is ignored: the GUI handles Cmd chords before the terminal sees them.
**A paste carries no `ESC` and no C1 control, and a bracketed paste no other control but a tab and
the line ends.** `Encode.pasteChar?` decides each character (`Encode.pasteText`): in both modes an
`ESC` becomes its control picture `␛` (U+241B) and a C1 control (U+0080–U+009F) is removed. Under
bracketed paste each other C0 control but a tab, a line feed and a carriage return also becomes its
picture (U+2400 plus its code: Ctrl-C `␃`, Ctrl-\ `␜`, Ctrl-Z `␚`) and DEL becomes `␡`, which is
xterm's rule when `allowPasteControls` is off. The pty's line discipline reads every byte the shell
is sent before the shell does: with `ISIG` on, which the line editors of zsh and bash keep while
they read a line, Ctrl-C, Ctrl-\ and Ctrl-Z (`VINTR`, `VQUIT`, `VSUSP`) become signals and the
discipline flushes its input, which can drop the start marker; the rest of the paste then arrives
as typed keys and a line break runs it (the scenarios `terminal_paste_signals_zsh` and
`terminal_paste_signals_bash` paste a command after each). The text then goes between `CSI 200~`
and `CSI 201~`, so the final end marker is the only one in the bytes, and no byte of the paste is a
signal: a paste cannot end itself and have the rest read as typed keys. An unbracketed paste turns
`\r\n` and `\n` into `\r` and keeps the other C0 controls: without bracketed paste a paste is
typing, as in other terminals, and the multi-line warning asks first (below). Weighed and not
taken:

- removing the end marker `CSI 201~` from the text: one pass of a removal joins `ESC[2`,
  `ESC[201~`, `01~` into a new end marker, and a removal repeated to a fixed point still leaves every
  other escape sequence, which a line editor reads as keys;
- filtering only under bracketed paste: with it off the shell reads every byte of a paste as typed,
  so an `ESC` of the text starts a key sequence (an Alt chord of the line editor, a cursor key);
- removing `ESC` without a trace: `␛` shows that the copied text held a control character, and
  keeps the text's other characters where they were. A C1 control has no picture in Unicode's
  Control Pictures block, so it is removed;
- under bracketed paste, keeping only the controls that a line discipline turns into signals
  (Ctrl-C, Ctrl-\, Ctrl-Z) as pictures: the discipline's characters are the user's settings
  (`stty`), and every other C0 control is no text a shell takes either, so xterm's rule, all of
  them but a tab and the line ends, is the one that does not depend on them.

Without bracketed paste the line ends become `\r` by one fold (`Encode.pasteLineEnds`, the same
bytes as replacing `\r\n` and then `\n`), which adds no character but `\r`. The proofs package
(`IdeilProofs.Term.Encode`) states, for any text and any modes the product passes, what each
character becomes (`pasteText_toList`; a text without controls is sent as it is), that no character
a paste carries from the text is an `ESC` or a C1 control, and that under bracketed paste none is
another C0 control but a tab and the line ends or DEL. That the bytes of a bracketed paste then hold
one end marker and no other control byte rests on UTF-8 encoding no other character with a byte
below `0x80`, which the fuzz target tests.

**A paste of more than one line without bracketed paste asks first.** Without bracketed paste a
pasted line break is Enter, so a text copied with a command on its second line runs that command.
IDEiL follows VS Code (`shouldPasteTerminalText` in `terminalClipboard.ts`, the setting
`terminal.integrated.enableMultiLinePasteWarning`; IDEiL's config key is
`enableMultiLinePasteWarning`): `Ideil.UI.PasteWarning.decide` is its rule (`auto`, the default,
asks unless the shell turned bracketed paste on and sends the first line alone, without its line
end, for two lines whose second is blank; `always` asks for every text of more lines; `never` does
not ask), and `PasteWarning.dialog` its question, words, preview (three lines, 30 characters each,
`…`), buttons (Paste selected, Paste as one line, Cancel) and check box (*Do not ask me again*,
which sets `never` when the answer is a paste). The text waits in the terminal's state
(`TerminalState.pastePending?`), not in the dialog, so the dialog stays small whatever the size of
the paste. IDEiL's own choices within that rule:

- a carriage return alone starts a line, as `\r\n` and `\n` do, since without bracketed paste it
  is Enter; Paste as one line removes it too;
- the preview shows each line as `Screen.safeText` does, a control character as its picture, so a
  hidden control of the clipboard shows before the paste;
- the shared dialog gained the check box (`Dialog.check?`) rather than a fourth button, as VS Code
  has a check box: Tab reaches it after the buttons, Space or Enter ticks it, and a click on it or
  its label does.
- a text that holds a control character other than a tab and the line breaks (a C0 control or
  DEL, `PasteWarning.hasControl`) also asks without bracketed paste, on one line too and with a
  blank second line: the shell reads such a character as a key, and Ctrl-O runs the line in zsh
  (accept-line-and-down-history) and in bash 5 (operate-and-get-next) with no line break. The
  question names that reason (`controlMessage`, `controlNote`), and a text of one line offers Paste
  and Cancel only. `never` turns this question off with the other. Weighed and not taken: sending
  such a text with its controls removed or as pictures, which changes what the user pasted
  without saying so, and asking only for the controls a shell is known to bind, a list that
  depends on the shell and on the user's key bindings;
- the line discipline turns a character into a signal by the terminal's special characters
  (`stty`): under bracketed paste no byte of the paste is a signal with the default ones
  (`intr ^C`, `quit ^\`, `susp ^Z`), but a printing character the user made a signal key
  (`stty intr %`) still ends a paste that holds it, as in other terminals.

**Text that IDEiL prints to its own standard output and error** (the user's terminal reads it) shows
each control character of a name IDEiL did not write as its picture. A name in a report of fixed
lines (`ideil --blueprint-status`, the recovery messages) goes through `Screen.safeText`, so a line
break in a folder's name shows as `␊` and cannot make a line such as a forged verdict. An internal
error's line and every line of `ideil-engine` on its command line except the NDJSON of `--export`
(a format for files, whose strings JSON escapes: Lean's writer escapes the C0 controls, and
`ideil-engine` writes each DEL and C1 control as its `\u` escape too, `jsonEscapeHigh`) go through
`Screen.safeLines`, `safeText` with
the line breaks and tabs kept, so a hover, a goal or an audit keeps its lines and tab-separated
columns; a variation selector in a Lean message shows as its marker there, as in every other place
IDEiL shows text. The traces turned on by a variable (`IDEIL_WEB_TRACE`, `IDEIL_INTERP_DEBUG`,
`IDEIL_SPANS_CHECK`), the test build's scripted runs and the stderr of the worker and of the
blueprint extraction, which IDEiL reads through a pipe, are not filtered. The oracle
of these rules is `LeanTests/Support/PasteOracle.lean`, run by the stub unit
`TerminalUntrustedText.paste` and the fuzz target `paste-controls`.

Some round trips through encoder and decoder lose information, by the nature of the C0 range, and are
tested as such: Ctrl-H, I, J and M are Backspace, Tab and Enter; `.ctrl '['` is Esc; `.ctrl '_'` is
0x1f and decodes as `.ctrl '/'`; Ctrl-Backspace decodes as Backspace; Alt with a key that has no CSI
form and no printable byte decodes as Esc followed by the key.

### The panel

`PanelTab.terminal` is a tab of the bottom panel; the panel's visibility and height stay the panel's,
so its header drag, F10 and Hide Panel work unchanged. `TerminalState` (`Ideil/UI/Terminal.lean`, pure)
holds the emulator, the scrollback offset, the selection and the shell's life cycle (`alive`, a spawn
request in flight, the last exit status). There is one terminal at a time. Its id is carried by every
job and message and grows with each New Shell, and an answer with another id is ignored, so a new
shell never takes the killed shell's messages (its exit, its last output).

The reducer (`Ideil/UI/RunTerminal.lean`):

- **Keys.** While the terminal tab is shown and the panel has the focus (`termCaptures`), keys go to
  the shell before the overlays and the key map (`termKey`), except `termPassThrough`: every Cmd chord
  in the GUI (the app's own keys and the menu bar's), and the bindings of the pane moves (F6,
  Shift-F6), quit, the terminal toggle, zoom and the command palette, as VS Code's terminal leaves
  them to the app. Everything else, including Esc, Tab, the arrows, Ctrl-C and the F-keys, is encoded
  with the emulator's modes and written to the pty.
- **Output** (`AppMsg.ptyOutput`) feeds the emulator, ends a selection and scrolls back to the bottom;
  the emulator's replies go straight back to the pty.
- **Mouse.** The wheel scrolls the scrollback by its distance in rows (`State.wheelRows`); in the
  alternate screen it sends that many Up or Down keys instead, as xterm's alternate scroll does. A left
  press focuses the panel and starts a selection, a drag extends it (clamped to the body), the release
  ends it; a drag that did not start in the body (the header's resize drag) passes. No mouse reports
  are sent to the program.
- **Size.** `termSync` runs after every update while the tab is visible: with no shell (and none
  exited), it asks for one; with a running shell it resizes the pty when the body's size differs from
  the emulator's (a window resize, a header drag, a zoom, the side bar).
- **Life cycle.** `toggleTerminal` (Alt-\` in both front ends, Ctrl-\` in the GUI) shows the tab,
  focuses it and starts a shell when none runs; pressed while the terminal has the keys, it hides the
  panel. After the shell exits, `[process exited N] press Enter to restart` is drawn under the cursor
  row; Enter starts a fresh shell with a fresh emulator. A failed start records exit status 127 (no
  restart loop) and says why in the message line. Kill Shell and New Shell are commands.
- The text cursor is the emulator's when the panel has the focus and the terminal is not scrolled back,
  the program has not hidden it, and a shell runs.

The shell side (`Ideil/UI/App/Terminal.lean`, shared by both front ends through `tickOnce`):

- **Program**: `$SHELL`, else `/bin/zsh`, as a login shell (`-l`). The test build's hooks may name
  another program and arguments; the product reads no such variable.
- **Environment** (`termEnv`): IDEiL's own minus the host terminal's identity (`TERM_PROGRAM`,
  `TERM_PROGRAM_VERSION`, `TERM_SESSION_ID`, an inherited `TERM`, `COLORTERM`, `IDEIL`) and the test
  build's hook variables, plus `TERM=xterm-256color`, `COLORTERM=truecolor`, `IDEIL=1`.
- **Trust** (`workspace-trust.md`): IDEiL.app starts with its own toolchain's `bin` ahead of elan's
  shims on `PATH`. A shell opened in a trusted folder whose Lake workspace is also trusted
  (`termTrusted`) gets `PATH` without IDEiL's own toolchain directories (`trustedPath`), so `lean` and
  `lake` follow the project's `lean-toolchain` as in any terminal; otherwise it keeps IDEiL's `PATH`.
  A shell asked for in a restricted folder, or one whose git repository is restricted, starts in the
  user's home folder with a one-line notice saying why and how to `cd` there (`termStart`), because a
  shell prompt can run programs in its folder before the user types anything (a prompt showing the git
  branch runs `git` with the repository's own settings). The level is read when the shell starts; a
  running shell keeps its environment.
- **Reads** (`drainTerminal`, once per tick): flush the write queue if it holds anything, then read
  while data is available, for at most `termReadMs` (8 ms) and at most 4 MiB; the end of stream closes
  the pty (`close 100`) and posts `ptyExited`. Quit closes the shell (SIGHUP, 100 ms, SIGKILL,
  reaped).

## Alternatives considered

- **Blocking writes on the master.** Rejected: a paste into a program that is not reading would block
  the UI thread once the slave's input queue is full.
- **`posix_spawn`.** Rejected because it cannot give the child a controlling terminal; the cost of a
  fork is a copy of the page tables of a large process.
- **A recursive or per-sequence parser.** Rejected for a byte state machine with its state in the
  screen: any chunking gives the same screen, which the fixture tests check directly.
- **Feeding scrollback from `CSI S` as some xterm configurations do.** Not done: only line feeds at the
  bottom of a full-screen region feed it, a rule that does not depend on configuration.
- **Mouse reporting to programs in the panel.** Not done: the wheel scrolls (or sends arrows in the
  alternate screen) and presses select, so the panel behaves the same for every program.

## Measurements

- Emulator throughput: 1 MB of lines of six SGR-coloured words, fed at 80 × 24, about 63 ms on an Apple
  M-series Mac (model and date not recorded); the test bound is 500 ms of CPU time (a timing unit of the
  unit suite, run under the timing lock).

## What is tested and what is proved

- `LeanTests/Unit.lean`: the emulator against the fixtures of `tests/fixtures/vt/`, each fed in chunks
  of 1, 7, 64 and 4096 bytes and whole, comparing grid, cursor, modes, title, scrollback and replies;
  its semantics (wrap, wide glyphs, regions, resize, the pinned choices above); throughput; the key
  encoder for every CSI key under all eight Shift / Alt / Ctrl combinations, application cursor mode,
  bracketed paste through the decoder and the lossy cases; the pty (`resolveProgram`, a spawned
  `/bin/echo`, `stty size` and resize, close and reap, a 200 KB write); the terminal panel's reducer.
  The fixtures are written by `scripts/gen-vt-fixtures.py`: hand cases with their expected rows, and
  recordings of real programs through a pty at 80 × 24 whose committed bytes are reused, so
  regeneration is deterministic.
- `LeanTests/Fuzz/Term.lean` and `LeanTests/Fuzz/Extreme.lean`: random byte streams with the cursor
  inside its grid and whole-versus-chunked equivalence; very many parameters and very long strings.
- `LeanTests/MenuTerminalRegressions.lean`, `LeanTests/TermToolchain.lean` (the shell's `PATH` and
  start folder by trust level), `LeanTests/GuiFeatures.lean` (the panel in the stub GUI).
- Terminal scenarios in `tests/scenarios/` (the files named `*terminal*`): echo, resize and scrollback,
  focus and keys, kill and new shell, the pastes (`terminal_paste_controls`, the signals of
  `terminal_paste_signals_zsh` and `terminal_paste_signals_bash`, and the question of
  `terminal_paste_lines_warning`).
- `LeanTests/TerminalUntrustedText.lean` and `LeanTests/TerminalPasteWarning.lean`: what a paste
  sends, and the rule, question and setting of the multi-line paste warning, through the reducer.
- Proved in `proofs/` (`IdeilProofs.Term.Encode`): what each character of a paste becomes, and
  that a paste's text holds no `ESC` and no C1 control in either mode and no other C0 control but
  a tab and the line ends, and no DEL, under bracketed paste. The emulator is not proved.

## Known limits

- One terminal; more need no new messages, but no UI exists for them.
- No mouse reports reach programs, so a program's own mouse handling is not available in the panel.
- G1–G3 character sets, SO / SI, underline colour, blink, faint, hidden and strike-through attributes
  are not rendered; combining marks are dropped.
- Scrollback is bounded (2,000 rows by default, at most 256 more before a trim).
- The size of a read per tick is bounded (8 ms, 4 MiB); a program that writes faster is drawn behind
  its output and catches up over the following ticks.
- The trust level applies when a shell starts; a running shell keeps its `PATH` after the folder's
  trust changes, and a `cd` inside it follows the user's own action.
