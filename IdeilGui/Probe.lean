/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State
import Ideil.UI.PxTargets
import IdeilGui.WebTest
import IdeilGui.Render
import Ideil.UI.MathView
import Ideil.Rt.TestHooks

/-!
# Scripted GUI assertions: what `expect` and `probe` read

The GUI shell (`IdeilGui.Loop.present`) of the test build leaves the state and the composed
screen of every presented frame here (`lastState`, `lastScreen`: two `IO.Ref` writes; the product
keeps nothing, `wanted`); a script's
`expect <key> … <op> <pattern>` / `probe <key>` steps (`IdeilGui.Script`) read them through
`value`, so a real raylib run can assert on behaviour (the active tab, the cursor, the overlay,
the text on screen, the named targets) instead of on pixels.

## Probe keys

* `tab`, `title`, `file`, `kind`: the active tab's name, the window title (`name • — IDEiL`), its
  path, its kind.
* `cursor`, `line`, `lines`, `scroll`: `line:col` (1-based), the cursor line's text, the line count,
  the first line the focused editor shows (1-based).
* `dirty`, `readonly`, `diags`: `true` / `false`, the diagnostics count.
* `progress`: `line <n>` while the engine elaborates line n of the file (1-based), `idle`
  otherwise (also before the file's worker reported anything).
* `tabs`, `tabs2`, `group`, `docs`: the focused group's tab names (`*` = dirty) joined by ` | `,
  the other group's, the focused group's index, the tab count.
* `focus`, `mode`, `overlay`: `editor` / `sidebar` / …; the mode; `none`,
  `pick <mode> <query>`, `menu <rows>`, `dialog <title> [<buttons>]`, `popup`.
* `message`, `clipboard`: the message (the toast's text), the internal clipboard.
* `engine`, `workers`: the status bar's engine label, and the engine workers kept for the open
  documents with their memory (`EngineWorkers.message`).
* `refs`, `refcount`: the References tab's rows as `<path>:<line>:<col>` (1-based; `!` after a
  row of a file edited since its build), `; `-joined; their number.
* `panel`, `sidebar`, `infoview`, `prefs`: the panel's tab and height (`hidden`), the side bar /
  infoview shown, the layout preferences.
* `image`: the active image tab's zoom as its toolbar names it (`fit`, `300%`; `none` on another
  tab).
* `pinned`, `paused`, `goals`: the infoview's pin and pause, the goal lines.
* `scratch`, `scratchrows`: the Scratchpad's input (a newline as `⏎`), its output rows
  (`cmd|ok|err|info: text`, ` / `-joined).
* `restored`: the active tab's notice when it was restored from its recovery copy (`none`).
* `webtabs`: `id url [detached] [failed]` of each web tab, `; `-joined.
* `freshness`: the blueprint's freshness (`fresh`, `stale [chapters]`, `building`, `unknown`),
  its status label, ` building` while a build runs.
* `screen`, `chrome`: the frame's cell text (rows joined by newlines) plus its pixel chrome's
  texts; only the chrome's texts.
* `targets`, `target <name>`, `targetrects`: every named target (`Ideil.UI.PxTargets`), one's
  `x y w h` (`none`), every target as `name x y w h` (`; `-joined; the golden masks).
* `cursorpt`, `hover`, `window`, `cell`: the text cursor's point, the pointer's hover point `x y`
  (both in window points, `none`), the window the frame was laid out for (points; `cells <cols>
  <rows>` without pixel chrome), the editor font's cell `w h` in hundredths of a point (`none`).
* `hovertext`: the hover box's signature and doc (`none`).
* `theme`, `follow`, `appearance`: the theme's name; following the macOS appearance (`on` / `off`)
  and the system's appearance last read (`light`, `dark`, `unread`); the window's appearance last
  set, which the title bar and the web tabs show (`light`, `dark`, `unset`).
* `themepair`: the theme designer's Pair view: the shown mode, the other mode and its theme's name
  (`Dark Light IDEiL Light`), `<shown> pending` before it is drawn, `off`.
* `themeslot`: the theme designer's selection as the probe line names it (`chrome.status bg`,
  `token.keyword`, `seed keyword`; `none` on another tab).
* `math`: `ready R failed F drawn D` (the formulas LeAnTeX laid out and rejected; the formulas
  drawn this frame).
* `store`: `ops N pool B dropped D cut C`: the GUI's op store after the last frame that sent its
  chrome (its entries, its pool bytes, the ops it dropped for want of room: always 0 unless memory
  ran out) and the formulas that frame left out so that its chrome fits (0 unless it held hundreds
  of thousands of formula ops).
