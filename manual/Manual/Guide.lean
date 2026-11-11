/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta
import Manual.Guide.Overview
import Manual.Guide.GettingStarted

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "User Guide" =>
%%%
tag := "user-guide"
%%%

This part is about using IDEiL: the window and its parts, editing Lean, the infoview, building a
project, blueprints, themes and settings, the keys, and the terminal editor. It assumes you know
Lean 4 and have used an editor for it before; it does not assume you know how IDEiL works
inside.

:::cards
*{ref "overview"}[IDEiL at a Glance]* The two editors, the parts of the window, and the
engines that run Lean for you.

*{ref "getting-started"}[Getting Started]* Install the app or build it from source, open your
first project, and learn the dozen keys that matter on day one.
:::

{include 1 Manual.Guide.Overview}

{include 1 Manual.Guide.GettingStarted}
