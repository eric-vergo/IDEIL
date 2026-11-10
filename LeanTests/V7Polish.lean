import LeanTests.V6Pages

/-! Round 5 V7 checks (the last visual / interaction leftovers, `docs/status/WP5-V7.md`), run from
`LeanTests/Gui.lean`'s `main`. -/

namespace V7Polish

open Ideil.Core Ideil.Term Ideil.UI IdeilGui V3Chrome

/-- A GUI state with a tree `/w`: `src/` (a folder), `a.lean`, `README.md`; `a.lean` selected. -/
def treeState : State :=
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let t := (s.tree.setChildren "/w" #[("src", true), ("a.lean", false), ("README.md", false)]).1
  { s with tree := { t with sel := 2 } }

def run1 (s : State) (e : Event) : State × Array Cmd := s.update e
def cmd (s : State) (c : Command) : State × Array Cmd := s.update (.app (.command c))
def typeIn (s : State) (t : String) : State := t.toList.foldl (fun s c => (s.update (.key (.char c) {})).1) s
def press (s : State) (col row : Nat) (b : MouseButton := .left) : State × Array Cmd :=
  let (s, c) := s.update (.mouse { kind := .press, button := b, col, row })
  let (s, c2) := s.update (.mouse { kind := .release, button := b, col, row })
  (s, c ++ c2)
def creates (cs : Array Cmd) (p : String) : Bool := cs.any fun | .io (.createFile q) => q.toString == p | _ => false

/-- Item 1: the Explorer's inline name input. -/
def tree (check : Check) : IO Unit := do
  let s := treeState
  let l := layout s
  let (sn, _) := cmd s .treeNewFile
  let ti := sn.treeInline?
  check "V7 tree: New File… opens the input in the tree after the folder's sub-folders (row 2, inserted, depth 1)"
    (ti.map (fun t => (t.row, t.inserted, t.depth, t.isDir)) == some (2, true, 1, false)) s!"{repr ti}"
  check "V7 tree: no centred quick input (no pick box, no pick target), the tree.input target"
    (sn.pickGeo?.isNone && (PxPick.geo? sn).isNone && (PxTargets.find? sn "pick.input").isNone &&
     (PxTargets.find? sn "tree.input").isSome) ""
  let rows := PxSide.rows sn l
  check "V7 tree: the input row's label is the query (the default name), the rows below move down one"
    (rows[2]!.input && rows[2]!.label == "new-file.lean" && rows[3]!.label == "a.lean" && rows[4]!.label == "README.md") s!"{rows.map (·.label)}"
  check "V7 tree: the icon follows the typed extension"
    (((PxSide.rows (typeIn sn "notes.md") l)[2]!.icon.map (·.1)) == some PxIcons.cpMarkdown) ""
  check "V7 tree: the caret is the input's (1 point, in the side bar)"
    ((PxChrome.cursor? sn).any fun (x, _) => x < (l.px.get!).sidebar.x + (l.px.get!).sidebar.w) ""
  -- a duplicate: VS Code's message, the error colours, Enter keeps the input open
  let sd := typeIn sn "README.md"
  check "V7 tree: a duplicate name shows VS Code's message (an error)"
    (sd.treeInlineMsg? == some ("A file or folder **README.md** already exists at this location. Please choose a different name.", true)) s!"{sd.treeInlineMsg?}"
  let ops := PxSide.sidebarOps sd l.px.get!
  check "V7 tree: the message box in inputValidation.errorBackground / errorBorder, the name bold"
    (ops.any (fun | .rect _ _ _ _ c 0 _ => c == .rgb 0x3A 0x1D 0x1D | _ => false) &&
     ops.any (fun | .stroke _ _ _ _ c 1 0 _ => c == .rgb 0xBE 0x11 0x00 | _ => false) &&
     ops.any (· matches .text _ _ "README.md" 12 _ 700 _)) ""
  let (se, ce) := run1 sd (.key .enter {})
  check "V7 tree: Enter on an invalid name keeps the input open and asks nothing"
    (se.treeInline?.isSome && ce.isEmpty && (match se.overlay with | some (.quickPick q) => q.query == "README.md" | _ => false)) ""
  check "V7 tree: an empty name and a leading space get VS Code's messages (error / warning)"
    ((sn.treeInlineMessage? ti.get!.op "").map (·.2) == some true && (sn.treeInlineMessage? ti.get!.op " x").map (·.2) == some false) ""
  let (sx, _) := run1 sd (.key .esc {})
  check "V7 tree: Esc cancels" (sx.overlay.isNone && sx.treeInline?.isNone) ""
  -- Enter creates
  let (sc, cc) := run1 (typeIn sn "x.lean") (.key .enter {})
  check "V7 tree: Enter creates the file" (sc.overlay.isNone && creates cc "/w/x.lean") s!"{cc.size}"
  -- a press elsewhere: commit (a valid name), then the press acts on the row it shows (a.lean, shown on row 3)
  let (sb, cb) := press (typeIn sn "y.lean") (l.sidebar.x + 4) (l.sidebar.y + 3)
  check "V7 tree: a press on another row commits a valid name, then selects the row it shows"
    (sb.overlay.isNone && creates cb "/w/y.lean" && sb.tree.sel == 2) s!"{sb.tree.sel} {cb.size}"
  let (sv, cv) := press (typeIn sn "README.md") 60 10
  check "V7 tree: a press elsewhere with an invalid name cancels" (sv.overlay.isNone && !(creates cv "/w/README.md")) ""
  let (si, ci) := press sn (l.sidebar.x + 6) (l.sidebar.y + 2)
  check "V7 tree: a press on the input keeps it" (si.treeInline?.isSome && ci.isEmpty) ""
  -- New Folder: right under the folder's row; Rename: on the row itself
  let (sf, _) := cmd s .treeNewFolder
  check "V7 tree: New Folder… inserts its input right under the folder's row with a folder icon"
    (sf.treeInline?.map (fun t => (t.row, t.inserted, t.isDir)) == some (1, true, true) &&
     ((PxSide.rows sf l)[1]!.icon.map (·.1)) == some (PxIcons.folder false)) ""
  let (sr, _) := cmd s .treeRename
  check "V7 tree: Rename… edits the row in place (prefilled with the name)"
    (sr.treeInline?.map (fun t => (t.row, t.inserted)) == some (2, false) && (PxSide.rows sr l)[2]!.label == "a.lean" &&
     (PxSide.rows sr l)[3]!.label == "README.md") ""
  let (sr2, cr2) := press (typeIn sr "b.lean") 60 10
  check "V7 tree: a press elsewhere commits the rename"
    (sr2.overlay.isNone && cr2.any fun | .io (.renamePath a b) => a.toString == "/w/a.lean" && b.toString == "/w/b.lean" | _ => false) ""
  -- the terminal / no pixel chrome: the quick input as before
  let st := { s with pxGeom := none }
  let (stn, _) := cmd st .treeNewFile
  check "V7 tree: without pixel chrome the prompt stays the quick input" (stn.treeInline?.isNone && stn.pickGeo?.isSome) ""

/-- Item 2: the split's border at a point. -/
def split (check : Check) : IO Unit := do
  let s0 := guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let (s, _) := cmd s0 .splitEditor
  let fit (s : State) : State := let (c, r) := PxFrame.fitGrid s s.pxGeom.get!; { s with cols := c, rows := r }
  let s := fit s.syncPanePts
  let some p := (layout s).px | check "V7 split: px" false ""; return
  check "V7 split: the even split is point-exact: the border half the groups' room from their right edge"
    (p.splitCol > 0 && p.splitRightPt == p.splitRoom / 2 && p.splitX + p.splitRightPt == p.splitX + p.splitRoom / 2) s!"{p.splitCol} {p.splitX} {p.splitRoom}"
  let ts := PxFrame.tiles s
  let t2 := ts.find? (·.name == "editor2")
  let t1 := ts.find? (·.name == "editor")
  let tl := match t1, t2 with | some a, some b => if a.x < b.x then some (a, b) else some (b, a) | _, _ => none
  check "V7 split: the left group's cells end before the border, the right group's start one point after it"
    (tl.any fun (a, b) => a.x + a.src.w * p.geom.cellW / 100 ≤ p.splitX && b.x == p.splitX + 1) s!"{repr (ts.map fun t => (t.name, t.x, t.src.x, t.src.w))} {p.splitX} {p.geom.cellW} {p.splitRoom} {s.cols} {repr (layout s).splitBorder}"
  check "V7 split: the sash target is at the border" ((PxTargets.find? s "split.sash").map (·.x) == some (p.splitX - 2)) ""
  -- zoom: a bigger cell, the border stays
  let g := s.pxGeom.get!
  let g2 := { g with cellW := g.cellW * 15 / 12, cellH := g.cellH * 15 / 12, fontPt := 15 }
  let s2 := fit { s with pxGeom := some g2 }.syncPanePts
  check "V7 split: after a zoom the even split's border keeps its point"
    ((layout s2).px.any fun q => q.splitX == p.splitX && q.fits) s!"{((layout s2).px.map (·.splitX))} {p.splitX}"
  -- a dragged ratio (points) survives a zoom too
  let sd := fit { s with prefs := { s.prefs with splitPt := 400, splitWidth := Layout.splitCellsOf 400 g.cellW } }.syncPanePts
  let x0 := ((layout sd).px.map (·.splitX)).getD 0
  let sd2 := fit { sd with pxGeom := some g2 }.syncPanePts
  check "V7 split: a set split (400 points) keeps its border across a zoom"
    ((layout sd).px.any (·.splitRightPt == 400) && ((layout sd2).px.map (·.splitX)) == some x0) s!"{x0} {((layout sd2).px.map (·.splitX))}"
  check "V7 split: the cells of the right group round-trip through its points"
    ((List.range 60).all fun w => Layout.splitCellsOf (Layout.splitPtOf (w + 1) g.cellW) g.cellW == w + 1) ""
  -- a double click on the border evens the groups (VS Code's reset)
  let l := layout sd
  let bx := l.splitBorder.x
  let (se, _) := sd.update (.mouse { kind := .press, button := .left, col := bx, row := 5, clicks := 2 })
  check "V7 split: a double click on the sash evens the groups" (se.prefs.splitWidth == 0) s!"{se.prefs.splitWidth}"

def run (check : Check) : IO Unit := do
  tree check; split check

end V7Polish
