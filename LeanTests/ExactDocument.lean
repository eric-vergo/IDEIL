/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Project.Document
import LeanTests.Support.TempDir

/-!
# Checked publication of exact file images
-/

namespace LeanTests.ExactDocument

open Ideil.Core Ideil.Core.Document

private def start (t : SavedTab) : IO SavedTab := do
  let .ok image := t.freeze | throw (IO.userError "cannot freeze test layout")
  return t.step (.start image)

private def refused (action : IO (Except Found FileId)) : IO Bool := do
  try
    let _ ← action
    return false
  catch _ => return true

private def roundTrip (p : System.FilePath) (text : String) (hide : Bool) : IO Bool := do
  IO.FS.writeBinFile p text.toUTF8
  let .read d b raw ← loadExact p | return false
  let key : TabKey := ⟨5, p, 1⟩
  let t ← start (SavedTab.load key raw hide)
  if raw != text || (hide && b.lines != t.buf.lines) then return false
  let .ok id ← d.savePending t key t.serial | return false
  if (← Ideil.Rt.IO.observe p) != .file id then return false
  return (← IO.FS.readBinFile p) == text.toUTF8

private def delayed (p : System.FilePath) : IO Bool := do
  IO.FS.writeBinFile p "old\r\nb\rc\n".toUTF8
  let .read d _ raw ← loadExact p | return false
  let key : TabKey := ⟨6, p, 3⟩
  let t ← start ((SavedTab.load key raw true).step (.line 0 "frozen"))
  let live := t.step (.line 0 "newer")
  let wrong := { d with path := p.addExtension "other" }
  unless ← refused (wrong.savePending live key 1) do return false
  if ← wrong.path.pathExists then return false
  unless ← refused (d.savePending live { key with incarnation := 2 } 1) do return false
  unless ← refused (d.savePending live key 0) do return false
  if (← IO.FS.readBinFile p) != raw.toUTF8 then return false
  let .ok id ← d.savePending live key 1 | return false
  if (← IO.FS.readBinFile p) != "frozen\r\nb\rc\n".toUTF8 then return false
  let done := live.step (.finish key 1 true)
  if !done.byteDirty || done.buf.lines[0]? != some "newer" then return false
  let updated := d.withFile id
  unless ← refused (updated.savePending done key 1) do return false
  let next ← start done
  unless ← refused (updated.savePending next key 1) do return false
  IO.FS.writeBinFile p "external".toUTF8
  let .error (.file found) ← updated.savePending next key 2 | return false
  if (← IO.FS.readBinFile p) != "external".toUTF8 then return false
  let .ok _ ← updated.savePending next key 2 (.file found.stamp) | return false
  return (← IO.FS.readBinFile p) == "newer\r\nb\rc\n".toUTF8

private def failures (p : System.FilePath) : IO Bool := do
  let .absent missing ← loadExact p | return false
  if missing.loadError.isSome then return false
  IO.FS.writeBinFile p "replacement".toUTF8
  let .read original _ raw ← loadExact p | return false
  let key : TabKey := ⟨8, p, 4⟩
  let t ← start (SavedTab.load key raw true)
  IO.FS.writeBinFile p ⟨#[255]⟩
  let .failed failed ← loadExact p | return false
  if failed.loadError.isNone then return false
  unless ← refused (failed.savePending t key 1) do return false
  if (← IO.FS.readBinFile p).data != #[255] then return false
  IO.FS.removeFile p
  let .error .absent ← original.savePending t key 1 (create := false) | return false
  if ← p.pathExists then return false
  let .ok _ ← original.savePending t key 1 | return false
  return (← IO.FS.readBinFile p) == "replacement".toUTF8

/-- Exercise actual file identity checks, exact bytes, and both EOF views in a fresh directory. -/
def run : IO (Array String) := Support.withTempDir fun root => do
  let mut bad := #[]
  for text in ["", "π", "a\r", "a\n", "a\r\n", "a\rb\r\nc\n", "\r\n\n\r", "π\rλ\nβ"] do
    for hide in [false, true] do
      unless ← roundTrip (root / "sample") text hide do
        bad := bad.push s!"round trip {repr text}, hide {hide}"
  unless ← delayed (root / "delayed") do bad := bad.push "delayed write or conflict"
  unless ← failures (root / "failed") do bad := bad.push "absent file or invalid UTF-8"
  return bad

end LeanTests.ExactDocument
