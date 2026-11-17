/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Troubleshooting" =>
%%%
tag := "troubleshooting"
htmlSplit := .never
%%%

Answers to the questions that come up most, grouped by topic. The notification at the bottom right
and the file's tab (its mark, and its hover with the engine, kernel and check items) usually say
what is wrong, as the status bar does when it is shown ({menu}[View ▸ Status Bar]); the Build tab
shows what Lake printed.

# Lean
%%%
tag := "trouble-lean"
%%%

: The file says its imports are out of date, or to build first.

  Lean can only check a file whose imports are built. Run {kbd}[Cmd-Shift-B] (`lake build`); for a
  project that uses Mathlib, run `lake exe cache get` first in the Terminal panel, so that you
  download Mathlib's build instead of compiling it for hours. IDEiL restarts the file's engine
  when the build finishes.

: I rebuilt a dependency in a terminal and Lean still sees the old version.

  Restart the engine with {kbd}[Cmd-R]: Lean loads the imports again.

: A feature says `… is not available on Lean v4.x: its server does not answer …`.

  The file is checked by the external engine, the project's own Lean language server, and that
  Lean version's server has no answer for the request (rename on Lean 4.3, for example). IDEiL
  says so once and leaves the feature off for the project; the rest works. IDEiL uses it
  when the project is on a different Lean version than IDEiL's own (4.35.0; the
  notification says so when the project opens), for a file longer than 10,000 lines, and when you
  chose it. See {ref "toolchains"}[Which Engine a Project Gets].

: A file's Lean worker `stopped with a fatal error`, or `crashed again`.

  The project's Lean server stopped checking that file, and the engine item says
  `external ✗ stopped […]`. `stopped with a fatal error`: usually one of its imports could not be
  built (the file's first error names it). Fix the import and build the project
  ({kbd}[Cmd-Shift-B]; {kbd}[F7] in the terminal; the engine restarts when the build finishes), or
  restart the engine with {kbd}[Cmd-R]. `crashed again after it was started again`: the worker
  crashes every time on this text (a stack overflow or a fault in the worker); an edit or
  {kbd}[Cmd-R] starts it again. Until then the file shows no goals and requests about it answer
  nothing at once.

: The project's {file}`lean-toolchain` is not read: `cannot resolve the toolchain of …`.

  IDEiL reads a project's control files ({file}`lean-toolchain`, the lakefile, elan's
  `settings.toml`)
  before you trusted the folder, so it reads only regular files of at most 4 KiB (64 KiB for elan's
  settings). A file that is a symbolic link, a FIFO or a device, or a larger one, is not read, and
  the message says why: "cannot resolve the toolchain of /x: /x/lean-toolchain is a symbolic link".
  Replace the link with a copy of the file it points to.

: A file says `toolchain v4.x is not installed`.

  The project names a toolchain elan does not have. IDEiL does not install toolchains; until you
  install it (`elan toolchain install v4.x`, the message gives the command) the file is checked by
  IDEiL's own Lean outside the project, so the project's imports are not found
  ({ref "toolchains"}[Which Engine a Project Gets]).

: The status bar says `engine: - (no toolchain)` (with the bar hidden, the file's tab shows no check
mark).

  The project has no {file}`lean-toolchain` file and elan names no toolchain for its folder (no
  default), or one that is not installed. IDEiL then starts nothing there, as `lake build` in a
  terminal would fail too. Add a {file}`lean-toolchain` file, or set elan's default toolchain in a
  terminal (`elan default leanprover/lean4:v4.35.0`), or install the toolchain it names.

: The engine shows `○` and nothing happens.

  The engine's process does not answer. On macOS this is usually a system prompt asking whether
  IDEiL may read a folder (Documents, Desktop, an external disk): answer it, and the engine goes on.
  Otherwise {kbd}[Cmd-R] starts a new one.

: An `#eval` never finishes, or the machine runs out of memory.

  {kbd}[Cmd-R] ends it: with the supervised engine the worker process is replaced, and the editor
  keeps your text. The worker is also replaced on its own when it grows too large while idle.

