/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App

/-!
# Reducer-driving helpers for tests

Helpers for driving the reducer from a test: `evs`, `cmd`, `hasJob`, `frame`, `keys`, `typed`,
`typeStr` and `withRecipe`; `shellDrive` drives the shared loop of the shell with its jobs. Test
files whose own copy differs keep it.
-/

namespace LeanTests.Support

open Ideil.Core Ideil.Term Ideil.UI

/-- The theme designer's recipe for the theme in use, as `AppJob.themeRecipe` answers it for a
theme that is not the theme file's (`ThemeSpec.designRecipe`), fed back through `update`: what the
shell's job runner does a moment after the designer opens. -/
def withRecipe (s : State) : State :=
  (update s (.app (.themeRecipe (ThemePreview.specHash s.themeSpec) s.themeSpec.designRecipe
    #[]))).1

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

/-- Applies `evs` through the shared loop of the shell (`App.applyEvents`, no hooks, the default
platform). Then it applies the answers of its jobs (`App.drainJobs`) until no job is left and no
answer came, or 10 s passed. The result is the shell, so a caller can read `Shell.quit`. -/
def shellDrive (sh : Shell) (evs : Array Event) : IO Shell := do
  let mut sh ← applyEvents {} {} sh evs
  let t0 ← IO.monoMsNow
  repeat
    let (sh', es) ← drainJobs sh
    sh ← applyEvents {} {} sh' es
    if (sh.jobs.isEmpty && es.isEmpty) || (← IO.monoMsNow) > t0 + 10000 then break
    IO.sleep 5
  return sh

end LeanTests.Support
