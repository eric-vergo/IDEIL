/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.V3Chrome
import LeanTests.R6B5aHit

/-!
# Small visible defects

Checks of small defects in what the user sees, each through the stub shell as a user meets it.
-/

namespace LeanTests.VisibleDefects

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- Press and release at the named target `t` in one frame of the stub shell (pixel chrome,
`w × h` points); the state after it. -/
def tap (w h : Nat) (st : State) (t : String) : IO (Option State) := do
  let (r, b) ← V3Chrome.pxShell w h
  let some sh ← IdeilGui.step b {} { st := st } | return none
  r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := t },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := t }]
  let some sh ← IdeilGui.step b {} sh | return none
  return some sh.st

/-- A GUI state on a `1280 × h` point window: one Lean document whose infoview (shown) has two
goals with hypotheses and one message, as `tests/gui/infoview_click.txt` has on `ok.lean`. -/
def infoviewState (h : Nat) : State :=
  let s := V3Chrome.guiDocs 1280 h #["/w/ok.lean"]
  let hyps : Array UIHyp := #[{ names := #["p", "q"], type := "Prop" },
    { names := #["hp"], type := "p" }, { names := #["hq"], type := "q" }]
  let g : UIGoals := { goals := #[{ userName? := some "left", hyps, type := "p" },
    { userName? := some "right", hyps, type := "q" }] }
  let d : Diag := { start := ⟨7, 0⟩, stop := ⟨7, 5⟩, severity := .info, message := "interp: 42" }
  let s := (s.setDiagnostics #[d]).modifyDoc fun e =>
    { e with info := e.info.apply g ⟨1, 13⟩ #[d] }
  R6B5aHit.run1 s .toggleInfoview

/-- A press on the infoview's `All Messages` heading expands it at every window height where the
heading is shown (whole, or in part under the last whole row), and a second press collapses it. -/
def allMessagesPress (check : Check) : IO Unit := do
  let t := "infoview.section:All_Messages"
  let mut shown := 0
  let mut bad : Array Nat := #[]
  for i in [0:60] do
    let h := 360 + 7 * i
    let s := infoviewState h
    if !(PxTargets.targets s).any (·.1 == t) then continue
    shown := shown + 1
    let some s1 ← tap 1280 h s t | bad := bad.push h; continue
    let some s2 ← tap 1280 h s1 t | bad := bad.push h; continue
    let ok := Infoview.isCollapsed s.cur.info (.section .allMessages) &&
      !Infoview.isCollapsed s1.cur.info (.section .allMessages) &&
      !Infoview.isCollapsed s1.cur.info (.section .tacticState) &&
      Infoview.isCollapsed s2.cur.info (.section .allMessages)
    if !ok then bad := bad.push h
  check "infoview: a press on All Messages expands it and a second press collapses it, at every \
    window height that shows the heading" (shown > 20 && bad.isEmpty) s!"shown {shown}, bad {bad}"

/-- A press outside an open input prompt (Go to Line, a pick with no list) closes it, as VS Code's
quick input closes when it loses the focus: on the status bar's empty middle the prompt closes and
nothing opens; on the `Ln, Col` item the prompt closes and that item's command opens Go to Line
again (in VS Code too: the quick input hides, then the item's command shows it). At 1280 points the
item covers the status bar's centre, which is why a press at the bar's centre seemed to leave the
prompt open. -/
def promptOutsidePress (check : Check) : IO Unit := do
  let base := V3Chrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean"]
  let some s1 ← tap 1280 800 base "status:gotoLine" | check "tap shell" false ""; return
  check "status bar: a press on Ln, Col opens Go to Line" ((Probe.overlayText s1).startsWith "pick line")
    (Probe.overlayText s1)
  let some s2 ← tap 1280 800 s1 "card:status by -200 0" | check "tap shell" false ""; return
  check "status bar: a press on its empty middle closes the Go to Line prompt"
    (s2.overlay.isNone && s2.message.isEmpty) s!"{Probe.overlayText s2} {s2.message}"
  let some s3 ← tap 1280 800 s1 "status:gotoLine" | check "tap shell" false ""; return
  check "status bar: a press on Ln, Col with the prompt open opens it again, empty"
    ((Probe.overlayText s3).startsWith "pick line") (Probe.overlayText s3)
  let some p ← tap 1280 800 base "status:gotoLine" | check "tap shell" false ""; return
  let some p1 ← tap 1280 800 (R6B5aHit.run1 p .palette) "card:status by -200 0" |
    check "tap shell" false ""; return
  check "status bar: a press on its empty middle closes the command palette" p1.overlay.isNone
    (Probe.overlayText p1)

/-- Every target of the open find widget inside its box, and the box inside the editor's tile. -/
def findInside (s : State) : Bool :=
  match PxFind.frame? s, (layout s).px with
  | some (_, hs), some p =>
    let ed := (p.tiles.find? (·.name == "editor")).map p.tileRect |>.getD p.editor
    let inR (a b : PxRect) := b.x ≤ a.x && a.x + a.w ≤ b.x + b.w && b.y ≤ a.y && a.y + a.h ≤ b.y + b.h
    match hs.get? .box with
    | some box => inR box ed && hs.all fun (_, r) => inR r box
    | none => false
  | _, _ => false

/-- The find widget in a narrow editor group: VS Code's rules (`PxFind.fit`), every button inside
the widget and the widget inside its group; its `×` closes it (two groups and the infoview at
1280 × 800 points, as `tests/gui/chrome_v3_mouse.txt`). -/
def findNarrow (check : Check) : IO Unit := do
  check "find: VS Code's widths (419; less the 43 points; 257; 170 without the controls)"
    (PxFind.fit 1000 == { w := 419, count := true, controls := true } &&
      PxFind.fit 455 == { w := 412, count := true, controls := true } &&
      PxFind.fit 447 == { w := 404, count := false, controls := true } &&
      PxFind.fit 378 == { w := 257, count := false, controls := true } &&
      PxFind.fit 329 == { w := 257, count := false, controls := true } &&
      PxFind.fit 328 == { w := 170, count := false, controls := false } &&
      PxFind.fit 150 == { w := 136, count := false, controls := false }) ""
  -- one group at every width from 300 to 1440 points: the widget and its buttons inside the editor
  let mut bad : Array Nat := #[]
  for i in [0:58] do
    let w := 300 + 20 * i
    let s := V3Chrome.guiDocs w 800 #["/w/a.lean"]
    let (s1, _) := update s (.app (.command .findReplace))
    if !findInside s1 then bad := bad.push w
  check "find: the widget and its buttons inside the editor at every window width (find and replace)"
    bad.isEmpty s!"{bad}"
  -- the flow's case: two groups and the infoview at 1280 × 800, the right group focused
  let base := V3Chrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean", "/w/c.lean"]
  let s := R6B5aHit.run1 (R6B5aHit.run1 base .toggleInfoview) .splitEditor
  let (s1, _) := update s (.app (.command .find))
  let ed := ((layout s1).px.bind fun p => (p.tiles.find? (·.name == "editor")).map p.tileRect)
  check "find: two groups and the infoview: the widget and its × inside the focused group"
    (s1.find?.isSome && findInside s1)
    s!"{ed.map fun r => (r.x, r.w)} {(PxFind.frame? s1).map fun (_, hs) => hs.map fun (p : VM.Find.Target × PxRect) => (p.2.x, p.2.w)}"
  let some s2 ← tap 1280 800 s1 "find.close" | check "tap shell" false ""; return
  check "find: a press on the widget's × in the narrow group closes it" s2.find?.isNone ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  allMessagesPress check
  promptOutsidePress check
  findNarrow check

end LeanTests.VisibleDefects
