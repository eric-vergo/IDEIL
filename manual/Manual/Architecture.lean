/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta
import Manual.Architecture.Core
import Manual.Architecture.Regex
import Manual.Architecture.Edit
import Manual.Architecture.Lang
import Manual.Architecture.Term
import Manual.Architecture.Rt
import Manual.Architecture.Engine
import Manual.Architecture.Kernel
import Manual.Architecture.Project
import Manual.Architecture.Sites

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Architecture" =>
%%%
tag := "architecture"
%%%

This part explains how IDEiL is built, for readers who want to change it or reuse a part of it in
their own program. Each chapter takes one subsystem: what it is for, the ideas it rests on, the
modules that make it up, and how to use them on their own. The {ref "api-reference"}[API
Reference] then lists each module's declarations.

# The Layers
%%%
tag := "architecture-layers"
%%%

IDEiL is a stack of Lean libraries in one Lake package. Each layer uses only the layers above it
in this list:

: `Ideil.Core`, `Ideil.Edit`

  The text buffer (lines of Unicode text with a cursor, total operations, no IO), editing
  operations, Unicode abbreviations.

: `Ideil.Lang`

  Lexers for Lean, Markdown and other languages, incremental per line, and the scanner for math
  in comments and docstrings.

: `Ideil.Term`

  The terminal layer: cells and their display width, the `Screen` a frame is drawn into, ANSI
  output, key and mouse input decoding.

: `Ideil.Rt`

  IDEiL's own runtime calls — files, processes, pseudo-terminals, sockets, clocks — over a few
  small C shims, plus a Lean IR interpreter (the embedded engine's `#eval`).

: `Ideil.Engine`, `Ideil.Kernel`

  The engines that run Lean (embedded, supervised and external) behind one interface, and the
  kernel and checker routes used to verify a file.

: `Ideil.Project`

  Everything about the folder: Lake workspaces and builds, search, git, sessions, configuration,
  themes, the blueprint and its in-process web server.

: `Ideil.UI`

  The editor itself: the `State`, the pure reducer
  `update : State → Event → State × Array Cmd`, commands and key maps, and the drawing of every
  surface into cells and pixel operations.

: `IdeilGui`

  The macOS shell over raylib and AppKit.

# One Rule at the Centre
%%%
tag := "architecture-reducer"
%%%

The user interface never performs effects. A key press, a mouse event or an engine's answer is
an `Event`; `update` turns the current `State` and that event into the next state and a list of
`Cmd` values — open this file, ask the engine for a hover, start a build, serve a site — which a
thin *shell* carries out and answers with further events. The terminal and the macOS app are two
such shells around the same reducer. This is why the editor's behaviour can be tested without a
screen: the test suites feed events to `update` and compare states, cells and pixel operations.

:::callout "note"
This part grows chapter by chapter, one per subsystem: the core buffer and editing, the lexers
and the math scanner, the terminal layer, the runtime, the engines and their protocol, the project
services, the UI's state and view models, the pixel chrome, the GUI shell, the native layer, and
the test system.
:::

{include 1 Manual.Architecture.Core}

{include 1 Manual.Architecture.Regex}

{include 1 Manual.Architecture.Edit}

{include 1 Manual.Architecture.Lang}

{include 1 Manual.Architecture.Term}

{include 1 Manual.Architecture.Rt}

{include 1 Manual.Architecture.Engine}

{include 1 Manual.Architecture.Kernel}

{include 1 Manual.Architecture.Project}

{include 1 Manual.Architecture.Sites}
