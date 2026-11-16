/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Script
import LeanTests.QuickPickMouse
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse

/-!
# Recently used commands

Checks of recently used commands in the command palette, run from
`LeanTests/Gui.lean`'s `main`: `Command.key`, `QuickPick.commandItems gui mru`, the two record
points (`quickPickAccept`'s `.command` arm, `menuCommand`), the `×` of an MRU row, the palette's
right-press menu, `Palette: Clear Recently Used`, the commands file, and the cells
`tests/gui/palette_mru_mouse.txt` uses (`docs/decisions/WP4-W3-palette-mru.md`).
-/

namespace CommandMru

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs)
open LeanTests.Support.Mouse (click mouse press)

private def tui : State :=
  (State.ofDoc { buf := Buffer.ofString "def a := 1\ndef b := 2", doc := { path := "/w/a.lean" } }
      80 24).ensureVisible

private def pick? (s : State) : Option QuickPickState :=
  match s.overlay with | some (.quickPick q) => some q | _ => none

private def geo (s : State) : PickGeo := ((s.pickGeo?).map (·.2)).getD default

private def menuTitles (s : State) : Array String :=
  match s.overlay with | some (.contextMenu m) => m.items.map (·.title) | _ => #[]

/-- The labels of the filtered rows, in order. -/
private def labels (q : QuickPickState) : Array String :=
  q.filtered.filterMap fun (i, _) => (q.items[i]?).map (·.label)

private def labelAt (q : QuickPickState) (g : PickGeo) (c : Nat × Nat) : String :=
  match q.rowAt g c.1 c.2 with
  | some (k, _) => ((q.filtered[k]?).bind fun (i, _) => q.items[i]?).map (·.label) |>.getD ""
  | none => ""

private def isSaveMru (c : Cmd) : Bool := match c with | .io (.saveCommandMru _) =>
                                                         true | _ => false

/-- The palette as it was before W3 (the empty-MRU case must stay byte-identical). -/
private def oldItems (gui : Bool) : Array PickItem :=
  (Command.all.filter fun c => (gui || !c.guiOnly) && !c.hidden).map fun c =>
    { label := c.title, detail := ", ".intercalate (KeyMap.shellKeysFor gui c).toList, action :=
        .command c }

