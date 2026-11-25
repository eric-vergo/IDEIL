/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The Terminal Editor" =>
%%%
tag := "tui"
htmlSplit := .never
%%%

`ideil` is IDEiL in a terminal. It is the same program as the app in everything but drawing and
input: the same commands, the same menus, the same Lean engines, the infoview, the panel and its
tabs, the Explorer and the blueprint tools. It runs in any terminal emulator that speaks UTF-8 —
Terminal.app, iTerm2, kitty, WezTerm, a Linux console — locally or over SSH, and works without a
mouse.

# Starting the Terminal Editor
%%%
tag := "tui-start"
%%%

Build it with `lake build` in IDEiL's repository; the program is `.lake/build/bin/ideil`. Run it on
a folder, on files, or both:

```
ideil                                   # the Welcome tab, in the current folder
ideil ~/src/my-project                  # a folder
ideil MyProject/Basic.lean Main.lean    # files, one tab each
ideil --engine external ~/src/my-project
```

The first argument that is a folder becomes the workspace; the other arguments are files. The
options come before the paths:

: `--engine supervised|embedded|external|off`

  The Lean engine (see {ref "engines"}[Engines and Toolchains]); the same as {env}`IDEIL_ENGINE`.

: `--checker con-leche|off`

  The second checker run after a save; the same as {env}`IDEIL_CHECKER`.

: `--blueprint-status <folder>`

  Print the blueprint's freshness for the folder (the fingerprint, the record and the verdict)
  and exit: `0` fresh, `1` stale or never built, `2` no blueprint. Useful in scripts.

Any other option prints a short usage text, with the main environment variables, and exits.

# How It Differs from the App
%%%
tag := "tui-differences"
%%%

: Keys

  {kbd}[Ctrl] takes the place of {kbd}[Cmd]: {kbd}[Ctrl-S] saves, {kbd}[Ctrl-P] goes to a file,
  {kbd}[Ctrl-K Ctrl-P] pins the infoview. A terminal cannot tell some keys apart, so a few
  commands have other keys there (the {ref "key-reference"}[Key Reference] lists both): {kbd}[F1]
  for the command palette, {kbd}[Alt-Shift-F] for Find in Files, {kbd}[Alt-\`] for the terminal
  panel, {kbd}[Alt-Enter] for Quick Fix, and {kbd}[F9] for the infoview. {kbd}[Alt] keys arrive as
  {kbd}[Esc] followed by the key, so {kbd}[Esc] then {kbd}[b] is also a word left.

  The string control sequences a terminal sends (OSC, DCS, APC, PM and SOS: answers to queries,
  for instance) are never typed into the text, whatever their length; one that never ends is
  dropped after 5 s of silence. `ESC ]`, `ESC P`, `ESC X`, `ESC ^` and `ESC _` alone become their
  {kbd}[Alt] chords after 50 ms.

: Menus

  The {kbd}[≡] at the top left opens the menus; the terminal's menus add {menu}[File ▸ Quit]
  ({kbd}[Ctrl-Q]) and {menu}[View ▸ Redraw Screen] ({kbd}[Ctrl-L]) and leave out what needs a
  window (zoom, web tabs, scrollbars). The terminal's own title (where the terminal application
  shows one) is `IDEiL - Basic.lean`, with a `*` while the file has unsaved changes. The title
  row is shown when the terminal is at least 100 columns wide (`IDEIL_COMMAND_BAR=on` shows it
  always); without it, a right click on the status bar opens a menu whose first row leads to the
  menus. The same menu lists the panel's tabs (Problems, Build, Terminal, Search, Audit, Sorries,
  Scratchpad); a right click on the panel's header lists them too, after the header's own rows, so
  the tabs are reachable by the mouse while the status bar is hidden.

: Layout

  The side bar starts hidden (it also hides below 100 columns), and the chrome is simpler: the
  panes are drawn with box characters, the status bar shows its items as text. All panes still
  work, and {kbd}[Ctrl-B], {kbd}[F9], {kbd}[F10] and {kbd}[Alt-\`] show them. A long message
  wraps onto up to three rows over the editor, right of the side bar, so the side bar's last rows
  stay visible. A message that needs more rows than it has ends with `…`; one whose meaning rests
  on a qualification (an acceptance of the compiled build beside sources that changed, a
  declaration's second check) is shown instead in a short form that says the qualification first
  ("kernel replay: sources changed since the build — only the compiled build was accepted"), so a
  cut never leaves the positive half alone. {cmd}[Notifications: Show Recent Messages], or a click
  on the message line, shows the recent messages whole, the newest first, also one that the next
  message replaced at once; {kbd}[Page Down] and {kbd}[Page Up] scroll a long list.

: Mouse

  Clicks, drags, the wheel and right clicks work in terminals that report the mouse (nearly all
  do). To use the terminal's own text selection instead, hold the key your terminal uses for that
  (often {kbd}[Option] or {kbd}[Shift]), or start with `IDEIL_NO_MOUSE=1`.

: Clipboard

  Copy and Cut send the text to the terminal's clipboard with the OSC 52 escape sequence, which
  most terminals accept (some need it enabled); pasting is your terminal's own paste.

: Colours

  IDEiL uses 24-bit colour when the terminal says it has it (`COLORTERM=truecolor`), else 256 or
  16 colours, with a theme made for each; `IDEIL_COLORS=16|256|24` overrides the detection.

: Math and images

  Formulas are shown as a Unicode approximation (`\frac{1}{1-x}` as `1⁄(1-x)`), images as a box
  with their size and format.

: Files

  Open Folder and Open File ask for a path in a prompt that lists the folder's entries (there is
  no file dialog).

# Web Pages
%%%
tag := "tui-web"
%%%

The terminal has no web tabs. {cmd}[Blueprint: Open] and {menu}[Help ▸ Documentation] open the
page in a small viewer window — the app's own web view, without the editor — when you work at the
Mac and IDEiL.app (or `ideil-gui`) is installed; links from the blueprint to Lean declarations
still open them in the terminal editor. Over SSH, or with `IDEIL_VIEWER=off`, the page opens in
your web browser instead; the message says why. The terminal editor reads the manual from
IDEiL.app: the copy in `/Applications` (or `~/Applications`), or an `IDEiL.app` in the same folder
as the `ideil` program; {env}`IDEIL_DOCS` names another folder.

# The Screen
%%%
tag := "tui-screen"
%%%

IDEiL takes the terminal's alternate screen, as full-screen programs do, and gives it back when it
quits, so your shell's scrollback is untouched (`IDEIL_NO_ALT_SCREEN=1` stays on the normal
screen). The terminal's size is followed as you resize the window. If the screen ever looks wrong —
after another program wrote to the terminal, say — {kbd}[Ctrl-L] ({cmd}[Redraw Screen]) draws it
again from scratch.

If IDEiL is stopped by a signal (a closed terminal window, `kill`), it restores the terminal's modes
and writes the recovery copies of unsaved files first (see
{ref "recovery"}[Recovery of Unsaved Changes]).

# The Terminal's Menus
%%%
tag := "tui-menus"
%%%

The {kbd}[≡] menu lists the menu names (File, Edit, View, Go, Lean, Git, Blueprint, Terminal,
Help); {kbd}[Enter] or a click opens one beside it, {kbd}[Up], {kbd}[Down] and {kbd}[Enter] pick an
entry, {kbd}[Esc] closes. Every entry shows its key.
