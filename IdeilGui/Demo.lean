import IdeilGui.Backend

/-!
# Scripted GUI runs (`IDEIL_GUI_DEMO`, `IDEIL_GUI_SHOT`, `IDEIL_GUI_QUIT_MS`)

Moved out of `IdeilGui/Main.lean` (WP2-P8) so the stub tests can drive the same wrapper and
keys without raylib: `scripts/gui-smoke.sh` and `scripts/bundle-app.sh --test` run it in a real
window, `LeanTests/GuiFeatures.lean` on the recording backend.
-/

namespace IdeilGui.Demo

open Ideil.Term

/-- Keys `IDEIL_GUI_DEMO=1` injects: type a comment at the end of the file with `\alpha` in it
(the abbreviation turns it into `α`), put the cursor in the proof, open the infoview (F9),
hide and show the file tree (Ctrl-B twice), open the command palette (F1) and close it (Esc),
zoom in and out again (Ctrl-=, Ctrl--: the font atlas is rebuilt twice, the layout ends as it
started). -/
def plainKeys : Array Key :=
  #[.ctrlEnd, .enter] ++ ("-- typed in the GUI: \\alpha".toList.map Key.char).toArray ++
  #[.ctrlHome, .down, .endKey, .fn 9, .ctrl 'b', .ctrl 'b', .fn 1, .esc]

def keys : Array Event :=
  plainKeys.map (Event.key · {}) ++
  #[.key (.char '=') { ctrl := true }, .key (.char '-') { ctrl := true }]

/-- Wrap `b` for unattended runs: inject `keys` at frame `keyFrame`, save the canvas with
`shot` after `shotMs` (when `shot?` is set), and after `quitMs` (0 = never) press the close
button once; the demo leaves the buffer dirty, so that asks, and `confirmFrames` frames later
the wrapper confirms with Ctrl-Q, as a user would. Real input still flows. -/
def scripted (b : Backend) (keys : Array Event) (shot : String → IO Unit) (shot? : Option String)
    (shotMs quitMs : Nat) (keyFrame : Nat := 30) (confirmFrames : Nat := 5) : IO Backend := do
  let frames ← IO.mkRef 0
  let t0 ← IO.monoMsNow
  let shotDone ← IO.mkRef false
  let closedAt ← IO.mkRef (none : Option Nat)
  return { b with
    pollInput := do
      let n ← frames.modifyGet fun n => (n, n + 1)
      let real ← b.pollInput
      let mut evs := if n == keyFrame then keys else #[]
      if (← closedAt.get) == some (n - confirmFrames) && n ≥ confirmFrames then
        evs := evs.push (.key (.ctrl 'q') {})
      return evs ++ real
    endFrame := do
      b.endFrame
      if let some p := shot? then
        if !(← shotDone.get) && (← IO.monoMsNow) ≥ t0 + shotMs then
          shot p
          shotDone.set true
    shouldClose := do
      if quitMs > 0 && (← closedAt.get).isNone && (← IO.monoMsNow) ≥ t0 + quitMs then
        closedAt.set (some ((← frames.get) - 1))
        return true
      b.shouldClose }

end IdeilGui.Demo
