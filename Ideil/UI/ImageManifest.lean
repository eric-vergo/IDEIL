/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ImageSource
import Std.Data.HashMap
import Std.Data.HashSet

/-!
# The manifest next to a generated image

Pure. The site build of PILean writes `manifest.json` next to its figures (the trust document of
PILean, its section "The manifest"). It is one JSON object `{"format":"pilean-manifest-9","files":[
... ]}` (or one of the earlier formats of `formatNames`). Its `files` are objects with these keys:

* `path`, `format`, `bytes`, `sha256`, `fingerprint`, `module`, `decl`, `file`, `line`, `column`
  and `version`;
* as an option, `checker`, `repo`, `commit`, `standing`, `theorems` (`proves` in the earlier
  releases of PILean), `trusted` and `refused`. These give the standing of the figure
  (`ImageSource.standingOf?`). In every format but `currentFormat` the standings with theorems read
  as PILean's `unchecked`, never as `linked`;
* as an option and only in `currentFormat`, `warnings`: the warnings that the build printed for the
  figure of the file (`warningsOk`), which IDEiL does not use;
* as an option, the color pairs `darkColours` and `darkOpacities`: arrays of pairs of strings
  (`pairsOk`), which IDEiL does not use;
* for a file of a motion, its record: `kind`, `keys`, `cycle`, `captions`, `checks`, `errorsLeft`,
  `narrow` and, as an option, `stills` (`motionOf`).

`parse` reads that text as untrusted input, as PILean's own `pilean-verify` does. It is a
small JSON reader with these limits:

* nesting at most `maxDepth`;
* strings at most `maxString` bytes;
* integers of at most 15 digits;
* no repeated key in an object;
* nothing after the value.

Then `parse` checks each entry (a safe relative path, a known format, hashes of 64 lower-case
hexadecimal digits, a standing that is well formed for the format). It also checks that no path is
listed two times, and that the files of one declaration all record the same standing and checker.
In `keyedFormats` it also does these checks, as the reader of PILean does:

* each key of an entry is one of `entryKeys`;
* the record of a motion is complete and well formed (`motionOf`);
* the files of one declaration all record the same motion, or all record none;
* the files of a motion list exactly its key stills (`keyStillsOk`).

IDEiL refuses a manifest that breaks any of these as a whole.

`ImageSource.manifestVerdict` tells what such a manifest says about one image. It compares the
SHA-256 of the entry for its path with the hash of the bytes read. It compares the source record of
the entry with the one in those bytes. IDEiL checks only the form of the `bytes` and `format` of
the entry, and does not compare them with the file: the hash decides.

## Main definitions

* `Value`: the JSON values that the reader keeps.
* `Motion`: the record of a motion in an entry.
* `Entry`: one file of a manifest.
* `parse`: the entries of a manifest, or why IDEiL refuses it.
* `ImageSource.manifestVerdict`: the verdict for one image.
-/

namespace Ideil.UI

namespace ImageManifest

/-- The deepest nesting of arrays and objects that the reader reads (the bound of the reader of
PILean). -/
def maxDepth : Nat := 8

/-- The longest string that the reader reads, in bytes of UTF-8. -/
def maxString : Nat := 65536

/-- The maximum number of files that a manifest can list (the `maxManifestFiles` of PILean). -/
def maxFiles : Nat := 65536

/-- The format that PILean writes (its `manifestFormat`). It records the standings `linked`,
`linked-floating`, `partial`, `conditional` and `illustration` as PILean's check classifies the
linked theorems, with `theorems` as a JSON array of names, the libraries that the author chose to
trust (`trusted`), the mark `refused`, the checker and the build's warnings. For a file that a page
can put inline, it also has the color pairs of its theme (`darkColours` and `darkOpacities`). IDEiL
does not use them. Each file of a motion records the motion. An entry with a key that is not in
`entryKeys` is refused. -/
def currentFormat : String := "pilean-manifest-9"

/-- The format before the standing `linked-floating` and the warnings (PILean's
`richManifestFormat`), with the other keys of `currentFormat`. Its standings with theorems read as
PILean's `unchecked`. -/
def richFormat : String := "pilean-manifest-8"

/-- The formats that a manifest can name. IDEiL reads all of them, because a project can have
figures that an earlier release of PILean wrote, and the reader of PILean reads them too:

* `currentFormat` and `richFormat`;
* the format before the standing `partial` and the one before it (`pilean-manifest-5`,
  `pilean-manifest-4`), with the keys of `currentFormat`;
