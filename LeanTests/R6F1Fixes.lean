/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.UI.MathView
import LeanTests.V1Pixel
import LeanTests.V3Chrome
import LeanTests.R6M2Math
import LeanTests.Support

/-!
# Regression tests for the findings of one QA pass

Regression tests for the bugs of one QA pass (`docs/qa/BUGS.md`,
`docs/status/WP6-F1.md`); run from `LeanTests/Gui.lean`'s `main`. One section per bug:

1. TeX typed into a formula of any delimiter is never rewritten by the Unicode abbreviations
   (`MathScan.inMathAt`, `Reduce.texAt`): a table on the scanner, then typed scenarios (left to
   right, with and without a frame between keys) in the terminal and the GUI state, in every
   context (line / block comments, docstrings, module docs, Markdown, Verso text).
2. A key in another pane keeps the editor's scroll.
3. Find in Files searches for the query as typed, with `.*` off and after turning it on.
4. The `KaTeX:` prefix appears once; approximation gaps; no hover pill on a disabled ◀ / ▶.
5. The pixel web toolbar in the other group of a split; `lean:decl` after unsaved edits above the
   declaration; inline bitmaps at 1× and the slack beside a blank.
6. After a window size change every docked web view gets its rect again; an overlay opened over a
   page takes the keys.
-/

namespace R6F1Fixes

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Lang
open LeanTests.Support (Check)
open Ideil.Lang.MathScan

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-! ### the scanner's "inside a formula" -/

/-- `inMathAt` on the last line of `lines` at column `col` (the lines before give the states). -/
def inMath (k : DocLang) (lines : List String) (col : Nat) (typed : String := "\\") : Bool :=
    Id.run do
  let arr := lines.toArray
  let lex := Lex.LexCache.build arr
  let mut st := MState.init k
  let mut md : MarkdownLex.State := .text
  let ln := arr.size - 1
  for i in [0:ln] do
    let lexSt : Scan.LineState :=
        if k == .markdown then .markdown md else .lean (lex.starts.getD i .normal)
    st := (scanLine k lexSt st i arr[i]!).2
    if k == .markdown then md := (MarkdownLex.scanLine md arr[i]!).2
  let lexSt : Scan.LineState :=
      if k == .markdown then .markdown md else .lean (lex.starts.getD ln .normal)
  return inMathAt k lexSt st ln arr[ln]! col typed

