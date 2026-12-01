/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "IDEiL at a Glance" =>
%%%
tag := "overview"
htmlSplit := .never
%%%

IDEiL is one program with two faces. *IDEiL.app* is a native macOS application: a window with
tabs, a file tree, the infoview, a panel for problems, builds and a terminal, web tabs for
blueprints and documentation, and a menu bar. *`ideil`* is the same editor in a terminal: the same
commands, keys and panes, drawn with characters, so it works over SSH and in any terminal
emulator. Both run the same Lean code for everything except drawing and input.

# The Window
%%%
tag := "overview-window"
%%%

From left to right, an IDEiL window holds:

: The side bar

  The *Explorer* (the folder's files) with an *Outline* of the active file below it. The
  activity bar at its edge switches to *Search*, *Source Control* and *Blueprint*, and opens the
  *Documentation*.
  {kbd}[Cmd-B] shows or hides the side bar.

: The editor groups

  One or two groups of tabs side by side ({kbd}[Cmd-\\] splits the editor). A tab holds a file, a
  diff, an image, a Markdown preview, the theme editor, or a web page such as a blueprint or this
  manual.

: The infoview

  The goals and messages at the cursor, updated as you move and type. {kbd}[Cmd-Shift-Enter]
  shows or hides it; it can be pinned to one position.

: The panel

  Below the editors: *Problems* (every diagnostic of the open files), *Build* (the output of
  `lake build` and of blueprint builds), *Terminal* (a shell), *Search* (find and replace in
  files), *References*, the Comparator *Audit*, the Lean *Scratchpad* and the project's
  *Sorries*.

At the top is the command bar with the file's path and the command palette. The status bar, with
the cursor position, the language, the engine's state and the diagnostics count, is hidden until
{menu}[View ▸ Status Bar] shows it; meanwhile each Lean tab shows its file's check state.
Everything in the window can be reached with the mouse, from the menus and from the
keyboard.

# Lean, Live
%%%
tag := "overview-engines"
%%%

IDEiL elaborates the file you are editing as you type and shows the results where you look:
errors and warnings underlined in the text and listed in the margin, the goal state in the
infoview, the type and docstring of a name on hover, completion, go to definition and find
references, rename, and Lean's code actions ({kbd}[Cmd-.]). The work is done by an *engine*, and
IDEiL has three:

: Supervised (the default)

  A worker process, `ideil-engine --serve`, that runs Lean's own elaborator. If it crashes or
  runs out of memory, IDEiL starts a new one and your editor keeps running.

: Embedded

  Lean's elaborator inside the editor process itself: the fastest start, at the cost of sharing
  the editor's memory.

: External

  The toolchain's `lean --server`, spoken to over the language server protocol, as other editors
  do. This works with any Lean version a project asks for.

Each project uses its own toolchain (its {file}`lean-toolchain` file, through elan), and IDEiL asks
Lake for the paths of a file's imports, so a project's dependencies, Mathlib included, work as
they do on the command line.

# Blueprints
%%%
tag := "overview-blueprints"
%%%

A *blueprint* is a mathematical document that tracks a formalisation: statements, proofs and
their dependency graph, linked to the Lean declarations that formalise them. IDEiL builds Verso
blueprints (`lake exe vbp build`), serves the result from inside the editor, and shows it in a
tab beside your code. From a declaration, {menu}[Blueprint ▸ Reveal in Blueprint] opens its node;
from a node, its Lean link opens the declaration. The blueprint is rebuilt when you ask, or every
time you save if you turn that on.

# What Is Inside
%%%
tag := "overview-inside"
%%%

Nearly all of IDEiL is Lean: the text buffer and editing, the lexers, the terminal renderer, the
runtime's file, process and network calls, the engine clients, the project services (Lake, git,
search, the blueprint server), the user interface and the GUI's drawing. A small set of C and
Objective-C files connect it to the operating system (raw terminal mode, a few system calls,
AppKit, WebKit and the raylib graphics library); each is under a hundred lines and listed, with
its reason, in the {ref "non-lean-surface"}[Non-Lean Surface] part. The user interface is a pure
function from the current state and an event to the next state and a list of effects, which is
what makes the whole editor testable without a screen; the {ref "architecture"}[Architecture]
part tells the story.
