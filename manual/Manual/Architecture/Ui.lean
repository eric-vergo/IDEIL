/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The User Interface" =>
%%%
tag := "arch-ui"
htmlSplit := .never
%%%

:::callout "note"
This chapter is a placeholder. The user interface (`Ideil.UI`) is being reorganised around view
models, and its chapter will be written against the result.
:::

It will cover the editor's state (`State`, the documents and their per-tab caches), the reducer and
its command handlers, the command registry and the key maps, the shell loop the terminal and the
GUI share and the engine bridge, the views that draw cells and the pixel chrome that draws window
points, hit testing and named targets, sessions, themes and settings, and the editor's own
syntactic outlines. Until then, {ref "arch-overview-reducer"}[The Pure Reducer] describes the rule
it is built around, and the API Reference lists its modules' declarations.
