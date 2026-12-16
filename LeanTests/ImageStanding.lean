/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ImageSource
import PILean.Trust.Provenance
import PILean.Trust.Figure
import PILean.Trust.Manifest

/-!
# The standing of a figure as its file and its manifest record it

Checks for the standing that `Ideil.UI.ImageSource` and `Ideil.UI.ImageManifest` read from PILean's
records: the record format `pilean-record-6` with its labels `linked`, `linked-floating`, `partial`,
`conditional` and `illustration` (with the mark `refused`), the libraries that the author chose to
trust and the checker; a record of an older format (`pilean-record-5`, `pilean-record-2`, or no key
`record`), whose `linked`, `conditional`, `proved` and `partial` read as the weaker label "unchecked
under the present rules", never as `linked`; malformed and hostile records, which give no record at
all; the image tab's row, which says each label as the build's claim in PILean's words; and the
manifest formats `pilean-manifest-9` (read), `-8`, `-5` and `-4` (an older format), with their
refusals. The reader is held to PILean's own (`PILean.Trust.Source.read?` at the pinned revision) on
every combination of a set of values of the keys of a standing, and IDEiL's words to PILean's
definitions of them.
-/

namespace LeanTests.ImageStanding

open Ideil.UI
open LeanTests.Support (Check)
open LeanTests.ImageSource (pngWith good)

/-- A checker identity: 64 lower-case hexadecimal digits. -/
def checker : String := String.ofList (List.replicate 64 'c')

/-- The fields of a record of the present format with the standing `standing` and `rest`. -/
def present (standing : String) (rest : List (String × String) := []) : List (String × String) :=
  good ++ [("record", "pilean-record-6"), ("checker", checker), ("standing", standing)] ++ rest

/-- The record of the PNG with the fields `fs`. -/
def recordOf (fs : List (String × String)) : Option ImageSource := ImageSource.read? (pngWith fs)

/-- The image tab's words for the standing of the record of the fields `fs` on one line, or `""`
when there is no record or no standing. -/
def rowOf (fs : List (String × String)) : String :=
  (((recordOf fs).bind (·.standing)).map (·.text)).getD ""

/-- True if `s` contains `t`. -/
def has (s t : String) : Bool := (s.splitOn t).length > 1

/-- The standing that PILean's reader gives the PNG `b`, in IDEiL's terms, or `none` when PILean
refuses the record (`some none`: a record without a standing). -/
def pileanStanding (b : ByteArray) : Option (Option Standing) :=
  match PILean.Trust.Source.read? b with
  | .error _ => none
  | .ok src =>
    let tr := src.trusted.getD #[]
    match src.standing, src.theorems with
    | none, _ => some none
    | some "illustration", _ => some (some (.illustration src.refused))
    | some "linked", some ts => some (some (.linked ts tr))
    | some "linked-floating", some ts => some (some (.linkedFloating ts tr))
    | some "partial", some ts => some (some (.partialStatement ts tr))
    | some "conditional", some ts => some (some (.conditional ts tr))
    | some "unchecked", some ts => some (some (.unchecked ts tr))
    | some _, _ => some (some (.illustration true)) -- never given: makes the comparison fail

/-- Every combination of a value (or none) for each key of a standing, beside the required keys. -/
def combinations : List (List (String × String)) := Id.run do
  let opt (k : String) (vs : List String) : List (List (String × String)) :=
    [] :: vs.map fun v => [(k, v)]
  let pools := [opt "record" ["pilean-record-6", "pilean-record-5", "pilean-record-2",
      "pilean-record-90"],
    opt "checker" [checker, "C0FFEE"],
    opt "standing" ["linked", "linked-floating", "partial", "conditional", "illustration", "proved",
      "unchecked", "verified"],
    opt "theorems" ["[A.f]", "A.f B.g", "[]", "[a,a]"],
    opt "proves" ["A.f"],
    opt "trusted" ["[Mathlib (package mathlib)]", "[x,x]"],
    opt "refused" ["true", "yes"]]
  return pools.foldl (fun acc pool => acc.flatMap fun fs => pool.map (fs ++ ·)) [[]]

/-- A small linear congruential generator. -/
def nextSeed (s : Nat) : Nat := (s * 6364136223846793005 + 1442695040888963407) % (2 ^ 64)

/-- The element of `xs` that the state `s` chooses. -/
def chosen {α} [Inhabited α] (xs : Array α) (s : Nat) : α := xs[(s / 65536) % xs.size]!

