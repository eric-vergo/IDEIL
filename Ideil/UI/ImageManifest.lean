/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ImageSource
import Std.Data.HashSet

/-!
# The manifest beside a generated image

Pure. PILean's site build writes `manifest.json` beside its figures (PILean's trust document, its
section "The manifest"): one JSON object `{"format":"pilean-manifest-2","files":[ ... ]}` (or
`pilean-manifest-1`, its earlier format; `formatNames`) whose
`files` are objects with the keys `path`, `format`, `bytes`, `sha256`, `fingerprint`, `module`,
`decl`, `file`, `line`, `column`, `version` and optionally `repo`, `commit`, `standing` and
`theorems` (`proves` in PILean's earlier releases; the figure's standing,
`ImageSource.standingOf?`). `parse` reads that
text as untrusted input, the way PILean's own `pilean-verify` does: a small bounded JSON reader
(nesting at most `maxDepth`, strings at most `maxString` bytes, integers of at most 15 digits, no
repeated key in an object, nothing after the value), then every entry checked (a safe relative path,
a known format, hashes of 64 lower-case hexadecimal digits) and no path listed twice. A manifest
that breaks any of these is refused as a whole.

`ImageSource.manifestVerdict` says what such a manifest says about one image: the entry for its
path, its SHA-256 compared with the hash of the bytes read, and the entry's source record compared
with the one in those bytes. The entry's `bytes` and `format` are checked for their form only and
not compared with the file: the hash decides.

## Main definitions

* `Value`: the JSON values the reader keeps.
* `Entry`: one file of a manifest.
* `parse`: a manifest's entries, or why it is refused.
* `ImageSource.manifestVerdict`: the verdict for one image.
-/

namespace Ideil.UI

namespace ImageManifest

/-- The deepest nesting of arrays and objects read (PILean's reader's bound). -/
def maxDepth : Nat := 8

/-- The longest string read, in bytes of UTF-8. -/
def maxString : Nat := 65536

