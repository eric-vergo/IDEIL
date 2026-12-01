/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.IleanRefs
import Ideil.UI.EngineBridge
import Ideil.UI.Run
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Find All References: waiting for the checked file, and the other built modules

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/lean-features.md`).

1. The `.ilean` reader (`Ideil.Project.Ilean`) on a workspace written here: its modules and a
   package's, Lean's own format written with Lean's own `ToJson` (so the reader is checked
   against the toolchain's writer), declarations, the byte prefilter, uses, UTF-16 columns,
   staleness, unbuilt modules.
2. `IleanRefs.find`: a definition in another module, in the open file, in a package, a local
   variable (not indexed), rows of a file edited after its build marked stale.
3. The reducer: the References tab lists this file's rows, then the other files' (a package's
   opened read-only), with the message that counts them; without `.ilean` data the old message.
4. The bridge with a slow fake engine: a references request made while the file is being checked
   waits (one "Finding references when the file is checked…" message, no answer), then answers
   with the full list once the file is checked; never "No references found".
-/

namespace FindReferences

open Lean Lean.Lsp Ideil.Core Ideil.UI Ideil.Project
open LeanTests.Support (Check withTempDir)

/-! ### A workspace with built modules -/

/-- An `.ilean` location (0-based line, UTF-16 columns). -/
def loc (l c el ec : Nat) : Lsp.RefInfo.Location := .mk ⟨⟨l, c⟩, ⟨el, ec⟩⟩ none

/-- A declaration on one line: the whole line from 0 to `ec`, its name from `sc` to `sec`. -/
def dinfo (l sc sec ec : Nat) : DeclInfo :=
  { rangeStartPosLine := l, rangeStartPosCharacter := 0, rangeEndPosLine := l,
    rangeEndPosCharacter := ec, selectionRangeStartPosLine := l,
    selectionRangeStartPosCharacter := sc, selectionRangeEndPosLine := l,
    selectionRangeEndPosCharacter := sec }

/-- An `.ilean` value of module `m`. -/
def mkIlean (m : Name) (refs : List (RefIdent × Lsp.RefInfo))
    (decls : List (String × DeclInfo) := []) : Lean.Server.Ilean :=
  let r : Std.TreeMap RefIdent Lsp.RefInfo := refs.foldl (fun acc (k, v) => acc.insert k v) ∅
  let d : Std.TreeMap String DeclInfo := decls.foldl (fun acc (k, v) => acc.insert k v) ∅
  { module := m, directImports := #[], references := r, decls := d }

/-- `W.foo`, defined in `W.A`. -/
def foo : RefIdent := .const "W.A" "W.foo"

/-- `P.bar`, defined in package `P`'s `P.Lib`. -/
def bar : RefIdent := .const "P.Lib" "P.bar"

/-- `W/B.lean`: two uses of `W.foo` on line 3 after a character outside the BMP (two UTF-16
units), so their UTF-16 columns are one more than their codepoint columns. -/
def textB : String :=
  "import W.A\n-- uses\nexample : W.foo = 1 := rfl\n/- 𝔽 -/ example : W.foo = W.foo := rfl\n\
   example : P.bar = 0 := rfl\n"

/-- Write the workspace below `root`: package `W` (`W/A.lean` defines `W.foo`, `W/B.lean` uses it
and `P.bar`, `W/C.lean` uses nothing, `W/D.lean` is not built) and package `P` in
`.lake/packages/P` (`P/Lib.lean` defines `P.bar`, `P/Use.lean` uses it). Sources first, then the
`.ilean` files, so no module is stale. -/
def writeWorkspace (root : System.FilePath) : IO Unit := do
  let wr (p : System.FilePath) (t : String) : IO Unit := do
    if let some d := p.parent then IO.FS.createDirAll d
    IO.FS.writeFile p t
  let pkg := root / ".lake" / "packages" / "P"
  wr (root / "lakefile.toml") "name = \"W\"\n"
  wr (root / "W" / "A.lean") "-- A\ndef W.foo : Nat := 1\n"
  wr (root / "W" / "B.lean") textB
  wr (root / "W" / "C.lean") "-- nothing\n"
  wr (root / "W" / "D.lean") "-- not built\n"
  wr (pkg / "P" / "Lib.lean") "def P.bar : Nat := 0\n"
  wr (pkg / "P" / "Use.lean") "import P.Lib\nexample : P.bar = 0 := rfl\n"
  IO.sleep 20
  let lib := Ilean.libDir root
  let plib := Ilean.libDir pkg
  let put (p : System.FilePath) (i : Lean.Server.Ilean) : IO Unit := wr p (toJson i).compress
  put (lib / "W" / "A.ilean")
    (mkIlean `W.A [(foo, { definition? := some (loc 1 4 1 9), usages := #[] })]
      [("W.foo", dinfo 1 4 9 20)])
  put (lib / "W" / "B.ilean")
    (mkIlean `W.B
      [(foo, { definition? := none, usages := #[loc 2 10 2 15, loc 3 19 3 24, loc 3 27 3 32] }),
       (bar, { definition? := none, usages := #[loc 4 10 4 15] })])
  put (lib / "W" / "C.ilean") (mkIlean `W.C [])
  put (plib / "P" / "Lib.ilean")
    (mkIlean `P.Lib [(bar, { definition? := some (loc 0 4 0 9), usages := #[] })]
      [("P.bar", dinfo 0 4 9 20)])
  put (plib / "P" / "Use.ilean")
    (mkIlean `P.Use [(bar, { definition? := none, usages := #[loc 1 10 1 15] })])

/-- The reader on the workspace. -/
def readerTests (ck : Check) (root : System.FilePath) : IO Unit := do
  let mods ← Ilean.modules root
  ck "Ilean.modules: the root package's modules first, then the package's"
    (mods.map (·.module.toString) == #["W.A", "W.B", "W.C", "P.Lib", "P.Use"] &&
     mods.map (·.package) == #["", "", "", "P", "P"])
    s!"{mods.map (·.module)}"
  ck "Ilean.modules: a module's source where Lake's layout puts it"
    ((mods[1]?.map (·.source)) == some (root / "W" / "B.lean"))
    s!"{mods[1]?.map (·.source)}"
  let own ← Ilean.modules root (withPackages := false)
  ck "ilean: modules without packages lists the project's own modules"
      (own.size == 3) s!"{own.size}"
  ck "Ilean.moduleFile? finds a package's module without listing them all"
    ((← Ilean.moduleFile? root `P.Lib).any (·.package == "P") &&
     (← Ilean.moduleFile? root `W.Z).isNone) ""
  let some a := mods[0]? | ck "Ilean: module A" false ""; return
  let ia ← Ilean.load a
  ck "Ilean.load: module name and declarations"
    (ia.module == `W.A && (Ilean.decls ia).map (·.name) == #["W.foo"]) ""
  ck "Ilean.declAt?: the declaration whose name starts on the line"
    (((Ilean.declAt? ia 1 4).map (·.name)) == some "W.foo" && (Ilean.declAt? ia 0 0).isNone) ""
  let bytes ← IO.FS.readBinFile (root / ".lake/build/lib/lean/W/B.ilean")
  ck "Ilean.keyText is the key as the file writes it"
    (Ilean.bytesContain bytes (Ilean.keyText foo).toUTF8 &&
     !Ilean.bytesContain bytes (Ilean.keyText (.const "W.A" "W.fo")).toUTF8)
    (Ilean.keyText foo)
  ck "ilean: bytesContain handles empty and equal needles"
    (Ilean.bytesContain "abc".toUTF8 "".toUTF8 && Ilean.bytesContain "abc".toUTF8 "abc".toUTF8 &&
     !Ilean.bytesContain "ab".toUTF8 "abc".toUTF8 && Ilean.bytesContain "xxabcabd".toUTF8
       "abd".toUTF8 && !Ilean.bytesContain "xxabcabe".toUTF8 "abd".toUTF8) ""
  let us ← Ilean.usesOf mods foo
  ck "Ilean.usesOf: the definition, then the uses, file by file"
    (us.map (fun u => (u.file.module.toString, u.range.start.line, u.isDefinition)) ==
      #[("W.A", 1, true), ("W.B", 2, false), ("W.B", 3, false), ("W.B", 3, false)])
    s!"{us.size}"
  let line3 := (textB.splitOn "\n")[3]!
  ck "Ilean.colOfUtf16 / utf16OfCol: a character outside the BMP is two UTF-16 units"
    (Ilean.colOfUtf16 line3 19 == 18 && Ilean.colOfUtf16 line3 27 == 26 &&
     Ilean.utf16OfCol line3 18 == 19 && Ilean.colOfUtf16 "ab" 5 == 5) ""
  ck "Ilean.isStale: written before its .ilean is not stale" (!(← Ilean.isStale a)) ""
  ck "Ilean.unbuilt: the root package's sources without an .ilean"
    ((← Ilean.unbuilt root own) == #[`W.D]) s!"{← Ilean.unbuilt root own}"
  ck "Ilean.parse rejects text that is not an .ilean" (Ilean.parse "{}" matches .error _) ""

/-- `IleanRefs.find` on the workspace. -/
def findTests (ck : Check) (root : System.FilePath) : IO Unit := do
  let at_ (l c el ec : Nat) : Ideil.Engine.Range := ⟨⟨l, c⟩, ⟨el, ec⟩⟩
  let docC := root / "W" / "C.lean"
  let docA := root / "W" / "A.lean"
  let linesA := #["-- A", "def W.foo : Nat := 1", ""]
  let fooLoc : Ideil.Engine.Location :=
    { path := docA, range := at_ 1 0 1 20, selection := at_ 1 4 1 9, module? := some `W.A }
  let r1 ← IleanRefs.find docC #["-- nothing"] (some fooLoc)
  let rowsOf (r : UIProjectRefs) :=
    r.rows.map fun x => ((x.path.fileName.getD ""), x.pos.line, x.pos.col)
  ck "find: a definition in another module lists it and every use, codepoint columns"
    (r1.indexed && r1.name == "W.foo" &&
     rowsOf r1 == #[("A.lean", 1, 4), ("B.lean", 2, 10), ("B.lean", 3, 18), ("B.lean", 3, 26)])
    s!"{rowsOf r1}"
  ck "find: the rows carry their lines; nothing stale; one module not built"
    ((r1.rows[1]?.map (·.text)) == some "example : W.foo = 1 := rfl" &&
     r1.rows.all (!·.stale) && r1.rows.all (!·.readOnly) && r1.unbuilt == 1) ""
  -- the open file defines it: its own module is left out (the engine's live rows replace it)
  let r2 ← IleanRefs.find docA linesA (some { fooLoc with module? := none })
  ck "find: a definition in the open file: the other modules' uses"
    (r2.indexed && r2.name == "W.foo" &&
     rowsOf r2 == #[("B.lean", 2, 10), ("B.lean", 3, 18), ("B.lean", 3, 26)])
    s!"{rowsOf r2}"
  -- a local variable (no declaration of that name on its line) is not looked up
  let r3 ← IleanRefs.find docA linesA
    (some { fooLoc with module? := none, selection := at_ 0 3 0 4 })
  ck "find: a name with no declaration is not indexed" (!r3.indexed && r3.rows.isEmpty) ""
  ck "find: no definition, no lookup" (!(← IleanRefs.find docA linesA none).indexed) ""
  -- Go to Definition answers nothing on a declaration's own name: the in-file ranges find it
  let r2b ← IleanRefs.find docA linesA none #[at_ 0 3 0 4, at_ 1 4 1 9]
  ck "find: no definition answer, the open file's declaration among the in-file references"
    (r2b.indexed && r2b.name == "W.foo" && r2b.rows.size == 3) s!"{rowsOf r2b}"
  -- a package's declaration: the package's modules (read-only) and the workspace's
  let pkg := root / ".lake" / "packages" / "P"
  let barLoc : Ideil.Engine.Location :=
    { path := pkg / "P" / "Lib.lean", range := at_ 0 0 0 20, selection := at_ 0 4 0 9,
      module? := some `P.Lib }
  let r4 ← IleanRefs.find docC #[] (some barLoc)
  ck "find: a package's declaration: its definition and uses in the package and the workspace"
    (r4.indexed && r4.name == "P.bar" &&
     (rowsOf r4).qsort (·.1 < ·.1) == #[("B.lean", 4, 10), ("Lib.lean", 0, 4), ("Use.lean", 1, 10)]
     && r4.rows.all fun x => x.readOnly == !(x.path.toString.endsWith "W/B.lean"))
    s!"{rowsOf r4}"
  -- a file edited after its build: its rows are marked
  IO.sleep 20
  IO.FS.writeFile (root / "W" / "B.lean") textB
  let r5 ← IleanRefs.find docC #[] (some fooLoc)
  ck "find: the rows of a file edited after its build are stale, the others not"
    (r5.rows.map (·.stale) == #[false, true, true, true]) s!"{r5.rows.map (·.stale)}"

/-! ### The reducer -/

/-- The References tab and its message for an answer with other files' rows. -/
def reducerTests (ck : Check) : IO Unit := do
  let text := "def W.foo : Nat := 1\nexample : W.foo = 1 := rfl\n"
  let doc : EditorDoc := { buf := Buffer.ofString text, doc := { path := "/w/W/A.lean" } }
  let s := { State.ofDoc doc 120 40 with
    navReq? := some { id := 3, kind := .references, pos := ⟨0, 4⟩, path := "/w/W/A.lean" } }
  let others : UIProjectRefs :=
    { indexed := true, name := "W.foo", unbuilt := 2,
      rows := #[{ path := "/w/W/B.lean", pos := ⟨2, 10⟩, text := "example : W.foo = 1 := rfl" },
                { path := "/w/W/B.lean", pos := ⟨3, 18⟩, text := "x", stale := true },
                { path := "/w/.lake/packages/P/P/Use.lean", pos := ⟨1, 10⟩, text := "y",
                  readOnly := true }] }
  let (s1, c1) := s.handleAnswer (.references 3 #[(⟨0, 4⟩, ⟨0, 9⟩), (⟨1, 10⟩, ⟨1, 15⟩)] others)
  ck "references: this file's rows first, then the other files'"
    (s1.panel.tab == .references &&
     s1.panel.refs.map (·.path.toString) ==
       #["/w/W/A.lean", "/w/W/A.lean", "/w/W/B.lean", "/w/W/B.lean",
         "/w/.lake/packages/P/P/Use.lean"] && c1.isEmpty)
    s!"{s1.panel.refs.map (·.path)}"
  ck "references: the message counts the files, the stale ones and the unbuilt modules"
    (s1.message == "5 references in 3 files (Enter jumps); 1 file edited since the build \
       (lines may have moved); 2 modules not built (their uses are missing)") s1.message
  ck "references: a stale row says so in the cell list"
    ((s1.panel.refs[3]?.map (·.row)) == some "B.lean:4:19 (edited since its build) x")
    s!"{s1.panel.refs[3]?.map (·.row)}"
  -- Enter on a package's row opens it read-only, at the reference
  let (_, cj) := s1.referenceJump 4
  ck "references: a package's row opens read-only"
    (cj == #[.openFile "/w/.lake/packages/P/P/Use.lean" true (some ⟨1, 10⟩)]) s!"{cj.size}"
  let (_, cw) := s1.referenceJump 2
  ck "references: another workspace file's row opens it writable"
    (cw == #[.openFile "/w/W/B.lean" false (some ⟨2, 10⟩)]) s!"{cw.size}"
  let (s2, _) := s.handleAnswer
    (.references 3 #[(⟨0, 4⟩, ⟨0, 9⟩)] { indexed := true, name := "W.foo" })
  ck "references: indexed, no other use"
    (s2.message == "1 reference in this file (Enter jumps); no other built module uses W.foo")
    s2.message
  -- no `.ilean` data: as before (the other files are counted by text when there is a root)
  let (s3, _) := s.handleAnswer (.references 3 #[(⟨0, 4⟩, ⟨0, 9⟩), (⟨1, 10⟩, ⟨1, 15⟩)])
  ck "references: without .ilean data the message is unchanged"
    (s3.message == "2 references in this file (Enter jumps)" && s3.panel.refs.size == 2)
    s3.message

/-! ### The bridge with a slow fake engine -/

/-- A fake engine whose file is being checked while `busy` holds: its references answer covers
only the finished prefix then (nothing at the asked position), the two ranges once checked. -/
def slowEngine (busy : IO.Ref Bool) (asked : IO.Ref Nat) : Ideil.Engine.Engine :=
  { openDoc := fun _ _ => pure (), update := fun _ _ => pure (),
    status := do
      let b ← busy.get
      return { busy := b, label := "embedded", progressLine := none, lastError := none,
               finished := if b then none else some 0 },
    diagnostics := pure #[], goalsAt := fun _ => pure none, waitIdle := fun _ => pure true,
    restart := pure (), shutdown := pure (),
    referencesAt := fun _ => do
      asked.modify (· + 1)
      if ← busy.get then return #[]
      return #[⟨⟨0, 4⟩, ⟨0, 7⟩⟩, ⟨⟨1, 8⟩, ⟨1, 11⟩⟩] }

/-- A references request while the file is checked: the bridge waits, then answers in full,
also when an automatic request (the outline's) took the request slot meanwhile. -/
def bridgeTests (ck : Check) : IO Unit := withTempDir fun dir => do
  let path := dir / "Slow.lean"
  let text := "def foo := 1\nexample : foo = 1 := rfl\n"
  IO.FS.writeFile path text
  let busy ← IO.mkRef true
  let asked ← IO.mkRef 0
  let br ← EngineBridge.new {} path
  br.sh.engine.set (some (slowEngine busy asked))
  let doc : EditorDoc := { buf := Buffer.ofString text, doc := { path } }
  let s0 := (State.ofDoc doc 100 30).setCursorAt ⟨0, 5⟩
  let s := ((RunNav.handle .references s0).map (·.1)).getD s0
  let mut whileBusy : Array EngineUpdate := #[]
  let mut answer? : Option EngineUpdate := none
  let mut st := s
  let mut askedWhileBusy := 0
  for k in [0:400] do
    -- the file is checked after the tenth poll
    if k == 10 then
      askedWhileBusy ← asked.get
      busy.set false
    -- the outline asks for symbols meanwhile (an automatic request takes the slot)
    if k == 5 then st := st.navRequest .symbols (auto := true)
    let us ← EngineBridge.poll br st
    for u in us do
      st := st.applyEngineUpdate u
      if k < 10 then whileBusy := whileBusy.push u
      if u.references.isSome then answer? := some u
    if answer?.isSome then break
    IO.sleep 10
  let waitMsgs :=
    whileBusy.filter (·.message == some "Finding references when the file is checked…")
  ck "references while checking: no answer until the file is checked"
    (whileBusy.all (·.references.isNone) && askedWhileBusy == 0)
    s!"asked {askedWhileBusy} times while checking"
  ck "references while checking: one message says it waits"
    (waitMsgs.size == 1 && EngineBridge.refsWaitMessage ==
      "Finding references when the file is checked…") s!"{waitMsgs.size}"
  ck "references while checking: the full list once the file is checked"
    ((answer?.bind (·.references)).map (·.2.size) == some 2) ""
  let (done, _) := st.navTick
  ck "references while checking: never \"No references found\""
    (done.message == "2 references in this file (Enter jumps)" && done.panel.refs.size == 2)
    done.message

/-- Every check of this module. -/
def run (ck : Check) : IO Unit := do
  withTempDir fun root => do
    writeWorkspace root
    readerTests ck root
    findTests ck root
  reducerTests ck
  bridgeTests ck

end FindReferences
