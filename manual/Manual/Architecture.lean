/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Manual.Architecture.Overview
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
import Manual.Architecture.Ui
import Manual.Architecture.UiState
import Manual.Architecture.UiReducer
import Manual.Architecture.UiEditing
import Manual.Architecture.UiWorkspace
import Manual.Architecture.UiViews
import Manual.Architecture.UiChrome
import Manual.Architecture.UiThemes
import Manual.Architecture.UiMath
import Manual.Architecture.UiShell
import Manual.Architecture.Gui
import Manual.Architecture.GuiRender
import Manual.Architecture.GuiWeb
import Manual.Architecture.GuiTesting
import Manual.Architecture.Testing
import Manual.Architecture.Docs

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Architecture" =>
%%%
tag := "architecture"
%%%

This part explains how IDEiL is built, for readers who want to understand it, change it, or reuse a
part of it in their own program. Many of its modules were written from scratch to be usable on their
own — a pure text buffer and editing core, a regular-expression engine with a linear-time guarantee,
a Lean lexer that needs no Lean environment, a terminal emulator, a client for Lean's language
server, a supervised Lean worker, an in-process web server — and each chapter takes one subsystem:
what it is for, the ideas it rests on, its data types and their invariants, how to use it, its
limits and how it is tested. The {ref "api-reference"}[API Reference] then lists each module's
declarations.

:::cards
*{ref "arch-overview"}[The Overall Picture]* The programs and processes, the layers, the pure
reducer at the centre of the user interface, the threads, and where IO is allowed.

*{ref "arch-core"}[The Text Core]* The buffer, undo, files on disk and the shared helpers; and
{ref "arch-regex"}[regular expressions] without backtracking.

*{ref "arch-edit"}[Editing Operations]* Unicode abbreviations, indentation, comments, line moves,
bracket matching, the line diff.

*{ref "arch-lang"}[Languages and Lexers]* Incremental line scanners, the Lean lexer, declaration
heads, math in comments and Markdown, TeX as Unicode.

*{ref "arch-term"}[The Terminal Layer]* The screen model and its GUI layers, output, input
decoding, the terminal emulator.

*{ref "arch-rt"}[The Runtime Layer]* Files, processes, ptys and sockets over small C shims, and an
interpreter for Lean's IR.

*{ref "arch-engine"}[The Engines]* One interface, three engines: in process, in a supervised
worker, and Lean's own server.

*{ref "arch-kernel"}[Kernel Checks]* lean4lean as the kernel, and an independent re-check of a
file's declarations.

*{ref "arch-project"}[Project Services]* Workspaces and Lake, builds, search, git, settings files;
and {ref "arch-sites"}[blueprints, sites and the viewer].

*{ref "arch-ui"}[The User Interface]* The editor's state and events, the reducer and its commands,
the features, the cell views, the pixel chrome and hit testing, themes, the math preview, and the
shell loop with the engine bridge.

*{ref "arch-gui"}[The GUI Shell]* The macOS app's backend, threads and frame loop; rendering and
input; web tabs, menus and the math renderer; testing the GUI.

*{ref "arch-testing"}[The Test System]* The test layers, scripted GUI runs, the feature registry,
and the gates.

*{ref "arch-docs"}[The Manual and Its Checks]* What a page can refer to so that a rename fails the
build: excerpts of the code, checked paths, variables and C functions, and the ratchet.
:::

{include 1 Manual.Architecture.Overview}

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

{include 1 Manual.Architecture.Ui}

{include 1 Manual.Architecture.UiState}

{include 1 Manual.Architecture.UiReducer}

{include 1 Manual.Architecture.UiEditing}

{include 1 Manual.Architecture.UiWorkspace}

{include 1 Manual.Architecture.UiViews}

{include 1 Manual.Architecture.UiChrome}

{include 1 Manual.Architecture.UiThemes}

{include 1 Manual.Architecture.UiMath}

{include 1 Manual.Architecture.UiShell}

{include 1 Manual.Architecture.Gui}

{include 1 Manual.Architecture.GuiRender}

{include 1 Manual.Architecture.GuiWeb}

{include 1 Manual.Architecture.GuiTesting}

{include 1 Manual.Architecture.Testing}

{include 1 Manual.Architecture.Docs}
