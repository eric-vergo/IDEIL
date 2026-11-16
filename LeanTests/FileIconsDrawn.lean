/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import IdeilGui.FileIconStore
import IdeilGui.Stub
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Drawn file icons

Checks of IDEiL's own file icons (`Ideil.UI.FileIcon`, `Ideil.UI.PxIcons.iconOp`,
`IdeilGui.FileIconStore`), run from the stub suite:

* every row of the mapping's tables gives its icon, an unknown name none (its glyph stays), names
  match without regard to case, dot files have no extension, a `.lean` file in a blueprint folder
  is a Verso document, folders open and closed;
* the keys: one per icon, theme and backing scale, the table equal to the function, none at a
  scale the icons are not drawn for;
* the op: a bitmap of the right key, size and place when the icons are stored, the setting allows
  them and the scale is drawn; the glyph when they are not stored, when `fileIcons = glyph`, at
  another scale, and for an unknown name; the light key on a light theme;
* the setting read and written by the UI config file (`drawn`, `glyph`, a bad value ignored);
* the store file: a well-formed file parses into its entries, and a bad magic, a truncated file,
  trailing bytes, an empty or oversized key, an oversized bitmap and too many entries all store
  nothing; a file loaded through the stub backend is put in its mask store at the icons' scale.
-/

namespace LeanTests.FileIconsDrawn

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A store file of `es` (key, width, height, pixels), as `ideil-art icons` writes it. -/
def storeOf (es : Array (String × Nat × Nat × ByteArray)) (n : Option Nat := none) : ByteArray :=
  let be16 (v : Nat) : ByteArray := ⟨#[(v / 256 % 256).toUInt8, (v % 256).toUInt8]⟩
  es.foldl (init := "IDEILFI1".toUTF8 ++ be16 (n.getD es.size)) fun acc (k, w, h, px) =>
    acc ++ be16 k.utf8ByteSize ++ k.toUTF8 ++ be16 w ++ be16 h ++ px