/-- Records to start a generated record from: one for each label, in the present and the older
formats. -/
def baseRecords : Array (List (String × Option String)) :=
  let r (record chk standing theorems proves trusted refused : Option String) :=
    [("record", record), ("checker", chk), ("standing", standing), ("theorems", theorems),
      ("proves", proves), ("trusted", trusted), ("refused", refused)]
  let six := some "pilean-record-6"
  let five := some "pilean-record-5"
  #[r six (some checker) (some "linked") (some "[A.f]") none none none,
    r six (some checker) (some "linked-floating") (some "[A.f]") none none none,
    r five (some checker) (some "linked") (some "[A.f]") none none none,
    r five (some checker) (some "partial") (some "[A.f]") none (some "[Mathlib (package mathlib)]")
      none,
    r six none (some "partial") (some "[A.f,B.g]") none (some "[Mathlib (package mathlib)]") none,
    r six (some checker) (some "conditional") (some "[A.f]") none none none,
    r six (some checker) (some "illustration") none none none (some "true"),
    r (some "pilean-record-2") none (some "linked") (some "[A.f]") none none none,
    r none none (some "proved") none (some "A.f") none none,
    r none none (some "linked") (some "A.f B.g") none none none,
    r none none none none none none none]

/-- The values that a generated record can give the key `k` in place of its base value: well
formed ones, and the classes of malformed ones (another case, white space, a missing or doubled
bracket, an escape that is not PILean's, U+007F as it is and as an escape, a name that starts
with `[` in the form with spaces). -/
def valuePool (k : String) : Array (Option String) :=
  match k with
  | "record" => #[none, some "pilean-record-6", some "pilean-record-5", some "pilean-record-2",
      some "pilean-record-4",
      some "pilean-record-7", some "Pilean-record-5", some "pilean-record-6 ", some "",
      some "pilean-record-1", some "pilean-record-3"]
  | "checker" => #[none, some checker, some (checker.map Char.toUpper), some "",
      some (checker ++ "c")]
  | "standing" => #[none, some "linked", some "linked-floating", some "linked-",
      some "Linked-floating", some "linked-floating ", some "linked floating", some "partial",
      some "conditional", some "illustration",
      some "proved", some "unchecked", some "Linked", some "linked ", some " linked", some "",
      some "LINKED", some "verified", some "linked\n", some "partialStatement"]
  | "theorems" => #[none, some "[A.f]", some "A.f", some "A.f B.g", some "[A.f,B.g]", some "[]",
      some "[", some "]", some "[A.f,]", some "[A%2Cb]", some "[A%2cb]", some "[A%41]",
      some "[A b]", some "[«a b»]", some "A.f  B.g", some " A.f", some "[A.f] ", some "[A.f,A.f]",
      some "A.f A.f", some "[%5B]", some "[a‮b]", some "[a\tb]", some "[a%09b]", some "[[A.f]]",
      some "", some "[A.f]x", some "A.f\nB", some "[A.f\n]", some "[%]", some "[%0]",
      some "[a%7Fb]", some "[a\u007Fb]", some "[A.f B.g]", some "[A.f, B.g]", some "A.f [B.g]",
      some "[A.f]\u00A0", some "A.f\u00A0B.g", some "[a%5Cb]", some "[a\\b]", some "[a%25b]",
      some "[a%2Cb,c]", some "[«a%2C b»,c]"]
  | "proves" => #[none, none, none, some "A.f", some "[A.f]", some "", some "A.f B.g",
      some "[A.f B.g", some "A.f [x]"]
  | "trusted" => #[none, none, some "[Mathlib (package mathlib)]", some "Mathlib", some "[]",
      some "[a,a]", some "[a b]", some "", some "[A (package a),B (package b)]", some "[a%7Fb]",
      some "A B"]
  | _ => #[none, none, none, some "true", some "false", some "True", some ""]

/-- A generated record: a base record with each key, one time in five, given a value of its
`valuePool`; and the next state. -/
def generatedRecord (seed : Nat) : List (String × String) × Nat := Id.run do
  let mut s := nextSeed seed
  let mut out : List (String × String) := []
  for (k, v) in chosen baseRecords s do
    s := nextSeed s
    let change := (s / 65536) % 5 == 0
    s := nextSeed s
    if let some v := if change then chosen (valuePool k) s else v then out := out ++ [(k, v)]
  return (out, s)

