import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Script
import Ideil.Project.Blueprint
import Ideil.Project.Search

/-! Round 4 B2: the blueprint reader tab (`Ideil/Project/Html.lean`, `Ideil/Project/Blueprint.lean`,
`Ideil/UI/BlueprintSite.lean`, `Ideil/UI/Blueprint.lean`, `Ideil/UI/RunBlueprintDoc.lean`), run from
`LeanTests/Gui.lean`'s `main`: the HTML reader on the fixture pages (blocks, entities, nested lists, the
table, stripped script / nav, `texToUnicode`, `tocLinks`), `readSite` on `tests/fixtures/blueprint/_out`
(nodes, statuses, declarations, uses), the layout at 40 and 100 columns, folds, the reducer (open, Enter,
Left / Right, `Lean:` → `openFile` + goto, `uses:` → the card, Esc, open-builds-then-opens, F5), the glyph
cells and the terminal's `│`, the stub (`deco box` once per change, the hand over `uses:`), `findDecl`,
the web `jump`, and the cells `tests/gui/blueprint_reader_mouse.txt` clicks. docs/status/WP4-B2.md. -/

namespace B2Blueprint

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project Ideil.Project.Html

abbrev Check := String → Bool → String → IO Unit

def fix : System.FilePath := "tests/fixtures/blueprint"
def outDir : System.FilePath := fix / "_out" / "site" / "html-multi"

private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])
private def cmd (s : State) (c : Command) : State × Array Cmd := evs s [.app (.command c)]
private def press (c r : Nat) : Event := .mouse { kind := .press, button := .left, col := c, row := r }
private def hasJob (cs : Array Cmd) (f : AppJob → Bool) : Bool := cs.any fun | .io j => f j | _ => false

/-- The number of blocks of each kind (top level). -/
private def kindOf : HBlock → String
  | .heading .. => "heading" | .para _ => "para" | .list .. => "list" | .code _ => "code"
  | .box k .. => s!"box:{k}" | .details .. => "details" | .table _ => "table" | .rule => "rule"

