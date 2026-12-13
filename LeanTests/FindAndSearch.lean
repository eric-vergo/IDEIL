/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Script
import Ideil.Project.Search
import LeanTests.PixelChrome
import Ideil.Engine.External
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Timing
import LeanTests.Support.Mouse
import Ideil.UI.Panel
import LeanTests.Support.TempDir

/-!
# Find, regular expressions, project search and web tabs

Run from `LeanTests/Gui.lean`'s `main`:

1. the find bar: whole word on Lean identifiers (`_`, `'`, `.`), regular expressions (find,
   replace with `` / `$&`, an invalid pattern), the `[ab]` / `[.*]` buttons, Alt-W / Alt-R in
   the bar, Cmd-Option-C / W / R (GUI), the menu entries and the pixel widget's toggles;
2. project search: `Search.inLines` with the options, the Search tab's toggles (header buttons,
   commands; the job carries the query's options), a regex replace on buffers and on disk
   (`Project.Search.searchFiles` / `replaceOnDisk` on a temp tree);
3. web tabs: the toolbar's named targets `web:*`, a press on `@web:back` through the stub shell,
   `hist` dims ◀ ▶, an `open` event (a link to another site) → the system browser, or the tab
   with `IDEIL_WEB_EXTERNAL=tab`.
-/

namespace FindAndSearch

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check cmd evs keys typed)
open LeanTests.Support.Mouse (click mouse)

/-- The pixel find widget's ops of state `s` (none while closed). -/
private def findOps (s : State) : Array ChromeOp :=
  ((PxFind.frame? s).map fun (vm, hs) => PxFind.ops vm s hs).getD #[]

private def tui (text : String) : State :=
  { docs := #[{ buf := Buffer.ofString text, doc := { path := "/w/f.lean" } }], cols := 100, rows :=
      24 }
private def hits (s : State) : Array (Pos × Pos) := (s.find?.map (·.hits)).getD #[]
private def cols (s : State) : Array (Nat × Nat × Nat) := (hits s).map fun (a, b) =>
    (a.line, a.col, b.col)

