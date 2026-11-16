/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.CellPagesPixel
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures
import Ideil.UI.Draw.Frame
import Ideil.UI.Panel

/-!
# Visual and interaction leftovers

Checks of the last visual and interaction leftovers (`docs/status/WP5-V7.md`), run from
`LeanTests/Gui.lean`'s `main`.
-/

namespace InteractionLeftovers

open Ideil.Core Ideil.Term Ideil.UI IdeilGui PixelChrome
open LeanTests.Support (Check)

/-- A GUI state with a tree `/w`: `src/` (a folder), `a.lean`, `README.md`; `a.lean` selected. -/
def treeState : State :=
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let t := (s.tree.setChildren "/w" #[("src", true), ("a.lean", false), ("README.md", false)]).1
  { s with tree := { t with sel := 2 } }

private def run1 (s : State) (e : Event) : State × Array Cmd := s.update e
private def cmd (s : State) (c : Command) : State × Array Cmd := s.update (.app (.command c))
private def typeIn (s : State) (t : String) : State :=
    t.toList.foldl (fun s c => (s.update (.key (.char c) {})).1) s
private def press (s : State) (col row : Nat) (b : MouseButton := .left) : State × Array Cmd :=
  let (s, c) := s.update (.mouse { kind := .press, button := b, col, row })
  let (s, c2) := s.update (.mouse { kind := .release, button := b, col, row })
  (s, c ++ c2)
private def creates (cs : Array Cmd) (p : String) : Bool :=
    cs.any fun | .io (.createFile q) => q.toString == p | _ => false

/-- Item 1: the Explorer's inline name input. -/
def tree (check : Check) : IO Unit := do
  let s := treeState
  let l := layout s
  let (sn, _) := cmd s .treeNewFile
  let ti := sn.treeInline?
  check
      "V7 tree: New File… opens the input in the tree after the folder's sub-folders (row 2, \
            inserted, depth 1)"
    (ti.map (fun t => (t.row, t.inserted, t.depth, t.isDir)) == some (2, true, 1, false))
        s!"{repr ti}"
  check "V7 tree: no centred quick input (no pick box, no pick target), the tree.input target"
    (sn.pickGeo?.isNone && (PxPick.geo? sn).isNone && (PxTargets.find? sn "pick.input").isNone &&
     (PxTargets.find? sn "tree.input").isSome) ""
  let rows := PxSide.rows sn l
  check
      "V7 tree: the input row's label is the query (the default name), the rows below move down one"
    (rows[2]!.input && rows[2]!.label == "new-file.lean" && rows[3]!.label == "a.lean" &&
        rows[4]!.label == "README.md") s!"{rows.map (·.label)}"
  check "V7 tree: the icon follows the typed extension"
    (((PxSide.rows (typeIn sn "notes.md") l)[2]!.icon.map (·.1)) == some PxIcons.cpMarkdown) ""
  check "V7 tree: the caret is the input's (1 point, in the side bar)"
    ((PxChrome.cursor? sn).any fun (x, _) => x < (l.px.get!).sidebar.x + (l.px.get!).sidebar.w) ""
  let sf0 := { sn with focus := .sidebar }
  check
      "V7 sweep: while the inline input is open the tree's selection has no focus ring (the input \
            has the one)"
    (!(PxSide.sidebarOps sf0 l.px.get!).any fun | .stroke _ _ _ 22 _ 1 0 _ => true | _ => false) ""
  -- a duplicate: VS Code's message, the error colours, Enter keeps the input open
  let sd := typeIn sn "README.md"
  check "V7 tree: a duplicate name shows VS Code's message (an error)"
    (sd.treeInlineMsg? ==
        some
        ("A file or folder **README.md** already exists at this location. Please choose a \
              different name.", true)) s!"{sd.treeInlineMsg?}"
  let ops := PxSide.sidebarOps sd l.px.get!
  check "V7 tree: the message box in inputValidation.errorBackground / errorBorder, the name bold"
    (ops.any (fun | .rect _ _ _ _ c 0 _ => c == .rgb 0x3A 0x1D 0x1D | _ => false) &&
     ops.any (fun | .stroke _ _ _ _ c 1 0 _ => c == .rgb 0xBE 0x11 0x00 | _ => false) &&
     ops.any (· matches .text _ _ "README.md" 12 _ 700 _)) ""
  let (se, ce) := run1 sd (.key .enter {})
  check "V7 tree: Enter on an invalid name keeps the input open and asks nothing"
    (se.treeInline?.isSome && ce.isEmpty &&
        (match se.overlay with | some (.quickPick q) => q.query == "README.md" | _ => false)) ""
  check "V7 tree: an empty name and a leading space get VS Code's messages (error / warning)"
    ((sn.treeInlineMessage? ti.get!.op "").map (·.2) == some true &&
        (sn.treeInlineMessage? ti.get!.op " x").map (·.2) == some false) ""
  let (sx, _) := run1 sd (.key .esc {})
  check "V7 tree: Esc cancels" (sx.overlay.isNone && sx.treeInline?.isNone) ""
  -- Enter creates
  let (sc, cc) := run1 (typeIn sn "x.lean") (.key .enter {})
  check "V7 tree: Enter creates the file" (sc.overlay.isNone && creates cc "/w/x.lean")
      s!"{cc.size}"
  -- a press elsewhere: commit (a valid name), then the press acts on the row it shows (a.lean,
  -- shown on row 3)
  let (sb, cb) := press (typeIn sn "y.lean") (l.sidebar.x + 4) (l.sidebar.y + 3)
  check "V7 tree: a press on another row commits a valid name, then selects the row it shows"
    (sb.overlay.isNone && creates cb "/w/y.lean" && sb.tree.sel == 2) s!"{sb.tree.sel} {cb.size}"
  let (sv, cv) := press (typeIn sn "README.md") 60 10
  check "V7 tree: a press elsewhere with an invalid name cancels"
      (sv.overlay.isNone && !(creates cv "/w/README.md")) ""
  let (si, ci) := press sn (l.sidebar.x + 6) (l.sidebar.y + 2)
  check "V7 tree: a press on the input keeps it" (si.treeInline?.isSome && ci.isEmpty) ""
  -- New Folder: right under the folder's row; Rename: on the row itself
  let (sf, _) := cmd s .treeNewFolder
  check "V7 tree: New Folder… inserts its input right under the folder's row with a folder icon"
    (sf.treeInline?.map (fun t => (t.row, t.inserted, t.isDir)) == some (1, true, true) &&
     ((PxSide.rows sf l)[1]!.icon.map (·.1)) == some (PxIcons.folder false)) ""
  let (sr, _) := cmd s .treeRename
  check "V7 tree: Rename… edits the row in place (prefilled with the name)"
    (sr.treeInline?.map (fun t => (t.row, t.inserted)) == some (2, false) &&
        (PxSide.rows sr l)[2]!.label == "a.lean" &&
     (PxSide.rows sr l)[3]!.label == "README.md") ""
  let (sr2, cr2) := press (typeIn sr "b.lean") 60 10
  check "V7 tree: a press elsewhere commits the rename"
    (sr2.overlay.isNone && cr2.any fun | .io (.renamePath a b) =>
                                         a.toString == "/w/a.lean" && b.toString ==
                                         "/w/b.lean" | _ => false) ""
  -- the terminal / no pixel chrome: the quick input as before
  let st := { s with pxGeom := none }
  let (stn, _) := cmd st .treeNewFile
  check "V7 tree: without pixel chrome the prompt stays the quick input"
      (stn.treeInline?.isNone && stn.pickGeo?.isSome) ""

/-- Item 2: the split's border at a point. -/
def split (check : Check) : IO Unit := do
  let s0 := guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let (s, _) := cmd s0 .splitEditor
  let fit (s : State) : State :=
      let (c, r) := PxFrame.gridFor s s.pxGeom.get!; { s with cols := c, rows := r }
  let s := fit s.syncPanePts
  let some p := (layout s).px | check "V7 split: px" false ""; return
  check
      "V7 split: the even split is point-exact: the border half the groups' room from their right \
            edge"
    (p.splitCol > 0 && p.splitRightPt == p.splitRoom / 2 && p.splitX + p.splitRightPt ==
        p.splitX + p.splitRoom / 2) s!"{p.splitCol} {p.splitX} {p.splitRoom}"
  let ts := PxFrame.tiles s
  let t2 := ts.find? (·.name == "editor2")
  let t1 := ts.find? (·.name == "editor")
  let tl := match t1, t2 with | some a, some b =>
                                if a.x < b.x then some (a, b) else some (b, a) | _, _ => none
  check
      "V7 split: the left group's cells end before the border, the right group's start one point \
            after it"
    (tl.any fun (a, b) => a.x + a.src.w * p.geom.cellW / 100 ≤ p.splitX && b.x == p.splitX + 1)
        s!"{repr (ts.map fun t => (t.name, t.x, t.src.x, t.src.w))} {p.splitX} {p.geom.cellW} \
              {p.splitRoom} {s.cols} {repr (layout s).splitBorder}"
  check "V7 split: the sash target is at the border"
      ((PxTargets.find? s "split.sash").map (·.x) == some (p.splitX - 2)) ""
  -- zoom: a bigger cell, the border stays
  let g := s.pxGeom.get!
  let g2 := { g with cellW := g.cellW * 15 / 12, cellH := g.cellH * 15 / 12, fontPt := 15 }
  let s2 := fit { s with pxGeom := some g2 }.syncPanePts
  check "V7 split: after a zoom the even split's border keeps its point"
    ((layout s2).px.any fun q => q.splitX == p.splitX && LeanTests.Support.tilesFit q)
        s!"{((layout s2).px.map (·.splitX))} {p.splitX}"
  -- a dragged ratio (points) survives a zoom too
  let sd := fit { s with prefs :=
                           { s.prefs with splitPt := 400, splitWidth :=
                                            Layout.splitCellsOf 400 g.cellW } }.syncPanePts
  let x0 := ((layout sd).px.map (·.splitX)).getD 0
  let sd2 := fit { sd with pxGeom := some g2 }.syncPanePts
  check "V7 split: a set split (400 points) keeps its border across a zoom"
    ((layout sd).px.any (·.splitRightPt == 400) && ((layout sd2).px.map (·.splitX)) == some x0)
        s!"{x0} {((layout sd2).px.map (·.splitX))}"
  check "V7 split: the cells of the right group round-trip through its points"
    ((List.range 60).all fun w =>
        Layout.splitCellsOf (Layout.splitPtOf (w + 1) g.cellW) g.cellW == w + 1) ""
  -- a double click on the border evens the groups (VS Code's reset)
  let l := layout sd
  let bx := l.splitBorder.x
  let (se, _) :=
      sd.update (.mouse { kind := .press, button := .left, col := bx, row := 5, clicks := 2 })
  check "V7 split: a double click on the sash evens the groups" (se.prefs.splitWidth == 0)
      s!"{se.prefs.splitWidth}"

/-- Item 3: the image tab's status items. -/
def image (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let info : ImageInfo := { w := 64, h := 48, format := "PNG", bytes := 191 }
  let s := s.modifyDoc fun d =>
      { d with kind := .image info, doc := { d.doc with path := "/w/alpha.png" } }
  check "V7 image: VS Code's status entries: Whole Image, 64x48, 191B"
      (Chrome.statusRightParts s == #["Whole Image", "64x48", "191B"])
      s!"{Chrome.statusRightParts s}"
  let s4 := s.modifyDoc fun d => { d with img := { d.img with scalePct := 400 } }
  check "V7 image: a zoom shows its percent" ((Chrome.statusRightParts s4)[0]? == some "400%") ""
  check "V7 image: VS Code's file sizes (B, KB / MB with two decimals)"
    (Chrome.vsFileSize 191 == "191B" && Chrome.vsFileSize 1536 == "1.50KB" &&
        Chrome.vsFileSize (5 * 1048576 + 52429) == "5.05MB") s!"{Chrome.vsFileSize 1536}"
  check "V7 image: no scale text or info row over the picture (they are status items)"
    (!(PxImage.ops s).any fun | .text _ _ t _ _ _ _ =>
                                t == "fit" || t.startsWith "alpha.png" | _ => false) ""
  check "V7 image: the terminal keeps no right items on an image tab"
      (Chrome.statusRightParts { s with pxGeom := none } == #[]) ""

/-- Item 4: the search results' tree. -/
def search (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let hits : Array SearchHit :=
      #[{ path := "/w/A.lean", pos := ⟨1, 4⟩, len := 5, text := "    exact foo" },
    { path := "/w/A.lean", pos := ⟨7, 2⟩, len := 5, text := "  exact bar" },
    { path := "/w/sub/B.lean", pos := ⟨0, 0⟩, len := 5, text := "exact" }]
  let ss := { s with build := { s.build with visible := true }, panel :=
                       { s.panel with tab := .search, search :=
                                        { query := "exact", hits, root := "/w" }, searchSel := 2 } }
  let ops := PxPanelList.ops ss
  check "V7 search: match rows without line numbers (the selected row keeps its number)"
    (!ops.any (· matches .text _ _ "2" 12 _ _ _) && !ops.any (· matches .text _ _ "8" 12 _ _ _) &&
        ops.any (· matches .text _ _ "1" 12 _ _ _)) ""
  let some tw :=
      PxTargets.find? ss "panel.twistie:A.lean" | check "V7 search: twistie target" false ""; return
  let (sc, rest) :=
      PxPanelList.twistieEvents ss
      #[{ kind := .press, button := .left, col := 0, row := 0, pt := some tw.centre }]
  check
      "V7 search: a press on a file's twistie collapses it (its rows go, chevron-right), the press \
            taken"
    (rest.isEmpty && sc.listCollapsed.size == 1 && (PxPanelList.drows sc).size == 3 &&
     (PxPanelList.ops sc).any
     (fun | .icon c _ _ 16 _ _ => c == Codicon.cp "chevron-right" | _ => false))
     s!"{(PxPanelList.drows sc).size}"
  let (so, _) :=
      PxPanelList.twistieEvents sc
      #[{ kind := .press, button := .left, col := 0, row := 0, pt := some tw.centre }]
  check "V7 search: a second press expands it"
      (so.listCollapsed.isEmpty && (PxPanelList.drows so).size == 5) ""
  let sel := { sc with panel := { sc.panel with searchSel := 0 } }
  check "V7 search: the selection's file stays open" ((PxPanelList.drows sel).size == 5) ""

/-- Item 5: the theme designer's preview is the app's own drawing of a sample scene: no pixel
painter of its own draws a copy of the infoview or the status bar. -/
def sample (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let te := (update (Command.run .openThemeEditor s).1 (.focus true)).1
  let te := (update (te.select (.slot .editor .fg)) (.focus true)).1
  -- the window's frame, the composed scene embedded in it: its cells and its ops' texts in the
  -- preview
  let fr := Draw.frame te
  let rg := te.themeRegions
  let p := (ThemeEditor.previewPt? te).getD {}
  let txt := (List.range rg.preview.h).map (fun i => fr.rowText (rg.preview.y + i)) ++
    (fr.chrome.filterMap fun
      | .text x y t .. => if p.contains x y then some t else none
      | _ => none).toList
  -- the preview's own pixel layer is the probe line and outlines: no copy of the scene's text
  let own := (PxThemeSample.ops te).filterMap fun | .text _ _ t .. => some t | _ => none
  check "V7 sample: the preview shows the scene's infoview and status bar, drawn by the app"
    (own.size ≤ 1 && !own.any (fun t => (t.splitOn "⊢").length > 1 ||
        (t.splitOn "engine:").length > 1) &&
      txt.any (fun t => (t.splitOn "⊢").length > 1) &&
      txt.any (fun t => (t.splitOn "engine:").length > 1)) s!"{txt.take 3} {own}"
  check "V7 sample: nothing on another tab" ((PxThemeSample.ops s).isEmpty) ""

/-- Item 6: the Build output's links. -/
def output (check : Check) : IO Unit := do
  let s := guiDocs 1440 900 #["/w/a.lean"]
  let lines := #["✖ [4/5] Building P.Bad", "error: P/Bad.lean:6:8: Unknown identifier 'x'", "done"]
  let e : BuildEntry :=
      { label := "P/Bad.lean:6:8", line := 6, col := 8, isError := true, inOpenFile :=
          false, outLine := 1 }
  let sb := { s with build :=
                       { s.build with visible := true, data :=
                                        { lines, entries := #[e], summary := "exit 1" } }, panel :=
                       { s.panel with tab := .build } }
  let ls := PxPanelList.buildLinks sb
  check "V7 output: the entry's file:line:col is a link over its cells"
      (ls.size == 1 && ls[0]!.2.1 == "P/Bad.lean:6:8") s!"{ls.size}"
  check "V7 output: nothing drawn until the pointer is over it" (PxPanelList.linkOps sb).isEmpty ""
  let some (r, _, _) := ls[0]? | return
  let sh := { sb with hoverPt := some (r.x + 4, r.y + 4) }
  let ops := PxPanelList.linkOps sh
  let c := (sh.theme.get .linkActive).fg
  check
      "V7 output: under the pointer: the label in editorLink.activeForeground (the editor font), \
            underlined"
    (ops.any (fun | .text _ _ "P/Bad.lean:6:8" _ c' 1400 _ => c' == c | _ => false) &&
     ops.any (fun | .rect _ _ w 1 c' _ _ => w == r.w && c' == c | _ => false)) ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  tree check; split check; image check; search check; sample check; output check

end InteractionLeftovers