/-- The cells `tests/gui/palette_mru_mouse.txt` presses (140×40, chrome on: the palette hangs
under the command bar). -/
structure ScriptCells where
  /-- The palette's first row. -/
  row0 : Nat × Nat := (70, 1)
  /-- The `Redraw Screen` row. -/
  redrawRow : Nat × Nat := (70, 5)
  /-- The `×` of the first row. -/
  close0 : Nat × Nat := (97, 1)
  /-- The right-press menu's `Clear recently used` row. -/
  menuClear : Nat × Nat := (72, 2)
  /-- The right-press menu's `Forget` row. -/
  menuForget : Nat × Nat := (72, 3)
  /-- A cell outside the palette. -/
  outside : Nat × Nat := (36, 30)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. keys: unique, round trip, the Repr form
  let keys := Command.all.map (·.key)
  check "W3 keys: unique over Command.all"
    (keys.toList.eraseDups.length == keys.size) s!"{keys.size}"
  check "W3 keys: ofKey? c.key == some c for every command"
    (Command.all.all fun c => Command.ofKey? c.key == some c) ""
  check "W3 keys: save / openThemeEditor / clearCommandMru / setLanguage"
    (Command.save.key == "save" && Command.openThemeEditor.key == "openThemeEditor" &&
     Command.clearCommandMru.key == "clearCommandMru" && (Command.setLanguage "Lean 4").key ==
     "setLanguage" &&
     Command.ofKey? "setLanguage" == none && Command.ofKey? "nope" == none)
    s!"{Command.save.key} {(Command.setLanguage "Lean 4").key}"
  check "W3 noMru: setLanguage, clearCommandMru, palette, quit; not save"
    ((Command.setLanguage "x").noMru && Command.clearCommandMru.noMru && Command.palette.noMru &&
     Command.quit.noMru && !Command.save.noMru) ""
  -- 2. commandItems with an empty MRU is today's list
  check "W3 commandItems gui #[] unchanged (TUI and GUI)"
    (QuickPick.commandItems false #[] == oldItems false && QuickPick.commandItems true #[] ==
        oldItems true &&
     QuickPick.commandItems == oldItems false) ""
  -- 3. MRU first, section labels, the ×
  let its := QuickPick.commandItems false #["toggleSidebar"]
  check "W3 commandItems: View: Toggle Sidebar first, recently used, ×; the next row other commands"
    ((its[0]?.map (·.label)) == some "View: Toggle Sidebar" &&
     ((its[0]?.map (·.detail.endsWith "recently used")) == some true) &&
     ((its[0]?.bind (·.closeAction)) == some (.forgetMru "toggleSidebar")) &&
     ((its[1]?.map (·.detail.endsWith "other commands")) == some true) &&
     ((its[1]?.bind (·.closeAction)) == none) &&
     its.size == (oldItems false).size && (its.filter (·.label == "View: Toggle Sidebar")).size ==
     1)
    s!"{(its.extract 0 2).map (fun i => (i.label, i.detail))}"
  check "W3 commandItems: unknown keys and GUI-only commands in the TUI are skipped"
    (QuickPick.commandItems false #["nope", "zoomIn"] == oldItems false) ""
  -- 4. a palette accept records (and saves when mruOn); the key-driven command does not
  let on := { tui with mruOn := true }
  let (p, _) := Command.palette.run on
  let (p, _) := evs p ("Toggle Sidebar".toList.map fun c => .key (.char c))
  let (a, ac) := evs p [.key .enter]
  check "W3 palette accept: the key goes first, the save job is sent"
    (a.commandMru == #["toggleSidebar"] && ac.contains (.io (.saveCommandMru #["toggleSidebar"])))
        s!"{a.commandMru}"
  let (a2, ac2) := evs { tui with mruOn := false } [.key (.fn 1)]
  let (a2, _) := evs a2 ("Toggle Sidebar".toList.map fun c => .key (.char c))
  let (a2, ac2') := evs a2 [.key .enter]
  check "W3 palette accept with mruOn off: recorded, nothing saved"
    (a2.commandMru == #["toggleSidebar"] && !(ac2 ++ ac2').any isSaveMru) ""
  let (m, mc) := on.menuCommand .save
  check "W3 menuCommand .save records" (m.commandMru == #["save"] && mc.any isSaveMru)
      s!"{m.commandMru}"
  let (k, kc) := evs on [.key (.ctrl 's')]
  check "W3 a key-driven save does not record" (k.commandMru.isEmpty && !kc.any isSaveMru)
      s!"{k.commandMru}"
  let (mp, _) := on.menuCommand .palette
  check "W3 View ▸ Command Palette… is not recorded" (mp.commandMru.isEmpty && (pick? mp).isSome) ""
  -- the 11th command pushes the oldest out
  let many := (Command.all.filter (!·.noMru)).extract 0 11
  let big := many.foldl (fun s c => (s.recordCommand c).1) on
  check "W3 at most 10, newest first"
    (big.commandMru.size == 10 && big.commandMru[0]? == (many[10]?.map (·.key)) &&
     !big.commandMru.contains ((many[0]?.map (·.key)).getD "")) s!"{big.commandMru}"
  -- 5. Palette: Clear Recently Used from the palette: not recorded, the palette reopens empty
  let (c0, _) := { on with commandMru := #["save", "redraw"] }.menuCommand .palette
  let (c1, _) := evs c0 ("Clear Recently".toList.map fun c => .key (.char c))
  let (c2, cc) := evs c1 [.key .enter]
  check "W3 Clear Recently Used: list empty, not recorded, palette reopened, saved"
    (c2.commandMru.isEmpty &&
        ((pick? c2).map (fun q => q.effMode == .commands && q.query.isEmpty)) == some true &&
     cc.contains (.io (.saveCommandMru #[])) &&
     (((pick? c2).map labels).getD #[])[0]? == some "File: Save") s!"{c2.commandMru}"
  -- 6. ranking: with the query `sa`, the MRU's save before saveAll
  let (r0, _) := { on with commandMru := #["save"] }.menuCommand .palette
  let (r1, _) := evs r0 [.key (.char 's'), .key (.char 'a')]
  let ls := ((pick? r1).map labels).getD #[]
  let iSave := ls.findIdx? (· == "File: Save")
  let iAll := ls.findIdx? (· == "File: Save All")
  check "W3 ranking: query sa lists File: Save (MRU) before File: Save All"
    (match iSave, iAll with | some a, some b => a < b | _, _ => false) s!"{ls.extract 0 5}"
  -- 7. the ×: forget, the pick stays open with the rebuilt list
  let (x0, _) := { on with commandMru := #["redraw", "save"] }.menuCommand .palette
  let gx := geo x0
  let qx := (pick? x0).getD default
  let (x1, xc) := evs x0 (click gx.closeCol gx.firstItem)
  let qx1 := (pick? x1).getD default
  check "W3 ×: forgets the row's key, keeps the pick open, saves"
    (qx.rowAt gx gx.closeCol gx.firstItem == some (0, true) && x1.commandMru == #["save"] &&
     (pick? x1).isSome && (labels qx1)[0]? == some "File: Save" &&
     ((qx1.items[0]?).map (·.detail.endsWith "recently used")) == some true &&
     xc.contains (.io (.saveCommandMru #["save"]))) s!"{x1.commandMru} {(labels qx1).extract 0 2}"
  -- 8. the right-press menu: Clear recently used / Forget "<title>" / Close
  let (y1, _) := evs x0 [press (gx.x0 + 3) gx.firstItem .right]
  check "W3 right press on an MRU row: Clear recently used, Forget \"Redraw Screen\", Close"
    (menuTitles y1 == #["Clear recently used", "Forget \"Redraw Screen\"", "Close"])
        s!"{menuTitles y1}"
  let (y1b, _) := evs x0 [press (gx.x0 + 3) (gx.firstItem + 3) .right]
  check "W3 right press on another row: Clear recently used, Close"
    (menuTitles y1b == #["Clear recently used", "Close"]) s!"{menuTitles y1b}"
  let mr := match y1.overlay with | some (.contextMenu m) => m.rect | _ => {}
  let (y2, yc2) := evs y1 (click (mr.x + 2) (mr.y + 1))
  check "W3 Forget row: the key is gone, the palette reopened"
    (y2.commandMru == #["save"] && (pick? y2).isSome && yc2.any isSaveMru) s!"{y2.commandMru}"
  let (y3, _) := evs y1 (click (mr.x + 2) mr.y)
  check "W3 Clear recently used row: palette reopened with commandMru = #[]"
    (y3.commandMru.isEmpty && ((pick? y3).map (·.effMode == .commands)) == some true &&
     (((pick? y3).map labels).getD #[])[0]? == some "File: Save") s!"{y3.commandMru}"
  -- context-menu entries do not record (the bar menu's Command Palette…, here Clear)
  check "W3 context-menu Clear is not recorded" (!y3.commandMru.contains "clearCommandMru") ""
  -- 9. quick open's `>` mode shows the MRU too
  let (o0, _) := evs { on with commandMru := #["redraw"] } [.key (.ctrl 'p'), .key (.char '>')]
  check "W3 quick open > lists the MRU first"
    ((((pick? o0).map labels).getD #[])[0]? == some "Redraw Screen") ""
  -- 10. the Color Theme pick's accept is not a palette command: not recorded
  let tp := on.openThemePick
  let (tp1, _) := evs tp [.key .enter]
  check "W3 Color Theme pick accept is not recorded" tp1.commandMru.isEmpty s!"{tp1.commandMru}"
  -- 11. the commands file: parse, path, round trip
  check "W3 commandsPathFor: sibling of the config file"
    (Ideil.Project.Config.commandsPathFor "/tmp/x/config" == ("/tmp/x/commands" : System.FilePath))
        ""
  check "W3 parseCommands: known keys, no duplicates, at most 10"
    (Ideil.Project.Config.parseCommands "save\nnope\n save \nredraw\n\n" == #["save", "redraw"] &&
     (Ideil.Project.Config.parseCommands
       (String.join ((Command.all.extract 0 15).toList.map (·.key ++ "\n")))).size == 10) ""
  let tmp := ((← IO.getEnv "TMPDIR").getD "/tmp")
  let dir : System.FilePath := (tmp : System.FilePath) / s!"ideil-w3-{← IO.monoNanosNow}"
  try
    let f := Ideil.Project.Config.commandsPathFor (dir / "config")
    let ok ← Ideil.Project.Config.saveCommandsTo f #["toggleSidebar", "save"]
    let back ← Ideil.Project.Config.loadCommandsFrom f
    let missing ← Ideil.Project.Config.loadCommandsFrom (dir / "none")
    check "W3 saveCommandsTo / loadCommandsFrom round trip"
      (ok && back == #["toggleSidebar", "save"] && missing.isEmpty) s!"{back}"
  finally
    try IO.FS.removeDirAll dir catch _ => pure ()
  check "W3 commandsPath: none while the test main disables config files"
    ((← Ideil.Project.Config.commandsPath).isNone &&
        (← Ideil.Project.Config.loadCommands).isEmpty &&
     !(← Ideil.Project.Config.saveCommands #["save"])) ""
  -- 12. the GUI script's cells (tests/gui/palette_mru_mouse.txt), pinned here
  let sc : ScriptCells := {}
  let g0 := { QuickPickMouse.gui with mruOn := true }
  let (s1, _) := g0.menuCommand .palette
  let g1 := geo s1
  let q1 := (pick? s1).getD default
  check "W3 script: palette row 0 is File: Save; the outside cell is outside the box"
    (labelAt q1 g1 sc.row0 == "File: Save" && !g1.box.contains sc.outside.1 sc.outside.2)
    s!"{labelAt q1 g1 sc.row0} {repr g1}"
  let (s2, _) := evs s1 (click sc.row0.1 sc.row0.2)
  let (s3, _) := s2.menuCommand .palette
  let g3 := geo s3
  let q3 := (pick? s3).getD default
  let closeCell := (g3.closeCol, sc.row0.2)
  check "W3 script: File: Save recorded, first with recently used and its × cell"
    (s2.commandMru == #["save"] && labelAt q3 g3 sc.row0 == "File: Save" &&
     q3.rowAt g3 closeCell.1 closeCell.2 == some (0, true) && closeCell == sc.close0)
    s!"{s2.commandMru} close {closeCell}"
  let (s4, _) := evs s3 (click sc.close0.1 sc.close0.2)
  let g4 := geo s4
  let q4 := (pick? s4).getD default
  check "W3 script: × keeps the pick open; Redraw Screen under its cell"
    (s4.commandMru.isEmpty && (pick? s4).isSome && labelAt q4 g4 sc.redrawRow == "Redraw Screen")
    s!"{labelAt q4 g4 sc.redrawRow}"
  let (s5, _) := evs s4 (click sc.redrawRow.1 sc.redrawRow.2)
  let (s6, _) := s5.menuCommand .palette
  let (s7, _) := evs s6 (click sc.row0.1 sc.row0.2 .right)
  let mrow (c : Nat × Nat) (s : State) : Option Nat :=
    match s.overlay with | some (.contextMenu m) => m.rowAt c.1 c.2 | _ => none
  check "W3 script: Redraw recorded; right press on row 0: Forget at its cell"
    (s5.commandMru == #["redraw"] && mrow sc.menuForget s7 == some 1 &&
     menuTitles s7 == #["Clear recently used", "Forget \"Redraw Screen\"", "Close"])
     s!"{menuTitles s7} {mrow sc.menuForget s7}"
  let (s8, _) := evs s7 (click sc.menuForget.1 sc.menuForget.2)
  let (s9, _) := evs s8 (click sc.redrawRow.1 sc.redrawRow.2)
  let (s10, _) := s9.menuCommand .palette
  let (s11, _) := evs s10 (click sc.row0.1 sc.row0.2 .right)
  check "W3 script: Forget reopened the palette empty; Redraw again; Clear at its cell"
    (s8.commandMru.isEmpty && (pick? s8).isSome && s9.commandMru == #["redraw"] &&
        mrow sc.menuClear s11 == some 0) ""
  let (s12, _) := evs s11 (click sc.menuClear.1 sc.menuClear.2)
  let q12 := (pick? s12).getD default
  let (s13, _) := evs s12 (click sc.outside.1 sc.outside.2)
  check "W3 script: Clear reopened the palette, no section label; outside closes"
    (s12.commandMru.isEmpty && (pick? s12).isSome &&
        !(q12.items.any (·.detail.endsWith "recently used")) &&
     !(q12.items.any (·.detail.endsWith "other commands")) && s13.overlay.isNone) ""
  match Script.parse "menu View Command Palette…" with
  | .ok steps => check "W3 script parse: menu View Command \
        Palette…" (steps == #[.input #[.app (.command .palette)]]) ""
  | .error e => check "W3 script parse" false e

end CommandMru
