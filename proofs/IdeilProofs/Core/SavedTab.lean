/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.SavedTab
import IdeilProofs.Core.FileState

/-!
# The tab's modification state and the last publication

The reference remembers only strings and write ordering. It reads no tab fields. A successful
completion means that the caller published exactly the frozen text for that key and serial.
This assumption concerns IO. The invariant applies to every prefix, including edits in flight.
-/

namespace IdeilProofs.Core.SavedTab

open Ideil.Core.Document
open Ideil.Core.Document.SavedTab

/-- Independent record of the raw read and serialized publication events. -/
structure Record where
  /-- Most recently read or successfully published UTF-8 text. -/
  text : String
  /-- Number of writes accepted. -/
  count : Nat := 0
  /-- Exact text awaiting publication. -/
  writing : Option String := none
  /-- Did the last completed write fail? -/
  failed : Bool := false

/-- Replay the file protocol without interpreting the editor's layout or its comparison. -/
def reference (key : TabKey) (r : Record) : Event → Record
  | .start request =>
    match r.writing with
    | some _ => r
    | none =>
      if request.key = key ∧ request.serial = r.count + 1 then
        { r with writing := request.source.payload.toOption, count := r.count + 1 }
      else r
  | .finish destination number success =>
    match r.writing with
    | none => r
    | some text =>
      if destination = key ∧ number = r.count then
        ⟨if success then text else r.text, r.count, none, !success⟩
      else r
  | _ => r

/-- The saved bytes, live buffer, EOF view and comparison agree after every event trace.
Only a settled, successful, byte-clean tab meets the publication prerequisite. -/
def SavedTextLaw : Prop :=
  ∀ (key : TabKey) (text : String) (hide : Bool) (events : List Event),
    let t := events.foldl step (load key text hide)
    let r := events.foldl (reference key) { text }
    t.key = key ∧ t.file.saved.baseline.text = r.text ∧
      t.file.current.lines = t.buf.lines ∧ t.file.current.finalNewline = t.finalNewline ∧
      FileState.Valid t.file ∧ (t.byteDirty = false ↔ t.file.current.payload = .ok r.text) ∧
      (settledClean (some t) = true ↔
        r.writing = none ∧ r.failed = false ∧ t.file.current.payload = .ok r.text)

private def Tracks (key : TabKey) (t : SavedTab) (r : Record) : Prop :=
  t.key = key ∧ t.serial = r.count ∧
    t.pending.map (fun x => x.image.baseline.text) = r.writing ∧ t.failed = r.failed ∧
    t.file.saved.baseline.text = r.text ∧ t.file.current.lines = t.buf.lines ∧
    t.file.current.finalNewline = t.finalNewline ∧ FileState.Valid t.file

private theorem transition (key : TabKey) (t : SavedTab) (r : Record) (e : Event)
    (h : Tracks key t r) : Tracks key (step t e) (reference key r e) := by
  obtain ⟨hk, hn, hw, hf, hs, hl, he, hv⟩ := h
  cases e with
  | line i text =>
    obtain ⟨v, s, _⟩ := FileState.line t.file i text hv
    have a : (t.file.replaceLine i text).current.finalNewline = t.finalNewline := by
      simp only [FileState.replaceLine]
      split <;> exact he
    exact ⟨hk, hn, hw, hf, s ▸ hs, rfl, a, v⟩
  | prefer crlf =>
    obtain ⟨v, _, _⟩ := FileState.preference t.file crlf hv
    exact ⟨hk, hn, hw, hf, hs, hl, he, v⟩
  | replace buf last crlf ends =>
    exact ⟨hk, hn, hw, hf, hs, rfl, rfl, (FileState.rebuildValid _ _ hv).1⟩
  | start request =>
    have bytes : request.source.payload = .ok request.image.baseline.text :=
      ((FileState.acknowledged t.file).2 _ _ request.prepared).2.2.1
    cases hp : t.pending with
    | none =>
      by_cases p : request.key = key ∧ request.serial = r.count + 1
      · simp [Tracks, step, reference, ← hw, hp, hk, hn, hf, hs, hl, he, hv, bytes,
          Except.toOption, p]
      · simp [Tracks, step, reference, ← hw, hp, hk, hn, hf, hs, hl, he, hv, p]
    | some _ =>
      simp [Tracks, step, reference, ← hw, hp, hk, hn, hf, hs, hl, he, hv]
  | finish dest n success =>
    cases hp : t.pending with
    | none =>
      simp [Tracks, step, reference, ← hw, hp, hk, hn, hf, hs, hl, he, hv]
    | some request =>
      by_cases p : dest = key ∧ n = r.count
      · cases success with
        | false =>
          simp [Tracks, step, reference, ← hw, hp, hk, hn, p, hs, hl, he, hv,
            FileState.acknowledge]
        | true =>
          obtain ⟨v, _, _, b⟩ :=
            (FileState.acknowledged t.file).2 _ _ request.prepared
          simp [Tracks, step, reference, ← hw, hp, hk, hn, p, b, hl, he, v]
          rfl
      · simp [Tracks, step, reference, ← hw, hp, hk, hn, p, hf, hs, hl, he, hv]

private theorem trace (key : TabKey) (events : List Event) (t : SavedTab) (r : Record)
    (h : Tracks key t r) :
    Tracks key (events.foldl step t) (events.foldl (reference key) r) := by
  induction events generalizing t r with
  | nil => exact h
  | cons e es ih => exact ih _ _ (transition key t r e h)

/-- No read acknowledgment means no permission to start a saved-file check. -/
theorem absent : settledClean none = false := rfl

/-- Every prefix of a tab history compares its live buffer against the exact last publication. -/
theorem savedText : SavedTextLaw := by
  intro key text hide events
  have initial : Tracks key (load key text hide) { text } :=
    ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, (FileState.loadValid text hide).1⟩
  obtain ⟨hk, _, hw, hf, hs, hl, he, hv⟩ := trace key events _ _ initial
  have clean := FileState.comparison _ hv
  rw [hs] at clean
  refine ⟨hk, hs, hl, he, hv, clean, ?_⟩
  simp [settledClean, byteDirty, ← hw, hf, clean, and_assoc]

end IdeilProofs.Core.SavedTab
