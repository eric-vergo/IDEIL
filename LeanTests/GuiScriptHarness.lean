/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.PixelChrome
import LeanTests.SessionRestore
import IdeilGui.Script
import IdeilGui.Probe
import IdeilGui.WebTest
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel
import Ideil.UI.WebPolicy

/-!
# Scripted-GUI assertion harness tests

Checks of the scripted-GUI assertion harness (`docs/design/testing.md`), run from
`LeanTests/Gui.lean`'s `main`: the `expect` / `probe` / `web` steps parse, `expect` waits for a
frame without injected events and for the value (fake clock), fails with the value it saw after
its time; `IdeilGui.Probe` reads the state and screen the shell recorded; `IdeilGui.WebTest`
builds the page scripts; page answers come back through the `evalr` event lines.
-/

namespace GuiScriptHarness

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. parsing
  check "parse: expect with the default time, a multi-word key, a pattern with spaces"
    ((Script.parseLine "expect page 1 text h1 ~ Chapter One") matches
      .ok (some (.expect 10000 "page 1 text h1" "~" "Chapter One"))) ""
  check "parse: expect <ms>, = with an empty pattern, !~ and !="
    ((Script.parseLine "expect 2500 webtabs =") matches .ok
        (some (.expect 2500 "webtabs" "=" "")) &&
     (Script.parseLine "expect tabs !~ b.lean") matches .ok
     (some (.expect 10000 "tabs" "!~" "b.lean")) &&
     (Script.parseLine "expect focus != editor") matches .ok
     (some (.expect 10000 "focus" "!=" "editor"))) ""
  check "parse: expect without an operator or a key is an error"
    ((Script.parseLine "expect tab A.lean") matches .error _ &&
        (Script.parseLine "expect ~ x") matches .error _) ""
  check "script: parse accepts a probe line with a key and a target"
    ((Script.parseLine "probe target tab:a.lean") matches .ok (some (.probe "target tab:a.lean")))
        ""
  check "parse: web <id> <verb> [arg]; unknown verb / bad id are errors"
    ((match Script.parseLine "web 2 click a[href=\"lean:decl/Viewer.alpha\"]" with
      | .ok (some (.web 2 js _)) =>
        js.contains "querySelector('a[href=\"lean:decl/Viewer.alpha\"]')"
      | _ => false) &&
     (Script.parseLine "web 1 button Dock") matches .ok (some (.web 1 "@button:Dock" _)) &&
     (Script.parseLine "web 1 fly x") matches .error _ &&
     (Script.parseLine "web x click a") matches .error _) ""
  check "parse: web <id> flood <n> <link>; a bad count is an error"
    ((Script.parseLine "web 1 flood 100 lean:decl/G.f") matches
        .ok (some (.flood 1 100 "lean:decl/G.f")) &&
     (Script.parseLine "web 1 flood many lean:decl/G.f") matches .error _) ""
  check "holds: ~ contains, !~, = and != trim both sides"
    (Script.holds "~" "a b c" "b c" && !Script.holds "~" "abc" "x" && Script.holds "!~" "abc" "x" &&
     Script.holds "=" " 1 of 2 " "1 of 2" && Script.holds "!=" "a" "b" && !Script.holds "?" "a" "a")
     ""
  -- 2. the page scripts
  check "WebTest: string literals escape quotes, backslashes, newlines and <"
    (WebTest.lit "a'b\\c\n</script>" == "'a\\'b\\\\c\\n\\x3c/script>'")
        (WebTest.lit "a'b\\c\n</script>")
  check
      "WebTest: every action and query is an expression with an error guard (or a native verb)"
    (["click", "clicktext", "type", "key", "scroll", "eval"].all
        (fun v => (WebTest.action v "x").any (·.startsWith "(function(){try{")) &&
     WebTest.action "find" "" == some "@find" && WebTest.action "close" "" == some "@close" &&
     WebTest.action "nope" "" == none && WebTest.query ["win"] == some "@win" &&
     [["url"], ["title"], ["scrolly"], ["findcount"], ["text", "h1"], ["count", ".a", ".b"],
       ["attr", "data-x", "html"], ["js", "1+1"]].all
       (fun q => (WebTest.query q).any (·.contains "catch(e)")) && WebTest.query ["text"] == none)
       ""
  check "WebTest: key S-Enter is Enter with Shift, Esc is Escape"
    ((WebTest.action "key" "S-Enter").any (fun j => j.contains "key:'Enter',shiftKey:true") &&
     (WebTest.action "key" "Esc").any (·.contains "key:'Escape',shiftKey:false")) ""
  -- 3. expect in the wrapper: a fake clock and a fake probe
  let steps := #[Script.Step.input #[.key (.char 'x') {}], .expect 1000 "tab" "=" "b",
      .input #[.key (.char 'y') {}]]
  let r ← Stub.new 80 24
  let clk ← IO.mkRef 0
  let val ← IO.mkRef "a"
  let asked ← IO.mkRef 0
  let b ← Script.wrap (Stub.backend r) steps
    { now := clk.get, probe := fun _ => do asked.modify (· + 1); val.get }
  let e1 ← b.pollInput
  let a1 ← asked.get
  let e2 ← b.pollInput
  clk.set 500
  let e3 ← b.pollInput
  val.set "b"
  let e4 ← b.pollInput
  check "expect: not read in the frame that injected events; waits while the value differs"
    (e1 == #[.key (.char 'x') {}] && a1 == 0 && e2.isEmpty && e3.isEmpty) s!"{repr e1} {a1}"
  check "expect: once the value holds, the next step runs in the same frame"
    (e4 == #[.key (.char 'y') {}]) s!"{repr e4}"
  let b2 ← Script.wrap (Stub.backend r) #[.expect 1000 "tab" "~" "zzz"]
      { now := clk.get, probe := fun _ => pure "abc" }
  clk.set 0
  let _ ← b2.pollInput
  clk.set 999
  let ok999 ← try discard b2.pollInput; pure true catch _ => pure false
  clk.set 1000
  let err ← try discard b2.pollInput; pure "" catch e => pure (toString e)
  check "expect: fails after its time with the step, the expectation and the value seen"
    (ok999 && err.contains "expect failed (step 1, 1000 ms): tab ~ zzz; got: abc") err
  -- the flood step calls the driver once, with the tab, the count and the link
  let floods ← IO.mkRef (#[] : Array (Nat × Nat × String))
  let b3 ← Script.wrap (Stub.backend r) #[.flood 2 100 "lean:decl/G.f"]
      { now := clk.get, flood := fun i n l => floods.modify (·.push (i, n, l)) }
  let _ ← b3.pollInput
  check "flood: one call to the driver's flood"
    ((← floods.get) == #[(2, 100, "lean:decl/G.f")]) s!"{← floods.get}"
  -- 4. probes on the frame the shell recorded (the stub shell with pixel chrome)
  let (_, pb) ← PixelChrome.pxShell 1440 900
  let st := { (PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step pb {} { st } | check "probe shell" false ""; return
  let ask : Nat → String → String → IO Unit := fun _ _ _ => pure ()
  let p (k : String) := Probe.probe ask k
  check
      "probe: tab, file, cursor, line, lines, dirty, tabs, kind, overlay, focus after a shell \
            frame"
    ((← p "tab") == "a.lean" && (← p "file") == "/w/a.lean" && (← p "cursor") == "1:1" &&
     (← p "line") == "def a := 1" && (← p "lines") == "3" && (← p "dirty") == "false" &&
     (← p "tabs") == "a.lean | b.lean" && (← p "kind") == "text" && (← p "overlay") == "none" &&
     (← p "focus") == "editor" && (← p "title") == "a.lean — IDEiL")
     s!"{← p "tabs"} {← p "focus"} {← p "title"}"
  check "probe: targets and one target's rectangle; an absent one is none"
    ((← p "targets").contains "tab:b.lean" && (← p "target tab:b.lean") != "none" &&
     (← p "target tab:zzz") == "none") (← p "target tab:b.lean")
  check "probe: native title inset and close glyph of the active tab"
    ((← p "titleinset") == "0" && (← p "tabbutton a.lean") == "close" &&
      (← p "tabbutton zzz") == "none") (← p "tabbutton a.lean")
  check "probe: screen holds the text and the chrome's labels; chrome only the labels"
    ((← p "screen").contains "def b := 2" && (← p "screen").contains "b.lean" &&
     !(← p "chrome").contains "def b := 2") ""
  check "probe: an unknown key says so" ((← p "frobnicate").startsWith "(unknown probe") ""
  -- the state after real events: a dirty edit, then the palette
  let some sh ← IdeilGui.step pb {}
      { sh with st :=
                  { sh.st with docs := sh.st.docs.modify 0 fun d =>
                                 { d with doc := { d.doc with dirty := true } } } }
    | check "probe shell 2" false ""; return
  check "probe: dirty glyph at the tab button" ((← p "tabbutton a.lean") == "dirty")
    (← p "tabbutton a.lean")
  check "probe: a dirty tab is starred in tabs, title has the dot"
    ((← p "tabs") == "a.lean* | b.lean" && (← p "title") == "a.lean • — IDEiL") (← p "tabs")
  let (s2, _) := update sh.st (.app (.command .palette))
  let some _ ← IdeilGui.step pb {} { sh with st := s2 } | check "probe shell 3" false ""; return
  check "probe: the palette is overlay pick" ((← p "overlay").startsWith "pick") (← p "overlay")
  -- 5. page answers: an `evalr` line is the answer to its tag; the page is asked again only after
  -- 150 ms
  let n ← IO.mkRef 0
  let ask2 : Nat → String → String → IO Unit := fun _ _ _ => n.modify (· + 1)
  let v0 ← Probe.probe ask2 "page 7 title"
  let v1 ← Probe.probe ask2 "page 7 title"
  Probe.noteWebLine s!"evalr\t7\tq7.{← Probe.epoch.get}:title\tChapter One"
  let v2 ← Probe.probe ask2 "page 7 title"
  check
      "page: (pending) before the answer, the evalr line's answer after; asked once within 150 \
            ms"
    (v0 == "(pending)" && v1 == "(pending)" && v2 == "Chapter One" && (← n.get) == 1)
        s!"{v0} {v2} {← n.get}"
  Probe.bump
  let v3 ← Probe.probe ask2 "page 7 title"
  check
      "page: after a new step (a page action, the next expect) the earlier answer is stale: \
            asked again"
    (v3 == "(pending)" && (← n.get) == 2) s!"{v3} {← n.get}"
  Probe.noteWebLine "nav\t7\thttp://x/"
  check "log: true once a web line contains the text"
    ((← Probe.probe ask2 "log nav\t7") == "true" && (← Probe.probe ask2 "log never-seen") ==
        "false") ""
  check "page: an unknown query says so"
      ((← Probe.probe ask2 "page 7 fly").startsWith "(unknown page query") ""

/-- The status bar's problems item by its named target through the stub shell (the press the
`⊗ N ⚠ N` row of docs/FEATURES.md needs). -/
def statusProblems (check : Check) : IO Unit := do
  let (r, b) ← PixelChrome.pxShell 1440 900
  let st := { (PixelChrome.guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st } | check "status shell" false ""; return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "status:problems" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:problems" }]
  let some sh ← IdeilGui.step b {} sh | check "status shell 2" false ""; return
  check "status: a press on @status:problems opens the Problems panel"
    (sh.st.build.visible && sh.st.panel.tab == .problems &&
        (← Probe.probe (fun _ _ _ => pure ()) "panel").startsWith "problems")
    (let c := (PxTargets.find? sh.st "status:problems").map (·.centre)
     let col := c.bind fun (x, y) => PxChrome.statusCol? sh.st x y
     s!"centre {c} col {col} hit \
           {repr (c.bind fun p =>
               RunChrome.statusHitM sh.st
                 { kind := .press, button := .left, col := 0, row := 0, pt := some p })} \
           {repr (col.bind (RunChrome.statusHit sh.st))}")

/-- Session restore around web tabs: a web tab (a blueprint page, documentation) is not part of
the session (`State.sessionKeeps`: text tabs only, by design: its server is gone at the next
start), the
text tabs beside it are, and the active web tab leaves the active index on a text tab. -/
def sessionWeb (check : Check) : IO Unit := do
  let w : WebTab := { id := 1, url := "http://127.0.0.1:1/Chapter-One/", title := "Chapter One" }
  let a : EditorDoc :=
      { doc := { path := "/w/proj/A.lean" }, buf := Buffer.ofString "def a := 1\n" }
  let b : EditorDoc :=
      { doc := { path := "/w/proj/B.lean" }, buf := Buffer.ofString "def b := 2\n" }
  let st := { (SessionRestore.gui "/w/proj"
        #[a, RunWebTab.docOf w, b]) with webTabs := #[w], active := 1 }
  let o := Session.ofState st
  check
      "session: the web tab is left out, the text tabs beside it kept in order, active on a \
            text tab"
    ((o.map (·.tabs.map (·.path))) == some #["/w/proj/A.lean", "/w/proj/B.lean"] &&
        (o.map (·.active)).any (· < 2)) s!"{repr (o.map (·.tabs.map (·.path)))}"
  let (s2, _) := (SessionRestore.gui "/w/proj" #[]).applySession o.get! true
  check "session: restoring it opens the text tabs (no web tab, no error message)"
    (s2.webTabs.isEmpty && !(s2.message.contains "rror")) s2.message

/-- The status bar's language item by its named target: the language picker. -/
def statusLang (check : Check) (w : Nat := 1440) (h : Nat := 900) (diags : Bool := false) : IO
    Unit := do
  let (r, b) ← PixelChrome.pxShell w h
  let st := { (PixelChrome.guiDocs w h #["/w/a.lean"]) with pxGeom := none }
  let d : Diag :=
      { start := ⟨0, 0⟩, stop := ⟨0, 1⟩, severity := .error, message := "Type mismatch" }
  let st := if diags then { st with docs := st.docs.modify 0 fun x =>
                                      { x with diagnostics :=
                                                 #[d, { d with start := ⟨1, 0⟩, stop := ⟨1,
                                                       1⟩ }] } } else st
  let some sh ← IdeilGui.step b {} { st } | check "lang shell" false ""; return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "status:lang" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:lang" }]
  let some sh ← IdeilGui.step b {} sh | check "lang shell 2" false ""; return
  check s!"status: a press on @status:lang opens the language picker ({w}x{h}{if diags then "
      , with a diagnostic" else ""})"
    (match sh.st.overlay with | some (.quickPick q) =>
                                (q.titleOverride?.getD "").startsWith
                                "Select Language Mode" | _ => false)
    (Probe.overlayText sh.st)
  -- with the Problems panel opened by its status item (the GUI flow's order)
  let some sh ← IdeilGui.step b {} { sh with st := { sh.st with overlay := none } } | return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "status:problems" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:problems" }]
  let some sh ← IdeilGui.step b {} sh | return
  let some sh ← IdeilGui.step b {} sh | return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "status:lang" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:lang" }]
  let some sh ← IdeilGui.step b {} sh | check "lang shell 3" false ""; return
  check
      s!"status: with the Problems panel open, @status:lang still opens the language picker \
            ({w}x{h}{if diags then ", 2 problems" else ""})"
    (sh.st.build.visible && sh.st.overlay.isSome)
    (let c := (PxTargets.find? sh.st "status:lang").map (·.centre)
     s!"centre {c} hit \
           {repr (c.bind fun p =>
               RunChrome.statusHitM sh.st
                 { kind := .press, button := .left, col := 0, row := 0, pt := some p })} \
           cell {c.bind fun (x, y) => (VM.Hit.Map.of sh.st).cellAt? x y true} status row \
           {sh.st.rows - 1} focus {repr sh.st.focus} {Probe.overlayText sh.st}")

/-- The panel's pills by their named targets (they must stay reachable in the scripted GUI). -/
def panelPills (check : Check) (w : Nat := 1280) (h : Nat := 800) : IO Unit := do
  let (r, b) ← PixelChrome.pxShell w h
  let st := { (PixelChrome.guiDocs w h #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st } | return
  let some sh ← IdeilGui.step b {} { sh with st := (update sh.st (.app (.command .problems))).1 }
    | return
  let some sh ← IdeilGui.step b {} sh | return
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "panel.tab:Terminal" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target :=
               "panel.tab:Terminal" }]
  let some sh ← IdeilGui.step b {} sh | return
  check s!"panel: a press on @panel.tab:Terminal switches the panel to the terminal ({w}x{h})"
    (sh.st.build.visible && sh.st.panel.tab == .terminal)
    (let c := (PxTargets.find? sh.st "panel.tab:Terminal").map (·.centre)
     s!"centre {c} cell {c.bind fun (x, y) => (VM.Hit.Map.of sh.st).cellAt? x y true} panel \
           {repr (layout sh.st).panel} tab {repr sh.st.panel.tab} {sh.st.message}")

/-- The find widget's close button by its named target. -/
def findClose (check : Check) : IO Unit := do
  let (r, b) ← PixelChrome.pxShell 1280 800
  let st := { (PixelChrome.guiDocs 1280 800 #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st } | return
  let some sh ← IdeilGui.step b {} { sh with st := (update sh.st (.app (.command .find))).1 }
    | return
  let some sh ← IdeilGui.step b {} sh | return
  let had := (PxTargets.find? sh.st "find.close").isSome
  r.events.set #[.mouse
      { kind := .press, button := .left, col := 0, row := 0, target := "find.close" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "find.close" }]
  let some sh ← IdeilGui.step b {} sh | return
  check "find: a press on @find.close closes the find widget"
    (had && sh.st.find?.isNone && (PxTargets.find? sh.st "find.close").isNone)
        s!"had {had} open {sh.st.find?.isSome}"

end GuiScriptHarness
