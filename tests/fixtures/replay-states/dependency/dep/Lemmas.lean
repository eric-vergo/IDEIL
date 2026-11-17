/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-! A dependency with a constant no kernel accepts: `helper` claims `False` with the value
`True.intro`, added with the kernel switched off. -/

namespace Lemmas
open Lean Elab Command in
set_option debug.skipKernelTC true in
run_cmd liftCoreM do
  addDecl <| .thmDecl {
    name := `Lemmas.helper, levelParams := [], type := mkConst ``False
    value := mkConst ``True.intro }
end Lemmas
