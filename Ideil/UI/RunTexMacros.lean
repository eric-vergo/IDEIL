/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.FileTree

/-!
# A project's TeX macros: the reducer side

A blueprint's formulas use the macros the project defines (a Verso blueprint's `tex_prelude`, a
leanblueprint folder's `\newcommand`s); the editor lays every formula out with them
(`State.texMacros`, handed to LeAnTeX by `TexMath.layout`), so a formula that uses them draws in
the editor, the Markdown preview, hovers and the infoview, as it does on the generated site. A
formula that still fails shows its source, marked as rejected, as before.

* `texMacrosKick` (an update hook, after the trust checks): with LeAnTeX drawing the formulas (the
  GUI), the workspace root's macros are asked for (`AppJob.readTexMacros root stamp`) when the root
  changes or its trust becomes known, and again after a save and when the window gains the focus,
  so that a macro file changed in IDEiL or elsewhere takes effect without a restart. One read runs
  at a time; one asked for meanwhile follows it.
* `texMacrosMsg` (`AppMsg.texMacrosRead`): the definitions replace the old ones; when they differ,
  the laid-out formulas are dropped (`texCache`) and the panes lay theirs out again (`mathGen`).
  An answer for another root is dropped; `none` (the files' stamp unchanged) keeps them.

A folder in restricted mode reads nothing (`texMacrosRoot` is empty for it, and the job itself
checks again): its formulas are laid out without the project's macros until it is trusted.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The root whose macros the state may ask for: the workspace root when LeAnTeX lays the formulas
out (`mathLeanOn`, the GUI) and the root is not in restricted mode as last checked (with trust off,
any root); `""` otherwise, also while the root's trust is not known yet. -/
def texMacrosRoot (s : State) : String :=
  let root := s.tree.root.toString
  if !s.mathLeanOn || root.isEmpty then "" else
  if !s.trust.enabled then root else
  match s.trust.root? with
  | some i => if i.path == root && i.restricted.isEmpty then root else ""
  | none => ""

/-- `s` with the formulas' macros `defs`: when they differ from the current ones, the formulas laid
out with those are dropped (`texCache`) and the panes and the hover lay theirs out again
(`mathGen`, `hoverFlow`). -/
def setTexMacros (s : State) (defs : Array (String × String)) : State :=
  if defs == s.texMacros.defs then s else
  { s with texMacros := { s.texMacros with defs }, texCache := {}, mathGen := s.mathGen + 1,
           hoverFlow := none }

/-- Ask for the macros of root `root` (`texMacros.root`): a read job, or, while one runs, a mark
that another follows it. -/
def askTexMacros (s : State) : State × Array Cmd :=
  let m := s.texMacros
  if m.root.isEmpty then (s, #[]) else
  if m.pending then ({ s with texMacros := { m with again := true } }, #[]) else
  ({ s with texMacros := { m with pending := true } }, #[.io (.readTexMacros m.root m.stamp)])

/-- The update hook: a new root (or a change of its trust) drops the old macros and asks for the
new root's; a save or the window gaining the focus asks again. -/
def texMacrosKick (s : State) (e : Event) (cmds : Array Cmd) : State × Array Cmd :=
  let key := s.texMacrosRoot
  if key != s.texMacros.root then
    let s := s.setTexMacros #[]
    { s with texMacros := { root := key } }.askTexMacros
  else if key.isEmpty then (s, #[])
  else if cmds.any (fun | .save | .saveAs .. | .saveAll => true | _ => false) ||
      e matches .focus true then
    s.askTexMacros
  else (s, #[])

/-- `AppMsg.texMacrosRead`: the root's definitions read with the files' stamp `stamp` (`none`:
unchanged since the stamp asked with); a read asked for meanwhile starts. An answer for another
root is dropped. -/
def texMacrosMsg (s : State) (root : String) (stamp : UInt64)
    (defs? : Option (Array (String × String))) : State × Array Cmd :=
  if root != s.texMacros.root then (s, #[]) else
  let again := s.texMacros.again
  let s := { s with texMacros := { s.texMacros with pending := false, again := false } }
  let s := match defs? with
    | some defs =>
      let s := s.setTexMacros defs
      { s with texMacros := { s.texMacros with stamp } }
    | none => s
  if again then s.askTexMacros else (s, #[])

end State

end Ideil.UI