* `masks`: `masks N bytes B evicted E refused R within caps` (or `over caps`): the GUI's mask
  store as last read (`IdeilGui.MaskStore.last`): its masks and their bytes, the masks it evicted
  and refused since the start, and whether it holds at most `MaskStore.entries` masks and
  `MaskStore.capBytes` bytes.
* `find`, `search`: the find bar (query, count, the case / word / regex toggles; `closed`) and the
  Search view (query, hits, ` running`, the toggles).
* `library`: the Library page's items as `<id> <state> [<buttons>]` (`; `-joined; state `in
  <commit>`, `busy <op> <phase> <pct>`, `out`, or the kind), `none` before the catalogue is read.
* `site`, `picksel`: the in-process blueprint server's URL (`none`); the open quick pick's
  selected row (`none`), so a script waits for the condition instead of a fixed time.
* `page <id> <query>`: the page's answer (`IdeilGui.WebTest.query`; asked again every 150 ms
  while an `expect` waits).
* `filecount <path> <text…>`: how many lines of the file contain the text (a path starting with
  `$NAME` takes that variable from the environment, the rest appended: `$IDEIL_TRUST.restricted`;
  `0` when missing).
* `log <text>`: `true` once a web event line containing `text` was seen.

Script targets read here too: `mouse <kind> @text:<s>` / `@chrome:<s>` is the first cell showing
`s` / the first chrome label containing it (`_` = space; `Loop.textTargets`).

## References

* `docs/decisions/WP5-T1b-harness.md`: the scripted-GUI assertion harness.
-/

namespace IdeilGui.Probe

open Ideil.Core Ideil.Term Ideil.UI

/-- The state of the last presented frame. -/
initialize lastState : IO.Ref (Option State) ← IO.mkRef none
/-- The composed screen of the last presented frame. -/
initialize lastScreen : IO.Ref (Option Screen) ← IO.mkRef none
/-- Page answers by query tag: (answer, ms the query was last sent; 0: never). -/
initialize pageAnswers : IO.Ref (Array (String × String × Nat)) ← IO.mkRef #[]
/-- The current `expect` / `web` step (`bump`), part of every query's tag: an answer counts only
for the step that asked (a page may have changed since an earlier step's answer). -/
initialize epoch : IO.Ref Nat ← IO.mkRef 0

/-- A new `expect` step or a page action begins. -/
def bump : IO Unit := epoch.modify (· + 1)
/-- The web event lines seen (`webViewPoll`), for `log`; the last 400. -/
initialize webLines : IO.Ref (Array String) ← IO.mkRef #[]

/-- The window's appearance last set (`some true`: light; `Loop.present`): the title bar's and the
web tabs'. -/
initialize lastAppearance : IO.Ref (Option Bool) ← IO.mkRef none

/-- Whether presented frames are kept here (`record`): in the test build only, whose scripts read
them (`Ideil.Rt.TestHooks.isTestBuild`). The product has no reader, and a kept frame costs the
frames after it: storing the state in a global reference marks what is new in it as shared between
threads (after an edit of a 500,001-line file, its new line array is walked), and the state it
holds keeps the next edit from updating the line array in place (every line pointer is copied). -/
def wanted : IO Bool := Ideil.Rt.TestHooks.isTestBuild

/-- A frame was presented (`Loop.present`, when `wanted`). -/
def record (st : State) (scr : Screen) : IO Unit := do
  lastState.set (some st)
  lastScreen.set (some scr)

/-- `evalr` lines are answers (`c/ideil_gui_webtest.m`): kept; the rest of the web lines too. -/
def noteWebLine (l : String) : IO Unit := do
  webLines.modify fun a => (if a.size ≥ 400 then a.extract 1 a.size else a).push l
  match l.splitOn "\t" with
  | "evalr" :: _ :: tag :: rest =>
    let ans := "\t".intercalate rest
    pageAnswers.modify fun a => match a.findIdx? (·.1 == tag) with
      | some i => a.modify i fun (t, _, ms) => (t, ans, ms)
      | none => a.push (tag, ans, 0)
  | _ => pure ()

/-- The frame's cell text, rows joined by newlines (wide characters' continuation cells left
out). -/
def screenText (scr : Screen) : String :=
  let rows := scr.cells.map fun r =>
    String.ofList (r.toList.filterMap fun c => if c.cont then none else some c.ch)
  "\n".intercalate rows.toList

/-- The texts of the frame's pixel chrome, joined by ` | `. -/
def chromeText (scr : Screen) : String :=
  " | ".intercalate (scr.chrome.toList.filterMap fun | .text _ _ t .. => some t | _ => none)

private def b2s (b : Bool) : String := if b then "true" else "false"

/-- Tab names (`*` appended when dirty), joined by ` | `. -/
def tabList (ds : Array EditorDoc) : String :=
  " | ".intercalate (ds.toList.map fun d => d.tabName ++ (if d.doc.dirty then "*" else ""))

/-- The open overlay as the `overlay` probe answers it. -/
def overlayText (s : State) : String :=
  match s.overlay with
  | none => "none"
  | some (.prompt d) => s!"dialog {d.title} [{", ".intercalate (d.buttons.toList.map (·.1))}]"
  | some (.quickPick q) =>
      s!"pick {reprStr q.mode} {q.query}{(q.titleOverride?.map (" | " ++ ·)).getD ""}"
  | some (.contextMenu m) => s!"menu {", ".intercalate (m.items.toList.map (·.title))}"

/-- The Library page's items for the `library` probe (see the module doc). -/
def libraryText (v : LibraryView) : String :=
  if !v.loaded then "none" else
  "; ".intercalate (v.scan.items.map fun it =>
    let st := match it.kind, v.busy?, v.installed? it.id with
      | .get, some b, _ =>
        let op := (reprStr b.op).replace "Ideil.UI.LibraryOp." ""
        if b.id == it.id then s!"busy {op} {b.phase} {b.pct}" else
        match v.installed? it.id with | some i => s!"in {i.commit.take 7}" | none => "out"
      | .get, none, some i => s!"in {i.commit.take 7}"
      | .get, none, none => "out"
      | k, _, _ => (reprStr k).replace "Ideil.UI.LibraryKind." ""
    let bs := (Library.actions v it).map (·.label it.kind)
    s!"{it.id} {st} [{", ".intercalate bs.toList}]").toList

/-- The value of probe `key` (see the module doc) on a frame; page queries are `pageValue`'s. -/
def value (s : State) (scr : Screen) (key : String) : String :=
  let cur := s.cur.buf.cursor
  match key.splitOn " " with
  | ["tab"] => s.cur.tabName
  | ["title"] => s!"{s.cur.tabName}{if s.doc.dirty then " •" else ""} — IDEiL"
  | ["file"] => s.doc.path.toString
  | ["kind"] => match s.cur.kind with
    | .text => "text" | .diff _ => "diff" | .themeEditor => "themeEditor" | .welcome => "welcome"
    | .image _ => "image" | .markdown _ => "markdown" | .web w => s!"web {w.id}"
    | .library => "library"
  | ["cursor"] => s!"{cur.line + 1}:{cur.col + 1}"
  | ["line"] => s.cur.buf.lines.getD cur.line ""
  | ["lines"] => toString s.cur.buf.lines.size
  | ["scroll"] => toString (s.scrollLine + 1)
  | ["dirty"] => b2s s.doc.dirty
  | ["readonly"] => b2s s.readOnly
  | ["diags"] => toString s.diagnostics.size
  -- the engine's progress: the line it elaborates (1-based) while busy, `idle` otherwise
  | ["progress"] => match s.cur.progressLine with | some n => s!"line {n + 1}" | none => "idle"
  | ["tabs"] => tabList s.docs
  | ["tabs2"] => (s.other?.map (tabList ·.docs)).getD "(no split)"
  | ["group"] => toString s.activeGroup
  | ["docs"] => toString s.docs.size
  | ["focus"] => (reprStr s.focus).replace "Ideil.UI.Focus." ""
  | ["mode"] => (reprStr s.mode).replace "Ideil.UI.Mode." ""
  | ["overlay"] => overlayText s
  | ["message"] => s.message
  | ["engine"] => s.engineLabel
  | ["workers"] => EngineWorkers.message s
  | ["clipboard"] => s.clipboard
  -- the References tab's rows: `<file>:<line>:<col>` (1-based), `!` after a stale file's
  | ["refs"] => "; ".intercalate (s.panel.refs.toList.map fun e =>
      s!"{e.path}:{e.pos.line + 1}:{e.pos.col + 1}{if e.stale then "!" else ""}")
  | ["refcount"] => toString s.panel.refs.size
  | ["panel"] =>
    if !s.build.visible then "hidden" else
    s!"{(reprStr s.panel.tab).replace "Ideil.UI.PanelTab." ""} {(layout s).panel.h}"
  | ["sidebar"] => b2s s.prefs.sidebar
  | ["image"] => if s.cur.kind.isImage then Image.scaleText s.cur.img.scalePct else "none"
  | ["infoview"] => b2s s.prefs.infoview
  | ["prefs"] => reprStr s.prefs
  | ["pinned"] => b2s s.infoState.pinned.isSome
  | ["paused"] => b2s s.infoState.paused
  | ["goals"] => " / ".intercalate s.cur.goalsText.toList
  | ["scratch"] => Scratch.shown s.scratch.input
  | ["restored"] => s.cur.restored.getD "none"
  | ["scratchrows"] => " / ".intercalate (s.scratch.rows.toList.map fun r =>
      s!"{(reprStr r.kind).replace "Ideil.UI.ScratchKind." ""}: {Scratch.shown r.text}")
  | ["webtabs"] => "; ".intercalate (s.webTabs.toList.map fun w =>
      s!"{w.id} \
        {w.url}{if w.detached then " detached" else ""}{if w.failed then " failed" else ""}")
  | ["freshness"] =>
    let f := match s.blueprint.freshness with
      | .unknown => "unknown" | .fresh => "fresh" | .building => "building"
      | .stale cs => s!"stale [{", ".intercalate cs.toList}]"
    s!"{f}{if s.blueprint.freshLabel.isEmpty then "" else s!" ({s.blueprint.freshLabel})"}\
      {if s.blueprint.building then " building" else ""}"
  | ["screen"] => screenText scr ++ "\n" ++ chromeText scr
  | ["chrome"] => chromeText scr
  | ["targets"] =>
      " ".intercalate ((PxTargets.lines s).toList.filter (!·.startsWith "#") |>.map fun l =>
      (l.splitOn " ").headD "")
  | ["targetrects"] => "; ".intercalate ((PxTargets.lines s).toList.filter (!·.startsWith "#"))
  | ["hover"] => match s.hoverPt with
    | some (x, y) => s!"{x} {y}"
    | none => "none"
  | ["hovertext"] => match s.hover? with  -- the hover box's signature and doc
    | some h => s!"{h.sig}\n{h.doc}"
    | none => "none"
  | ["site"] => s.site.url?.getD "none"  -- wait for the server, not a fixed time
  | ["library"] => libraryText s.library  -- the Library's items, their states and buttons
  | ["picksel"] => match s.overlay with  -- the quick pick's selected row
    | some (.quickPick q) => (q.selected?.map (·.label)).getD "none"
    | _ => "none"
  | ["math"] =>  -- the formulas laid out and rejected, and the ones drawn this frame
    let (r, f) := s.mathCounts
    s!"ready {r} failed {f} drawn {scr.formulas.size}"
  | ["cursorpt"] => match scr.cursorPt with
    | some (x, y) => s!"{x} {y}"
    | none => "none"
  -- the find bar (query, count, toggles) and the Search tab (query, hits, toggles)
  | ["find"] => match s.find? with
    | some f =>
        s!"{f.query} {f.countText} case={(f.matchCase.map b2s).getD "smart"} \
          word={b2s f.wholeWord} regex={b2s f.regex}"
    | none => "closed"
  | ["search"] =>
    let st := s.panel.search
    s!"{st.query} {st.hits.size}{if st.running.isSome then " running" else ""} \
      case={(st.matchCase.map b2s).getD "smart"} word={b2s st.wholeWord} regex={b2s st.regex}"
  | ["window"] => match s.pxGeom with  -- the window the frame was laid out for (points)
    | some g => s!"{g.winW} {g.winH}"
    | none => s!"cells {s.cols} {s.rows}"
  | ["cell"] => match s.pxGeom with  -- the editor font's cell, hundredths of a point
    | some g => s!"{g.cellW} {g.cellH}"
    | none => "none"
  -- the theme designer's selection: `chrome.status bg`, `token.keyword`, `seed keyword`
  | ["theme"] => s.themeSpec.name
  | ["follow"] =>
    let sys := match s.sysLight? with
      | some l => if l then "light" else "dark"
      | none => "unread"
    s!"{if s.themeFollow.on then "on" else "off"} {sys}"
  | ["themepair"] =>
    if s.cur.kind != .themeEditor || !s.cur.themeEd.pairView then "off" else
    let shown := ThemeEditor.modeName s.themeEdMode
    match s.cur.themeEd.other?, s.cur.themeEd.otherFor? with
    | some o, some (_, sp, _) => s!"{shown} {ThemeEditor.modeName o.mode} {sp.name}"
    | _, _ => s!"{shown} pending"
  | ["themeslot"] =>
    if s.cur.kind != .themeEditor then "none" else
    match s.cur.themeEd.sel with
    | .slot k ch => ThemeEditor.chName k ch
    | .seed sd => s!"seed {sd.key}"
  | ["target", n] => match PxTargets.find? s n with
    | some r => s!"{r.x} {r.y} {r.w} {r.h}"
    | none => "none"
  | _ => s!"(unknown probe '{key}')"

/-- `@text:<s>` script targets (`Loop.textTargets`): the first cell `(col, row)` where `s` starts
(`_` stands for a space), rows top to bottom; `<s>#<n>` the n-th occurrence; `ok` filters the
cells (`text:<s>@<target>`). -/
def findText? (scr : Screen) (t : String) (ok : Nat × Nat → Bool := fun _ => true) :
    Option (Nat × Nat) := Id.run do
  -- `<s>#<n>`: the n-th occurrence (1-based), in reading order
  let (t, nth) := match t.splitOn "#" with
    | [a, n] => match n.toNat? with | some k => (a, max k 1) | none => (t, 1)
    | _ => (t, 1)
  let want := (t.replace "_" " ").toList
  if want.isEmpty then return none
  let mut seen := 0
  for r in [0:scr.cells.size] do
    let cs := (scr.cells[r]!.toList.zipIdx).filter (!·.1.cont)
    let chars := cs.map (·.1.ch)
    for i in [0:cs.length] do
      if (chars.drop i).take want.length == want && ok ((cs[i]!).2, r) then
        seen := seen + 1
        if seen == nth then return some ((cs[i]!).2, r)
  return none

