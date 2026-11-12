/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Backend
import Ideil.UI.RunWebTab

/-!
# Web tabs → native views (round 5 B8)

The reducer keeps the web tabs as data (`State.webTabs`, `Screen.webs`); after each presented
frame `sync` tells the backend what changed since the last call (`Shell.webSync`):

1. a tab no longer live: `webViewClose`;
2. a tab newly `detached`: `webViewDetach` (the same view moves into its window); docked again:
   `webViewDock`; a new `loadSeq`: `webViewLoad`;
3. each shown page (`Screen.webs`, cells → window points with the font metrics and the DPI
   scale): `webViewShow` when it is new or its rect moved (the first one creates the view);
   a page shown before and not now (tab switch, an overlay, the group closed): `webViewHide`.

Every call is one stub log line, so the order above is what the tests pin.
-/

namespace IdeilGui

open Ideil.Term Ideil.UI

/-- Cell rect → window points (cell size in canvas pixels from `fontMetrics`, `dpi` percent). -/
def webPoints (cw ch dpi : Nat) (d : WebDraw) : Nat × Nat × Nat × Nat × Nat :=
  let k := max dpi 1
  (d.id, d.x * cw * 100 / k, d.y * ch * 100 / k, d.w * cw * 100 / k, d.h * ch * 100 / k)

/-- Bring the native views in line with `st` and the frame `scr` (see the module doc). -/
def webSync (b : Backend) (st : State) (scr : Screen) (prev : WebSync)
    (toPt : WebDraw → Option (Nat × Nat × Nat × Nat) := fun _ => none) (overlays : Array Nat := #[])
    (modal : Bool := false) : IO WebSync := do
  if st.webTabs.isEmpty && prev.live.isEmpty && scr.webs.isEmpty && prev.shown.isEmpty then
    return prev
  let live := st.webTabs.map fun w => (w.id, w.detached, w.loadSeq)
  for (id, _, _) in prev.live do
    unless live.any (·.1 == id) do b.webViewClose id
  for w in st.webTabs do
    match prev.live.find? (·.1 == w.id) with
    | some (_, det, seq) =>
      if w.detached && !det then b.webViewDetach w.id (RunWebTab.labelOf w) w.url
      if !w.detached && det then b.webViewDock w.id
      if w.loadSeq != seq then b.webViewLoad w.id w.url
    | none => if w.detached then b.webViewDetach w.id (RunWebTab.labelOf w) w.url
  let (cw, ch) := cellOf (← b.fontMetrics)
  let dpi ← b.dpiScale
  -- round 5 V3: in the composed layout the page's rect comes from its tile (`toPt`)
  let shown := scr.webs.map fun d => match toPt d with
    | some (x, y, w, h) => (d.id, x, y, w, h)
    | none => webPoints cw ch dpi d
  -- QA9-111: a docked view follows the window as AppKit resizes it (its autoresizing mask, between
  -- frames: the zoom animation); after a window size change every view gets its exact rect again
  let win := (st.pxGeom.map fun g => (g.winW, g.winH)).getD (0, 0)
  let prevShown := if win == prev.win then prev.shown else #[]
  for (d, p) in scr.webs.zip shown do
    unless prevShown.contains p do
      let (_, x, y, w, h) := p
      b.webViewShow d.id d.url x y w h
  for p in prev.shown do
    let id := p.1
    if !shown.any (·.1 == id) && live.any (fun (i, det, _) => i == id && !det) then b.webViewHide id
  -- QA9-102: an overlay (prompt, palette, menu) opened while a page had the keys (a docked page, or
  -- a detached page's window being the key window): the main window becomes key again with the GL
  -- view as first responder, so the overlay gets the keys
  -- (a page the overlay hides gave its keys back when hidden)
  if modal && !prev.modal && (!shown.isEmpty || st.webTabs.any (·.detached)) then
    if let some w := st.webTabs[0]? then b.webViewGo w.id "main"
  -- and when it closes with that page's tab still the focused one, the page gets them back (the backend knows
  -- whether it had them)
  if !modal && prev.modal && !shown.isEmpty && st.cur.kind.isWeb && st.focus == .editor then
    if let some w := st.webTabs[0]? then b.webViewGo w.id "refocus"
  -- round 5 V4: holes where the pixel overlays are (each view: the boxes that meet it)
  let mut holes := #[]
  for (id, x, y, w, h) in shown do
    let mut hs : Array Nat := #[]
    for k in [0:overlays.size / 4] do
      let (ox, oy, ow, oh) :=
        (overlays[4 * k]!, overlays[4 * k + 1]!, overlays[4 * k + 2]!, overlays[4 * k + 3]!)
      if ox < x + w && x < ox + ow && oy < y + h && y < oy + oh then hs := hs ++ #[ox, oy, ow, oh]
    holes := holes.push (id, hs)
    let was := ((prev.holes.find? (·.1 == id)).map (·.2)).getD #[]
    if hs != was || (!hs.isEmpty && !prevShown.contains (id, x, y, w, h)) ||
      (modal && !prev.modal) then b.webViewHoles id hs modal
  return { live, shown, holes, modal, win }

end IdeilGui
