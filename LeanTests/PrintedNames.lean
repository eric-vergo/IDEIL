/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.BlueprintFreshness
import LeanTests.SharedSettingsFolder

/-!
# Names that IDEiL prints to the user's own terminal

Run from the stub suite. IDEiL prints some text that it did not write to standard output or
standard error, which the user's own terminal reads. Each such name is printed as a cell shows it
(`Ideil.Term.Screen.safeLines`), so a name with an escape sequence in it shows the sequence's
pictures and sends nothing to the terminal; the line breaks and tabs of the output stay.

1. **`ideil --blueprint-status`** (`blueprintStatus`, `BlueprintCache.statusReport`): a project
   folder, a document module and a chapter module whose names hold a screen clear, a cursor
   position query, a title change (ESC, BEL) and, in the folder's name, a line break and a forged
   verdict give a report with none of those bytes, the pictures in their place, and one line for
   each item (the break shown as `␊`, so no line of the name's own). A generator file whose name
   holds a cursor position query, and a verdict that names a chapter of such a name (a project
   whose site IDEiL recorded, then a change to the chapter), give the same. The flags of the
   report are IDEiL's own words (`generatorFlags`), so no name of the project reaches them.
2. **The recovery code's messages** (`recoveryMessages`, `Recovery.oddFolders`, `loadFor`): a
   folder in the recovery folder whose name is no instance's, and another computer's copy that
   cannot be read, both with escape sequences in their names, are named on standard error with
   the pictures and without the bytes; so is the file that keeps this computer's id
   (`hostIdFrom`, when the hardware id cannot be read), in a folder with an escape sequence in its
   name.

3. **An internal error's line on standard error** (`internalError`, `reportFault`): an error whose
   text names a file with escape sequences and a carriage return in its name is printed with the
   pictures and without the bytes, and the status line names it too.

The messages that `ideil-engine` prints on its command line are checked by `tests/engine/run.sh`
(lane `misc`).
-/

namespace LeanTests.PrintedNames

open LeanTests.Support (Check withTempDir)

/-- True if `s` holds a byte of a C0 control other than a line break or a tab, DEL, or a C1
control (as UTF-8, `0xc2` then `0x80` to `0x9f`). -/
def hasControl (s : String) : Bool :=
  let b := s.toUTF8
  (List.range b.size).any fun i =>
    let x := b[i]!
    (x < 0x20 && x != 0x0a && x != 0x09) || x == 0x7f ||
      (x == 0xc2 && i + 1 < b.size && 0x80 ≤ b[i + 1]! && b[i + 1]! ≤ 0x9f)

/-- A screen clear, a cursor position query and a title change that ends with BEL. -/
private def esc : String := "\x1b"

/-- Item 1 of the module docstring. -/
def blueprintStatus (check : Check) : IO Unit := withTempDir fun tmp0 => do
  let tmp ← IO.FS.realPath tmp0
  let root := tmp / s!"bp{esc}[2Jx\nverdict   fresh"
  BlueprintFreshness.mkProject root
  let doc := s!"Bo{esc}[6nok"
  let ch := s!"C{esc}]0;t\x07h"
  IO.FS.writeFile (root / "BlueprintMain.lean")
    s!"import VersoManual\nimport Book\n\ndef main (args : List String) : IO UInt32 :=\n  \
      Informal.PreviewManifest.blueprintMainWithPreviewData (%doc {doc}) args\n"
  IO.FS.writeFile (root / "blueprint" / s!"{doc}.lean")
    s!"import VersoBlueprint\nimport «{ch}»\nimport Ch1\n#doc (Manual) \"Book\" =>\n"
  IO.FS.writeFile (root / "blueprint" / s!"{ch}.lean") "#doc (Manual) \"Three\" =>\n"
  let (text, _) ← Ideil.Project.BlueprintCache.statusReport root
  check "printed names: --blueprint-status shows the project's, the document's and a chapter's \
      escape sequences as pictures, with no control byte, one line for each item"
    (!hasControl text && (text.splitOn "bp␛[2Jx␊verdict   fresh").length > 1 &&
      (text.splitOn "Bo␛[6nok").length > 1 && (text.splitOn "C␛]0;t␇h").length > 1 &&
      (text.splitOn "\n").length == 9)
    text.quote
  -- a generator file and, once the site is recorded, a changed chapter, with escapes in their names
  let root := tmp / "bp-recorded"
  BlueprintFreshness.mkProject root
  IO.FS.removeFile (root / "BlueprintMain.lean")
  let gen := s!"Gen{esc}[6n.lean"
  IO.FS.writeFile (root / gen)
    "import VersoManual\nimport Book\n\ndef main (args : List String) : IO UInt32 :=\n  \
      Informal.PreviewManifest.blueprintMainWithPreviewData (%doc Book) args\n"
  IO.FS.writeFile (root / "blueprint" / "Book.lean")
    s!"import VersoBlueprint\nimport «{ch}»\nimport Ch1\n#doc (Manual) \"Book\" =>\n"
  IO.FS.writeFile (root / "blueprint" / s!"{ch}.lean") "#doc (Manual) \"Three\" =>\n"
  IO.FS.createDirAll (root / "_out" / "site" / "html-multi")
  IO.FS.writeFile (root / "_out" / "site" / "html-multi" / "index.html") "<html>home</html>\n"
  let (first, _) ← Ideil.Project.BlueprintCache.statusReport root
  IO.FS.writeFile (root / "blueprint" / s!"{ch}.lean") "#doc (Manual) \"Three\" =>\nMore.\n"
  let (text, _) ← Ideil.Project.BlueprintCache.statusReport root
  check "printed names: --blueprint-status shows a generator file's name and a verdict that names \
      a changed chapter with their escape sequences as pictures, with no control byte"
    (!hasControl first && !hasControl text && (first.splitOn "fresh (adopted)").length > 1 &&
      (text.splitOn "generator Gen␛[6n.lean").length > 1 &&
      (text.splitOn "verdict   stale [C␛]0;t␇h]").length > 1)
    s!"{first.quote}\n{text.quote}"

/-- Item 2 of the module docstring. -/
def recoveryMessages (check : Check) : IO Unit := withTempDir fun tmp => do
  let saved ← Ideil.Project.Recovery.dirOverride.get
  let rdir := tmp / "recover"
  Ideil.Project.Recovery.dirOverride.set (some rdir)
  try
    SharedSettingsFolder.startOn SharedSettingsFolder.hostB
    let proj := tmp / "proj"
    IO.FS.createDirAll proj
    let root ← Ideil.Project.ConfigDir.canonical proj.toString
    let file := proj / "f.lean"
    IO.FS.writeFile file "def f := 1\n"
    let canon ← Ideil.Project.Recovery.canonicalOf file
    let odd := s!"odd{esc}[2J{esc}]0;t\x07"
    let _ ← SharedSettingsFolder.plant (rdir / odd) canon root "-- odd folder\n" 100
    let bad := rdir / s!"inst-{SharedSettingsFolder.hostA}-7-1-0000abcd" /
      s!"0000000000000000-y{esc}[6n.lean"
    IO.FS.createDirAll (rdir / s!"inst-{SharedSettingsFolder.hostA}-7-1-0000abcd")
    IO.FS.writeFile bad "damaged"
    let (err, _) ← IO.FS.withIsolatedStreams (Ideil.Project.Recovery.loadFor root)
    check "printed names: the recovery code names an odd folder and another computer's unread \
        copy with their escape sequences as pictures, with no control byte"
      (!hasControl err && (err.splitOn "odd␛[2J␛]0;t␇").length > 1 &&
        (err.splitOn "y␛[6n.lean").length > 1)
      err.quote
  finally
    Ideil.Project.Recovery.dirOverride.set saved
  -- the file that keeps this computer's id, named when the hardware id cannot be read
  let savedId ← Ideil.Project.Recovery.idFileOverride.get
  let d := tmp / s!"host{esc}[2J{esc}]0;t\x07"
  IO.FS.createDirAll d
  Ideil.Project.Recovery.idFileOverride.set (some (d / "id"))
  try
    let (err, _) ← IO.FS.withIsolatedStreams (Ideil.Project.Recovery.hostIdFrom "")
    check "printed names: the file that keeps this computer's id is named with its folder's escape \
        sequences as pictures, with no control byte"
      (!hasControl err && (err.splitOn "host␛[2J␛]0;t␇").length > 1) err.quote
  finally
    Ideil.Project.Recovery.idFileOverride.set savedId

/-- Item 3 of the module docstring. -/
def internalError (check : Check) : IO Unit := do
  let st := Ideil.UI.State.ofDoc { buf := Ideil.Core.Buffer.ofString "x" } 80 24
  let sh : Ideil.UI.Shell := { st }
  let e := IO.userError s!"cannot read /w/proj{esc}[2J\r{esc}]0;t\x07/A.lean"
  let (err, sh') ← IO.FS.withIsolatedStreams (Ideil.UI.reportFault sh "a test" e)
  check "printed names: an internal error's line names a file with its escape sequences as \
      pictures, with no control byte, and the status line says it"
    (!hasControl err && (err.splitOn "proj␛[2J␍␛]0;t␇/A.lean").length > 1 &&
      sh'.st.message.startsWith "Internal error (a test)")
    err.quote

end LeanTests.PrintedNames
