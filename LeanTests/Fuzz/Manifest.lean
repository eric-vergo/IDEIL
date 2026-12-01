/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BuildVerify
import LeanTests.Fuzz.Harness
import Lean.Data.Json

/-!
# Fuzz targets: the build manifests Verify This Build reads

An app's `BUILD-OUTPUTS.json`, `BUILD-INPUTS.json`, `src/MANIFEST`, `Info.plist` and its programs
are read by Help: Verify This Build (`Ideil.Project.BuildVerify`) from a bundle anyone may have
changed, so they are untrusted input.

* `build-manifest`: the manifest readers (`parseOutputs`, `parseInputs`, `parseManifest`,
  `plistIdentity`) are total on any text built from the manifests' grammar, and what they accept
  keeps the rules: every path relative and inside the app, every extra name a plain file name,
  every hash 64 hex digits, every size bounded.
* `build-normalise`: the normalisation of a program (`normalise`) is total on any bytes behind a
  Mach-O header with random load commands, never longer than its input, and the memmem search
  (`find?`) agrees with its Lean specification (`findSpec?`).
-/

namespace LeanTests.Fuzz.Manifest

open Ideil.Project.BuildVerify
open LeanTests.Fuzz

/-- A valid sha256 as the manifests write it. -/
private def hex : String := String.ofList (List.replicate 64 'a')

/-- The manifests' grammar: their keys and values, a valid start of each manifest, paths that leave
the app, numbers the bounds refuse, deep nesting, plist and MANIFEST lines. -/
private def toks : Array String :=
  chars "{}[]:,\" \n\\" ++
  #["\"schema\"", "\"ideil-build-outputs/1\"", "\"ideil-build-inputs/1\"", "\"files\"",
    "\"sha256\"", "\"bytes\"", "\"macho\"", "\"inputs_sha256\"", "\"manual\"", "\"extra\"",
    "\"path\"", "\"tree_sha256\"", "\"source\"", "\"manifest_sha256\"", "\"commit\"", "\"dirty\"",
    "\"flavour\"", "\"product\"", "\"test\"", "true", "false", "null", "0", "12", "-1",
    "1e999999999", "1.5", "123456789012345678901", s!"\"{hex}\"", "\"ABC\"",
    "\"Contents/MacOS/IDEiL\"", "\"../../etc/passwd\"", "\"/etc/hosts\"", "\"a//b\"", "\"./a\"",
    "\"a\\u0000b\"", "\"..\"", "\"ideil\"", "\"a/b\"", "\"Contents/Resources/docs/html-multi\"",
    s!"\{\"schema\": \"ideil-build-outputs/1\", \"inputs_sha256\": \"{hex}\", \"files\": \{",
    s!"\"Contents/x\": \{\"sha256\": \"{hex}\", \"bytes\": 3, \"macho\": false}",
    s!"\{\"schema\": \"ideil-build-inputs/1\", \"flavour\": \"test\", \"source\": \{",
    "[[[[[[[[[[[[[[[[[[", "]]]]]]]]]]]]]]]]]]", "<key>IDEiLBuildIdentity</key>", "<string>",
    "</string>", "&amp;", "# identity: x\n", s!"{hex}  3  Ideil/A.lean\n", "  ", "\n"]

/-- The text the target reads from input `b`: in one mode the grammar's tokens as they come, in
the others a valid BUILD-OUTPUTS.json whose one file path, or whose one extra name, is the input's
text (any string, escaped as JSON), so the path and the name rules each see every string. -/
private def manifestText (b : ByteArray) : ByteArray := Reader.run b do
  let mode ← Reader.below 3
  let n ← Reader.byte
  let body ← Reader.rest
  if mode == 0 then return body
  let k := (Lean.Json.str (text body)).compress
  let (key, name) := if mode == 1 then (k, "\"ideil\"") else ("\"Contents/x\"", k)
  let e := s!"\{\"sha256\": \"{hex}\", \"bytes\": {n * n * n}, \"macho\": {n % 2 == 0}}"
  return (s!"\{\"schema\": \"ideil-build-outputs/1\", \"inputs_sha256\": \"{hex}\", " ++
    s!"\"files\": \{{key}: {e}}, \"extra\": \{{name}: {e}}}").toUTF8

/-- The manifest readers on text of the manifests' grammar (see the module docstring). -/
private def manifest : Target := .pure "build-manifest"
  "BuildVerify's manifest readers are total; what they accept stays inside the app and bounded"
  (Gen.withParams 2 (Gen.tokens toks 60)) fun raw =>
    let b := manifestText raw
    let outs := parseOutputs b
    let _ := parseInputs b
    let _ := parseManifest b
    let _ := plistIdentity (text b)
    match outs with
    | .error _ => none
    | .ok o =>
      let bad := o.files.toList.filter fun (p, e) =>
        !relOk p || !hexOk e.sha256 || e.bytes > maxFileBytes
      let badExtra := o.extra.filter fun (n, e) => !nameOk n || !hexOk e.sha256
      expect (bad.isEmpty && badExtra.isEmpty && hexOk o.inputsSha &&
          (o.manual?.all fun (_, h) => hexOk h)) fun _ =>
        s!"accepted {repr (bad.map (·.1))} {repr (badExtra.map (·.1))}"

/-- A Mach-O header with random load commands (some `__LINKEDIT` and `LC_CODE_SIGNATURE`, with
random offsets and sizes), then random bytes and perhaps an identity slot or two. -/
private def normaliseTarget : Target := .pure "build-normalise"
  "BuildVerify.normalise is total and never grows its input; find? = findSpec?"
  (Gen.withParams 24 (Gen.bytesOver allBytes 200)) fun b => Reader.run b do
    let u32 (n : Nat) : List UInt8 := (List.range 4).map fun i => (n >>> (8 * i)).toUInt8
    let ncmds ← Reader.below 4
    let mut cmds : List UInt8 := []
    for _ in [0:ncmds] do
      let kind ← Reader.below 3
      let size := (← Reader.byte) % 96
      let off := (← Reader.byte) * 2
      let cmd := if kind == 0 then 0x19 else if kind == 1 then 0x1D else 0x2
      let name := if kind == 0 then "__LINKEDIT".toUTF8.toList ++ List.replicate 6 0 else []
      cmds := cmds ++ u32 cmd ++ u32 size ++ name ++ u32 off ++ u32 ((← Reader.byte) * 4)
    let slots ← Reader.below 3
    let needleAt ← Reader.byte
    let needleLen ← Reader.below 6
    let start ← Reader.byte
    let body ← Reader.rest
    let hdr := u32 0xFEEDFACF ++ u32 0x0100000C ++ u32 0 ++ u32 2 ++ u32 ncmds ++
      u32 cmds.length ++ u32 0 ++ u32 0
    let slot := marker ++ ByteArray.mk (List.replicate 4 35).toArray
    let mut data := ByteArray.mk (hdr ++ cmds).toArray ++ body
    for _ in [0:slots] do data := data ++ slot
    let ok := match normalise data with
      | .ok n => n.size ≤ data.size
      | .error _ => slots ≥ 2
    let needle := data.extract (needleAt % (data.size + 1)) (needleAt % (data.size + 1) + needleLen)
    let same := find? data needle start == findSpec? data needle start
    return expect (ok && same) fun _ => s!"normalise ok {ok}, find agrees {same}"

/-- The targets of this module. -/
def targets : List Target := [manifest, normaliseTarget]

end LeanTests.Fuzz.Manifest
