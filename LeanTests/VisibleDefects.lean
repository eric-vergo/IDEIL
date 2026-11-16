/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath
import LeanTests.SymlinkScanDeleteDialogs
import Ideil.UI.Panel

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
  let (r, b) ← PixelChrome.pxShell w h
  let some sh ← IdeilGui.step b {} { st := st } | return none
  r.events.set #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := t },
    .mouse { kind := .release, button := .left, col := 0, row := 0, target := t }]
  let some sh ← IdeilGui.step b {} sh | return none
  return some sh.st

/-- A GUI state on a `1280 × h` point window: one Lean document whose infoview (shown) has two
goals with hypotheses and one message, as `tests/gui/infoview_click.txt` has on `ok.lean`. -/
def infoviewState (h : Nat) : State :=
  let s := PixelChrome.guiDocs 1280 h #["/w/ok.lean"]
  let hyps : Array UIHyp := #[{ names := #["p", "q"], type := "Prop" },
    { names := #["hp"], type := "p" }, { names := #["hq"], type := "q" }]
  let g : UIGoals := { goals := #[{ userName? := some "left", hyps, type := "p" },
    { userName? := some "right", hyps, type := "q" }] }
  let d : Diag := { start := ⟨7, 0⟩, stop := ⟨7, 5⟩, severity := .info, message := "interp: 42" }
  let s := (s.setDiagnostics #[d]).modifyDoc fun e =>
    { e with info := e.info.apply g ⟨1, 13⟩ #[d] }
  PixelHitPath.run1 s .toggleInfoview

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
  let base := PixelChrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean"]
  let some s1 ← tap 1280 800 base "status:gotoLine" | check "tap shell" false ""; return
  check "status bar: a press on Ln, Col opens Go to Line"
    ((Probe.overlayText s1).startsWith "pick line")
    (Probe.overlayText s1)
  let some s2 ← tap 1280 800 s1 "card:status by -200 0" | check "tap shell" false ""; return
  check "status bar: a press on its empty middle closes the Go to Line prompt"
    (s2.overlay.isNone && s2.message.isEmpty) s!"{Probe.overlayText s2} {s2.message}"
  let some s3 ← tap 1280 800 s1 "status:gotoLine" | check "tap shell" false ""; return
  check "status bar: a press on Ln, Col with the prompt open opens it again, empty"
    ((Probe.overlayText s3).startsWith "pick line") (Probe.overlayText s3)
  let some p ← tap 1280 800 base "status:gotoLine" | check "tap shell" false ""; return
  let some p1 ← tap 1280 800 (PixelHitPath.run1 p .palette) "card:status by -200 0" |
    check "tap shell" false ""; return
  check "status bar: a press on its empty middle closes the command palette" p1.overlay.isNone
    (Probe.overlayText p1)

/-- Every target of the open find widget inside its box, and the box inside the editor's tile. -/
def findInside (s : State) : Bool :=
  match PxFind.frame? s, (layout s).px with
  | some (_, hs), some p =>
    let ed := (p.tiles.find? (·.name == "editor")).map p.tileRect |>.getD p.editor
    let inR (a b : PxRect) :=
      b.x ≤ a.x && a.x + a.w ≤ b.x + b.w && b.y ≤ a.y && a.y + a.h ≤ b.y + b.h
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
      PxFind.fit 150 == { w := 170, count := false, controls := false }) ""
  -- one group at every width from 300 to 1440 points: the widget and its buttons inside the editor
  let mut bad : Array Nat := #[]
  for i in [0:58] do
    let w := 300 + 20 * i
    let s := PixelChrome.guiDocs w 800 #["/w/a.lean"]
    let (s1, _) := update s (.app (.command .findReplace))
    if !findInside s1 then bad := bad.push w
  check "find: the widget and its buttons inside the editor at every window width (with replace)"
    bad.isEmpty s!"{bad}"
  -- an editor narrower than the collapsed widget (the window's own layout with its editor tile
  -- 150 points wide): the widget runs past the editor's left and is cut there, its hits too
  let (sn, _) := update (PixelChrome.guiDocs 1280 800 #["/w/a.lean"]) (.app (.command .find))
  let l0 := layout sn
  let edn : PxRect := ⟨600, 40, 150, 600⟩
  let ln := { l0 with px := l0.px.map fun p => { p with editor := edn, tiles := #[] } }
  let vm? := (PxFind.frame? sn).map (·.1)
  let hs := (vm?.map fun vm => PxFind.hits vm ln).getD #[]
  let box := hs.get? .box
  let ops := (vm?.map fun vm => PxFind.ops vm sn hs).getD #[]
  let lay := vm?.bind fun vm => PxFind.layer vm ln hs
  check "find: in an editor narrower than the widget it runs past the editor's left, cut by it"
    (box.any (·.x < edn.x) && ops.back? == some .unclip &&
      lay.isSome && (PxFind.cutTo edn (box.getD edn)).any (·.x == edn.x))
    s!"editor {(edn.x, edn.w)} box {box.map fun b => (b.x, b.w)}"
  -- the flow's case: two groups and the infoview at 1280 × 800, the right group focused
  let base := PixelChrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean", "/w/c.lean"]
  let s := PixelHitPath.run1 (PixelHitPath.run1 base .toggleInfoview) .splitEditor
  let (s1, _) := update s (.app (.command .find))
  let ed := ((layout s1).px.bind fun p => (p.tiles.find? (·.name == "editor")).map p.tileRect)
  check "find: two groups and the infoview: the widget and its × inside the focused group"
    (s1.find?.isSome && findInside s1)
    s!"{ed.map fun r => (r.x, r.w)} {(PxFind.frame? s1).map fun (_, hs) =>
      hs.map fun (p : VM.Find.Target × PxRect) => (p.2.x, p.2.w)}"
  let some s2 ← tap 1280 800 s1 "find.close" | check "tap shell" false ""; return
  check "find: a press on the widget's × in the narrow group closes it" s2.find?.isNone ""

/-- The cursor line's outline sits on the text's edge as VS Code's: in the GUI frame its left edge
is the first text cell's left point, and no edge reaches further into the first text cell than
that point and the line's top and bottom points; with the border unset (Dark 2026) every edge has
the colour of the cells it lies on, and with Dark Modern's border the edges are in it. -/
def lineOutline (check : Check) : IO Unit := do
  for (key, sp) in #[("Dark 2026", ThemeSpec.dark2026), ("Dark Modern", ThemeSpec.darkModern)] do
    let s := PixelChrome.guiDocs 1280 800 #["/w/a.lean"]
    let s := s.setTheme sp
    let l := layout s
    let some p := l.px | check s!"outline {key}: pixel layout" false ""; continue
    let scr := render s s.cols s.rows
    let y := l.text.y + (s.buf.cur.line - s.scrollLine)
    let ds := scr.decos.filter fun
      | .hline r _ _ _ _ _ => r == y | .vline _ r 1 _ _ _ => r == y | _ => false
    let pts := PxFrame.placeTiles (PxFrame.tiles s) p.geom.cellH
    let rects := ds.flatMap fun d => (PxFrame.decoOps s p pts d).filterMap fun
      | .rect x y w h _ _ _ => some (x, y, w, h) | _ => none
    let tx := p.colX l.text.x
    let (cx, cy) := p.cellPt pts l.text.x y
    let cw := p.geom.cellW / 100
    let ch := p.geom.cellH / 100
    -- the first text cell's inside, less its left, top and bottom point
    let inner : PxRect := ⟨cx + 1, cy + 1, cw - min cw 1, ch - min ch 2⟩
    let overlaps := rects.filter fun (x, y, w, h) =>
      x < inner.x + inner.w && inner.x < x + w && y < inner.y + inner.h && inner.y < y + h
    check s!"outline {key}: four edges, the left one on the text's left edge, none further in"
      (ds.size == 4 && rects.size == 4 && rects.any (fun (x, _, _, h) => h > 1 && x == tx) &&
        overlaps.isEmpty) s!"{rects} text {tx} inner {(inner.x, inner.y, inner.w, inner.h)}"
    let colours := ds.map fun
      | .hline _ _ _ _ c _ => c | .vline _ _ _ _ c _ => c | _ => .default
    let border := (sp.get .currentLineBorder).fg
    let cellBg (c r : Nat) : Color :=
      match (scr.get r c).style.bg with | .default => s.theme.editor.bg | b => b
    let ok := if border == .default then
        colours == #[cellBg l.text.x y, cellBg l.text.x y, cellBg l.text.x y, cellBg l.text.x y]
      else colours.all (· == border)
    check s!"outline {key}: the edges' colours (the cells' under an unset border, else the border)"
      ok s!"{reprStr colours} border {reprStr border}"

/-- The cursor line's outline in the unfocused group of a split, as VS Code: drawn there for a
theme without a line background (Dark Modern, its border), in both groups. -/
def otherGroupOutline (check : Check) : IO Unit := do
  let base := PixelChrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean"]
  let s := PixelHitPath.run1 base .splitEditor
  let s := s.setTheme ThemeSpec.darkModern
  let border := (ThemeSpec.darkModern.get .currentLineBorder).fg
  let scr := render s s.cols s.rows
  let tops := scr.decos.filter fun
    | .hline _ _ _ .top c _ => c == border | _ => false
  check "outline: in a split, the unfocused group's cursor line is outlined too (Dark Modern)"
    (s.theme.currentLineBg == .default && border != .default && tops.size == 2) s!"{tops.size}"

/-- The OUTLINE section does not follow the cursor, as VS Code's Outline view by default (Follow
Cursor off): the cursor moved to the last symbol leaves it at the top, and the cursor moved after a
wheel leaves it where the wheel put it. -/
def outlineStays (check : Check) : IO Unit := do
  let text := String.intercalate "\n" ((List.range 60).map fun i => s!"def d{i} := {i}")
  let syms := (List.range 60).toArray.map fun i =>
    ({ name := s!"d{i}", kind := "def", depth := 0, range := (⟨i, 0⟩, ⟨i, 12⟩),
       selection := (⟨i, 4⟩, ⟨i, 6⟩) } : UISymbol)
  let s := (LeanTests.Support.guiDoc "/w/o.lean" text).modifyDoc fun d =>
    { d with symbols := syms, symbolsGot := some d.editGen }
  let orc := Chrome.outlineRect s (layout s)
  let body := orc.h - min orc.h 1
  let (s1, _) := LeanTests.Support.keys s [.ctrlEnd]
  check "outline: the cursor at the last symbol leaves the section at its top"
    (!orc.isEmpty && body < 60 && s1.buf.cur.line ≥ 59 && Chrome.outlineScroll s1 body == 0)
    s!"{body} {s1.buf.cur.line} {Chrome.outlineScroll s1 body}"
  let wheel :=
    Event.mouse { kind := .wheelDown, button := .none, col := orc.x + 3, row := orc.y + 2 }
  let (s2, _) := LeanTests.Support.evs s [wheel]
  let k := Chrome.outlineScroll s2 body
  let (s3, _) := LeanTests.Support.keys s2 [.ctrlEnd]
  let (s4, _) := LeanTests.Support.keys s3 [.ctrlHome]
  check "outline: after the wheel the cursor's moves leave the section where the wheel put it"
    (k > 0 && Chrome.outlineScroll s3 body == k && Chrome.outlineScroll s4 body == k)
    s!"{k} {Chrome.outlineScroll s3 body} {Chrome.outlineScroll s4 body}"

/-- Mouse events at named targets through the stub shell (pixel chrome, `w × h` points), one
frame each; the state after them. -/
def mouseAt (w h : Nat) (st : State) (evs : List (MouseKind × String)) : IO (Option State) := do
  let (r, b) ← PixelChrome.pxShell w h
  let some sh ← IdeilGui.step b {} { st := st } | return none
  let mut sh := sh
  for (k, t) in evs do
    r.events.set #[.mouse { kind := k, button := .left, col := 0, row := 0, target := t }]
    let some sh' ← IdeilGui.step b {} sh | return none
    sh := sh'
  return some sh.st

/-- A press in the editor scroll bar's track off the thumb jumps there, as VS Code's default
(`editor.scrollbar.scrollByPage` off): the thumb centred on the press, not one page on; the pointer
then holds the thumb, so a drag goes on from there. -/
def trackJump (check : Check) : IO Unit := do
  let s := PixelChrome.guiDocs 1280 800 #["/w/long.lean"]
  let text := String.intercalate "\n" ((List.range 400).map fun i => s!"def d{i} := {i}")
  let s := s.modifyDoc fun d => { d with buf := Buffer.ofString text }
  let some i := s.scrollInfo .editor | check "track: the editor scrolls" false ""; return
  let some s1 ← mouseAt 1280 800 s
      [(.press, "scroll.track:editor"), (.release, "scroll.track:editor")]
    | check "track shell" false ""; return
  -- the slider spans the whole scroll range, to the last line at the top (VS Code's
  -- `editor.scrollBeyondLastLine`)
  let want := (i.total - 1) / 2
  let got := s1.scrollLine
  check "track: a press at the track's middle centres the thumb there (about half way), not a page"
    -- within one track row's worth of lines (the track is in rows)
    (let tol := i.total / i.visible + 1; got + tol ≥ want && got ≤ want + tol && got != i.visible)
    s!"{got} want {want} page {i.visible}"
  let some s2 ← mouseAt 1280 800 s [(.press, "scroll.track:editor by 0 -100"),
      (.drag, "scroll.track:editor by 0 100"), (.release, "scroll.track:editor by 0 100")]
    | check "track shell" false ""; return
  let some s3 ← mouseAt 1280 800 s [(.press, "scroll.track:editor by 0 -100"),
      (.release, "scroll.track:editor by 0 -100")]
    | check "track shell" false ""; return
  check "track: the press holds the thumb: a drag from it scrolls on, the release ends it"
    (s2.scrollLine > s3.scrollLine && s3.scrollLine > 0 && s2.drag.isNone)
    s!"{s3.scrollLine} → {s2.scrollLine}"

/-- C1 control characters (U+0080 to U+009F) in the editor's text: in the GUI's cells only U+0085
shows as U+FFFD and the others are drawn as the font draws them, as VS Code's editor
(`Screen.guiCellChar`); the terminal UI shows every one as U+FFFD (`Screen.safeChar`: raw, a C1
control would reach the host terminal as a control sequence), and bidirectional controls stay
marked in both. -/
def c1InText (check : Check) : IO Unit := do
  let line := "def s_c1 : String := \"a\u0080b\u0085c\u009Bd\u009Fe\""
  let s := PixelChrome.guiDocs 1280 800 #["/w/c1.lean"]
  let s := s.modifyDoc fun d => { d with buf := Buffer.ofString line }
  let scr := render s s.cols s.rows
  let l := layout s
  let row := (scr.cells.getD l.text.y #[]).extract l.text.x (l.text.x + 40)
  let shown := String.ofList (row.toList.map (·.ch))
  check "C1 controls in the GUI editor's cells: U+0085 as U+FFFD, the others as VS Code draws them"
    ((shown.splitOn "a\u0080b\uFFFDc\u009Bd\u009Fe").length > 1) shown.quote
  let tdoc : EditorDoc := { buf := Buffer.ofString (line ++ "\u202E") }
  let t : State := { docs := #[tdoc], cols := 100, rows := 20 }
  let ts := render t t.cols t.rows
  let tl := layout t
  let trow := String.ofList (((ts.cells.getD tl.text.y #[]).extract tl.text.x
    (tl.text.x + 60)).toList.map (·.ch))
  check "C1 controls in the terminal UI's cells: every one as U+FFFD, no raw C1 code point"
    ((trow.splitOn "a\uFFFDb\uFFFDc\uFFFDd\uFFFDe").length > 1 &&
      !trow.any fun c => 0x80 ≤ c.toNat && c.toNat < 0xA0) trow.quote
  check "C1 controls: a bidirectional control stays marked in both front ends"
    (!trow.contains '\u202E' && Screen.guiCellChar '\u202E' != '\u202E') trow.quote

/-- Every Unicode space other than U+0020 that VS Code's invisible-character highlight boxes shows
as `␣` in the GUI's pixel chrome, where file names are drawn (a hair space was a point wide, so
`hairsp<U+200A>x.lean` read as `hairspx.lean`); U+0020, a tab and the other characters as before. -/
def oddSpacesInNames (check : Check) : IO Unit := do
  let spaces : List Nat := [0xA0, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007,
    0x2008, 0x2009, 0x200A, 0x202F, 0x205F, 0x3000]
  let bad := spaces.filter fun n =>
    Ideil.Term.Screen.safeText s!"a{Char.ofNat n}b.lean" != "a␣b.lean"
  check "names: every space other than U+0020 in VS Code's invisible set shows as ␣ in chrome text"
    bad.isEmpty s!"{bad}"
  check "names: U+0020, a tab, U+1680 and the cells as before (a space's cell stays a blank)"
    (Ideil.Term.Screen.safeText "a b\tc\u1680d" == "a b c\u1680d" &&
      Ideil.Term.Screen.safeChar '\u200A' == '\u200A' &&
      Ideil.Term.Screen.safeChar '\u00A0' == '\u00A0') ""
  let (texts, titles) ← LeanTests.SymlinkScanDeleteDialogs.drawn
    (LeanTests.SymlinkScanDeleteDialogs.bidiState "hairsp\u200Ax.lean")
  let withName := texts.filter fun l => (l.splitOn "hairsp␣x.lean").length > 1
  check "names: the tab, the Explorer, the breadcrumbs and the title show hairsp␣x.lean"
    (withName.size ≥ 3 && !texts.any (fun l => (l.splitOn "hairspx").length > 1 ||
      (l.splitOn "\u200A").length > 1 || l.contains '\u200A') &&
      titles.any fun t => (t.splitOn "hairsp␣x.lean").length > 1)
    s!"{withName.size}: {texts.extract 0 6} {titles}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  allMessagesPress check
  promptOutsidePress check
  findNarrow check
  lineOutline check
  otherGroupOutline check
  outlineStays check
  trackJump check
  c1InText check
  oddSpacesInNames check

end LeanTests.VisibleDefects
