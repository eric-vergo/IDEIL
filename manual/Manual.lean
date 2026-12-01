/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Manual.Guide
import Manual.Architecture
import Manual.Api
import Manual.ProvedProperties
import Manual.ProvedPictures
import Manual.NonLean
import Manual.ThisBuild
import Manual.Licences
import PILeanVersoManual

open Verso.Genre Manual
open IdeilManual
open PILeanVerso.Manual

#doc (Manual) "The IDEiL Manual" =>
%%%
shortTitle := "IDEiL"
tag := "ideil-manual"
%%%

:::hero
![The IDEiL logo: a gold turnstile on a teal tile](-verso-data/ideil-logo.png)

*IDEiL*

An IDE for Lean, written in Lean.

A desktop app and a terminal editor for Lean 4 projects, built from one Lean code base.
:::

*Lean books that come with IDEiL:* [The Lean Language Reference](../reference/) ·
[everything IDEiL bundles](../). These links work where IDEiL serves the books beside this
manual, in the app's {menu}[Help ▸ Documentation]; more Lean books and games are in
{menu}[Help ▸ Library].

IDEiL is an editor for Lean 4 whose every layer — the text buffer, the lexers, the terminal
renderer, the Lean engines, the project services, the user interface and the desktop shell — is
itself written in Lean. It edits Lean files with live elaboration, goals in the infoview, hovers,
completion, go to definition and code actions; it builds Verso blueprints and shows them beside
the code; and it runs both as a native macOS app and in any terminal.

This manual describes IDEiL for the people who use it and for the people who want to build on it.
Many of its modules were written from scratch and are meant to be reusable on their own: a pure text
buffer and editing core, a Lean-written terminal layer, a client for Lean's language server, an
in-process static site server. The reference parts document them module by module.

:::cards
*{ref "user-guide"}[User Guide]* How to install IDEiL, open a project, edit Lean with the
infoview beside you, and work with blueprints, in the app or in the terminal.

*{ref "architecture"}[Architecture]* How IDEiL is put together: the layers, the pure reducer at
the centre of the UI, the engines that talk to Lean, the shells around it.

*{ref "api-reference"}[API Reference]* Every module's public declarations with their
docstrings, generated from the source, for reuse in other programs.

*{ref "non-lean-surface"}[Non-Lean Surface]* The few files that are not Lean — the C and
Objective-C shims, the scripts — what each does and why it is not Lean.
:::

*How to read this manual.* The *User Guide* is written for someone who has used an editor for Lean
before (VS Code with the Lean 4 extension, say) and wants to get going with IDEiL; start with
{ref "overview"}[IDEiL at a Glance] and {ref "getting-started"}[Getting Started]. The
*Architecture* part is for readers who want to change IDEiL or reuse a part of it; it explains the
design, and the *API Reference* holds the details.

Keys are written as they are on a Mac, with the key caps the app shows in its menus:
{kbd}[Cmd-Shift-P] opens the command palette, {kbd}[Cmd-K Cmd-I] is a chord of two keys. In the
terminal editor, {kbd}[Ctrl] takes the place of {kbd}[Cmd]. A menu item is written
{menu}[Help ▸ Documentation], and a command as the command palette lists it,
{cmd}[Help: Documentation]; every menu item is also a palette command.

:::callout "tip"
This manual is built into IDEiL itself: {menu}[Help ▸ Documentation] opens it in a tab beside
your code, with no network needed. Its search box (at the top of every page) finds pages and
declarations by name.
:::

{include 1 Manual.Guide}

{include 1 Manual.Architecture}

{include 1 Manual.Api}

{include 1 Manual.ProvedProperties}

{include 1 Manual.ProvedPictures}

{include 1 Manual.NonLean}

{figure_list}

{include 1 Manual.ThisBuild}

{include 1 Manual.Licences}
