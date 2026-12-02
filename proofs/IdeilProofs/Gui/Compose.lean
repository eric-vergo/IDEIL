/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Compose
import IdeilProofs.Gui.Keys

/-!
# The input method's messages

These are properties of `IdeilGui.Compose.decode`. This function changes the words of one frame of
the native view's queue into editor events. Among the key and character words, the view
(`c/ideil_native_mark.m`) puts two kinds of messages of the input method, each with bit 31:

* a composition: the header `markWord n`, the `n` code points of the text, then the first code point
  of the selected part and its count of code points;
* `takenWord`: the input method took the key of the key word before it.

The packer is in C. Thus `markMsg` models it here, with the same words in the same order as the C
code. It is not proved that the C code calculates what `markMsg` states. This agreement is read from
the source, and the stub suite and `tests/gui/inline_ime_check.sh` test it.

## Main statements

* `IdeilProofs.Gui.Compose.decode_marked`: a composition decodes to its event, with the selected
  part cut to the text.
* `IdeilProofs.Gui.Compose.decode_taken`: a key word that the input method took decodes to nothing,
  except the key word of Alt-`.
-/

namespace IdeilProofs.Gui.Compose

open IdeilGui.Compose Ideil.Term
open IdeilProofs.Gui.Keys (keyWord)

/-- The words of one composition as `c/ideil_native_mark.m` packs them: the header with the count of
code points, the code points, then the first code point of the selected part and its count of code
points. -/
def markMsg (cps : List UInt32) (a l : UInt32) : Array UInt32 :=
  #[markWord cps.length] ++ cps.toArray ++ #[a, l]

/-- Take a composition of fewer than 2¹⁶ code points. It decodes to one `Event.compose`: the text of
its code points, with the selected part from `a` for `l` code points, both cut to the text. -/
theorem decode_marked (cps : List UInt32) (hn : cps.length < 2 ^ 16) (a l : UInt32) :
    IdeilGui.Compose.decode (markMsg cps a l) =
      #[.compose { text := String.ofList (cps.map fun c => Char.ofNat c.toNat),
                   start := min a.toNat cps.length,
                   len := min l.toNat (cps.length - min a.toNat cps.length) }] := by
  sorry

/-- Take a packed key with a code below 2¹⁶ (as in `IdeilProofs.Gui.Keys.decode_keyWord`), followed
by `takenWord`. The two words decode to nothing: the key does not reach the key map. The exception
is the grave key (96) with Alt, the terminal toggle, which `decode_keyWord` then gives. -/
theorem decode_taken (code : Nat) (hc : code < 65536) (shift ctrl alt super : Bool)
    (h : ¬(code = 96 ∧ alt = true)) :
    IdeilGui.Compose.decode #[keyWord code shift ctrl alt super, takenWord] = #[] := by
  sorry

-- The statements are not vacuous: a composition of two code points with its second selected, and
-- Return taken by the input method (evaluated).
#guard IdeilGui.Compose.decode (markMsg [0x304B, 0x306A] 1 1) ==
  #[.compose { text := "かな", start := 1, len := 1 }]
#guard IdeilGui.Compose.decode #[keyWord 257 false false false false, takenWord] == #[]

end IdeilProofs.Gui.Compose
