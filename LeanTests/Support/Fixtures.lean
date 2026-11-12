/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import Ideil.UI.App

/-! Round 6 B4: the GUI state most stub tests start from (the review counted the
`withBar none (some "on")).withChrome (some "on")` tail 24 times). Built in the order the copies
built it: the docs, size and `isGui` first, then the tree and the sidebar, the theme, the command
bar and the chrome, `ensureVisible`. Files with an extra step in the middle (an engine label set
before the theme, a mutated tree after it) keep their own builder. -/

namespace LeanTests.Support

open Ideil.Core Ideil.Term Ideil.UI

/-- The GUI state on `docs` (140×40 by default, tree rooted at `/w`, sidebar, command bar and
chrome on). -/
def guiDocs (docs : Array EditorDoc) (cols := 140) (rows := 40)
  (tree : FileTree := FileTree.ofRoot "/w" "/") :
    State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree, prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

/-- `guiDocs` on one document `path` with `text`. -/
def guiDoc (path : System.FilePath) (text : String) (cols := 140) (rows := 40) : State :=
  guiDocs #[{ doc := { path }, buf := Buffer.ofString text }] cols rows

end LeanTests.Support