: Elan is missing, or Lean 4.35.0 is not installed.

  The app says so and quits. Install elan from its
  [instructions](https://github.com/leanprover/elan), then
  `elan toolchain install leanprover/lean4:v4.35.0`.

# Blueprints
%%%
tag := "trouble-blueprint"
%%%

: {cmd}[Blueprint: Open] says `No Verso blueprint in this workspace`.

  IDEiL looks for a `BlueprintMain.lean` or `VbpMain.lean`, or VersoBlueprint in the project's
  dependencies; a `blueprint/` folder alone is not a Verso blueprint. A project without one gets a
  site generated from its build ({ref "blueprint-generated-site"}[A Site for Any Project]), also
  when its `blueprint/` folder is a LaTeX (leanblueprint) blueprint, which IDEiL does not build.
  The build itself is `lake exe vbp build`; run it in the Terminal
  panel to see whether the project builds its blueprint.

: The blueprint build fails.

  The Build tab has VersoBlueprint's output; a `file:line:col` there is a link. After you fixed it,
  {cmd}[Blueprint: Rebuild (force)] builds even when IDEiL thinks the site is fresh.

: A node's Lean link, or Reveal in Blueprint, does not find the declaration.

  The links need a VersoBlueprint that writes them into the pages; without them, Reveal falls back
  to the site's manifest. A declaration added since the last build is found once the blueprint has
  been rebuilt.

# The App
%%%
tag := "trouble-app"
%%%

: macOS says the app cannot be opened.

  The app is signed ad hoc and not notarised. On recent macOS versions click *Open Anyway*
  in *System Settings ▸ Privacy & Security* after the first attempt; on older ones open it
  once with a right click and {menu}[Open] ({ref "install"}[Install the App]).

: A key does nothing.

  macOS keeps some keys for itself: {kbd}[Cmd-Space] (Spotlight), {kbd}[Ctrl-Space] when it switches
  input sources, {kbd}[Ctrl-Left] and {kbd}[Ctrl-Right] (Mission Control's spaces), {kbd}[Cmd-H]
  (Hide). Turn the system shortcut off in System Settings, or use the command from the palette or
  the menus. In the editor, {kbd}[Cmd-Left] and {kbd}[Cmd-Right] always go to the start and end of
  the line, as in every Mac text field.

: Where are the app's error messages?

  Started from a shell, the app writes them to the shell. For a Finder launch, start it with
  `open --env IDEIL_GUI_STDERR=log -a IDEiL`: it then writes them to `ideil-gui-stderr-<pid>.log`
  in `$TMPDIR`, your own private temporary folder (removed when empty), never in a shared folder;
  the file is always a new one (`ideil-gui-stderr-<pid>-<n>.log` when the name is taken). The app
  removes its other files in
  `$TMPDIR` when it exits, and those of an app that was killed a day later.

: I want to start from a clean slate.

  Quit IDEiL and delete the files under `~/.config/ideil/` that you want to reset (see
  {ref "config-dir"}[Files IDEiL Keeps]); IDEiL starts with its defaults for each one it does not
  find.

# The Terminal Editor
%%%
tag := "trouble-tui"
%%%

: Colours look wrong.

  IDEiL picks the colour depth from `COLORTERM` and `TERM`. If your terminal supports 24-bit colour
  but does not say so, set `IDEIL_COLORS=24`; over SSH, make sure `TERM` is passed on.

: Some keys do not work.

  Many terminals send the same bytes for different keys ({kbd}[Ctrl-Shift-P] as {kbd}[Ctrl-P],
  {kbd}[Ctrl-J] as {kbd}[Enter]). That is why the terminal editor has its own keys for some
  commands, such as {kbd}[F1] for the palette; the {ref "key-reference"}[Key Reference] lists them.
  {kbd}[Alt] keys need the terminal to send {kbd}[Option] as {kbd}[Alt] (Meta); in Terminal.app
  that is a profile setting.

: Copy does not reach the system clipboard.

  The terminal must accept the OSC 52 escape sequence; some need it turned on (in tmux:
  `set -g set-clipboard on`).

: I cannot select text with the mouse.

  IDEiL takes the mouse. Hold your terminal's override key while you drag (often {kbd}[Option] or
  {kbd}[Shift]), or start with `IDEIL_NO_MOUSE=1`.

# Math
%%%
tag := "trouble-math"
%%%

: A formula is shown as TeX.

  The source is shown while the cursor or the selection is in it, and when the formula has an
  error (hover over it for KaTeX's message). Check also that the formula is somewhere math is
  recognised ({ref "math-syntax"}[Where Math Is Recognised]): not in code, and in Verso text only
  as `` $`…` ``. {cmd}[Lean: Toggle Math Preview] turns the preview on if it was off.
