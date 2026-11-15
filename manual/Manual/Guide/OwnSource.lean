/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Reading IDEiL's Own Source" =>
%%%
tag := "own-source"
file := "Reading-IDEiLs-Own-Source"
htmlSplit := .never
%%%

IDEiL ships its own source code, and this manual is tied to it: every module and every public
declaration in the {ref "api-reference"}[API Reference] has a *source* link that opens the code it
documents, in the editor, at the right line. Reading how something works is three clicks away
from using it.

# From the Manual to the Code
%%%
tag := "own-source-links"
%%%

1. {menu}[Help ▸ Documentation] opens this manual in a tab ({ref "web-tabs"}[web tabs]).
2. The *API Reference* lists IDEiL's modules layer by layer, bottom first, each with a one-line
   summary; a module's page shows its docstring and then each public declaration with its
   signature, its docstring and, for a structure or an inductive type, its fields or
   constructors. Names in signatures and in the *Architecture* chapters link to their entries.
3. Above each declaration (and below each module's title) is its location, such as
   `Ideil/Core/Buffer.lean:23`. Click it: the file opens in an editor tab at that line, in the
   other editor group when the window is split.

The file opens *read-only*: it is the code this copy of IDEiL was built from, not a project of
yours, so it cannot be changed by accident: its tab shows a lock, whose hover says "Read-only:
IDEiL source", and the status bar, when it is shown, says `[read-only: IDEiL source]`. Copy from it,
search it ({kbd}[Cmd-F]) and follow its outline as in
any other tab. The Lean engine does not run on these tabs (as on every read-only tab), so they
show no goals or hovers.

Links open only when you click them: a page cannot open files by itself, and a link can only
open a Lean, C or Objective-C file of IDEiL's source, nothing else on your disk.

# Where the Source Comes From
%%%
tag := "own-source-where"
%%%

* In the app, from `IDEiL.app/Contents/Resources/src`: the Lean sources of the editor, the GUI
  shell and the programs, the build files and the C and Objective-C shims, a few megabytes. Its
  `MANIFEST` lists every file with its SHA-256 hash, and its first line is the app's
  {ref "this-build"}[build identity].
* Run from a checkout (a binary in `.lake/build/bin`), from that checkout.
* With {env}`IDEIL_SOURCE` set, from that directory; `IDEIL_SOURCE=off` turns the links off
  ({ref "environment"}[Environment Variables]).

In an ordinary web browser the locations are plain text (`Ideil/Core/Buffer.lean:23`), since a
browser cannot open IDEiL's editor.
