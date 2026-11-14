/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeImport
import LeanTests.Support

/-!
# VS Code colour theme import and export

Run from `LeanTests/Gui.lean`'s `main` (`run`). Checks of `Ideil/Project/ThemeImport.lean` and of
the commands and the designer's import preview:

1. the JSON-with-comments reader: comments, trailing commas, strings that hold `//`, long numbers,
   deep nesting, an unclosed comment;
2. the fixture `tests/fixtures/theme-import/sample-color-theme.json` (synthetic, with an `include`
   in a subfolder): its counts worked out by hand, its blended colours, its token rules matched by
   scope prefix and through the fallbacks, `.default` where it sets nothing;
3. the round trip: exporting Dark 2026 and importing the result gives the same theme slot for slot
   and the same bytes on a second export; the same for every built-in preset;
4. hostile files: absolute, `~`, `..` and non-`.json` includes, links, cycles, chains deeper than
   four files, files over the size limit, deep nesting, invalid colours; each refused with one
   message or read without effect, nothing outside the theme's folder read;
5. the export's refusals: a name that is not `.json`, an existing file that is not a colour theme.
-/

namespace ThImport

open Ideil.UI Ideil.Project Ideil.Term
open LeanTests.Support (Check withRtTempDir)

/-- The fixture's folder. -/
def fixtureDir : System.FilePath := "tests/fixtures/theme-import"