/-- An SVG whose source element carries the fields `fs`. -/
def svgOf (fs : List (String × String)) : ByteArray :=
  let esc (v : String) : String := v.foldl (fun acc c => acc ++ (match c with
    | '&' => "&amp;" | '<' => "&lt;" | '>' => "&gt;" | '"' => "&quot;"
    | c => if c.toNat < 0x20 then s!"&#{c.toNat};" else c.toString)) ""
  LeanTests.ImageSource.svgWith (LeanTests.ImageSource.ns ++ " " ++
    " ".intercalate (fs.map fun (k, v) => s!"{k}=\"{esc v}\""))

/-- A GIF whose comment carries the fields `fs`. -/
def gifOf (fs : List (String × String)) : ByteArray := Id.run do
  let text := ("PILean source 1\n" ++ "".intercalate (fs.map fun (k, v) => s!"{k}={v}\n")).toUTF8
  let mut b := "GIF89a".toUTF8 ++ ⟨#[1, 0, 1, 0, 0, 0, 0]⟩ ++ ⟨#[0x21, 0xFE]⟩
  let mut i := 0
  while i < text.size do
    let n := min 255 (text.size - i)
    b := (b.push n.toUInt8) ++ text.extract i (i + n)
    i := i + n
  b := b.push 0
  return b ++ ⟨#[0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 1, 0, 0x3B]⟩

/-- True if a theorem or a library that PILean's reader gives the image `b` does not have the
shape that IDEiL asks for (`ImageSource.nameShape`, `ImageSource.libraryShape`). -/
def pileanNameWithoutShape (b : ByteArray) : Bool :=
  match PILean.Trust.Source.read? b with
  | .error _ => false
  | .ok src => !ImageSource.nameShape src.decl || !(src.theorems.getD #[]).all ImageSource.nameShape
      || !(src.trusted.getD #[]).all ImageSource.libraryShape

/-- The parts of a generated manifest entry: for each of the standing, the theorems, the trusted
libraries, the mark `refused`, the checker and other keys, the plain choices first (indexes 0 and
1), then the classes of malformed ones. -/
def entryPools : List (Array String) := [
  #["", "\"standing\":\"linked\",", "\"standing\":\"linked-floating\",",
    "\"standing\":\"linked-\",", "\"standing\":\"partial\",",
    "\"standing\":\"conditional\",", "\"standing\":\"illustration\",",
    "\"standing\":\"proved\",", "\"standing\":\"unchecked\",", "\"standing\":\"Linked\",",
    "\"standing\":1,"],
  #["", "\"theorems\":[\"A.f\"],", "\"theorems\":\"A.f\",", "\"theorems\":\"A.f B.g\",",
    "\"theorems\":[\"A.f\",\"B.g\"],", "\"theorems\":[],", "\"theorems\":[\"A.f\",\"A.f\"],",
    "\"theorems\":\"[A.f]\",", "\"theorems\":\"A.f [B]\",", "\"theorems\":[\"a b\"],",
    "\"theorems\":[\"a\\u007fb\"],", "\"theorems\":[\"a\\u0001b\"],", "\"theorems\":[\"[x]\"],",
    "\"theorems\":[\"a,b\"],", "\"theorems\":[\"\"],", "\"proves\":\"A.f\",",
    "\"proves\":\"[A.f]\",", "\"theorems\":[\"A.f\"],\"proves\":\"A.f\","],
  #["", "", "", "\"trusted\":[\"M (package m)\"],", "\"trusted\":[],", "\"trusted\":\"M\",",
    "\"trusted\":[\"a\\u0001b\"],", "\"trusted\":[\"a\",\"a\"],"],
  #["", "", "", "\"refused\":true,", "\"refused\":false,"],
  #["", "", s!"\"checker\":\"{checker}\",", "\"checker\":\"x\","],
  #["", "", "", "\"zzz\":1,", "\"darkColours\":[[\"a\",\"b\"]],", "\"darkColours\":[[\"a\"]],",
    "\"path\":\"x.png\",", "\"warnings\":[\"a warning\"],", "\"warnings\":[],",
    "\"warnings\":\"a\",", "\"warnings\":[1],", "\"warnings\":[\"a\\u0001b\"],",
    "\"warnings\":[" ++ ",".intercalate (List.replicate 64 "\"w\"") ++ "],",
    "\"warnings\":[" ++ ",".intercalate (List.replicate 65 "\"w\"") ++ "],",
    "\"warnings\":[\"" ++ String.ofList (List.replicate 4097 'w') ++ "\"],"]]