/-- `@chrome:<s>` targets: the first pixel chrome text op containing `s` (`_` = space): a point
inside it (left part of its line box). -/
def findChrome? (scr : Screen) (t : String) : Option (Nat × Nat) :=
  let want := t.replace "_" " "
  scr.chrome.findSome? fun
    | .text x y txt size .. => if txt.contains want then some (x + 3, y + size / 2 + 1) else none
    | _ => none

/-- `page <id> <query…>`: the last answer to that query (`(pending)` before the first), asking the
page again (`ask id tag js`) when the last question is older than 150 ms. -/
def pageValue (id : Nat) (words : List String) (ask : Nat → String → String → IO Unit) :
    IO String := do
  let some js := WebTest.query words | return s!"(unknown page query '{" ".intercalate words}')"
  let tag := s!"q{id}.{← epoch.get}:{" ".intercalate words}"
  let now ← IO.monoMsNow
  let a ← pageAnswers.get
  let (ans, sent) := match a.find? (·.1 == tag) with
    | some (_, ans, ms) => (ans, ms)
    | none => ("(pending)", 0)
  if sent == 0 || now ≥ sent + 150 then
    pageAnswers.modify fun a => match a.findIdx? (·.1 == tag) with
      | some i => a.modify i fun (t, x, _) => (t, x, now)
      | none => a.push (tag, ans, now)
    ask id tag js
  return ans