/-- The import of a text with includes, the error as a string. -/
def imp (t : String) (incs : Array (String × String) := #[]) (file := "t.json") :
    Except String (ThemeSpec × ThemeRules.ThemeMode × ThemeImportReport) :=
  ThemeImport.ofTexts t incs file

/-- The error of an import, `""` when it succeeded. -/
def errOf {α : Type} (e : Except String α) : String :=
  match e with | .error m => m | .ok _ => ""

/-- `#RRGGBB` as a colour. -/
def rgb (v : Nat) : Color := .rgb (v / 65536 % 256).toUInt8 (v / 256 % 256).toUInt8 (v % 256).toUInt8

/-- The JSON-with-comments reader. -/
def stripChecks (ck : Check) : IO Unit := do
  let t := "// head\n{ \"a\": \"x // not a comment\", /* block */ \"b\": [1, 2,], \"c\": 3, }"
  let ok := match ThemeImport.parse t with
    | .ok j => (j.getObjValAs? String "a").toOption == some "x // not a comment" &&
      ((j.getObjVal? "b").toOption.bind fun b => (b.getArr?).toOption.map (·.size)) == some 2
    | .error _ => false
  ck "TH8: comments and trailing commas are taken out, // inside a string is kept" ok
    s!"{ThemeImport.strip t |>.toOption}"
  let long := "{\"n\": " ++ String.ofList (List.replicate 5000 '9') ++ ", \"e\": 1e999999999}"
  ck "TH8: a long number and a number with an exponent read as 0"
    ((ThemeImport.strip long).toOption == some "{\"n\": 0,\"e\": 0}") ""
  let deep := String.ofList (List.replicate 100000 '[') ++ String.ofList (List.replicate 100000 ']')
  ck "TH8: nesting deeper than 64 levels is refused with one message"
    (errOf (imp deep) == "nested deeper than 64 levels") (errOf (imp deep))
  ck "TH8: an unclosed comment is refused" (errOf (imp "{ /* open") == "a comment is not closed") ""
  ck "TH8: a file that is not a JSON object is refused"
    ((errOf (imp "[1, 2]")).startsWith "not a colour theme" &&
      (errOf (imp "{\"a\": }")).startsWith "not valid JSON") (errOf (imp "{\"a\": }"))

/-- The fixture, from the files on disk. -/
def fixtureChecks (ck : Check) : IO Unit := do
  let r ← ThemeImport.load (fixtureDir / "sample-color-theme.json")
  match r with
  | .error e => ck "TH8: the fixture imports" false e
  | .ok (sp, mode, rep) =>
    ck "TH8: the fixture's counts: 12 keys read, 4 ignored, 17 slots set, 171 at default"
      (rep.keysRead == 12 && rep.keysIgnored == 4 && rep.slotsSet == 17 &&
        rep.slotsDefault == 171 && rep.included == 1 && rep.name == "Sample Night" &&
        rep.file == "sample-color-theme.json" && mode == .dark)
      s!"{repr rep}"
    ck "TH8: the fixture's contrast problems are the theme's declared pairs below their target"
      (rep.contrast == (ThemeRules.failures sp).size) s!"{rep.contrast}"
    let g := sp.get
    ck "TH8: the including file's colours win; #RGB is read; the base's colours are kept"
      ((g .editor).fg == rgb 0xE0E8F0 && (g .editor).bg == rgb 0x101820 &&
        (g .borderActive).fg == rgb 0x4488CC && (g .focusBorder).fg == rgb 0x4488CC &&
        (g .sidebar).bg == rgb 0x182028 && (g .status).bg == rgb 0x203040 &&
        (g .infoGoal).fg == rgb 0xE0E8F0)
      s!"{repr (g .editor)}"
    ck "TH8: #RRGGBBAA is blended over the slot's surface (the side bar, the panel, the editor)"
      ((g .border).fg == rgb 0x8C1014 && (g .panelBorder).fg == rgb 0x880C10 &&
        (g .selection).bg == rgb 0x203C60)
      s!"{repr (g .border)} {repr (g .selection)}"
    ck "TH8: token rules match by scope prefix (comment, string, variable) with their font style"
      ((g .tokComment) == { fg := rgb 0x708090, italic := true } &&
        (g .tokDocComment) == { fg := rgb 0x708090, italic := true } &&
        (g .tokString).fg == rgb 0xA0C080 && (g .tokChar).fg == rgb 0xA0C080 &&
        (g .semVariable).fg == rgb 0xE0C080 && (g .semProperty).fg == rgb 0xE0C080)
      s!"{repr (g .tokComment)}"
    ck "TH8: a token slot with no rule of its own takes its generic fallback (keyword.control)"
      ((g .tokKeyword) == { fg := rgb 0xC080FF, bold := true } &&
        (g .tokHashCommand) == { fg := rgb 0xC080FF, bold := true })
      s!"{repr (g .tokKeyword)}"
    ck "TH8: what the theme leaves unset stays .default (no invented colour)"
      ((g .cursor) == {} && (g .tokNumber) == {} && (g .semFunction) == {} &&
        (g .terminal) == {} && (g .ansiRed) == {} && (g .tabActive) == {} &&
        sp.styles.size == ThemeSlot.all.size)
      s!"{repr (g .cursor)}"

/-- Export then import. -/
def roundChecks (ck : Check) : IO Unit := do
  let d := ThemeSpec.dark2026
  let t1 := ThemeImport.exportText d
  match imp t1 with
  | .error e => ck "TH8: the export of Dark 2026 imports" false e
  | .ok (sp, _, rep) =>
    let diff := ThemeSlot.all.filter fun sl => sp.get sl != d.complete.get sl
    ck "TH8: exporting Dark 2026 and importing it gives the same theme, slot for slot"
      (diff.isEmpty && sp.name == d.name && sp.radiusPx == d.radiusPx)
      s!"{diff.map (·.key)}"
    let t2 := ThemeImport.exportText sp
    ck "TH8: a second export gives the same bytes" (t2 == t1) s!"{t1.length} {t2.length}"
    ck "TH8: the export's import reads every key it wrote (none ignored)"
      (rep.keysIgnored == 0) s!"{repr rep}"
  let bad := ThemeSpec.presets.filter fun p =>
    match imp (ThemeImport.exportText p) with
    | .ok (sp, _, _) => ThemeSlot.all.any fun sl => sp.get sl != p.complete.get sl
    | .error _ => true
  ck "TH8: every built-in preset survives export and import slot for slot (Dark+, 16 colours, …)"
    bad.isEmpty s!"{bad.map (·.name)}"
  let ex := ThemeImport.ideilStyles d
  ck "TH8: Dark 2026's VS Code keys carry every slot (no ideil section); Dark+ needs one"
    (ex.isEmpty && !(ThemeImport.ideilStyles .darkPlus).isEmpty &&
      !(ThemeImport.exportText d).contains "\"ideil\"") s!"{ex.size}: {ex.map (·.1.key)}"
  ck "TH8: the export names its file as VS Code's themes are named"
    (ThemeImport.exportFileName "Dark 2026" == "dark-2026-color-theme.json" &&
      ThemeImport.exportFileName "<>" == "theme-color-theme.json") ""

/-- Hostile includes and files, pure. -/
def hostileChecks (ck : Check) : IO Unit := do
  let inc (p : String) := s!"\{\"include\": {Lean.Json.renderString p}, \"colors\": \{}}"
  let base := "{\"colors\": {\"editor.background\": \"#000000\"}}"
  let refused := #["/etc/passwd.json", "~/x.json", "../x.json", "a/../../x.json", "a/../b.json",
    "x.txt", "", "a\\b.json", "a‮b.json"].filter fun p =>
    (imp (inc p) #[(p, base)]).toOption.isSome
  ck "TH8: absolute, ~, .., non-.json and odd include paths are refused"
    refused.isEmpty s!"{refused}"
  let cyc := imp (inc "a.json") #[("a.json", inc "b.json"), ("b.json", inc "a.json")]
  ck "TH8: an include cycle is refused" ((errOf cyc).endsWith "(a cycle)") (errOf cyc)
  let chain (n : Nat) := (List.range n).toArray.map fun i =>
    (s!"f{i}.json", if i + 1 < n then inc s!"f{i + 1}.json" else base)
  ck "TH8: a chain of four includes is read, five is refused"
    ((imp (inc "f0.json") (chain 4)).toOption.isSome &&
      (errOf (imp (inc "f0.json") (chain 5))).startsWith "includes nest deeper")
    (errOf (imp (inc "f0.json") (chain 5)))
  let sub := imp (inc "sub/a.json") #[("sub/a.json", inc "b.json"), ("sub/b.json", base)]
  ck "TH8: a nested include is resolved from the including file's folder"
    ((sub.toOption.map fun (sp, _, _) => (sp.get .editor).bg) == some (rgb 0)) (errOf sub)
  let colours := "{\"colors\": {\"editor.background\": \"#12\", \"editor.foreground\": 5, \
    \"focusBorder\": \"#GGGGGG\", \"panel.border\": \"#1234567\", \"sideBar.background\": \
    \"red\"}, \"tokenColors\": [3, {\"scope\": \"comment\", \"settings\": {\"foreground\": \
    \"#zz\"}}, {\"scope\": \"-x (y | z)\", \"settings\": {}}]}"
  match imp colours with
  | .ok (sp, _, rep) =>
    ck "TH8: invalid colours, rules and selectors are ignored and counted"
      (ThemeSlot.all.all (fun sl => let st := sp.get sl; st.fg == .default && st.bg == .default) &&
        rep.keysRead == 0 && rep.keysIgnored == 8) s!"{repr rep}"
  | .error e => ck "TH8: invalid colours, rules and selectors are ignored and counted" false e

/-- Hostile files on disk: links, size, the export's refusals. -/
def diskChecks (ck : Check) : IO Unit := withRtTempDir fun dir => do
  let sh (script : String) : IO Unit := do
    let o ← IO.Process.output { cmd := "/bin/sh", args := #["-c", script], cwd := some dir }
    if o.exitCode != 0 then throw (IO.userError s!"sh: {script}: {o.stderr}")
  let base := "{\"colors\": {\"editor.background\": \"#010203\"}}"
  IO.FS.createDirAll (dir / "theme")
  IO.FS.writeFile (dir / "outside.json") base
  IO.FS.writeFile (dir / "theme" / "t.json") "{\"include\": \"./l.json\"}"
  sh "ln -s ../outside.json theme/l.json && mkdir theme/d && ln -s .. theme/dl"
  let r ← ThemeImport.load (dir / "theme" / "t.json")
  ck "TH8: an include that is a link is not followed out of the theme's folder"
    ((errOf r).endsWith "goes through a link, which is not followed") (errOf r)
  IO.FS.writeFile (dir / "theme" / "t2.json") "{\"include\": \"dl/outside.json\"}"
  let r ← ThemeImport.load (dir / "theme" / "t2.json")
  ck "TH8: an include through a linked folder is not followed"
    ((errOf r).endsWith "goes through a link, which is not followed") (errOf r)
  IO.FS.writeFile (dir / "theme" / "big.json")
    ("{\"name\": \"" ++ String.ofList (List.replicate (2 * 1024 * 1024 + 10) 'x') ++ "\"}")
  let r ← ThemeImport.load (dir / "theme" / "big.json")
  ck "TH8: a file over 2 MiB is refused" ((errOf r).endsWith "larger than 2 MiB") (errOf r)
  let r ← ThemeImport.load (dir / "theme" / "d")
  ck "TH8: a folder is refused" (errOf r == "it is not a file") (errOf r)
  -- an export: not .json, an existing file that is not a theme, a theme replaced
  let (ok1, _) ← ThemeImport.save .dark2026 (dir / "x.conf")
  IO.FS.writeFile (dir / "notes.json") "{\"todo\": 1}"
  let (ok2, _) ← ThemeImport.save .dark2026 (dir / "notes.json")
  let (ok3, m3) ← ThemeImport.save .dark2026 (dir / "mine.json")
  let (ok4, _) ← ThemeImport.save .light (dir / "mine.json")
  let back ← ThemeImport.load (dir / "mine.json")
  ck "TH8: export refuses a non-.json name and a file that is not a colour theme, replaces a theme"
    (!ok1 && !ok2 && ok3 && ok4 && (← IO.FS.readFile (dir / "notes.json")) == "{\"todo\": 1}" &&
      (back.toOption.map fun (sp, _, _) => sp.name) == some "Light+")
    m3

/-- Every check of the import and export core. -/
def run (ck : Check) : IO Unit := do
  stripChecks ck
  fixtureChecks ck
  roundChecks ck
  hostileChecks ck
  diskChecks ck

end ThImport
