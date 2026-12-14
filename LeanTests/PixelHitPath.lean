/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import Ideil.UI.PxTargets
import LeanTests.ChromePolish
import LeanTests.CellPagesPixel
import LeanTests.MathRendered
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures

/-!
# Pixel hit path and composed frame

The pixel hit path and the composed frame, pinned over a matrix of GUI states (run from
`LeanTests/Gui.lean`'s `main`; `docs/design/view-models.md`, "Zero-diff checks").

Every scene is a pixel-chrome state (window size, zoom, side bar, panel, split, overlays, pages,
math bitmaps). For each scene the check probes a grid of window points (every `step` points, plus
the corners and the centre of every named target) and digests, per point, what the GUI shell makes
of a pointer there: the cell a press stands for (`strict`) and the cell a drag stands for, the
pixel action of a left press, the point's fraction of its text cell; then the named-target list
(`PxTargets.lines`), a scripted press at every named target (`resolveTargets`), the composed
frame (`render` and `PxFrame.screen`: cells, chrome ops, tiles, images, cursor). The digests are
compared with `tests/digests/hit-digests.txt`, written by the code before the view-model refactor: a
refactor of the hit path or of the painters must leave every digest as it was.

- `IDEIL_HIT_DIGESTS_UPDATE=1` rewrites the digest file (only for a change that is meant to change
what
  a point hits or what a frame shows; say so in the commit).
- `IDEIL_HIT_DIGESTS_DUMP=<dir>` writes every scene's probes as text (`<dir>/<scene>.txt`), to diff
  two builds when a digest differs.

It also prints the stub frame times (composition, the named targets, the pointer's cell).
-/

namespace PixelHitPath

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check cmd evs)

/-! ## Scenes -/

/-- The shell's settling after an update: the grid the point layout derives, the frame prepared,
the tab scroll, the pane points and the toasts synced (as `Loop.liveResize`). -/
def settle (s : State) : State :=
  let s := match s.pxGeom with
    | some g =>
      let (c, r) := PxFrame.gridFor s g
      if c != s.cols || r != s.rows then (update s (.resize c r)).1 else s
    | none => s
  let s := s.prepareFrame
  PxDialog.noteMessage s.syncTabScroll.syncPanePts

/-- A pixel-chrome GUI state on `docs` (Lean, Markdown, image names) in a `w × h` point window with
cells of `cw × ch` hundredths of a point. -/
def scene (w h : Nat) (paths : Array String) (cw : Nat := 722) (ch : Nat := 1800)
    (text : String := "") : State :=
  let g : PxGeom := { winW := w, winH := h, cellW := cw, cellH := ch, dpi := 200 }
  let body := if text.isEmpty then
      "\n".intercalate ((List.range 60).map fun i => s!"theorem t{i} (n : Nat) : n + {i} = {i} + n \
            := by omega")
    else text
  let docs : Array EditorDoc := paths.map fun p =>
    ({ doc := { path := (System.FilePath.mk p) }, buf := Buffer.ofString body } :
        EditorDoc).withLang
  let s := LeanTests.Support.guiDocs docs g.cols g.rows
  let s := { s with pxGeom := some g, uiMetrics := { icons := true } }
  let (cols, rows) := PxFrame.gridFor s g
  settle { s with cols, rows }

/-- A command run through the reducer, then settled. -/
def run1 (s : State) (c : Command) : State := settle (cmd s c).1

/-- Events through the reducer, then settled. -/
def runE (s : State) (es : List Event) : State := settle (evs s es).1

/-- Key presses. -/
def typeIn (s : State) (t : String) : State := runE s (t.toList.map fun c => .key (.char c) {})

private def withCompletion (s : State) : State :=
  let s := s.setBuf ((Buffer.ofString "Nat.su").setCursor ⟨0, 6⟩)
  let items : Array UICompletionItem :=
      #[{ label := "sub", kind := "function", detail? := some "Nat → Nat → Nat" },
    { label := "succ", kind := "function" },
    { label := "sub_eq", kind := "theorem", detail? := some "x.sub y = x - y" }]
  match CompletionState.make items ⟨0, 4⟩ s.buf with
  | some c => settle { s with completion? := some c }
  | none => s

