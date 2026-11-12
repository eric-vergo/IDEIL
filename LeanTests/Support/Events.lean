/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import Ideil.UI.App

/-! Round 6 B4: driving the reducer from a test. Each helper is the body that was copied into the
test files (the round-6 review counted 30 `evs`, 7 `cmd`, 10 `hasJob`, 7 `frame`, 4 `keys`,
4 `typed`, 2 `typeStr`); files whose copy differed keep their own. -/

namespace LeanTests.Support

open Ideil.Core Ideil.Term Ideil.UI

/-- Fold events through `update`, collecting the commands. -/
def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])

/-- Keys (no modifiers unless the key carries them) as events through `update`. -/
def keys (s : State) (ks : List Key) : State × Array Cmd := evs s (ks.map fun k => .key k {})

/-- Run a command as the app does (`.app (.command c)` through `update`). -/
def cmd (s : State) (c : Command) : State × Array Cmd := evs s [.app (.command c)]

/-- Type a string, one `.char` key event per character through `update`. -/
def typed (s : State) (t : String) : State :=
  t.toList.foldl (fun s c => (update s (.key (.char c))).1) s

/-- Type a string through `updateKey` (the key path only, no event dispatch). -/
def typeStr (s : State) (t : String) : State :=
  t.toList.foldl (fun s c => (updateKey s (.char c)).1) s

/-- Whether the commands include a background job matching `f`. -/
def hasJob (cs : Array Cmd) (f : AppJob → Bool) : Bool := cs.any fun | .io j => f j | _ => false

/-- `prepareFrame` then `render` at the state's size. -/
def frame (s : State) : Screen := render s.prepareFrame s.cols s.rows

end LeanTests.Support