* the format before motions. Its other keys are ignored;
* the format with `theorems` as one string of names separated by single spaces;
* the first format, which recorded `proved` with `proves`.

In every format but `currentFormat`, the standings `linked`, `conditional` and `proved` read as
PILean's `unchecked`, and `linked-floating` is refused. In `richFormat`, `partial` reads as
`unchecked` too; in the formats before it, a checker, trusted libraries, the mark `refused` and
`partial` are refused. -/
def formatNames : List String :=
  [currentFormat, richFormat, "pilean-manifest-5", "pilean-manifest-4", "pilean-manifest-3",
    "pilean-manifest-2", "pilean-manifest-1"]

/-- The formats whose entries may have only the keys of `entryKeys`, and in which files of motions
record them. -/
def keyedFormats : List String :=
  [currentFormat, richFormat, "pilean-manifest-5", "pilean-manifest-4"]

/-- The formats in which `theorems` is a JSON array of names. In the other formats of
`formatNames`, it is one string of names separated by single spaces. -/
def arrayFormats : List String := keyedFormats ++ ["pilean-manifest-3"]

/-- The keys that an entry of a manifest in `keyedFormats` can have (the `manifestKeys` of
PILean). -/
def entryKeys : List String :=
  ["path", "format", "bytes", "sha256", "fingerprint", "module", "decl", "file", "line", "column",
    "version", "checker", "repo", "commit", "darkColours", "darkOpacities", "standing", "theorems",
    "trusted", "refused", "kind", "keys", "cycle", "captions", "checks", "errorsLeft", "narrow",
    "stills", "warnings"]

/-- A JSON value as the reader keeps it: strings, non-negative integers, arrays, objects (fields in
their order), the two booleans and `null`. -/
inductive Value where
  /-- A string. -/
  | str (s : String)
  /-- A non-negative integer of at most 15 digits. -/
  | num (n : Nat)
  /-- `true` or `false`. -/
  | bool (b : Bool)
  /-- `null`. -/
  | null
  /-- An array. -/
  | arr (items : Array Value)
  /-- An object: its fields in order, with no key two times. -/
  | obj (fields : Array (String × Value))
deriving Inhabited

/-- The state of the reader: the input and the position. -/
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

/-- A string after its opening quote, to its closing quote. It has the JSON escapes, no control
character, valid UTF-8, and at most `maxString` bytes. -/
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

/-- A non-negative integer: at most 15 digits, no leading zero, no sign, fraction or exponent. -/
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
    | some 0x74 => word "true"; return .bool true
    | some 0x66 => word "false"; return .bool false
    | some 0x6E => word "null"; return .null
    | some c => if 0x30 ≤ c && c ≤ 0x39 then return .num (← num) else throw "an unexpected byte"
    | none => throw "an empty value"

/-- The JSON value that `b` holds, with whitespace around it and nothing else. If it is not one
that the reader accepts, the reason why. -/
def readValue (b : ByteArray) : Except String Value := do
  let (v, i) ← ((do let v ← value maxDepth; ws; return v : M Value).run b).run 0
  if i != b.size then throw "something after the value"
  return v

/-- The record of a motion in an entry of a manifest in `currentFormat` (the `MotionSummary` of
PILean). Every file of a motion has it. IDEiL checks its form and that the files of the motion agree
with it (`parse`), but does not show it. -/
structure Motion where
  /-- The number of key frames: at least one. -/
  keys : Nat
  /-- The length of one cycle in seconds, as written: `n`, or `n/d` in lowest terms
  (`cycleOk`). -/
  cycle : String
  /-- The number of captions. -/
  captions : Nat
  /-- The level at which the checks of the motion were applied: `fail`, `warn` or `ignore`. -/
  checks : String
  /-- The number of problems that the level `fail` treats as errors and that did not stop the
  motion: `0` at `fail`. -/
  errorsLeft : Nat
  /-- True if the motion has a narrow rendition (files with the suffix `-narrow`). -/
  narrow : Bool
  /-- The keys that are stills, when some key is not one (`stillsOk`). It is none when every key is
  a still. -/
  stills : Option (Array Nat) := none
deriving Repr, BEq, Inhabited

