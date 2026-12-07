/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import IdeilGui.WebSync
import Ideil.UI.PxFrame
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Timing
import LeanTests.Support.Fixtures

/-!
# Pixel chrome foundation tests

Checks of the pixel chrome foundation (`docs/design/pixel-chrome.md`), run from
`LeanTests/Gui.lean`'s `main`: the stub's log line for every primitive, `PxLayout` invariants at
1280×800, 1920×1200 and HiDPI 200 %, the mouse in points, the status bar's pieces, ops and hit
targets (in points = in cells), the pixel status bar through the reducer and the stub shell.
-/

namespace PixelChromeBase

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (guiDoc Check tilesFit)

/-- A GUI state with the chrome on and the pixel geometry of a `w × h` point window (Menlo 12 at
`dpi`: a 7.22 × 18 point cell). -/
def guiPx (w h : Nat) (dpi : Nat := 200) (m : UiMetrics := {}) : State :=
  let g : PxGeom := { winW := w, winH := h, cellW := 722, cellH := 1800, dpi }
  let s := guiDoc "/w/a.lean" "def a := 1\ndef b := 2\n" g.cols g.rows
  let s := { s with pxGeom := some g, uiMetrics := m }
  -- the grid the point layout derives for the window
  let (cols, rows) := PxFrame.gridFor s g
  { s with cols, rows }

/-- Areas of rectangles that must tile the window. -/
def area (r : PxRect) : Nat := r.w * r.h

private def overlap (a b : PxRect) : Bool :=
  !a.isEmpty && !b.isEmpty && a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h &&
      b.y < a.y + a.h

