/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.SavedTab

/-!
# Tab edits and serialized publication
-/

namespace LeanTests.SavedTab

open Ideil.Core.Document
open Ideil.Core.Document.SavedTab

/-- Start a write, edit before it completes, then undo, fail a write and retry. Exercise a
reused tab, an unrelated path, a late reply, an equivalent EOF view and a malformed payload. -/
def publication (_ : Unit) : Bool := Id.run do
  let key : TabKey := ⟨7, "A.lean", 11⟩
  let original := load key "π\r\nend\r" true
  if settledClean none || !settledClean (some original) ||
      original.file.saved.baseline.inputAgrees original.file.current then return false
  let edit := original.step (.line 0 "α")
  let .ok first := edit.freeze | return false
  let busy := edit.step (.start first)
  let .ok blocked := busy.freeze | return false
  if busy.serial != 1 || (busy.step (.start blocked)).serial != 1 then return false
  let undo := busy.step (.line 0 "π")
  if undo.byteDirty || settledClean (some undo) then return false
  for other in [{ key with uid := 8 }, { key with destination := "B.lean" },
      { key with incarnation := 12 }] do
    let foreign := load other "β" false
    if (foreign.step (.start first)).pending.isSome ||
        (undo.step (.finish other 1 true)).pending.isNone then return false
  let done := undo.step (.finish key 1 true)
  if !done.byteDirty || done.buf.lines != #["π", "end"] ||
      done.file.saved.baseline.text != "α\r\nend\r" then return false
  let redo := done.step (.line 0 "α")
  if !settledClean (some redo) || (redo.step (.start first)).pending.isSome then return false
  let .ok second := redo.freeze | return false
  let retry := (redo.step (.start second)).step (.finish key 1 true)
  if retry.pending.isNone then return false
  let failed := retry.step (.finish key 2 false)
  if failed.byteDirty || settledClean (some failed) || failed.pending.isSome then return false
  let .ok third := failed.freeze | return false
  let saved := (failed.step (.start third)).step (.finish key 3 true)
  if !settledClean (some saved) then return false
  let x := decodeLayout "α\r\nend\r" false
  let visible := saved.step (.replace { lines := x.lines } false x.crlf x.separators)
  if visible.byteDirty || visible.finalNewline || visible.buf.lines.size != 3 then return false
  let broken := (visible.step (.prefer true)).step (.line 0 "α\r")
  return broken.byteDirty && broken.freeze.toOption.isNone

end LeanTests.SavedTab
