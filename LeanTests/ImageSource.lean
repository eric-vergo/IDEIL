/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Update
import Ideil.UI.App.Files
import Ideil.UI.ImageManifest
import Ideil.UI.Panel
import LeanTests.Support.TempDir

/-!
# The source line of generated images

Checks for `Ideil.UI.ImageSource` and the image tab's source line: the records of the PNG, SVG and
GIF files in `tests/fixtures/pilean/` (written by PILean's site build, with the manifest beside
them), the manifest's verdicts (verified, stale, not listed, no manifest) through the shell's
`probeImage` on copies under a scratch folder, hostile files (a wrong CRC, a repeated key, a NUL,
a long number, a bad fingerprint, two SVG elements, an unknown entity, a missing namespace, a
carriage return in a GIF comment, a value over the cap, every truncation and many single-byte
changes of the PNG), the marking of control and invisible characters, and the tab: the terminal's
bottom row, `g` and a press on that row asking for the declaration, nothing for an image without
a record; the standing the file records (linked to its theorems, recorded as `linked` with
`theorems` or as PILean's earlier `proved` and `proves`, both keys at once refused, an
illustration, a value IDEiL does not know kept as text, none; every
malformed form refused as no record), shown as the file's claim, held to the manifest's; the
figure's page on the workspace's built blueprint site at PILean's address, and `p` opening it.
-/

namespace LeanTests.ImageSource

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check)

private def dir : System.FilePath := "tests/fixtures/pilean"
private def fig : System.FilePath := dir / "Example" / "Figures"

/-- The bytes of `b` with byte `i` replaced by `v`. -/
def setByte (b : ByteArray) (i : Nat) (v : UInt8) : ByteArray := b.set! i v

