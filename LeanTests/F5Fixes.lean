import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import IdeilGui.Render

/-! F (round-3 final fix round) regression checks for QA6-501..516
(docs/decisions/WP3-F5-fixes.md), run from `LeanTests/Gui.lean`'s `main` on pure state and the
stub backend. -/

namespace F5Fixes

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

def docAt (path text : String) : EditorDoc := { buf := Buffer.ofString text, doc := { path := path } }

def run (check : Check) : IO Unit := do
  -- QA6-501: documented / attributed / private declarations get their mark on the keyword line
  -- (the ranges and selections are those of `tests/engine/fixtures/docdecl.status.expected`)
  let src := "/-- A documented theorem. -/\ntheorem a1 : 1 = 1 := rfl\n\ntheorem a2 : 2 = 2 := rfl\n\n/-- Documented, attributed and private:\nthe keyword is on line 9. -/\n@[simp]\nprivate theorem a3 : 3 = 3 := by\n  rfl\n\n/-- doc -/ protected def B.b4 : Nat := 4"
  let b := Buffer.ofString src
  let lines := (List.range b.lineCount).toArray.map b.getLine
  let dd (n : String) (s e sl : Nat) (sc : Nat) (st : UIDeclState) : UIDeclStatus :=
    { name := n, kind := "theorem", start := ⟨s, 0⟩, stop := ⟨e, 5⟩, sel := ⟨sl, sc⟩, status := st,
      constants := #[n] }
  let decls := #[dd "a1" 0 1 1 8 .accomplished, dd "a2" 3 3 3 8 .accomplished,
    dd "a3" 5 9 8 16 .accomplished, dd "B.b4" 11 11 11 25 .ok]
  let ds : UIDeclStatuses := { decls, text := lines, version := 1, coveredThroughLine := 12, complete := true }
  let ds := ds.mergeKernel { okLines := #[0, 3, 5, 11] }
  let marks := (List.range b.lineCount).map fun l => (Chrome.declAt ds b l).map (·.name)
  check "decl marks on the keyword lines of documented/attributed/private decls (QA6-501)"
    (marks == [none, some "a1", none, some "a2", none, none, none, none, some "a3", none, none, some "B.b4"])
    s!"{marks}"
  -- an edit inside the documented multi-line declaration still clears its mark
  let b2 := Buffer.ofString (src.replace "  rfl" "  rfl -- x")
  check "edit inside a documented decl clears its mark (QA6-501)"
    ((Chrome.declAt ds b2 8).isNone && (Chrome.declAt ds b2 1).isSome) ""
  let st : State := { State.ofDoc { buf := b } 100 30 with }
  let st := { st with docs := st.docs.modify 0 fun d => { d with declStatus := some ds } }
  check "declMark ✓✓ on a1 (QA6-501)" ((Chrome.declMark st 1).map (·.1) == some "✓✓")
    s!"{repr ((Chrome.declMark st 1).map (·.1))}"
  -- QA6-506: the test executables never touch the user's ~/.config/ideil (main sets the flags)
  let rf ← Ideil.Project.Tree.recentFile
  let tf ← Ideil.Project.ThemeFile.path
  let (saved, _) ← Ideil.Project.ThemeFile.saveHome Ideil.UI.ThemeSpec.darkPlus
  check "tests: no recent file, no theme file, theme Save writes nothing (QA6-506)"
    (rf.isNone && tf.isNone && !saved) s!"{rf} {tf} {saved}"

end F5Fixes