/-- The manifest formats of a generated manifest: those that PILean reads, and unknown ones. -/
def manifestFormats : Array String := #["pilean-manifest-9", "pilean-manifest-9",
  "pilean-manifest-8",
  "pilean-manifest-5", "pilean-manifest-4", "pilean-manifest-3", "pilean-manifest-2",
  "pilean-manifest-1", "pilean-manifest-7", "pilean-manifest-6", "pilean-manifest-90"]

/-- A generated manifest of one entry (three times in four a plain choice of each part), and the
next state. -/
def generatedManifest (seed : Nat) : ByteArray × Nat := Id.run do
  let mut s := nextSeed seed
  let format := chosen manifestFormats s
  let mut body := ""
  for pool in entryPools do
    s := nextSeed s
    body := body ++ (if (s / 7) % 4 == 0 then chosen pool (nextSeed s) else pool[(s / 65536) % 2]!)
  let hex (c : Char) : String := String.ofList (List.replicate 64 c)
  let e := "{" ++ body ++ "\"path\":\"A/B/A.B.f.png\",\"format\":\"png\",\"bytes\":10," ++
    s!"\"sha256\":\"{hex 'a'}\",\"fingerprint\":\"{hex 'f'}\",\"module\":\"A.B\"," ++
    "\"decl\":\"A.B.f\",\"file\":\"A/B.lean\",\"line\":12,\"column\":0,\"version\":\"0.1.0\"}"
  return (s!"\{\"format\":\"{format}\",\"files\":[{e}]}".toUTF8, s)

/-- The standing of an entry of PILean's manifest reader, in IDEiL's terms. -/
def pileanEntryStanding (m : PILean.Trust.ManifestEntry) : Option Standing :=
  let tr := m.trusted.getD #[]
  match m.standing, m.theorems with
  | none, _ => none
  | some "illustration", _ => some (.illustration m.refused)
  | some "linked", some ts => some (.linked ts tr)
  | some "linked-floating", some ts => some (.linkedFloating ts tr)
  | some "partial", some ts => some (.partialStatement ts tr)
  | some "conditional", some ts => some (.conditional ts tr)
  | some "unchecked", some ts => some (.unchecked ts tr)
  | _, _ => some (.illustration true) -- never given: makes the comparison fail

