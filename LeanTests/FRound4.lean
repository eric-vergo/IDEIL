import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import Ideil.UI.EngineBridge
import Ideil.Project.Html

/-! The final fix round of round 4 (pass F, `docs/qa/BUGS.md` QA7-401..407), run from
`LeanTests/Gui.lean`'s `main`: `≡` menu picks in the palette MRU (401), the Blueprint Summary
card's spans (402), the modifier-letter fallback font (403), relative and `~` paths in the path
prompt (404), a Lean → Markdown → Lean switch keeps the engine's document (405), untitled tabs
get no engine (406), Rename Symbol on a keyword (407). docs/decisions/WP4-F-fixes.md. -/

namespace FRound4

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Project

abbrev Check := String → Bool → String → IO Unit

private def evs (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])
private def mouse (k : MouseKind) (c r : Nat) (b : MouseButton := .left) : Event :=
  .mouse { kind := k, button := b, col := c, row := r }
private def click (c r : Nat) (b : MouseButton := .left) : List Event := [mouse .press c r b, mouse .release c r b]
private def typeStr (t : String) : List Event := t.toList.map fun c => .key (.char c) {}
private def tdoc (p : String) (text : String := "def a : Nat := 1\n") : EditorDoc :=
  { doc := { path := p, existed := true, displayName := p }, buf := Buffer.ofString text }
private def has (s needle : String) : Bool := (s.splitOn needle).length > 1

def gui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 140) (rows := 40) : State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree := if root.toString.isEmpty then { cwd := "/" } else FileTree.ofRoot root "/",
                    prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

def tui (docs : Array EditorDoc) (root : System.FilePath := "") (cols := 120) (rows := 40) : State :=
  let s : State := { docs, cols, rows }
  let s := { s with tree := if root.toString.isEmpty then { cwd := "/" } else FileTree.ofRoot root "/" }
  ((s.withBar none none).withChrome none).ensureVisible

private def menu? (s : State) : Option ContextMenu :=
  match s.overlay with | some (.contextMenu m) => some m | _ => none
private def menuCell (s : State) (title : String) : Nat × Nat :=
  match menu? s with
  | some m =>
    match m.items.findIdx? (·.title == title) with
    | some i => (m.rect.x + 2, m.bodyY + i - m.scroll)
    | none => (0, 0)
  | none => (0, 0)
private def pick? (s : State) : Option QuickPickState :=
  match s.overlay with | some (.quickPick q) => some q | _ => none

/-- Open `≡ ▸ menu ▸ item` by mouse and press the item. -/
private def menuPick (s : State) (menu item : String) : State × Array Cmd :=
  let (m1, _) := evs s (click 6 0)
  let (m2, _) := evs m1 (click (menuCell m1 menu).1 (menuCell m1 menu).2)
  let c := menuCell m2 item
  evs m2 (click c.1 c.2)