private def inside (a b : PxRect) : Bool :=
    b.x ≤ a.x && a.x + a.w ≤ b.x + b.w && b.y ≤ a.y && a.y + a.h ≤ b.y + b.h

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. every primitive's stub log line; chrome resent only when it changes
  let r ← Stub.new 10 2
  let b := Stub.backend r
  let ops : Array ChromeOp := #[.rect 0 0 10 5 (.rgb 1 2 3), .rect 1 1 4 4 (.rgb 255 0 0) 3 128,
    .stroke 2 2 6 6 (.rgb 0 0 255) 1 4, .line 0 9 10 9 (.rgb 0 255 0) 2,
    .text 3 4 "Ln 1" 12 (.rgb 204 204 204) 700,
    .icon Codicon.gitBranch 5 6 16 (.rgb 255 255 255), .clip 0 0 8 8, .unclip]
  let scr : Screen := { Screen.blank 10 2 with chrome := ops }
  let _ ← frame b none scr
  let log := (← Stub.take r).filter (·.startsWith "ui ")
  check "stub: one log line per primitive"
    (log == #["ui clear", "ui rect 0 0 10 5 010203ff", "ui round 1 1 4 4 ff000080 r3",
          "ui stroke 2 2 6 6 0000ffff r4 t1",
      "ui line 0 9 10 9 t2 00ff00ff", "ui text 3 4 12 700 ccccccff \"Ln 1\"", "ui icon ec6f 5 6 16 \
            ffffffff",
      "ui clip 0 0 8 8", "ui unclip"]) s!"{log}"
  let _ ← frame b (some scr) scr
  check "stub: unchanged chrome is not resent" ((← Stub.take r).all (!·.startsWith "ui ")) ""
  let _ ← frame b (some scr) { scr with chrome := #[] }
  check "stub: no chrome → one clear"
      (((← Stub.take r).filter (·.startsWith "ui ")) == #["ui clear"]) ""
  -- the measuring defaults (stub, terminal): the fixed rule
  check "stub: measureUiText / uiAdvances default rule"
    ((← b.measureUiText "ab" 12 400) == 1320 && (← b.uiAdvances "a" 12 400) == #[1440, 660]) ""
  -- 2. the composed layout: the cards inside the window and apart, each tile inside
  -- its card, the status area the bottom 28 points, the grid fitted
  for (w, h, dpi) in [(1280, 800, 100), (1920, 1200, 100), (1280, 800, 200), (1440, 900, 200)] do
    let s := guiPx w h dpi
    let l := layout s
    let some p := l.px | check s!"compose {w}x{h}: px" false ""
    let cards := [p.title, p.activity, p.sidebar, p.editor, p.panel, p.status]
    let disjoint := cards.all fun a => cards.all fun b => a == b || !overlap a b
    check
        s!"compose {w}x{h} @{dpi}%: cards inside the window and apart, tiles in their cards, \
              fitted"
      (disjoint && cards.all (fun c => c.isEmpty || inside c p.window) && tilesFit p &&
       p.status == ⟨0, h - 28, w, 28⟩ && p.activity.x == 4 && p.activity.w == 44 &&
       p.tiles.all (fun t => inside (p.tileRect t) p.window) &&
       PxFrame.gridFor s p.geom == (s.cols, s.rows) && l.status.w == s.cols &&
       l.status.y + 1 == s.rows)
      s!"{repr p.editor} {repr p.status} {s.cols}x{s.rows}"
    check
        s!"compose {w}x{h} @{dpi}%: tab strip 32 under the 32 title, breadcrumbs 22, text from \
            the tile"
      (p.rowBand l.tabBar.y == (33, 32) && p.rowBand l.breadcrumbs.y == (65, 22) && p.textTop ==
          87 &&
       p.cellPt p.tiles l.text.x l.text.y == (p.colX l.text.x, 87))
       s!"{p.rowBand l.tabBar.y} {p.textTop}"
    check s!"hitPt {w}x{h} @{dpi}%: status area → status, text point → text, gaps → none"
      (l.hitPt 5 (h - 3) == some .status &&
       l.hitPt (p.colX l.text.x + 20) (p.textTop + 5) == some .text &&
       (VM.Hit.Map.of s).cellAt? 2 200 true == none) ""
  -- window size for cols × rows: the band added under the grid rows
  check "windowFor: cells plus the band"
      (({ winW := 0, winH := 0, cellW := 722, cellH := 1800 } : PxGeom).windowFor 100 31 ==
        (722, 562)) ""
  -- 3. the mouse in points: at 200 % pixels halve; the band is the status row, the slack the row
  -- above
  let words : Array UInt32 := #[0, 100, 1700, 0, 100, 1670, 5, 300, 40]
  let ms := Mouse.decodePt 14 36 200 (some (1690, 46)) words
  check "decodePt: band → status row, slack → message row, points"
    (ms.map (fun m => (m.row, m.pt)) ==
        #[(46, some (50, 850)), (45, some (50, 835)), (1, some (150, 20))]) s!"{repr ms}"
  check "decodePt: no band = decode + points"
      ((Mouse.decodePt 14 36 200 none words).map (·.row) == (Mouse.decode 14 36 words).map (·.row))
      ""
  -- 4. the status text's pieces
  let ps := PxChrome.pieces
      " IDEiL  ⊗ 0 ⚠ 0  a.lean  Ln 1, Col 1  | embedded idle | check: -  F1 commands"
  check "pieces: cut at | and double spaces"
    (ps.map (·.2.2) ==
        #["IDEiL", "⊗ 0 ⚠ 0", "a.lean", "Ln 1, Col 1", "|", "embedded idle", "|", "check: -",
          "F1 commands"] &&
     ps[0]!.1 == 1 && ps[3]! == (25, 11, "Ln 1, Col 1")) s!"{ps}"
  -- 5. the status bar ops: the band, text in it, icons when the font is there
  let s := guiPx 1440 900 200 { icons := true }
  let sops := PxChrome.statusOps s
  let band := ((layout s).px.map (·.statusItems)).getD {}
  check "status ops: 12 pt text inside the item band (874..896), icons for ⊗ ⚠"
    (band == ⟨0, 874, 1440, 22⟩ &&
     sops.all (fun | .text _ y _ 12 _ _ _ =>
                     874 ≤ y && y + 15 ≤ 896 | .text .. => false | _ => true) &&
     sops.any (fun | .icon cp _ _ 16 _ _ => cp == Codicon.error | _ => false) &&
     sops.any (fun | .text _ _ t _ _ _ _ => (t.splitOn "Ln ").length > 1 | _ => false))
     s!"{repr sops}"
  let sNo := { s with uiMetrics := {} }
  check "status ops: no Codicons → the glyphs stay text"
      (!(PxChrome.statusOps sNo).any (· matches .icon ..)) ""
  check "status ops: none without pixel geometry"
      (PxChrome.ops { s with pxGeom := none } |>.isEmpty) ""
  -- 6. hit targets: a point on an item hits what a cell click on that column hits; the reducer acts
  let p := (layout s).px.get!
  let segs := PxChrome.segments s.uiMetrics (statusText s) p.statusItems p.geom.cellW .packed
  let same := segs.all fun g =>
    let x := g.x + g.w / 2
    RunChrome.statusHitM s { kind := .press, col := 0, row := s.rows - 1, pt := some (x, 885) } ==
      RunChrome.statusHit s g.col
  check "status hit (packed): every item's centre in points = its first cell"
      (same && segs.size ≥ 5) s!"{segs.size}"
  match segs.find? (·.text.startsWith "Ln ") with
  | none => check "status: the Ln item" false (statusText s)
  | some g =>
    let m : Mouse :=
        { kind := .press, button := .left, col := 0, row := s.rows - 1, pt := some (g.x + 2, 890) }
    let (s1, _) := update s (.mouse m)
    check "status click in points: Ln opens Go to Line" (s1.overlay.isSome) s!"{repr g}"
  let mOff : Mouse :=
      { kind := .press, button := .left, col := 0, row := s.rows - 1, pt := some (1439, 890) }
  check "status click between items: nothing" (RunChrome.statusHitM s mOff).isNone ""
  check "pointer shape: a hand over an item in points"
      (shapeAt s 0 (s.rows - 1) (some ((segs.find? (·.text.startsWith "Ln ")).get!.x + 2, 890)) ==
        .pointingHand) ""
  -- packed placement: increasing, measured, hit → the item's first column
  let pk := PxChrome.segments s.uiMetrics (statusText s) p.statusItems p.geom.cellW .packed
  let (lg, rg) := PxChrome.groups (PxChrome.pieces (statusText s))
  check
      "packed: left group from x 15, 6 apart (label margins), the right group ends 15 from the \
            edge, no `|`"
    (pk.size == lg.size + rg.size && pk[0]!.x == 15 && !pk.any (·.text == "|") &&
     (List.range (lg.size - min lg.size 1)).all
     (fun i => pk[i]!.x + pk[i]!.w + 6 == pk[i + 1]!.x) &&
     (pk.back?.any fun g => g.x + g.w + 15 == 1440) && (rg[0]?.any (·.2.2.startsWith "Ln ")) &&
     pk.all (fun g => PxChrome.hitCol pk .packed 722 0 (g.x + 1) == some g.col)) s!"{repr pk}"
  -- the hovered item gets `statusBarItem.hoverBackground` behind its label box
  let g0 := pk[1]!
  let hovOps := PxChrome.statusOps { s with hoverPt := some (g0.x + 2, 885) }
  let hov := (s.theme.get .statusItemHoverBg).bg
  check "status hover: the item under the pointer has the hover background, the others none"
    (hovOps.any (· == .rect g0.x 874 g0.w 22 hov) &&
        !(PxChrome.statusOps s).any (· matches .rect _ 874 _ 22 _ _ _)) ""
  -- 7. UiMetrics: tables, widths, ellipsis
  let f : UiFace :=
      { size := 12, lineBox := 1413, adv := UiMetrics.chars.map fun c =>
          if c == 'W' then 1100 else 650 }
  let um : UiMetrics := { faces := #[f] }
  check "UiMetrics: table widths, line box, ellipsis within the width"
    (um.width 12 400 "WaW" == 2850 && um.widthPt 12 400 "a" == 7 && um.lineBox 12 == 14 &&
     um.width 12 400 (um.ellipsize 12 400 "abcdefghij" 30) ≤ 3000 &&
     (um.ellipsize 12 400 "abcdefghij" 30).endsWith "…" &&
     um.ellipsize 12 400 "ab" 30 == "ab" && um.width 13 400 "a" == 715) ""
  -- 8. the stub shell with pixel chrome: geometry, the width table and the status ops each frame
  let r ← Stub.new 120 33
  r.pixRef.set (1440, 1200)
  r.dpiRef.set 200
  r.fontRef.set 12
  let pb := { Stub.backend r with pixelChrome := true }
  let st := { (guiPx 720 600 200) with pxGeom := none }
  let some sh ← IdeilGui.step pb {} { st } | check "shell step" false ""; return
  let log ← Stub.take r
  check "shell: pxGeom and the width table set, the status band drawn"
    (sh.st.pxGeom.any (fun g => g.winW == 720 && g.winH == 600 && g.dpi == 200) &&
        sh.st.uiMetrics.faces.size == 6 &&
     log.any (· == "ui tiles-here") && log.any (·.startsWith "tiles ") &&
     log.any (·.startsWith "ui text")) s!"{log.filter (·.startsWith "ui")}"
  -- 9. web view rects: the cell → point conversion follows the tile
  let sw := guiPx 1440 900 200
  let lw := layout sw
  let pw := lw.px.get!
  let d : WebDraw := { id := 1, url := "u", x := lw.text.x, y := lw.text.y, w := 20, h := 5 }
  check "web view rect = the text tile's points"
    (PxFrame.webRect sw d == some (pw.colX lw.text.x, pw.textTop, 20 * 722 / 100, 5 * 18))
        s!"{PxFrame.webRect sw d}"

/-- The GUI frame cost with the pixel status bar on a 50,000-line Lean buffer: render + chrome ops +
the backend plan, first frame and the frame after a keystroke (as `LeanTests/Unit.lean`'s 50k check,
here through the GUI path at 1440 × 900 points). -/
def timing (check : Check) : IO Unit := do
  let line := "theorem t (p q : Prop) (hp : p) (hq : q) : p ∧ q := by exact ⟨hp, hq⟩"
  let text := "\n".intercalate (List.replicate 50000 line)
  let s0 := guiPx 1440 900 200
  let s0 := { s0 with docs := #[{ doc := { path := "/w/big.lean" }, buf := Buffer.ofString text }] }
  let s0 := (s0.setCursorAt ⟨49999, 0⟩).ensureVisible
  let frameOf (s : State) (prev : Option Screen) : Screen × Nat :=
    let scr := render s s.cols s.rows
    let scr := PxFrame.screen s scr  -- the composed frame
    (scr, (IdeilGui.plan prev scr).size)
  let ((s1, scr1, n1), first) ← LeanTests.Support.timeOfPure fun _ =>
    let s1 := s0.prepareFrame
    let (scr1, n1) := frameOf s1 none
    (s1, scr1, n1)
  let (s2, _) := update s1 (.key (.char 'x'))
  -- the keystroke frame in CPU time, so a loaded machine does not fail it
  let ((s2, n2), kms, kwall) ← LeanTests.Support.timedPure fun _ =>
    let s2 := s2.prepareFrame
    (s2, (frameOf s2 (some scr1)).2)
  -- the status bar's own share: its ops 100 times on the same state
  let (k, ops) ← LeanTests.Support.timeOf do
    let mut k := 0
    for i in [0:100] do
      k := k + (PxChrome.ops { s2 with message := toString i }).size
    return k
  LeanTests.Support.say note!"pixel chrome ops: {(ops / 100).usText} µs per frame ({k / 100} ops)"
  LeanTests.Support.say
      note!"GUI frame (composed, all chrome in pixels), 50k lines: first frame {first.msText} ms \
            ({n1} ops), keystroke frame {kms.msText} ms CPU ({kwall.msText} ms wall; {n2} ops, \
            chrome {scr1.chrome.size})"
  LeanTests.Support.boundCheck check
      "timing: 50k keystroke frame with the pixel status bar < 100 ms" kms (.ofMs 100)
    note!"CPU time; {kwall.msText} ms wall" (strict := true)
  check "timing: the 50k keystroke frame draws its ops and the pixel chrome"
    (n2 > 0 && scr1.chrome.size > 5) s!"{n2} ops, chrome {scr1.chrome.size}"

end PixelChromeBase