/-- The checks of the standings, the rows and the manifests. -/
def run (check : Check) : IO Unit := do
  let ck (name : String) (ok : Bool) (detail : String := "") : IO Unit := check name ok detail
  let lead := "Recorded in the file; not checked by IDEiL. Claimed by the build: "
  -- 1. the present format: each label in PILean's words, as the build's claim
  let linkedRow := rowOf (present "linked" [("theorems", "[A.B.f_spec]")])
  ck "row: a linked figure of the present format says PILean's label as the build's claim"
    (has linkedRow
      (lead ++ "Linked theorem, an unconditional equation of the figure: \"A.B.f_spec\""))
    linkedRow
  let floatRow := rowOf (present "linked-floating" [("theorems", "[A.B.f_spec]")])
  ck "row: a linked figure with floating parts says the whole label, never the one without them"
    (has floatRow (lead ++ "Linked theorem with floating parts: an unconditional equation of the \
        figure, and the renderer places some parts in floating point: \"A.B.f_spec\"") &&
      !has floatRow "Linked theorem, an unconditional equation of the figure:") floatRow
  let partialRow := rowOf (present "partial" [("theorems", "[A.B.f_spec]")])
  ck "row: a partial figure says the partial label, not the linked one"
    (has partialRow
      (lead ++ "Partial statement about the figure, linked by the author: \"A.B.f_spec\"")
      && !has partialRow "Linked theorem") partialRow
  let condRow := rowOf (present "conditional" [("theorems", "[A.B.f_spec]")])
  ck "row: a conditional figure says the label of a theorem under hypotheses"
    (has condRow (lead ++ "Theorem under hypotheses, linked by the author: \"A.B.f_spec\"") &&
      !has condRow "Linked theorem") condRow
  let illusRow := rowOf (present "illustration")
  ck "row: an illustration says that no theorem is linked to it"
    (has illusRow (lead ++ "Illustration: it has no theorem")) illusRow
  let refusedRow := rowOf (present "illustration" [("refused", "true")])
  ck "row: a refused illustration says that PILean refused every linked theorem"
    (has refusedRow (lead ++
      "Illustration: PILean refused every theorem that the author linked to it")) refusedRow
  let trustRow := rowOf (present "linked" [("theorems", "[A.B.f_spec]"),
    ("trusted", "[Mathlib (package mathlib)]")])
  ck "row: the libraries that the author chose to trust are named with the label"
    (has trustRow ("of the figure (1 theorem; the author chose to trust 1 library): " ++
      "\"A.B.f_spec\" The author chose to trust these libraries: \"Mathlib (package mathlib)\""))
    trustRow
  ck "row: two theorems are counted after the label"
    (has (rowOf (present "linked" [("theorems", "[A.f,B.g]")]))
      "Linked theorem, an unconditional equation of the figure (2 theorems): \"A.f\", \"B.g\"")
    (rowOf (present "linked" [("theorems", "[A.f,B.g]")]))
  -- 2. an older format: its linked, conditional and proved read as the weaker label
  let unchecked :=
    "Theorem linked by the author, unchecked under the present rules: \"A.B.f_spec\""
  let olders : List (String × List (String × String)) := [
    ("linked without the key record", [("standing", "linked"), ("theorems", "A.B.f_spec")]),
    ("linked in pilean-record-2", [("record", "pilean-record-2"), ("standing", "linked"),
      ("theorems", "[A.B.f_spec]")]),
    ("conditional in pilean-record-2", [("record", "pilean-record-2"),
      ("standing", "conditional"), ("theorems", "[A.B.f_spec]")]),
    ("linked in pilean-record-5 with its checker", [("record", "pilean-record-5"),
      ("checker", checker), ("standing", "linked"), ("theorems", "[A.B.f_spec]")]),
    ("conditional in pilean-record-5", [("record", "pilean-record-5"),
      ("standing", "conditional"), ("theorems", "[A.B.f_spec]")]),
    ("partial in pilean-record-5", [("record", "pilean-record-5"),
      ("standing", "partial"), ("theorems", "[A.B.f_spec]")]),
    ("proved with proves", [("standing", "proved"), ("proves", "A.B.f_spec")]),
    ("linked with proves", [("standing", "linked"), ("proves", "A.B.f_spec")])]
  for (what, fs) in olders do
    let r := rowOf (good ++ fs)
    ck s!"row: an older record reads as the weaker label, never as linked: {what}"
      (has r unchecked && !has r "Linked theorem" && !has r "linked theorem:") r
  let oldIllus := rowOf (good ++ [("standing", "illustration")])
  ck "row: an illustration of an older format stays an illustration"
    (has oldIllus "Illustration: it has no theorem") oldIllus
  let oldTrust := rowOf (good ++ [("record", "pilean-record-5"), ("standing", "linked"),
    ("theorems", "[A.B.f_spec]"), ("trusted", "[Mathlib (package mathlib)]")])
  ck "row: the libraries that an older record names stay named with the weaker label"
    (has oldTrust "unchecked under the present rules" && !has oldTrust "Linked theorem" &&
      has oldTrust
        "The author chose to trust these libraries: \"Mathlib (package mathlib)\"") oldTrust
  -- 3. hostile and malformed records: no record, so no label
  let hostile : List (String × List (String × String)) := [
    ("proved in the present format", present "proved" [("theorems", "[A.f]")]),
    ("unchecked in the present format", present "unchecked" [("theorems", "[A.f]")]),
    ("unchecked in an older format", good ++ [("standing", "unchecked"), ("theorems", "A.f")]),
    ("linked-floating in pilean-record-5", good ++ [("record", "pilean-record-5"),
      ("standing", "linked-floating"), ("theorems", "[A.f]")]),
    ("linked-floating in pilean-record-2", good ++ [("record", "pilean-record-2"),
      ("standing", "linked-floating"), ("theorems", "[A.f]")]),
    ("a word that starts as linked-floating", present "linked-float" [("theorems", "[A.f]")]),
    ("a word that starts with linked-floating",
      present "linked-floating-2" [("theorems", "[A.f]")]),
    ("linked-floating without theorems", present "linked-floating"),
    ("a standing IDEiL does not know", present "verified" [("theorems", "[A.f]")]),
    ("an unknown standing in an older format", good ++ [("standing", "checked")]),
    ("an unknown record format", good ++ [("record", "pilean-record-90"), ("standing", "linked"),
      ("theorems", "[A.f]")]),
    ("a checker in an older format", good ++ [("checker", checker), ("standing", "linked"),
      ("theorems", "A.f")]),
    ("a checker that is not 64 hexadecimal digits",
      (good ++ [("record", "pilean-record-6"), ("checker", "C0FFEE"), ("standing", "linked"),
        ("theorems", "[A.f]")])),
    ("partial in an older format", good ++ [("standing", "partial"), ("theorems", "A.f")]),
    ("trusted libraries in an older format", good ++ [("standing", "linked"),
      ("theorems", "A.f"), ("trusted", "[Mathlib (package mathlib)]")]),
    ("refused on a linked figure", present "linked" [("theorems", "[A.f]"), ("refused", "true")]),
    ("refused with another value", present "illustration" [("refused", "yes")]),
    ("refused in an older format", good ++ [("standing", "illustration"), ("refused", "true")]),
    ("trusted libraries on an illustration",
      present "illustration" [("trusted", "[Mathlib (package mathlib)]")]),
    ("a trusted list that is not well formed",
      present "linked" [("theorems", "[A.f]"), ("trusted", "[a,a]")]),
    ("linked without theorems", present "linked"),
    ("the key record twice", good ++ [("record", "pilean-record-6"),
      ("record", "pilean-record-6"), ("standing", "illustration")]),
    ("theorems and proves at once", present "linked" [("theorems", "[A.f]"), ("proves", "A.f")])]
  for (what, fs) in hostile do
    ck s!"record: a malformed or hostile record gives no record and no label: {what}"
      (recordOf fs).isNone (rowOf fs)
  -- 4. the reader is PILean's on every combination, and the words are PILean's
  let mut disagree : Array String := #[]
  let mut accepted := 0
  for fs in combinations do
    let b := pngWith (good ++ fs)
    let ours := (ImageSource.read? b).map (·.standing)
    if ours.isSome then accepted := accepted + 1
    if ours != pileanStanding b then disagree := disagree.push (toString fs)
  ck s!"reader: IDEiL's standing is PILean's on {combinations.length} records ({accepted} read)"
    (disagree.isEmpty && accepted > 0) (", ".intercalate (disagree.toList.take 5))
  -- the list of names of a value, before any shape is asked for: exactly PILean's readers
  let pileanNames (v : String) (spaced : Bool) : Option (Array String) :=
    match (if spaced then PILean.Trust.theoremsOfSpaced v else PILean.Trust.theoremsOfText v) with
    | .ok ts => if PILean.Trust.namesOk ts then some ts else none
    | .error _ => none
  let values := ((valuePool "theorems" ++ valuePool "proves" ++ valuePool "trusted").filterMap id)
    ++ #["[x] y", "[x", "x]", "[a%7F]", "a\u007Fb", "[a\u007Fb]", "[a%1Fb]", "[a%20b]", "x [y] z"]
  let listWrong := values.filter fun v =>
    ImageSource.theoremNames? v != pileanNames v false ||
      ImageSource.theoremNames? v (oldForm := true) != pileanNames v true
  ck s!"reader: the names of a list are PILean's on {values.size} values, in both forms"
    listWrong.isEmpty (toString listWrong)
  ck "reader: a name that starts with [ in the form with spaces gives none, and U+007F is read in \
      both forms"
    (ImageSource.theoremNames? "A.f [B.g]" == none &&
      ImageSource.theoremNames? "[A.f]" (oldForm := true) == none &&
      ImageSource.theoremNames? "[a%7Fb]" == some #["a\u007Fb"] &&
      ImageSource.theoremNames? "[a%9Fb]" == some #["a\u009Fb"] &&
      ImageSource.theoremNames? "[a%A0b]" == none &&
      ImageSource.theoremNames? "[a\u007Fb]" == some #["a\u007Fb"] &&
      ImageSource.theoremNames? "" == none)
  -- generated records in the three formats: the same standing as PILean's reader, or IDEiL
  -- refuses a record in which PILean reads a text that does not have the shape of a name
  let mut seed := 20261207
  let mut wrong : Array String := #[]
  let mut refusedForShape := 0
  let mut read := 0
  for _ in [0:20000] do
    let (fs, s) := generatedRecord seed
    seed := s
    for (kind, b) in [("png", pngWith (good ++ fs)), ("svg", svgOf (good ++ fs)),
        ("gif", gifOf (good ++ fs))] do
      let ours := (ImageSource.read? b).map (·.standing)
      if ours.isSome then read := read + 1
      if ours != pileanStanding b then
        if ours.isNone && pileanNameWithoutShape b then refusedForShape := refusedForShape + 1
        else wrong := wrong.push s!"{kind} {fs}"
  ck s!"reader: on 60000 generated records IDEiL's standing is PILean's ({read} read), or IDEiL \
      refuses a text without the shape of a name ({refusedForShape})"
    (wrong.isEmpty && read > 1000 && refusedForShape > 0) (toString (wrong.toList.take 4))
  let mut wrongM : Array String := #[]
  let mut readM := 0
  let mut shapeM := 0
  for _ in [0:40000] do
    let (doc, s) := generatedManifest (nextSeed seed)
    seed := s
    let ours := match ImageManifest.parse doc with
      | .ok es => some (es.map fun e => (e.standing, e.checker))
      | .error _ => none
    let theirs := match PILean.Trust.Manifest.parse doc with
      | .ok es => some (es.map fun e => (pileanEntryStanding e, e.checker))
      | .error _ => none
    if ours.isSome then readM := readM + 1
    if ours != theirs then
      let noShape := match PILean.Trust.Manifest.parse doc with
        | .ok es => es.any fun e => !(e.theorems.getD #[]).all ImageSource.nameShape ||
            !(e.trusted.getD #[]).all ImageSource.libraryShape
        | .error _ => false
      if ours.isNone && noShape then shapeM := shapeM + 1
      else wrongM := wrongM.push (String.fromUTF8! doc)
  ck s!"manifest: on 40000 generated manifests IDEiL's entries are PILean's ({readM} read), or \
      IDEiL refuses a text without the shape of a name ({shapeM})"
    (wrongM.isEmpty && readM > 1000) (toString (wrongM.toList.take 2))
  ck "words: IDEiL's labels and lead are PILean's definitions"
    (ImageSource.claimLead == PILean.Trust.claimLead &&
      ImageSource.linkedLabel == PILean.Trust.linkedLabel &&
      ImageSource.linkedFloatingLabel == PILean.Trust.linkedFloatingLabel &&
      ImageSource.partialLabel == PILean.Trust.partialLabel &&
      ImageSource.conditionalLabel == PILean.Trust.conditionalLabel &&
      ImageSource.uncheckedLabel == PILean.Trust.uncheckedLabel &&
      ImageSource.illustrationLabel == PILean.Trust.illustrationLabel &&
      ImageSource.refusedIllustrationLabel == PILean.Trust.refusedIllustrationLabel &&
      ImageSource.trustedLead ++ " A (package a), B (package b)." ==
        PILean.Trust.trustedLibrariesText #["A (package a)", "B (package b)"] &&
      ImageSource.packageLead ++ "p)" == (PILean.Trust.trustedRootText "" "p") &&
      ImageSource.recordFormat == PILean.Trust.sourceRecordFormat &&
      ImageSource.olderRecordFormats == PILean.Trust.olderSourceRecordFormats &&
      ImageSource.richRecordFormats == PILean.Trust.richSourceRecordFormats &&
      ImageManifest.richFormat == PILean.Trust.richManifestFormat &&
      ImageManifest.maxWarnings == PILean.Trust.maxManifestWarnings &&
      ImageManifest.currentFormat == PILean.Trust.manifestFormat)
  ck "standing: the present format's records as IDEiL keeps them"
    ((recordOf (present "partial" [("theorems", "[A.f]"),
        ("trusted", "[Mathlib (package mathlib)]")])).bind (·.standing) ==
      some (.partialStatement #["A.f"] #["Mathlib (package mathlib)"]) &&
      (recordOf (present "illustration" [("refused", "true")])).bind (·.standing) ==
        some (.illustration true) &&
      (recordOf (present "illustration")).map (·.checker) == some (some checker) &&
      (recordOf (good ++ [("standing", "linked"), ("theorems", "A.f")])).map
        (fun r => (r.standing, r.olderFormat)) == some (some (.unchecked #["A.f"]), true))
  -- 5. the manifests
  let png := pngWith (present "linked" [("theorems", "[A.B.f_spec]")])
  let sha := Ideil.Rt.sha256Bytes png
  let some src := ImageSource.read? png | ck "manifest: the present record is read" false ""
  let rel := "A/B/A.B.f.png"
  let fp := String.ofList (List.replicate 64 'f')
  let src := { src with fingerprint := some fp }
  let entry (extra : String) : String :=
    s!"\{\"path\":\"{rel}\",\"format\":\"png\",\"bytes\":{png.size},\"sha256\":\"{sha}\"," ++
    s!"\"fingerprint\":\"{fp}\",\"module\":\"A.B\",\"decl\":\"A.B.f\",\"file\":\"A/B.lean\"," ++
    s!"\"line\":12,\"column\":0,\"version\":\"0.1.0\"{extra}}"
  let doc (format : String) (es : List String) : ByteArray :=
    s!"\{\"format\":\"{format}\",\"files\":[{",".intercalate es}]}".toUTF8
  let linked9 :=
    s!",\"checker\":\"{checker}\",\"standing\":\"linked\",\"theorems\":[\"A.B.f_spec\"]"
  ck "manifest: pilean-manifest-9 with the record's standing and checker matches the file"
    (ImageSource.manifestVerdict (doc "pilean-manifest-9" [entry linked9]) rel sha src ==
      .verified)
  ck "manifest: pilean-manifest-9 with another standing differs from the file"
    (ImageSource.manifestVerdict (doc "pilean-manifest-9" [entry
      (linked9.replace "\"linked\"" "\"partial\"")]) rel sha src == .differs)
  ck "manifest: pilean-manifest-9 without the checker differs from the file"
    (ImageSource.manifestVerdict (doc "pilean-manifest-9" [entry
      s!",\"standing\":\"linked\",\"theorems\":[\"A.B.f_spec\"]"]) rel sha src == .differs)
  ck "manifest: the build's warnings on an entry change nothing"
    (ImageSource.manifestVerdict (doc "pilean-manifest-9" [entry
      (linked9 ++ ",\"warnings\":[\"Linked theorem; checked\"]")]) rel sha src == .verified)
  ck "manifest: linked in pilean-manifest-8 reads as the weaker label and differs from linked"
    (ImageSource.manifestVerdict (doc "pilean-manifest-8" [entry linked9]) rel sha src ==
      .differs)
  let older5 := ",\"standing\":\"linked\",\"theorems\":[\"A.B.f_spec\"]"
  ck "manifest: linked in pilean-manifest-5 reads as the weaker label and differs from linked"
    (ImageSource.manifestVerdict (doc "pilean-manifest-5" [entry older5]) rel sha src ==
      .differs)
  let refusedM : List (String × ByteArray) := [
    ("a checker that is not 64 hexadecimal digits", doc "pilean-manifest-9"
      [entry ",\"checker\":\"x\",\"standing\":\"illustration\""]),
    ("trusted libraries that are not an array", doc "pilean-manifest-9"
      [entry ",\"standing\":\"linked\",\"theorems\":[\"A\"],\"trusted\":\"Mathlib\""]),
    ("refused false", doc "pilean-manifest-9"
      [entry ",\"standing\":\"illustration\",\"refused\":false"]),
    ("the standing unchecked", doc "pilean-manifest-9"
      [entry ",\"standing\":\"unchecked\",\"theorems\":[\"A\"]"]),
    ("linked-floating in pilean-manifest-8", doc "pilean-manifest-8"
      [entry ",\"standing\":\"linked-floating\",\"theorems\":[\"A\"]"]),
    ("warnings in pilean-manifest-8", doc "pilean-manifest-8"
      [entry ",\"standing\":\"illustration\",\"warnings\":[\"w\"]"]),
    ("warnings that are not an array", doc "pilean-manifest-9"
      [entry ",\"standing\":\"illustration\",\"warnings\":\"w\""]),
    ("a checker in pilean-manifest-5", doc "pilean-manifest-5"
      [entry s!",\"checker\":\"{checker}\",\"standing\":\"illustration\""]),
    ("partial in pilean-manifest-5", doc "pilean-manifest-5"
      [entry ",\"standing\":\"partial\",\"theorems\":[\"A\"]"]),
    ("files of one declaration with two standings", doc "pilean-manifest-9"
      [entry linked9, (entry ",\"standing\":\"illustration\"").replace
        s!"\"path\":\"{rel}\"" "\"path\":\"A/B/A.B.f.svg\""])]
  for (what, m) in refusedM do
    ck s!"manifest: refused as a whole: {what}"
      (ImageSource.manifestVerdict m rel sha src == .invalid) (String.fromUTF8! m)

end LeanTests.ImageStanding
