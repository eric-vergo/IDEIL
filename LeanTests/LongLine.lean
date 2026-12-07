/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import LeanTests.LargeFileKeys
import LeanTests.PaneScroll
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import Ideil.UI.Panel

/-!
# Very long lines

The Lean side of the frames that show a very long line (a minified file, a data line, generated
code): the first line of a Lean tab has 2,000, 200,000 or 2,000,000 characters, on the pixel GUI
state of `LargeFileKeys` (1500 × 900 pt, the VS Code chrome, the math preview on).

* `run`: what a user sees and does with a line longer than the editor draws
  (`Ideil.Core.Text.renderLimit`, VS Code's `editor.stopRenderingLineAfter`): the drawn part and
  VS Code's marker, the caret and a selection past the limit, a click after the marker, find,
  the bracket pair, typing, copy and the save round trip on the whole line; a press on the marker
  turning the limit off for the editor (the rest of the line drawn as the scroll reaches it); the
  lexers' limit
  (`tokenLimit`); the scroll clamp against the whole-line rule it replaced; the rows that quote a
  long line (Search, Problems, the infoview, a hover).
* `timing` (a timing unit): each frame kind's cost with a line of 2,000, 200,000 and 2,000,000
  characters on screen (`frameKinds`), compiled, against the keystroke budget and the
  2,000-character frame.

`IDEIL_LONG_LINE_BENCH=1 ideil-gui-test` prints the phase table of each frame kind (`bench`).
-/

namespace LongLine

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open LargeFileKeys (median Phases)

/-- A comment line of `n` characters made of generated words (the same words for every `n`);
with `utf8` some of the words are Greek or mathematical (`α`, `ω`, `∀`, `→`), so the line is not
ASCII. -/
def longText (n : Nat) (utf8 : Bool := false) : String := Id.run do
  let words := if utf8 then #["αlpha", "beta", "γ", "ωmega", "lemma", "∀x", "ring", "→", "exact",
    "apply"] else #["alpha", "beta", "gamma", "omega", "lemma", "simp", "ring", "norm", "exact",
    "apply"]
  let mut out := "--"
  let mut i := 0
  while out.length < n do
    out := out ++ " " ++ words[(i * 7 + i / 3) % words.size]!
    i := i + 1
  return String.ofList (out.toList.take n)

/-- The tab's lines: the long line, then 200 short ones. -/
def longLines (n : Nat) (utf8 : Bool := false) : Array String :=
  #[longText n utf8] ++ (Array.range 200).map fun i => s!"-- line {i + 2}"

/-- The pixel GUI state (1500 × 900 pt, chrome and math preview on) on one Lean tab of `lines`,
the caret at `p`, drawn once. -/
def stateOn (lines : Array String) (p : Pos := ⟨0, 0⟩) : State :=
  let s := PixelChromeBase.guiPx 1500 900 (m := { icons := true })
  let d : EditorDoc :=
    ({ buf := (Buffer.ofLines lines).setCursor p, doc := { path := "/w/long.lean" } } :
      EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := State.mathPreviewDefault }
  let s := s.withChrome (some "on")
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  ({ s with cols, rows }.ensureVisible).prepareFrame

/-- The pixel GUI state (`stateOn`) on one Lean tab whose first line has `n` characters, the caret
at `p`. -/
def longState (n : Nat) (p : Pos := ⟨0, 0⟩) (utf8 : Bool := false) : State :=
  stateOn (longLines n utf8) p

/-- One frame of the GUI loop on `s` at clock `now` with the events `evs s` (the tick first): the
new state and the phases' times (the reducer, `prepareFrame`, the composed screen, the hit map's
named targets). -/
def frameWith (s : State) (now : Nat) (evs : State → Array Event) : IO (State × Phases) := do
  let t0 ← LeanTests.Support.Stamp.now
  let s ← IO.lazyPure fun _ =>
    (evs s).foldl (fun s e => (update s e).1) (update s (.tick now)).1
  let t1 ← LeanTests.Support.Stamp.now
  let s ← IO.lazyPure fun _ => s.prepareFrame
  let t2 ← LeanTests.Support.Stamp.now
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let k := scr.cells.size
  let t3 ← LeanTests.Support.Stamp.now
  let n := h.lines.size + k % 1
  let t4 ← LeanTests.Support.Stamp.now
  let ph : Phases :=
    { update := t0.span t1, prepare := t1.span t2, screen := t2.span t3, targets := t3.span t4 }
  return ({ s with nowMs := now + n % 1 }, ph)

