/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The GUI Shell" =>
%%%
tag := "arch-gui"
htmlSplit := .never
%%%

:::callout "note"
This chapter is a placeholder. It will be written together with the user-interface chapter, once
the view-model work it depends on has settled.
:::

It will cover `IdeilGui`: the backend interface and its two implementations (the raylib and AppKit
window, and the stub backend the tests run on), the frame loop over the shared shell loop, how a
`Screen` and its layers become pixels, the native menus, web views and their synchronisation,
input and pointer handling, live resize, scripted runs and their probes, and the native layer in
C and Objective-C ({ref "non-lean-surface"}[Non-Lean Surface] already documents those files).