/-- The most files a manifest may list (PILean's `maxManifestFiles`). -/
def maxFiles : Nat := 65536

/-- The formats a manifest may name: PILean's current one, which records the standing as `linked`
with `theorems` as a JSON array of names (and, for a file a page can put inline, its theme's colour
pairs, `darkColours` and `darkOpacities`, which IDEiL does not read); the one before, with
`theorems` one string of names separated by single spaces; and the first, which recorded `proved`
with `proves`. -/
def formatNames : List String := ["pilean-manifest-3", "pilean-manifest-2", "pilean-manifest-1"]

/-- A JSON value as the reader keeps it: strings, non-negative integers, arrays, objects (fields
in their order), and `true`, `false`, `null` alike. -/
inductive Value where
  /-- A string. -/
  | str (s : String)
  /-- A non-negative integer of at most 15 digits. -/
  | num (n : Nat)
  /-- `true`, `false` or `null`. -/
  | lit
  /-- An array. -/
  | arr (items : Array Value)
  /-- An object: its fields in order, no key twice. -/
  | obj (fields : Array (String × Value))
deriving Inhabited

/-- The reader's state: the input and the position. -/
private abbrev M := ReaderT ByteArray (StateT Nat (Except String))

private def peek : M (Option UInt8) := do
  let b ← read
  let i ← get
  return if h : i < b.size then some b[i] else none

private def bump : M Unit := modify (· + 1)

private def ws : M Unit := do
  for _ in [0:(← read).size] do
    match ← peek with
    | some 0x20 | some 0x09 | some 0x0A | some 0x0D => bump
    | _ => return

private def expect (c : UInt8) : M Unit := do
  ws
  if (← peek) == some c then bump else throw s!"expected '{Char.ofNat c.toNat}'"

private def hexVal (c : UInt8) : Option Nat :=
  if 0x30 ≤ c && c ≤ 0x39 then some (c - 0x30).toNat
  else if 0x61 ≤ c && c ≤ 0x66 then some (c - 0x61 + 10).toNat
  else if 0x41 ≤ c && c ≤ 0x46 then some (c - 0x41 + 10).toNat
  else none

private def hex4 : M Nat := do
  let mut v := 0
  for _ in [0:4] do
    let some c ← peek | throw "a truncated escape"
    let some d := hexVal c | throw "a bad escape"
    v := v * 16 + d
    bump
  return v

/-- A string after its opening quote, to its closing quote: JSON's escapes, no control
character, valid UTF-8, at most `maxString` bytes. -/
private def str : M String := do
  let mut out := ByteArray.empty
  for _ in [0:(← read).size] do
    let some c ← peek | throw "an unterminated string"
    bump
    if c == 0x22 then
      return (← (String.fromUTF8? out).getDM (throw "a string that is not UTF-8"))
    if c < 0x20 then throw "a control character in a string"
    if out.size > maxString then throw "a string over the cap"
    if c != 0x5C then
      out := out.push c
      continue
    let some e ← peek | throw "a truncated escape"
    bump
    let simple : Option UInt8 := match e with
      | 0x22 => some 0x22 | 0x5C => some 0x5C | 0x2F => some 0x2F | 0x62 => some 0x08
      | 0x66 => some 0x0C | 0x6E => some 0x0A | 0x72 => some 0x0D | 0x74 => some 0x09
      | _ => none
    if let some x := simple then
      out := out.push x
      continue
    if e != 0x75 then throw "a bad escape"
    let u ← hex4
    let cp ← if 0xD800 ≤ u && u ≤ 0xDBFF then do
        if (← peek) != some 0x5C then throw "a lone surrogate"
        bump
        if (← peek) != some 0x75 then throw "a lone surrogate"
        bump
        let lo ← hex4
        if !(0xDC00 ≤ lo && lo ≤ 0xDFFF) then throw "a lone surrogate"
        pure (0x10000 + (u - 0xD800) * 1024 + (lo - 0xDC00))
      else if 0xDC00 ≤ u && u ≤ 0xDFFF then throw "a lone surrogate"
      else pure u
    out := out ++ (Char.ofNat cp).toString.toUTF8
  throw "an unterminated string"

/-- A non-negative integer: at most 15 digits, no leading zero, no sign, fraction or
exponent. -/
private def num : M Nat := do
  let mut v := 0
  let mut n := 0
  for _ in [0:16] do
    match ← peek with
    | some c =>
      if 0x30 ≤ c && c ≤ 0x39 then
        if n == 1 && v == 0 then throw "a number with a leading zero"
        v := v * 10 + (c - 0x30).toNat
        n := n + 1
        bump
      else break
    | none => break
  if n == 0 || n > 15 then throw "a number of more than 15 digits"
  match ← peek with
  | some 0x2E | some 0x65 | some 0x45 => throw "a number that is not an integer"
  | _ => return v

private def word (w : String) : M Unit := do
  for c in w.toUTF8.toList do
    if (← peek) != some c then throw "an unknown literal"
    bump

/-- A value nested at most `depth` more levels. -/
private def value : Nat → M Value
  | 0 => throw "nested too deeply"
  | depth + 1 => do
    ws
    match ← peek with
    | some 0x22 => bump; return .str (← str)
    | some 0x7B =>
      bump
      let mut fields : Array (String × Value) := #[]
      let mut keys : Std.HashSet String := {}
      ws
      if (← peek) == some 0x7D then bump; return .obj fields
      for _ in [0:(← read).size] do
        expect 0x22
        let k ← str
        if keys.contains k then throw s!"the key {k} is repeated"
        keys := keys.insert k
        expect 0x3A
        fields := fields.push (k, ← value depth)
        ws
        match ← peek with
        | some 0x2C => bump
        | some 0x7D => bump; return .obj fields
        | _ => throw "expected ',' or '}'"
      throw "an unterminated object"
    | some 0x5B =>
      bump
      let mut items : Array Value := #[]
      ws
      if (← peek) == some 0x5D then bump; return .arr items
      for _ in [0:(← read).size] do
        items := items.push (← value depth)
        if items.size > maxFiles then throw "too many items"
        ws
        match ← peek with
        | some 0x2C => bump
        | some 0x5D => bump; return .arr items
        | _ => throw "expected ',' or ']'"
      throw "an unterminated array"
    | some 0x74 => word "true"; return .lit
    | some 0x66 => word "false"; return .lit
    | some 0x6E => word "null"; return .lit
    | some c => if 0x30 ≤ c && c ≤ 0x39 then return .num (← num) else throw "an unexpected byte"
    | none => throw "an empty value"

/-- The JSON value `b` holds, whitespace around it and nothing else; why not, when it is not one
the reader accepts. -/
def readValue (b : ByteArray) : Except String Value := do
  let (v, i) ← ((do let v ← value maxDepth; ws; return v : M Value).run b).run 0
  if i != b.size then throw "something after the value"
  return v

/-- One file a manifest lists. -/
structure Entry where
  /-- The file below the manifest's folder, `/` as separator. -/
  path : String
  /-- `svg`, `png`, `apng`, `gif` or `pdf` (PILean writes a PDF beside a figure's SVG and PNG;
  the image tab shows none, but the manifest lists it with the others). -/
  format : String
  /-- The file's size in bytes. -/
  bytes : Nat
  /-- The SHA-256 of its bytes: 64 lower-case hexadecimal digits. -/
  sha256 : String
  /-- The fingerprint recorded in the file. -/
  fingerprint : String
  /-- The source record's module. -/
  module : String
  /-- The source record's declaration. -/
  decl : String
  /-- The source record's file. -/
  file : String
  /-- The source record's line. -/
  line : Nat
  /-- The source record's column. -/
  column : Nat
  /-- The PILean version that wrote it. -/
  version : String
  /-- The repository, if the build was given one. -/
  repo : Option String := none
  /-- The commit, if the build was given one. -/
  commit : Option String := none
  /-- The standing recorded for the file (`standing`, `theorems` or `proves`), if any. -/
  standing : Option Standing := none
deriving Repr, BEq, Inhabited

/-- Whether `s` is 64 lower-case hexadecimal digits. -/
def isHash (s : String) : Bool :=
  s.length == 64 && s.all fun c => ('0' ≤ c && c ≤ '9') || ('a' ≤ c && c ≤ 'f')

/-- Whether `p` is a path PILean writes: not empty, at most 1024 bytes, only ASCII letters,
digits, `.`, `_`, `-` and `/`, no component empty, `.` or `..` (so not absolute and never
climbing). -/
def safePath (p : String) : Bool :=
  !p.isEmpty && p.utf8ByteSize ≤ 1024 &&
    p.all (fun c => c.isAlphanum || c == '.' || c == '_' || c == '-' || c == '/') &&
    (p.splitOn "/").all fun c => !c.isEmpty && c != "." && c != ".."

/-- The value of key `k` among `fields`. -/
def field? (fields : Array (String × Value)) (k : String) : Option Value :=
  (fields.find? (·.1 == k)).map (·.2)

/-- The entry an object describes (see the module docstring), or why not. -/
def Entry.ofFields (fs : Array (String × Value)) (format : String := "pilean-manifest-3") :
    Except String Entry := do
  let str (k : String) : Except String String := match field? fs k with
    | some (.str s) => pure s
    | _ => throw s!"the key {k} must be a string"
  let num (k : String) : Except String Nat := match field? fs k with
    | some (.num n) => pure n
    | _ => throw s!"the key {k} must be a number"
  let opt (k : String) : Except String (Option String) := match field? fs k with
    | none => pure none
    | some (.str s) => pure (some s)
    | _ => throw s!"the key {k} must be a string"
  let e : Entry := {
    path := (← str "path"), format := (← str "format"), bytes := (← num "bytes"),
    sha256 := (← str "sha256"), fingerprint := (← str "fingerprint"),
    module := (← str "module"), decl := (← str "decl"), file := (← str "file"),
    line := (← num "line"), column := (← num "column"), version := (← str "version"),
    repo := (← opt "repo"), commit := (← opt "commit"),
    standing := ← do
      -- the theorems: a JSON array of strings in the current format (taken into the record's
      -- list form, which reads back exactly), one string of names separated by single spaces in
      -- the earlier ones (under `proves` in the first)
      let current := format == "pilean-manifest-3"
      let theorems ← if current then
          match field? fs "theorems" with
          | none => pure none
          | some (.arr vs) =>
            let names ← vs.mapM fun | .str n => pure n | _ => throw "a theorem that is not a string"
            if names.any (·.isEmpty) then throw "an empty theorem name"
            pure (some (ImageSource.encodeList names))
          | _ => throw "the key theorems must be an array in this format"
        else opt "theorems"
      if current && (field? fs "proves").isSome then throw "the key proves in the current format"
      match ImageSource.standingOf? (← opt "standing") theorems (← opt "proves")
          (oldForm := !current) with
      | some st => pure st
      | none => throw "a standing that is not well formed" }
  if !safePath e.path then throw "a path that is not a safe relative path"
  if !["svg", "png", "apng", "gif", "pdf"].contains e.format then throw "an unknown format"
  if !isHash e.sha256 || !isHash e.fingerprint then throw "a hash that is not 64 hex digits"
  return e

/-- A manifest's entries: its text must be one JSON object with a `format` of `formatNames` and a
`files` array of at most `maxFiles` objects that `Entry.ofFields` accepts, with no path twice;
anything else is refused as a whole, with the reason. -/
def parse (b : ByteArray) : Except String (Array Entry) := do
  let .obj top ← readValue b | throw "the manifest is not an object"
  let format ← match field? top "format" with
    | some (.str f) =>
      if !formatNames.contains f then throw s!"unknown manifest format {f}" else pure f
    | _ => throw "the manifest has no format"
  let some (.arr files) := field? top "files" | throw "the manifest has no files list"
  if files.size > maxFiles then throw "the manifest lists too many files"
  let mut out : Array Entry := #[]
  let mut seen : Std.HashSet String := {}
  for f in files do
    let .obj fs := f | throw "a file that is not an object"
    let e ← Entry.ofFields fs format
    if seen.contains e.path then throw s!"the path {e.path} is listed twice"
    seen := seen.insert e.path
    out := out.push e
  return out

/-- Whether the entry's source record is the one read from the image: every field the image's
record carries, the fingerprint, the repository and commit as both have them, and the standing
with its theorems. -/
def Entry.agrees (e : Entry) (s : ImageSource) : Bool :=
  e.module == s.module && e.decl == s.decl && e.file == s.file && e.line == s.line &&
    e.column == s.column && e.version == s.version && some e.fingerprint == s.fingerprint &&
    e.repo == s.repo && e.commit == s.commit && e.standing == s.standing

end ImageManifest

/-- What the manifest `m` (its bytes) says about the image at `rel` (relative to the manifest's
folder, `/` as separator) whose bytes hash to `sha` (lower-case hexadecimal) and carry the record
`src`: `verified` when an entry lists `rel` with that hash and the same source record, `differs`
when it lists the hash with another record, `stale` with another hash, `notListed` when no entry
names `rel` (or `rel` is no path PILean writes, or the file is not PILean's manifest at all: its
text does not start as PILean writes one), `invalid` when it starts as PILean's and
`ImageManifest.parse` refuses it. -/
def ImageSource.manifestVerdict (m : ByteArray) (rel sha : String) (src : ImageSource) :
    ManifestVerdict :=
  let named (f : String) : Bool :=
    let head := s!"\{\"format\":\"{f}\"".toUTF8
    m.size ≥ head.size && (m.extract 0 head.size).toList == head.toList
  if !ImageManifest.formatNames.any named then .notListed
  else if !ImageManifest.safePath rel then .notListed
  else match ImageManifest.parse m with
    | .error _ => .invalid
    | .ok es => match es.find? (·.path == rel) with
      | none => .notListed
      | some e =>
        if e.sha256 != sha then .stale else if e.agrees src then .verified else .differs

end Ideil.UI
