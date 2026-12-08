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
records: the record format `pilean-record-5` with its labels `linked`, `partial`, `conditional` and
`illustration` (with the mark `refused`), the libraries that the author chose to trust and the
checker; a record of an older format (`pilean-record-2`, or no key `record`), whose `linked`,
`conditional` and `proved` read as the weaker label "not checked under the present rules", never as
`linked`; malformed and hostile records, which give no record at all; the image tab's row, which
says each label as the build's claim in PILean's words; and the manifest formats
`pilean-manifest-8` (read), `-5` and `-4` (an older format), with their refusals. The reader is
held to PILean's own (`PILean.Trust.Source.read?` at the pinned revision) on every combination of
a set of values of the keys of a standing, and IDEiL's words to PILean's definitions of them.
-/

namespace LeanTests.ImageStanding

open Ideil.UI
open LeanTests.Support (Check)
open LeanTests.ImageSource (pngWith good)

/-- A checker identity: 64 lower-case hexadecimal digits. -/
def checker : String := String.ofList (List.replicate 64 'c')

/-- The fields of a record of the present format with the standing `standing` and `rest`. -/
def present (standing : String) (rest : List (String × String) := []) : List (String × String) :=
  good ++ [("record", "pilean-record-5"), ("checker", checker), ("standing", standing)] ++ rest

/-- The record of the PNG with the fields `fs`. -/
def recordOf (fs : List (String × String)) : Option ImageSource := ImageSource.read? (pngWith fs)

/-- The image tab's row for the record of the fields `fs`, or `""` when there is no record. -/
def rowOf (fs : List (String × String)) : String := ((recordOf fs).map ImageSource.row).getD ""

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
    | some "partial", some ts => some (some (.partialStatement ts tr))
    | some "conditional", some ts => some (some (.conditional ts tr))
    | some "unchecked", some ts => some (some (.unchecked ts))
    | some _, _ => some (some (.illustration true)) -- never given: makes the comparison fail

/-- Every combination of a value (or none) for each key of a standing, beside the required keys. -/
def combinations : List (List (String × String)) := Id.run do
  let opt (k : String) (vs : List String) : List (List (String × String)) :=
    [] :: vs.map fun v => [(k, v)]
  let pools := [opt "record" ["pilean-record-5", "pilean-record-2", "pilean-record-9"],
    opt "checker" [checker, "C0FFEE"],
    opt "standing" ["linked", "partial", "conditional", "illustration", "proved", "unchecked",
      "verified"],
    opt "theorems" ["[A.f]", "A.f B.g", "[]", "[a,a]"],
    opt "proves" ["A.f"],
    opt "trusted" ["[Mathlib (package mathlib)]", "[x,x]"],
    opt "refused" ["true", "yes"]]
  return pools.foldl (fun acc pool => acc.flatMap fun fs => pool.map (fs ++ ·)) [[]]

