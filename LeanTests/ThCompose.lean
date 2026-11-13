/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import LeanTests.R6B5aHit

/-!
# The theme designer's preview composed into the window

Run from `LeanTests/Gui.lean`'s `main` with `IDEIL_TH_ONLY=1` (the `th-provenance` stage of
`scripts/qa.sh`; `IDEIL_TH15_ONLY=1` runs these alone):

1. (**guard**) the frame the GUI shell draws (`IdeilGui.screenOf`) of every `R6B5aHit` scene but
   the theme designer's is the frame recorded in `tests/th/screen-digests.txt` before the
   designer's preview was composed into the window (`IDEIL_TH15_DIGEST_UPDATE=1` rewrites the
   file).
-/

namespace ThCompose

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check)

/-! ## The guard -/

/-- The digest file of the window frames. -/
def digestPath : System.FilePath := "tests/th/screen-digests.txt"

/-- A frame's digest in 16 hex digits (`Scene.frameDigest`: cells, cursor, decorations, images,
web views, ops, tiles, the cursor's point). -/
def hex (scr : Screen) : String :=
  let d := Nat.toDigits 16 (Scene.frameDigest scr).toNat
  String.ofList (List.replicate (16 - min 16 d.length) '0' ++ d)

/-- The recorded digests: `<scene> <digest>` per line. -/
def recorded : IO (Array (String × String)) := do
  let t ← try IO.FS.readFile digestPath catch _ => pure ""
  return ((t.splitOn "\n").filterMap fun l => match l.splitOn " " with
    | [n, d] => some (n, d)
    | _ => none).toArray

/-- The scenes whose window frame the designer's preview leaves as it was: every `R6B5aHit` scene
but the designer's own. -/
def guardScenes : Array (String × State) :=
  R6B5aHit.scenes.filter (·.1 != "theme-editor")

/-- The guard: the shell's frame of every scene without the designer equals the recorded one. -/
def runGuard (ck : Check) : IO Unit := do
  if (← IO.getEnv "IDEIL_TH15_DIGEST_UPDATE").isSome then
    let rows := R6B5aHit.scenes.map fun (n, s) => s!"{n} {hex (IdeilGui.screenOf s)}"
    IO.FS.createDirAll "tests/th"
    IO.FS.writeFile digestPath ("\n".intercalate rows.toList ++ "\n")
    IO.println s!"TH15: wrote {digestPath} ({rows.size} scenes)"
    return
  let gold ← recorded
  let differ := guardScenes.filterMap fun (n, s) =>
    let d := hex (IdeilGui.screenOf s)
    if (gold.find? (·.1 == n)).map (·.2) == some d then none else some n
  ck "TH15: the window frame of every scene without the designer is the recorded one (guard)"
    (gold.size == R6B5aHit.scenes.size && differ.isEmpty) s!"{differ} ({gold.size} recorded)"

/-- Every check of this module (`IDEIL_TH_ONLY=1`, `IDEIL_TH15_ONLY=1`). -/
def runAll (ck : Check) : IO Unit := do
  runGuard ck

end ThCompose
