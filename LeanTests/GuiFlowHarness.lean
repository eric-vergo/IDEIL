/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.TrustPrompt
import LeanTests.PixelHitPath
import IdeilGui.Script
import IdeilGui.Loop
import IdeilGui.Probe
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Units

/-!
# The scripted GUI flows' harness

Run from `LeanTests/Gui.lean`'s `main`. The parts of `IdeilGui.Script` and the GUI shell that the
flows under `tests/gui/` lean on (`scripts/gui-flow-check.py` keeps the flows on them):

1. **A target with an offset**: `mouse drag @sash:sidebar by 56 0` parses to the target
   `sash:sidebar by 56 0` (`move @… by …` as well; a bad offset is an error), and the shell sends
   it to the named target's centre moved by that many points (`IdeilGui.targetOffset`,
   `resolveTargets`), so a drag that ends beside a target needs no window position.
2. **A `quit` step with a dialog open ends the run**: on the stub GUI shell, with the trust prompt
   up, an unsaved buffer and no recovery copies, the script's close is confirmed through the quit
   question and the loop ends; the confirmation is pressed again while the app still runs.
3. **Every clip of a frame ends**: the backend replays a frame's ops with a clip stack, so a clip
   left open cuts everything drawn after it (the side bar's tree left one open when nothing came
   after its rows: with the VS Code chrome off the tab strip, the status bar and every dialog were
   missing from the window and its shots). In every scene of `PixelHitPath.scenes`, with the chrome
   on and off, and with the quit question open, the frame's clips nest and all end, and the
   dialog's ops are in the frame.
4. **A stub step keeps its frame for the probes**: one `IdeilGui.step` on the stub backend leaves
   the presented state and screen where a script's `probe` and `expect` steps read them
   (`IdeilGui.Probe.record`, under `Probe.wanted`), so the stub suite's probe checks and its
   `@text:` targets see a frame; a unit that throws is one failed check
   (`LeanTests.Support.guardUnit`) and the run goes on.
-/

namespace GuiFlowHarness

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs)

/-- Part 1: offsets from a named target. -/
def offsets (check : Check) : IO Unit := do
  let one (l : String) : Option Script.Step := match Script.parseLine l with
    | .ok s => s
    | .error _ => none
  let tgt (st : Option Script.Step) : String := match st with
    | some (.input #[.mouse m]) => m.target
    | _ => ""
  check "flow harness: `mouse drag @sash:sidebar by 56 0` names the target and its offset"
    (tgt (one "mouse drag @sash:sidebar by 56 0") == "sash:sidebar by 56 0" &&
      tgt (one "move @title.centre by -4 12") == "title.centre by -4 12") ""
  check "flow harness: a bad offset is an error"
    ((Script.parseLine "mouse drag @sash:sidebar by x 0" matches .error _) &&
      (Script.parseLine "move 3 by 1 2" matches .error _)) ""
  check "flow harness: `targetOffset` splits the name from its offset"
    (targetOffset "sash:sidebar by 56 0" == ("sash:sidebar", 56, 0) &&
      targetOffset "title.centre by -4 12" == ("title.centre", -4, 12) &&
      targetOffset "tab:a.lean" == ("tab:a.lean", 0, 0)) ""
  -- the shell resolves it to the target's centre moved by the offset
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let some r := PxTargets.find? s "sash:sidebar"
    | check "flow harness: the side bar's sash is a target" false ""; return
  let (cx, cy) := r.centre
  let mv : Event := .mouse { kind := .drag, button := .none, col := 0, row := 0,
                             target := "sash:sidebar by 56 -3" }
  let (out, bad) := resolveTargets s #[mv]
  let pt : Option (Nat × Nat) := match (out[0]? : Option Event) with
    | some (Event.mouse m) => m.pt
    | _ => none
  check "flow harness: an offset target is sent at the target's centre plus the offset"
    (bad.isEmpty && pt == some (cx + 56, cy - 3)) s!"{pt} centre {(cx, cy)} {bad}"

/-- Part 2: a `quit` step while a dialog is open. -/
def quitWithDialog (check : Check) : IO Unit := do
  let (s, _) := evs LeanTests.TrustPrompt.base [.key (.char 'x') {}]
  let (s, _) := LeanTests.TrustPrompt.answered s
  let s := { s with backupsOn := false }
  check "flow harness: the trust prompt is up over an unsaved buffer (the case under test)"
    ((s.dialog?.map (·.title)) == some TrustPrompt.title && s.dirty) ""
  let r ← Stub.new 120 30
  let clock ← IO.mkRef 0
  let b ← Script.wrap (Stub.backend r) #[.wait 100, .quit]
    { now := clock.modifyGet fun t => (t, t + 50) }
  let mut sh : Shell := { st := s }
  let mut frames := 0
  let mut asked := false
  for _ in [0:60] do
    match ← step b {} sh with
    | some s' =>
      sh := s'
      frames := frames + 1
      asked := asked || s'.st.mode == .confirmQuit
    | none => break
  check "flow harness: a `quit` step with a dialog open ends the run (through the quit question)"
    (asked && frames < 60) s!"{frames} frames, asked {asked}"
  -- the confirmation again while the app still runs: every `reconfirmFrames` frames (here without
  -- a probe: one Tab and Enter, the Discard of the quit dialog)
  let r2 ← Stub.new 120 30
  let b2 ← Script.wrap (Stub.backend r2) #[.quit] (confirmFrames := 2)
  let _ ← b2.pollInput
  let _ ← b2.shouldClose
  let mut seen : Array Nat := #[]
  for n in [1:400] do
    let evs ← b2.pollInput
    if evs.contains (.key .enter {}) then seen := seen.push n
  check "flow harness: the quit's confirmation is pressed again every reconfirmFrames frames, \
      at most reconfirmTimes times"
    (seen.size == Script.reconfirmTimes && seen[1]? == seen[0]?.map (· + Script.reconfirmFrames))
    s!"{seen}"

/-- The deepest unmatched depth and the final depth of `ops`' clips (`(0, 0)` when balanced; a
negative final depth is an `unclip` without its `clip`). -/
def clipDepth (ops : Array ChromeOp) : Int × Int := Id.run do
  let mut d : Int := 0
  let mut low : Int := 0
  for o in ops do
    match (ChromeOp.unshift o).2.2 with
    | .clip .. => d := d + 1
    | .unclip => d := d - 1; low := min low d
    | _ => pure ()
  return (low, d)