/-- `k` frames on `s`, 60 ms apart on the state's clock, the `i`-th with the events `evs i s`. -/
def framesOn (s : State) (k : Nat) (evs : Nat → State → Array Event) : IO (Array Phases) := do
  let mut s := s
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for i in [0:k] do
    let (s', ph) ← frameWith s now (evs i)
    s := s'
    out := out.push ph
    now := now + 60
  return out

/-- A key as an event. -/
def key (k : Key) : Event := .key k {}

/-- A horizontal wheel notch over the editor's text (right for `i` even after the first ten,
left before). -/
def hwheel (i : Nat) (s : State) : Array Event :=
  let l := layout s
  let m : Mouse := { kind := .wheelDown, col := l.text.x + 3, row := l.text.y + 2,
                     mods := { shift := true } }
  let m := if i < 10 then m else { m with kind := .wheelUp }
  #[.mouse m]

/-- The window's width shrunk by `i` × 10 points (the live resize's step: the geometry, the grid
the point layout derives for it, the reducer's `.resize`). -/
def resizeStep (i : Nat) (s : State) : Array Event :=
  match s.pxGeom with
  | none => #[]
  | some g =>
    let w := 1500 - 10 * (i % 30)
    let s' := { s with pxGeom := some { g with winW := w } }
    let (c, r) := PxFrame.gridFor s' s'.pxGeom.get!
    #[.resize c r]

/-- `s` with the window width of `resizeStep i` (the shell's `pxSync` sets the geometry before the
step's events). -/
def resizedGeom (i : Nat) (s : State) : State :=
  match s.pxGeom with
  | none => s
  | some g => { s with pxGeom := some { g with winW := 1500 - 10 * (i % 30) } }

/-- The Search panel showing the hits of `needle` on the long line of `n` characters (one file;
at most `most` of them, the first), drawn once. -/
def searchState (n : Nat) (needle : String := "omega") (most : Nat := n) : State :=
  let text := longText n
  let cs := text.toList.toArray
  let nd := needle.toList.toArray
  let cols := (occurrences cs nd).extract 0 most
  let hits := cols.map fun c =>
    ({ path := "/w/long.lean", pos := ⟨0, c⟩, len := nd.size, text } : SearchHit)
  let s := PaneScroll.base
  let s := { s with build := { s.build with visible := true },
                    panel := { s.panel with tab := .search,
                                            search := { s.panel.search with hits } } }
  PixelHitPath.settle s

/-- A wheel notch over the Search panel's list. -/
def searchWheel (_ : Nat) (s : State) : Array Event :=
  match (layout s).px with
  | some p =>
    let b := PxPanel.bodyRect p
    #[.mouse (PaneScroll.at_ s .wheelDown (b.x + 120) (b.y + 30))]
  | none => #[]

/-- The surfaces that quote the long line of `n` characters: an error on line 1 whose message is
the line (the infoview at the caret shows it, the Problems list lists it), the caret on line 1,
drawn once. -/
def quoteState (n : Nat) : State :=
  let diags := #[({ start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .error,
                    message := longText n } : Diag)]
  let s := PaneScroll.base.modifyDoc fun d => { d with diagnostics := diags }
  let s := { s with build := { s.build with visible := true },
                    panel := { s.panel with tab := .problems } }
  PixelHitPath.run1 s .toggleInfoview

/-- A hover over line 1 whose signature is the long line of `n` characters, drawn once. -/
def hoverState (n : Nat) : State :=
  let h : UIHover := { signature := longText n, doc := "" }
  PixelHitPath.settle { PaneScroll.base with hover? := some (Hover.ofAnswer h ⟨0, 0⟩) }

/-- A key over the quoting surfaces: Down and Up between lines 1 and 2 (the infoview's message
shown and gone). -/
def quoteKey (i : Nat) (_ : State) : Array Event := #[key (if i % 2 == 0 then .down else .up)]