private def findBar (check : Check) : IO Unit := do
  let text := "foo_bar foo' x.foo foo\nlet foo := Foo.foo\nt1 t22 t333"
  -- whole word
  let s := typed (keys (tui text) [.ctrl 'f']).1 "foo"
  check "find: plain foo, smart case: 7 hits" ((hits s).size == 7) s!"{cols s}"
  let (sw, _) := cmd s .findToggleWord
  check
      "find whole word: `_` and `'` continue an identifier, `.` does not (x.foo, Foo.foo count)"
    (cols sw == #[(0, 15, 18), (0, 19, 22), (1, 4, 7), (1, 11, 14), (1, 15, 18)] && sw.message ==
        "Whole word: on") s!"{cols sw} {sw.message}"
  check "find whole word: the count says 5" ((sw.find?.map (·.countText)).any (·.endsWith "/5"))
      s!"{sw.find?.map (·.countText)}"
  -- regex
  let (sr, _) := cmd (typed (keys (tui text) [.ctrl 'f']).1 "t(\\d+)") .findToggleRegex
  check "find regex: t(\\d+) → three hits, message"
      (cols sr == #[(2, 0, 2), (2, 3, 6), (2, 7, 11)] &&
    sr.message == "Regular expression: on") s!"{cols sr} {sr.message}"
  let sr2 := typed (keys sr [.ctrl 'f']).1 "u$1$1-$&"
  let (sra, _) := keys sr2 [.enter]
  check "replace (regex): Enter replaces the current match with $1 / $& expanded"
    (sra.buf.lines[2]! == "u11-t1 t22 t333") s!"{sra.buf.lines}"
  let (sAll, _) := evs sr2 [.key .enter { alt := true }]
  check "replace all (regex): every match, $1 per match"
      (sAll.buf.lines[2]! == "u11-t1 u2222-t22 u333333-t333")
    s!"{sAll.buf.lines}"
  let lit := typed (keys (typed (keys (tui "t1") [.ctrl 'f']).1 "t1") [.ctrl 'f']).1 "$1"
  check "replace (regex off): $1 is literal"
      ((evs lit [.key .enter { alt := true }]).1.buf.lines == #["$1"]) ""
  -- invalid pattern
  let (sbad, _) := cmd (typed (keys (tui text) [.ctrl 'f']).1 "(foo") .findToggleRegex
  check "find regex: an invalid pattern matches nothing and says why"
    ((hits sbad).isEmpty && (sbad.find?.map (·.countText)) == some "Error: missing )" &&
     sbad.message.endsWith "(invalid: missing ))") s!"{sbad.find?.map (·.countText)} {sbad.message}"
  let row := (render sbad 100 24).rowText (layout sbad).find.y
  check "find regex: the error shows in the bar's count area" (row.contains "Error: missing )")
      row
  check "find regex: smart case ignores \\W, a capital matches case"
    ((cols (cmd (typed (keys (tui "Foo foo") [.ctrl 'f']).1 "\\Wfoo") .findToggleRegex).1).size ==
        1 &&
     (cols (cmd (typed (keys (tui "Foo foo") [.ctrl 'f']).1 "F\\w+") .findToggleRegex).1) ==
     #[(0, 0, 3)]) ""
  -- buttons, keys
  let f := (s.find?).get!
  let lf := layout s
  let cellOfB (b : FindButton) : Nat × Nat :=
    match (CellFind.cellHits (VM.Find.ofFind f) lf.find).get? (.button b) with
    | some r => (r.x + 1, r.y)
    | none => (0, 0)
  check "find bar: [↑] [↓] [Aa] [ab] [.*] [×]"
      (((render s 100 24).rowText lf.find.y).endsWith "[↑] [↓] [Aa] [ab] [.*] [×] ") ""
  let (sb1, _) := evs s (click (cellOfB .wholeWord).1 (cellOfB .wholeWord).2)
  let (sb2, _) := evs s (click (cellOfB .regex).1 (cellOfB .regex).2)
  check "find bar: [ab] and [.*] by mouse"
      ((sb1.find?.map (·.wholeWord)) == some true && (sb2.find?.map (·.regex)) == some true) ""
  check "find bar: [ab] highlighted while on"
      ((render sb1 100 24).get lf.find.y (cellOfB .wholeWord).1 |>.style.reverse) ""
  check "find bar: Alt-W / Alt-R toggle, typing w / r still types"
    (((evs s [.key (.char 'w') { alt := true }]).1.find?.map (·.wholeWord)) == some true &&
     ((evs s [.key (.char 'r') { alt := true }]).1.find?.map (·.regex)) == some true &&
     ((typed s "w").find?.map (·.query)) == some "foow") ""
  check "keys: Cmd-Option-C / W / R in the GUI (Ctrl-Alt-* bindings), Cmd-W unchanged"
    (KeyMap.lookup .editor (.key (.ctrl 'c') { ctrl := true, alt := true }) ==
        some .findToggleCase &&
     KeyMap.lookup .editor (.key (.ctrl 'w') { ctrl := true, alt := true }) ==
     some .findToggleWord &&
     KeyMap.lookup .editor (.key (.ctrl 'r') { ctrl := true, alt := true }) ==
     some .findToggleRegex &&
     KeyMap.lookup .editor (.key (.ctrl 'w') { ctrl := true }) == some .closeTab) ""
  check "menus: Edit has the two new toggles after Toggle Match Case"
    (let es := MenuTree.guiEntries "Edit"
     match es.findIdx? (·.cmd == some .findToggleCase) with
     | some i => es[i + 1]?.bind (·.cmd) == some .findToggleWord && es[i + 2]?.bind (·.cmd) ==
                  some .findToggleRegex
     | none => false) ""
  check "find: the toggle commands have their titles"
      (Command.findToggleWord.title == "Find: Toggle Whole Word" &&
    Command.findToggleRegex.title == "Find: Toggle Regular Expression" &&
    Command.all.contains .searchToggleRegex) ""
  -- pixel widget
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let g := { g with docs := #[{ (g.docs[0]!) with buf := Buffer.ofString text }] }
  let gf := typed (keys g [.ctrl 'f']).1 "foo"
  let ts := PxTargets.targets gf
  check "pixel find widget: find.case, find.word, find.regex inside the input, left to right"
    (match ts.find? (·.1 == "find.case"), ts.find? (·.1 == "find.word"),
        ts.find? (·.1 == "find.regex"),
        ts.find? (·.1 == "find.input") with
     | some (_, c), some (_, w), some (_, r), some (_, i) =>
       c.x < w.x && w.x < r.x && i.contains r.x r.y && r.x + r.w ≤ i.x + i.w
     | _, _, _, _ => false) s!"{(ts.filter (·.1.startsWith "find")).map (·.1)}"
  let gr := (cmd gf .findToggleRegex).1
  check "pixel find widget: the regex toggle has the active background while on"
    (match ts.find? (·.1 == "find.regex") with
     | some (_, r) =>
       (findOps gr).any (fun | .rect x y _ _ _ _ => x == r.x && y == r.y | _ => false) &&
         !(findOps gf).any (fun | .rect x y _ _ _ _ => x == r.x && y == r.y | _ => false)
     | none => false) ""

private def projectSearch (check : Check) : IO Unit := do
  let lines := #["theorem foo_bar : t1", "def foo := t22", "x.foo t333"]
  let q (t : String) (w r : Bool := false) : SearchQuery :=
      { text := t, wholeWord := w, regex := r }
  check "search: inLines matches whole words only"
      ((Search.inLines "/p" lines (q "foo" true)).1.map (·.pos.line) == #[1, 2]) ""
  check "search: inLines matches a regular expression"
      ((Search.inLines "/p" lines (q "t\\d{2,}" false true)).1.map
        (fun h => (h.pos.line, h.pos.col, h.len)) ==
    #[(1, 11, 3), (2, 6, 4)]) ""
  check "Search.inLines: invalid regex → nothing"
      ((Search.inLines "/p" lines (q "[" false true)).1.isEmpty) ""
  let hs := (Search.inLines "/p" lines (q "(\\w+)_(\\w+)" false true)).1
  check "Search.replaceHits: $2_$1 with regex"
    ((Search.replaceHits lines hs "$2_$1" (q "(\\w+)_(\\w+)" false true)).1[0]! ==
        "theorem bar_foo : t1") ""
  -- the Search tab's toggles
  let s0 : State :=
      { docs := #[{ buf := Buffer.ofString "a", doc := { path := "/r/a.lean" } }], cols :=
          120, rows := 30,
                      tree := FileTree.ofRoot "/r" "/" }
  let (s1r, _) := cmd s0 .searchToggleRegex
  let s1 := typed (cmd s1r .findInFiles).1 "t\\d"
  check "Find in Files: with `.*` on no abbreviation (\\d stays, not ↓)"
    ((match s1.overlay with | some (.quickPick q) => q.query | _ => "") == "t\\d") ""
  let (s2, _) := keys s1 [.enter]
  let (s3, c3) := cmd (cmd s2 .searchToggleRegex).1 .searchToggleRegex
  check "Search tab: Toggle Regular Expression runs the search again with regex on"
    (s3.search.regex && c3.any fun | .io (.searchFiles _ _ q) =>
                                     q.regex && q.text == "t\\d" | _ => false)
                                     s!"{repr c3} {s3.message}"
  let (s4, c4) := cmd s3 .searchToggleWord
  let (s5, _) := cmd s4 .searchToggleCase
  check "Search tab: whole word, match case smart → on"
      (s4.search.wholeWord && s5.search.matchCase == some true &&
    c4.any fun | .io (.searchFiles _ _ q) => q.wholeWord && q.regex | _ => false) ""
  let tb := Panel.headerButtonCells .search false 120
  check "Search tab header: [Aa] [ab] [.*] [⟳]"
      (tb.1 == " [Aa] [ab] [.*] [⟳]" && tb.2.map (·.2.2) ==
    #[.searchToggleCase, .searchToggleWord, .searchToggleRegex, .searchAgain]) s!"{tb.1}"
  let sb := { s0 with panel := { s0.panel with search := { regex := true } } }
  let (_, cbad) := keys (typed (cmd sb .findInFiles).1 "(") [.enter]
  check "Search: an invalid regex is not searched"
      (!cbad.any fun | .io (.searchFiles ..) => true | _ => false) s!"{repr cbad}"
  -- on disk
  let root : System.FilePath := s!"/tmp/ideil-search-toggles-{← LeanTests.Support.uniqueTag}"
  try
    IO.FS.createDirAll (root / "sub")
    IO.FS.writeFile (root / "a.lean") "theorem t1 : True := trivial\ndef t22 := 1\n"
    IO.FS.writeFile (root / "sub" / "b.lean") "-- t333 and t_x\n"
    let rq : SearchQuery := { text := "t(\\d+)", regex := true }
    let (dh, _) ← Ideil.Project.Search.searchFiles root rq
    check "searchFiles: regex over a tree" (dh.size == 3) s!"{dh.map (·.text)}"
    let (dw, _) ← Ideil.Project.Search.searchFiles root { text := "t", wholeWord := true }
    check "search: searchFiles matches whole words only" (dw.isEmpty) s!"{dw.map (·.text)}"
    let (files, n) ← Ideil.Project.Search.replaceOnDisk root dh "n$1" rq
    let a ← IO.FS.readFile (root / "a.lean")
    let b ← IO.FS.readFile (root / "sub" / "b.lean")
    check "replaceOnDisk: regex with $1 in two files" (files == 2 && n == 3 &&
      a == "theorem n1 : True := trivial\ndef n22 := 1\n" && b == "-- n333 and t_x\n") s!"{a} {b}"
  finally
    try Ideil.Rt.IO.removeAll root catch _ => pure ()

private def web (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let ts := PxTargets.targets g1
  let names := #["web:back", "web:forward", "web:reload", "web:url", "web:lean", "web:browser",
      "web:detach"]
  check "web: the toolbar's seven named targets" (names.all fun n => ts.any (·.1 == n))
    s!"{(ts.filter (·.1.startsWith "web")).map (·.1)}"
  -- the stub shell: a press on @web:back reaches the view
  let (r, b) ← PixelChrome.pxShell 1440 900
  let some sh ← IdeilGui.step b {} { st := { g1 with pxGeom := none } }
    | check "web shell" false ""; return
  discard <| Stub.take r
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "web:back" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "web:back" }]
  let some sh ← IdeilGui.step b {} sh | check "web shell 2" false ""; return
  let log ← Stub.take r
  check "web: a press on @web:back → webview go 1 back" (log.contains "webview go 1 back")
    s!"{log.filter (·.startsWith "webview")} \
          {(PxTargets.targets sh.st).filter (·.1.startsWith "web") |>.map (·.1)}"
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "web:forward" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "web:forward" }]
  let some sh ← IdeilGui.step b {} sh | check "web shell 3" false ""; return
  check "web: @web:forward → webview go 1 forward"
      ((← Stub.take r).contains "webview go 1 forward") ""
  -- history flags
  let w0 := (sh.st.webTab? 1).get!
  let (gh, _) := evs sh.st [.app (.webEvent "hist" 1 "10")]
  let w1 := (gh.webTab? 1).get!
  check "web: hist 10 → back on, forward off (none before)"
      (!w0.canBack && w1.canBack && !w1.canForward) ""
  check "web: ◀ drawn differently with history" (PxWeb.ops sh.st != PxWeb.ops gh) ""
  let a := RunWebTab.area (layout sh.st)
  let cellsOff := RunWebTab.draw (render sh.st sh.st.cols sh.st.rows) sh.st (layout sh.st)
  let cellsOn := RunWebTab.draw (render gh gh.cols gh.rows) gh (layout gh)
  check "web (cells): ◀ dim without history, accent with it"
    ((cellsOff.get a.y (a.x + 1)).style.fg == sh.st.theme.dim.fg &&
        (cellsOn.get a.y (a.x + 1)).style.fg == gh.theme.accent.fg) ""
  -- external links
  let (go, co) := evs gh [.app (.webEvent "focus" 1 "page"),
      .app (.webEvent "open" 1 "https://github.com/x/y")]
  check "web: an open event (a link to another site) → the system browser, the tab stays"
    (co.contains (.openUrl "https://github.com/x/y") && (go.webTab? 1).map (·.url) ==
        some "http://127.0.0.1:8000/index.html" &&
     go.message == "Opening https://github.com/x/y in the browser") s!"{repr co}"
  let gt := { gh with web := { gh.web with externalInTab := true } }
  let (go2, co2) := evs gt [.app (.webEvent "focus" 1 "page"),
      .app (.webEvent "open" 1 "https://github.com/x/y")]
  check "web: IDEIL_WEB_EXTERNAL=tab → loads in the tab, no browser"
    (!co2.any (· matches .openUrl _) && (go2.webTab? 1).map (·.url) ==
        some "https://github.com/x/y" &&
     (go2.webTab? 1).map (·.loadSeq) == ((gt.webTab? 1).map (·.loadSeq + 1))) s!"{repr co2}"
  check "web: jump events still go to the editor (the scheme check first)"
    ((evs gh [.app (.webEvent "focus" 1 "page"),
        .app (.webEvent "jump" 1 "lean:decl/X")]).2.all fun c => !(c matches .openUrl _)) ""
  check "web: tooltips for the history buttons"
      (PxTargets.tooltipText "web:back" == some "Back" &&
    PxTargets.tooltipText "web:forward" == some "Forward") ""

/-- The outline of a 50 000-line file: 5000 sections of eight theorems.
It takes `()`, so the program computes it in the check that uses it and not when it starts. -/
private def bigOutline (_ : Unit) : Array UISymbol :=
  let lines := (Array.range 5000).foldl (init := #[]) fun acc i =>
    let body := (Array.range 8).map fun j =>
        s!"theorem t{i * 8 + j} : {i * 8 + j} + 0 = {i * 8 + j} := rfl"
    acc.push s!"section S{i}" ++ body |>.push s!"end S{i}"
  Outline.symbols .lean lines

/-- The breadcrumbs' enclosing-symbol scan (binary search) agrees with a full scan on a 50 000-line
outline (its time: `scanTiming`). -/
def progress (check : Check) : IO Unit := do
  let ss := bigOutline ()
  let full (p : Pos) : Array UISymbol := Id.run do
    let cont := ss.filter fun x => decide (x.range.1 ≤ p) && decide (p < x.range.2)
    let some inner := cont.back? | return #[]
    return cont.filter fun x => x.depth ≤ inner.depth && (x == inner || x.depth < inner.depth)
  let ps : Array Pos := #[⟨0, 0⟩, ⟨1, 3⟩, ⟨9, 0⟩, ⟨25000, 5⟩, ⟨49999, 0⟩, ⟨50000, 0⟩, ⟨12345, 20⟩]
  let bad := ps.filter fun p => State.enclosingScan ss p != full p
  check s!"enclosingScan (binary search) = a full scan ({ss.size} symbols)"
      (bad.isEmpty && ss.size > 40000)
    s!"{repr bad}"

/-- The enclosing-symbol scan is fast on a 50 000-line outline: a timing unit, the timing stage of
`scripts/qa.sh` runs it. -/
def scanTiming (check : Check) : IO Unit := do
  let ss := bigOutline ()
  -- CPU time, so a loaded machine does not fail it
  let (n, ms, _) ← LeanTests.Support.timedPure fun _ => Id.run do
    let mut n := 0
    for k in [0:2000] do n := n + (State.enclosingScan ss ⟨(k * 25) % 50000, 0⟩).size
    return n
  LeanTests.Support.boundCheck check "enclosingScan: 2000 lookups on 50k lines in under 200 ms" ms
    (.ofMs 200) "CPU time" (strict := true)
  check "enclosingScan: the 2000 lookups find enclosing rows" (n > 0) ""

/-- The external engine's reader takes `$/lean/fileProgress` without a JSON parse; the
fields agree with the full parse on the bodies `lean --server` writes (`Json.compress`). -/
def fastProgress (check : Check) : IO Unit := do
  let mk (procs : Array Lean.Lsp.LeanFileProgressProcessingInfo) (v : Option Nat) : String :=
    let p : Lean.Lsp.LeanFileProgressParams :=
        { textDocument := { uri := "file:///tmp/a%20b/Big.lean", version? := v }, processing :=
            procs }
    (Lean.Json.mkObj
        [("jsonrpc", "2.0"), ("method", "$/lean/fileProgress"), ("params", Lean.toJson p)]).compress
  let r (a b : Nat) : Lean.Lsp.Range := ⟨⟨a, 3⟩, ⟨b, 7⟩⟩
  let b1 := mk #[{ range := r 41 50 }, { range := r 60 61 }] (some 7)
  let b2 := mk #[] (some 8)
  let b3 := mk #[{ range := r 0 99, kind := .fatalError }] none
  check "fastProgress?: first start line, version, empty, fatalError"
    (Ideil.Engine.External.fastProgress? b1 ==
        some ("file:///tmp/a%20b/Big.lean", some 7, false, some 41) &&
     Ideil.Engine.External.fastProgress? b2 ==
     some ("file:///tmp/a%20b/Big.lean", some 8, false, none) &&
     Ideil.Engine.External.fastProgress? b3 ==
     some ("file:///tmp/a%20b/Big.lean", none, true, some 0)) s!"{b1}"
  check
      "busyProgress: a busy progress body by its prefix; the idle one and others are not"
    (Ideil.Engine.External.busyProgress b1.toUTF8 && Ideil.Engine.External.busyProgress b3.toUTF8 &&
     !Ideil.Engine.External.busyProgress b2.toUTF8 &&
     !Ideil.Engine.External.busyProgress "{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":null}".toUTF8) b1
  check "fastProgress?: other messages go to the JSON parser"
    ((Ideil.Engine.External.fastProgress?
          "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/publishDiagnostics\",\"params\":{}\
                }").isNone) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  fastProgress check
  progress check
  findBar check
  projectSearch check
  web check

end FindAndSearch