/-- The checks of the standings, the rows and the manifests. -/
def run (check : Check) : IO Unit := do
  let ck (name : String) (ok : Bool) (detail : String := "") : IO Unit := check name ok detail
  let lead := "Claimed by the build: "
  -- 1. the present format: each label in PILean's words, as the build's claim
  let linkedRow := rowOf (present "linked" [("theorems", "[A.B.f_spec]")])
  ck "row: a linked figure of the present format says PILean's label as the build's claim"
    (has linkedRow (lead ++ "Linked theorem, an unconditional equation of the figure: A.B.f_spec"))
    linkedRow
  let partialRow := rowOf (present "partial" [("theorems", "[A.B.f_spec]")])
  ck "row: a partial figure says the partial label, not the linked one"
    (has partialRow (lead ++ "Partial statement about the figure, linked by the author: A.B.f_spec")
      && !has partialRow "Linked theorem") partialRow
  let condRow := rowOf (present "conditional" [("theorems", "[A.B.f_spec]")])
  ck "row: a conditional figure says the label of a theorem under hypotheses"
    (has condRow (lead ++ "Theorem under hypotheses, linked by the author: A.B.f_spec") &&
      !has condRow "Linked theorem") condRow
  let illusRow := rowOf (present "illustration")
  ck "row: an illustration says that no theorem is linked to it"
    (has illusRow (lead ++ "Illustration: no theorem is linked to it")) illusRow
  let refusedRow := rowOf (present "illustration" [("refused", "true")])
  ck "row: a refused illustration says that PILean accepted no linked theorem"
    (has refusedRow (lead ++ "Illustration: PILean accepted no linked theorem for it")) refusedRow
  let trustRow := rowOf (present "linked" [("theorems", "[A.B.f_spec]"),
    ("trusted", "[Mathlib (package mathlib)]")])
  ck "row: the libraries that the author chose to trust are named with the label"
    (has trustRow "The author chose to trust these libraries: Mathlib (package mathlib).")
    trustRow
  ck "row: two theorems are counted after the label"
    (has (rowOf (present "linked" [("theorems", "[A.f,B.g]")]))
      "Linked theorem, an unconditional equation of the figure (2 theorems): A.f, B.g")
    (rowOf (present "linked" [("theorems", "[A.f,B.g]")]))
  -- 2. an older format: its linked, conditional and proved read as the weaker label
  let unchecked := "Theorem linked by the author, not checked under the present rules: A.B.f_spec"
  let olders : List (String × List (String × String)) := [
    ("linked without the key record", [("standing", "linked"), ("theorems", "A.B.f_spec")]),
    ("linked in pilean-record-2", [("record", "pilean-record-2"), ("standing", "linked"),
      ("theorems", "[A.B.f_spec]")]),
    ("conditional in pilean-record-2", [("record", "pilean-record-2"),
      ("standing", "conditional"), ("theorems", "[A.B.f_spec]")]),
    ("proved with proves", [("standing", "proved"), ("proves", "A.B.f_spec")]),
    ("linked with proves", [("standing", "linked"), ("proves", "A.B.f_spec")])]
  for (what, fs) in olders do
    let r := rowOf (good ++ fs)
    ck s!"row: an older record reads as the weaker label, never as linked: {what}"
      (has r unchecked && !has r "Linked theorem" && !has r "linked theorem:") r
  let oldIllus := rowOf (good ++ [("standing", "illustration")])
  ck "row: an illustration of an older format stays an illustration"
    (has oldIllus "Illustration: no theorem is linked to it") oldIllus
  -- 3. hostile and malformed records: no record, so no label
  let hostile : List (String × List (String × String)) := [
    ("proved in the present format", present "proved" [("theorems", "[A.f]")]),
    ("unchecked in the present format", present "unchecked" [("theorems", "[A.f]")]),
    ("unchecked in an older format", good ++ [("standing", "unchecked"), ("theorems", "A.f")]),
    ("a standing IDEiL does not know", present "verified" [("theorems", "[A.f]")]),
    ("an unknown standing in an older format", good ++ [("standing", "checked")]),
    ("an unknown record format", good ++ [("record", "pilean-record-9"), ("standing", "linked"),
      ("theorems", "[A.f]")]),
    ("a checker in an older format", good ++ [("checker", checker), ("standing", "linked"),
      ("theorems", "A.f")]),
    ("a checker that is not 64 hexadecimal digits",
      (good ++ [("record", "pilean-record-5"), ("checker", "C0FFEE"), ("standing", "linked"),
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
    ("the key record twice", good ++ [("record", "pilean-record-5"),
      ("record", "pilean-record-5"), ("standing", "illustration")]),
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
  ck "words: IDEiL's labels and lead are PILean's definitions"
    (ImageSource.claimLead == PILean.Trust.claimLead &&
      ImageSource.linkedLabel == PILean.Trust.linkedLabel &&
      ImageSource.partialLabel == PILean.Trust.partialLabel &&
      ImageSource.conditionalLabel == PILean.Trust.conditionalLabel &&
      ImageSource.uncheckedLabel == PILean.Trust.uncheckedLabel &&
      ImageSource.illustrationLabel == PILean.Trust.illustrationLabel &&
      ImageSource.refusedIllustrationLabel == PILean.Trust.refusedIllustrationLabel &&
      ImageSource.trustedLibrariesText #["A (package a)", "B (package b)"] ==
        PILean.Trust.trustedLibrariesText #["A (package a)", "B (package b)"] &&
      ImageSource.trustedLibrariesText #[] == PILean.Trust.trustedLibrariesText #[] &&
      ImageSource.recordFormat == PILean.Trust.sourceRecordFormat &&
      ImageSource.olderRecordFormats == PILean.Trust.olderSourceRecordFormats &&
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
  let entry (_format extra : String) : String :=
    s!"\{\"path\":\"{rel}\",\"format\":\"png\",\"bytes\":{png.size},\"sha256\":\"{sha}\"," ++
    s!"\"fingerprint\":\"{fp}\",\"module\":\"A.B\",\"decl\":\"A.B.f\",\"file\":\"A/B.lean\"," ++
    s!"\"line\":12,\"column\":0,\"version\":\"0.1.0\"{extra}}"
  let doc (format : String) (es : List String) : ByteArray :=
    s!"\{\"format\":\"{format}\",\"files\":[{",".intercalate es}]}".toUTF8
  let linked8 := s!",\"checker\":\"{checker}\",\"standing\":\"linked\",\"theorems\":[\"A.B.f_spec\"]"
  ck "manifest: pilean-manifest-8 with the record's standing and checker matches the file"
    (ImageSource.manifestVerdict (doc "pilean-manifest-8" [entry "png" linked8]) rel sha src ==
      .verified)
  ck "manifest: pilean-manifest-8 with another standing differs from the file"
    (ImageSource.manifestVerdict (doc "pilean-manifest-8" [entry "png"
      (linked8.replace "\"linked\"" "\"partial\"")]) rel sha src == .differs)
  ck "manifest: pilean-manifest-8 without the checker differs from the file"
    (ImageSource.manifestVerdict (doc "pilean-manifest-8" [entry "png"
      s!",\"standing\":\"linked\",\"theorems\":[\"A.B.f_spec\"]"]) rel sha src == .differs)
  let older5 := ",\"standing\":\"linked\",\"theorems\":[\"A.B.f_spec\"]"
  ck "manifest: linked in pilean-manifest-5 reads as the weaker label and differs from linked"
    (ImageSource.manifestVerdict (doc "pilean-manifest-5" [entry "png" older5]) rel sha src ==
      .differs)
  let refusedM : List (String × ByteArray) := [
    ("a checker that is not 64 hexadecimal digits", doc "pilean-manifest-8"
      [entry "png" ",\"checker\":\"x\",\"standing\":\"illustration\""]),
    ("trusted libraries that are not an array", doc "pilean-manifest-8"
      [entry "png" ",\"standing\":\"linked\",\"theorems\":[\"A\"],\"trusted\":\"Mathlib\""]),
    ("refused false", doc "pilean-manifest-8"
      [entry "png" ",\"standing\":\"illustration\",\"refused\":false"]),
    ("the standing unchecked", doc "pilean-manifest-8"
      [entry "png" ",\"standing\":\"unchecked\",\"theorems\":[\"A\"]"]),
    ("a checker in pilean-manifest-5", doc "pilean-manifest-5"
      [entry "png" s!",\"checker\":\"{checker}\",\"standing\":\"illustration\""]),
    ("partial in pilean-manifest-5", doc "pilean-manifest-5"
      [entry "png" ",\"standing\":\"partial\",\"theorems\":[\"A\"]"]),
    ("files of one declaration with two standings", doc "pilean-manifest-8"
      [entry "png" linked8, (entry "png" ",\"standing\":\"illustration\"").replace
        s!"\"path\":\"{rel}\"" "\"path\":\"A/B/A.B.f.svg\""])]
  for (what, m) in refusedM do
    ck s!"manifest: refused as a whole: {what}"
      (ImageSource.manifestVerdict m rel sha src == .invalid) (String.fromUTF8! m)

end LeanTests.ImageStanding
