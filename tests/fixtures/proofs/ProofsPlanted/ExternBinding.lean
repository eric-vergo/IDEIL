/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.CellRef

/-!
# C bindings to the runtime and outside the closed list

Planted for the proofs check's self-test: a binding to the runtime's `lean_st_ref_put` that takes
the cell's view, which a caller could write in place with it; a binding to the runtime's
`lean_dec_ref`; a binding to a symbol that no object built from `c/` defines; a binding to a
symbol of `c/` that is not on the closed list; and a binding on the closed list whose type is not
the one pinned. The check must refuse each.
-/

namespace ProofsPlanted.ExternBinding

open ProofsPlanted.Cell

/-- Writes the view object `t` in place. -/
@[extern "lean_st_ref_put"] opaque tickPut (t : @& Tick) (u : Tick) : BaseIO Unit

/-- Drops a reference count. -/
@[extern "lean_dec_ref"] opaque dropRef (b : @& ByteArray) : BaseIO Unit

/-- A symbol no object of `c/` defines. -/
@[extern "planted_absent_symbol"] opaque absent (n : UInt32) : IO UInt32

/-- The texture commands again, under a name the closed list does not hold. -/
@[extern "ideil_gui_tex_run"] opaque texAgain (cmds : @& ByteArray) : IO (Array UInt32)

/-- On the closed list, with a digest no declaration has. -/
@[extern "ideil_gui_tex_run"] opaque texPinned (cmds : @& ByteArray) : IO (Array UInt32)

end ProofsPlanted.ExternBinding
