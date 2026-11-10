import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import IdeilGui.WebSync

/-! Round 5 V1 checks (pixel chrome foundation, `docs/decisions/WP5-V1-pixel-chrome.md`), run from
`LeanTests/Gui.lean`'s `main`: the stub's log line for every primitive, `PxLayout` invariants at
1280×800, 1920×1200 and HiDPI 200 %, the mouse in points, the status bar's pieces, ops and hit
targets (in points = in cells), the pixel status bar through the reducer and the stub shell. -/

namespace V1Pixel

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

/-- A GUI state with the chrome on and the pixel geometry of a `w × h` point window (Menlo 12 at
`dpi`: a 7.22 × 18 point cell). -/
def guiPx (w h : Nat) (dpi : Nat := 200) (m : UiMetrics := {}) : State :=
  let g : PxGeom := { winW := w, winH := h, cellW := 722, cellH := 1800, dpi }
  let s : State := { docs := #[{ doc := { path := "/w/a.lean" }, buf := Buffer.ofString "def a := 1\ndef b := 2\n" }],
                     cols := g.cols, rows := g.rows, isGui := true }
  let s := { s with tree := FileTree.ofRoot "/w" "/", prefs := { s.prefs with sidebar := true } }.initTheme {}
  let s := ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible
  { s with pxGeom := some g, uiMetrics := m }

/-- Areas of rectangles that must tile the window. -/
def area (r : PxRect) : Nat := r.w * r.h

def overlap (a b : PxRect) : Bool :=
  !a.isEmpty && !b.isEmpty && a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h

def inside (a b : PxRect) : Bool := b.x ≤ a.x && a.x + a.w ≤ b.x + b.w && b.y ≤ a.y && a.y + a.h ≤ b.y + b.h

