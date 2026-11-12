/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Render
import Ideil.Project.Setup
import LeanTests.Support

/-!
# QA fixes: third pass of the third round

Regression checks for the fixes of the third QA pass of the third round, run from
`LeanTests/Gui.lean`'s `main` on pure state and the stub backend.

## References

* `docs/decisions/WP3-F3-fixes.md`
-/

namespace F3Fixes

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs)

private def docAt (path text : String) (existed : Bool := true) : EditorDoc :=
  { buf := Buffer.ofString text, doc := { path := path, existed } }

private def decl (name kind : String) (line : Nat) (ty : String) : UIAuditDecl :=
  { name, kind, line, typeText := ty, hasSorry := false, axioms := #["propext"] }

private def chal : Array UIAuditDecl := #[decl "double" "definition" 2 "Nat → Nat",
  decl "double_eq" "theorem" 4 "∀ (n : Nat), double n = 2 * n"]

private def errDiag : Diag :=
  { start := ⟨5, 0⟩, stop := ⟨5, 3⟩, severity := .error, message := "unknown module prefix" }

/-- Two tabs (Challenge active), the embedded engine. -/
def pairState (chalBusy : Bool := false) : State :=
  let ch := docAt "/p/Challenge.lean" "def double (n : Nat) : Nat := n + n\n"
  let sl := docAt "/p/Solution.lean" "import P\ndef double (n : Nat) : Nat := n + n\n"
  let ch := if chalBusy then { ch with progressLine := some 0 } else ch
  { (State.ofDoc ch 120 40) with docs := #[ch, sl], active := 0, engineLabel := "supervised ✓" }

/-- Answer the pending audit request of the active tab. -/
def answer (s : State) (ds : Array UIAuditDecl) (ready : Bool := true)
  (diags? : Option (Array Diag) := none) : State :=
  s.applyEngineUpdate
    { path := some s.doc.path, audit := some (s.navReqId, ds), auditReady := some ready,
                        diagnostics := diags? }

/-- The checks of the Comparator audit: the incomplete reasons, when it is asked, and the no-pair
messages. -/
def auditTests (check : Check) : IO Unit := do
  let e (ds : Array UIAuditDecl) (ready := true) (errors := 0) : AuditCacheEntry :=
    { path := "", version := 0, decls := ds, ready, errors }
  -- every reason of `Comparator.incomplete?`
  check "QA6-301: Challenge not elaborated is incomplete"
    (Comparator.incomplete? (e #[] false) (e chal) ==
      some "engine answered nothing for Challenge.lean (still elaborating?)") ""
  check "QA6-301: empty Challenge is incomplete"
    (Comparator.incomplete? (e #[]) (e chal) == some "Challenge.lean has no declarations") ""
  check "QA6-301: Solution not elaborated is incomplete"
    (Comparator.incomplete? (e chal) (e #[] false) ==
      some "engine answered nothing for Solution.lean (still elaborating?)") ""
  check "QA6-301: Solution with errors is incomplete"
    (Comparator.incomplete? (e chal) (e chal (errors := 2)) == some "Solution.lean has errors: 2")
      ""
  check "QA6-301: complete answers compare" (Comparator.incomplete? (e chal) (e chal) == none) ""
  -- the flow: Challenge opened first and still elaborating, audited at once
  let s0 := pairState (chalBusy := true)
  let (s1, _) := Command.comparatorAudit.run s0
  let (s2, _) := s1.update (.tick 10)
  check "QA6-301: the audit waits while the Challenge elaborates"
    (s2.navReq?.isNone && s2.message == "Comparator: waiting for Challenge.lean to elaborate…" &&
      s2.comparator?.isSome) s2.message
  -- elaboration done: it asks; an answer without a finished elaboration is asked again
  let s3 := s2.modifyDoc fun d => { d with progressLine := none }
  let (s4, _) := s3.update (.tick 20)
  check "QA6-301: asks once idle" ((s4.navReq?.map (·.kind)) == some .audit) ""
  let (s5, _) := (answer s4 #[] (ready := false)).update (.tick 30)
  let (s6, _) := s5.update (.tick 40)
  check "QA6-301: an unready answer is asked again"
    ((s6.navReq?.map (·.kind)) == some .audit && s6.navReqId != s4.navReqId &&
      s6.auditCache.isEmpty) s6.message
  -- still nothing after the 60 s cap: the verdict says so, no ✓ and no diff tab
  let (s7, _) := (answer s6 #[] (ready := false)).update (.tick (40 + Comparator.waitCapMs + 1))
  let (s8, _) := s7.update (.tick (Comparator.waitCapMs + 100))
  let s9 := answer s8 chal
  let (s10, _) := s9.update (.tick (Comparator.waitCapMs + 200))
  let (s11, _) := s10.update (.tick (Comparator.waitCapMs + 300))
  check "QA6-301: never a ✓ for an engine that answered nothing"
    (s11.comparator?.isNone &&
     s11.message ==
       "✗ Audit incomplete: engine answered nothing for Challenge.lean (still elaborating?)" &&
     !s11.cur.kind.isDiff && s11.panel.tab == .audit && s11.panel.auditRows.size == 1) s11.message
  -- an elaborated but empty Challenge
  let run (s : State) (ca sa : Array UIAuditDecl) (sdiags : Array Diag := #[]) : State := Id.run do
    let (s, _) := Command.comparatorAudit.run s
    let (s, _) := s.update (.tick 1)
    let (s, _) := (answer s ca).update (.tick 2)
    let (s, _) := s.update (.tick 3)
    let (s, _) := (answer s sa (diags? := some sdiags)).update (.tick 4)
    let (s, _) := s.update (.tick 5)
    return s
  let se := run (pairState) #[] chal
  check "QA6-301: empty Challenge → Audit incomplete"
    (se.message == "✗ Audit incomplete: Challenge.lean has no declarations" && !se.cur.kind.isDiff)
      se.message
  let sr := run (pairState) chal chal #[errDiag, errDiag]
  check "QA6-301: Solution with errors → Audit incomplete"
    (sr.message == "✗ Audit incomplete: Solution.lean has errors: 2" && !sr.cur.kind.isDiff)
      sr.message
  let sk := run (pairState) chal chal
  check "QA6-301: complete answers still give the ✓ and the diff"
    (sk.message.startsWith "✓ Solution matches: 2 declarations" && sk.cur.kind.isDiff) sk.message
  -- the Challenge is missing (scan) / opened but not on disk
  let sol := docAt "/w/C/Solution.lean" "theorem t : True := trivial\n"
  let sp0 := { (State.ofDoc sol 120 40) with engineLabel := "supervised ✓" }
  let sp := { sp0 with tree := FileTree.ofRoot "/w" "/w", scan := some #["C/Solution.lean"] }
  let (sp1, cp1) := Command.comparatorAudit.run sp
  -- `checkDisk` first
  check "QA6-303: no Challenge.lean in the scan → no-pair message"
    (sp1.message == "Comparator: no Challenge.lean next to Solution.lean" && sp1.comparator?.isNone
      && (cp1.filter (· != .checkDisk true)).isEmpty) sp1.message
  let sq := { (State.ofDoc sol 120 40) with engineLabel := "supervised ✓" }
  let (sq1, _) := Command.comparatorAudit.run sq
  -- the active Solution is asked first; then the Challenge is opened
  let (sq1, _) := sq1.update (.tick 1)
  let (sq1, _) := (answer sq1 chal).update (.tick 2)
  let (sq2, cq2) := sq1.update (.tick 3)
  let opened := cq2.any fun c =>
    match c with | .openFile p .. => p.toString == "/w/C/Challenge.lean" | _ => false
  -- the shell opens the missing file as an empty, never-saved tab
  let sq3 := sq2.openDoc (docAt "/w/C/Challenge.lean" "" (existed := false))
  let (sq4, _) := sq3.update (.tick 2)
  check "QA6-303: a pair file that is not on disk → no-pair message, its tab closed"
    (opened && sq4.message == "Comparator: no Challenge.lean next to Solution.lean" &&
      sq4.comparator?.isNone &&
     sq4.docs.size == 1 && !sq4.cur.kind.isDiff) s!"{sq4.message} {sq4.docs.size}"

/-- The checks of the Lake manifest's package directories. -/
def setupTests (check : Check) : IO Unit := do
  let m := "{\"version\": \"1.3.0\", \"packagesDir\": \".lake/packages\", \"packages\": [" ++
    "{\"type\": \"git\", \"name\": \"mathlib\", \"subDir\": null}," ++
    "{\"type\": \"git\", \"name\": \"sub\", \"subDir\": \"lib\"}," ++
    "{\"type\": \"path\", \"name\": \"loc\", \"dir\": \"../loc\"}]}"
  let ds := Ideil.Project.manifestPackageDirs "/r" m
  check "QA6-302: manifest package dirs"
    (ds.map (·.toString) == #["/r/.lake/packages/mathlib", "/r/.lake/packages/sub/lib",
      "/r/../loc"]) s!"{ds}"
  check "QA6-302: bad manifest → none" (Ideil.Project.manifestPackageDirs "/r" "nope").isEmpty ""
  check "QA6-302: appendNew keeps order, drops duplicates"
    ((Ideil.Project.appendNew #["/a", "/b"] #["/b", "/c"]).map (·.toString) == #["/a", "/b", "/c"])
      ""

private def queryOf (s : State) : String :=
  match s.overlay with
  | some (.quickPick q) => q.query
  | _ => "<closed>"

private def keys (s : State) (ks : List Key) : State :=
  ks.foldl (fun s k => (s.updateKey k).1) s

/-- The checks of paste and abbreviations in the Find in Files box and the palette. -/
def inputTests (check : Check) : IO Unit := do
  let g0 : State :=
    { (State.ofDoc { buf := Buffer.ofString "def a := 1" } 140 40) with isGui := true }
  let (f0, _) := Command.findInFiles.run g0
  -- Cmd-V (the GUI sends Ctrl-V with `cmd`) asks for the clipboard; the paste lands in the box
  let (_, cv) := update f0 (.key (.ctrl 'v') { ctrl := true, cmd := true })
  let (f1, _) := update f0 (.key (.paste "ℝ") {})
  check "QA6-304: Cmd-V in Find in Files asks for the clipboard" (cv.contains .requestPaste)
    s!"{repr cv}"
  check "QA6-304: the paste goes into the box" (queryOf f1 == "ℝ") (queryOf f1)
  -- Edit ▸ Paste from the menu bar keeps the box open and pastes into it
  let (fm, cm) := update f0 (.app (.command .paste))
  check "QA6-304: menu Paste with the box open" (cm.contains .requestPaste && queryOf fm == "")
    s!"{repr cm} {queryOf fm}"
  -- the palette too
  let (p0, _) := Command.palette.run g0
  let (_, cp) := update p0 (.key (.ctrl 'v') { ctrl := true, cmd := true })
  check "QA6-304: Cmd-V in the palette" (cp.contains .requestPaste) s!"{repr cp}"
  -- abbreviations: `\R` + Space / Tab, eager `\alpha`, Backspace, Esc, Enter searches
  let qs (ks : List Key) := queryOf (keys f0 ks)
  check "QA6-304: \\R Space → ℝ and the space" (qs [.char '\\', .char 'R', .char ' '] == "ℝ ")
    (qs [.char '\\', .char 'R', .char ' '])
  check "QA6-304: \\R Tab → ℝ" (qs [.char '\\', .char 'R', .tab] == "ℝ")
    (qs [.char '\\', .char 'R', .tab])
  check "QA6-304: x\\alpha → xα (eager)"
    (qs [.char 'x', .char '\\', .char 'a', .char 'l', .char 'p', .char 'h', .char 'a'] == "xα")
    (qs [.char 'x', .char '\\', .char 'a', .char 'l', .char 'p', .char 'h', .char 'a'])
  check "QA6-304: Backspace in a pending abbreviation"
    (qs [.char '\\', .char 'R', .backspace, .char 'N', .char ' '] == "ℕ ")
    (qs [.char '\\', .char 'R', .backspace, .char 'N', .char ' '])
  let fe := keys f0 [.char '\\', .char 'R', .esc]
  check "QA6-304: Esc drops the pending \\ and keeps the box" (queryOf fe == "\\R") (queryOf fe)
  let fe2 := keys fe [.char ' ']
  check "QA6-304: after Esc the text stays literal" (queryOf fe2 == "\\R ") (queryOf fe2)
  let (fx, cx) := (keys f0 [.char '\\', .char 'R']).updateKey .enter
  check "QA6-304: \\R Enter searches for ℝ" (fx.overlay.isNone && fx.panel.search.query == "ℝ")
    s!"{fx.panel.search.query} {repr cx}"
  let off := keys { f0 with abbrevEnabled := false } [.char '\\', .char 'R', .char ' ']
  check "QA6-304: abbreviations off → literal" (queryOf off == "\\R ") (queryOf off)
  -- the GUI loop: the stub clipboard reaches the box through `requestPaste`
  let rec_ ← Stub.new 140 40
  let b := Stub.backend rec_
  let some sh ← step b {} { st := f0 } | check "QA6-304 stub step" false ""; return
  rec_.clipRef.set (some "∑ x")
  rec_.keys.set #[.ctrl 'v']
  let some sh ← step b {} sh | check "QA6-304 stub paste step" false ""; return
  check "QA6-304: GUI loop: Ctrl-V pastes the clipboard into Find in Files" (queryOf sh.st == "∑ x")
    (queryOf sh.st)

/-- The checks of the status bar's fix part, the commit summary, the git status jobs, change
navigation, diff breadcrumbs and truncation rows. -/
def p3Tests (check : Check) : IO Unit := do
  -- at the default 140-column GUI window with the chrome status items the `1 fix`
  -- part stays (Spaces / UTF-8 / LF / `{} lean4` go first)
  let ca : UICodeAction :=
    { title := "Try this: exact Nat.add_comm a b", kind? := some "quickfix", isPreferred := true,
                             unavailable? := none, edits := #[] }
  let d0 := docAt "/r/RokickiConstant/QaActions.lean"
    "import Mathlib\n\ntheorem t (a b : ℕ) : a + b = b + a := by\n  exact?\n"
  let d0 := { d0 with buf := d0.buf.setCursor ⟨3, 2⟩, codeActions := some (3, 0, #[ca]) }
  let g : State := { (State.ofDoc d0 140 40) with isGui := true }
  let g :=
    { g with engineLabel := "supervised ✓ (pid 60204) rss=5482M", kernelLabel := "kernel: cpp" }
  let g := { g with checkLabel := "check: -" }
  let g :=
    { g with prefs := { g.prefs with chrome := { g.prefs.chrome with statusItems := true } } }
  let st := statusText g
  check "QA6-305: `1 fix (Cmd-.)` kept in a 140-column chrome status bar"
    ((st.splitOn "1 fix (Cmd-.)").length > 1 && st.length ≤ 140) st
  -- the commit summary
  check "QA6-306: commit summary" (State.commitSummary "[main c170035] qa9 commit from IDEiL" ==
    "c170035 qa9 commit from IDEiL" &&
    State.commitSummary "[main (root-commit) 1a2b3c4] first" == "1a2b3c4 first" &&
      State.commitSummary "nothing" == "nothing") ""
  let gs : State :=
    { (State.ofDoc (docAt "/r/a.lean" "x") 100 30) with tree := FileTree.ofRoot "/r" "/r" }
  let gs := { gs with git := { enabled := true, want := false } }
  let (gc, _) := update gs
    (.app (.gitDone "commit" 0 "[main c170035] qa9 commit from IDEiL\n 1 file changed\n"))
  check "QA6-306: `Committed: <sha> <subject>`"
    (gc.message == "Committed: c170035 qa9 commit from IDEiL") gc.message
  -- a terminal command finishing (pty busy → idle) and a tab switch ask for a status
  let statusJobs (cs : Array Cmd) := cs.filter fun | .io (.gitStatus ..) => true | _ => false
  let (_, cb) := update gs (.app (.ptyBusy 0 false))
  let (_, cb2) := update gs (.app (.ptyBusy 0 true))
  check "QA6-307: pty idle asks for a git status"
    ((statusJobs cb).size == 1 && (statusJobs cb2).isEmpty) s!"{repr cb}"
  let gt := { gs with docs := gs.docs.push (docAt "/r/b.lean" "y") }
  let (_, ct) := gt.switchTab 1 |> fun (s, c) => let (s', c') := s.gitKick (.tick 0)
                                                  c; (s', c ++ c')
  check "QA6-307: a tab switch asks for a git status" ((statusJobs ct).size == 1) s!"{repr ct}"
  -- F8 / Shift-F8 in a diff tab; `N changes` in the status
  let left := (List.range 30).toArray.map (s!"l{·}")
  let right := (left.set! 5 "changed5").set! 20 "changed20"
  let dd := DiffData.make "HEAD" "a.lean" left right
  let (sd, _) := gs.openDiffDoc dd (State.diffDocPath "/r/a.lean" "HEAD") "a.lean ⇄ HEAD"
  check "QA6-308: change starts" (dd.changeStarts.size == 2) s!"{dd.changeStarts}"
  let (s1, _) := sd.updateKey (.fn 8)
  let (s2, _) := s1.updateKey (.fn 8)
  let (s3, _) := s2.updateKey (.fn 8)
  let (s4, _) := s3.keyEvent (.fn 8) { shift := true }
  let r0 := dd.changeStarts[0]!
  let r1 := dd.changeStarts[1]!
  check "QA6-308: F8 goes to the next change, wraps; Shift-F8 back"
    (s1.buf.cur.line == r0 && s1.message == "Change 1/2" && s2.buf.cur.line == r1 && s2.message ==
      "Change 2/2" &&
     s3.buf.cur.line == r0 && s4.buf.cur.line == r1)
       s!"{s1.buf.cur.line} {s2.buf.cur.line} {s3.buf.cur.line} {s4.buf.cur.line} {s1.message}"
  check "QA6-308: `2 changes` in the status" (((statusText sd).splitOn "2 changes").length > 1)
    (statusText sd)
  -- a diff tab's breadcrumbs are its title
  let crumbs := (Chrome.breadcrumbParts sd).map (·.1)
  check "QA6-309: diff tab breadcrumb" (crumbs == #["a.lean ⇄ HEAD"]) s!"{crumbs}"
  let (sc, _) := gs.compareDiff "/r/a.lean" #["z"] "B2.lean" "/private/tmp/qa9/gr/B2.lean"
  check "QA6-309: compare breadcrumb" ((Chrome.breadcrumbParts sc).map (·.1) ==
    #["a.lean ⇄ B2.lean"])
    s!"{(Chrome.breadcrumbParts sc).map (·.1)}"
  -- a capped search ends with a truncation row
  let hits := (List.range 3).toArray.map fun i =>
    ({ path := "/r/a.lean", pos := ⟨i, 0⟩, len := 1, text := "e" } : SearchHit)
  let sst : SearchState := { query := "e", hits, truncated := true, root := "/r" }
  let ss := { gs with panel := { gs.panel with tab := .search, search := sst } }
  let ss := { ss with build := { ss.build with visible := true } }
  let scr := render ss 100 30
  let rows := (List.range 30).map scr.rowText
  check "QA6-310: truncation row and label"
    (rows.any (fun t => (t.splitOn "… 3+ matches, search truncated").length > 1) &&
    rows.any fun t => (t.splitOn "Search (3+)").length > 1) s!"{rows}"
  check "QA6-310: the row is reachable" (ss.panelListSize == 4) ""

/-- The regression checks of the third QA pass of the third round. -/
def run (check : Check) : IO Unit := do
  auditTests check
  setupTests check
  inputTests check
  p3Tests check

end F3Fixes
