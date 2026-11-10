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

def run (check : Check) : IO Unit := do
  tree check

end V7Polish