/-- The GUI state of the script (140×40, sidebar, command bar and chrome on, a blueprint with a built
site; `root` is the fake project). -/
def gui (root : String := "/w") (cols := 140) (rows := 40) : State :=
  let s : State := { docs := #[{ doc := { path := root ++ "/A.lean" }, buf := Buffer.ofString "namespace Test\n-- x\ntheorem thm_a : True := trivial\n" }], cols, rows, isGui := true }
  let s := { s with tree := FileTree.ofRoot root "/", prefs := { s.prefs with sidebar := true } }.initTheme {}
  let s := ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible
  { s with blueprint := { detected := true, outDir := root ++ "/_out/site/html-multi", outExists := true } }

/-- The plain (terminal) state: 160×40, one tab, a built site. -/
def tui (root : String := "/w") : State :=
  let s : State := { docs := #[{ doc := { path := root ++ "/A.lean" }, buf := Buffer.ofString "def a := 1\n" }], cols := 160, rows := 40 }
  let s := s.ensureVisible
  { s with tree := FileTree.ofRoot root "/", blueprint := { detected := true, outDir := root ++ "/_out/site/html-multi", outExists := true } }

/-- The page row index of the first row whose text contains `needle`. -/
def rowOf (p : BlueprintPage) (needle : String) : Option Nat :=
  p.rows.findIdx? fun r => (r.plain.splitOn needle).length > 1

/-- The cell column range of the first action `f` accepts on row `i`. -/
def actCols (p : BlueprintPage) (i : Nat) (f : RowAction → Bool) : Option (Nat × Nat) :=
  (p.rows[i]?.bind fun r => r.actions.find? fun (_, _, a) => f a).map fun (a, b, _) => (a, b)

/-! The script's cells (window 140 × 40, the fixture project, chrome on). Computed from the layout
of the states the script passes through; the script file must click exactly these. -/

/-- The status item `▤ blueprint`: inside the word. -/
def statusCell : Nat × Nat :=
  let s := gui
  let t := statusText s
  match RunChrome.blueprintItemCols s with
  | some (i, _) => (Ideil.Term.prefixWidth t i + 4, (layout s).status.y)
  | none => (0, (layout s).status.y)

/-- The reader states of the script: contents, then chapter A. -/
def scriptStates (site : UIBlueprintSite) : State × State :=
  let s := (gui.openBlueprintDoc site).1
  let s2 := (s.bpRunAction (.chapter 0)).1
  (s, s2)

def run (check : Check) : IO Unit := do
  -- 1. Html: the fixture chapter page
  let chapHtml ← IO.FS.readFile (outDir / "chap-a" / "index.html")
  let blocks := Html.parse chapHtml
  let kinds := blocks.map kindOf
  check "B2 html: block kinds of chap-a" (kinds == #["heading", "para", "list", "box:theorem", "box:code", "box:proof", "box:lemma", "box:proof", "table", "rule", "code"]) s!"{kinds}"
  let mentions (needle : String) : Bool := blocks.any fun b => match b with
    | .para inl => ((Html.inlinesText inl).splitOn needle).length > 1
    | _ => false
  check "B2 html: header/nav/footer/svg/script dropped" (!mentions "Test Blueprint" && !mentions "Built with" && !mentions "Loading preview" && !mentions "used by") ""
  match (blocks[1]? : Option HBlock) with
  | some (HBlock.para inl) =>
    check "B2 html: inline math, em, strong, link, text" (inl.any (fun | .math false "\\alpha \\in \\mathbb{N}" => true | _ => false) &&
      inl.contains (.em "two") && inl.contains (.strong "bold") && inl.contains (.link "https://example.org/doc" "the notes") &&
      (Html.inlinesText inl).startsWith "Let α ∈ ℕ be a natural number") s!"{repr inl}"
  | other => check "B2 html: paragraph" false s!"{repr other}"
  match (blocks[2]? : Option HBlock) with
  | some (HBlock.list false items) =>
    check "B2 html: nested list" (items.size == 2 && items[0]! == #[.para #[.text "first item with ", .code "code"]] &&
      (match items[1]! with | #[.para #[.text "second item"], .list false #[#[.para #[.text "nested item"]]]] => true | _ => false)) s!"{repr items}"
  | other => check "B2 html: list" false s!"{repr other}"
  match (blocks[3]? : Option HBlock), (blocks[5]? : Option HBlock) with
  | some (HBlock.box k hd folded body label), some (HBlock.box pk _ pfolded pbody plabel) =>
    check "B2 html: theorem box (kind, heading row only, label, body)" (k == "theorem" && label == "thm_a" && !folded &&
      Html.inlinesText hd == "Theorem1.1" && body.size == 2 &&
      (match body[1]! with | .para #[.math true _] => true | _ => false)) s!"{k} {label} {repr hd} {repr body}"
    check "B2 html: details proof box folded" (pk == "proof" && plabel == "thm_a" && pfolded && pbody.size == 1) s!"{pk} {plabel} {pfolded}"
  | a, b => check "B2 html: boxes" false s!"{repr a} {repr b}"
  check "B2 html: table rows and cells" (blocks[8]? == some (.table #[#["Label", "Status"], #["thm_a", "proved"], #["lem_b", "sorry"]])) s!"{repr blocks[8]?}"
  check "B2 html: pre → code" (blocks[10]? == some (.code "theorem Test.thm_a (n : Nat) : n + 0 = n := rfl")) s!"{repr blocks[10]?}"
  check "B2 html: entities" (Html.decodeEntities "a &amp; b &lt;c&gt; &quot;q&quot; &#65;&#x42; x&nbsp;y &unknown; &rarr;" == "a & b <c> \"q\" AB x y &unknown; →") (Html.decodeEntities "a &amp; b &lt;c&gt; &quot;q&quot; &#65;&#x42; x&nbsp;y &unknown; &rarr;")
  let tol := Html.parse "<p>a </span> < b</p></div>"
  check "B2 html: unmatched close tags and stray < are tolerated" (tol == #[.para #[.text "a < b"]]) s!"{repr tol}"
  let nested := Html.parse "<div><div class=\"x\">a</div><p>b</p></div>"
  check "B2 html: nearest open element closes (nested divs)" (nested == #[.para #[.text "a"], .para #[.text "b"]]) s!"{repr nested}"
  check "B2 html: script and style dropped whole" (Html.parse "<style>p{}</style><script>var x = '<p>no</p>';</script><p>yes</p>" == #[.para #[.text "yes"]]) ""
  let indexHtml ← IO.FS.readFile (outDir / "index.html")
  check "B2 html: tocLinks (nav, deduped, no -verso-data)" (Html.tocLinks indexHtml == #[("chap-a", "Chapter A")]) s!"{Html.tocLinks indexHtml}"
  check "B2 html: title?" (Html.title? indexHtml == some "Test Blueprint") s!"{Html.title? indexHtml}"
  -- 2. texToUnicode
  let tex : List (String × String) := [
    ("\\alpha + \\beta \\le \\gamma", "α + β ≤ γ"),
    ("\\sum_{k=0}^{n} k", "∑ₖ₌₀ⁿ k"),
    ("\\prod_{p} (1 - p^{-s})", "∏ₚ (1 - p⁻ˢ)"),
    ("x \\to \\infty", "x → ∞"),
    ("a \\times b \\pm c", "a × b ± c"),
    ("\\sqrt{2}", "√2"),
    ("p \\mid n", "p ∣ n"),
    ("a \\equiv b \\pmod{4}", "a ≡ b  (mod 4)"),
    ("\\frac{n(n+1)}{2}", "(n(n+1))/2"),
    ("\\mathbb{R} \\setminus \\mathbb{Q}", "ℝ ∖ ℚ"),
    ("\\foo{x} y", "\\foo{x} y"),
    ("q_k = p_{k+2}", "qₖ = pₖ₊₂"),
    ("\\left( \\frac{1}{2} \\right)", "( 1/2 )"),
    ("\\text{for } n \\ge 1", "for  n ≥ 1")]
  for (t, want) in tex do
    check s!"B2 texToUnicode {t}" (Html.texToUnicode t == want) s!"got {Html.texToUnicode t}"
  -- 3. readSite on the fixture
  let root ← IO.FS.realPath fix
  let res ← Ideil.Project.Blueprint.readSite { root, mainFile := root, outDir := root / "_out" / "site" / "html-multi" }
  let site ← match res with
    | .error e => check "B2 readSite" false e; return
    | .ok site => pure site
  check "B2 readSite: title, builtAt, chapters, nodes" (site.title == "Test Blueprint" && site.builtAt == "2026-11-09T01:02:03Z" &&
    site.chapters.size == 1 && site.chapters[0]!.dir == "chap-a" && site.chapters[0]!.title == "Chapter A" && site.nodes.size == 2) s!"{site.title} {site.builtAt} {site.chapters.map (·.title)} {site.nodes.size}"
  let thm := (site.node? "thm_a").getD default
  let lem := (site.node? "lem_b").getD default
  check "B2 readSite: thm_a proved, external decl with location, foldProof" (thm.kind == "theorem" && thm.title == "Theorem 1.1" &&
    thm.status == .proved && thm.decls == #[{ name := "Test.thm_a", status := .proved, path? := some "A.lean", line? := some 2 }] &&
    thm.chapter == "chap-a" && thm.anchor == "--informal-preview-thm_a--statement" && thm.foldProof &&
    thm.usedBy == #[("lem_b", "Lemma 1.2")] && thm.statementStatus == "formalized" && thm.proofStatus == "formalized" &&
    thm.statementHtml.size == 2 && thm.proofHtml.size == 1) s!"{repr thm}"
  check "B2 readSite: lem_b sorry (incomplete.knownSorry), literate decl location, uses edge" (lem.kind == "lemma" && lem.status == .sorry &&
    lem.decls == #[{ name := "Test.lem_b", status := .sorry, path? := some "A.lean", line? := some 5 }] &&
    lem.uses == #[("thm_a", "Theorem 1.1")] && !lem.foldProof && lem.proofStatus == "incomplete") s!"{repr lem}"
  check "B2 readSite: missing manifest → error" ((← Ideil.Project.Blueprint.readSite { root, mainFile := root, outDir := root / "nope" }) matches .error _) ""
  check "B2 provedStatus forms" (Ideil.Project.Blueprint.provedStatus (some (.str "proved")) == .proved &&
    Ideil.Project.Blueprint.provedStatus (some (.str "missing")) == .missing &&
    Ideil.Project.Blueprint.provedStatus (some (.str "axiomLike")) == .axiom &&
    Ideil.Project.Blueprint.provedStatus (Lean.Json.parse "{\"containsSorry\": {\"info\": []}}" |>.toOption) == .sorry &&
    Ideil.Project.Blueprint.provedStatus (Lean.Json.parse "{\"incomplete\": {\"knownSorry\": [], \"unverified\": [1]}}" |>.toOption) == .unknown &&
    Ideil.Project.Blueprint.provedStatus none == .unknown) ""
  check "B2 counts, glyphs" (UIBlueprintSite.counts site.nodes == (1, 1, 0) && BpStatus.proved.glyph == "✓" && BpStatus.sorry.glyph == "?" &&
    BpStatus.missing.glyph == "○" && BpStatus.axiom.glyph == "✓ᵃ" && BpStatus.unknown.glyph == "·") ""
  -- 4. layout at 40 and 100
  let th : Theme := {}
  for w in [40, 100] do
    let toc := ({ site } : BlueprintPage).layout th w
    check s!"B2 toc rows fit {w}" (toc.rows.all fun r => listWidth r.plain.toList ≤ w) s!"{toc.rows.map (·.plain)}"
    check s!"B2 toc: buttons and the chapter row at {w}" ((rowOf toc "[Rebuild]").isSome && (rowOf toc "Chapter A").isSome &&
      (actCols toc ((rowOf toc "[Rebuild]").getD 0) (· == .rebuild)).isSome &&
      (toc.rows[(rowOf toc "Chapter A").getD 0]!).action == some (.chapter 0)) ""
    let ch := (toc.openChapter 0).layout th w
    check s!"B2 chapter rows fit {w}" (ch.rows.size > 10 && ch.rows.all fun r => listWidth r.plain.toList ≤ w) s!"{ch.rows.filter (fun r => listWidth r.plain.toList > w) |>.map (·.plain)}"
    -- box ids: contiguous runs with first / last flags at their ends
    let mut okBoxes := true
    for i in [0:ch.rows.size] do
      if let some (id, first, last) := ch.rows[i]!.box then
        let prev := (ch.rows[i-1]?.bind (·.box)).map (·.1)
        let next := (ch.rows[i+1]?.bind (·.box)).map (·.1)
        if first != (i == 0 || prev != some id) || last != (next != some id) then okBoxes := false
    check s!"B2 chapter: box runs flagged at {w}" okBoxes ""
    check s!"B2 chapter: proof folded by default at {w}" (ch.collapsed.contains (Blueprint.proofId 0) && !ch.collapsed.contains (Blueprint.proofId 1) &&
      (rowOf ch "▸ Proof").isSome && (rowOf ch "By rfl").isNone && (rowOf ch "Follows from").isSome) s!"{ch.collapsed}"
  let toc := ({ site } : BlueprintPage).layout th 100
  let ch := (toc.openChapter 0).layout th 100
  let thmRow := (rowOf ch "▾ Theorem 1.1").getD 0
  check "B2 chapter heading row: arrow / title fold, Lean: gotoLean" ((actCols ch thmRow (· == .fold (Blueprint.cardId 0))) == some (1, 3) &&
    (actCols ch thmRow (fun | .gotoLean d => d.name == "Test.thm_a" | _ => false)).isSome && ch.rows[thmRow]!.action == some (.fold (Blueprint.cardId 0)) &&
    ch.nodeRow? "thm_a" == some thmRow) s!"{repr ch.rows[thmRow]!.actions}"
  let lemRow := (rowOf ch "▾ Lemma 1.2").getD 0
  check "B2 lemma row: `?` and uses: → gotoLabel thm_a" ((ch.rows[lemRow]!.plain.splitOn "  ?  Lean: Test.lem_b  [uses: Theorem 1.1]").length > 1 &&
    (actCols ch lemRow (· == .gotoLabel "thm_a")).isSome) ch.rows[lemRow]!.plain
  check "B2 link in the proof: Theorem 1.1 → gotoLabel" ((rowOf ch "Follows from").any fun r => (actCols ch r (· == .gotoLabel "thm_a")).isSome) ""
  check "B2 http link: url action" ((rowOf ch "the notes").any fun r => (actCols ch r (· == .url "https://example.org/doc")).isSome) ""
  check "B2 display math on its own row" ((rowOf ch "∑ₖ₌₀ⁿ k = (n(n+1))/2").isSome) s!"{ch.rows.map (·.plain)}"
  check "B2 table and rule rendered" ((rowOf ch "thm_a │ proved").isSome && (rowOf ch "────────").isSome) ""
  -- 5. folds
  let folded := (ch.toggle (Blueprint.cardId 0)).layout th 100
  check "B2 fold the card: ▸ and no body" ((rowOf folded "▸ Theorem 1.1").isSome && (rowOf folded "For every n").isNone && (rowOf folded "▸ Proof").isNone &&
    folded.rows.size < ch.rows.size) ""
  let unfolded := (folded.toggle (Blueprint.cardId 0)).layout th 100
  check "B2 unfold restores the rows" (unfolded.rows.size == ch.rows.size && unfolded.rows.map (·.plain) == ch.rows.map (·.plain)) ""
  let proofOpen := (ch.toggle (Blueprint.proofId 0)).layout th 100
  check "B2 unfold the proof: ▾ Proof and its text" ((rowOf proofOpen "▾ Proof").isSome && (rowOf proofOpen "By rfl").isSome) ""
  check "B2 foldIdAt: body row → its card" (ch.foldIdAt ((rowOf ch "For every n").getD 0) == some (Blueprint.cardId 0) &&
    ch.foldIdAt ((rowOf ch "▸ Proof").getD 0) == some (Blueprint.proofId 0)) ""
  -- 6. the reducer (terminal state)
  let rootS := root.toString
  let (s, cs) := (tui rootS).openBlueprintDoc site
  check "B2 open: a read-only Blueprint tab, buffer = rows, docSwitched" (s.cur.kind.isBlueprint && s.cur.readOnly && s.docs.size == 2 &&
    s.buf.lines == ((s.cur.kind.blueprint?).getD default).bufferLines && cs.contains .docSwitched && s.cur.tabName == "Blueprint" &&
    s.blueprint.page?.isSome) s!"{s.buf.lines.size} {repr cs}"
  check "B2 open: no infoview on the reader" ((layout s).infoview.isEmpty) ""
  let page := (s.cur.kind.blueprint?).getD default
  let chRow := (rowOf page "Chapter A").getD 0
  let s1 := (updateKey (s.setBuf (s.buf.setCursor ⟨chRow, 0⟩)) .enter).1
  let p1 := (s1.cur.kind.blueprint?).getD default
  check "B2 Enter on the chapter row opens the chapter" (p1.chapter? == some 0 && s1.buf.cur.line == 0 && s1.buf.lines[0]!.startsWith "◀ Contents") s!"{s1.buf.lines[0]!}"
  let thmRow1 := (rowOf p1 "▾ Theorem 1.1").getD 0
  let sT := s1.setBuf (s1.buf.setCursor ⟨thmRow1, 0⟩)
  let sL := (updateKey sT .left).1
  check "B2 Left folds the card at the cursor" ((rowOf ((sL.cur.kind.blueprint?).getD default) "▸ Theorem 1.1").isSome && sL.buf.cur.line == thmRow1) ""
  let sR := (updateKey sL .right).1
  check "B2 Right unfolds it" ((rowOf ((sR.cur.kind.blueprint?).getD default) "▾ Theorem 1.1").isSome) ""
  let sE := (updateKey sT .enter).1
  check "B2 Enter on the heading (col 0) folds" ((rowOf ((sE.cur.kind.blueprint?).getD default) "▸ Theorem 1.1").isSome) ""
  -- Enter on the `Lean:` name: the cursor column on the segment (as the find bar leaves it)
  let (c0, _) := (actCols p1 thmRow1 (fun | .gotoLean _ => true | _ => false)).getD (0, 0)
  let (_, cL) := updateKey (s1.setBuf (s1.buf.setCursor ⟨thmRow1, c0⟩)) .enter
  check "B2 Enter on Lean: → openFile A.lean at line 3" (cL.contains (.openFile (root / "A.lean") false (some ⟨2, 0⟩))) s!"{repr cL}"
  let (_, cN) := s1.bpGotoLean { name := "Test.other" }
  check "B2 gotoLean without a location → findDecl job" (hasJob cN fun | .findDecl r n => r == root && n == "Test.other" | _ => false) s!"{repr cN}"
  let (sF, cF) := s1.declFoundMsg "Test.other" (some (root / "B.lean", 7))
  check "B2 declFound → openFile at the line" (cF.contains (.openFile (root / "B.lean") false (some ⟨7, 0⟩)) && sF.focus == .editor) ""
  check "B2 declFound none → message" ((s1.declFoundMsg "Test.other" none).1.message.startsWith "Test.other was not found") ""
  -- uses: on the lemma row → the theorem's card
  let lemRow1 := (rowOf p1 "▾ Lemma 1.2").getD 0
  let (sU, _) := s1.bpActivate lemRow1 (actCols p1 lemRow1 (· == .gotoLabel "thm_a") |>.map (·.1))
  check "B2 uses: Theorem 1.1 → cursor on its card" (sU.buf.cur.line == thmRow1 && sU.scrollLine == thmRow1) s!"{sU.buf.cur.line} {sU.scrollLine}"
  -- Backspace → contents; Esc closes
  let sB := (updateKey s1 .backspace).1
  check "B2 Backspace returns to the contents" (((sB.cur.kind.blueprint?).getD default).chapter?.isNone && sB.buf.lines[0]! == "Test Blueprint") ""
  let sEsc := (updateKey s1 .esc).1
  check "B2 Esc closes the reader" (sEsc.docs.size == 1 && !sEsc.cur.kind.isBlueprint) ""
  -- F5 / [Rebuild]: build + pending tab
  let (sR5, cR5) := updateKey s1 (.fn 5)
  check "B2 F5 rebuilds and re-reads when the build lands" (cR5.contains (.blueprint .build) && (sR5.blueprint.pendingOpen.map (·.tab)) == some true && sR5.blueprint.building) s!"{repr cR5}"
  let rebuildRow := (rowOf page "[Rebuild]").getD 0
  let (_, cRb) := s.bpActivate rebuildRow (actCols page rebuildRow (· == .rebuild) |>.map (·.1))
  check "B2 [Rebuild] row → Cmd.blueprint .build" (cRb.contains (.blueprint .build)) ""
  let (_, cOb) := s.bpActivate rebuildRow (actCols page rebuildRow (· == .openBrowser) |>.map (·.1))
  check "B2 [Open in Browser] with no server → serve first" (cOb.contains (.blueprint .serve)) s!"{repr cOb}"
  -- open with no `_out`: build, then the mirror lands, the tick fires the read
  let s0 : State := { (tui rootS) with blueprint := { detected := true, outDir := rootS ++ "/_out/site/html-multi", outExists := false } }
  let (sO, cO) := cmd s0 .blueprintOpenReader  -- round 5 B8: Open is the web tab
  check "B2 Open without _out → build + pendingOpen.tab" (cO.contains (.blueprint .build) && (sO.blueprint.pendingOpen.map (·.tab)) == some true) s!"{repr cO}"
  let sO := sO.applyEngineUpdate { blueprint := some { building? := some false, exit? := some (some 0), outExists? := some true } }
  let (sO2, cO2) := update sO (.tick 1000)
  check "B2 tick after the build → readBlueprint job" (hasJob cO2 (fun | .readBlueprint r o => r == root && o.toString == rootS ++ "/_out/site/html-multi" | _ => false) &&
    sO2.blueprint.pendingOpen.isNone) s!"{repr cO2}"
  let (sO3, _) := update sO2 (.app (.blueprintRead (.ok site)))
  check "B2 blueprintRead opens the tab" (sO3.cur.kind.isBlueprint && sO3.message.startsWith "Blueprint: Test Blueprint") sO3.message
  check "B2 blueprintRead error → message" ((update sO2 (.app (.blueprintRead (.error "boom")))).1.message == "Blueprint: boom") ""
  -- Open with the site built: the read job at once
  let (_, cO4) := cmd (tui rootS) .blueprintOpenReader
  check "B2 Open with _out → readBlueprint job" (hasJob cO4 fun | .readBlueprint .. => true | _ => false) s!"{repr cO4}"
  -- re-open keeps the chapter
  let (sRe, _) := s1.openBlueprintDoc site
  check "B2 re-read keeps the chapter and folds" (((sRe.cur.kind.blueprint?).getD default).chapter? == some 0 && sRe.docs.size == 2) ""
  -- the web jump
  let (_, cJ) := (s1.webMsgB2 "jump" "http://127.0.0.1:8123/chap-a/#--informal-preview-thm_a--statement")
  check "B2 web jump anchor → openFile A.lean:3" (cJ.contains (.openFile (root / "A.lean") false (some ⟨2, 0⟩))) s!"{repr cJ}"
  let (_, cJ2) := (s1.webMsgB2 "jump" "lean:Test.other")
  check "B2 web jump lean: → findDecl" (hasJob cJ2 fun | .findDecl _ n => n == "Test.other" | _ => false) s!"{repr cJ2}"
  check "B2 web jump unknown → message" ((s1.webMsgB2 "jump" "http://x/#nothing").1.message.startsWith "Jump to Lean") ""
  -- 7. render: glyph cells, the terminal's │, the GUI's deco box
  let scr := render s1 160 40
  let l1 := layout s1
  let glyphRow := l1.text.y + thmRow1 - s1.scrollLine
  let txt := scr.rowText glyphRow
  let gx := (txt.toList.findIdx? (· == '✓')).getD 0
  check "B2 render: ✓ in gitAdded on the theorem row" ((scr.get glyphRow gx).ch == '✓' && (scr.get glyphRow gx).style.fg == s1.theme.gitAdded.fg) s!"{txt}"
  let lemScreen := l1.text.y + lemRow1 - s1.scrollLine
  let ltxt := scr.rowText lemScreen
  let qx := (ltxt.toList.findIdx? (· == '?')).getD 0
  check "B2 render: ? in the warning colour on the lemma row" ((scr.get lemScreen qx).style.fg == s1.theme.messageFg .warning) ltxt
  check "B2 render (terminal): │ in the first column of card rows" ((scr.get (glyphRow + 1) l1.text.x).ch == '│' && (scr.get glyphRow l1.text.x).ch == '│' &&
    (scr.get (l1.text.y) l1.text.x).ch != '│') s!"{scr.rowText (glyphRow + 1)}"
  check "B2 render: no cursor on the reader" (scr.cursor.isNone) ""
  let g0 := gui rootS
  let (g, _) := g0.openBlueprintDoc site
  let (g1, _) := g.bpRunAction (.chapter 0)
  let gl := layout g1
  let gscr := render g1 140 40
  let gp := (g1.cur.kind.blueprint?).getD default
  let gThm := (rowOf gp "▾ Theorem 1.1").getD 0
  check "B2 render (GUI): no │, a deco box around the card" ((gscr.get (gl.text.y + gThm) (gl.text.x + 1)).ch == '▾' && (gscr.get (gl.text.y + gThm) gl.text.x).ch == ' ' &&
    gscr.decos.any (fun | .box x y w _ _ _ _ => x == gl.text.x && y == gl.text.y + gThm && w == gl.text.w | _ => false)) s!"{repr (gscr.decos.filter fun | .box .. => true | _ => false)}"
  -- 8. stub: deco box once per change, the hand over uses:
  let r ← Stub.new 140 40
  let b := Stub.backend r
  let some sh1 ← step b {} { st := g1 } | check "B2 step" false ""; return
  let log ← Stub.take r
  let boxes := log.filter (·.startsWith "deco box")
  check "B2 stub: deco box lines for the cards" (boxes.size ≥ 2) s!"{boxes}"
  let some sh2 ← step b {} sh1 | check "B2 step 2" false ""; return
  let log2 ← Stub.take r
  check "B2 stub: an unchanged frame sends no deco" (!log2.any (·.startsWith "deco")) s!"{log2.filter (·.startsWith "deco")}"
  let gLem := (rowOf gp "▾ Lemma 1.2").getD 0
  let (uc, _) := (actCols gp gLem (· == .gotoLabel "thm_a")).getD (0, 0)
  r.pointerRef.set (some (gl.text.x + uc, gl.text.y + gLem))
  let some sh3 ← step b {} sh2 | check "B2 step 3" false ""; return
  let log3 ← Stub.take r
  check "B2 stub: pointing hand over uses:" (log3.contains "cursor-shape pointing-hand") s!"{log3.filter (·.startsWith "cursor-shape")}"
  r.pointerRef.set (some (gl.text.x + 3, gl.text.y + gThm + 1))
  let some _ ← step b {} sh3 | check "B2 step 4" false ""; return
  let log4 ← Stub.take r
  check "B2 stub: default pointer over a body row" (log4.contains "cursor-shape default") s!"{log4.filter (·.startsWith "cursor-shape")}"
  check "B2 pointer: hand over the arrow, the chapter row, [Rebuild]" (g1.bpPointer? (gl.text.x + 1) (gl.text.y + gThm) == some true &&
    g.bpPointer? (gl.text.x + 3) (gl.text.y + ((rowOf ((g.cur.kind.blueprint?).getD default) "Chapter A").getD 0)) == some true &&
    g.bpPointer? (gl.text.x + 1) (gl.text.y + 3) == some true && g1.bpPointer? (gl.text.x + 4) (gl.text.y + gThm + 1) == some false) ""
  -- mouse: a press on the fold arrow, on the chapter row, on uses:
  let (gm, _) := update g (press (gl.text.x + 3) (gl.text.y + ((rowOf ((g.cur.kind.blueprint?).getD default) "Chapter A").getD 0)))
  check "B2 mouse: press on the chapter row opens it" (((gm.cur.kind.blueprint?).getD default).chapter? == some 0) ""
  let (gf, _) := update g1 (press (gl.text.x + 1) (gl.text.y + gThm))
  check "B2 mouse: press on the arrow folds" ((rowOf ((gf.cur.kind.blueprint?).getD default) "▸ Theorem 1.1").isSome) ""
  let (gu, _) := update g1 (press (gl.text.x + uc) (gl.text.y + gLem))
  check "B2 mouse: press on uses: goes to the theorem" (gu.buf.cur.line == gThm) s!"{gu.buf.cur.line}"
  let (_, cLn) := update g1 (press (gl.text.x + ((actCols gp gThm (fun | .gotoLean _ => true | _ => false)).getD (0, 0)).1) (gl.text.y + gThm))
  check "B2 mouse: press on Lean: opens the file" (cLn.contains (.openFile (root / "A.lean") false (some ⟨2, 0⟩))) s!"{repr cLn}"
  -- resize re-layout
  let (gw, _) := update g1 (.resize 100 40)
  check "B2 resize re-lays out at the new width" (((gw.cur.kind.blueprint?).getD default).width == (layout gw).text.w && (layout gw).text.w != gl.text.w) ""
  -- 9. findDecl on the fixture project
  check "B2 findDecl Test.thm_a" ((← Ideil.Project.Search.findDecl root "Test.thm_a") == some (root / "A.lean", 2)) s!"{← Ideil.Project.Search.findDecl root "Test.thm_a"}"
  check "B2 findDecl Test.lem_b" ((← Ideil.Project.Search.findDecl root "Test.lem_b") == some (root / "A.lean", 5)) ""
  check "B2 findDecl last component fallback" ((← Ideil.Project.Search.findDecl root "Other.lem_b") == some (root / "A.lean", 5)) ""
  check "B2 findDecl none" ((← Ideil.Project.Search.findDecl root "Test.nothing") == none) ""
  check "B2 declaredName?" (Ideil.Project.Search.declaredName? "@[simp] theorem foo.bar (x : Nat) : True := trivial" == some "foo.bar" &&
    Ideil.Project.Search.declaredName? "protected noncomputable def Real.rho : ℝ := 0" == some "Real.rho" &&
    Ideil.Project.Search.declaredName? "instance : Inhabited Foo := ⟨x⟩" == none &&
    Ideil.Project.Search.declaredName? "  have h := 1" == none) ""
  -- 10. the script's cells (140 × 40, the fixture project)
  let (sc, sc2) := scriptStates site
  let scl := layout sc
  let pc := (sc.cur.kind.blueprint?).getD default
  let p2 := (sc2.cur.kind.blueprint?).getD default
  let chapterCell := (scl.text.x + 3, scl.text.y + (rowOf pc "Chapter A").getD 0)
  let rebuildCell := (scl.text.x + ((actCols pc ((rowOf pc "[Rebuild]").getD 0) (· == .rebuild)).getD (0, 0)).1 + 1, scl.text.y + (rowOf pc "[Rebuild]").getD 0)
  let foldCell := (scl.text.x + 1, scl.text.y + (rowOf p2 "▾ Theorem 1.1").getD 0)
  let usesCell := (scl.text.x + ((actCols p2 ((rowOf p2 "▾ Lemma 1.2").getD 0) (· == .gotoLabel "thm_a")).getD (0, 0)).1 + 1, scl.text.y + (rowOf p2 "▾ Lemma 1.2").getD 0)
  let backCell := (scl.text.x + 2, scl.text.y)
  let pins := [chapterCell, foldCell, usesCell, backCell, rebuildCell]  -- round 5 B8: the script opens the reader from the menu
  let script ← IO.FS.readFile "tests/gui/blueprint_reader_mouse.txt"
  check "B2 script: clicks at the pinned cells" (pins.all fun (c, r) => (script.splitOn s!"mouse press {c} {r}").length > 1)
    s!"status {statusCell} chapter {chapterCell} fold {foldCell} uses {usesCell} back {backCell} rebuild {rebuildCell}"
  check "B2 script: mouse-only steps" ((script.splitOn "\n").all fun ln =>
    let w := (ln.trimAscii.toString.splitOn " ").head!
    w.isEmpty || w.startsWith "#" || ["wait", "move", "mouse", "menu", "resize", "shot", "quit"].contains w) ""
  check "B2 script: Blueprint ▸ Open Reader opens the reader (round 5 B8: the status item opens the web tab)"
    ((script.splitOn "menu Blueprint Open Reader").length > 1 && RunChrome.statusHit sc statusCell.1 == some .blueprint) s!"{statusCell}"
  check "B2 script: the cells hit what they should" (pc.actionAt ((rowOf pc "Chapter A").getD 0) (some 3) == some (.chapter 0) &&
    p2.actionAt ((rowOf p2 "▾ Theorem 1.1").getD 0) (some 1) == some (.fold (Blueprint.cardId 0)) &&
    (p2.actionAt ((rowOf p2 "▾ Lemma 1.2").getD 0) (some (usesCell.1 - scl.text.x))) == some (.gotoLabel "thm_a") &&
    p2.actionAt 0 (some 2) == some .back && pc.actionAt ((rowOf pc "[Rebuild]").getD 0) (some (rebuildCell.1 - scl.text.x)) == some .rebuild) ""
  -- 11. no new commands; the tab menu is Close only; breadcrumbs show the title
  let gMenu := g1.openContextMenu (scl.tabBar.x + 20) scl.tabBar.y
  check "B2 reader tab: no engine, infoview hidden, menu Close only" (g1.cur.readOnly && (layout g1).infoview.isEmpty &&
    (match gMenu.overlay with | some (.contextMenu m) => m.items.size ≤ 1 | _ => true)) ""

end B2Blueprint