/-- (name, kind, lines, column, typed, expected). The column is where the key goes in the last
line. -/
def inMathCases : Array (String × DocLang × List String × Nat × String × Bool) := #[
  ("after `$` in a line comment", .lean, ["-- a $"], 6, "\\", true),
  ("after `$x ` (unclosed) in a line comment", .lean, ["-- a $x "], 8, "\\", true),
  ("after a closed `$x$`", .lean, ["-- a $x$ "], 9, "\\", false),
  ("right after the closer `$x$`", .lean, ["-- a $x$"], 8, "\\", false),
  ("inside a closed `$x + y$`", .lean, ["-- a $x + y$"], 8, "\\", true),
  ("after `$$`", .lean, ["-- a $$"], 7, "\\", true),
  ("after `$$x = ` in a docstring", .lean, ["/-- $$x = "], 10, "\\", true),
  ("after a closed `$$x$$`", .lean, ["-- $$x$$ "], 9, "\\", false),
  ("after `\\(`", .lean, ["-- \\("], 5, "\\", true),
  ("after `\\(a` in a block comment", .lean, ["/- \\(a"], 6, "\\", true),
  ("after a closed `\\(a\\)`", .lean, ["-- \\(a\\) "], 9, "\\", false),
  ("after `\\[` in a module doc", .lean, ["/-! \\["], 6, "\\", true),
  ("after a closed `\\[a\\]`", .lean, ["/-! \\[a\\] "], 10, "\\", false),
  ("Verso role `` $` `` in a comment", .lean, ["-- $`"], 5, "\\", true),
  ("Verso role `` $$` `` in a comment", .lean, ["-- $$`"], 6, "\\", true),
  ("inner line of a multi-line `$$` docstring block", .lean, ["/-- $$", "  "], 2, "\\", true),
  ("second inner line", .lean, ["/-- $$", "  \\sum_k", "  = "], 4, "\\", true),
  ("after the block closed", .lean, ["/-- $$", "  x", "  $$ "], 5, "\\", false),
  ("inner line of a multi-line `\\[` block", .lean, ["/- \\[", ""], 0, "\\", true),
  ("`$` in code is not math", .lean, ["def f := g $ "], 13, "\\", false),
  ("`$` in a string is not math", .lean, ["def s := \"$"], 11, "\\", false),
  ("code after a comment block closed", .lean, ["/-- $x -/ def"], 13, "\\", false),
  ("a line comment does not carry `$$`", .lean, ["-- $$", "def x := "], 9, "\\", false),
  ("a line comment does not carry `$$` (next comment)", .lean, ["-- $$", "-- "], 3, "\\", false),
  ("an escaped `\\$`", .lean, ["-- costs \\$"], 11, "\\", false),
  ("a backtick code span in a comment", .lean, ["-- `$"], 5, "\\", false),
  ("plain comment", .lean, ["-- see "], 7, "\\", false),
  ("`\\(` opens a formula in a comment", .lean, ["-- see "], 7, "\\(", true),
  ("`\\[` opens a formula in a docstring", .lean, ["/-- see "], 8, "\\[", true),
  ("`\\(` in code is not a formula", .lean, ["def f := "], 9, "\\(", false),
  ("Markdown: after `$`", .markdown, ["text $"], 6, "\\", true),
  ("Markdown: after `$$`", .markdown, ["$$"], 2, "\\", true),
  ("Markdown: inner line of `$$`", .markdown, ["$$", ""], 0, "\\", true),
  ("Markdown: inner line of `\\[`", .markdown, ["\\[", "a + "], 4, "\\", true),
  ("Markdown: a blank line ends the block", .markdown, ["$$", "", ""], 0, "\\", false),
  ("Markdown: after `\\(`", .markdown, ["x \\("], 4, "\\", true),
  ("Markdown: in a code span", .markdown, ["`$"], 2, "\\", false),
  ("Markdown: in a fence", .markdown, ["```", "$"], 1, "\\", false),
  ("Markdown: after a closed `$x$`", .markdown, ["$x$ "], 4, "\\", false),
  ("Verso text: after `` $` ``", .lean, ["#doc (Manual) \"T\" =>", "", "text $`"], 7, "\\", true),
  ("Verso text: after `` $$` ``", .lean, ["#doc (Manual) \"T\" =>", "$$`"], 3, "\\", true),
  ("Verso text: a plain `$` is text", .lean, ["#doc (Manual) \"T\" =>", "cost $"], 6, "\\", false),
  ("Verso text: after a closed role", .lean, ["#doc (Manual) \"T\" =>", "$`x` "], 5, "\\", false),
  ("Verso text: inner line of `` $$` ``", .lean, ["#doc (Manual) \"T\" =>", "$$`", ""], 0, "\\",
    true),
  ("Verso text: no `\\(` there", .lean, ["#doc (Manual) \"T\" =>", "x "], 2, "\\(", false),
  ("no math kind", .none, ["$"], 1, "\\", false)
]

private def scannerChecks (check : Check) : IO Unit := do
  for (n, k, ls, col, typed, want) in inMathCases do
    let got := inMath k ls col typed
    check s!"QA9-101 inMathAt: {n}" (got == want) s!"got {got}"

/-! ### typed scenarios -/

private def tui (path : String) (txt : String) (on : Bool := true) : State :=
  let d : EditorDoc :=
      ({ buf := Buffer.ofString txt, doc := { path := path } } : EditorDoc).withLang
  { State.ofDoc d 100 30 with mathPreview := on }