/-- One file that a manifest lists. -/
structure Entry where
  /-- The file below the folder of the manifest, with `/` as separator. -/
  path : String
  /-- `svg`, `png`, `apng`, `gif` or `pdf`. PILean writes a PDF next to the SVG and PNG of a figure.
  The image tab shows none, but the manifest lists it with the others. -/
  format : String
  /-- The size of the file in bytes. -/
  bytes : Nat
  /-- The SHA-256 of its bytes: 64 lower-case hexadecimal digits. -/
  sha256 : String
  /-- The fingerprint recorded in the file. -/
  fingerprint : String
  /-- The module of the source record. -/
  module : String
  /-- The declaration of the source record. -/
  decl : String
  /-- The file of the source record. -/
  file : String
  /-- The line of the source record. -/
  line : Nat
  /-- The column of the source record. -/
  column : Nat
  /-- The PILean version that wrote it. -/
  version : String
  /-- The repository, if the build got one. -/
  repo : Option String := none
  /-- The commit, if the build got one. -/
  commit : Option String := none
  /-- The standing recorded for the file (`standing`, `theorems` or `proves`, `trusted`,
  `refused`), if there is one. -/
  standing : Option Standing := none
  /-- The checker that the entry names (only in `keyedFormats`, and only in `currentFormat` and
  `richFormat` without refusal). -/
  checker : Option String := none
  /-- The record of the motion that the file is part of, if it is part of one (only in
  `keyedFormats`). -/
  motion : Option Motion := none
deriving Repr, BEq, Inhabited

/-- True if `s` is 64 lower-case hexadecimal digits. -/
def isHash (s : String) : Bool :=
  s.length == 64 && s.all fun c => ('0' ≤ c && c ≤ '9') || ('a' ≤ c && c ≤ 'f')

/-- True if `p` is a path that PILean writes. Such a path is not empty and has at most 1024 bytes.
It has only ASCII letters, digits, `.`, `_`, `-` and `/`. No component is empty, `.` or `..`, so it
is not absolute and never goes up. -/
def safePath (p : String) : Bool :=
  !p.isEmpty && p.utf8ByteSize ≤ 1024 &&
    p.all (fun c => c.isAlphanum || c == '.' || c == '_' || c == '-' || c == '/') &&
    (p.splitOn "/").all fun c => !c.isEmpty && c != "." && c != ".."

/-- The value of key `k` in `fields`. -/
def field? (fields : Array (String × Value)) (k : String) : Option Value :=
  (fields.find? (·.1 == k)).map (·.2)

/-- The record of a motion in the fields `fs` of an entry in `keyedFormats`, or why it is not
well formed. It is none when the entry has none of the keys of a motion. Otherwise these must hold:

* `kind` is `motion`;
* `keys` (at least one), `captions` and `errorsLeft` are numbers;
* `cycle` is a string that `ImageSource.cycleOk` accepts;
* `checks` is `fail`, `warn` or `ignore`, and `errorsLeft` is `0` at `fail`;
* `narrow` is a boolean;
* `stills`, if it is there, is an array of numbers that `ImageSource.stillsOk` accepts. -/
def motionOf (fs : Array (String × Value)) : Except String (Option Motion) := do
  let f := field? fs
  match f "kind", (f "keys", f "cycle", f "captions"), (f "checks", f "errorsLeft", f "narrow") with
  | none, (none, none, none), (none, none, none) =>
    if (f "stills").isSome then throw "the key stills without a motion"
    return none
  | some (.str "motion"), (some (.num keys), some (.str cycle), some (.num captions)),
      (some (.str checks), some (.num errorsLeft), some (.bool narrow)) =>
    if keys == 0 then throw "a motion without a key"
    if !ImageSource.cycleOk cycle then throw "a cycle that is not n or n/d in lowest terms"
    if !["fail", "warn", "ignore"].contains checks then throw "an unknown check level"
    if checks == "fail" && errorsLeft != 0 then throw "an error left at the check level fail"
    let stills ← match f "stills" with
      | none => pure none
      | some (.arr xs) =>
        let ks ← xs.mapM fun | .num k => pure k | _ => throw "a still that is not a number"
        if !ImageSource.stillsOk keys ks then throw "stills that are not some of the keys, in order"
        pure (some ks)
      | some _ => throw "the key stills must be an array"
    return some { keys, cycle, captions, checks, errorsLeft, narrow, stills }
  | _, _, _ => throw "the record of a motion is not complete or has a value of the wrong kind"