def part1 (check : Check) : IO Unit := do
  -- QA7-401: `≡` picks are recorded in the palette's recently used list
  let g := gui #[tdoc "/w/ok.lean"] "/w"
  let (g1, c1) := menuPick g "View" "Toggle Sidebar"
  check "F QA7-401 GUI ≡ ▸ View ▸ Toggle Sidebar runs (the sidebar hides)" (!g1.prefs.sidebar) ""
  check "F QA7-401 …and is first in the recently used list" (g1.commandMru[0]? == some Command.toggleSidebar.key) s!"{g1.commandMru}"
  check "F QA7-401 …with no save job while the MRU is not persisted (tests)" (!c1.any (· matches .io (.saveCommandMru _))) ""
  let (g2, c2) := menuPick { g1 with mruOn := true } "View" "Toggle Sidebar"
  check "F QA7-401 persisted MRU: picked again, the list is unchanged and not saved again"
    (g2.commandMru == g1.commandMru && !c2.any (· matches .io (.saveCommandMru _))) ""
  let (g3, c3) := menuPick { g1 with mruOn := true } "View" "Toggle Infoview"
  check "F QA7-401 persisted MRU: a new pick is saved" (g3.commandMru.size == 2 && c3.any (· matches .io (.saveCommandMru _))) s!"{g3.commandMru}"
  let t := tui #[tdoc "/w/ok.lean"] "/w"
  let (t1, _) := menuPick t "View" "Toggle Sidebar"
  check "F QA7-401 TUI ≡ ▸ View ▸ Toggle Sidebar is recorded" (t1.commandMru[0]? == some Command.toggleSidebar.key) s!"{t1.commandMru}"
  let (t2, _) := menuPick t "View" "Command Palette…"
  check "F QA7-401 ≡ ▸ View ▸ Command Palette… is not (noMru)" (t2.commandMru.isEmpty && (pick? t2).isSome) s!"{t2.commandMru}"
  -- a context-menu row is a mouse shortcut for a key: not recorded (W3)
  let (k1, _) := evs t (click 20 5 .right)
  let rows := ((menu? k1).map fun m => m.items.toList.map (·.title)).getD []
  match rows.find? (fun r => r.startsWith "Select All" || r.startsWith "Copy" || r.startsWith "Paste") with
  | some r =>
    let (k2, _) := evs k1 (click (menuCell k1 r).1 (menuCell k1 r).2)
    check s!"F QA7-401 a context-menu row ({r}) is not recorded" (k2.commandMru.isEmpty) s!"{k2.commandMru}"
  | none => check "F QA7-401 the text context menu opened" false s!"{rows}"

  -- QA7-402: the Blueprint Summary card (the real snippet of /tmp/rok4's Blueprint-Summary page)
  let card := "<div class=\"bp_summary_card\">\n                    <span class=\"bp_summary_label\">Total entries</span><span class=\"bp_summary_value\">58</span><span class=\"bp_summary_status\">completed: 58; deps incomplete: 0; sorries: 0; no proof: 0</span></div>"
  check "F QA7-402 Html.parse: label, value and status are separate words"
    (Html.parse card == #[Html.HBlock.para #[.text "Total entries 58 completed: 58; deps incomplete: 0; sorries: 0; no proof: 0"]]) s!"{repr (Html.parse card)}"
  let grid := "<details class=\"bp_summary_section\" open=\"open\"><summary>Overview</summary><div class=\"bp_summary_grid\"><div class=\"bp_summary_card\"><span class=\"bp_summary_label\">Ready now</span><span class=\"bp_summary_value\">0</span><span class=\"bp_summary_status\">Entries with an actionable next formalization step.</span></div></div></details>"
  let txt := toString (repr (Html.parse grid))
  check "F QA7-402 …inside the section's details: `Ready now 0 Entries …`" (has txt "Ready now 0 Entries with") txt
  check "F QA7-402 plain adjacent spans still join (Verso's code tokens)"
    (Html.parse "<p><span>a</span><span>b</span> c</p>" == #[Html.HBlock.para #[.text "ab c"]]) ""

def part2 (check : Check) : IO Unit := do
  -- QA7-403: the fallback list (the C file is the table; read it as the script pins are)
  let src ← IO.FS.readFile "c/ideil_gui_glyphs.c"
  check "F QA7-403 the on-demand fonts include Courier New (U+1D00-1DBF)" (has src "\"/System/Library/Fonts/Supplemental/Courier New.ttf\"") ""
  let nFiles := ((src.splitOn "static const char *FILES[] = {")[1]!.splitOn "};")[0]!.splitOn ".tt" |>.length
  let nFiles := nFiles - 1 + (((src.splitOn "static const char *FILES[] = {")[1]!.splitOn "};")[0]!.splitOn ".otf" |>.length) - 1
  check "F QA7-403 room for every file but the second Arial Unicode (g_dyn[5], loop bound 5)"
    (has src "static Font g_dyn[5];" && has src "g_ndyn < 5" && nFiles == 6) s!"{nFiles} files"
  let font ← IO.FS.readFile "c/ideil_gui_font.c"
  check "F QA7-403 the fixed ranges keep U+2070-209F and the math alphanumerics"
    (has font "{0x2070, 0x209f}" && has font "{0x1d400, 0x1d7ff}") ""

  -- QA7-404: relative and `~` paths typed in the path prompt
  check "F QA7-404 resolveTypedDir: `../sB/` under the listed folder, `~/x/` under HOME, absolute kept"
    (State.resolveTypedDir "/tmp/q/sA" "/Users/h" "../sB/" == some "/tmp/q/sB" &&
     State.resolveTypedDir "/tmp/q/sA" "/Users/h" "sub/" == some "/tmp/q/sA/sub" &&
     State.resolveTypedDir "/tmp/q/sA" "/Users/h" "~/x/" == some "/Users/h/x" &&
     State.resolveTypedDir "/tmp/q/sA" "/Users/h" "~/" == some "/Users/h" &&
     State.resolveTypedDir "/tmp/q/sA" "" "~/x/" == none &&
     State.resolveTypedDir "/tmp/q/sA" "/Users/h" "" == none &&
     State.resolveTypedDir "/tmp/q/sA" "/Users/h" "/a/../b/" == some "/b") ""
  for (name, s0) in [("TUI", tui #[tdoc "/tmp/q/sA/a.lean"] "/tmp/q/sA"), ("GUI", gui #[tdoc "/tmp/q/sA/a.lean"] "/tmp/q/sA")] do
    let (p0, _) := s0.pathPrompt .folder (some "/tmp/q/sA")
    let (p1, c1) := evs p0 (typeStr "../sB/")
    let q := (pick? p1).getD default
    check s!"F QA7-404 {name}: typing `../sB/` lists /tmp/q/sB and the query becomes its absolute path"
      (q.pathDir? == some "/tmp/q/sB" && q.query == "/tmp/q/sB/" && c1.any (· matches .io (.listDir _))) s!"{q.pathDir?} {q.query}"
    let (p2, c2) := evs p1 [.key .enter {}]
    check s!"F QA7-404 {name}: Enter opens /tmp/q/sB (its `[Open this folder]` row), not sA"
      (p2.overlay.isNone && (p2.tree.root == "/tmp/q/sB" || c2.any (· matches .io (.checkPath _ _)))) s!"{p2.tree.root} {p2.message}"
    let (h1, _) := evs { p0 with homeDir := "/Users/h" } (typeStr "~/Proj/")
    check s!"F QA7-404 {name}: `~/Proj/` → /Users/h/Proj" ((pick? h1).map (·.pathDir?) == some (some ("/Users/h/Proj" : System.FilePath))) ""
    let (a1, _) := evs p0 (typeStr "/tmp/q/sB/")
    check s!"F QA7-404 {name}: a typed absolute path as before" (((pick? a1).map fun q => (q.pathDir?, q.query)) == some (some ("/tmp/q/sB" : System.FilePath), "/tmp/q/sB/")) ""

def part3 (check : Check) : IO Unit := do
  -- QA7-405: the switch predicate and the shutdown predicate
  let root : Option System.FilePath := some "/m"
  check "F QA7-405 switchKeepsDoc: back to the engine's own document (same kind, same workspace)"
    (EngineBridge.switchKeepsDoc (some (.supervised, root)) (some "/m/QaDocs.lean") .supervised root "/m/QaDocs.lean") ""
  check "F QA7-405 …another document, kind or workspace, or no engine: openDoc / a new engine as before"
    (!EngineBridge.switchKeepsDoc (some (.supervised, root)) (some "/m/QaDocs.lean") .supervised root "/m/Other.lean" &&
     !EngineBridge.switchKeepsDoc (some (.embedded, root)) (some "/m/QaDocs.lean") .supervised root "/m/QaDocs.lean" &&
     !EngineBridge.switchKeepsDoc (some (.supervised, some "/n")) (some "/m/QaDocs.lean") .supervised root "/m/QaDocs.lean" &&
     !EngineBridge.switchKeepsDoc none none .supervised root "/m/QaDocs.lean") ""
  let md : EditorDoc := (tdoc "/m/QaSoak.md" "# x\n").withLang
  let t := tui #[tdoc "/m/QaDocs.lean", md]
  let (t1, _) := t.switchTab 1
  check "F QA7-405 on the Markdown tab: no engine for it, but the open Lean tab keeps the engine (no shutdown)"
    (EngineBridge.noEngineFor t1 && EngineBridge.anyEngineTab t1) ""
  check "F QA7-405 only Markdown tabs: shut down as F-1 (QA7-116)" (!EngineBridge.anyEngineTab (tui #[md])) ""

  -- QA7-406: the split placeholder (and every untitled tab) has no engine until saved
  let s := gui #[tdoc "/w/A.lean", tdoc "/w/B.lean"] "/w"
  let (sp, _) := s.splitEditor
  check "F QA7-406 the split's focused group is the untitled placeholder" (sp.cur.isUntitled && sp.cur.untitled) sp.doc.path.toString
  check "F QA7-406 …no engine for it (no project lookup in the cwd)" (EngineBridge.noEngineFor sp) ""
  check "F QA7-406 …the other group's Lean tabs keep the engine" (EngineBridge.anyEngineTab sp) ""
  let (sn, _) := RunDisk.newFile (tui #[{}])
  check "F QA7-406 New File and the Close Tab placeholder only: no tab needs an engine"
    (EngineBridge.noEngineFor sn && !EngineBridge.anyEngineTab sn && !EngineBridge.anyEngineTab (tui #[{}])) ""
  let (sa, _) := RunDisk.saveUntitled { sn with pickAccepted? := some "/w/New.lean" }
  check "F QA7-406 Save As names it: the engine attaches (`.docSwitched`)" (!EngineBridge.noEngineFor sa && EngineBridge.anyEngineTab sa) sa.doc.path.toString

  -- QA7-407: Rename Symbol on a keyword
  let okText := "theorem t (p q : Prop) (hp : p) (hq : q) : p ∧ q := by\n  constructor\n  · exact hp\n  · exact hq\n\ndef double (n : Nat) : Nat := 2 * n\n"
  let r := { tui #[tdoc "/w/ok.lean" okText] "/w" with engineLabel := "embedded ✓" }
  let (r1, _) := Command.rename.run r
  check "F QA7-407 on `theorem`: `Nothing to rename here`, no prompt" (r1.message == "Nothing to rename here" && r1.overlay.isNone && r1.navReq?.isNone) r1.message
  let (r2, _) := Command.rename.run (r.setBuf (r.buf.setCursor ⟨5, 1⟩))
  check "F QA7-407 on `def` too" (r2.message == "Nothing to rename here") r2.message
  let (r3, _) := Command.rename.run (r.setBuf (r.buf.setCursor ⟨5, 30⟩))
  check "F QA7-407 on a number (`2`)" (r3.message == "Nothing to rename here") r3.message
  let (r4, _) := Command.rename.run (r.setBuf (r.buf.setCursor ⟨0, 8⟩))
  check "F QA7-407 on `t`: the prompt as before" (((pick? r4).map (·.query)) == some "t") s!"{r4.message}"
  let (r5, _) := Command.rename.run (r.setBuf (r.buf.setCursor ⟨5, 5⟩))
  check "F QA7-407 on `double`: the prompt" (((pick? r5).map (·.query)) == some "double") s!"{r5.message}"

/-- `tests/gui/input_picks_mouse.txt`: the press on `t` before Rename Symbol, then `[Rename]`. -/
def part4 (check : Check) : IO Unit := do
  let script ← IO.FS.readFile "tests/gui/input_picks_mouse.txt"
  let hasL (l : String) : Bool := (script.splitOn "\n").any (·.trimAscii.toString == l)
  let okText ← IO.FS.readFile "tests/fixtures/ok.lean"
  let g := gui #[tdoc "/w/ok.lean" okText] "/w"
  let scr := render g g.cols g.rows
  let some row := (List.range g.rows).find? (fun r => has (scr.rowText r) "theorem t (p")
    | check "F QA7-407 script: `theorem t` on screen" false ""
  let line := scr.rowText row
  let col := ((line.splitOn "theorem t (p")[0]!).length + 8
  let ls := (script.splitOn "\n").map (·.trimAscii.toString)
  let iPress := ls.findIdx? (· == s!"mouse press {col} {row}")
  let iMenu := ls.findIdx? (· == "menu Lean Rename Symbol")
  check "F QA7-407 script: the press on `t` is pinned, before Rename Symbol"
    (hasL s!"mouse release {col} {row}" && match iPress, iMenu with | some a, some b => a < b | _, _ => false)
    s!"expected `mouse press {col} {row}` before `menu Lean Rename Symbol`"
  let (g1, _) := evs g (click col row)
  check "F QA7-407 script: the press puts the cursor on `t`" (g1.buf.cur == ⟨0, 8⟩) s!"{repr g1.buf.cur}"
  let (r1, _) := Command.rename.run g1
  check "F QA7-407 script: Rename Symbol asks for `t`'s new name" (((pick? r1).map (·.query)) == some "t") r1.message

def run (check : Check) : IO Unit := do
  part1 check
  part2 check
  part3 check
  part4 check

end FRound4