private def gui (path : String) (txt : String) (on : Bool := true) : State :=
  let s := V1Pixel.guiPx 1200 800
  let d : EditorDoc :=
      ({ buf := Buffer.ofString txt, doc := { path := path } } : EditorDoc).withLang
  { s with docs := #[d], active := 0, mathPreview := on, mathRender := true, mathEngine := .katex }

private def at' (s : State) (p : Pos) : State := (s.setBuf (s.buf.setCursor p)).prepareFrame

/-- Type `txt` key by key (`\n` = Enter), with a frame after every key or none at all. -/
def typeIn (s : State) (txt : String) (frames : Bool) : State :=
  txt.foldl (fun st c =>
    let k : Key := if c == '\n' then .enter else .char c
    let st' := (update st (.key k {})).1
    if frames then st'.prepareFrame else st') s

/-- (name, path, initial text, caret, typed, the expected text of lines from the caret's line). -/
def typedCases : Array (String × String × String × Pos × String × List String) := #[
  ("docstring `$$…$$`", "/w/A.lean", "\ndef x := 1\n", ⟨0, 0⟩,
    "/-- $$\\int_0^1 x^2\\,dx = \\frac{1}{3}$$ -/", ["/-- $$\\int_0^1 x^2\\,dx = \\frac{1}{3}$$ \
          -/"]),
  ("line comment `\\(…\\)`", "/w/A.lean", "\ndef x := 1\n", ⟨0, 0⟩,
    "-- \\(\\frac{a}{b}\\)", ["-- \\(\\frac{a}{b}\\)"]),
  ("block comment `\\[…\\]`", "/w/A.lean", "\ndef x := 1\n", ⟨0, 0⟩,
    "/- \\[\\alpha + \\beta\\] -/", ["/- \\[\\alpha + \\beta\\] -/"]),
  ("module doc `$…$`", "/w/A.lean", "\ndef x := 1\n", ⟨0, 0⟩,
    "/-! $\\alpha$ -/", ["/-! $\\alpha$ -/"]),
  ("comment Verso role", "/w/A.lean", "\ndef x := 1\n", ⟨0, 0⟩,
    "-- $`\\alpha + \\beta`", ["-- $`\\alpha + \\beta`"]),
  ("docstring multi-line `$$` block", "/w/A.lean", "/--\n-/\ndef x := 1\n", ⟨0, 3⟩,
    "\n$$\n\\sum_{k=1}^n k^2\n$$", ["/--", "$$", "\\sum_{k=1}^n k^2", "$$"]),
  ("Markdown `$$` block", "/w/N.md", "# T\n\n", ⟨1, 0⟩,
    "$$\n\\sum_{k=1}^n k^2\n$$", ["$$", "\\sum_{k=1}^n k^2", "$$"]),
  ("Markdown `\\(…\\)` and `$$…$$`", "/w/N.md", "# T\n\n", ⟨1, 0⟩,
    "a \\(\\frac{a}{b}\\) and $$\\int x$$", ["a \\(\\frac{a}{b}\\) and $$\\int x$$"]),
  ("Markdown `\\[` block", "/w/N.md", "# T\n\n", ⟨1, 0⟩,
    "\\[\n\\alpha\n\\]", ["\\[", "  \\alpha", "  \\]"]),  -- Enter indents after `[`
  ("Verso text inline role", "/w/C.lean", "import VersoBlueprint\n#doc (Manual) \"T\" =>\n\n",
    ⟨2, 0⟩,
    "text $`\\alpha + \\beta` here", ["text $`\\alpha + \\beta` here"]),
  ("Verso text display role", "/w/C.lean", "import VersoBlueprint\n#doc (Manual) \"T\" =>\n\n",
    ⟨2, 0⟩,
    "$$`\\sum_i \\alpha_i`", ["$$`\\sum_i \\alpha_i`"])
]

/-- The lines of `s` from `l` on, as many as `n`. -/
def linesFrom (s : State) (l n : Nat) : List String := (List.range n).map fun i =>
    s.buf.getLine (l + i)

private def typedChecks (check : Check) : IO Unit := do
  for (n, path, txt, p, typed, want) in typedCases do
    for (ui, mk) in [("TUI", tui), ("GUI", gui)] do
      for frames in [true, false] do
        let s := typeIn (at' (mk path txt) p) typed frames
        let got := linesFrom s p.line want.length
        check s!"QA9-101 typed ({ui}, {if frames then "frames" else "no frames"}): {n}"
            (got == want) s!"{got}"
  -- outside a formula, abbreviations still expand: after a closed one, in code, preview off
  let s := typeIn (at' (tui "/w/A.lean" "\n") ⟨0, 0⟩) "-- $$x$$ \\to " true
  check "QA9-101 after a closed `$$x$$` the abbreviation expands" (s.buf.getLine 0 == "-- $$x$$ → ")
      (s.buf.getLine 0)
  let s := typeIn (at' (tui "/w/A.lean" "\n") ⟨0, 0⟩) "-- \\(x\\) \\to " true
  check "QA9-101 after a closed `\\(x\\)` the abbreviation expands"
      (s.buf.getLine 0 == "-- \\(x\\) → ") (s.buf.getLine 0)
  let s := typeIn (at' (tui "/w/A.lean" "\n") ⟨0, 0⟩) "def f := \\(x\\to " true
  check "QA9-101 `\\(` in code stays an abbreviation prefix" (has (s.buf.getLine 0) "→")
      (s.buf.getLine 0)
  let s := typeIn (at' (tui "/w/A.lean" "\n" (on := false)) ⟨0, 0⟩) "-- $$\\alpha$$" true
  check "QA9-101 preview off: abbreviations as before" (s.buf.getLine 0 == "-- $$α$$")
      (s.buf.getLine 0)
  let s := typeIn (at' (tui "/w/C.lean" "import VersoBlueprint\n#doc (Manual) \"T\" =>\n\n") ⟨2, 0⟩)
      "a $\\to b" true
  check "QA9-101 Verso text: a plain `$` is text (abbreviation expands)"
      (s.buf.getLine 2 == "a $→ b") (s.buf.getLine 2)
  -- `\((` in a comment: `\(` then `(` is TeX, not `⸨`
  let s := typeIn (at' (tui "/w/A.lean" "\n") ⟨0, 0⟩) "-- \\((a+b)^2\\)" true
  check "QA9-101 `\\((a+b)^2\\)` in a comment stays TeX" (s.buf.getLine 0 == "-- \\((a+b)^2\\)")
      (s.buf.getLine 0)
  let s := typeIn (at' (tui "/w/A.lean" "\n") ⟨0, 0⟩) "def f := \\(( " true
  check "QA9-101 `\\((` in code is still `⸨`" (has (s.buf.getLine 0) "⸨") (s.buf.getLine 0)

/-! ### a key in another pane keeps the editor's scroll -/

private def scrollChecks (check : Check) : IO Unit := do
  let txt := "\n".intercalate ((List.range 400).map fun i => s!"def d{i} := {i}")
  for (ui, mk) in [("TUI", tui), ("GUI", gui)] do
    let s := (at' (mk "/w/Long.lean" txt) ⟨0, 0⟩)
    let s := { s with prefs := { s.prefs with sidebar := true } }
    let s := (s.setScrollLine 200).prepareFrame
    let sf := { s with focus := .sidebar }
    let up := ((update sf (.key .up {})).1).prepareFrame
    check s!"QA9-105 ({ui}) Up in the Explorer keeps the editor's scroll"
        (up.scrollLine == 200 && up.focus == .sidebar)
      s!"scroll {up.scrollLine} focus {repr up.focus}"
    let dn := ((update sf (.key .down {})).1).prepareFrame
    check s!"QA9-105 ({ui}) Down in the Explorer keeps it too" (dn.scrollLine == 200)
        s!"{dn.scrollLine}"
    -- a key in the editor still brings the caret into view
    let se := { s with focus := .editor }
    let r := ((update se (.key .right {})).1).prepareFrame
    check s!"QA9-105 ({ui}) a key in the editor reveals the caret" (r.scrollLine == 0)
        s!"{r.scrollLine}"

/-! ### Find in Files turns `.*` on with the query as typed -/

private def searchChecks (check : Check) : IO Unit := do
  for (ui, gui?) in [("TUI", false), ("GUI", true)] do
    let s0 : State :=
        { docs := #[{ buf := Buffer.ofString "a", doc := { path := "/r/a.lean" } }], cols :=
            120, rows := 30,
                        tree := FileTree.ofRoot "/r" "/", isGui := gui? }
    for typed in ["t\\d+", "foo\\b"] do
      let s1 := (Command.findInFiles.run s0).1
      let s2 := typed.foldl (fun st c => (update st (.key (.char c) {})).1) s1
      let (s3, _) := update s2 (.key .enter {})
      let first := s3.search.query
      let (s4, c4) := Command.searchToggleRegex.run s3
      check
          s!"QA9-104 ({ui}) `{typed}` typed with `.*` off, then `.*` on: the search runs on what \
                was typed"
        (first == typed && s4.search.regex && s4.search.query == typed &&
          c4.any fun | .io (.searchFiles _ _ q) => q.regex && q.text == typed | _ => false)
        s!"first {first} now {s4.search.query} {repr c4}"
      -- off again and on again: no second rewrite
      let (s5, _) := Command.searchToggleRegex.run s4
      let (s6, _) := Command.searchToggleRegex.run s5
      check s!"QA9-104 ({ui}) `.*` off and on again keeps `{typed}`" (s6.search.query == typed)
          s6.search.query
  -- with `.*` off a backslash sequence is text too (inputs take the text as typed)
  let s0 : State :=
      { docs := #[{ buf := Buffer.ofString "a", doc := { path := "/r/a.lean" } }], cols :=
          120, rows := 30,
                      tree := FileTree.ofRoot "/r" "/" }
  let s1 := (Command.findInFiles.run s0).1
  let s2 := "\\R ".foldl (fun st c => (update st (.key (.char c) {})).1) s1
  let (s3, _) := update s2 (.key .enter {})
  check "QA9-104 `\\R ` with `.*` off searches for `\\R ` as typed" (s3.search.query == "\\R ")
      s3.search.query

/-! ### one `KaTeX:` prefix -/

private def katexChecks (check : Check) : IO Unit := do
  let t := State.mathErrorText "KaTeX parse error: Unexpected end of input in a macro argument"
  check "QA9-108 KaTeX's prefix once" (t == "KaTeX: Unexpected end of input in a macro argument") t
  check "QA9-108 another message keeps its text" (State.mathErrorText "Unknown" == "KaTeX: Unknown")
      ""

/-! ### approximation gaps -/

private def approxCases : Array (String × String) := #[
  ("\\binom{n}{k}", "C(n,k)"), ("\\sqrt[3]{x}", "∛x"), ("\\sqrt[4]{x+1}", "∜(x+1)"),
  ("\\sqrt[n]{x}", "ⁿ√x"),
  ("\\hat{x} + \\bar{y} + \\vec{v}", "x^ + ȳ + →v"), ("\\hat{a}", "â"), ("\\bar{x}", "x‾"),
  ("\\bar{a}", "ā"), ("\\tilde{n}", "ñ"), ("\\dot{x}", "ẋ"), ("\\ddot{x}", "ẍ"),
  ("\\overline{AB}", "AB‾"),
  ("a \\equiv b \\pmod{n}", "a ≡ b (mod n)"), ("a \\bmod n", "a mod n"), ("\\sqrt{x}", "√x")]

private def approxChecks (check : Check) : IO Unit := do
  for (tex, want) in approxCases do
    let got := Ideil.Lang.TexUnicode.approx tex
    check s!"QA9-106 approx {tex}" (got == want) got

/-! ### no hover pill on a disabled ◀ / ▶ -/

/-- The toolbar's rects with a rounded corner at the `web:<n>` target's x (the hover pill). -/
def pillAt (s : State) (n : String) : Bool :=
  match (PxTargets.targets s).find? (·.1 == n) with
  | some (_, r) => (PxWeb.ops s).any fun | .rect x _ _ _ _ rad => x == r.x && rad > 0 | _ => false
  | none => false

private def webHoverChecks (check : Check) : IO Unit := do
  let g := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let g1 := g1.prepareFrame
  let hoverOn (s : State) (n : String) : State :=
    match (PxTargets.targets s).find? (·.1 == n) with
    | some (_, r) => { s with hoverPt := some (r.x + r.w / 2, r.y + r.h / 2) }
    | none => s
  let (gh, _) := update g1 (.app (.webEvent "hist" 1 "10"))
  for n in ["web:back", "web:forward"] do
    check s!"QA9-109 no history: no hover pill under the pointer on {n}" (!pillAt (hoverOn g1 n) n)
        ""
  check "QA9-109 with history: ◀ under the pointer has the pill"
      (pillAt (hoverOn gh "web:back") "web:back") ""
  check "QA9-109 ⟳ (always enabled) keeps its pill" (pillAt (hoverOn g1 "web:reload") "web:reload")
      ""

/-! ### the pixel web toolbar in the other group of a split -/

private def webSplitChecks (check : Check) : IO Unit := do
  let g := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let (sp, _) := Command.splitEditor.run g1.prepareFrame
  let sp := sp.prepareFrame
  let urlText (s : State) : Bool := (PxWeb.ops s).any fun
    | .text _ _ t _ _ _ => (t.splitOn "127.0.0.1").length > 1 | _ => false
  check "QA9-110 unsplit: the pixel toolbar (the URL in its box)" (urlText g1.prepareFrame) ""
  check "QA9-110 split, the web tab in the other group: still the pixel toolbar"
      (sp.isSplit && urlText sp)
    s!"{(PxWeb.ops sp).size}"

/-! ### `lean:decl` after unsaved edits above the declaration -/

private def declJumpChecks (check : Check) : IO Unit := do
  let disk :=
      "/-! Module doc -/\n\nnamespace Exact\n\ntheorem c1_norm_one : True := trivial\n\nend Exact\n"
  -- the file as on disk, then a line inserted in the module doc (unsaved)
  let d : EditorDoc :=
      ({ buf := Buffer.ofString
           ("/-! Module doc\nmore -/\n\nnamespace Exact\n\ntheorem c1_norm_one : True := \
                 trivial\n\nend Exact\n"),
                          doc := { path := "/p/Exact.lean", dirty := true } } : EditorDoc).withLang
  let s := { State.ofDoc d 100 30 with docs :=
                                         #[d, ({ buf := Buffer.ofString "x", doc :=
                                                   { path := "/p/B.lean" } } : EditorDoc).withLang],
                                       active := 1 }
  let diskLine :=
      ((Search.declLine? (disk.splitOn "\n").toArray "Exact.c1_norm_one").map (·.1)).getD 0
  let opensAt (c : Array Cmd) (l : Nat) : Bool := c.any fun
    | .openFile p _ (some pos) => p.toString == "/p/Exact.lean" && pos.line == l | _ => false
  let (_, c1) := s.declFoundMsg "Exact.c1_norm_one" (some ("/p/Exact.lean", diskLine))
  check "QA9-112 the jump lands on the declaration in the edited buffer (another tab active)"
      (opensAt c1 5 && diskLine == 4)
    s!"{repr c1} disk {diskLine}"
  let (s1, _) :=
      { s with active := 0 }.declFoundMsg "Exact.c1_norm_one" (some ("/p/Exact.lean", diskLine))
  check "QA9-112 the same with the edited tab active" (s1.buf.cur.line == 5) s!"{s1.buf.cur.line}"
  -- a clean tab: the disk line as before
  let dc := { d with doc := { d.doc with dirty := false } }
  let (_, c2) :=
      { s with docs := #[dc, s.docs[1]!] }.declFoundMsg "Exact.c1_norm_one"
      (some ("/p/Exact.lean", 4))
  check "QA9-112 a clean tab uses the found line" (opensAt c2 4) s!"{repr c2}"

/-! ### inline bitmaps at 1×, the slack beside a blank -/

private def inlineChecks (check : Check) : IO Unit := do
  -- The bitmap sits against the text after it when a blank is before it
  let (s, _) := R6M2Math.answer
      (R6M2Math.gui "def a := 1\n-- the set $\\mathbb{R}^{23}$. ok\n-- (x $y$) and z $w$\n")
  let ms := R6M2Math.mems (R6M2Math.frame s)
  let places := ms.toList.map (·.place)
  check "QA9-115 `$…$.` after a blank: flush right (5); `$y$)` too; `z $w$` at the end: centred (1)"
    (places == [5, 5, 1]) s!"{ms.map (fun d => (d.y, d.place))}"
  let (s2, _) := R6M2Math.answer (R6M2Math.gui "def a := 1\n-- a($x$ b\n")
  let ms2 := R6M2Math.mems (R6M2Math.frame s2)
  check "QA9-115 `($x$ ` text before, blank after: flush left (9)" (ms2.toList.map (·.place) == [9])
      s!"{ms2.map (·.place)}"
  -- An inline bitmap that would shrink below 70 % of its height at 1× keeps the approximation
  let base := R6M2Math.gui "def a := 1\n-- we have $\\frac{a_{22}}{b+1}$ here\n"
  let sp := (base.cur.math.on 1)[0]!
  let tall (dpi : Nat) : State :=
    let g := base.pxGeom.get!
    let st := { base with pxGeom := some { g with dpi } }
    { st with mathImgs :=
                st.mathImgs.insert (st.mathKeyOf sp.tex sp.display)
                (.ready 40 (g.cellH * 3 / 100)) }
  let g := base.pxGeom.get!
  check "QA9-107 1×: a bitmap three rows high is not drawn shrunk; the approximation stays"
    (((tall 100).mathReadyKey? sp).isNone && (tall 100).mathCells sp == placeholderCells sp)
        s!"cellH {g.cellH}"
  check "QA9-107 2×: the same bitmap is drawn" (((tall 200).mathReadyKey? sp).isSome) ""
  let short := { base with mathImgs :=
                             base.mathImgs.insert (base.mathKeyOf sp.tex sp.display)
                             (.ready 40 (g.cellH / 100)) }
  check "QA9-107 1×: a bitmap one row high is drawn" ((short.mathReadyKey? sp).isSome) ""

/-! ### after a window size change every docked web view gets its rect again -/

private def webResizeChecks (check : Check) : IO Unit := do
  let g := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let st := g1.prepareFrame
  let (r, b) ← V3Chrome.pxShell 1440 900
  let scr := IdeilGui.screenOf st
  let toPt := PxFrame.webRect st
  let ws ← IdeilGui.webSync b st scr {} toPt
  discard <| Stub.take r
  let ws2 ← IdeilGui.webSync b st scr ws toPt
  let same ← Stub.take r
  check "QA9-111 the same window: no second show" (!same.any (·.startsWith "webview show"))
      s!"{same}"
  let ws3 ← IdeilGui.webSync b st scr { ws2 with win := (1, 1) } toPt
  let again ← Stub.take r
  check "QA9-111 another window size: the view is shown again (its exact rect)"
    (again.any (·.startsWith "webview show") && ws3.win == ws2.win) s!"{again}"

/-! ## The editor's scrollbar counts display-math rows (M2's leftover) -/

private def thumbChecks (check : Check) : IO Unit := do
  let txt := "\n".intercalate
      ((List.range 100).map fun i =>
        if i % 4 == 0 then s!"-- $$x_\{{i}}$$" else s!"def d{i} := {i}")
  let s := (tui "/w/B.lean" txt).prepareFrame
  let s := (s.setScrollLine 20).prepareFrame
  let some si := s.scrollInfo .editor | check "QA-F1 thumb: scroll info" false ""; return
  -- lines 0, 4, …, 16 hold a block (one row each in the terminal) above line 20
  check "F-1 thumb: the top counts the block rows above (20 lines + 5 blocks)" (si.top == 25)
      s!"{si.top}"
  check "F-1 thumb: the total counts the scanned blocks" (si.total > s.buf.lineCount) s!"{si.total}"
  let back := s.setScrollTop .editor si.top
  check "F-1 thumb: a drag to that row is line 20 again" (back.scrollLine == 20)
      s!"{back.scrollLine}"
  let off := ((tui "/w/B.lean" txt (on := false)).setScrollLine 20).prepareFrame
  check "F-1 thumb: preview off, lines as before"
      ((off.scrollInfo .editor).map (fun i => (i.top, i.total)) == some (20, 100)) ""

/-! ## Quick open: a path query from a later segment (S5's scripts' Go to File… step) -/

private def quickOpenChecks (check : Check) : IO Unit := do
  check
      "F-1 quick open: `RokickiBlueprint/PartialSums` finds \
            blueprint/RokickiBlueprint/PartialSums.lean"
    ((Fuzzy.pathScore "RokickiBlueprint/PartialSums"
          "blueprint/RokickiBlueprint/PartialSums.lean").isSome &&
     (Fuzzy.pathScore "RokickiBlueprint/PartialSums" "RokickiConstant/PartialSums.lean").isNone) ""
  let r := Fuzzy.rank "Ch/Ba" #["x/Chapters/Basic.lean", "Chapters/Basic.lean"] (path := true)
  check "F-1 quick open: a match from the first segment ranks first" (r.map (·.1) == #[1, 0])
      s!"{r}"

/-! ### an overlay opened over a page takes the keys -/

private def overlayFocusChecks (check : Check) : IO Unit := do
  let g := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let st := g1.prepareFrame
  let (r, b) ← V3Chrome.pxShell 1440 900
  let toPt := PxFrame.webRect st
  let ws ← IdeilGui.webSync b st (IdeilGui.screenOf st) {} toPt
  discard <| Stub.take r
  let (sp, _) := Command.findInFiles.run st
  let sp := sp.prepareFrame
  let ws2 ← IdeilGui.webSync b sp (IdeilGui.screenOf sp) ws (PxFrame.webRect sp) #[]
      sp.overlay.isSome
  let log ← Stub.take r
  check
      "QA9-102 a prompt opened over a page: the main window and the GL view take the keys (go main)"
    (log.contains "webview go 1 main") s!"{log}"
  let _ ← IdeilGui.webSync b sp (IdeilGui.screenOf sp) ws2 (PxFrame.webRect sp) #[] true
  check "QA9-102 once per opening (the next frame sends nothing)"
      (!(← Stub.take r).contains "webview go 1 main") ""
  let ws3 := { ws2 with modal := true }
  let _ ← IdeilGui.webSync b st (IdeilGui.screenOf st) ws3 toPt #[] false
  check "QA9-102 the prompt closed on the web tab: the page may take its keys back (go refocus)"
    ((← Stub.take r).contains "webview go 1 refocus") ""

/-! ## D1 note: the terminal viewer names what it opened -/

private def viewerMsgChecks (check : Check) : IO Unit := do
  let s := tui "/w/A.lean" "x"
  let (d, _) := { s with message :=
                           "Opening the documentation viewer: http://127.0.0.1:1/" }.webTabEvent
                           "viewerOpened" 0 "http://127.0.0.1:1/"
  let (b, _) := { s with message := "Opening the blueprint…" }.webTabEvent "viewerOpened" 0
      "http://127.0.0.1:2/"
  check "F-1 viewer: the manual says Documentation viewer open"
      (d.message.startsWith "Documentation viewer open:") d.message
  check "F-1 viewer: a blueprint still says Blueprint viewer open"
      (b.message.startsWith "Blueprint viewer open:") b.message

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  viewerMsgChecks check
  overlayFocusChecks check
  quickOpenChecks check
  thumbChecks check
  webResizeChecks check
  inlineChecks check
  declJumpChecks check
  webSplitChecks check
  webHoverChecks check
  approxChecks check
  katexChecks check
  searchChecks check
  scannerChecks check
  typedChecks check
  scrollChecks check

end R6F1Fixes
