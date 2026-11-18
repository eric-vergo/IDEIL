/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Getting Started" =>
%%%
tag := "getting-started"
htmlSplit := .never
%%%

This chapter takes you from nothing to editing a Lean project: what IDEiL needs, how to install
it, how to open a project, and the keys to learn first.

# What You Need
%%%
tag := "requirements"
%%%

: Lean through elan

  IDEiL does not bring its own Lean. It uses the toolchains that
  [elan](https://github.com/leanprover/elan) manages in `~/.elan`, exactly as `lake` on the command
  line does, so each project gets the Lean version its {file}`lean-toolchain` file names. IDEiL
  itself
  runs on Lean 4.35.0; install it once with `elan toolchain install leanprover/lean4:v4.35.0`. If
  elan is missing, the app says so and quits.

: A Mac with Apple silicon, for the app

  IDEiL.app is built for macOS 26 or later on Apple silicon. The terminal editor runs wherever
  Lean does.

# Install the App
%%%
tag := "install"
%%%

The app comes as a disk image, `IDEiL-<version>-arm64.dmg`. Open it and drag *IDEiL.app* onto the
Applications folder beside it.

The app is signed ad hoc (with no developer identity) and is not notarised by Apple, so macOS
does not open a downloaded copy the first time you double-click it. On recent macOS versions it
says it cannot verify the app: close that message, open
*System Settings ▸ Privacy & Security*, scroll to the message about IDEiL near the bottom and click
*Open Anyway*, then confirm. On older macOS versions, open the app with a right click (or a
Control-click) and {menu}[Open] instead, and confirm. macOS remembers the choice; a copy you built
on your own Mac opens directly.

To build the app yourself from a clone of the repository:

```
source scripts/env.sh
lake build
bash scripts/bundle-app.sh --dmg
```

`bundle-app.sh` writes `dist/IDEiL.app` (with this manual inside it) and, with `--dmg`, the disk
image next to it; `--install` copies the app to `/Applications`. Nothing is downloaded: the
blueprint generator the app ships is built by {file}`scripts/generator-build.sh` from checkouts
already
on the machine (the folders named in `IDEIL_GENERATOR_SOURCES`, colon-separated, then the
checkout's own package folders and the forks' clones beside it), and a package that is not there
stops the build with its name; `--no-generator` builds the app without the generator.

## The Disk Image's Window
%%%
tag := "install-dmg-window"
%%%

Opened, the disk image shows one window drawn as a blueprint drafting sheet in the app icon's
colours: *IDEiL.app* on the left and the *Applications* folder on the right, both as large icons
inside their corner brackets, with a gold arrow lettered DRAG TO INSTALL between them, the steps
in the NOTES block at the lower left and the version and architecture of this build in the title
block at the lower right. The window has no toolbar, sidebar or status bar. While the disk is
mounted it shows the app's icon on the desktop and in the Finder sidebar; eject it when the app is
copied, then open IDEiL from Applications.

The build makes this window without driving Finder and without opening the image:
{file}`scripts/dmg-build.sh` creates a blank image, attaches it under the build's own scratch folder
(nothing is mounted under `/Volumes`, so the desktop and the Finder sidebar never show it while it
is built), copies the app in, draws the picture for the build's version
(`ideil-art dmg`, which draws it in Lean),
writes the window's layout file ({file}`scripts/dmg-layout.py`), compresses the image and checks the
result as shipped, attached read-only under the same scratch folder. Next to the
image it writes `IDEiL-<version>-arm64.dmg.sha256`; `shasum -a 256 -c` on that file in the same
folder confirms a copy is the one built.

# Open a Project
%%%
tag := "open-project"
%%%

IDEiL starts on its *Welcome* tab: {menu}[Open Folder…], {menu}[Open File…] and {menu}[New File],
then your recent folders and files. Open the folder of a Lake project — the one that holds its
{file}`lakefile.lean` or `lakefile.toml`. You can also drop a folder or a `.lean` file on the app's
Dock
icon, or choose IDEiL under {menu}[Open With] in the Finder.

Open a Lean file from the Explorer, or with {kbd}[Cmd-P] by typing part of its name. IDEiL starts an
engine for it, and the file's diagnostics appear as Lean checks it. A project whose dependencies
have never been built cannot be checked yet: IDEiL says so, and {menu}[Lean ▸ Build Project]
({kbd}[Cmd-Shift-B]) runs `lake build` with its output in the *Build* panel. For a project that uses
Mathlib, run `lake exe cache get` in the project once first (in the *Terminal* panel,
{menu}[Terminal ▸ Toggle Terminal], if you like), so that you download Mathlib's build instead of
compiling it.

Move the cursor into a proof and the infoview shows the goals there; hover over a name for its
type and docstring; {kbd}[F12] goes to its definition.

# The First Keys
%%%
tag := "first-keys"
%%%

These are enough for a first day. Every command is in the command palette, so the one key to
remember is the first.

: {kbd}[Cmd-Shift-P] or {kbd}[F1]

  The command palette: every command by name, with its key.

: {kbd}[Cmd-P]

  Go to a file of the folder by name.

: {kbd}[Cmd-Shift-O]

  Go to a declaration of the current file.

: {kbd}[F12]

  Go to the definition of the name at the cursor; {menu}[Go ▸ Back] returns.

: {kbd}[Cmd-K Cmd-I]

  Show the hover (type and docstring) of the name at the cursor ({kbd}[F4] in the terminal).

: {kbd}[Ctrl-Space]

  Completion.

: {kbd}[Cmd-.]

  Quick fixes: Lean's code actions at the cursor, such as "Try this" suggestions.

: {kbd}[Cmd-Shift-Enter]

  Show or hide the infoview.

: {kbd}[Cmd-Shift-B]

  Build the project with Lake.

: {kbd}[Cmd-R]

  Restart the engine (after you rebuilt a dependency, for instance).

: {kbd}[Cmd-F] and {kbd}[Cmd-Shift-F]

  Find in the file; find and replace in all files.

To type Unicode, use the backslash abbreviations you know from other Lean editors: `\to` becomes
`→`, `\a` becomes `α`, `\N` becomes `ℕ`. {menu}[Help ▸ Key Reference] lists every key.

# The Terminal Editor
%%%
tag := "terminal-editor"
%%%

The terminal editor is the `ideil` program. Build it with `lake build` in the repository and run
it on a folder, a file, or both:

```
.lake/build/bin/ideil ~/src/my-project
.lake/build/bin/ideil ~/src/my-project/MyProject/Basic.lean
```

This `ideil` is the test build, which the test suites drive through test hooks (environment
variables, {ref "scripted-runs"}[Testing and Scripted Runs]); the terminal editor that
`bundle-app.sh` writes beside the app (`dist/ideil`, from `lake build ideil-product`) is the
product build, which honours none of them. That copy has no engine worker beside it (the worker,
`ideil-engine`, is inside `IDEiL.app`), so it does not run the supervised engine: it checks files
with the embedded engine, inside its own process, and says so on the message line when it
starts (`Supervised engine unavailable (ideil-engine (the engine worker) not found beside this
program): using the embedded engine.`, followed by what differs: one file is checked at a time, so
a hidden tab is checked again when it is shown; the Scratchpad runs no `#eval`; a crash in a file's
code ends the editor). The `ideil` in `.lake/build/bin` has the worker beside it and runs the
supervised engine. Either has the same commands, menus and panes as the app, with {kbd}[Ctrl] for
{kbd}[Cmd]. The `≡`
button at the top left opens the menus; the mouse works in terminals that report it. Web pages —
a blueprint, this manual — open in a small viewer window when you are at the Mac, and in your
browser otherwise. `--engine supervised|embedded|external` picks the engine;
{ref "tui"}[The Terminal Editor] lists the other options.

# Where to Go Next
%%%
tag := "next-steps"
%%%

The rest of this guide covers each part of IDEiL in turn. If you want to know how IDEiL works
inside, or to reuse one of its parts in your own program, read the
{ref "architecture"}[Architecture] part.
