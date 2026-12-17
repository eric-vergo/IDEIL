/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.EngineBridge.Poll
import Ideil.UI.State.TabCheck
import Ideil.UI.RunEol

/-!
# The saved source of a checker verdict
-/

namespace LeanTests.CheckerSource

open Ideil.UI Ideil.UI.EngineBridge

private def shown (d : EditorDoc) (run : CheckRun) : Option TabCheck :=
  let row : Board.Row := {
    uid := d.uid, path := d.doc.path.toString,
    verdict := { engine := some (.ready, 0), check := some (run, 0) } }
  let s : State := { docs := #[d], board := Board.ofRows #[row] }
  s.tabCheck? 0

/-- The same editor text can belong to another read or publication, or contain a lone CR
on disk. Reject the cached verdict, the late reply and any unconfirmed declaration ticks. -/
def sources (_ : Unit) : Bool := Id.run do
  let base : EditorDoc := { uid := 4, doc := { path := "/w/test.lean", existed := true } }
  let d := base.readText "a\r\nb\n"
  let full : DocVerdict := { engine := some (.ready, 0), check := some (.accepted, 0) }
  let part : DocVerdict := { full with check := some (.acceptedExcept 1 #[], 0) }
  if !d.recheckAccepted full || !d.judgedAccepted part || d.recheckAccepted part ||
      !(shown d .accepted matches some (.passed _)) then return false
  let converted := RunEol.withEol d d.doc.savedCrlf
  let changed := State.withFinalNewline d false
  if !converted.doc.dirty || converted.checkSource?.isSome || changed.editGen == d.editGen ||
      changed.recheckAccepted full then return false
  let some t := d.savedTab | return false
  let .ok image := t.freeze | return false
  let busy := t.step (.start image)
  let failed := busy.step (.finish d.fileKey 1 false)
  let written := busy.step (.finish d.fileKey 1 true)
  let lone := base.readText "a\rb\n"
  if lone.doc.dirty || lone.buf.lines != d.buf.lines then return false
  for bad in [base, lone, d.installTab busy, d.installTab failed, { d with uid := 9 },
      { d with reloadFailed := some "failed" }, { d with conflictFound := some .absent },
      { d with buf := { d.buf with lines := #["other"] } }] do
    if bad.checkSource?.isSome || bad.recheckAccepted full || bad.judgedAccepted part ||
        (shown bad .accepted matches some (.passed _)) then return false
  for kind in [EngineKind.embedded, .supervised] do
    let l : Local := {
      kind, sentGen := some 0, sentLines := d.buf.lines, checkRunGen? := some 0,
      checkSource? := d.checkSource?, lastVerdict? := some (7, default),
      lastCheckRun := some (.acceptedExcept 1 #[]) }
    if !l.acceptAnswer d 4 4 || l.acceptAnswer d 3 4 then return false
    for other in [lone, d.installTab written, { d with editGen := 1 },
        ({ base with incarnation := 1 } : EditorDoc).readText "a\nb\n"] do
      let keep := sameSource l.checkSource? other.checkSource?
      let restored := restoreKernel l l 8 keep
      if l.acceptAnswer other 4 4 || restored.lastVerdict?.isSome ||
          restored.lastCheckRun.isSome then return false
  return true

/-- Exercise the source checks through the tab and engine bridge. -/
def run (check : String → Bool → String → IO Unit) : IO Unit :=
  check "a saved verdict belongs to one publication and edit" (sources ()) "stale checker result"

end LeanTests.CheckerSource
