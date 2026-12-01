/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.FileTree

/-!
# The TeX macros of a project: the reducer side

The formulas of a blueprint use the macros that the project defines. These are the `tex_prelude` of
a Verso blueprint, or the `\newcommand`s of a leanblueprint folder. The editor lays out each formula
with them (`State.texMacros`, given to LeAnTeX by `TexMath.layout`). Thus a formula that uses them
draws in the editor, the Markdown preview, hovers and the infoview, as it does on the generated
site. A formula that still fails shows its source, marked as rejected.

* `texMacrosKick` (an update hook, after the trust checks): when LeAnTeX draws the formulas (the
  GUI), IDEiL asks for the macros of the workspace root (`AppJob.readTexMacros root stamp`). It asks
  when the root changes or its trust becomes known, and again after a save and when the window gets
  the focus. Thus a macro file changed in IDEiL or elsewhere takes effect without a restart. One
  read runs at a time. A read asked for during that read follows it.
* `texMacrosMsg` (`AppMsg.texMacrosRead`): the definitions replace the old ones. When they are
  different, the laid-out formulas are removed (`texCache`), and the panes lay out their formulas
  again (`mathGen`). An answer for another root is removed. `none` (the stamp of the files did not
  change) keeps the definitions.

A folder in restricted mode reads nothing (`texMacrosRoot` is empty for it, and the job itself
checks again). Its formulas are laid out without the macros of the project until it is trusted.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The root whose macros the state can ask for. This is the workspace root when LeAnTeX lays out
the formulas (`mathLeanOn`, the GUI). Also, the root was not in restricted mode at the last check
(with trust off, any root). Otherwise, the value is `""`, also when the trust of the root is not
known yet. -/
def texMacrosRoot (s : State) : String :=
  let root := s.tree.root.toString
  if !s.mathLeanOn || root.isEmpty then "" else
  if !s.trust.enabled then root else
  match s.trust.root? with
  | some i => if i.path == root && i.restricted.isEmpty then root else ""
  | none => ""

/-- `s` with the macros `defs` of the formulas. When they are different from the current ones, the
formulas laid out with those are removed (`texCache`). Then the panes and the hover lay out their
formulas again (`mathGen`, `hoverFlow`). -/
def setTexMacros (s : State) (defs : Array (String × String)) : State :=
  if defs == s.texMacros.defs then s else
  { s with texMacros := { s.texMacros with defs }, texCache := {}, mathGen := s.mathGen + 1,
           hoverFlow := none }

/-- Asks for the macros of root `root` (`texMacros.root`). This is a read job, or, when a read runs,
a mark that another read follows it. -/
def askTexMacros (s : State) : State × Array Cmd :=
  let m := s.texMacros
  if m.root.isEmpty then (s, #[]) else
  if m.pending then ({ s with texMacros := { m with again := true } }, #[]) else
  ({ s with texMacros := { m with pending := true } }, #[.io (.readTexMacros m.root m.stamp)])

/-- The update hook. A new root (or a change of its trust) removes the old macros, and asks for the
macros of the new root. A save, or the window when it gets the focus, asks again. -/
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

/-- `AppMsg.texMacrosRead`: the definitions of the root, read with the stamp `stamp` of the files
(`none` means no change after the stamp with which IDEiL asked). A read asked for in the meantime
starts. An answer for another root is removed. -/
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
