/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThHeader

/-!
# The theme designer's fixes from its review and QA pass

Run from `LeanTests/Gui.lean`'s `main` (and alone with `IDEIL_THFIX_ONLY=1`):

1. undo: a pin, and a link to a value of the same colour, are undo steps of their own (`z` takes
   back the pin only, `z` again the edit before it, `Z` brings both back);
-/

namespace ThFixes

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)
open ThDesigner (ted)
open ThPair (go designer k recipeOf)

/-! ## Undo of a pin and a link -/

/-- `i` on one row, `p` on the next: `z` undoes the pin only, `z` again the italic, `Z` twice
brings both back; a link to a value of the same colour is an undo step too. -/
def undoChecks (ck : Check) : IO Unit := do
  let s := go (designer .ideilDark) [k '3']
  let kw := s.selectedSlot
  let s1 := go s [k 'i']
  let s2 := go s1 [.key .down]
  let other := s2.selectedSlot
  let s3 := go s2 [k 'p']
  let italic (s : State) := (s.themeSpec.get kw).italic
  let pinned (s : State) := (recipeOf s).isPinned other
  let z1 := go s3 [k 'z']
  let z2 := go z1 [k 'z']
  let r1 := go z2 [k 'Z']
  let r2 := go r1 [k 'Z']
  ck "undo: i, then p on another row; z takes back the pin only, z again the italic"
    (kw != other && italic s3 && pinned s3 && italic z1 && !pinned z1 && !italic z2 &&
      !pinned z2)
    s!"{kw.key}/{other.key}: s3 {italic s3}/{pinned s3} z1 {italic z1}/{pinned z1} \
      z2 {italic z2}/{pinned z2}"
  ck "undo: Z twice brings the italic and the pin back"
    (italic r1 && !pinned r1 && italic r2 && pinned r2)
    s!"r1 {italic r1}/{pinned r1} r2 {italic r2}/{pinned r2}"
  -- token.interp follows token.keyword by its rule: a link to it changes no colour
  let t := go (s.select (.slot .tokInterp .fg)) []
  let t1 := go t [k 'l']
  let linked (s : State) := (recipeOf s).linkOf? .tokInterp == some .tokKeyword
  let t2 := go t1 [k 'z']
  ck "undo: a link that changes no colour is an undo step; z takes it back"
    (linked t1 && t1.themeSpec.styles == t.themeSpec.styles && !linked t2 &&
      (ted t1).undo.size == (ted t).undo.size + 1)
    s!"linked {linked t1} → {linked t2}, undo {(ted t).undo.size} → {(ted t1).undo.size}"

/-- Every check of this module that needs no timing. -/
def run (ck : Check) : IO Unit := do
  undoChecks ck

end ThFixes
