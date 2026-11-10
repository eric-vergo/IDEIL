import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script

/-! WP5-T1 gap-filling checks (the feature matrix `docs/FEATURES.md`), run from
`LeanTests/Gui.lean`'s `main`. Part 1 (registry-wide): every macOS menu-bar entry's id
round-trips to its command (mouse choice and key-equivalent choice), every row of the terminal's
`≡` menu runs its entry's command, every `Ctrl-K` chord dispatches through `lookupChord`. The
later parts pin behaviour the round-5 chrome and blueprint packages leave alone (state and text,
never chrome cells or colours): see the section comments. -/

namespace T1Coverage

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

def foci : List Focus := [.editor, .sidebar, .infoview, .panel]

/-- Part 1: the registry (menus, chords). -/
def part1 (check : Check) : IO Unit := do
  -- 1a. the menu bar: a mouse choice is `AppMsg.command c`; a key-equivalent choice is the key that
  -- `KeyMap.lookup` maps back to `c` (or the command again when it has no single key)
  let bad := Menu.flat.zipIdx.filterMap fun (e, i) =>
    match e.cmd with
    | none => if Menu.commandOf i == none then none else some e.title
    | some c =>
      let mouseOk := Menu.commandOf i == some c && Menu.eventOf i == some (.app (.command c))
      let keyOk := match Menu.eventOf (i + Menu.keyFlag) with
        | some (.app (.command c')) => c' == c && (KeyMap.guiBindingFor c).isNone
        | some (.key k m) => foci.any fun f => KeyMap.lookup f (.key k m) == some c
        | _ => false
      if mouseOk && keyOk then none else some e.title
  check "T1 menus: every menu-bar entry's id round-trips to its command (mouse and key equivalent)"
    bad.isEmpty s!"{bad}"
  check "T1 menus: ids past the bar and separators run nothing"
    (Menu.commandOf Menu.flat.size == none && Menu.eventOf (Menu.flat.size + 3) == none &&
     (Menu.flat.zipIdx.all fun (e, i) => !e.title.isEmpty || Menu.eventOf i == none)) ""
  -- 1b. the terminal's ≡ menu: each row runs its tree entry's command, GUI-only ones left out
  let tuiBad := MenuTree.names.toList.filter fun n =>
    let want := (MenuTree.entries n).filterMap fun d =>
      d.cmd.bind fun c => if c.guiOnly then none else some (MenuAction.command c)
    (MenuTree.items false n).map (·.action) != want
  check "T1 ≡ menu (TUI): every row runs its entry's command, GUI-only ones left out" tuiBad.isEmpty s!"{tuiBad}"
  let guiBad := MenuTree.names.toList.filter fun n =>
    let want := (MenuTree.guiEntries n).filterMap fun d => d.cmd.map MenuAction.command
    (MenuTree.items true n).map (·.action) != want
  check "T1 ≡ menu (GUI): every row runs its entry's command, terminal-only ones left out" guiBad.isEmpty s!"{guiBad}"
  -- 1c. the chords
  let chordBad := KeyMap.chords.filter fun b =>
    !(foci.all fun f => !b.scope.allows f || KeyMap.lookupChord f (.key b.key b.mods) == some b.cmd)
  check "T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope" chordBad.isEmpty
    s!"{chordBad.map (·.label)}"
  let s0 : State := { docs := #[{ buf := Buffer.ofString "def a := 1\n", doc := { path := "/t1/a.lean" } }], cols := 100, rows := 30 }
  let (s1, _) := update s0 (.key (.ctrl 'k') {})
  let (s2, _) := update s1 (.key (.ctrl 'p') {})
  let (s3, _) := update (update s2 (.key (.ctrl 'k') {})).1 (.key (.ctrl 'p') {})
  check "T1 keys: Ctrl-K Ctrl-P through the reducer pins the infoview, again unpins"
    (s0.infoState.pinned.isNone && s2.infoState.pinned.isSome && s3.infoState.pinned.isNone) s!"{s2.message}"

def tdoc (p : String) (text : String := "a\nb\nc\nd") : EditorDoc :=
  { doc := { path := p }, buf := Buffer.ofString text }

def opens (cs : Array Cmd) : Array String :=
  cs.filterMap fun | .openFile p _ _ => some p.toString | _ => none

def cmd (s : State) (c : Command) : State × Array Cmd := update s (.app (.command c))

/-- Part 2: session and split restore. A split editor's tabs are saved from both groups (the
focused group first, the blank tab of a fresh group left out), the split width with them, and a
restore opens them all (as one group) with the width; the panel's tab and visibility come back. -/
def part2 (check : Check) : IO Unit := do
  let root := "/w/t1"
  let base : State := { State.ofDoc {} 140 40 with tree := FileTree.ofRoot root root }
  let s0 := { base with docs := #[tdoc s!"{root}/A.lean", tdoc s!"{root}/B.lean", tdoc s!"{root}/C.lean"], active := 1 }
  -- split: B moves to the right group (focused there), A and C stay left
  let (s1, _) := cmd s0 .splitEditor
  let (s2, _) := cmd s1 .focusGroup1
  let s2 := { s2 with active := 1 }
  let (s3, _) := cmd s2 .moveTabToOther
  check "T1 split: Move Tab to Other Group puts B alone in the right group, focused"
    (s3.isSplit && s3.docs.map (·.doc.path.toString) == #[s!"{root}/B.lean"] &&
     (s3.allDocs.map (·.doc.path.toString)).size == 3) s!"{s3.allDocs.map (·.doc.path.toString)}"
  let s4 := { s3 with prefs := { s3.prefs with splitWidth := 47 } }
  let o := Session.ofState s4
  check "T1 session of a split: both groups' tabs, the focused group first, its tab active, the width"
    ((o.map (·.tabs.map (·.path))) == some #[s!"{root}/B.lean", s!"{root}/A.lean", s!"{root}/C.lean"] &&
     (o.map (·.active)) == some 0 && (o.map (·.splitWidth)) == some 47) s!"{repr o}"
  -- a fresh split's blank tab is not saved
  let o1 := Session.ofState s1
  check "T1 session of a fresh split: the blank right-group tab is left out"
    ((o1.map (·.tabs.size)) == some 3) s!"{repr (o1.map (·.tabs.map (·.path)))}"
  -- through the file text and back, then restored into a fresh window
  let back := o.bind fun x => Session.ofText x.toText
  check "T1 session text: a split session round-trips (splitWidth line kept)"
    (back == o && (o.map fun x => (x.toText.splitOn "splitWidth = 47").length == 2) == some true) ""
  match back with
  | none => check "T1 session restore" false "no session"
  | some sess =>
    let fresh := { base with docs := #[tdoc s!"{root}/A.lean"] }
    let (r, rc) := fresh.applySession sess (keepActive := false)
    check "T1 session restore: the other tabs open, the saved active one last, the split width back"
      (opens rc == #[s!"{root}/C.lean", s!"{root}/B.lean"] && r.prefs.splitWidth == 47) s!"{opens rc}"
  -- the panel: tab and visibility round trip
  let sp := { s0 with build := { s0.build with visible := true }, panel := { s0.panel with tab := .problems } }
  let op := Session.ofState sp
  let (rp, _) := base.applySession ((op.bind fun x => Session.ofText x.toText).getD { root }) (keepActive := false)
  check "T1 session: the panel's tab (Problems) and visibility come back"
    (rp.build.visible && rp.panel.tab == .problems && (op.map (·.panelTab)) == some "problems") s!"{repr (op.map (·.panelTab))}"

-- the parts, in order (each later part appends one line here)
def run (check : Check) : IO Unit := do
  part1 check
  part2 check

end T1Coverage
