/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App

/-!
# GUI state fixtures for tests

The GUI state most stub tests start from. Built in a fixed order: the docs, size and `isGui`
first, then the tree and the sidebar, the theme, the command bar and the chrome, `ensureVisible`.
Files that need an extra step in the middle (an engine label set before the theme, a mutated tree
after it) keep their own builder.
-/

namespace LeanTests.Support

open Ideil.Core Ideil.Term Ideil.UI

/-- The GUI state on `docs` (140×40 by default, tree rooted at `/w`, sidebar, command bar and
chrome on). -/
def guiDocs (docs : Array EditorDoc) (cols := 140) (rows := 40)
  (tree : FileTree := FileTree.ofRoot "/w" "/") :
    State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree, prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- `guiDocs` on one document `path` with `text`. -/
def guiDoc (path : System.FilePath) (text : String) (cols := 140) (rows := 40) : State :=
  guiDocs #[{ doc := { path }, buf := Buffer.ofString text }] cols rows

/-- Whether every tile of the composed layout `p` lies inside its card (none was cut) and the
editor card has a height. -/
def tilesFit (p : PxLayout) : Bool :=
  let inside (t : PxTile) : Bool :=
    let r := p.tileRect t
    let card := if t.name.startsWith "panel" then p.panel else p.editor
    r.y + r.h ≤ card.y + card.h
  !p.overflow && p.tiles.all inside && p.editor.h > 0

end LeanTests.Support