/-- A PNG signature and IHDR followed by `iTXt` chunks for `fields`, with correct CRCs. -/
def pngWith (fields : List (String × String)) : ByteArray := Id.run do
  let be32 (n : Nat) : ByteArray :=
    ⟨#[(n / 16777216 % 256).toUInt8, (n / 65536 % 256).toUInt8, (n / 256 % 256).toUInt8,
      (n % 256).toUInt8]⟩
  let chunk (ty : String) (data : ByteArray) : ByteArray :=
    let body := ty.toUTF8 ++ data
    be32 data.size ++ body ++ be32 (ImageSource.crc32 body 0 body.size).toNat
  let mut out : ByteArray := ⟨#[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]⟩
  out := out ++ chunk "IHDR" ⟨#[0, 0, 0, 2, 0, 0, 0, 3, 8, 6, 0, 0, 0]⟩
  for (k, v) in fields do
    out := out ++ chunk "iTXt" (s!"PILean:{k}".toUTF8 ++ ⟨#[0, 0, 0, 0, 0]⟩ ++ v.toUTF8)
  return out ++ chunk "IDAT" ⟨#[]⟩

/-- The fields of a valid record. -/
def good : List (String × String) :=
  [("module", "A.B"), ("decl", "A.B.f"), ("file", "A/B.lean"), ("line", "12"), ("column", "0"),
    ("version", "0.1.0")]

/-- An SVG with the attributes `attrs` on its source element. -/
def svgWith (attrs : String) : ByteArray :=
  s!"<svg xmlns=\"http://www.w3.org/2000/svg\"><metadata><pilean:source {attrs}/></metadata>\
    </svg>".toUTF8

/-- The namespace declaration of the source element. -/
def ns : String := s!"xmlns:pilean=\"{ImageSource.svgNamespace}\""

/-- The checks of PILean's manifest format with motions (`ImageManifest.currentFormat`). `entry` is
the fixture's entry of the PNG at `rel`, whose bytes hash to `sha` and hold the record `src`. -/
def formatWithMotions (check : Check) (entry rel sha : String) (src : ImageSource) : IO Unit := do
  let ck (name : String) (ok : Bool) (detail : String := "") : IO Unit := check name ok detail
  let fmt := ImageManifest.currentFormat
  let doc (es : List String) : String :=
    s!"\{\"format\":\"{fmt}\",\"files\":[{",".intercalate es}]}"
  let verdict (es : List String) : ManifestVerdict :=
    ImageSource.manifestVerdict (doc es).toUTF8 rel sha src
  -- a file of the motion `Example.m` at `path`, its record `fields`
  let stem := "Example/Figures/Example.m"
  let file (path format fields : String) : String :=
    ((entry.replace s!"\"path\":\"{rel}\"" s!"\"path\":\"{path}\"").replace
      "\"format\":\"png\"" s!"\"format\":\"{format}\"").replace
      "\"decl\":\"Example.divisorGraph\"" s!"\"decl\":\"Example.m\",{fields}"
  let record := "\"kind\":\"motion\",\"keys\":2,\"cycle\":\"3/2\",\"captions\":2," ++
    "\"checks\":\"warn\",\"errorsLeft\":1,\"narrow\":false"
  let motion (fields : String) : List String :=
    [file s!"{stem}-key-0.png" "png" fields, file s!"{stem}-key-0.svg" "svg" fields,
      file s!"{stem}-key-1.png" "png" fields, file s!"{stem}-key-1.svg" "svg" fields,
      file s!"{stem}.svg" "svg" fields]
  let good := entry :: motion record
  ck "manifest with motions: the format PILean writes is read (verified)"
    ((doc good).startsWith "{\"format\":\"pilean-manifest-8\"" &&
      ((ImageManifest.parse (doc good).toUTF8).toOption.map (·.size)) == some 6 &&
      verdict good == .verified) (doc good)
  ck "manifest with motions: the record of the motion is read with its entries"
    (match ImageManifest.parse (doc good).toUTF8 with
      | .ok es => (es.filter (·.motion.isSome)).size == 5 &&
          (es.find? (·.path == rel)).map (·.motion.isNone) == some true &&
          (es.findSome? (·.motion)).map (·.cycle) == some "3/2"
      | .error _ => false)
  let dark := "\"darkColours\":[[\"#ffffff\",\"#16181c\"]],\"version\":"
  ck "manifest with motions: a linked figure with its theorems and dark colour pairs is read"
    (verdict [(entry.replace "\"version\":" dark).replace "\"version\":"
        "\"standing\":\"linked\",\"theorems\":[\"X\"],\"version\":"] == .differs &&
      verdict [entry.replace "\"version\":" dark] == .verified)
  -- refused as a whole: the verdict for the PNG, which is listed correctly, is `invalid`
  let refused (name : String) (es : List String) : IO Unit :=
    ck s!"manifest with motions: {name} is invalid" (verdict es == .invalid) (doc es)
  refused "a key that is not one of the format"
    [entry.replace "\"version\":" "\"note\":1,\"version\":"]
  refused "dark colour pairs that are not an array"
    [entry.replace "\"version\":" "\"darkColours\":5,\"version\":"]
  refused "dark opacity pairs that are not pairs of strings"
    [entry.replace "\"version\":" "\"darkOpacities\":[[\"a\"]],\"version\":"]
  refused "a string of theorems"
    [entry.replace "\"version\":" "\"standing\":\"linked\",\"theorems\":\"X\",\"version\":"]
  refused "a kind other than motion" (entry :: motion (record.replace "\"motion\"" "\"film\""))
  refused "a motion without its narrow key"
    (entry :: motion (record.replace ",\"narrow\":false" ""))
  refused "a narrow key that is null" (entry :: motion (record.replace "false" "null"))
  refused "a cycle not in lowest terms" (entry :: motion (record.replace "3/2" "6/4"))
  refused "a cycle with a denominator of one" (entry :: motion (record.replace "3/2" "3/1"))
  refused "an error left at the check level fail"
    (entry :: motion (record.replace "\"warn\"" "\"fail\""))
  refused "a motion without a key" (entry :: motion (record.replace "\"keys\":2" "\"keys\":0"))
  refused "the keys of a motion without its kind"
    [entry.replace "\"version\":" "\"keys\":2,\"version\":"]
  refused "stills that list every key" (entry :: motion (record ++ ",\"stills\":[0,1]"))
  refused "a missing key still" (entry :: (motion record).drop 1)
  refused "a key still the motion does not have"
    (good ++ [file s!"{stem}-key-2.png" "png" record])
  refused "a narrow motion without its narrow files"
    (entry :: motion (record.replace "false" "true"))
  refused "files of one declaration with two motions"
    (entry :: (motion record).set 4 (file s!"{stem}.svg" "svg" (record.replace "3/2" "2")))
  refused "a motion of a huge number of keys"
    (entry :: motion (record.replace "\"keys\":2" "\"keys\":999999999999999"))
  -- some keys stills: only those have files
  let some3 := (record.replace "\"keys\":2" "\"keys\":3") ++ ",\"stills\":[0,1]"
  ck "manifest with motions: stills that are some of the keys, each with its files"
    (verdict (entry :: motion some3) == .verified)
  -- the format before motions reads as before: other keys ignored, no motion
  let three := (doc (entry :: motion record)).replace fmt "pilean-manifest-3"
  ck "manifest with motions: the format before motions ignores their keys (verified)"
    (ImageSource.manifestVerdict three.toUTF8 rel sha src == .verified &&
      (ImageManifest.parse three.toUTF8).toOption.map (·.all (·.motion.isNone)) == some true)
    three

/-- The image tab checks. -/
def run (check : Check) : IO Unit := do
  let ck (name : String) (ok : Bool) (detail : String := "") : IO Unit := check name ok detail
  -- 1. the fixtures' records
  let png ← IO.FS.readBinFile (fig / "Example.divisorGraph.png")
  let svg ← IO.FS.readBinFile (fig / "Example.divisorGraph.svg")
  let gif ← IO.FS.readBinFile (fig / "Example.circleAnimation.gif")
  for (name, b, decl) in [("png", png, "Example.divisorGraph"),
      ("svg", svg, "Example.divisorGraph"),
      ("gif", gif, "Example.circleAnimation")] do
    let r := ImageSource.read? b
    ck s!"image source: the {name} fixture's record" (r.map (·.decl) == some decl &&
      r.map (·.file) == some "Example/Figures.lean" &&
      (r.bind (·.fingerprint)).map (·.length) == some 64 &&
      (r.bind (·.repo)) == some "https://github.com/eric-vergo/PILean") s!"{repr r}"
  ck "image source: PNG and SVG name the same line"
    ((ImageSource.read? png).map (·.line) == (ImageSource.read? svg).map (·.line))
  -- 2. the manifest's verdicts
  let manifest ← IO.FS.readFile (dir / "manifest.json")
  let mb := manifest.toUTF8
  let rel := "Example/Figures/Example.divisorGraph.png"
  let sha := Ideil.Rt.sha256Bytes png
  let some pngSrc := ImageSource.read? png | check "manifest: the fixture has a record" false ""
  let verdict (m : String) (r s : String) := ImageSource.manifestVerdict m.toUTF8 r s pngSrc
  ck "manifest: the fixture parses (every file listed once)"
    ((ImageManifest.parse mb).toOption.map (·.size) == some 16)
    s!"{match ImageManifest.parse mb with | .ok es => toString es.size | .error e => e}"
  ck "manifest: the fixture is verified" (verdict manifest rel sha == .verified)
  ck "manifest: another hash is stale" (verdict manifest rel (Ideil.Rt.sha256Bytes svg) == .stale)
  ck "manifest: an unlisted path" (verdict manifest "x.png" sha == .notListed)
  ck "manifest: a path with a quote is not matched"
    (verdict manifest (rel ++ "\",\"sha256\":\"" ++ sha) sha == .notListed)
  ck "manifest: another JSON file is not a manifest"
    (verdict "{\"files\":[]}" rel sha == .notListed)
  -- the manifest is parsed, not matched as text: each of these is refused as a whole
  let entryLine := ((manifest.splitOn "\n").find? (·.contains s!"\"path\":\"{rel}\"")).getD ""
  let entry := (entryLine.trimAscii.toString.dropEndWhile (· == ',')).toString
  let only (es : List String) : String :=
    s!"\{\"format\":\"pilean-manifest-1\",\"files\":[{",".intercalate es}]}"
  ck "manifest: the one entry alone is verified" (verdict (only [entry]) rel sha == .verified)
    entry
  -- PILean's current format, with a theme's colour pairs IDEiL does not read
  let dark := "\"darkColours\":[[\"#ffffff\",\"#16181c\"]]," ++
    "\"darkOpacities\":[[\"0.122\",\"0.102\"]],\"version\":"
  let two := (only [entry.replace "\"version\":" dark]).replace
    "pilean-manifest-1" "pilean-manifest-2"
  ck "manifest: PILean's current format with its dark colour pairs is read (verified)"
    ((two.splitOn "pilean-manifest-2").length == 2 && verdict two rel sha == .verified) two
  ck "manifest: a format PILean never wrote is not a manifest"
    (verdict ((only [entry]).replace "pilean-manifest-1" "pilean-manifest-9") rel sha == .notListed)
  -- the format after it: the theorems a JSON array of names, held to the record's list exactly (an
  -- older format, whose `linked` reads as `unchecked`)
  let three (fields : String) : String :=
    (only [entry.replace "\"version\":" (fields ++ ",\"version\":")]).replace
      "pilean-manifest-1" "pilean-manifest-3"
  let names := #["A.b", "C.«d e»", "X.«a, b \"q\"»"]
  let linkedSrc : ImageSource := { pngSrc with standing := some (.unchecked names) }
  let arr := "\"standing\":\"linked\",\"theorems\":[\"A.b\",\"C.«d e»\",\"X.«a, b \\\"q\\\"»\"]"
  let v3 (m : String) := ImageSource.manifestVerdict m.toUTF8 rel sha linkedSrc
  ck "manifest: an array of theorems (a space, a comma, quotes) agrees with the record's list"
    (v3 (three arr) == .verified &&
      ImageSource.manifestVerdict (three arr).toUTF8 rel sha
        { pngSrc with standing := some (.unchecked (names.extract 0 2)) } == .differs &&
      ImageSource.manifestVerdict (three arr).toUTF8 rel sha
        { pngSrc with standing := some (.linked names) } == .differs) (three arr)
  ck "manifest: the array formats refuse a string of theorems or the key proves; the earlier one \
      refuses an array"
    (v3 (three "\"standing\":\"linked\",\"theorems\":\"A.b\"") == .invalid &&
      v3 (three "\"standing\":\"linked\",\"proves\":\"A.b\"") == .invalid &&
      v3 ((three arr).replace "pilean-manifest-3" "pilean-manifest-2") == .invalid &&
      v3 (three "\"standing\":\"linked\",\"theorems\":[]") == .invalid &&
      v3 (three "\"standing\":\"linked\",\"theorems\":[\"A.b\",\"A.b\"]") == .invalid)
    ""
  formatWithMotions check entry rel sha pngSrc
  ck "manifest: a path listed twice is invalid" (verdict (only [entry, entry]) rel sha == .invalid)
  ck "manifest: a repeated key is invalid"
    (verdict (only [entry.replace "{\"path\"" s!"\{\"sha256\":\"{sha}\",\"path\""]) rel sha
      == .invalid)
  ck "manifest: text after the object is invalid"
    (verdict (only [entry] ++ "{}") rel sha == .invalid)
  ck "manifest: an entry without its source record is invalid"
    (verdict (only [entry.replace ",\"decl\":\"Example.divisorGraph\"" ""]) rel sha == .invalid)
  let zeros := String.ofList (List.replicate 64 '0')
  let noted := s!"\"sha256\":\"{zeros}\",\"note\":\"\\\"sha256\\\":\\\"{sha}\\\"\""
  ck "manifest: a hash written in a second string field is not the entry's"
    (verdict (only [entry.replace s!"\"sha256\":\"{sha}\"" noted]) rel sha == .stale)
  ck "manifest: the hash with another source record differs"
    (verdict (only [entry.replace "\"line\":" "\"line\":1"]) rel sha == .differs)
  ck "manifest: nested past the reader's depth is invalid"
    (verdict (only [entry] ++ String.ofList (List.replicate 20 '[')) rel sha == .invalid)
  -- through the shell, on copies
  let tmp : System.FilePath := s!"/tmp/ideil-image-source-{← LeanTests.Support.uniqueTag}"
  let site := tmp / "site"
  IO.FS.createDirAll (site / "Example" / "Figures")
  IO.FS.writeFile (site / "manifest.json") manifest
  IO.FS.writeBinFile (site / rel) png
  let info? := (← probeImage (site / rel)).toOption
  ck "shell: a listed image is verified"
    ((info?.bind (·.source)).map (·.verdict) == some ManifestVerdict.verified) s!"{repr info?}"
  ck "shell: the tab keys its picture by the SHA-256 of the bytes it read"
    ((info?.bind (·.textureKey)) == some (sha ++ ".png")) s!"{info?.map (·.sha)}"
  -- inside a workspace below the manifest's folder: nothing above the workspace is read
  let inner := (← probeImage (site / rel) (root := (site / "Example").toString)).toOption
  ck "shell: the manifest lookup stops at the workspace folder (one above it is not read)"
    ((inner.bind (·.source)).map (·.verdict) == some ManifestVerdict.noManifest)
    s!"{repr (inner.bind (·.source))}"
  let atTop := (← probeImage (site / rel) (root := site.toString)).toOption
  ck "shell: a manifest at the workspace's top is read"
    ((atTop.bind (·.source)).map (·.verdict) == some ManifestVerdict.verified)
  -- a link inside the workspace to a folder outside it that holds a listed image and its manifest
  IO.FS.createDirAll (tmp / "ws")
  discard <| IO.Process.output
    { cmd := "/bin/ln", args := #["-s", site.toString, (tmp / "ws" / "lnk").toString] }
  let viaLink := (← probeImage (tmp / "ws" / "lnk" / rel) (root := (tmp / "ws").toString)).toOption
  ck "shell: through a link leading out of the workspace no manifest is read"
    ((viaLink.bind (·.source)).map (·.verdict) == some ManifestVerdict.notLooked)
    s!"{repr (viaLink.bind (·.source))}"
  -- the workspace named through a link to its real folder: the bound is its real top
  discard <| IO.Process.output
    { cmd := "/bin/ln", args := #["-s", site.toString, (tmp / "siteLink").toString] }
  let named := (← probeImage (site / rel) (root := (tmp / "siteLink").toString)).toOption
  ck "shell: a workspace named through a link is bounded by its real folder"
    ((named.bind (·.source)).map (·.verdict) == some ManifestVerdict.verified)
  IO.FS.writeBinFile (site / rel) (setByte png (png.size - 20) 1)
  let info? := (← probeImage (site / rel)).toOption
  ck "shell: a changed image is stale"
    ((info?.bind (·.source)).map (·.verdict) == some ManifestVerdict.stale)
  IO.FS.writeBinFile (tmp / "alone.png") png
  let info? := (← probeImage (tmp / "alone.png")).toOption
  ck "shell: an image without a manifest above says so"
    ((info?.bind (·.source)).map (·.verdict) == some ManifestVerdict.noManifest)
  let info? := (← probeImage "tests/fixtures/img/a.png").toOption
  ck "shell: an ordinary PNG has no record" (info?.isSome && (info?.bind (·.source)).isNone)
  -- a header that asks for more pixels than an image tab decodes is refused before decoding
  let huge := (pngWith good).set! 18 0x9C |>.set! 17 0x40 |>.set! 22 0x9C |>.set! 21 0x40
  IO.FS.writeBinFile (tmp / "huge.png") huge
  let r ← probeImage (tmp / "huge.png")
  ck "shell: a 40000×40000 header is refused before anything is decoded"
    (match r with | .error why => (why.splitOn "too large to show").length == 2 | .ok _ => false)
    (match r with | .error why => why | .ok i => i.dimText)
  -- opening an image whose tab is open reads it again: the verdict is of the file as it is now
  let s0 : State := {}
  let (s1, _) := s0.openImageChecking (site / rel) 1
  let (s2, _) := s1.imageProbedMsg 1 (site / rel)
    (some { w := 1, h := 1, format := "PNG", source := some { pngSrc with verdict := .verified },
            sha }) ""
  let (s3, _) := s2.openImageChecking (site / rel) 2
  let waits := s3.docs.any fun d => match d.kind with
    | .image i => i.checking == some 2 && i.source.isNone
    | _ => false
  ck "shell: opening an image that has a tab reads it again (its verdict goes until then)"
    (s3.docs.size == s2.docs.size && waits) s!"{s3.docs.size}"
  -- a file that changed on disk: its tab waits for a new probe, with no picture and no verdict
  let gui2 := { s2 with isGui := true, cols := 100, rows := 32 }
  ck "shell: the GUI draws a shown image tab from the bytes its probe hashed"
    ((images gui2 (layout gui2)).map (·.key) == #[sha ++ ".png"])
    s!"{(images gui2 (layout gui2)).map (·.key)}"
  let (s4, _) := s2.imagesChangedMsg #[(site / rel, 3)]
  let gui4 := { s4 with isGui := true, cols := 100, rows := 32 }
  let dropped := s4.docs.any fun d => match d.kind with
    | .image i => i.checking == some 3 && i.source.isNone && i.textureKey.isNone
    | _ => false
  ck "shell: a changed image file drops its verdict and picture until it is read again"
    (dropped && (images gui4 (layout gui4)).isEmpty) ""
  -- the probe of a shown tab finds no picture now: the tab stays, unreadable, no verdict
  let (s5, _) := s4.imageProbedMsg 3 (site / rel) none "Example.divisorGraph.png does not exist"
  let kept := s5.docs.any fun d => match d.kind with
    | .image i => i.unreadable.isSome && i.source.isNone && i.textureKey.isNone
    | _ => false
  ck "shell: a shown image that cannot be read again keeps its tab, with no picture or verdict"
    (s5.docs.size == s2.docs.size && kept) s5.message
  Ideil.Rt.IO.removeAll tmp
  -- 3. hostile files
  ck "hostile: a built PNG with the fields is read" ((ImageSource.read? (pngWith good)).isSome)
  let built := pngWith good
  ck "hostile: a wrong CRC is refused"
    ((ImageSource.read? (setByte built (built.size - 20) 0x41)).isNone)
  ck "hostile: a repeated key is refused"
    ((ImageSource.read? (pngWith (good ++ [("decl", "B")]))).isNone)
  ck "hostile: a NUL in a value is refused"
    ((ImageSource.read? (pngWith (good.map fun (k, v) =>
      if k == "decl" then (k, "A\u0000B") else (k, v)))).isNone)
  ck "hostile: a ten-digit line is refused"
    ((ImageSource.read? (pngWith (good.map fun (k, v) =>
      if k == "line" then (k, "1234567890") else (k, v)))).isNone)
  ck "hostile: an upper-case fingerprint is refused"
    ((ImageSource.read? (pngWith (good ++ [("fingerprint", String.ofList
      (List.replicate 64 'A'))]))).isNone)
  ck "hostile: a missing key is refused" ((ImageSource.read? (pngWith (good.drop 1))).isNone)
  ck "hostile: a value over the cap is refused"
    ((ImageSource.read? (pngWith (good ++ [("repo", String.ofList
      (List.replicate 5000 'a'))]))).isNone)
  ck "hostile: unknown keys are ignored"
    ((ImageSource.read? (pngWith (good ++ [("other", "x")]))).isSome)
  let attrs := " ".intercalate (good.map fun (k, v) => s!"{k}=\"{v}\"")
  ck "hostile: a minimal SVG record is read"
    ((ImageSource.read? (svgWith s!"{ns} {attrs}")).map (·.decl) == some "A.B.f")
  ck "hostile: entities in an SVG value are decoded"
    ((ImageSource.read? (svgWith s!"{ns} {attrs.replace "A/B.lean" "A&amp;&#66;"}")).map (·.file)
      == some "A&B")
  ck "hostile: a declaration that is not a name is refused"
    ((ImageSource.read? (svgWith s!"{ns} {attrs.replace "A.B.f" "A&amp;&#66;"}")).isNone)
  ck "hostile: an SVG without the namespace is refused"
    ((ImageSource.read? (svgWith attrs)).isNone)
  ck "hostile: an unknown entity is refused"
    ((ImageSource.read? (svgWith s!"{ns} {attrs.replace "A.B.f" "&foo;"}")).isNone)
  ck "hostile: a NUL reference is refused"
    ((ImageSource.read? (svgWith s!"{ns} {attrs.replace "A.B.f" "&#0;"}")).isNone)
  ck "hostile: two source elements are refused"
    ((ImageSource.read? ((String.fromUTF8! (svgWith s!"{ns} {attrs}")).replace "</metadata>"
      s!"<pilean:source {ns} {attrs}/></metadata>").toUTF8).isNone)
  ck "hostile: the GIF fixture is a GIF89a"
    (ImageSource.bytesAt gif 0 [0x47, 0x49, 0x46, 0x38, 0x39, 0x61])
  -- a carriage return in the comment: find "PILean source 1" and put a CR after it
  let marker := "PILean source 1\n".toUTF8
  let pos := (List.range gif.size).find? fun i => ImageSource.bytesAt gif i (marker.toList.map
    (·.toNat))
  ck "hostile: a carriage return in the GIF comment is refused" (match pos with
    | some i => (ImageSource.read? (setByte gif (i + marker.size - 1) 13)).isNone
    | none => false)
  let mut quiet := true
  for n in [0:png.size:97] do
    if (ImageSource.read? (png.extract 0 n)).any (·.decl.isEmpty) then quiet := false
  for i in [0:min png.size 2048] do
    let r := ImageSource.read? (setByte png i ((png.get! i) ^^^ 0x5A))
    if r.any (·.decl.isEmpty) then quiet := false
  ck "hostile: truncations and single-byte changes end cleanly" quiet
  -- a figure's Source link on a blueprint page takes the path of every lean:decl link
  ck "blueprint figure: its Source link is a declaration jump"
    (RunWebJump.parse? "lean:decl/Example.cubicPlot" == some (.decl "Example.cubicPlot"))
  -- 4. showing
  ck "shown: control characters and an override are marked"
    (!(ImageSource.shown "a\u001b[2Jb‮c").any fun c => c == '\u001b' || c == '‮')
  let long := ImageSource.shown (String.ofList (List.replicate 500 'x'))
  ck "shown: long text is cut" (long.length ≤ 120)
  -- 5. the tab
  let some src := ImageSource.read? png | check "tab: the fixture has a record" false ""
  -- the verdict says only what was compared, and the row starts with it
  let verifiedRow := ImageSource.row { src with verdict := .verified }
  ck "verdict: a verified source's words are `matches its manifest`"
    (ManifestVerdict.text .verified == "matches its manifest") (ManifestVerdict.text .verified)
  ck "row: a verified source's row starts with `matches its manifest` and does not say verified"
    (verifiedRow.startsWith "matches its manifest · " &&
      (verifiedRow.splitOn "verified").length == 1) verifiedRow
  let info : ImageInfo := { w := 10, h := 10, format := "PNG", source := some src }
  let st0 : State := { cols := 100, rows := 32 }
  let (st, _) := st0.openImageDoc (fig / "Example.divisorGraph.png") (some info) png.size
  let scr := render st 100 32
  let rows := (List.range scr.rows).map scr.rowText
  ck "tab: the bottom row names the declaration and the file"
    ((" ".intercalate (rows.map (·.trimAscii.toString)) |>.splitOn
      "Generated by \"Example.divisorGraph\" — \"Example/Figures.lean\":").length > 1)
    (toString rows)
  let (_, cmds) := updateKey st (.char 'g')
  ck "tab: g asks for the declaration" (cmds.any fun
    | .io (.findDecl _ n) => n == "Example.divisorGraph" | _ => false)
  let a := RunImage.area (layout st)
  let bottom := a.y + a.h - 1
  let press : Mouse := { kind := .press, button := .left, col := a.x + 2, row := bottom }
  let (_, cmds) := update st (.mouse press)
  ck "tab: a press on the source line asks for the declaration" (cmds.any fun
    | .io (.findDecl _ n) => n == "Example.divisorGraph" | _ => false)
  let (plain, _) := st0.openImageDoc (fig / "x.png") (some { info with source := none }) 10
  ck "tab: an image without a record keeps its info row and g does nothing"
    ((plain.imageSourceKey (.char 'g') {}).isNone)
  -- 6. the standing the file records, as the file's own claim. These records have no key `record`:
  -- they are of an older format, so `linked` and PILean's earlier `proved` read as `unchecked`
  -- (`LeanTests.ImageStanding` checks the present format)
  let rec_ (extra : List (String × String)) := ImageSource.read? (pngWith (good ++ extra))
  let proved := rec_ [("standing", "proved"), ("proves", "A.B.f_spec A.B.g_spec")]
  let linked := rec_ [("standing", "linked"), ("theorems", "A.B.f_spec")]
  let linkedProves := rec_ [("standing", "linked"), ("proves", "A.B.f_spec")]
  let illus := rec_ [("standing", "illustration")]
  let odd := rec_ [("standing", "verified ✓"), ("proves", "A.B.f_spec")]
  ck "standing: an older linked or proved reads as unchecked, an illustration, none"
    ((proved.bind (·.standing)) == some (.unchecked #["A.B.f_spec", "A.B.g_spec"]) &&
      (linked.bind (·.standing)) == some (.unchecked #["A.B.f_spec"]) &&
      (linkedProves.bind (·.standing)) == some (.unchecked #["A.B.f_spec"]) &&
      (illus.bind (·.standing)) == some (.illustration false) &&
      ((rec_ []).map (·.standing)) == some none) s!"{repr proved} {repr linked}"
  -- PILean's list form of the theorems: `[`, names separated by `,`, `]`, `%XX` for `%`, `,`,
  -- `[`, `]`, the backslash and control characters; a name may hold a space or a quote
  let listed := rec_ [("standing", "linked"),
    ("theorems", "[A.b,C.«d e»,X.«a%2C b \"q\"»,Y.«p%25%5B%5D»]")]
  ck "standing: the list form, with a space, a comma, quotes and escapes in names"
    ((listed.bind (·.standing)) ==
      some (.unchecked #["A.b", "C.«d e»", "X.«a, b \"q\"»", "Y.«p%[]»"])) s!"{repr listed}"
  ck "standing: the list form reads back what it writes"
    (ImageSource.theoremNames? (ImageSource.encodeList #["A.b", "X.«a, b \"q\"»", "Y.«p%[]»"]) ==
      some #["A.b", "X.«a, b \"q\"»", "Y.«p%[]»"]) ""
  let badList : List (String × String) := [
    ("an escape in lower case", "[a%2c]"), ("an escape that is not needed", "[a%41]"),
    ("a cut escape", "[a%2]"), ("a percent sign as it is", "[a%]"),
    ("a bracket as it is", "[a]b]"), ("no closing bracket", "[a,b"), ("an empty list", "[]"),
    ("an empty name", "[a,,b]"), ("a name twice", "[a,a]")]
  for (what, v) in badList do
    ck s!"standing: a list that is not well formed, no record at all: {what}"
      (rec_ [("standing", "linked"), ("theorems", v)]).isNone
  ck "standing: a value IDEiL does not know gives no record, so no label"
    (odd.isNone && (rec_ [("standing", "checked")]).isNone) s!"{repr odd}"
  let bad : List (String × List (String × String)) := [
    ("proved without theorems", [("standing", "proved")]),
    ("linked without theorems", [("standing", "linked")]),
    ("proved with an empty list", [("standing", "proved"), ("proves", "")]),
    ("two spaces between names", [("standing", "linked"), ("proves", "a  b")]),
    ("a tab in a name", [("standing", "proved"), ("proves", "a\tb")]),
    ("an illustration with theorems", [("standing", "illustration"), ("proves", "a")]),
    ("theorems without a standing", [("proves", "a")]),
    ("theorems and proves at once", [("standing", "linked"), ("theorems", "a"), ("proves", "a")]),
    ("an illustration with theorems (theorems)", [("standing", "illustration"), ("theorems", "a")])]
  for (what, extra) in bad do
    ck s!"standing: not well formed, no record at all: {what}" (rec_ extra).isNone
  let some pr := proved | check "standing: the proved record" false ""
  let some lr := linked | check "standing: the linked record" false ""
  let prow := (pr.standing.map (·.text)).getD ""
  let lrow := (lr.standing.map (·.text)).getD ""
  let irow := ((illus.bind (·.standing)).map (·.text)).getD ""
  let lead := "Recorded in the file; not checked by IDEiL. Claimed by the build: "
  ck "row: an older linked theorem is the file's claim under PILean's weaker label"
    (prow == lead ++ "Theorem linked by the author, not checked under the present rules " ++
        "(2 theorems): \"A.B.f_spec\", \"A.B.g_spec\"" &&
      lrow == lead ++ "Theorem linked by the author, not checked under the present rules: " ++
        "\"A.B.f_spec\"" &&
      irow == lead ++ "Illustration: no theorem is linked to it") s!"{prow} / {lrow} / {irow}"
  -- no row says proved, checked or verified of its own
  let positive (r : String) : Bool :=
    let t := (r.replace "not checked by IDEiL" "").replace "not checked under the present rules" ""
    ["proved", "checked", "verified", "✓"].any fun w => (t.splitOn w).length > 1
  ck "row: no standing is shown as a claim of IDEiL's"
    (!positive prow && !positive lrow && !positive irow) s!"{prow} / {lrow}"
  -- the manifest's standing must be the file's
  let withStanding := entry.replace "\"version\":"
    "\"standing\":\"proved\",\"proves\":\"X\",\"version\":"
  ck "manifest: the hash with a standing the file does not record differs"
    ((entry.splitOn "\"version\":").length == 2 &&
      verdict (only [withStanding]) rel sha == .differs)
    withStanding
  -- PILean lists a figure's PDF beside its other files: the manifest stays valid
  let pdfEntry :=
    (entry.replace s!"\"path\":\"{rel}\"" "\"path\":\"Example/Figures/x.pdf\"").replace
    "\"format\":\"png\"" "\"format\":\"pdf\""
  ck "manifest: a PDF listed beside the image keeps the manifest valid"
    ((pdfEntry.splitOn "\"format\":\"pdf\"").length == 2 &&
      verdict (only [entry, pdfEntry]) rel sha == .verified) pdfEntry
  ck "manifest: a standing that is not well formed is invalid"
    (verdict (only [entry.replace "\"version\":" "\"standing\":\"proved\",\"version\":"]) rel sha
      == .invalid)
  -- PILean's current words in the manifest: `linked` and `theorems`
  ck "manifest: a linked standing with its theorems is read (it differs: the file records none)"
    (verdict (only [entry.replace "\"version\":"
      "\"standing\":\"linked\",\"theorems\":\"X\",\"version\":"]) rel sha == .differs)
  ck "manifest: a standing value IDEiL does not know makes the manifest invalid"
    (verdict (only [entry.replace "\"version\":" "\"standing\":\"other\",\"version\":"]) rel sha
      == .invalid)
  -- the page of the figure on the workspace's built blueprint site, and `p`
  let slugOk := figurePageSlug "Example.divisorGraph" == "Example.divisorGraph" &&
    (figurePageSlug "A.«b c»").startsWith "A._b_c_-" &&
    (figurePageSlug "A.«b c»").length == "A._b_c_-".length + 12
  ck "figure page: its address is PILean's (the name, or the name made plain and its hash)" slugOk
    (figurePageSlug "A.«b c»")
  let tmp : System.FilePath := s!"/tmp/ideil-image-standing-{← LeanTests.Support.uniqueTag}"
  let site := tmp / "site"
  IO.FS.createDirAll (site / "Example" / "Figures")
  IO.FS.writeFile (site / "manifest.json") manifest
  IO.FS.writeBinFile (site / rel) png
  let bsite := tmp / "bsite"
  IO.FS.createDirAll (bsite / "Figures" / "Example.divisorGraph")
  -- (a page longer than the bytes read, as a real one is)
  IO.FS.writeFile (bsite / "Figures" / "Example.divisorGraph" / "index.html")
    (String.ofList (List.replicate 4096 (Char.ofNat 120)))
  let withPage := (← readImage (site / rel) (site := bsite.toString)).toOption.bind (·.info.source)
  let noPage := (← readImage (site / rel) (site := (tmp / "none").toString)).toOption.bind
    (·.info.source)
  ck "figure page: found on the built site, not elsewhere"
    ((withPage.bind (·.figurePage)) == some "Figures/Example.divisorGraph/index.html" &&
      (noPage.bind (·.figurePage)).isNone) s!"{repr withPage}"
  let page := "Figures/Example.divisorGraph/index.html"
  let src2 : ImageSource := { src with figurePage := some page }
  let info2 : ImageInfo := { info with source := some src2 }
  let (st2, _) := st0.openImageDoc (fig / "Example.divisorGraph.png") (some info2) png.size
  let bp : BlueprintState :=
    { st2.blueprint with detected := true, outDir := bsite.toString, outExists := true }
  let st2 : State := { st2 with blueprint := bp }
  let (_, pc) := updateKey st2 (.char 'p')
  let (_, pn) := updateKey st (.char 'p')
  ck "tab: p opens the figure's page through Blueprint: Open, and says why not without one"
    ((pc.any fun | .io (.serveSite d) => d.toString == bsite.toString | _ => false) &&
      !(pn.any fun | .io (.serveSite _) => true | _ => false))
    s!"{repr pc} {repr pn}"
  Ideil.Rt.IO.removeAll tmp

end LeanTests.ImageSource