/-- The stem and the key of the path of a key still, `X-key-k.svg` or `X-key-k.png` (`k` a decimal
number without a leading zero; `X` can end in `-narrow`). It is none for another path. -/
def keyStillOf? (path : String) : Option (String × Nat) := do
  let base ← if path.endsWith ".svg" || path.endsWith ".png" then
      some (path.dropEnd 4).toString else none
  let parts := base.splitOn "-key-"
  let k ← parts.getLast?
  if parts.length < 2 || k.isEmpty || !k.all Char.isDigit || (k.length > 1 && k.startsWith "0")
    then none
  return ("-key-".intercalate parts.dropLast, ← k.toNat?)

/-- True if the entries `es` of one declaration, whose files record the motion `mo`, list the files
of `mo` as PILean writes them (its `motionKeyProblem?`):

* the key stills of one stem `X`: the SVG and the PNG of each key from `0` to `keys - 1`, or of each
  key in `stills`, and no other key still;
* the animated SVG `X.svg`;
* exactly when `narrow` is true, the same files for the stem `X-narrow`.

The work is linear in the number of entries, also for a large `keys`. -/
def keyStillsOk (mo : Motion) (es : Array Entry) : Bool := Id.run do
  let stills := es.filterMap fun e => (keyStillOf? e.path).map fun (s, k) => (s, k, e.format)
  let stems := (stills.foldl (fun (h : Std.HashSet String) x => h.insert x.1) {}).toList
  let mains := stems.filter (!·.endsWith "-narrow")
  let narrows := stems.filter (·.endsWith "-narrow")
  let some main := mains.head? | return false
  if mains.length != 1 then return false
  if narrows != (if mo.narrow then [main ++ "-narrow"] else []) then return false
  let paths := es.foldl (fun (h : Std.HashSet String) e => h.insert e.path) {}
  if !stems.all fun stem => paths.contains (stem ++ ".svg") then return false
  let count := match mo.stills with | some ks => ks.size | none => mo.keys
  stems.all fun stem =>
    let have_ := stills.filter (·.1 == stem)
    -- the files of a stem are those of distinct paths; with as many as wanted, each wanted file
    -- there means no other one is
    have_.size == 2 * count &&
      let got := have_.foldl (fun (h : Std.HashSet (Nat × String)) (_, k, f) => h.insert (k, f)) {}
      let keys := match mo.stills with | some ks => ks.toList | none => List.range mo.keys
      keys.all fun k => got.contains (k, "svg") && got.contains (k, "png")

/-- True if the value `v` of the key `darkColours` or `darkOpacities` is an array of pairs of
strings, as PILean's reader requires in every format. -/
def pairsOk (v : Value) : Bool :=
  match v with
  | .arr xs => xs.all fun | .arr #[.str _, .str _] => true | _ => false
  | _ => false