def run (check : Check) : IO Unit := do
  -- 1. every primitive's stub log line; chrome resent only when it changes
  let r ← Stub.new 10 2
  let b := Stub.backend r
  let ops : Array ChromeOp := #[.rect 0 0 10 5 (.rgb 1 2 3), .rect 1 1 4 4 (.rgb 255 0 0) 3 128,
    .stroke 2 2 6 6 (.rgb 0 0 255) 1 4, .line 0 9 10 9 (.rgb 0 255 0) 2, .text 3 4 "Ln 1" 12 (.rgb 204 204 204) 700,
    .icon Codicon.gitBranch 5 6 16 (.rgb 255 255 255), .clip 0 0 8 8, .unclip]
  let scr : Screen := { Screen.blank 10 2 with chrome := ops }
  frame b none scr
  let log := (← Stub.take r).filter (·.startsWith "ui ")
  check "V1 stub: one log line per primitive"
    (log == #["ui clear", "ui rect 0 0 10 5 010203ff", "ui round 1 1 4 4 ff000080 r3", "ui stroke 2 2 6 6 0000ffff r4 t1",
      "ui line 0 9 10 9 t2 00ff00ff", "ui text 3 4 12 700 ccccccff \"Ln 1\"", "ui icon ec6f 5 6 16 ffffffff",
      "ui clip 0 0 8 8", "ui unclip"]) s!"{log}"
  frame b (some scr) scr
  check "V1 stub: unchanged chrome is not resent" ((← Stub.take r).all (!·.startsWith "ui ")) ""
  frame b (some scr) { scr with chrome := #[] }
  check "V1 stub: no chrome → one clear" (((← Stub.take r).filter (·.startsWith "ui ")) == #["ui clear"]) ""
  -- the measuring defaults (stub, terminal): the fixed rule
  check "V1 stub: measureUiText / uiAdvances default rule"
    ((← b.measureUiText "ab" 12 400) == 1320 && (← b.uiAdvances "a" 12 400) == #[1440, 660]) ""
  -- 2. PxLayout: the regions tile the window, the grid holds whole cells, the band is 22 at the bottom
  for (w, h, dpi) in [(1280, 800, 100), (1920, 1200, 100), (1280, 800, 200), (1440, 900, 200)] do
    let g : PxGeom := { winW := w, winH := h, cellW := 722, cellH := 1800, dpi }
    let p := PxLayout.of g
    let parts := [p.grid, p.status, p.slack, p.right]
    let disjoint := parts.all fun a => parts.all fun b => a == b || !overlap a b
    check s!"V1 PxLayout {w}x{h} @{dpi}%: grid, band, slack, right tile the window"
      (disjoint && parts.all (inside · p.window) &&
       (parts.map area).foldl (· + ·) 0 == w * h && p.status == ⟨0, h - 22, w, 22⟩ &&
       p.grid.h == g.gridRows * 18 && p.grid.w == g.cols * 722 / 100 && p.slack.h < 18 && p.right.w < 8)
      s!"{repr p}"
    -- the reducer's layout inside it: every cell region inside the grid, the status row on the band
    let s := guiPx w h dpi
    let l := layout s
    let regions := [l.sidebar, l.tabBar, l.breadcrumbs, l.gutter, l.text, l.infoview, l.message, l.commandBar]
    check s!"V1 layout {w}x{h} @{dpi}%: cell regions inside the grid, status row = band"
      (l.px.isSome && regions.all (fun rc => rc.isEmpty || inside ((l.pxOf rc).getD {}) p.grid) &&
       l.pxOf l.status == some p.status && s.rows == g.gridRows + 1 && l.status.y == s.rows - 1)
      s!"{repr l.status} {s.rows}"
    check s!"V1 hitPt {w}x{h}: band → status, slack → message, grid → cells"
      (l.hitPt 5 (h - 3) == some .status && (p.slack.isEmpty || l.hitPt 5 p.slack.y == some .message) &&
       l.hitPt (l.text.x * 722 / 100 + 20) (l.text.y * 18 + 5) == some .text && l.hitPt w h == none) ""
  -- window size for cols × rows: the band added under the grid rows
  check "V1 windowFor: cells plus the band" (({ winW := 0, winH := 0, cellW := 722, cellH := 1800 } : PxGeom).windowFor 100 31 == (722, 562)) ""
  -- 3. the mouse in points: at 200 % pixels halve; the band is the status row, the slack the row above
  let words : Array UInt32 := #[0, 100, 1700, 0, 100, 1670, 5, 300, 40]
  let ms := Mouse.decodePt 14 36 200 (some (1690, 46)) words
  check "V1 decodePt: band → status row, slack → message row, points"
    (ms.map (fun m => (m.row, m.pt)) == #[(46, some (50, 850)), (45, some (50, 835)), (1, some (150, 20))]) s!"{repr ms}"
  check "V1 decodePt: no band = decode + points" ((Mouse.decodePt 14 36 200 none words).map (·.row) == (Mouse.decode 14 36 words).map (·.row)) ""
  -- 4. the status text's pieces
  let ps := PxChrome.pieces " IDEIL  ⊗ 0 ⚠ 0  a.lean  Ln 1, Col 1  | embedded ✓ | kernel: cpp  F1 help"
  check "V1 pieces: cut at | and double spaces"
    (ps.map (·.2.2) == #["IDEIL", "⊗ 0 ⚠ 0", "a.lean", "Ln 1, Col 1", "|", "embedded ✓", "|", "kernel: cpp", "F1 help"] &&
     ps[0]!.1 == 1 && ps[3]! == (25, 11, "Ln 1, Col 1")) s!"{ps}"
  -- 5. the status bar ops: the band, text in it, icons when the font is there
  let s := guiPx 1440 900 200 { icons := true }
  let sops := PxChrome.statusOps s
  let band := ((layout s).px.map (·.status)).getD {}
  check "V1 status ops: band background, 12 pt text inside the band, icons for ⊗ ⚠"
    (band == ⟨0, 878, 1440, 22⟩ && sops.any (· matches .rect 0 878 1440 22 _ 0 255) &&
     sops.all (fun | .text _ y _ 12 _ _ _ => 878 ≤ y && y + 15 ≤ 900 | .text .. => false | _ => true) &&
     sops.any (fun | .icon cp _ _ 14 _ _ => cp == Codicon.error | _ => false) &&
     sops.any (fun | .text _ _ t _ _ _ _ => (t.splitOn "Ln ").length > 1 | _ => false)) s!"{repr sops}"
  let sNo := { s with uiMetrics := {} }
  check "V1 status ops: no Codicons → the glyphs stay text" (!(PxChrome.statusOps sNo).any (· matches .icon ..)) ""
  check "V1 status ops: none without pixel geometry" (PxChrome.ops { s with pxGeom := none } |>.isEmpty) ""
  -- 6. hit targets: a point on an item hits what a cell click on that column hits; the reducer acts
  let p := (layout s).px.get!
  let segs := PxChrome.segments s.uiMetrics (statusText s) p.status p.geom.cellW
  let same := segs.all fun g =>
    let x := g.x + g.w / 2
    RunChrome.statusHitM s { kind := .press, col := 0, row := s.rows - 1, pt := some (x, 890) } ==
      RunChrome.statusHit s (x * 100 / 722)
  check "V1 status hit: every piece in points = its cells" (same && segs.size ≥ 5) s!"{segs.size}"
  match segs.find? (·.text.startsWith "Ln ") with
  | none => check "V1 status: the Ln item" false (statusText s)
  | some g =>
    let m : Mouse := { kind := .press, button := .left, col := 0, row := s.rows - 1, pt := some (g.x + 2, 890) }
    let (s1, _) := update s (.mouse m)
    check "V1 status click in points: Ln opens Go to Line" (s1.overlay.isSome) s!"{repr g}"
  let mOff : Mouse := { kind := .press, button := .left, col := 0, row := s.rows - 1, pt := some (1439, 890) }
  check "V1 status click between items: nothing" (RunChrome.statusHitM s mOff).isNone ""
  check "V1 pointer shape: a hand over an item in points" (shapeAt s 0 (s.rows - 1) (some ((segs.find? (·.text.startsWith "Ln ")).get!.x + 2, 890)) == .pointingHand) ""
  -- packed placement (V3): increasing, measured, hit → the item's first column
  let pk := PxChrome.segments s.uiMetrics (statusText s) p.status p.geom.cellW .packed
  check "V1 packed: pieces side by side, widths measured"
    (pk.size == segs.size && (List.range (pk.size - 1)).all (fun i => pk[i]!.x + pk[i]!.w == pk[i + 1]!.x) &&
     pk.all (fun g => PxChrome.hitCol pk .packed 722 0 (g.x + 1) == some g.col)) ""
  -- 7. UiMetrics: tables, widths, ellipsis
  let f : UiFace := { size := 12, lineBox := 1413, adv := UiMetrics.chars.map fun c => if c == 'W' then 1100 else 650 }
  let um : UiMetrics := { faces := #[f] }
  check "V1 UiMetrics: table widths, line box, ellipsis within the width"
    (um.width 12 400 "WaW" == 2850 && um.widthPt 12 400 "a" == 7 && um.lineBox 12 == 14 &&
     um.width 12 400 (um.ellipsize 12 400 "abcdefghij" 30) ≤ 3000 && (um.ellipsize 12 400 "abcdefghij" 30).endsWith "…" &&
     um.ellipsize 12 400 "ab" 30 == "ab" && um.width 13 400 "a" == 715) ""
  -- 8. the stub shell with pixel chrome: geometry, the width table and the status ops each frame
  let r ← Stub.new 120 33
  r.pixRef.set (1440, 1200)
  r.dpiRef.set 200
  r.fontRef.set 12
  let pb := { Stub.backend r with pixelChrome := true }
  let st := { (guiPx 720 600 200) with pxGeom := none }
  let some sh ← IdeilGui.step pb {} { st } | check "V1 shell step" false ""; return
  let log ← Stub.take r
  check "V1 shell: pxGeom and the width table set, the status band drawn"
    (sh.st.pxGeom.any (fun g => g.winW == 720 && g.winH == 600 && g.dpi == 200) && sh.st.uiMetrics.faces.size == 6 &&
     log.any (·.startsWith "ui rect 0 578 720 22") && log.any (·.startsWith "ui text")) s!"{log.filter (·.startsWith "ui")}"
  -- 9. web view rects: the cell → point conversion agrees with PxLayout
  let g : PxGeom := { winW := 1440, winH := 900, cellW := 700, cellH := 1800, dpi := 200 }
  let d : WebDraw := { id := 1, url := "u", x := 30, y := 4, w := 80, h := 30 }
  let (_, x, y, w, h) := webPoints 14 36 200 d
  check "V1 web view rect = PxLayout.ofCells" ((PxLayout.of g).ofCells ⟨30, 4, 80, 30⟩ == ⟨x, y, w, h⟩) s!"{x} {y} {w} {h}"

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
    let scr := { scr with chrome := PxChrome.ops s }
    (scr, (IdeilGui.plan prev scr).size)
  let t0 ← IO.monoMsNow
  let s1 := s0.prepareFrame
  let (scr1, n1) := frameOf s1 none
  let t1 ← IO.monoMsNow
  let (s2, _) := update s1 (.key (.char 'x'))
  let t2 ← IO.monoMsNow
  let s2 := s2.prepareFrame
  let (_, n2) := frameOf s2 (some scr1)
  let t3 ← IO.monoMsNow
  -- the status bar's own share: its ops 100 times on the same state
  let t4 ← IO.monoNanosNow
  let mut k := 0
  for i in [0:100] do
    k := k + (PxChrome.ops { s2 with message := toString i }).size
  let t5 ← IO.monoNanosNow
  IO.println s!"V1 pixel status bar ops: {(t5 - t4) / 100000} µs per frame ({k / 100} ops)"
  IO.println s!"V1 GUI frame (pixel status bar), 50k lines: first frame {t1 - t0} ms ({n1} ops), keystroke frame {t3 - t2} ms ({n2} ops, chrome {scr1.chrome.size})"
  check "V1 timing: 50k keystroke frame with the pixel status bar < 100 ms" (t3 - t2 < 100 && n2 > 0 && scr1.chrome.size > 5) s!"{t3 - t2} ms"

end V1Pixel