/-- Part 3: a frame's clips all end. -/
def clips (check : Check) : IO Unit := do
  let mut bad : Array String := #[]
  for (name, s) in PixelHitPath.scenes do
    for on in [true, false] do
      let s := PixelHitPath.settle { s with prefs := { s.prefs with chrome := ChromePrefs.all on } }
      let d := clipDepth (Draw.frame s).chrome
      if d != (0, 0) then bad := bad.push s!"{name} chrome {on}: {d}"
  check "flow harness: in every scene, chrome on and off, the frame's clips nest and all end"
    bad.isEmpty s!"{bad}"
  -- the quit question over an unsaved buffer, the chrome off (as the harness runs by default)
  let s0 := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let s := { s0 with prefs := { s0.prefs with chrome := ChromePrefs.all false },
                     backupsOn := false }
  let (s, _) := evs s [.key (.char 'x') {}, .key (.ctrl 'q') {}]
  let s := PixelHitPath.settle s
  let ops := (Draw.frame s).chrome
  let titled := ops.any fun o => match (ChromeOp.unshift o).2.2 with
    | .text _ _ t .. => t == "Quit" | _ => false
  check "flow harness: chrome off, the quit question open: its ops are in the frame, after \
      every clip ended"
    (s.mode == .confirmQuit && titled && clipDepth ops == (0, 0)) s!"{clipDepth ops} {titled}"

/-- Part 4: one stub step leaves a frame the probes read; a unit that throws is a failed check. -/
def frameKept (check : Check) : IO Unit := do
  Probe.lastState.set none
  Probe.lastScreen.set none
  let (_, b) ← PixelChrome.pxShell 1440 900
  let st := { (PixelChrome.guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let some _ ← IdeilGui.step b {} { st }
    | check "flow harness: one stub step leaves a frame the probes read" false "no step"
  let v ← Probe.probe (fun _ _ _ => pure ()) "tab"
  let kept := (← Probe.lastState.get).isSome && (← Probe.lastScreen.get).isSome
  check "flow harness: one stub step leaves a frame the probes read"
    (kept && v != "(no frame)") s!"probe tab: {v}"
  -- a unit's error: one failed check, reported by name, and nothing thrown on
  let said ← IO.mkRef ""
  let e0 ← LeanTests.Support.unitErrors.get
  let threw ← try
      LeanTests.Support.guardUnit "Sample.run" (throw (IO.userError "no target 'text:x'"))
        (said.set ·)
      pure false
    catch _ => pure true
  let e1 ← LeanTests.Support.unitErrors.get
  LeanTests.Support.unitErrors.set e0
  let msg ← said.get
  check "flow harness: a unit that throws is one failed check, and the run goes on"
    (!threw && e1 == e0 + 1 && msg.startsWith "FAIL: unit Sample.run ended with an error" &&
      (msg.splitOn "text:x").length > 1) s!"threw {threw} errors {e0} → {e1} said {msg}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  offsets check
  quitWithDialog check
  clips check
  frameKept check

end GuiFlowHarness
