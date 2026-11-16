/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Live resize frame

The live frame `IdeilGui.liveResize` (drawn from inside a window resize) through the stub shell,
run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP6-A4-resize.md`):

1. it lays the shown state out at the window's new size and ends with `drawOnly`
   (`live frame <w> <h>`, no `end`), reads no input (a queued key stays queued) and runs no
   update (no command, no math request; the state handed to it is not changed);
2. live frames at successive sizes draw what a normal frame at the last size draws (the same
   `Screen` as the loop's own frame after the resize event, and the same as a fresh layout at that
   size);
3. the loop's next frame repaints everything (`liveAfter`: the canvas is the live frame's);
4. a web tab's native view follows the live frame (`webview show` at the new rect), and the
   loop's next frame at that size does not move it again;
5. without pixel chrome (cells) the live frame resizes the grid as the reducer's resize would.
-/

namespace LiveResize

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The stub shell after one normal frame at `w × h` points (200 %). -/
private def shellAt (w h : Nat) (st : State) : IO (Stub.Rec × Backend × Shell) := do
  let (r, b) ← PixelChrome.pxShell w h
  let some sh ← IdeilGui.step b {} { st := { st with pxGeom := none } }
    | throw (IO.userError "no shell")
  discard <| Stub.take r
  return (r, b, sh)

/-- Two frames draw the same (cells, chrome ops, tiles, cursor). -/
private def same (a b : Screen) : Bool :=
  a.cells == b.cells && a.chrome == b.chrome && a.tiles == b.tiles && a.cursorPt == b.cursorPt &&
      a.cursor == b.cursor

private def resizeTo (r : Stub.Rec) (w h : Nat) : IO Unit := r.pixRef.set (w * 2, h * 2)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  -- 1. one live frame
  let (r, b, sh) ← shellAt 1440 900 g
  check "A4 shell: a normal frame first (1440 × 900)" (sh.st.pxGeom.map (·.winW) == some 1440) ""
  resizeTo r 1100 700
  r.events.set #[.key (.char 'x') {}]
  IdeilGui.liveAfter.set none
  let lv ← IdeilGui.liveResize b sh
  let log ← Stub.take r
  check "A4 live frame: ends with live frame 1100 700, no end"
    (log.back? == some "live frame 1100 700" && !log.contains "end")
        s!"{log.toList.take 3} … {log.back?}"
  check "A4 live frame: a whole repaint (chrome cleared and drawn, every cell run)"
    (log.contains "ui clear" && log.any (·.startsWith "run ")) ""
  check "A4 live frame: laid out for the new window (pxGeom 1100 × 700, the grid gridFor gives)"
    (lv.st.pxGeom.map (fun g => (g.winW, g.winH)) == some (1100, 700) &&
     (lv.st.cols, lv.st.rows) == PxFrame.gridFor lv.st lv.st.pxGeom.get!)
     s!"{lv.st.cols} {lv.st.rows}"
  check
      "A4 live frame: no input read (the queued key is still there), no update run (no math, no \
            title)"
    ((← r.events.get).size == 1 && !log.any (·.startsWith "math") &&
        !log.any (·.startsWith "title")) ""
  check "A4 live frame: the shown state is not changed (still 1440 × 900)"
    (sh.st.pxGeom.map (·.winW) == some 1440 && sh.st.cols != lv.st.cols) ""
  check "A4 live frame: liveAfter is set (the next frame starts from it)"
      ((← IdeilGui.liveAfter.get).isSome) ""
  -- 2. successive live sizes = a normal frame at the last size = a fresh layout
  for (w, h) in [(1000, 650), (1300, 850), (1200, 760)] do
    resizeTo r w h
    discard <| IdeilGui.liveResize b sh
  let liveLog ← Stub.take r
  resizeTo r 1200 760
  let last ← IdeilGui.liveResize b sh
  discard <| Stub.take r
  r.events.set #[]
  let some nx ← IdeilGui.step b {} sh | check "A4 next frame" false ""; return
  let nlog ← Stub.take r
  check "A4 live frames: three sizes logged in order"
    ((liveLog.filter (·.startsWith "live frame")).toList ==
        ["live frame 1000 650", "live frame 1300 850", "live frame 1200 760"]) ""
  check "A4 live frame at 1200 × 760 = the loop own frame after the resize (same Screen)"
    (match last.prev, nx.prev with | some a, some b => same a b | _, _ => false)
        s!"{last.st.cols}x{last.st.rows} vs {nx.st.cols}x{nx.st.rows}"
  let (_, _, fresh) ← shellAt 1200 760 g
  check "A4 live frame at 1200 × 760 = a fresh shell's first frame at that size (grid, Screen)"
    ((last.st.cols, last.st.rows) == (fresh.st.cols, fresh.st.rows) &&
     (match last.prev, fresh.prev with | some a, some b => same a b | _, _ => false))
    s!"{last.st.cols}x{last.st.rows} vs {fresh.st.cols}x{fresh.st.rows}"
  -- 3. the next frame repaints everything
  check "A4 next frame: a whole repaint after live frames (chrome cleared), then end"
    (nlog.contains "ui clear" && nlog.back? == some "end" && (← IdeilGui.liveAfter.get).isNone)
        s!"{nlog.back?}"
  -- 4. a web tab's view follows
  let (gw, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let (r2, b2, sw) ← shellAt 1440 900 gw
  let shown0 := sw.webSync.shown
  resizeTo r2 1000 700
  let lw ← IdeilGui.liveResize b2 sw
  let wlog ← Stub.take r2
  check "A4 live frame: the web tab view moves to its rect at the new size"
    (wlog.any (·.startsWith "webview show 1 ") && lw.webSync.shown != shown0 &&
        !lw.webSync.shown.isEmpty)
    s!"{wlog.filter (·.startsWith "webview")}"
  let some nw ← IdeilGui.step b2 {} sw | check "A4 web next" false ""; return
  let nwlog ← Stub.take r2
  check
      "A4 next frame at that size: the view is not moved again (it is where the live frame put it)"
    (!nwlog.any (·.startsWith "webview show") && nw.webSync.shown == lw.webSync.shown)
    s!"{nwlog.filter (·.startsWith "webview")}"
  -- 5. cells (no pixel chrome): the grid follows `size`
  let rc ← Stub.new 80 24
  let bc := Stub.backend rc
  let some sc ← IdeilGui.step bc {} { st := { g with pxGeom := none, cols := 80, rows := 24 } }
    | check "A4 cells" false ""; return
  discard <| Stub.take rc
  rc.sizeRef.set (100, 30)
  let lc ← IdeilGui.liveResize bc sc
  let clog ← Stub.take rc
  check
      "A4 live frame (cells): the grid the backend reports, as State.resize, drawn and ended \
            without end"
    ((lc.st.cols, lc.st.rows) == (100, 30) && layout lc.st ==
        layout (sc.st.closeMenu.resize 100 30) &&
     (clog.back?.any (·.startsWith "live frame")) && !clog.contains "end") s!"{clog.back?}"
  IdeilGui.liveAfter.set none

end LiveResize
