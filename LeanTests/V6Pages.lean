import LeanTests.V5Polish

/-! Round 5 V6 checks (the remaining cell pages on the pixel layer, `docs/status/WP5-V6.md`), run from
`LeanTests/Gui.lean`'s `main`: op-log geometry, named targets and states per surface. -/

namespace V6Pages

open Ideil.Core Ideil.Term Ideil.UI IdeilGui V3Chrome

/-- A Lean document with two goals in the infoview (shown, with the chrome's buttons). -/
def withGoals (s : State) : State :=
  let h : UIHyp := { names := #["h₁"], type := "a ≤ b" }
  let gs : UIGoals := { goals := #[{ userName? := some "left", hyps := #[{ names := #["a", "b"], type := "Nat" }, h], type := "a + b = b + a" },
    { userName? := some "right", hyps := #[h], type := "a ≤ c" }] }
  let s := { s with prefs := { s.prefs with infoview := true, chrome := { s.prefs.chrome with infoButtons := true } } }
  s.modifyDoc fun d => { d with info := { d.info with goals := gs } }

def infoview (check : Check) : IO Unit := do
  let s := withGoals (guiDocs 1440 900 #["/w/a.lean"])
  let some (st, rs) := PxInfoBody.rows? s | check "V6 infoview: rows" false ""; return
  let ops := PxInfoBody.ops s
  check "V6 infoview: the GUI state draws with the Lean 4 extension's colours" st.gui ""
  check "V6 infoview: the section head in the UI font (13) with a chevron codicon and the goal count in goalCount"
    (ops.any (fun | .text _ _ "Tactic state" 13 _ 400 _ => true | _ => false) &&
     ops.any (fun | .icon cp _ _ 16 _ _ => cp == Codicon.cp "chevron-down" | _ => false) &&
     ops.any (fun | .text _ _ "2 goals" 13 c 600 _ => c == (s.theme.get .infoTurnstile).fg | _ => false)) ""
  check "V6 infoview: each goal head gets a 14 point twistie; the case labels in infoview.case"
    ((ops.filter fun | .icon cp _ _ 14 _ _ => cp == Codicon.cp "chevron-down" | _ => false).size == 2 &&
     (Infoview.render st s.theme ((layout s).infoview.w - 1)).any fun r =>
       r.any fun c => c.ch == 'c' && c.style.fg == (s.theme.get .infoCase).fg) ""
  check "V6 infoview: hypothesis names in infoview.hyp, the turnstile in infoview.turnstile (cells)"
    (let rows := Infoview.render st s.theme ((layout s).infoview.w - 1)
     rows.any (fun r => r.any fun c => c.ch == 'h' && c.style.fg == (s.theme.get .infoHyp).fg) &&
     rows.any (fun r => r.any fun c => c.ch == '⊢' && c.style.fg == (s.theme.get .infoTurnstile).fg && c.style.bold)) ""
  check "V6 infoview: the terminal keeps its styles (no gui flag without pixel geometry)"
    (!({ s with pxGeom := none }.infoState.gui)) ""
  check "V6 infoview: rows stand on their own cell bands (one row per body row from the top)"
    (rs.size ≥ 10 && rs.all (fun r => r.box.h ≥ s.pxGeom.get!.cellH / 100) &&
     (rs.zip (rs.drop 1)).all fun (a, b) => b.box.y == a.box.y + a.box.h) s!"{rs.size} {rs.map (·.box.h)} {rs.map (·.box.y)}"
  let some rb := PxTargets.find? s "infoview.restart" | check "V6 infoview: restart target" false ""; return
  check "V6 infoview: Restart File is a primary button (26 high) with its target"
    (rb.h == 26 && ops.any (fun | .text _ _ "Restart File" 13 _ _ _ => true | _ => false) &&
     ops.any (fun | .rect x y _ 26 _ 4 => x == rb.x && y == rb.y | _ => false)) s!"{repr rb}"
  -- the button's upper part (over the blank row) is the restart row's cell
  let some rr := rs.find? (·.role == .restart) | check "V6 infoview: restart row" false ""; return
  let c := PxFrame.toCell s (rb.x + 10) (rb.y + 2) true
  check "V6 infoview: a press on the button's top edge is the restart row"
    (c.map (·.2) == some ((layout s).infoview.y + 1 + (rs.findIdx? (·.k == rr.k)).get!)) s!"{c}"
  check "V6 infoview: targets infoview.section:Tactic_state and infoview.goal:1 / 2"
    ((PxTargets.find? s "infoview.section:Tactic_state").isSome && (PxTargets.find? s "infoview.goal:2").isSome) ""
  -- collapsed: chevron-right
  let s2 := s.modifyDoc fun d => { d with info := Infoview.toggle d.info (.section .tacticState) }
  check "V6 infoview: a collapsed section shows chevron-right and no goal heads"
    ((PxInfoBody.ops s2).any (fun | .icon cp _ _ 16 _ _ => cp == Codicon.cp "chevron-right" | _ => false) &&
     (PxTargets.find? s2 "infoview.goal:1").isNone) ""

def run (check : Check) : IO Unit := do
  infoview check

end V6Pages
