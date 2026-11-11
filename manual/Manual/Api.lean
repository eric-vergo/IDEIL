/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta
import Manual.Api.Ideil.Project.Serve

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "API Reference" =>
%%%
tag := "api-reference"
%%%

This part documents IDEiL's modules one page at a time: the module's own docstring, then each
public declaration with its signature and docstring, taken from the source when the manual is
built. Names in signatures link to their definitions, and hovering over them shows their types.

The pages follow the module hierarchy. A module is meant to be usable on its own when its
docstring says so; its imports are the modules it builds on.

{include 1 Manual.Api.Ideil.Project.Serve}
