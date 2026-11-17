/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import IdeilGui.Script
import IdeilGui.Menu
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Flow
import LeanTests.Support.Mouse

/-!
# Per-type language tests

Checks for the per-type languages, run from `LeanTests/Gui.lean`'s `main`: `Lang.ofPath`, the six
scanners over `tests/fixtures/lang/*` (per-line kinds, state back to the initial one at EOF),
`MarkdownLex.inlines`, `Outline.symbols`, `noEngineFor`, `abbrevOn`, the status item,
`prepareFrame` per language, the pick (`Change Language Mode`), the project-config notice, the
stub (status run, click, pick `TOML`), and the cells `tests/gui/lang_mouse.txt` clicks.

## References

* `docs/design/lean-features.md`
-/

namespace PerTypeLanguages

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Lang
open LeanTests.Support (Check evs)
open LeanTests.Support.Mouse (press release)

private def fix : System.FilePath := "tests/fixtures/lang"

private def linesOf (txt : String) : Array String :=
  let ls := (txt.splitOn "\n").toArray
  if ls.back? == some "" then ls.pop else ls

/-- Scan every line; the spans of each line and the state at EOF. -/
def scanAll (lang : Lang) (lines : Array String) : Array (Array Lex.Span) × Scan.LineState :=
  Id.run do
  let mut st := Scan.initState lang
  let mut out := #[]
  for l in lines do
    let (sp, st') := Scan.scanLine lang st l
    out := out.push sp; st := st'
  return (out, st)

/-- The kind of the span whose text is `tok` on line `i`. -/
def kindOf (lines : Array String) (spans : Array (Array Lex.Span)) (i : Nat) (tok : String) : Option
  Lex.Kind :=
  let cs := (lines.getD i "").toList.toArray
  (spans.getD i #[]).findSome? fun s =>
    if String.ofList (cs.extract s.start s.stop).toList == tok then some s.kind else none

/-- The kind covering column `c` of line `i`. -/
def kindAt (spans : Array (Array Lex.Span)) (i c : Nat) : Lex.Kind := Lex.kindAt
  (spans.getD i #[]) c

/-- Sorted, non-overlapping, inside the line. -/
def wellFormed (lines : Array String) (spans : Array (Array Lex.Span)) : Bool :=
  (List.range lines.size).all fun i =>
    let sp := spans.getD i #[]
    let n := (lines.getD i "").length
    (List.range sp.size).all fun k =>
      let s := sp[k]!
      s.start < s.stop && s.stop ≤ n && (k == 0 || sp[k-1]!.stop ≤ s.start)

private def pick? (s : State) : Option QuickPickState :=
  match s.overlay with | some (.quickPick q) => some q | _ => none

private def labelAt (s : State) (c r : Nat) : String :=
  match pick? s, s.pickGeo? with
  | some q, some (_, g) =>
    match q.rowAt g c r with
    | some (k, _) => ((q.filtered[k]?).bind fun (i, _) => q.items[i]?).map (·.label) |>.getD ""
    | none => ""
  | _, _ => ""

/-- The GUI the script resizes to: 140×40, the sidebar, the command bar and the chrome on, the
file `gui-drive.sh` copies (`/tmp/ideil-gui-drive.XXXXXX/sample.md`) after the engine said
`engine: -` (`IDEIL_GIT=off`: no branch). -/
def gui (txt : String) (cols := 140) (rows := 40) : State :=
  let p : System.FilePath := "/tmp/ideil-gui-drive.abcdef/sample.md"
  let d : EditorDoc :=
    ({ buf := Buffer.ofString txt, doc := { path := p, displayName := p.toString } } :
    EditorDoc).withLang
  let s0 : State := State.ofDoc d cols rows
  let s : State := { s0 with isGui := true }
  let s : State := { s with engineLabel := "engine: -" }
  let s : State := { s with kernelLabel := "kernel: -" }
  let s : State := { s with checkLabel := "check: -" }
  let s := { s with prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- `tests/gui/lang_mouse.txt`'s cells (140 × 40): the status bar's `{} Markdown` item and the
language pick's `TOML` row. -/
def scriptLang : Nat × Nat := (132, 39)
private def scriptToml : Nat × Nat := (70, 3)

/-- The per-type language checks. -/
def run (check : Check) : IO Unit := do
  -- 1. Lang
  let table : List (String × Lang) :=
    [("a.lean", .lean), ("lakefile.lean", .lean), ("x/lakefile.toml", .toml),
    ("lake-manifest.json", .json), ("lean-toolchain", .text), ("README.md", .markdown),
      ("NOTES.MD", .markdown),
    ("a.toml", .toml), ("b.json", .json), ("c.yml", .yaml), ("d.yaml", .yaml), ("e.sh", .shell),
    ("f.bash", .shell), ("g.zsh", .shell), ("h.py", .python), ("i.txt", .text), ("Makefile", .text),
    ("a.png", .text), ("untitled-1.lean", .lean)]
  let bad := table.filter fun (p, l) => Lang.ofPath p != l
  check "language: ofPath maps every listed file name" bad.isEmpty s!"{bad.map (·.1)}"
  check "Lang names, ofName?, engine, abbrevs, comments"
    ((Lang.all.map (·.name)) == #["Lean 4", "Markdown", "TOML", "JSON", "YAML", "Shell", "Python",
      "Plain Text"] &&
     Lang.all.all (fun l => Lang.ofName? l.name == some l) && Lang.ofName? "Rust" == none &&
     (Lang.all.filter (·.hasEngine)) == #[.lean] && (Lang.all.filter (·.abbrevs)) ==
       #[.lean, .markdown] &&
     Lang.lean.commentPrefix == some "--" && Lang.toml.commentPrefix == some "#" &&
       Lang.json.commentPrefix == none) ""
  check "language: isProjectConfig recognises project files"
      (Lang.isProjectConfig "/r/lakefile.lean" && Lang.isProjectConfig
    "lakefile.toml" &&
    Lang.isProjectConfig "/r/lake-manifest.json" && Lang.isProjectConfig "lean-toolchain" &&
    !Lang.isProjectConfig "/r/Main.lean" && !Lang.isProjectConfig "README.md") ""
  -- 2. scanners over the fixtures
  for f in ["sample.md", "sample.toml", "sample.json", "sample.yml", "sample.sh", "sample.py"] do
    let lang := Lang.ofPath f
    let lines := linesOf (← IO.FS.readFile (fix / f))
    let (sp, st) := scanAll lang lines
    check s!"scan {f}: well formed, back to the initial state at EOF"
      (wellFormed lines sp && st == Scan.initState lang && sp.any (!·.isEmpty)) s!"{repr st}"
    let c := Scan.Cache.build lang lines
    check s!"Scan.Cache: {f} has one start per line and splices consistently"
        (c.starts.size == lines.size + 1 && c.starts.back? ==
      some (Scan.initState lang) &&
      (Scan.Cache.deleteLines (Scan.Cache.insertLines c 2 3) 3 3).starts.size == c.starts.size) ""
  let md := linesOf (← IO.FS.readFile (fix / "sample.md"))
  let (mdS, _) := scanAll .markdown md
  check "md: heading → keyword, bold/em/code/link"
    (kindOf md mdS 0 "# Title" == some .keyword && kindOf md mdS 2 "**bold**" == some .attribute &&
     kindOf md mdS 2 "*emphasis*" == some .variable && kindOf md mdS 2 "`code`" == some .string &&
     kindOf md mdS 2 "[link]" == some .function && kindOf md mdS 2 "(https://example.com)" == some .comment) s!"{repr (mdS.getD 2 #[])}"
  check "md: quote, list marker, rule, html; TeX stays text"
    (kindOf md mdS 6 "> A quote line." == some .comment && kindOf md mdS 8 "-" == some .symbol &&
     kindOf md mdS 17 "---" == some .symbol && kindOf md mdS 23 "<!-- an html comment -->" ==
       some .comment &&
     kindAt mdS 9 16 == .text && kindOf md mdS 24 "1." == some .symbol) ""
  check "md: a fenced lean block is Lean-lexed (theorem → keyword), other fences → string"
    (kindOf md mdS 12 "theorem" == some .keyword && kindOf md mdS 11 "```lean" == some .string &&
     kindOf md mdS 20 "echo hi" == some .string) s!"{repr (mdS.getD 12 #[])}"
  let tm := linesOf (← IO.FS.readFile (fix / "sample.toml"))
  let (tmS, _) := scanAll .toml tm
  check
    "toml: [[require]] → keyword, name = → property, strings, numbers, dates, booleans, comments"
    (kindOf tm tmS 10 "[[require]]" == some .keyword && kindOf tm tmS 11 "name" == some .property &&
     kindOf tm tmS 11 "\"mathlib\"" == some .string && kindOf tm tmS 8 "400000" == some .number &&
     kindOf tm tmS 4 "1979-05-27T07:32:00Z" == some .number && kindOf tm tmS 7 "true" ==
       some .keyword &&
     kindOf tm tmS 0 "# Lake configuration" == some .comment && kindOf tm tmS 6 "[leanOptions]" ==
       some .keyword) ""
  check "toml: a multi-line string is carried" (kindOf tm tmS 18 "multi-line" == some .string &&
    kindOf tm tmS 19 "text\"\"\"" == some .string && kindOf tm tmS 20 "a" == some .property) ""
  let js := linesOf (← IO.FS.readFile (fix / "sample.json"))
  let (jsS, _) := scanAll .json js
  check "json: keys, strings, numbers, keywords, braces"
    (kindOf js jsS 1 "\"version\"" == some .property && kindOf js jsS 2 "\".lake/packages\"" ==
      some .string &&
     kindOf js jsS 1 "7" == some .number && kindOf js jsS 4 "null" == some .keyword && kindOf js jsS
       4 "-1.5e3" == some .number &&
     kindOf js jsS 0 "{" == some .symbol) ""
  let ym := linesOf (← IO.FS.readFile (fix / "sample.yml"))
  let (ymS, _) := scanAll .yaml ym
  check "yaml: key → property, - → symbol, block scalar continuation → string, anchors, comments"
    (kindOf ym ymS 1 "name" == some .property && kindOf ym ymS 11 "-" == some .symbol &&
     kindOf ym ymS 13 "lake build" == some .string && kindOf ym ymS 14 "lake test" ==
       some .string &&
     kindOf ym ymS 5 "&defaults" == some .variable && kindOf ym ymS 9 "*defaults" ==
       some .variable &&
     kindOf ym ymS 0 "# CI workflow" == some .comment && kindOf ym ymS 6 "\"bash\"" ==
       some .string &&
     kindOf ym ymS 15 "name" == some .property && kindOf ym ymS 17 "true" == some .keyword) ""
  let sh := linesOf (← IO.FS.readFile (fix / "sample.sh"))
  let (shS, _) := scanAll .shell sh
  check "shell: $HOME → variable, keywords, name() → function, strings, comments"
    (kindOf sh shS 5 "$HOME" == some .variable && kindOf sh shS 5 "${who}" == some .variable &&
     kindOf sh shS 10 "if" == some .keyword && kindOf sh shS 3 "greet" == some .function &&
     kindOf sh shS 7 "cleanup" == some .function && kindOf sh shS 8 "'/tmp/x'" == some .string &&
     kindOf sh shS 1 "# build helper" == some .comment && kindOf sh shS 13 "$f" == some .variable)
       ""
  let py := linesOf (← IO.FS.readFile (fix / "sample.py"))
  let (pyS, _) := scanAll .python py
  check "python: triple quote across lines, def/class names, decorators, comments, numbers"
    (kindOf py pyS 1 "\"\"\"Module docstring" == some .string && kindOf py pyS 2
      "spanning lines.\"\"\"" == some .string &&
     kindOf py pyS 3 "import" == some .keyword && kindOf py pyS 6 "@dataclass" == some .attribute &&
     kindOf py pyS 7 "Point" == some .function && kindOf py pyS 10 "norm" == some .function &&
     kindOf py pyS 11 "# a comment" == some .comment && kindOf py pyS 13 "0x1F" == some .number &&
     kindOf py pyS 18 "two'''" == some .string) ""
  -- 3. inlines (shared with the Markdown preview)
  check "markdown: MarkdownLex.inlines splits inline spans"
    (MarkdownLex.inlines "a **b** `c` [d](e)" ==
      #[.text "a ", .bold "b", .text " ", .code "c", .text " ", .link "d" "e"] &&
     MarkdownLex.inlines "![alt](p.png) *x* <b>y</b> snake_case_name" ==
       #[.image "alt" "p.png", .text " ", .em "x", .text " ", .html "<b>", .text "y", .html "</b>",
         .text " snake_case_name"] &&
     MarkdownLex.inlines "$x^2$ \\*not em\\*" == #[.text "$x^2$ *not em*"])
    s!"{repr (MarkdownLex.inlines "a **b** `c` [d](e)")}"
  -- 4. outline
  let mdSym := Outline.symbols .markdown md
  check "outline md: 3 headings with depths and ranges"
    (mdSym.map (·.name) == #["Title", "Section", "Sub"] && mdSym.map (·.depth) == #[0, 1, 2] &&
     mdSym.all (·.kind == "heading") && (mdSym[0]!).range.2.line == md.size - 1 &&
     (mdSym[1]!).range.2.line == md.size - 1 && (mdSym[2]!).range.1.line == 15 &&
       (mdSym[1]!).range.1.line == 4)
    s!"{repr mdSym}"
  let tmSym := Outline.symbols .toml tm
  check "outline toml: tables, nested by dots"
    (tmSym.map (·.name) == #["leanOptions", "require", "lean_lib"] && tmSym.all
      (·.kind == "table") &&
     (tmSym[0]!).range.2.line == 9 && (Outline.symbols .toml #["[a.b]"]).map (·.depth) == #[1])
       s!"{repr tmSym}"
  check "outline python / shell / yaml / json"
    ((Outline.symbols .python py).map (fun x => (x.name, x.depth)) ==
      #[("Point", 0), ("norm", 1), ("main", 0)] &&
     (Outline.symbols .shell sh).map (·.name) == #["greet", "cleanup"] &&
     (Outline.symbols .yaml ym).map (·.name) == #["name", "on", "defaults", "jobs", "env"] &&
     (Outline.symbols .json js).isEmpty) ""
  -- Lean has a syntactic outline too (details in LeanTests/LeanOutline.lean)
  check "outline: Lean outlines are read from the syntax"
    ((Outline.symbols .lean #["namespace N", "def a := 1", "end N"]).map
      (fun x => (x.name, x.kind, x.depth)) ==
      #[("N", "namespace", 0), ("a", "declaration", 1)]) ""
  -- 5. states: engine, abbreviations, status, frame
  let mk (p : String) (txt : String) : State :=
    (State.ofDoc ({ buf := Buffer.ofString txt, doc := { path := p } } : EditorDoc).withLang 100
      30).ensureVisible
  let sMd := mk "/w/README.md" "# Title\n"
  let sLean := mk "/w/A.lean" "def a := 1\n"
  let sToml := mk "/w/lakefile.toml" "name = \"x\"\n"
  check "noEngineFor: .md yes (editable), writable .lean no"
    (EngineBridge.noEngineFor sMd && !sMd.readOnly && !EngineBridge.noEngineFor sLean &&
     EngineBridge.noEngineFor
       { sLean with docs := sLean.docs.modify 0 fun d => { d with readOnly := true } }) ""
  check "abbrevOn: off in .toml, on in .lean and .md"
    (!sToml.abbrevOn && sLean.abbrevOn && sMd.abbrevOn &&
      !({ sLean with abbrevEnabled := false } : State).abbrevOn) ""
  let typed (s : State) (t : String) : State := t.foldl (fun s c => (updateKey s (.char c)).1) s
  check "\\alpha stays literal in .toml, becomes α in .lean"
    (((typed sToml "\\alpha ").buf.getLine 0).startsWith "\\alpha " &&
      ((typed sLean "\\alpha ").buf.getLine 0).startsWith "α ")
    s!"{(typed sToml "\\alpha ").buf.getLine 0}"
  check "statusRightParts ends {} TOML / {} Lean 4"
    ((Chrome.statusRightParts sToml).back? == some "{} TOML" &&
      (Chrome.statusRightParts sLean).back? == some "{} Lean 4") ""
  check "plain status: ` | Markdown` for a non-Lean tab, unchanged for Lean"
    (((statusText { sMd with cols := 160 }).splitOn " | Markdown").length == 2 &&
     ((statusText { sLean with cols := 160 }).splitOn "Lean 4").length == 1)
       (statusText { sMd with cols := 160 })
  check "infoview restart button only with an engine"
    (!sMd.infoState.restart && sLean.infoState.restart) ""
  let tok : Lex.SemTok := { col := 0, len := 4, kind := .function }
  let withSem (s : State) : State := s.modifyDoc fun d =>
    { d with semTokens := some { toks := #[#[tok]], text := d.buf.lines, complete := true } }
  let fT := (withSem sToml).prepareFrame
  let fL := (withSem sLean).prepareFrame
  check "prepareFrame .toml: property spans, no semantic overlay; .lean keeps the overlay"
    ((fT.cur.hl.spansFor? 0).any (·.any (·.kind == .property)) &&
     !(fT.cur.hl.spansFor? 0).any (·.any (·.kind == .function)) && fT.cur.hl.lang == .toml &&
     (fL.cur.hl.spansFor? 0).any (·.any (·.kind == .function))) s!"{repr (fT.cur.hl.spansFor? 0)}"
  -- 6. the pick
  let (p1, _) := Command.changeLanguage.run sMd
  let q := (pick? p1).getD default
  check "Change Language Mode: every language, Markdown current and selected"
    (q.items.map (·.label) == Lang.all.map (·.name) && (q.selected?.map (·.label)) ==
      some "Markdown" &&
     (q.items.find? (·.detail == "current")).map (·.label) == some "Markdown") ""
  let (p2, c2) := Command.run (.setLanguage "TOML") { p1 with overlay := none }
  let p2f := p2.prepareFrame
  check "setLanguage TOML: lang, docSwitched, cache rescanned"
    (p2.cur.lang == .toml && c2.contains .docSwitched && p2f.cur.hl.lang == .toml &&
     (Chrome.statusRightParts p2).back? == some "{} TOML") ""
  check "commands: palette, title, View menu"
    (Command.all.contains .changeLanguage && Command.changeLanguage.title ==
      "Change Language Mode" &&
     !Command.all.contains (.setLanguage "TOML") &&
     ((Menu.menus.find? (·.1 == "View")).map (·.2.any (·.title == "Change Language Mode…"))) ==
       some true) ""
  -- 7. project config notice (once)
  let n1 := sToml.markSaved sToml.doc
  let n2 := n1.markSaved n1.doc
  check "project config changed notice, once"
    (n1.message.startsWith "project config changed: Restart Engine (" && n1.projectConfigNoticed &&
     n2.message.startsWith "Saved" && (sLean.markSaved sLean.doc).message.startsWith "Saved")
       n1.message
  -- 8. tree: only plain-text rows dim
  check "tree dim rule: .md .toml .json .yml are languages; .txt and images are text"
    (["a.md", "b.toml", "c.json", "d.yml"].all (Lang.ofPath · != .text) &&
     ["e.txt", "f.png"].all (Lang.ofPath · == .text)) ""
  -- 9. stub: a .md tab with the chrome, a click on the language item, TOML picked
  let st0 ← initialState #[fix / "sample.md"] "" 140 40
  -- the test executable reads no hook, so `initialState` hides the status bar (the product's
  -- default); this part is about the bar's language item: shown
  let st := { st0 with isGui := true, theme := Theme.gui, engineLabel := "engine: -",
                       prefs := { st0.prefs with statusBar := true } }
  let st := (st.withChrome (some "on")).ensureVisible
  check "initialState: a Markdown tab" (st.cur.lang == .markdown && !st.cur.readOnly) ""
  let r ← Stub.new 140 40
  let b := Stub.backend r
  let some sh ← step b {} { st } | check "step" false ""; return
  let log ← Stub.take r
  let statusRun := log.filter fun l => l.startsWith "run 39 " ||
    ((l.splitOn "{} Markdown").length > 1)
  check "stub: {} Markdown in the status run"
    (statusRun.any fun l => (l.splitOn "{} Markdown").length > 1)
    s!"{statusRun}"
  let some (lc, lw) := RunChrome.langItemCols
    sh.st | check "stub: language item cells" false (statusText sh.st); return
  r.mouseRef.set #[{ kind := .press, button := .left, col := lc + lw / 2, row := 39 },
                   { kind := .release, button := .left, col := lc + lw / 2, row := 39 }]
  let some sh ← step b {} sh | check "step 2" false ""; return
  let _ ← Stub.take r
  check "stub: a click on the language item opens the pick"
    ((pick? sh.st).any fun q => q.items.size == Lang.all.size) s!"{repr sh.st.overlay.isSome}"
  let some (_, g) := sh.st.pickGeo? | check "stub: pick geometry" false ""; return
  r.mouseRef.set #[{ kind := .press, button := .left, col := g.x0 + 2, row := g.firstItem + 2 },
                   { kind := .release, button := .left, col := g.x0 + 2, row := g.firstItem + 2 }]
  let some sh ← step b {} sh | check "step 3" false ""; return
  let log3 ← Stub.take r
  check "stub: picking TOML changes the status text"
    (sh.st.cur.lang == .toml &&
      log3.any (fun l => l.startsWith "run " && (l.splitOn " 39 \"").length > 1 &&
      (l.splitOn "TOML").length > 1) &&
     ((statusText sh.st).splitOn "{} TOML").length > 1)
       s!"{log3.filter (fun l => (l.splitOn "TOML").length > 1 || l.startsWith "run 3")}"
  -- 10. tests/gui/lang_mouse.txt's cells (140 × 40, chrome on)
  let g0 := gui (← IO.FS.readFile (fix / "sample.md"))
  check "script: the language item holds the status cell"
    (RunChrome.statusHit g0 scriptLang.1 == some .lang && scriptLang.2 == (layout g0).status.y)
    s!"{RunChrome.langItemCols g0} {statusText g0}"
  let (g1, _) := evs g0 [press scriptLang.1 scriptLang.2, release scriptLang.1 scriptLang.2]
  check "script: the TOML row under its cell" (labelAt g1 scriptToml.1 scriptToml.2 == "TOML")
    (labelAt g1 scriptToml.1 scriptToml.2)
  let (g2, _) := evs g1 [press scriptToml.1 scriptToml.2, release scriptToml.1 scriptToml.2]
  check "script: the language flow applies TOML to the tab"
      (g2.cur.lang == .toml && g2.overlay.isNone) g2.cur.lang.name
  let script ← IO.FS.readFile "tests/gui/lang_mouse.txt"
  check "script: mouse-only steps, the status item and the TOML row pressed by name"
    ((Script.parse script).toOption.any (·.size > 3) &&
      LeanTests.Support.Flow.mouseOnly script &&
      LeanTests.Support.Flow.presses script ["status:lang", "pick.item:TOML"] &&
      LeanTests.Support.Flow.expects script ≥ 3) ""

end PerTypeLanguages
