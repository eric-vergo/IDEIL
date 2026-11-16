/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeImport
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ThDesigner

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
5. the export's refusals: a name that is not `.json`, an existing file that is not a colour theme;
6. the commands (palette, View menu, the designer's `I` and `E`) and the path picks they make;
7. the import preview: the imported theme is the preview's (and the window's) before it is
   accepted, no recipe job runs meanwhile, only viewing keys act; Esc, Cancel, closing the tab or
   a theme picked elsewhere leave everything as it was; Enter makes it the edited theme, the theme
   it replaced on the undo history, its recipe fitted by the recipe job (exact).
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
def rgb (v : Nat) : Color :=
  .rgb (v / 65536 % 256).toUInt8 (v / 256 % 256).toUInt8 (v % 256).toUInt8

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
    ck "TH8: the fixture's counts: 12 keys read, 4 ignored, 17 slots set, the rest at default"
      (rep.keysRead == 12 && rep.keysIgnored == 4 && rep.slotsSet == 17 &&
        rep.slotsDefault == ThemeSlot.all.size - 17 && rep.included == 1 &&
        rep.name == "Sample Night" &&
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
    (themeExportFileName "Dark 2026" == "dark-2026-color-theme.json" &&
      themeExportFileName "<>" == "theme-color-theme.json") ""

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
  -- an export: not .json, an existing file that is not a theme, a theme replaced only when asked
  let isWritten (r : ThemeImport.ExportResult) : Bool :=
    match r with | .written _ => true | _ => false
  let isRefused (r : ThemeImport.ExportResult) : Bool :=
    match r with | .refused _ => true | _ => false
  let r1 ← ThemeImport.save .dark2026 (dir / "x.conf")
  IO.FS.writeFile (dir / "notes.json") "{\"todo\": 1}"
  let r2 ← ThemeImport.save .dark2026 (dir / "notes.json")
  let r3 ← ThemeImport.save .dark2026 (dir / "mine.json")
  let r4 ← ThemeImport.save .light (dir / "mine.json")
  let kept ← ThemeImport.load (dir / "mine.json")
  let r5 ← ThemeImport.save .light (dir / "mine.json") (replace := true)
  let back ← ThemeImport.load (dir / "mine.json")
  ck "TH8: export refuses a non-.json name and a file that is not a colour theme, writes a new one"
    (isRefused r1 && isRefused r2 && isWritten r3 &&
      (← IO.FS.readFile (dir / "notes.json")) == "{\"todo\": 1}") s!"{repr r3}"
  ck "export over an existing colour theme asks first; it is replaced only after the yes"
    (r4 == .ask false && (kept.toOption.map fun (sp, _, _) => sp.name) == some "Dark 2026" &&
      isWritten r5 && (back.toOption.map fun (sp, _, _) => sp.name) == some "Light+") s!"{repr r4}"
  -- a link at the path: replaced by the new file, the file it points to left as it is
  let target := dir / "theirs-color-theme.json"
  let _ ← ThemeImport.save .dark2026 target
  let before ← IO.FS.readFile target
  let _ ← Ideil.Rt.IO.runUngated
    { cmd := "ln", args := #["-s", target.toString, (dir / "link.json").toString] }
  let r6 ← ThemeImport.save .light (dir / "link.json")
  let r7 ← ThemeImport.save .light (dir / "link.json") (replace := true)
  let linked ← ThemeImport.load (dir / "link.json")
  ck "export onto a link asks (saying it is a link), then replaces the link, not its target"
    (r6 == .ask true && isWritten r7 && !(← Ideil.Rt.IO.isLink (dir / "link.json")) &&
      (← IO.FS.readFile target) == before &&
      (linked.toOption.map fun (sp, _, _) => sp.name) == some "Light+") s!"{repr r6} {repr r7}"
  -- a write that fails leaves the old file whole and no temporary file
  Ideil.Rt.TestHooks.durableStandIn.set (some fun st =>
    if st == "rename" then throw (IO.userError "disk full") else pure ())
  let r8 ← ThemeImport.save .dark2026 (dir / "mine.json") (replace := true)
  Ideil.Rt.TestHooks.durableStandIn.set none
  let temps := (← Ideil.Rt.IO.listDir dir).filter (·.endsWith ".tmp")
  let still ← ThemeImport.load (dir / "mine.json")
  ck "export: a write that fails leaves the old theme whole and no temporary file"
    (isRefused r8 && temps.isEmpty && (still.toOption.map fun (sp, _, _) => sp.name) ==
      some "Light+") s!"{temps}"

/-! ## The commands and the import preview -/

open ThDesigner (base openD feed key runJobs ted cacheOf)
open ThemePreview (specHash)

/-- The fixture imported, as the job answers it. -/
def fixture : IO (ThemeSpec × ThemeImportReport) := do
  match ← ThemeImport.load (fixtureDir / "sample-color-theme.json") with
  | .ok (sp, _, r) => return (sp, r)
  | .error e => throw (IO.userError e)

/-- The recipe jobs among `cmds`. -/
def recipeJobs (cmds : Array Cmd) : Array (ThemeSpec × Bool × UInt64) :=
  cmds.filterMap fun | .io (.themeRecipe sp f k _) => some (sp, f, k) | _ => none

/-- The commands, the menu and the path picks. -/
def commandChecks (ck : Check) : IO Unit := do
  let s := base 140 40 .dark2026Term
  let (_, c1) := Command.run .importVsCodeTheme s
  let (_, c2) := Command.run .exportVsCodeTheme s
  ck "TH8: Import asks for a theme file, Export for the file to write (path picks)"
    (c1.any (fun | .io (.pickPath .themeImport _) => true | _ => false) &&
      c2.any (fun | .io (.pickPath .themeExport _) => true | _ => false)) s!"{c1.size} {c2.size}"
  let view := (MenuTree.guiEntries "View").map (·.title)
  ck "TH8: both commands are in the View menu, after Save Theme, and in the palette"
    (view.contains "Import VS Code Color Theme…" && view.contains "Export Color Theme for VS Code…"
      && (view.findIdx? (· == "Import VS Code Color Theme…")) ==
        (view.findIdx? (· == "Save Theme")).map (· + 1) &&
      Command.all.contains .importVsCodeTheme && Command.all.contains .exportVsCodeTheme &&
      Command.importVsCodeTheme.title == "Preferences: Import VS Code Color Theme…" &&
      Command.exportVsCodeTheme.title == "Preferences: Export Color Theme for VS Code…") s!"{view}"
  let p : System.FilePath := "/tmp/th8/x.json"
  let (_, c3) := update s (.app (.pathPicked .themeImport (.picked p)))
  ck "TH8: a picked theme file is imported off the main thread"
    (c3.any fun | .io (.importTheme q) => q == p | _ => false) ""
  -- no native save panel: the path prompt, its query a file name from the theme's name
  let (s4, _) := update s (.app (.pathPicked .themeExport .unsupported))
  let q? := match s4.overlay with | some (.quickPick q) => some q | _ => none
  ck "TH8: Export's path prompt starts with the theme's file name"
    (q?.any fun q => q.query.endsWith "/dark-2026-color-theme.json" && q.pathKind == .themeExport)
    s!"{q?.map (·.query)}"
  -- the prefilled file name is selected: typing replaces it; an absolute path replaces it all
  let folder :=
    (q?.map fun q => (q.query.dropEnd "dark-2026-color-theme.json".length).toString).getD ""
  ck "export prompt: the prefilled file name is selected, its folder is not"
    (q?.any fun q => q.selectAll && q.selFrom == folder.length && q.prefill == q.query) ""
  let typed (s : State) (t : String) : State :=
    t.foldl (fun s c => (update s (key (.char c))).1) s
  let qOf (s : State) : String := match s.overlay with | some (.quickPick q) => q.query | _ => "?"
  ck "export prompt: typing replaces the file name"
    (qOf (typed s4 "mine.json") == folder ++ "mine.json") (qOf (typed s4 "mine.json"))
  let s4r := (update s4 (key .right)).1
  ck "export prompt: an absolute path typed after the prefill replaces the whole text"
    (qOf (typed s4r "/tmp/qa/x.json") == "/tmp/qa/x.json" &&
      typedPath (qOf (typed s4 "/tmp/qa/y.json")) == "/tmp/qa/y.json")
    s!"{qOf (typed s4r "/tmp/qa/x.json")} {qOf (typed s4 "/tmp/qa/y.json")}"
  let s4p := (update s4r (.key (.paste "/tmp/qa/z.json"))).1
  ck "export prompt: an absolute path pasted after the prefill replaces the whole text"
    (qOf s4p == "/tmp/qa/z.json") (qOf s4p)
  ck "export prompt: a relative name typed after the prefill is appended, as before"
    (qOf (typed s4r "x") == folder ++ "dark-2026-color-theme.jsonx") ""
  -- an existing colour theme: the question, Cancel selected
  let (s9, _) := update s (.app (.themeExportAsk p false))
  let d9 := s9.dialog?
  ck "export: an existing theme gives the question `… already exists. Replace it?`, Cancel selected"
    (d9.any fun d => d.body[0]? == some "x.json already exists. Replace it?" &&
      d.buttons.map (·.1) == #["Replace", "Cancel"] && d.sel == 1) s!"{repr d9}"
  let (s10, c10) := update s9 (key .enter)
  ck "export: Enter on the question (Cancel) writes nothing"
    (s10.dialog?.isNone && !c10.any fun | .io (.exportTheme ..) => true | _ => false) ""
  let (s11, _) := update s9 (key .left)
  let (_, c11) := update s11 (key .enter)
  ck "export: Replace writes the theme in use there, replacing the file"
    (c11.any fun | .io (.exportTheme sp q true) => q == p && sp == s.themeSpec | _ => false) ""
  let (s12, _) := update s (.app (.themeExportAsk p true))
  ck "export: the question over a link says that the link is replaced, its target left"
    (s12.dialog?.any fun d => d.body.any (·.startsWith "It is a symbolic link")) ""
  let (_, c5) := update s (.app (.pathPicked .themeExport (.picked p)))
  ck "TH8: Enter on the prompt writes the theme in use there"
    (c5.any fun | .io (.exportTheme sp q false) => q == p && sp == s.themeSpec | _ => false) ""
  let (s6, _) := openD s
  let (_, c6) := update s6 (key (.char 'I'))
  let (_, c7) := update s6 (key (.char 'E'))
  ck "TH8: I and E in the designer import and export"
    (c6.any (fun | .io (.pickPath .themeImport _) => true | _ => false) &&
      c7.any (fun | .io (.pickPath .themeExport _) => true | _ => false)) ""
  let (s8, _) := update s (.app (.themeImported p none "nested deeper than 64 levels"))
  ck "TH8: a file that cannot be imported gives one message and changes nothing"
    (s8.message == "Cannot import x.json: nested deeper than 64 levels" &&
      s8.themeSpec == s.themeSpec && s8.docs.size == s.docs.size) s8.message

/-- The import preview, accepted and cancelled. -/
def previewChecks (ck : Check) : IO Unit := do
  let (sp, rep) ← fixture
  let p := fixtureDir / "sample-color-theme.json"
  -- the designer open on Dark 2026 with its recipe
  let (s0, c0) := openD (base 140 40 .dark2026Term)
  let s0 := runJobs s0 c0
  let prev := s0.themeSpec
  let r0 := (ted s0).recipe?
  let frame0 := (cacheOf s0).frame
  let (s1, c1) := update s0 (.app (.themeImported p (some (sp, rep)) ""))
  let c := cacheOf s1
  ck "TH8: the imported theme is in the preview before it is accepted (the window shows it too)"
    (s1.themeSpec == sp && (ted s1).importing?.isSome && c.key.spec == specHash sp &&
      c.frame.cols > 0 && c.frame.cells != frame0.cells) s!"{c.key.spec} {specHash sp}"
  ck "TH8: the header shows Accept, Cancel and the counts; no recipe job runs meanwhile"
    (ThemeEditor.tools s1 140 == #[(1, "[Accept]", .accept), (10, "[Cancel]", .cancel)] &&
      (ThemeEditor.toolbarInfo s1 400).startsWith
        s!"Import \"Sample Night\" (sample-color-theme.json): \
          {rep.summary ((ThemeEditor.failuresNow? s1).map (·.size))}" &&
      -- narrower, a shorter form that fits whole
      (ThemeEditor.toolbarInfo s1 80).startsWith "Import \"Sample Night\"" &&
      ThemeEditor.infoX s1 80 + (ThemeEditor.toolbarInfo s1 80).length ≤ 80 &&
      (recipeJobs c1).isEmpty && (ted s1).recipe? == r0 &&
      ThemeEditor.sourceOf s1 .tokKeyword == "preset" &&
      s1.seedRgb? .background == some ⟨0x10, 0x18, 0x20⟩)
    (ThemeEditor.toolbarInfo s1 120)
  -- an edit key is refused, a viewing key acts
  let (s2, _) := update s1 (key (.char 'r'))
  let (s3, _) := update s2 (key (.char 's'))
  ck "TH8: while it is shown edit keys only say what to do; viewing keys act"
    (s2.themeSpec == sp && (ted s2).hint.startsWith "Enter accepts" &&
      (ted s3).scene != (ted s2).scene) (ted s2).hint
  -- Esc: everything as it was
  let (s4, _) := update s1 (key .esc)
  ck "TH8: Esc cancels: the theme, the recipe and the undo history as they were"
    (s4.themeSpec == prev && (ted s4).importing?.isNone && (ted s4).recipe? == r0 &&
      (ted s4).undo.size == (ted s0).undo.size && s4.cur.kind == .themeEditor) (ted s4).hint
  -- closing the designer's tab cancels too; a theme picked meanwhile ends the import
  let (s5, _) := Command.run .closeTab s1
  ck "TH8: closing the designer while an import is shown cancels it"
    (s5.themeSpec == prev) s5.themeSpec.name
  let (s6, _) := Command.run .themeLight s1
  let (s6, _) := update s6 (.focus true)
  ck "TH8: a theme picked elsewhere meanwhile ends the import (that theme stays)"
    (s6.themeSpec == ThemeSpec.light && (ted s6).importing?.isNone) ""
  -- Enter: the edited theme, its recipe fitted by the recipe job
  let (s7, c7) := update s1 (key .enter)
  let jobs := recipeJobs c7
  ck "TH8: Enter accepts: the edited theme, the previous on the undo history, its fit asked"
    (s7.themeSpec == sp && (ted s7).importing?.isNone && (ted s7).undo.size ==
      (ted s0).undo.size + 1 && jobs.size == 1 && jobs.all fun (q, f, _) => q == sp && !f)
    s!"{jobs.size}"
  let s8 := runJobs s7 c7
  ck "TH8: the fitted recipe derives the imported theme exactly"
    ((ted s8).recipe?.any fun r => (r.derive r.mode).complete == sp.complete) ""
  let (s9, _) := update s8 (key (.char 'z'))
  ck "TH8: z undoes the import" (s9.themeSpec == prev) s9.themeSpec.name
  -- Save during the preview is refused
  let (_, c10) := Command.run .saveTheme s1
  ck "TH8: Save during the preview writes nothing"
    (c10.all fun | .io (.saveThemeHome ..) => false | .io (.saveTheme ..) => false | _ => true) ""

/-- Every check of the import and export, with the import preview. -/
def run (ck : Check) : IO Unit := do
  stripChecks ck
  fixtureChecks ck
  roundChecks ck
  hostileChecks ck
  diskChecks ck
  commandChecks ck
  previewChecks ck

end ThImport