/-- `n` bytes of value `v`. -/
def bytes (n : Nat) (v : UInt8 := 255) : ByteArray := ⟨Array.replicate n v⟩

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- the mapping, row by row
  for (n, i) in FileIcon.byName do
    check s!"file icons: the name {n} is {i.name}" (FileIcon.ofName n == some i) ""
  for (e, i) in FileIcon.byExtension do
    check s!"file icons: the extension .{e} is {i.name}" (FileIcon.ofName s!"a.{e}" == some i) ""
  for (n, i) in FileIcon.folderByName do
    check s!"file icons: the folder {n} is {i.name}, open {i.opened.name}"
      (FileIcon.ofName n true == some i && FileIcon.ofName n true true == some i.opened) ""
  check "file icons: an unknown file keeps its glyph; any other folder is the folder"
    (FileIcon.ofName "Makefile" == none && FileIcon.ofName "a.xyz" == none &&
      FileIcon.ofName "src" true == some .folder &&
      FileIcon.ofName "src" true true == some .folderOpen) ""
  check "file icons: names match without regard to case"
    (FileIcon.ofName "README.MD" == some .markdown && FileIcon.ofName "LICENSE" == some .license &&
      FileIcon.ofName "LakeFile.lean" == some .lakefile && FileIcon.ofName "Tests" true ==
        some .folderTests) ""
  check "file icons: a dot file has no extension; the last dot counts"
    (FileIcon.extension ".gitignore" == "" && FileIcon.extension "a.tar.gz" == "gz" &&
      FileIcon.extension "x." == "" && FileIcon.ofName ".config.json" == some .json) ""
  check "file icons: a .lean file in a blueprint folder is a Verso document"
    (FileIcon.ofPath "p/blueprint/src/Chapter.lean" == some .verso &&
      FileIcon.ofPath "p/Blueprint.lean" == some .lean &&
      FileIcon.ofPath "p/blueprint/notes.md" == some .markdown) ""
  -- the keys
  let names := FileIcon.all.map (·.name)
  check "file icons: every icon once, with a name of its own, at its index"
    (FileIcon.all.size == 35 && names.toList.eraseDups.length == names.size &&
      (FileIcon.all.toList.zip (List.range 35)).all fun (i, k) => i.index == k) ""
  check "file icons: the key table is the key function; none at 150 %"
    (FileIcon.all.all (fun i => [false, true].all fun l => FileIcon.scales.all fun d =>
      FileIcon.key? i l d == some (FileIcon.key i l d)) &&
      FileIcon.key .lean false 200 == "fi.lean.d.32" && FileIcon.key .json true 100 ==
        "fi.json.l.16" && FileIcon.key? .lean false 150 == none) ""
  -- the op
  let s0 := PixelChrome.guiDocs 1200 800 #[] (m := { icons := true, fileIcons := true })
  let glyphOp : ChromeOp := .icon 1 10 20 16 (.rgb 1 2 3)
  check "file icons: stored, allowed, at 200 %: a bitmap of the key, 16 points at the place"
    (PxIcons.iconOp s0 (some .lean) 1 (.rgb 1 2 3) 10 20 ==
      .bitmap (FileIcon.key .lean (PxIcons.drawnLight s0) 200) 1000 2000 1600 1600
        (.rgb 255 255 255)) ""
  let sOff := PixelChrome.guiDocs 1200 800 #[] (m := { icons := true })
  let sGlyph := { s0 with configSaved := { s0.configSaved with fileIcons := some "glyph" } }
  let s150 := PixelChrome.guiDocs 1200 800 #[] (dpi := 150)
    (m := { icons := true, fileIcons := true })
  check "file icons: the glyph when not stored, when fileIcons = glyph, at 150 %, or unknown"
    (PxIcons.iconOp sOff (some .lean) 1 (.rgb 1 2 3) 10 20 == glyphOp &&
      PxIcons.iconOp sGlyph (some .lean) 1 (.rgb 1 2 3) 10 20 == glyphOp &&
      PxIcons.iconOp s150 (some .lean) 1 (.rgb 1 2 3) 10 20 == glyphOp &&
      PxIcons.iconOp s0 none 1 (.rgb 1 2 3) 10 20 == glyphOp) ""
  let sLight := { s0 with theme := { s0.theme with editor := { s0.theme.editor with
    bg := .rgb 255 255 255 } } }
  check "file icons: a light theme takes the light icons, a dark one the dark"
    (PxIcons.drawnLight sLight && !PxIcons.drawnLight { sLight with theme :=
      { sLight.theme with editor := { sLight.theme.editor with bg := .rgb 30 30 30 } } } &&
      (match PxIcons.iconOp sLight (some .c) 1 (.rgb 1 2 3) 0 0 with
        | .bitmap k .. => k == "fi.c.l.32" | _ => false)) ""
  -- the setting
  let c1 := UIConfig.ofText "fileIcons = glyph\n"
  let c2 := UIConfig.ofText "fileIcons = sparkly\n"
  check "file icons: the setting is read, written back, and a bad value ignored"
    (c1.fileIcons == some "glyph" && c2.fileIcons == none &&
      (UIConfig.ofText c1.toText).fileIcons == some "glyph" &&
      (UIConfig.ofText "fileIcons = drawn").fileIcons == some "drawn") ""
  -- the store file
  let px4 := bytes (2 * 2 * 4)
  let good := storeOf #[("fi.lean.d.2", 2, 2, px4), ("fi.c.d.2", 2, 2, px4)]
  check "file icons: a well-formed store parses into its entries"
    ((FileIconStore.parse good).map (·.map (·.key)) == some #["fi.lean.d.2", "fi.c.d.2"]) ""
  let bad : Array (String × ByteArray) :=
    #[("bad magic", "IDEILFI2".toUTF8 ++ good.extract 8 good.size),
      ("truncated", good.extract 0 (good.size - 1)), ("trailing bytes", good ++ bytes 1),
      ("an empty key", storeOf #[("", 2, 2, px4)]),
      ("a key over 63 bytes", storeOf #[(String.ofList (List.replicate 64 'k'), 2, 2, px4)]),
      ("a bitmap over 256 pixels", storeOf #[("k", 300, 1, bytes (300 * 4))]),
      ("more entries than it holds", storeOf #[("k", 2, 2, px4)] (some 2)),
      ("over 1024 entries", storeOf #[] (some 1025))]
  for (why, b) in bad do
    check s!"file icons: a store file with {why} stores nothing" (FileIconStore.parse b).isNone ""
  -- loading through the stub backend, and an evicted icon put back
  let (r, b) ← (PixelChrome.pxShell 800 600)
  let path := "/tmp/ideil-test-file-icons.bin"
  IO.FS.writeBinFile path (storeOf #[("fi.lean.d.32", 32, 32, bytes (32 * 32 * 4))])
  let ok ← FileIconStore.load b path
  IO.FS.removeFile path
  let log ← r.log.get
  check "file icons: a loaded store file is put in the mask store at 200 %"
    (ok && log.contains "mem put fi.lean.d.32 32 32 200") s!"{log.toList.take 5}"
  check "file icons: a missing or empty path loads nothing"
    (!(← FileIconStore.load b "") && !(← FileIconStore.load b "/tmp/no-such-ideil-icons.bin")) ""
  FileIconStore.stored.set (#[], 0)

end LeanTests.FileIconsDrawn
