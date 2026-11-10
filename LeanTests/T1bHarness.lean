import LeanTests.V3Chrome
import IdeilGui.Script
import IdeilGui.Probe
import IdeilGui.WebTest

/-! WP5-T1b checks of the scripted-GUI assertion harness (`docs/decisions/WP5-T1b-harness.md`), run from
`LeanTests/Gui.lean`'s `main`: the `expect` / `probe` / `web` steps parse, `expect` waits for a frame
without injected events and for the value (fake clock), fails with the value it saw after its time;
`IdeilGui.Probe` reads the state and screen the shell recorded; `IdeilGui.WebTest` builds the page
scripts; page answers come back through the `evalr` event lines. -/

namespace T1bHarness

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

def run (check : Check) : IO Unit := do
  -- 1. parsing
  check "T1b parse: expect with the default time, a multi-word key, a pattern with spaces"
    ((Script.parseLine "expect page 1 text h1 ~ Chapter One") matches
      .ok (some (.expect 10000 "page 1 text h1" "~" "Chapter One"))) ""
  check "T1b parse: expect <ms>, = with an empty pattern, !~ and !="
    ((Script.parseLine "expect 2500 webtabs =") matches .ok (some (.expect 2500 "webtabs" "=" "")) &&
     (Script.parseLine "expect tabs !~ b.lean") matches .ok (some (.expect 10000 "tabs" "!~" "b.lean")) &&
     (Script.parseLine "expect focus != editor") matches .ok (some (.expect 10000 "focus" "!=" "editor"))) ""
  check "T1b parse: expect without an operator or a key is an error"
    ((Script.parseLine "expect tab A.lean") matches .error _ && (Script.parseLine "expect ~ x") matches .error _) ""
  check "T1b parse: probe <key…>"
    ((Script.parseLine "probe target tab:a.lean") matches .ok (some (.probe "target tab:a.lean"))) ""
  check "T1b parse: web <id> <verb> [arg]; unknown verb / bad id are errors"
    ((match Script.parseLine "web 2 click a[href=\"lean:decl/B8.alpha\"]" with
      | .ok (some (.web 2 js _)) => js.contains "querySelector('a[href=\"lean:decl/B8.alpha\"]')"
      | _ => false) &&
     (Script.parseLine "web 1 button Dock") matches .ok (some (.web 1 "@button:Dock" _)) &&
     (Script.parseLine "web 1 fly x") matches .error _ && (Script.parseLine "web x click a") matches .error _) ""
  check "T1b holds: ~ contains, !~, = and != trim both sides"
    (Script.holds "~" "a b c" "b c" && !Script.holds "~" "abc" "x" && Script.holds "!~" "abc" "x" &&
     Script.holds "=" " 1 of 2 " "1 of 2" && Script.holds "!=" "a" "b" && !Script.holds "?" "a" "a") ""
  -- 2. the page scripts
  check "T1b WebTest: string literals escape quotes, backslashes, newlines and <"
    (WebTest.lit "a'b\\c\n</script>" == "'a\\'b\\\\c\\n\\x3c/script>'") (WebTest.lit "a'b\\c\n</script>")
  check "T1b WebTest: every action and query is an expression with an error guard (or a native verb)"
    (["click", "clicktext", "type", "key", "scroll", "eval"].all (fun v => (WebTest.action v "x").any (·.startsWith "(function(){try{")) &&
     WebTest.action "find" "" == some "@find" && WebTest.action "close" "" == some "@close" &&
     WebTest.action "nope" "" == none && WebTest.query ["win"] == some "@win" &&
     [["url"], ["title"], ["scrolly"], ["findcount"], ["text", "h1"], ["count", ".a", ".b"], ["attr", "data-x", "html"], ["js", "1+1"]].all
       (fun q => (WebTest.query q).any (·.contains "catch(e)")) && WebTest.query ["text"] == none) ""
  check "T1b WebTest: key S-Enter is Enter with Shift, Esc is Escape"
    ((WebTest.action "key" "S-Enter").any (fun j => j.contains "key:'Enter',shiftKey:true") &&
     (WebTest.action "key" "Esc").any (·.contains "key:'Escape',shiftKey:false")) ""
  -- 3. expect in the wrapper: a fake clock and a fake probe
  let steps := #[Script.Step.input #[.key (.char 'x') {}], .expect 1000 "tab" "=" "b", .input #[.key (.char 'y') {}]]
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
  check "T1b expect: not read in the frame that injected events; waits while the value differs"
    (e1 == #[.key (.char 'x') {}] && a1 == 0 && e2.isEmpty && e3.isEmpty) s!"{repr e1} {a1}"
  check "T1b expect: once the value holds, the next step runs in the same frame"
    (e4 == #[.key (.char 'y') {}]) s!"{repr e4}"
  let b2 ← Script.wrap (Stub.backend r) #[.expect 1000 "tab" "~" "zzz"] { now := clk.get, probe := fun _ => pure "abc" }
  clk.set 0
  let _ ← b2.pollInput
  clk.set 999
  let ok999 ← try discard b2.pollInput; pure true catch _ => pure false
  clk.set 1000
  let err ← try discard b2.pollInput; pure "" catch e => pure (toString e)
  check "T1b expect: fails after its time with the step, the expectation and the value seen"
    (ok999 && err.contains "expect failed (step 1, 1000 ms): tab ~ zzz; got: abc") err
  -- 4. probes on the frame the shell recorded (the stub shell with pixel chrome)
  let (_, pb) ← V3Chrome.pxShell 1440 900
  let st := { (V3Chrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step pb {} { st } | check "T1b probe shell" false ""; return
  let ask : Nat → String → String → IO Unit := fun _ _ _ => pure ()
  let p (k : String) := Probe.probe ask k
  check "T1b probe: tab, file, cursor, line, lines, dirty, tabs, kind, overlay, focus after a shell frame"
    ((← p "tab") == "a.lean" && (← p "file") == "/w/a.lean" && (← p "cursor") == "1:1" &&
     (← p "line") == "def a := 1" && (← p "lines") == "3" && (← p "dirty") == "false" &&
     (← p "tabs") == "a.lean | b.lean" && (← p "kind") == "text" && (← p "overlay") == "none" &&
     (← p "focus") == "editor" && (← p "title") == "a.lean — IDEIL") s!"{← p "tabs"} {← p "focus"} {← p "title"}"
  check "T1b probe: targets and one target's rectangle; an absent one is none"
    ((← p "targets").contains "tab:b.lean" && (← p "target tab:b.lean") != "none" &&
     (← p "target tab:zzz") == "none") (← p "target tab:b.lean")
  check "T1b probe: screen holds the text and the chrome's labels; chrome only the labels"
    ((← p "screen").contains "def b := 2" && (← p "screen").contains "b.lean" &&
     !(← p "chrome").contains "def b := 2") ""
  check "T1b probe: an unknown key says so" ((← p "frobnicate").startsWith "(unknown probe") ""
  -- the state after real events: a dirty edit, then the palette
  let some sh ← IdeilGui.step pb {} { sh with st := { sh.st with docs := sh.st.docs.modify 0 fun d => { d with doc := { d.doc with dirty := true } } } }
    | check "T1b probe shell 2" false ""; return
  check "T1b probe: a dirty tab is starred in tabs, title has the dot"
    ((← p "tabs") == "a.lean* | b.lean" && (← p "title") == "a.lean • — IDEIL") (← p "tabs")
  let (s2, _) := update sh.st (.app (.command .palette))
  let some _ ← IdeilGui.step pb {} { sh with st := s2 } | check "T1b probe shell 3" false ""; return
  check "T1b probe: the palette is overlay pick" ((← p "overlay").startsWith "pick") (← p "overlay")
  -- 5. page answers: an `evalr` line is the answer to its tag; the page is asked again only after 150 ms
  let n ← IO.mkRef 0
  let ask2 : Nat → String → String → IO Unit := fun _ _ _ => n.modify (· + 1)
  let v0 ← Probe.probe ask2 "page 7 title"
  let v1 ← Probe.probe ask2 "page 7 title"
  Probe.noteWebLine "evalr\t7\tq7:title\tChapter One"
  let v2 ← Probe.probe ask2 "page 7 title"
  check "T1b page: (pending) before the answer, the evalr line's answer after; asked once within 150 ms"
    (v0 == "(pending)" && v1 == "(pending)" && v2 == "Chapter One" && (← n.get) == 1) s!"{v0} {v2} {← n.get}"
  Probe.noteWebLine "nav\t7\thttp://x/"
  check "T1b log: true once a web line contains the text"
    ((← Probe.probe ask2 "log nav\t7") == "true" && (← Probe.probe ask2 "log never-seen") == "false") ""
  check "T1b page: an unknown query says so" ((← Probe.probe ask2 "page 7 fly").startsWith "(unknown page query") ""

end T1bHarness
