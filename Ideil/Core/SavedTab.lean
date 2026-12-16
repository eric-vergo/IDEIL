/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.FileState

/-!
# A tab with a successful read

Each successful read starts a fresh incarnation. Untitled and failed reads have no saved tab.
The caller serializes writes, issues only the pending request and reports success only when its
exact UTF-8 text reached this destination. An edit does not cancel the request. The key must
change on reload, replacement or a change of destination. File identity and IO belong to the
caller. A check also requires independent input agreement and fresh checker evidence.
-/

namespace Ideil.Core.Document

/-- The tab, destination identity and lifetime of one successful read. -/
structure TabKey where
  /-- Stable tab identifier across reorderings. -/
  uid : Nat
  /-- File destination identified by the caller. -/
  destination : System.FilePath
  /-- Fresh on each successful read or replacement. -/
  incarnation : Nat
deriving DecidableEq

/-- A layout whose exact text can be written. -/
structure Frozen where
  private mk ::
  /-- Identity at capture. -/
  key : TabKey
  /-- Next request number at capture. -/
  serial : Nat
  /-- The layout captured for the request. -/
  source : Layout
  /-- The text to publish and its layout. -/
  image : FileImage
  /-- The image was prepared from this layout. -/
  prepared : FileImage.prepare source = .ok image

/-- The file-related part of a tab. Keep administrative protections separate. -/
structure SavedTab where
  private mk ::
  /-- The identity that tells this tab's replies from unrelated ones. -/
  key : TabKey
  /-- Live editor buffer. -/
  buf : Buffer
  /-- Whether a final boundary is hidden. -/
  finalNewline : Bool
  /-- Saved image and live comparison. -/
  file : FileState
  /-- Number of the last request started in this incarnation. -/
  serial : Nat
  /-- The sole outstanding request. -/
  pending : Option Frozen
  /-- Whether a failure or change of file identity requires a successful read or write. -/
  failed : Bool

namespace SavedTab

/-- Load exact UTF-8 text before normalization. -/
def load (key : TabKey) (text : String) (hide : Bool) : SavedTab :=
  let f := FileState.load text hide
  ⟨key, { lines := f.current.lines }, f.current.finalNewline, f, 0, none, false⟩

/-- Allocate a fresh identity for a newly opened or copied tab. A pending write belongs to
the original identity. Its copy cannot start a check on the strength of that write. -/
def withUid (t : SavedTab) (uid : Nat) : SavedTab :=
  { t with
    key := { t.key with uid }, pending := none, failed := t.failed || t.pending.isSome }

/-- A successful rename carries the old comparison to the new identity. It proves nothing
about the bytes now at the destination. Only a new read or publication can authorize a check. -/
def renamed (t : SavedTab) (key : TabKey) : SavedTab :=
  { t with key, pending := none, failed := true }

/-- The tab after a read of its file gave `text`, when that is exactly the saved image and no write
is outstanding: the read acknowledges the image for the file that the tab names now. Any other text
is an external change, and the value is `none`. -/
def reread (t : SavedTab) (text : String) : Option SavedTab :=
  if t.pending.isNone && text == t.file.saved.baseline.text then some { t with failed := false }
  else none

/-- Byte comparison against the last acknowledged image, even during a write. -/
def byteDirty (t : SavedTab) : Bool := t.file.dirty

/-- The publication prerequisite for a new check. A caller must also check normalized input,
administrative restrictions and checker freshness. -/
def settledClean : Option SavedTab → Bool
  | none => false
  | some t => t.pending.isNone && !t.failed && !t.byteDirty

/-- Freeze the layout before requesting a write. Failure cannot start a publication. -/
def freeze (t : SavedTab) : Except Layout.Failure Frozen :=
  match h : FileImage.prepare t.file.current with
  | .error e => .error e
  | .ok i => .ok ⟨t.key, t.serial + 1, t.file.current, i, h⟩

/-- Editing, write initiation and publication results for this tab. A structural replacement
supplies the paired buffer and layout from a checked edit, undo, redo or recovery. -/
inductive Event where
  /-- Change only one line. -/
  | line (index : Nat) (text : String)
  /-- Change the insertion preference. -/
  | prefer (crlf : Bool)
  /-- Replace the buffer and its physical boundaries. -/
  | replace (buf : Buffer) (finalNewline crlf : Bool) (ends : Separators)
  /-- Register the frozen request before writing it. Busy tabs refuse another start. -/
  | start (request : Frozen)
  /-- Report the keyed request's outcome. Cancellation counts as failure. -/
  | finish (key : TabKey) (serial : Nat) (success : Bool)

/-- Apply a tab event. Dispatch a write only after a start increments the serial. Pass the
resulting key and serial back on completion, even if edits have intervened. -/
def step (t : SavedTab) : Event → SavedTab
  | .line i text =>
    let file := t.file.replaceLine i text
    { t with file, buf := { t.buf with lines := file.current.lines, hint := .none } }
  | .prefer crlf => { t with file := t.file.prefer crlf }
  | .replace buf finalNewline crlf ends =>
    { t with buf, finalNewline, file := t.file.rebuild ⟨buf.lines, finalNewline, crlf, ends⟩ }
  | .start request =>
    if request.key = t.key ∧ request.serial = t.serial + 1 ∧ t.pending.isNone then
      { t with serial := request.serial, pending := some request }
    else t
  | .finish key serial success =>
    if key = t.key ∧ serial = t.serial then
      match t.pending with
      | none => t
      | some request =>
        let image := if success then some request.image else none
        { t with pending := none, failed := !success, file := t.file.acknowledge image }
    else t

end SavedTab
end Ideil.Core.Document
