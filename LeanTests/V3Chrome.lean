import LeanTests.V1Pixel
import Ideil.UI.PxTargets
import IdeilGui.Script

/-! Round 5 V3 checks (the chrome rebuilt on the pixel layer, `docs/decisions/WP5-V3-chrome.md`), run
from `LeanTests/Gui.lean`'s `main`: the composed frame (tiles, cards, the cursor and images at their
points), the named targets and the scripted `@name` steps through the stub shell, and one block per
chrome element. -/

namespace V3Chrome

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

/-- `V1Pixel.guiPx` with documents `paths` (the first active). -/
def guiDocs (w h : Nat) (paths : Array String) (dpi : Nat := 200) (m : UiMetrics := { icons := true }) : State :=
  let s := V1Pixel.guiPx w h dpi m
  let docs : Array EditorDoc := paths.map fun p => { doc := { path := (System.FilePath.mk p) }, buf := Buffer.ofString "def a := 1\ndef b := 2\n" }
  let s := { s with docs := if docs.isEmpty then s.docs else docs, active := 0 }
  let (cols, rows) := PxFrame.fitGrid s s.pxGeom.get!
  { s with cols, rows }

/-- The stub shell with pixel chrome on a `w × h` point window at 200 %. -/
def pxShell (w h : Nat) : IO (Stub.Rec × Backend) := do
  let r ← Stub.new 100 30
  r.pixRef.set (w * 2, h * 2)
  r.dpiRef.set 200
  r.fontRef.set 12
  return (r, { Stub.backend r with pixelChrome := true, iconsAvailable := pure true })

def run (check : Check) : IO Unit := do
  -- 1. the composed frame: tiles, the cards under them, the cursor at its tile's point
  let s := guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let l := layout s
  let p := l.px.get!
  let scr := PxFrame.screen s (render s s.cols s.rows)
  check "V3 frame: tiles = the layout's (6 numbers each), a tiles marker after the cards, no cell decorations"
    (scr.tiles.size == 6 * (PxFrame.tiles s false).size && scr.decos.isEmpty &&
     (scr.chrome.findIdx? (· == .tiles)).any (· ≥ 2) && scr.chrome[0]? == some (.rect 0 0 1440 900 (s.theme.get .titleBar).bg)) ""
  check "V3 frame: the cursor at its cell's point in the text tile"
    (scr.cursorPt == some (p.colX l.text.x, p.textTop)) s!"{scr.cursorPt}"
  -- 2. named targets: the status items by what they do, inside the item band
  let ts := PxTargets.targets s
  check "V3 targets: status:gotoLine and status:problems inside the status items' band; cards named"
    ((PxTargets.find? s "status:gotoLine").any (fun r => r.y == p.statusItems.y && r.h == 22) &&
     (PxTargets.find? s "status:problems").isSome && (PxTargets.find? s "card:editor") == some p.editor &&
     ts.all (fun (n, _) => !n.contains ' ')) s!"{ts.map (·.1)}"
  -- 3. scripts: `@name` steps parse to target events
  check "V3 script: mouse press @name / move @name"
    ((Script.parseLine "mouse press @status:gotoLine") matches .ok (some (.input #[.mouse { kind := .press, target := "status:gotoLine", .. }])) &&
     (Script.parseLine "move @status:problems") matches .ok (some (.input #[.mouse { kind := .drag, button := .none, target := "status:problems", .. }]))) ""
  -- 4. the shell resolves a scripted target to its point and the reducer acts on it
  let (r, b) ← pxShell 1440 900
  let st := { (guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step b {} { st } | check "V3 shell" false ""; return
  r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := "status:gotoLine" },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := "status:gotoLine" }]
  let some sh ← IdeilGui.step b {} sh | check "V3 shell 2" false ""; return
  check "V3 shell: a scripted press on @status:gotoLine opens Go to Line (point → status row)"
    (sh.st.overlay.isSome && sh.st.pxGeom.isSome) s!"{sh.st.message}"
  let _ ← Stub.take r
  -- the grid follows the window: the composed fit, not the backend's size
  let g := sh.st.pxGeom.get!
  check "V3 shell: the grid is the composed fit of the window" ((sh.st.cols, sh.st.rows) == PxFrame.fitGrid sh.st g) ""
  -- 5. real mouse events in points become the cell they stand for
  let lm := layout sh.st
  let pm := lm.px.get!
  let m : Mouse := { kind := .press, button := .left, col := 0, row := 0, pt := some (pm.colX lm.text.x + 3, pm.textTop + 20) }
  let m' := remapMouse sh.st m
  check "V3 remap: a press in the text tile → its cell; in a gap → outside the grid"
    (m'.col == lm.text.x && m'.row == lm.text.y + 1 &&
     (remapMouse sh.st { m with pt := some (2, 300) }).col == sh.st.cols) s!"{m'.col} {m'.row}"

end V3Chrome
