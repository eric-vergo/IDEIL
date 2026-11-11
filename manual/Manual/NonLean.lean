/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Non-Lean Surface" =>
%%%
tag := "non-lean-surface"
%%%

IDEiL is written in Lean wherever Lean can do the job. What is left is small and kept small on
purpose: C and Objective-C shims where Lean has no binding to an operating-system interface (raw
terminal mode, a few system calls, AppKit menus and windows, WebKit views, the raylib graphics
library), shell and Python scripts for building, bundling and testing, and the JavaScript of the
test harness. Every C and Objective-C file stays under a hundred lines and is listed in the
project's ledger with the functions it defines and the reason it is not Lean; a gate in the test
suite fails when a file is missing from the ledger or grows past the limit.

:::callout "note"
This part will hold the ledger itself, generated from the project's purity record: one entry per
non-Lean file, with its purpose, why it is not Lean, its licence and its functions.
:::