/-- Prints the phase table of each frame kind at 2,000, 200,000 and 2,000,000 characters. -/
def bench : IO Unit := do
  for n in [2000, 200000, 2000000] do
    let s := longState n
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: Down / Up over the long line"
      (← framesOn s 20 fun i _ => #[key (if i < 10 then .down else .up)]))
    let s5 := longState n ⟨10, 3⟩
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: a typed character on line 11"
      (← framesOn s5 10 fun _ _ => #[key (.char 'x')]))
    let s0 := longState n ⟨0, 5⟩
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: a typed character on the long line"
      (← framesOn s0 10 fun _ _ => #[key (.char 'x')]))
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: a horizontal wheel notch"
      (← framesOn s 20 hwheel))
    let mut ps := #[]
    let mut st := s
    for i in [1:21] do
      let (st', ph) ← frameWith (resizedGeom i st) (st.nowMs + 60) (resizeStep i)
      st := st'
      ps := ps.push ph
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: a live-resize step" ps)
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: a Search list frame (hits on the long line)"
      (← framesOn (searchState n) 10 searchWheel))
    LeanTests.Support.say
      (LargeFileKeys.report s!"{n}: the infoview and Problems quoting it (Down / Up)"
      (← framesOn (quoteState n) 10 quoteKey))
    LeanTests.Support.say (LargeFileKeys.report s!"{n}: a hover quoting it (a frame)"
      (← framesOn (hoverState n) 10 fun _ _ => #[]))

/-- One frame kind (`down`, `type`, `typeOn`, `typeMid`, `typeEnd` (on a non-ASCII line with
`utf8`), `hwheel`, `resize`, `search`, `quote`, `hover`) at
`n` characters, `k` frames (a sampler attached from outside reads where the time goes). -/
def profile (kind : String) (n k : Nat) (utf8 : Bool := false) : IO Unit := do
  let ps ← match kind with
    | "typeMid" => framesOn (longState n ⟨0, n / 2⟩ utf8) k fun _ _ => #[key (.char 'x')]
    | "typeEnd" => framesOn (longState n ⟨0, n⟩ utf8) k fun _ _ => #[key (.char 'x')]
    | "enterMid" => framesOn (longState n ⟨0, n / 2⟩ utf8) k fun _ _ => #[key .enter]
    | "backspaceMid" => framesOn (longState n ⟨0, n / 2⟩ utf8) k fun _ _ => #[key .backspace]
    | "type" => framesOn (longState n ⟨10, 3⟩) k fun _ _ => #[key (.char 'x')]
    | "typeOn" => framesOn (longState n ⟨0, 5⟩) k fun _ _ => #[key (.char 'x')]
    | "hwheel" => framesOn (longState n) k hwheel
    | "search" => framesOn (searchState n) k searchWheel
    | "quote" => framesOn (quoteState n) k quoteKey
    | "hover" => framesOn (hoverState n) k fun _ _ => #[]
    | "resize" => do
      let mut ps := #[]
      let mut st := longState n
      for i in [1:k + 1] do
        let (st', ph) ← frameWith (resizedGeom i st) (st.nowMs + 60) (resizeStep i)
        st := st'
        ps := ps.push ph
      pure ps
    | _ => framesOn (longState n) k fun i _ => #[key (if i % 20 < 10 then .down else .up)]
  LeanTests.Support.say (LargeFileKeys.report s!"{n}: {kind}" ps)

/-! ### What a user sees and does -/

open Ideil.Core.Text (renderLimit tokenLimit)

/-- A line of `n` characters: `a`s with `(` at column `o` and `)` at column `c`, and `zzz` at
column `z` (each placed only when inside the line). -/
def marked (n o c z : Nat) : String := Id.run do
  let mut cs := Array.replicate n 'a'
  if o < n then cs := cs.set! o '('
  if c < n then cs := cs.set! c ')'
  for k in [0:3] do
    if z + k < n then cs := cs.set! (z + k) 'z'
  return String.ofList cs.toList

/-- A terminal state (120 × 30 cells) on one Lean tab of `lines`, the caret at `p`. -/
def termState (lines : Array String) (p : Pos := ⟨0, 0⟩) : State :=
  let d : EditorDoc :=
    ({ buf := (Buffer.ofLines lines).setCursor p, doc := { path := "/w/t.lean" } } :
      EditorDoc).withLang
  ({ docs := #[d], cols := 120, rows := 30 } : State).prepareFrame

/-- The text area's row `r` of `s` as drawn (the terminal's cells). -/
def textRow (s : State) (r : Nat) : String :=
  let l := layout s
  let row := (render s s.cols s.rows).rowText (l.text.y + r)
  String.ofList ((row.toList.drop l.text.x).take l.text.w)

/-- The whole-line rule the scroll clamp replaced (drop codepoints from the start until the rest
fits in `room`), as a reference for the lines it measures alike. -/
def fitFromRef (l : String) (room : Nat) : Nat := Id.run do
  let cs := l.toList
  let mut width := Ideil.Term.listWidth cs
  let mut n := 0
  let mut rest := cs
  for _ in [0:cs.length + 1] do
    if width ≤ room then break
    match rest with
    | c :: tl => width := width - Ideil.Term.charWidth c; rest := tl; n := n + 1
    | [] => break
  return n

/-- The drawn part, VS Code's marker, the caret and the selection past the limit. -/
def drawn (check : Check) : IO Unit := do
  let n := 2000000
  let long := marked n 15000 15010 1500000
  -- the start of the line, and the marker after the drawn part
  let s := termState #[long, "short"]
  check "long line: the row shows the line's start"
    ((textRow s 0).startsWith "aaaa" && (s.lineMap 0).isCut) (textRow s 0)
  let sEnd := s.setScroll 0 (renderLimit - 20)
  let row := textRow sEnd 0
  let mark := overflowMark n
  check "long line: past the render limit the row ends with VS Code's marker, `Show more (1.9 MB)`"
    (mark == "Show more (1.9 MB)" &&
      row.startsWith ("«" ++ String.ofList (List.replicate 19 'a')) &&
      (row.splitOn mark).length == 2 && (((row.splitOn mark).getD 1 "").all (· == ' ')))
    row
  -- End: the caret at the line's end, drawn after the marker, the view scrolled to show it
  let (e, _) := LeanTests.Support.keys s [.endKey]
  let h := (layout e).text.h
  let w := (layout e).text.w
  let cell := e.editorCellOff? h e.buf.cur
  check "long line: End puts the caret at the line's end, drawn after the marker in view"
    (e.buf.cur.col == n && e.scrollCol ≤ renderLimit &&
      cell == some ((e.lineMap 0).cells, 0) && (cell.map (·.1)).any (· < w))
    s!"caret {e.buf.cur.col}, scroll {e.scrollCol}, cell {cell}, width {w}"
  -- a click after the marker: the line's end, as VS Code puts it
  let m := e.lineMap 0
  check "long line: a cell after the marker stands for the line's end; a column past the drawn \
      part is drawn after the marker"
    (m.toBuffer (m.cells + 3) == n && m.toBuffer 0 0 == e.scrollCol &&
      m.toDisplay (renderLimit + 1) == m.cells && m.toDisplay n == m.cells)
    s!"{m.toBuffer (m.cells + 3)} {m.toBuffer 0 0} {e.scrollCol} {m.toDisplay (renderLimit + 1)} \
      {m.toDisplay n} {m.cells}"
  -- Shift-End from column 5 selects the whole rest; copy gives it
  let (sel, _) := LeanTests.Support.evs (termState #[long] ⟨0, 5⟩) [.key .endKey { shift := true }]
  let copied := match sel.selection? with
    | some (a, b) => sel.buf.textRange a b
    | none => ""
  check "long line: a selection past the render limit holds the whole rest of the line"
    (copied.length == n - 5 && copied == (long.drop 5).toString) s!"{copied.length}"
  -- a press on the marker: the render limit off for this editor, the rest of the line drawn
  let l := layout sEnd
  let mx := l.text.x + (sEnd.lineMap 0).toDisplay (renderLimit + 1) - 2
  let (p, _) := LeanTests.Support.evs sEnd [LeanTests.Support.Mouse.press mx l.text.y,
    LeanTests.Support.Mouse.release mx l.text.y]
  check "long line: a press on the marker turns the render limit off for the editor; the caret \
      stays"
    ((sEnd.lineMap 0).onMark (mx - l.text.x) && p.cur.renderAll &&
      p.buf.cur == sEnd.buf.cur && !(p.lineMap 0).isCut && !(textRow p 0).contains mark)
    s!"{textRow p 0}"
  let far := p.setScroll 0 (1500000 - 10)
  check "long line: with the limit off the part at 1,500,000 is drawn (its `zzz`)"
    ((textRow far 0).contains "aaaaazzzaaa" && (far.lineMap 0).base == 1500000 - 10 -
      (1500000 - 10) % renderLimit) (textRow far 0)
  let (pe, _) := LeanTests.Support.keys p [.endKey]
  check "long line: with the limit off End scrolls to the line's end, drawn"
    (pe.buf.cur.col == n && pe.scrollCol > n - 200 && pe.maxScrollCol > renderLimit)
    s!"{pe.scrollCol} {pe.maxScrollCol}"
  check "long line: another tab keeps the limit (it is the editor's)"
    (!(termState #[long, "short"]).cur.renderAll) ""

/-- Find, the bracket pair, typing and the save round trip past the limit. -/
def edits (check : Check) : IO Unit := do
  let n := 2000000
  let long := marked n 15000 15010 1500000
  -- find: the match far past the drawn part, Enter moves the caret to it
  let f := LeanTests.Support.typed (LeanTests.Support.keys (termState #[long, "x"]) [.ctrl 'f']).1
    "zzz"
  let hits := (f.find?.map (·.hits)).getD #[]
  check "long line: find sees the whole line (a match at column 1,500,000)"
    (hits.any fun (a, b) => a == ⟨0, 1500000⟩ && b == ⟨0, 1500003⟩) s!"{repr hits}"
  -- the bracket pair past the render limit, on a line too long to tokenise
  let b := termState #[long] ⟨0, 15001⟩
  check "long line: the bracket pair at columns 15,000 and 15,010 is matched"
    (b.cur.hl.bracket? == some (⟨0, 15000⟩, ⟨0, 15010⟩)) s!"{repr b.cur.hl.bracket?}"
  let far := marked n 15000 (15000 + tokenLimit + 10) 0
  let bf := termState #[far] ⟨0, 15001⟩
  check "long line: a partner more than `tokenLimit` codepoints along the line is not looked for"
    (bf.cur.hl.bracket?.isNone) s!"{repr bf.cur.hl.bracket?}"
  -- typing at column 15,000: the character lands there, the rest of the line kept
  let ty := LeanTests.Support.typed (termState #[long] ⟨0, 15000⟩) "Q"
  let l0 := ty.buf.getLine 0
  check "long line: a character typed past the render limit is inserted there"
    (l0.length == n + 1 && (Ideil.Core.Text.window l0 14999 3) == "aQ(" &&
      ty.buf.cur == ⟨0, 15001⟩) (Ideil.Core.Text.window l0 14995 10)
  -- the save round trip: the bytes a save writes, read back
  LeanTests.Support.withRtTempDir fun dir => do
    let p := dir / "long.lean"
    IO.FS.writeFile p (docDiskText ty.cur)
    let (back, _) := Document.parse (← IO.FS.readFile p)
    check "long line: saved and read back, the whole line is kept"
      (back.lines == ty.buf.lines) s!"{back.lines.size} lines, {(back.getLine 0).length}"

/-- The lexers' limit and the scroll clamp. -/
def limits (check : Check) : IO Unit := do
  -- a line of `tokenLimit` codepoints is not tokenised and keeps the state; one shorter is
  let inComment : Ideil.Lang.Lex.State := .blockComment 1 false 0
  let atLimit := String.ofList (List.replicate tokenLimit 'x')
  let below := String.ofList (List.replicate (tokenLimit - 1) 'x')
  let (sp, st) := Ideil.Lang.Lex.scanLine inComment atLimit
  let (sp2, _) := Ideil.Lang.Lex.scanLine .normal below
  check "long line: a line of 20,000 codepoints is not tokenised and keeps the lexer's state"
    (sp.isEmpty && st == inComment && !sp2.isEmpty) s!"{sp.size} {sp2.size}"
  check "long line: Markdown, TOML, YAML, Python, shell and JSON skip it alike"
    ((Ideil.Lang.MarkdownLex.scanLine .text atLimit).1.isEmpty &&
      (Ideil.Lang.TomlLex.scanLine .normal atLimit).1.isEmpty &&
      (Ideil.Lang.YamlLex.scanLine .normal atLimit).1.isEmpty &&
      (Ideil.Lang.PythonLex.scanLine .normal atLimit).1.isEmpty &&
      (Ideil.Lang.ShellLex.scanLine .normal atLimit).1.isEmpty &&
      (Ideil.Lang.JsonLex.scanLine .normal atLimit).1.isEmpty) ""
  -- the clamp: the rule it replaced on lines drawn whole (wide characters, zero-width marks)
  let lines := #["", "abc", "日本語のテキスト", "éééééé", "a日b本c",
    String.ofList (List.replicate 300 'w'), String.join (List.replicate 40 "x̀́"),
    String.join (List.replicate 90 "ab日")]
  let mut bad : Array String := #[]
  for l in lines do
    for room in [1, 2, 3, 7, 20, 80] do
      if State.fitFrom l room != fitFromRef l room then
        bad := bad.push s!"{l.length} chars, room {room}: {State.fitFrom l room} vs \
          {fitFromRef l room}"
  check "long line: the scroll clamp measures lines drawn whole as the whole-line rule did"
    bad.isEmpty (", ".intercalate bad.toList)
  -- a cut line: the drawn part and the marker fit from the clamp's column, never past the limit
  let n := 2000000
  let s := termState #[String.ofList (List.replicate n 'a')]
  let room := s.scrollRoom
  let mx := s.maxScrollCol
  let m := s.lineMapAt 0 mx
  check "long line: the horizontal scroll stops where the drawn part and its marker fit"
    (mx ≤ renderLimit && m.cells ≤ room && (s.lineMapAt 0 (mx - 1)).cells > room)
    s!"max {mx}, cells {m.cells}, room {room}"
  -- the wheel far right: clamped there
  let mut w := s
  for _ in [0:400] do w := w.hscrollBy 50
  check "long line: the horizontal wheel stops at that column" (w.scrollCol == mx)
    s!"{w.scrollCol} vs {mx}"

/-- The rows that quote a very long line read only what they show. -/
def quotes (check : Check) : IO Unit := do
  let n := 2000000
  let long := longText n
  let col := 1000000
  let h : SearchHit := { path := "/w/long.lean", pos := ⟨0, col⟩, len := 5, text := long }
  let (row, a, z) := Search.row "/w" h
  check "long line: a Search row from a 2,000,000-character line keeps the match and \
      its neighbours only"
    (row.length < 400 && z - a == 5 && (row.toList.drop a |>.take 5) ==
      ((long.drop col).take 5).toString.toList) s!"{row.length} {a} {z}"
  let d : Diag := { start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .error, message := long }
  let pr : Problem := { severity := .error, path := "/w/long.lean", label := "long.lean",
                        pos := ⟨0, 0⟩, message := long }
  check "long line: a Problems row quoting it is cut at the render limit"
    (pr.row.length < renderLimit + 100) s!"{pr.row.length}"
  let ls := Infoview.messageLines Theme.dark d
  let first := (ls.getD 0 default).segs.foldl (fun acc (t, _) => acc ++ t) ""
  check "long line: the infoview's message line is cut at the render limit with `…`"
    (first.length < renderLimit + 100 && first.endsWith " …") s!"{first.length}"
  let (rows, _) := Hover.layoutAll { signature := long, doc := "" }
  let chars := rows.foldl (fun k r => k + r.length) 0
  -- (a wrapped row may begin with its continuation indent)
  check "long line: a hover quoting it lays out its first `renderLimit` codepoints"
    (chars ≤ renderLimit + 4 * rows.size && rows.size ≤ renderLimit / 40)
    s!"{rows.size} rows, {chars}"

/-- The outline of a Lean tab with a code line of `n` characters (the words of `longText`, not a
comment) between two declarations, after a character typed on the first line: the commands the
tick and the key gave, and the tab's outline once the scan tasks among them answered. -/
def outlineAfterKey (n : Nat) : IO (Array Cmd × Array String) := do
  let code := String.ofList ((longText n).toList.drop 3)
  let lines := #["def a := 1", code, "theorem b : True := trivial"] ++
    (Array.range 200).map fun i => s!"-- line {i + 4}"
  let s := stateOn lines ⟨0, 10⟩
  let (s, c1) := update s (.tick (s.nowMs + 1000))
  let (s, c2) := update s (key (.char 'x'))
  let cmds := c1 ++ c2
  let mut s := s
  for c in cmds do
    if let .io j@(.leanOutline ..) := c then
      let sh ← runJob {} { st := State.ofDoc {} } j
      for t in sh.jobs do
        if let .ok ev := t.get then s := (update s ev).1
  return (cmds, s.cur.symbols.map (·.name))

/-- A file holding a code line of 2,000,000 characters gets its syntactic outline from a task
(`Outline.isBig`: more than `Outline.bigBytes` bytes), as a file of many lines does, so a key
there does not scan the line in its frame; the outline the task answers lists the declarations
around it. A file of short lines gets it in the frame, as before. -/
def outline (check : Check) : IO Unit := do
  let isScan (c : Cmd) : Bool := match c with | .io (.leanOutline ..) => true | _ => false
  let (cmds, names) ← outlineAfterKey 2000000
  check "long line: a file with a code line of 2,000,000 characters is outlined in a task"
    (cmds.any isScan) s!"{cmds.size} commands"
  check "long line: the task's outline lists the declarations around the long line"
    (names.contains "a" && names.contains "b") s!"{names}"
  let (cmds, names) ← outlineAfterKey 2000
  check "long line: a file with a code line of 2,000 characters is outlined in the frame"
    (!cmds.any isScan && names.contains "a" && names.contains "b") s!"{names}"

/-- Every correctness check of this module. -/
def run (check : Check) : IO Unit := do
  drawn check
  edits check
  limits check
  quotes check
  outline check

/-! ### Timing -/

/-- The keystroke budget a frame showing a very long line keeps (µs): 8 ms. -/
def budgetUs : LeanTests.Support.Span := .ofUs 8000

/-- The frame kinds the timing unit measures, by name, with their frames on a line of `n`
characters: a cursor move, a typed character elsewhere, a horizontal wheel step, a live-resize
step (the four the keystroke budget bounds), a Search list frame (40 rows from the line), the
infoview and Problems quoting the line, a hover quoting it, and a typed character on the line
itself (the ASCII line is cut by bytes: `Ideil.Core.Text.splitAtCol`), and a typed character, a
Backspace and an Enter in the middle of a line that is not ASCII (the cut walks from the last
edit's cut, `Ideil.Core.Text.ColHint`, not from an end of the line, and Enter reads the two parts
from the line's bytes, `Ideil.Edit.Indent.insertNewline`; the flagged characters are counted in the
edited stretch only, `Ideil.Core.Invisible.lineCountAfter`, and the outline of a file this large is
scanned in a task, `Ideil.UI.Outline.isBig`). -/
def frameKinds : List (String × (Nat → IO (Array Phases))) := [
  ("a cursor move", fun n => framesOn (longState n) 12 fun i _ =>
    #[key (if i % 12 < 6 then .down else .up)]),
  ("a typed character on another line", fun n => framesOn (longState n ⟨10, 3⟩) 10 fun _ _ =>
    #[key (.char 'x')]),
  ("a horizontal wheel step", fun n => framesOn (longState n) 12 hwheel),
  ("a live-resize step", fun n => do
    let mut ps := #[]
    let mut st := longState n
    for i in [1:13] do
      let (st', ph) ← frameWith (resizedGeom i st) (st.nowMs + 60) (resizeStep i)
      st := st'
      ps := ps.push ph
    pure ps),
  ("a Search list frame", fun n => framesOn (searchState n (most := 40)) 10 searchWheel),
  ("the infoview and Problems quoting it", fun n => framesOn (quoteState n) 10 quoteKey),
  ("a hover quoting it", fun n => framesOn (hoverState n) 10 fun _ _ => #[]),
  ("a typed character on the long line", fun n => framesOn (longState n ⟨0, 5⟩) 10 fun _ _ =>
    #[key (.char 'x')]),
  ("a typed character in the middle of a non-ASCII line", fun n =>
    framesOn (longState n ⟨0, n / 2⟩ true) 10 fun _ _ => #[key (.char 'x')]),
  ("a Backspace in the middle of a non-ASCII line", fun n =>
    framesOn (longState n ⟨0, n / 2⟩ true) 10 fun _ _ => #[key .backspace]),
  ("an Enter in the middle of a non-ASCII line", fun n =>
    framesOn (longState n ⟨0, n / 2⟩ true) 10 fun _ _ => #[key .enter]),
  ("a horizontal wheel step with the render limit off, mid-line", fun n =>
    framesOn ((longState n).modifyDoc fun d => { d with renderAll := true, scrollCol := n / 2 })
      12 hwheel)]

/-- Each frame kind (`frameKinds`) at 2,000, 200,000 and 2,000,000 characters, compiled: the
median frame with the 2,000,000-character line within the keystroke budget (`budgetUs`) and at
most 4 times the 2,000-character median plus 1 ms (8 times for the infoview's layout of the
message, which scans its bytes for line breaks; 2 times plus 1.5 ms for the three edits in the
middle of a non-ASCII line, which copy the line about twice), for every kind. The timing stage
reports a failure above load 8 as not comparable (`capTimingLoad`): the bound compares two medians
of a few milliseconds, and the larger one moves by a millisecond at loads well below the core
count, when frames land on the efficiency cores. -/
def timing (check : Check) : IO Unit := do
  LeanTests.Support.capTimingLoad 8
  for (name, frames) in frameKinds do
    let med (n : Nat) : IO LeanTests.Support.Span := do
      return LargeFileKeys.median ((← frames n).map Phases.total)
    let small ← med 2000
    let mid ← med 200000
    let big ← med 2000000
    let detail := note!"{small.usText} / {mid.usText} / {big.usText} µs"
    LeanTests.Support.say
      note!"long line timing, {name}: {detail} at 2,000 / 200,000 / 2,000,000 characters"
    LeanTests.Support.boundCheck check
        s!"long line: {name} with 2,000,000 characters on screen within the keystroke \
      budget" big budgetUs detail
    -- the infoview's layout of a message finds its line breaks by a byte scan of the whole
    -- message (a few ms at 2 MB), so that one may cost more against a short message
    -- an edit inside a non-ASCII line builds the new line from the two parts around the caret
    -- (each part copied, then joined: about two copies of the line's bytes) and compares it with
    -- the line it replaced for flagged characters (`Invisible.lineCountAfter`, at memory speed),
    -- a cost that does not shrink with the short frame: about 1.0 to 1.5 ms at 2 MB on an
    -- M2 Ultra beside a short frame of about 1.3 ms. Those three are held to 2 × the short frame
    -- plus 1.5 ms, so that a read of the whole line's characters (3 ms at 2,000,000 characters)
    -- or a few more copies of it fails the check
    let edit := (name.splitOn "non-ASCII").length > 1
    let k := if name == "the infoview and Problems quoting it" then 8 else if edit then 2 else 4
    let slack := LeanTests.Support.Span.ofUs (if edit then 1500 else 1000)
    LeanTests.Support.boundCheck check
        s!"long line: {name} with 2,000,000 characters at most {k} × the 2,000-character \
      frame" big (k * small + slack) detail
    LeanTests.Support.boundCheck check
        s!"long line: {name} with 200,000 characters at most {k} × the 2,000-character \
      frame" mid (k * small + slack) detail

/-- The median frame of 10 characters typed on the long line of `n` characters (not ASCII with
`utf8`) from column `col` on. -/
def typeOnMedian (n col : Nat) (utf8 : Bool) : IO LeanTests.Support.Span := do
  let ps ← framesOn (longState n ⟨0, col⟩ utf8) 10 fun _ _ => #[key (.char 'x')]
  return LargeFileKeys.median (ps.map Phases.total)

/-- Prints the median frame of a character typed on the long line at its start, middle and end,
ASCII and not, at 20,000 to 20,000,000 characters (`IDEIL_LONG_LINE_TYPE=1`; the sizes from
`IDEIL_LONG_LINE_SIZES`, comma-separated, when set). -/
def typeTable : IO Unit := do
  let sizes := ((← IO.getEnv "IDEIL_LONG_LINE_SIZES").map fun v =>
      (v.splitOn ",").filterMap (·.toNat?)).getD [20000, 200000, 2000000, 20000000]
  for n in sizes do
    for utf8 in [false, true] do
      let mut row : LeanTests.Support.Note :=
        s!"type on the line, {n} characters, {if utf8 then "non-ASCII" else "ASCII"}:"
      for (nm, col) in [("start", 5), ("middle", n / 2), ("end", n)] do
        row := row ++ note!" {nm} {(← typeOnMedian n col utf8).usText} µs"
      LeanTests.Support.say row

/-- With `IDEIL_LONG_LINE_BENCH=1`, prints the table and answers true (the test binary then stops);
with `IDEIL_LONG_LINE_TYPE=1` prints `typeTable` likewise;
with `IDEIL_LONG_LINE_PROFILE=<kind>` runs `profile` (`IDEIL_LONG_LINE_N` characters, default
2,000,000, 200 frames; a non-ASCII line with `IDEIL_LONG_LINE_UTF8=1`); false otherwise. -/
def benchAsked : IO Bool := do
  if (← IO.getEnv "IDEIL_LONG_LINE_BENCH") == some "1" then bench; return true
  if (← IO.getEnv "IDEIL_LONG_LINE_TYPE") == some "1" then typeTable; return true
  if let some k ← IO.getEnv "IDEIL_LONG_LINE_PROFILE" then
    let n := ((← IO.getEnv "IDEIL_LONG_LINE_N").bind (·.toNat?)).getD 2000000
    profile k n 200 ((← IO.getEnv "IDEIL_LONG_LINE_UTF8") == some "1")
    return true
  return false

end LongLine