/-- A probe on the last presented frame (`(no frame)` before the first). -/
def probe (ask : Nat → String → String → IO Unit) (key : String) : IO String := do
  match key.splitOn " " with
  | "page" :: id :: words => pageValue (id.toNat?.getD 0) words ask
  | "filecount" :: path :: words =>
    -- lines of `path` (`$NAME` from the environment) that contain the text; 0 when it is missing
    let path ← if path.startsWith "$" then do
        let cs := (path.drop 1).toString.toList
        let name := cs.takeWhile fun c => c.isAlphanum || c == '_'
        let rest := String.ofList (cs.drop name.length)
        pure (((← IO.getEnv (String.ofList name)).getD "") ++ rest)
      else pure path
    let t := " ".intercalate words
    let text ← try IO.FS.readFile path catch _ => pure ""
    return toString ((text.splitOn "\n").filter (·.contains t)).length
  | "log" :: words =>
    let t := " ".intercalate words
    return b2s ((← webLines.get).any (·.contains t))
  | ["store"] =>
    -- the op store after the last frame that sent the chrome, and the formulas the frame left out
    let (n, b, d) ← IdeilGui.storeLast.get
    let cut := ((← lastScreen.get).map (·.formulasCut)).getD 0
    return s!"ops {n} pool {b} dropped {d} cut {cut}"
  | ["masks"] =>
    -- the mask store as last read: its masks, bytes, evictions and refusals, and whether it
    -- stays within its caps
    let (n, b, e, r) ← MaskStore.last.get
    let ok := n ≤ MaskStore.entries && b ≤ MaskStore.capBytes
    return s!"masks {n} bytes {b} evicted {e} refused {r} {if ok then "within" else "over"} caps"
  | ["appearance"] =>
    return match ← lastAppearance.get with
      | some l => if l then "light" else "dark"
      | none => "unset"
  | _ =>
    let (some st, some scr) := (← lastState.get, ← lastScreen.get) | return "(no frame)"
    return value st scr key

end IdeilGui.Probe
