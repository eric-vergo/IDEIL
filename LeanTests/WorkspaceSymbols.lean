/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.WorkspaceSymbols
import Ideil.UI.EngineBridge
import Ideil.UI.Update
import LeanTests.FindReferences
import Ideil.UI.MenuTree
import Ideil.UI.Panel

/-!
# Go to Symbol in Workspace

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/search-and-symbols.md`), on the
small workspace `FindReferences.writeWorkspace` writes (package `W` with `W.foo`, package `P` with
`P.bar`, the unbuilt `W/D.lean`), its `.ilean` files written by Lean's own `ToJson`.

1. The reader: the `decls` object read straight from the bytes equals Lean's parser's answer; a
   private name as the user wrote it; an escaped name; a file of another format version skipped; a
   file that does not start with its declarations read through Lean's parser.
2. The index: its modules, declarations and unbuilt modules; the query as Lean's server answers
   it (nothing for the empty query, the best score first); an open document's outline in place of
   its file's declarations; a refresh reads only the `.ilean` file that changed.
3. The reducer: the command opens quick open with `#` and asks at once; typing asks again; an
   answer becomes the rows (name, relative path) sorted as VS Code sorts them, with the
   missing-modules row under them; Enter opens the declaration at its name (the UTF-16 column
   converted with the line's text, from the open tab or from the disk); Esc closes; the keys.
4. The bridge: with an engine without its own index the `.ilean` index answers off the main
   thread; with the external engine's index its answer; a server that lacks the request leaves its
   message in the note row.
-/

namespace WorkspaceSymbols

open Lean Ideil.Core Ideil.Term Ideil.UI Ideil.Project
open LeanTests.Support (Check withTempDir)

/-- `W/E.lean`: a declaration after a character outside the BMP (two UTF-16 units), so the UTF-16
column of its name is one more than its codepoint column. -/
def textE : String := "-- E\n/- 𝔽 -/ def W.emoji : Nat := 2\n"

/-- Add module `W.E` (its name at UTF-16 column 13, codepoint column 12) and a private
declaration to the workspace, and a `lean-toolchain` naming a toolchain that is not installed:
without the file the workspace would take elan's default toolchain on this machine, and the index
would read that toolchain's modules too. -/
def writeMore (root : System.FilePath) : IO Unit := do
  IO.FS.writeFile (root / "lean-toolchain") "leanprover/lean4:v4.0.0-not-installed\n"
  IO.FS.writeFile (root / "W" / "E.lean") textE
  IO.sleep 20
  let i := FindReferences.mkIlean `W.E []
    [("W.emoji", FindReferences.dinfo 1 13 20 30),
     ("_private.W.E.0.W.secret", FindReferences.dinfo 1 0 3 30)]
  IO.FS.writeFile (Ilean.libDir root / "W" / "E.ilean") (toJson i).compress

/-- The reader on Lean's own output and on hand-made files. -/
def readerTests (ck : Check) (root : System.FilePath) : IO Unit := do
  let f := Ilean.libDir root / "W" / "E.ilean"
  let bytes ← IO.FS.readBinFile f
  let fast := WorkspaceSymbols.declsOfBytes? bytes
  let slow := (Ilean.parse (String.fromUTF8! bytes)).toOption.map fun i =>
    (Ilean.decls i).map fun d => (d.name, d.selection.start.line, d.selection.start.character)
  let sortD (xs : Array (String × Nat × Nat)) := xs.qsort (·.1 < ·.1)
  ck "workspace symbols: the decls read from the bytes equal Lean's parser's"
    (fast.map sortD == slow.map sortD && fast.isSome) s!"{fast} / {slow}"
  ck "workspace symbols: Lean's own writer starts the file with its decls"
    (WorkspaceSymbols.bytesAt bytes WorkspaceSymbols.declsHead 0 &&
      WorkspaceSymbols.endsWithBytes bytes WorkspaceSymbols.versionTail) ""
  ck "workspace symbols: a private name as the user wrote it"
    ((WorkspaceSymbols.declsOf? bytes).any (·.any (·.1 == "W.secret"))) ""
  let esc := "{\"decls\":{\"a\\\"b\":[0,0,0,1,0,0,0,1],\"c\\u00e9\":[2,0,2,1,2,3,2,4]},\
    \"version\":" ++ toString WorkspaceSymbols.formatVersion ++ "}"
  ck "workspace symbols: escaped names decoded"
    (WorkspaceSymbols.declsOf? esc.toUTF8 == some #[("a\"b", 0, 0), ("cé", 2, 3)])
    s!"{WorkspaceSymbols.declsOf? esc.toUTF8}"
  let other := "{\"decls\":{\"x\":[0,0,0,1,0,0,0,1]},\"version\":4}"
  ck "workspace symbols: a file of another format version is skipped"
    (WorkspaceSymbols.declsOf? other.toUTF8).isNone ""
  ck "workspace symbols: malformed decls are refused, not misread"
    ((WorkspaceSymbols.declsOfBytes? "{\"decls\":{\"x\":[0,0]}}".toUTF8).isNone &&
     (WorkspaceSymbols.declsOfBytes? "{\"module\":1}".toUTF8).isNone) ""
  -- a file whose first object is not its declarations: through Lean's parser
  let reordered := "{\"module\":\"W.Z\",\"decls\":{\"W.zed\":[4,0,4,9,4,4,4,7]},\
    \"directImports\":[],\"references\":{},\"version\":" ++
    toString WorkspaceSymbols.formatVersion ++ "}"
  ck "workspace symbols: a file in another key order read through Lean's parser"
    (WorkspaceSymbols.declsOf? reordered.toUTF8 == some #[("W.zed", 4, 4)])
    s!"{WorkspaceSymbols.declsOf? reordered.toUTF8}"

/-- (pattern, word, VS Code's score): computed by VS Code 1.145.3's own `fuzzyScore` (taken from
its bundle) with the options its workspace symbol picker uses; `none`: no match. -/
def vsScores : List (String × String × Option Int) := [
  ("weierstrassFactor", "Complex.weierstrassFactor", some 26),
  ("weierstrassFactor", "Complex.analyticOrderAt_weierstrassFactor_div_self", some 10),
  ("rz", "riemannZeta", some (-2)), ("RZ", "riemannZeta", some (-2)),
  ("zeta", "riemannZeta", some (-4)), ("zeta", "ZetaBounds", some 24),
  ("io.Casti", "Irrational.natCast_div", some (-11)),
  ("a", "Complex.HadamardThreeLines.scale", some (-18)),
  ("c_", "NumberField.InfinitePlace.card_filter_mk_eq", some (-32)),
  ("Feromm", "Fermat42.comm", some 11), ("inzers_ec", "riemannZeta.zeroes_rect", some (-20)),
  ("ctanlnrasl", "RectangleIntegral.translate", some (-29)),
  ("adu_arofeq", "AddChar.sum_eq_card_of_eq_one", some (-5)),
  ("ns.λ.b_", "Mertens.E₂Λ.abs_le", some (-6)), ("RTENE₂AB_L", "Mertens.E₂Λ.abs_le", some 5),
  ("Mertens.E₂Λ.abs_le", "Mertens.E₂Λ.abs_le", some 136),
  ("meldEe.aFr", "NumberField.mixedEmbedding.hasFDerivAt_polarCoordReal_symm", some (-47)),
  (".ouefe_e", "ZMod.mod_four_ne_three_of_sq_eq_neg_sq'", some (-43)),
  ("xyz", "riemannZeta", none), ("zetaz", "zeta", none)]

/-- The port of VS Code's scorer and the picker's order. -/
def scoreTests (ck : Check) : IO Unit := do
  let bad := vsScores.filter fun (p, w, want) => FuzzyScore.score? p w != want
  ck "workspace symbols: VS Code's fuzzy score, value for value"
    bad.isEmpty s!"{bad.map fun (p, w, want) => (p, w, want, FuzzyScore.score? p w)}"
  ck "workspace symbols: a query of several words: the first on the name, the rest on the file"
    ((FuzzyScore.symbolScore? "zeta bounds" "riemannZeta" "PrimeNumberTheoremAnd/ZetaBounds.lean"
      |>.isSome) &&
     (FuzzyScore.symbolScore? "zeta bounds" "riemannZeta" "Mathlib/Other.lean").isNone &&
     FuzzyScore.serverQuery "zeta bounds" == "zeta" && FuzzyScore.serverQuery "zeta" == "zeta") ""
  ck "workspace symbols: VS Code's query normalisation (spaces, quotes, *, a trailing #)"
    (FuzzyScore.normalize "\"ze ta*\"#" == "zeta" && FuzzyScore.normalize "#" == "#") ""

/-- The index on the workspace. -/
def indexTests (ck : Check) (root : System.FilePath) : IO Unit := do
  WorkspaceSymbols.current.set none
  let (ix, read) ← WorkspaceSymbols.get root
  ck "workspace symbols: the index reads every built module"
    (read && ix.files.size == 6 && ix.size == 4 && ix.skipped == 0)
    s!"{ix.files.size} files, {ix.size} decls, {ix.skipped} skipped"
  ck "workspace symbols: the unbuilt module named"
    (ix.unbuilt == #[`W.D]) s!"{ix.unbuilt}"
  ck "workspace symbols: the empty query finds nothing (as Lean's server)"
    (WorkspaceSymbols.query ix "").isEmpty ""
  let hs := WorkspaceSymbols.query ix "foo"
  ck "workspace symbols: a declaration of the workspace, at its name"
    (hs.map (fun h => (h.name, h.path, h.line, h.col)) ==
      #[("W.foo", root / "W" / "A.lean", 1, 4)])
    s!"{hs.map (·.name)}"
  let hs := WorkspaceSymbols.query ix "bar"
  ck "workspace symbols: a package's declaration, with its package"
    (hs.map (fun h => (h.name, h.package)) == #[("P.bar", "P")]) ""
  let hs := WorkspaceSymbols.query ix "W."
  let ordered := (hs.toList.zip (hs.toList.drop 1)).all fun (a, b) =>
    a.score > b.score || (a.score == b.score && a.name.length ≤ b.name.length)
  ck "workspace symbols: best score first, then the shorter name"
    (hs.size == 3 && ordered) s!"{hs.map fun h => (h.name, h.score)}"
  let live : WorkspaceSymbols.LiveDoc :=
    { path := root / "W" / "A.lean", decls := #[("W.fooNew", 7, 2)] }
  let hs := WorkspaceSymbols.query ix "foo" #[live]
  ck "workspace symbols: an open document's outline replaces its file's declarations"
    (hs.map (fun h => (h.name, h.line, h.col, h.utf16)) == #[("W.fooNew", 7, 2, false)])
    s!"{hs.map (·.name)}"
  -- a rebuilt module: only its file is read again
  IO.sleep 20
  let i := FindReferences.mkIlean `W.C [] [("W.cee", FindReferences.dinfo 0 4 7 9)]
  IO.FS.writeFile (Ilean.libDir root / "W" / "C.ilean") (toJson i).compress
  let (ix2, changed) ← WorkspaceSymbols.get root (refresh := true)
  ck "workspace symbols: a refresh reads only the rebuilt module"
    (changed && ix2.read == 1 && (WorkspaceSymbols.query ix2 "cee").size == 1)
    s!"read {ix2.read}"
  let (_, again) ← WorkspaceSymbols.get root (refresh := true)
  ck "workspace symbols: nothing read when nothing changed" (!again) ""

/-- A state on file `path` of the workspace at `root`. -/
def stateAt (root : System.FilePath) (path : System.FilePath) (text : String) : State :=
  let doc : EditorDoc := { buf := Buffer.ofString text, doc := { path } }
  { State.ofDoc doc 100 30 with tree := { root, cwd := root } }

/-- The picker's rows (label and detail). -/
def rows (s : State) : Array (String × String) :=
  match s.overlay with
  | some (.quickPick q) => q.filtered.filterMap fun (i, _) => q.items[i]?.map fun it =>
      (it.label, it.detail)
  | _ => #[]

/-- The reducer. -/
def reducerTests (ck : Check) (root : System.FilePath) : IO Unit := do
  let s0 := stateAt root (root / "W" / "B.lean") FindReferences.textB
  let (s, cs) := Command.workspaceSymbols.run s0
  let q? := match s.overlay with | some (.quickPick q) => some q | _ => none
  ck "workspace symbols: the command opens quick open with #"
    ((q?.map fun q => (q.query, q.effMode == .wsSymbols, q.title)) ==
      some ("#", true, "Go to symbol in workspace") && cs.isEmpty)
    s!"{q?.map (·.query)}"
  ck "workspace symbols: the index is asked for at once, to be read again"
    ((s.wsSymReq?.map fun r => (r.id, r.query, r.refresh, r.root)) == some (1, "", true, root))
    s!"{repr s.wsSymReq?}"
  ck "workspace symbols: nothing typed: VS Code's empty text"
    ((q?.map (·.emptyText)) == some "No matching workspace symbols") ""
  -- a key does not ask at once: the query is asked 200 ms after the last key
  let (sK, _) := s.update (.key (.char 'f'))
  ck "workspace symbols: a typed key is not asked for before the 200 ms delay"
    ((sK.wsSymReq?.map (·.id)) == some 1 &&
      (match sK.overlay with | some (.quickPick q) => q.wsPending.isSome | _ => false)) ""
  let (sK, _) := sK.update (.tick 100)
  let (sK, _) := sK.update (.key (.char 'o'))
  let (sK, _) := sK.update (.tick 250)
  ck "workspace symbols: a later key restarts the delay (nothing asked 250 ms after the first)"
    ((sK.wsSymReq?.map (·.id)) == some 1) s!"{repr sK.wsSymReq?}"
  let (sK, _) := sK.update (.tick 300)
  ck "workspace symbols: only the last query is asked, 200 ms after its key"
    ((sK.wsSymReq?.map fun r => (r.id, r.query)) == some (2, "fo")) s!"{repr sK.wsSymReq?}"
  -- the same typing with the clock moving on between the keys: one request each
  let (s, _) := s.update (.key (.char 'f'))
  let (s, _) := s.update (.tick 1000)
  let (s, _) := s.update (.key (.char 'o'))
  let (s, _) := s.update (.tick 2000)
  ck "workspace symbols: each new query is asked for (the index looked at again until an answer)"
    ((s.wsSymReq?.map fun r => (r.id, r.query, r.refresh)) == some (3, "fo", true)) ""
  ck "workspace symbols: searching until the answer comes"
    (match s.overlay with
      | some (.quickPick q) => q.emptyText == "Searching the workspace's declarations…"
      | _ => false) ""
  -- an answer to an older request is shown until the newest one's arrives
  let row (n : String) (p : String) (l c : Nat) (u : Bool := true) : WsRow :=
    { name := n, path := root / p, detail := p, line := l, col := c, utf16 := u }
  let a2 : WsAnswer := { id := 2, rows := #[row "W.foo" "W/A.lean" 1 4], unbuilt := 1 }
  let s := s.applyEngineUpdate { wsSymbols := some a2 }
  ck "workspace symbols: an older answer shown, filtered by the query, under the unbuilt row"
    (rows s == #[("1 module not built: its symbols are missing", ""), ("W.foo", "W/A.lean")])
    s!"{rows s}"
  let a3 : WsAnswer :=
    { id := 3, rows := #[row "fo" "W/Z.lean" 0 0, row "W.foo" "W/A.lean" 1 4,
        row "W.emoji" "W/E.lean" 1 13, row "Fo" "W/Y.lean" 0 0], unbuilt := 1 }
  let s := s.applyEngineUpdate { wsSymbols := some a3 }
  ck "workspace symbols: VS Code's order: score, then the name, then the server's order"
    ((rows s).map (·.1) == #["1 module not built: its symbols are missing", "fo", "Fo", "W.foo"])
    s!"{rows s}"
  let (sR, _) := s.update (.key (.char 'x'))
  let (sR, _) := sR.update (.tick 3000)
  ck "workspace symbols: after an answer the index is not looked at again"
    ((sR.wsSymReq?.map fun r => (r.query, r.refresh)) == some ("fox", false)) ""
  ck "workspace symbols: the selection on the first row found, not on the note"
    (match s.overlay with | some (.quickPick q) => q.sel == 1 | _ => false) ""
  let stale := s.applyEngineUpdate { wsSymbols := some a2 }
  ck "workspace symbols: an answer older than the one shown is dropped" (rows stale == rows s) ""
  -- Enter on `W.foo`: a file not open, its column read from the disk
  let s := { s with overlay := match s.overlay with
    | some (.quickPick q) => some (.quickPick { q with sel := 3 })
    | o => o }
  let (s1, c1) := s.update (.key .enter)
  ck "workspace symbols: Enter on a file not open reads its line from the disk"
    (s1.overlay.isNone && c1 == #[.io (.symbolAt (root / "W" / "A.lean") 1 4 false)]) s!"{c1.size}"
  let (_, c2) := s1.update (.app (.symbolTarget (root / "W" / "A.lean") ⟨1, 4⟩ false))
  ck "workspace symbols: then opens it at the declaration's name"
    (c2 == #[.openFile (root / "W" / "A.lean") false (some ⟨1, 4⟩)]) s!"{c2.size}"
  -- Enter on a declaration of the open tab: the UTF-16 column converted with the tab's line
  let sE := stateAt root (root / "W" / "E.lean") textE
  let (sE, _) := Command.workspaceSymbols.run sE
  let (sE, _) := sE.update (.key (.char 'e'))
  let (sE, _) := sE.update (.tick 1000)
  let idE := (sE.wsSymReq?.map (·.id)).getD 0
  let sE := sE.applyEngineUpdate
    { wsSymbols := some { id := idE, rows := #[row "W.emoji" "W/E.lean" 1 13] } }
  let (sE1, cE) := sE.update (.key .enter)
  ck "workspace symbols: Enter in the open tab lands on the name (UTF-16 column converted)"
    (sE1.buf.cur == ⟨1, 12⟩ && cE.isEmpty && sE1.overlay.isNone) s!"{repr sE1.buf.cur} {cE.size}"
  let (sB, _) := sE1.update (.app (.command .back))
  ck "workspace symbols: Go Back returns" (sB.buf.cur == ⟨0, 0⟩) s!"{repr sB.buf.cur}"
  -- Esc: closed, the cursor where it was
  let (sX, _) := sE.update (.key .esc)
  ck "workspace symbols: Esc closes where it was"
    (sX.overlay.isNone && sX.buf.cur == sE.buf.cur) ""
  -- `#` typed in Go to File
  let (sQ, _) := Command.quickOpen.run s0
  let (sQ, _) := sQ.update (.key (.char '#'))
  ck "workspace symbols: # typed in Go to File switches to the workspace's symbols"
    ((sQ.wsSymReq?.map (·.query)) == some "" &&
      match sQ.overlay with | some (.quickPick q) => q.effMode == .wsSymbols | _ => false) ""
  -- the open documents' outlines go with the request
  let syms : Array UISymbol := #[
    { name := "W", kind := "namespace", selection := (⟨0, 10⟩, ⟨0, 11⟩), depth := 0 },
    { name := "inner", kind := "declaration", selection := (⟨1, 4⟩, ⟨1, 9⟩), depth := 1 },
    { name := "", kind := "section", selection := (⟨2, 0⟩, ⟨2, 0⟩), depth := 1 },
    { name := "deep", kind := "declaration", selection := (⟨3, 4⟩, ⟨3, 8⟩), depth := 2 },
    { name := "_root_.top", kind := "declaration", selection := (⟨4, 4⟩, ⟨4, 8⟩), depth := 1 },
    { name := "after", kind := "declaration", selection := (⟨6, 4⟩, ⟨6, 9⟩), depth := 0 }]
  ck "workspace symbols: an outline's full names (namespaces, sections, _root_)"
    (State.liveDecls syms ==
      #[("W.inner", 1, 4), ("W.deep", 3, 4), ("top", 4, 4), ("after", 6, 4)])
    s!"{State.liveDecls syms}"
  let sL := s0.modifyDoc fun d => { d with symbols := syms }
  let (sL, _) := Command.workspaceSymbols.run sL
  ck "workspace symbols: the request carries the open documents' outlines"
    ((sL.wsSymReq?.map (·.live.map (·.path))) == some #[root / "W" / "B.lean"]) ""
  -- the keys, the menu, the palette
  let cmdT : Event := .key (.ctrl 't') { ctrl := true, cmd := true }
  ck "workspace symbols: Cmd-T in the macOS app; Ctrl-T stays Go to Symbol in File in the terminal"
    (KeyMap.lookup .editor cmdT true == some .workspaceSymbols &&
     KeyMap.lookup .editor (.key (.ctrl 't')) false == some .outline) ""
  ck "workspace symbols: in the Go menu and the palette"
    ((MenuTree.menus.find? (·.1 == "Go")).any (fun (_, its) =>
        its.any (·.cmd == some .workspaceSymbols)) &&
     Command.all.contains .workspaceSymbols &&
     Command.workspaceSymbols.title == "Go to Symbol in Workspace…") ""

/-! ### The bridge -/

/-- A fake engine that is idle at once; `ws` is its own workspace index (`none`: it has none). -/
def fakeEngine (ws : String → IO (Option (Array Ideil.Engine.WorkspaceSymbol))) :
    Ideil.Engine.Engine :=
  { openDoc := fun _ _ => pure (), update := fun _ _ => pure (),
    status := pure
      { busy := false, label := "embedded", progressLine := none, lastError := none,
        finished := some 0 },
    diagnostics := pure #[], goalsAt := fun _ => pure none, waitIdle := fun _ => pure true,
    restart := pure (), shutdown := pure (), workspaceSymbols := ws }

/-- Poll the bridge (`st` the reducer's state) as a tick does, the engine poll and the workspace
symbol step, until a workspace symbol answer arrives (at most about 4 s); the state with the
answers applied, and the answer. -/
def pollAnswer (br : EngineBridge.Bridge) (st : State) : IO (State × Option WsAnswer) := do
  let mut st := st
  for _ in [0:400] do
    for u in (← EngineBridge.poll br st) ++ (← EngineBridge.pollWsTick br st) do
      st := st.applyEngineUpdate u
      if let some a := u.wsSymbols then return (st, some a)
    IO.sleep 10
  return (st, none)

/-- Poll until the answer to the newest request arrived (at most three answers). -/
def pollNewest (br : EngineBridge.Bridge) (st : State) : IO (State × Option WsAnswer) := do
  let newest := (st.wsSymReq?.map (·.id)).getD 0
  let mut st := st
  let mut last := none
  for _ in [0:3] do
    let (st', a?) ← pollAnswer br st
    st := st'
    last := a?
    if a?.all (·.id == newest) then break
  return (st, last)

/-- The bridge with fake engines. -/
def bridgeTests (ck : Check) (root : System.FilePath) : IO Unit := do
  let path := root / "W" / "B.lean"
  let s0 := stateAt root path FindReferences.textB
  -- no index of its own: the built modules' `.ilean` files
  let br ← EngineBridge.new {} path
  br.sh.engine.set (some (fakeEngine fun _ => pure none))
  WorkspaceSymbols.current.set none
  let (s, _) := Command.workspaceSymbols.run s0
  let (s, _) := s.update (.key (.char 'f'))
  let (s, _) := s.update (.key (.char 'o'))
  let (s, _) := s.update (.key (.char 'o'))
  let (s, _) := s.update (.tick 1000)
  let (st, a?) ← pollAnswer br s
  ck "workspace symbols bridge: the index answers off the main thread, read on the first request"
    ((a?.map fun a => (a.unbuilt, decide (a.modules > 0), a.loadMs?.isSome)) ==
      some (1, true, true))
    s!"{repr a?}"
  let (st, a?) ← if a?.any (·.id == 2) then pure (st, a?) else pollNewest br st
  ck "workspace symbols bridge: a burst of queries answered for the newest"
    ((a?.map (·.id)) == some 2 && rows st == #[("1 module not built: its symbols are missing", ""),
      ("W.foo", "W/A.lean")]) s!"{rows st}"
  -- the external engine's own index
  let br2 ← EngineBridge.new {} path
  let asked ← IO.mkRef ([] : List String)
  br2.sh.engine.set (some (fakeEngine fun q => do
    asked.modify (· ++ [q])
    return some #[{ name := "Mathlib.foo", path := root / ".lake" / "packages" / "M" / "F.lean",
                    line := 2, character := 6 }]))
  let (s2, _) := Command.workspaceSymbols.run s0
  let (s2, _) := s2.update (.key (.char 'f'))
  let (s2, _) := s2.update (.tick 1000)
  let (st2, _) ← pollNewest br2 s2
  ck "workspace symbols bridge: the language server's own index on the external engine"
    (rows st2 == #[("Mathlib.foo", ".lake/packages/M/F.lean")] &&
      (← asked.get).contains "f") s!"{rows st2} {← asked.get}"
  -- a server without the request: its message in the note row
  let br3 ← EngineBridge.new {} path
  br3.sh.engine.set (some (fakeEngine fun _ =>
    throw (Ideil.Engine.External.Limits.unavailable "Go to Symbol in Workspace is not available")))
  let (s3, _) := Command.workspaceSymbols.run s0
  let (s3, _) := s3.update (.key (.char 'x'))
  let (s3, _) := s3.update (.tick 1000)
  let (st3, _) ← pollNewest br3 s3
  ck "workspace symbols bridge: a server that lacks the request says so in the picker"
    (rows st3 == #[("Go to Symbol in Workspace is not available", "")]) s!"{rows st3}"

/-- The answer the bridge leaves for request `r` (no engine of its own index), at most about 4 s. -/
def answerFor (br : EngineBridge.Bridge) (r : WsRequest) : IO (Option WsAnswer) := do
  EngineBridge.startWsSymbols br none r
  for _ in [0:400] do
    if let some a := (← br.sh.wsAnswers.swap #[]).back? then return some a
    IO.sleep 10
  return none

/-- An open document named through a symbolic link replaces its file's declarations as the
index's spelling would (no row twice); the index's rows of a file edited since its build, on the
disk or unsaved in its tab, say so. -/
def freshTests (ck : Check) (root : System.FilePath) : IO Unit := do
  let link : System.FilePath := s!"{root}-link"
  discard <| Ideil.Rt.IO.runUngated
    { cmd := "/bin/ln", args := #["-s", root.toString, link.toString] }
  try
    let br ← EngineBridge.new {} (root / "W" / "B.lean")
    WorkspaceSymbols.current.set none
    let live : WsLive := { path := link / "W" / "A.lean", decls := #[("W.fooNew", 7, 2)] }
    let a? ← answerFor br { id := 1, root, query := "foo", refresh := true, live := #[live] }
    let names := ((a?.map (·.rows)).getD #[]).map (·.name)
    ck "workspace symbols: an open document through a link replaces its file's rows (none twice)"
      (names == #["W.fooNew"]) s!"{names}"
    -- the source saved after its build: its index rows say so
    IO.sleep 1100
    IO.FS.writeFile (root / "W" / "A.lean") ((← IO.FS.readFile (root / "W" / "A.lean")) ++ "\n")
    let a? ← answerFor br { id := 2, root, query := "foo" }
    let details := ((a?.map (·.rows)).getD #[]).map (·.detail)
    ck "workspace symbols: a file saved since its build: its rows are marked"
      (details == #[s!"W/A.lean {RefEntry.staleMark}"]) s!"{details}"
    -- unsaved changes in an open tab, through the link: marked too
    let lib := link / ".lake" / "packages" / "P" / "P" / "Lib.lean"
    let a? ← answerFor br { id := 3, root, query := "bar", edited := #[lib] }
    let details := ((a?.map (·.rows)).getD #[]).map (·.detail)
    ck "workspace symbols: a file with unsaved changes in its tab: its rows are marked"
      (details.all (·.endsWith RefEntry.staleMark) && details.size == 1) s!"{details}"
  finally
    try IO.FS.removeFile link catch _ => pure ()

/-- A large paste into the pickers: the workspace-symbol picker reads a query only up to
`FuzzyScore.maxQueryLen` characters, prepared once for all its rows, and ranks as it would the
query's first part; Go to File's scorer gives up on a query longer than the candidate at once.
Both answer 1,000 rows for a 300,000-character paste well inside a second (the bound is reported
not comparable above the core-count load). -/
def pasteTests (ck : Check) : IO Unit := do
  let items : Array PickItem := (Array.range 1000).map fun i =>
    { label := s!"Complex.weierstrassFactor_lemma_{i}",
      detail := s!"P/Analysis/File{i % 37}.lean" }
  -- built at run time (a constant paste would be computed once, before the measurement)
  let salt ← LeanTests.Support.runtimeBit
  let paste := String.join (List.replicate (30000 + salt) "zeta bound")
  let cut := (paste.take FuzzyScore.maxQueryLen).toString
  ck "picker paste: a long query ranks as its first part"
    (QuickPick.wsRank paste items == QuickPick.wsRank cut items &&
     (FuzzyScore.symbolQuery paste).whole.original.length == FuzzyScore.maxQueryLen) ""
  let (n, ms, _) ← LeanTests.Support.timedPure fun _ => (QuickPick.wsRank paste items).size
  LeanTests.Support.loadBoundTime ck
    "picker paste: 1,000 workspace symbols ranked for a 300,000-character paste within 1 s"
    ms (.ofMs 1000) s!"{n} rows"
  let paths := (Array.range 1000).map fun i => s!"PrimeNumberTheoremAnd/Mathlib/File{i}.lean"
  let (m, ms2, _) ← LeanTests.Support.timedPure fun _ => (Fuzzy.rank paste paths true).size +
    (Fuzzy.rank paste paths).size
  ck "picker paste: Go to File's scorer matches no path shorter than the query"
    (m == 0 && (Fuzzy.rank "File7.lean" paths true).size > 0) s!"{m}"
  LeanTests.Support.loadBoundTime ck
    "picker paste: 1,000 paths ranked for a 300,000-character paste within 1 s" ms2 (.ofMs 1000)

/-- The main thread's part of an answer: ranking the server's 1,000 rows for a query with VS Code's
scorer (`QuickPick.wsRank`, run on every key typed while the picker is open) stays under 16 ms (a
frame at 60 Hz). The process's CPU time is read in centiseconds, so each measurement ranks the
query ten times and counts a tenth; of three measurements the fastest counts, so one that the
scheduler interrupts does not fail the check, while a slower ranker slows all three. A timing unit
(`gui-timing`, under the timing lock). -/
def timing (ck : Check) : IO Unit := do
  let items : Array PickItem := (Array.range 1000).map fun i =>
    { label := s!"Complex.weierstrassFactor_lemma_{i}_of_zeta_bound",
      detail := s!"PrimeNumberTheoremAnd/Mathlib/Analysis/Complex/File{i % 37}.lean" }
  let owner := "WorkspaceSymbols.timing"
  let (worst, load, rows) ← LeanTests.Support.withTimingLock (owner := owner) do
    let load ← LeanTests.Support.loadAvg
    let mut bests := #[]
    let mut rows := 0
    for q in ["w", "weier", "wfz", "zeta bound", "Complex.weierstrassFactor_lemma_999"] do
      let mut tries := #[]
      for _ in [0:3] do
        -- ten rankings in one reading (the query passed in each time, so none is shared)
        let (n, ms, _) ← LeanTests.Support.timedPure fun _ =>
          (List.replicate 10 q).foldl (fun acc q => acc + (QuickPick.wsRank q items).size) 0
        rows := max rows n
        tries := tries.push (ms / 10)
      bests := bests.push (LeanTests.Support.Span.least tries)
    return (LeanTests.Support.Span.largest bests, load, rows)
  LeanTests.Support.boundCheck ck
      "workspace symbols timing: 1,000 rows ranked in at most 16 ms" worst (.ofMs 16)
    s!"slowest query's best of 3; load {load}"
  ck "workspace symbols timing: a ranking of the 1,000 rows gives at most 1,000"
    (rows ≤ 10 * 1000) s!"{rows} in ten rankings"

/-- Every check of this module. -/
def run (ck : Check) : IO Unit := do
  withTempDir fun root => do
    FindReferences.writeWorkspace root
    writeMore root
    readerTests ck root
    scoreTests ck
    indexTests ck root
    reducerTests ck root
    bridgeTests ck root
    freshTests ck root
  pasteTests ck
  WorkspaceSymbols.current.set none

end WorkspaceSymbols