/-- The most warnings of one entry (PILean's `maxManifestWarnings`). -/
def maxWarnings : Nat := 64

/-- True if the value `v` of the key `warnings` is an array of at most `maxWarnings` strings, each
at most `ImageSource.maxField` bytes of characters that XML can carry, as PILean's reader requires.
-/
def warningsOk (v : Value) : Bool :=
  match v with
  | .arr xs => xs.size ≤ maxWarnings && xs.all fun
    | .str w => w.utf8ByteSize ≤ ImageSource.maxField && w.all ImageSource.xmlChar
    | _ => false
  | _ => false

/-- The entry that an object describes in the manifest format `format` (see the module docstring),
or why there is none. -/
def Entry.ofFields (fs : Array (String × Value)) (format : String := currentFormat) :
    Except String Entry := do
  let keyed := keyedFormats.contains format
  let older := format != currentFormat
  let rich := format == richFormat
  if keyed then
    if let some (k, _) := fs.find? (!entryKeys.contains ·.1) then
      throw s!"the key {k} is not one of this format"
  for k in ["darkColours", "darkOpacities"] do
    if let some v := field? fs k then
      if !pairsOk v then throw s!"the key {k} must be an array of pairs of strings"
  if let some v := field? fs "warnings" then
    if older then throw "the key warnings is not one of this format"
    if !warningsOk v then throw "the key warnings must be an array of short strings"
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
      let current := arrayFormats.contains format
      let theorems ← if current then
          match field? fs "theorems" with
          | none => pure none
          | some (.arr vs) =>
            let names ← vs.mapM fun | .str n => pure n | _ => throw "a theorem that is not a string"
            if names.any (·.isEmpty) then throw "an empty theorem name"
            if names.any (!·.all ImageSource.xmlChar) then
              throw "a theorem name with a character that XML cannot carry"
            pure (some (ImageSource.encodeList names))
          | _ => throw "the key theorems must be an array in this format"
        else opt "theorems"
      if current && (field? fs "proves").isSome then throw "the key proves in the current format"
      -- the libraries that the author chose to trust and the mark `refused`: read in the keyed
      -- formats only (the others ignore them, as PILean's reader does)
      let trusted ← if !keyed then pure none else match field? fs "trusted" with
        | none => pure none
        | some (.arr vs) =>
          let names ← vs.mapM fun | .str n => pure n | _ => throw "a library that is not a string"
          if names.any (·.isEmpty) then throw "an empty library name"
          if names.any (!·.all ImageSource.xmlChar) then
            throw "a library name with a character that XML cannot carry"
          pure (some (ImageSource.encodeList names))
        | _ => throw "the key trusted must be an array"
      let refused ← if !keyed then pure none else match field? fs "refused" with
        | none => pure none
        | some (.bool true) => pure (some "true")
        | _ => throw "the key refused must be true when it is there"
      match ImageSource.standingOf? (← opt "standing") theorems (← opt "proves") trusted refused
          older (oldForm := !current) (rich := rich) with
      | some st => pure st
      | none => throw "a standing that is not well formed",
    checker := ← if keyed then opt "checker" else pure none,
    motion := ← if keyed then motionOf fs else pure none }
  if let some c := e.checker then
    if !isHash c then throw "a checker that is not 64 hex digits"
    if older && !rich then throw "a checker in a manifest of an older format"
  if !ImageSource.nameShape e.decl then throw "a declaration that does not have the shape of a name"
  if !safePath e.path then throw "a path that is not a safe relative path"
  if !["svg", "png", "apng", "gif", "pdf"].contains e.format then throw "an unknown format"
  if !isHash e.sha256 || !isHash e.fingerprint then throw "a hash that is not 64 hex digits"
  return e

/-- The entries of a manifest. Its text must be one JSON object with a `format` of `formatNames` and
a `files` array. That array has at most `maxFiles` objects that `Entry.ofFields` accepts, with no
path two times. The files of one declaration (its module and name) all record the same standing
and checker. In `keyedFormats`, they all record the same motion or none, and the files of a motion
are those that `keyStillsOk` asks for. IDEiL refuses all other text as a whole, with the
reason. -/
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
  let mut decls : Std.HashMap (String × String) (Array Entry) := {}
  for f in files do
    let .obj fs := f | throw "a file that is not an object"
    let e ← Entry.ofFields fs format
    if seen.contains e.path then throw s!"the path {e.path} is listed twice"
    seen := seen.insert e.path
    out := out.push e
    decls := decls.alter (e.module, e.decl) fun es => some ((es.getD #[]).push e)
  for (_, es) in decls.toList do
    let some first := es[0]? | continue
    if !es.all fun e => e.standing == first.standing && e.checker == first.checker then
      throw s!"the files of {first.decl} do not all record the same standing and checker"
    if !es.all (·.motion == first.motion) then
      throw s!"the files of {first.decl} do not all record the same motion"
    if let some mo := first.motion then
      if !keyStillsOk mo es then
        throw s!"the files of {first.decl} are not the key stills of its motion"
  return out

/-- True if the source record of the entry is the one read from the image. This is true when these
agree:

* each field that the record of the image carries;
* the fingerprint, the repository and the commit as both have them;
* the standing with its theorems, trusted libraries and mark;
* the checker. -/
def Entry.agrees (e : Entry) (s : ImageSource) : Bool :=
  e.module == s.module && e.decl == s.decl && e.file == s.file && e.line == s.line &&
    e.column == s.column && e.version == s.version && some e.fingerprint == s.fingerprint &&
    e.repo == s.repo && e.commit == s.commit && e.standing == s.standing && e.checker == s.checker

end ImageManifest

/-- What the manifest `m` (its bytes) says about the image at `rel`. `rel` is relative to the
folder of the manifest, with `/` as separator. The bytes of the image hash to `sha` (lower-case
hexadecimal) and carry the record `src`. The verdict is one of these:

* `verified` when an entry lists `rel` with that hash and the same source record;
* `differs` when it lists the hash with a different record;
* `stale` with a different hash;
* `notListed` when no entry names `rel`. This is also the verdict when `rel` is not a path that
  PILean writes. It is also the verdict when the file is not a manifest of PILean (its text does not
  start as PILean writes one);
* `invalid` when it starts as one of PILean and `ImageManifest.parse` refuses it. -/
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
