/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The diff scene

A diff tab of two versions of a file, with added, removed and changed lines.
-/

namespace Ideil.UI.Scene.Diff

open Ideil.Core Ideil.Term

/-- The older version. -/
def left : Array String :=
  #["def one : Nat := 1", "def two : Nat := 2", "-- old note", "def three : Nat := 3",
    "theorem t : one + two = three := rfl"]

/-- The newer version: a line changed, one removed, two added. -/
def right : Array String :=
  #["def one : Nat := 1", "def two : Nat := 1 + 1", "def three : Nat := 3",
    "def four : Nat := 4", "theorem t : one + two = three := rfl",
    "theorem u : two + two = four := rfl"]

/-- The diff scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let s := Build.atSize (Build.start #[Build.doc "Basic.lean" ""] (Build.isPx sz)) m sz
  let dd := DiffData.make "Basic.lean (HEAD)" "Basic.lean" left right
  Build.settle (s.modifyDoc fun d => { d with kind := .diff dd })

end Ideil.UI.Scene.Diff