private def imageScene (s : State) : State :=
  let info : ImageInfo := { w := 64, h := 48, format := "PNG", bytes := 191 }
  settle (s.modifyDoc fun d =>
      { d with kind := .image info, doc := { d.doc with path := "/w/alpha.png" } })

private def diffScene (s : State) : State :=
  let dd := DiffData.make "a" "b" #["x", "y", "z"] #["x", "Y", "z", "w"]
  settle (s.modifyDoc fun d => { d with kind := .diff dd })

/-- The math scene: inline and display formulas, laid out by LeAnTeX. -/
def mathScene (w h : Nat) : State :=
  let txt := "\n".intercalate ((List.range 40).map fun i =>
    if i % 4 == 0 then s!"-- $\\alpha_\{{i}} + x^2$ and $\\beta$" else if i % 4 ==
    1 then "/-- $$\\sum_i i^2$$ -/" else s!"def d{i} : Nat := {i}")
  let s := MathRendered.gui txt
  let s := { s with pxGeom := s.pxGeom.map fun g => { g with winW := w, winH := h } }
  settle s

/-- Every scene: a name and its state. -/
def scenes : Array (String × State) := Id.run do
  let two := scene 1440 900 #["/w/a.lean", "/w/b.md"]
  let three := let s := scene 1440 900 #["/w/a.lean", "/w/b.md", "/w/c.lean"]
    settle { s with active := 1, docs := s.docs.modify 2 fun d =>
                      { d with doc := { d.doc with dirty := true } } }
  let small := scene 1200 800 #["/w/a.lean"]
  let mut out : Array (String × State) := #[]
  out := out.push ("base-1440", two)
  out := out.push ("tabs-dirty", three)
  let tabPt := ((PxTargets.find? three "tab.close:c.lean").map (·.centre)).getD (0, 0)
  out := out.push ("hover-tab", settle { three with hoverPt := some tabPt })
  out := out.push ("sidebar-hidden", run1 two .toggleSidebar)
  out := out.push ("panel-problems", run1 two .problems)
  out := out.push ("panel-terminal", run1 small .toggleTerminal)
  out := out.push ("infoview", run1 small .toggleInfoview)
  out := out.push ("split", run1 three .splitEditor)
  out := out.push
      ("split-panel-infoview", run1 (run1 (run1 three .splitEditor) .problems) .toggleInfoview)
  out := out.push ("find", typeIn (run1 small .find) "omega")
  out := out.push ("find-replace", typeIn (run1 small .findReplace) "Nat")
  out := out.push ("palette", typeIn (run1 two .palette) "tog")
  out := out.push ("quick-open", run1 two .quickOpen)
  out := out.push ("context-menu", run1 small .contextMenu)
  out := out.push ("dialog", run1 (settle { three with active := 2 }) .closeTab)
  out := out.push ("key-reference", run1 small .help)
  out := out.push ("hover", settle (ChromePolish.withHover small))
  out := out.push ("completion", withCompletion small)
  out := out.push
      ("toast", settle
        (PxDialog.noteMessage { small with message := "Error: something failed", nowMs := 1000 }))
  out := out.push ("web", settle (two.openWebTab "http://127.0.0.1:9/" "Blueprint").1)
  out := out.push
      ("web-side", settle (two.openWebTab "http://127.0.0.1:9/" "Docs" (side := true)).1)
  out := out.push ("image", imageScene small)
  out := out.push ("diff", diffScene small)
  out := out.push ("welcome", run1 small .showWelcome)
  out := out.push ("theme-editor", run1 small .openThemeEditor)
  out := out.push
      ("markdown", run1
        (scene 1200 800 #["/w/b.md"] (text := "# Title\n\nSome *text* and `code`.\n\n- a\n- b\n"))
        .mdPreview)
  out := out.push ("search-side", run1 two .findInFiles)
  out := out.push ("tree-new-file", run1 two .treeNewFile)
  out := out.push ("math", mathScene 1200 800)
  out := out.push ("zoom-in", scene 1440 900 #["/w/a.lean", "/w/b.md"] 842 2100)
  out := out.push ("zoom-out", run1 (scene 1440 900 #["/w/a.lean", "/w/b.md"] 602 1500) .problems)
  out := out.push ("min-window", run1 (scene 640 420 #["/w/a.lean", "/w/b.md"]) .problems)
  out := out.push ("min-window-find", typeIn (run1 (scene 640 420 #["/w/a.lean"]) .findReplace) "x")
  -- the tab-close question with the VS Code chrome off (the scripted runs' default): the side bar's
  -- tree once left a clip open there, which cut the dialog from the window
  let off :=
    { three with active := 2, prefs := { three.prefs with chrome := ChromePrefs.all false } }
  out := out.push ("dialog-chrome-off", run1 (settle off) .closeTab)
  return out

/-! ## Probes -/

/-- What the GUI shell asks of the hit path for one scene. -/
structure Queries where
  /-- The cell a pointer at (x, y) stands for (`strict`: a press). -/
  cellAt : Nat → Nat → Bool → Option (Nat × Nat)
  /-- The pixel action of a left press at (x, y), as text. -/
  actionAt : Nat → Nat → Option String
  /-- The fraction of text cell (c, r) at x. -/
  frac : Nat → Nat → Nat → Nat
  /-- The named targets file's lines. -/
  lines : Array String
  /-- The named targets. -/
  targets : Array (String × PxRect)

/-- The hit path's answers for state `s` (one hit map). -/
def queries (s : State) : Queries :=
  let h := VM.Hit.Map.of s
  { cellAt := fun x y strict => h.cellAt? x y strict
    -- (as text under the type's name when the digests were written, `PxFrame.Action`)
    actionAt := fun x y => (h.actionAt? x y).map fun a =>
      (reprStr a).replace "VM.Action." "PxFrame.Action."
    frac := fun x c r => h.frac x c r
    lines := h.lines
    targets := h.targets.get }

/-- The probe points: a grid every `step` points, and per named target its corners (inside and
just outside) and centre. -/
def points (s : State) (q : Queries) (step : Nat) : Array (Nat × Nat) := Id.run do
  let some g := s.pxGeom | return #[]
  let mut out : Array (Nat × Nat) := #[]
  for j in [0:g.winH / step + 1] do
    for i in [0:g.winW / step + 1] do
      out := out.push (i * step, j * step)
  for (_, r) in q.targets do
    let xs := #[r.x - min r.x 1, r.x, r.x + r.w / 2, r.x + r.w - min r.w 1, r.x + r.w]
    let ys := #[r.y - min r.y 1, r.y, r.y + r.h / 2, r.y + r.h - min r.h 1, r.y + r.h]
    for x in xs do
      for y in ys do
        out := out.push (x, y)
  return out

/-- One probe line per point. -/
def pointLine (q : Queries) (x y : Nat) : String :=
  let c := q.cellAt x y true
  let d := q.cellAt x y false
  let a := q.actionAt x y
  let f := c.map fun (cc, rr) => q.frac x cc rr
  s!"{x} {y} {c} {d} {a} {f}"

/-- The scripted press at every named target, as the events the shell hands the reducer. -/
def targetLines (s : State) (q : Queries) : Array String :=
  q.targets.map fun (n, _) =>
    let (es, bad) :=
        resolveTargets s
        #[.mouse { kind := .press, button := .left, col := 0, row := 0, target := n }]
    let es := es.map fun e => match e with
      | .mouse m => s!"mouse {repr m.kind} {repr m.button} {m.col} {m.row} {m.pt} {m.frac}"
      | e => match e with | .app (.command c) => s!"command {repr c}" | _ => "other"
    s!"@{n} {es} {bad}"

/-- The composed frame as text. -/
def frameLines (s : State) : Array String :=
  let scr := render s s.cols s.rows
  let cells := scr.cells.map fun row => reprStr row
  let px := PxFrame.screen s scr
  cells ++ #[reprStr px.chrome, reprStr px.tiles, reprStr px.images, reprStr px.cursorPt,
      reprStr px.decos]

/-- A scene's probe lines: points, targets, presses, frame. -/
def probe (s : State) (step : Nat) : Array String :=
  let q := queries s
  let ps := points s q step
  #[s!"grid {s.cols} {s.rows}"] ++ ps.map (fun (x, y) => pointLine q x y) ++ q.lines ++
      targetLines s q ++ frameLines s

/-- The probe lines' digest (16 hex digits). -/
def digest (ls : Array String) : String :=
  let h := ls.foldl (fun h l => mixHash h (hash l)) 7
  let d := Nat.toDigits 16 h.toNat
  String.ofList (List.replicate (16 - min 16 d.length) '0' ++ d)

private def goldenPath : System.FilePath := "tests/digests/hit-digests.txt"

/-- The grid step in points (a scene's every `step`-th point in both directions). -/
def step : Nat := 6

/-- The digest file's lines: `<scene> <digest> <lines>`. -/
def golden : IO (Array (String × String)) := do
  let t ← try IO.FS.readFile goldenPath catch _ => pure ""
  return ((t.splitOn "\n").filterMap fun l => match l.splitOn " " with
    | [n, d, _] => some (n, d)
    | _ => none).toArray

/-! ## Timing -/

/-- The wall time of one call of `f`, over `n` calls (the argument keeps the work in the loop), as
a measured time (`LeanTests.Support.timeOf`): it is printed (`usText`), never compared. -/
def perCall (n : Nat) (f : Nat → Nat) : IO LeanTests.Support.Span := do
  let (_, all) ← LeanTests.Support.timeOf do
    let mut k := 0
    for i in [0:n] do k := k + f i
    if k == 12345678901 then IO.println ""
  return all / n

/-- The stub frame's parts for state `s` (µs): the composed frame (`screenOf`), the named targets
(`PxTargets.lines`), the pointer's cell, a keystroke frame (update, prepare, compose, targets,
grid). -/
def timing (s : State) : IO LeanTests.Support.Note := do
  let v (i : Nat) : State := { s with nowMs := s.nowMs + (if i == 1000000000 then 1 else 0) }
  let compose ← perCall 50 fun i => (screenOf (v i)).chrome.size
  let targets ← perCall 50 fun i => (PxTargets.lines (v i)).size
  let pointer ← perCall 200 fun i =>
      ((((VM.Hit.Map.of (v i)).cellAt? 700 400 true).map (·.1)).getD 0)
  let key ← perCall 50 fun i =>
    let st := ((update (v i) (.key (.char 'x') {})).1).prepareFrame
    (screenOf st).chrome.size + (PxTargets.lines st).size +
        (st.pxGeom.map fun g => (PxFrame.gridFor st g).1).getD 0
  return note!"compose {compose.usText} µs, targets {targets.usText} µs, pointer cell \
    {pointer.usText} µs, keystroke frame {key.usText} µs"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let dump? ← IO.getEnv "IDEIL_HIT_DIGESTS_DUMP"
  let update? := (← IO.getEnv "IDEIL_HIT_DIGESTS_UPDATE").isSome
  let gold ← golden
  let mut rows : Array String := #[]
  for (name, s) in scenes do
    let ls := probe s step
    let d := digest ls
    rows := rows.push s!"{name} {d} {ls.size}"
    if let some dir := dump? then
      IO.FS.createDirAll dir
      IO.FS.writeFile (System.FilePath.mk dir / s!"{name}.txt") ("\n".intercalate ls.toList ++ "\n")
    if !update? then
      let want := (gold.find? (·.1 == name)).map (·.2)
      check s!"hit and frame digest unchanged: {name}" (want == some d)
          s!"digest {d}, file {want}"
  if update? then
    IO.FS.createDirAll "tests/digests"
    IO.FS.writeFile goldenPath ("\n".intercalate rows.toList ++ "\n")
    IO.println s!"wrote {goldenPath} ({rows.size} scenes)"
  check "every scene has pixel geometry and named targets"
    (scenes.all fun (_, s) => s.pxGeom.isSome && !(PxTargets.targets s).isEmpty) ""
  -- the stub frame times (printed, not checked: the oracle is the digests)
  let base := (scenes.find? (·.1 == "split-panel-infoview")).map (·.2)
  if let some s := base then
    LeanTests.Support.say note!"stub frame (1440×900 pt, split, panel, infoview): {← timing s}"

end PixelHitPath
