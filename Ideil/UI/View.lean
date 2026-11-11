import Ideil.UI.State
import Ideil.UI.KeyMap
import Ideil.Term.Screen
import Ideil.UI.ThemeEditor
import Ideil.UI.CodeActions
import Ideil.UI.Chrome
import Ideil.UI.Welcome
import Ideil.UI.RunImage
import Ideil.UI.RunMarkdown
import Ideil.UI.RunWebTab  -- round 5 B8
import Ideil.UI.RunDialog  -- M1: the dialog, the popups' rectangles
import Ideil.UI.Scrollbar  -- M2: the scrollbar thumbs

/-!
# View

`render` draws the state into a fresh `Screen`, every pane in the rectangle `layout s` gives
it (`Ideil.UI.Layout`), every style from `s.theme`:

```
| sidebar | gutter(5) | marker(1) | text ...          | goals pane (40, F9) |
|         |-- build panel ---------------------------------------------------- |
| message line (diagnostic on cursor line, or transient message)               |
| status bar                                                                    |
```

Then the overlays: the key reference (`Mode.help`), a quick pick, a prompt or a popup.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- `Theme.dark`'s diagnostic styles (kept for callers; `View` reads `s.theme.diag`). -/
def severityStyle : Severity → Style := Theme.diagDefault

def severityName : Severity → String
  | .error => "error" | .warning => "warning" | .info => "info"

def severityMarker : Severity → Char
  | .error => 'E' | .warning => 'W' | .info => 'I'

/-- Whether diagnostic `d` covers the cell at (line, col). Empty ranges cover one cell. -/
def Diag.covers (d : Diag) (line col : Nat) : Bool :=
  let stop := if d.stop == d.start then { d.start with col := d.start.col + 1 } else d.stop
  let p : Pos := ⟨line, col⟩
  decide (d.start ≤ p) && decide (p < stop)

/-- The key reference (palette entry "Help: Key Reference"), generated from `KeyMap`. -/
def helpLines : Array String := KeyMap.helpLines

private def padLeft (s : String) (n : Nat) : String :=
  String.ofList (List.replicate (n - s.length) ' ') ++ s

private def oneLine (s : String) : String := s.map fun c => if c == '\n' then ' ' else c

/-- Keep the last `w` codepoints of a path, marking the cut with `…` and
preferring to cut at a `/` (`…/Analysis/Normed.lean`). -/
def shortenPath (p : String) (w : Nat) : String :=
  if p.length ≤ w then p else
  let keep := (p.toList.drop (p.length - (w - 1)))
  -- cut at the first `/` of the kept tail, unless that leaves too little
  let atSlash := keep.dropWhile (· != '/')
  let tail := if atSlash.length ≥ 8 || atSlash.length * 2 ≥ keep.length then atSlash else keep
  "…" ++ String.ofList tail

/-- The check label without its details: `check: declined: use of sorryAx` becomes
`check: declined`, `check: con-leche ✓ 1279 (452 ms)` becomes `check: con-leche ✓` (QA2-01). -/
def compactCheck (l : String) : String :=
  match l.splitOn ": " with
  | k :: v :: _ :: _ => s!"{k}: {v}"
  | _ => match l.splitOn " (" with
    | a :: _ :: _ => (a.splitOn " ").take 3 |> " ".intercalate
    | _ => l

/-- F-1 (QA6-114): the check label as shown. A pass (`✓`) is about the saved file's
declarations that elaborated: with unsaved edits it reads `check: - (unsaved)`, and with an
error in the file `partial` instead of the check mark. -/
def checkShown (s : State) : String :=
  let l := s.checkLabel
  if (l.splitOn "✓").length ≤ 1 then l
  else if s.dirty then "check: - (unsaved)"
  else if s.diagnostics.any (·.severity == .error) then l.replace "✓" "partial"
  else l

/-- Round 4 C1: the plain status bar's language part (` | Markdown`): non-Lean tabs only (a Lean
tab's bar stays as it was; the chrome bar always shows `{} <language>`). -/
def statusLangPart (s : State) : String :=
  if s.cur.lang == .lean || s.cur.kind != .text then "" else " | " ++ s.cur.lang.name  -- F-1 (QA7-111)

/-- Status bar. The path is shortened (from the left) so the cursor position and
the engine, kernel and check labels always fit (QA1-08); `F1 help` is appended
when there is room. -/
def statusPlain (s : State) (slot? : Option (Nat × Bool) := none) : String :=
  -- several tabs: `[2/3]` after the name (WP2-C); one document: today's text. F1b (QA5-05):
  -- the counter goes first when the bar is too narrow (the tab bar shows the tabs anyway)
  let tabs := if s.docs.size > 1 then s!"  [{s.active + 1}/{s.docs.size}]" else ""
  -- round 4 C4: the focused group (` G1` / ` G2`) after the counter while split
  let tabs := if s.isSplit then (if tabs.isEmpty then "  " else tabs ++ " ") ++ s!"G{s.activeGroup + 1}" else tabs
  let nameW? := slot?.map (·.1)
  -- FV (QA7-505): the chrome bar's slot also says whether the counter is kept
  match slot? with
  | some (_, keep) => statusTextWith s (if keep then tabs else "") nameW?
  | none =>
  let full := statusTextWith s tabs nameW?
  if tabs.isEmpty || full.length ≤ s.cols then full else statusTextWith s "" nameW?
where
  statusTextWith (s : State) (tabs : String) (nameW? : Option Nat) : String :=
    let p := s.buf.cur
    let dirty := if s.dirty then "*" else ""
    let ro := if s.readOnly then " [read-only]" else ""
    -- F-3 (QA6-308): a diff tab counts its changes (F8 / Shift-F8 go through them)
    let ro := match s.cur.kind.diff? with
      | some d => let n := d.changeStarts.size; s!"{ro}  {n} change{if n == 1 then "" else "s"}"
      | none => ro
    let mid := s!"{tabs}{ro}  Ln {p.line + 1}, Col {p.col + 1}  "
    -- E4b: the supervised engine's ` (pid N) rss=NM` is shown only when the whole bar fits
    -- with it (full file name included); otherwise the label is cut before it and the rules
    -- below apply as for any other label
    let engFull := s.engineLabel
    let engShort := match engFull.splitOn " (pid " with
      | a :: _ :: _ => a
      | _ => engFull
    let fullRight := s!"| {engFull} | {s.kernelLabel} | {checkShown s}"
    let eng := if "IDEiL  ".length + s.doc.displayName.length + dirty.length + mid.length +
        fullRight.length ≤ s.cols then engFull else engShort
    let right := s!"| {eng} | {s.kernelLabel} | {checkShown s}"
    -- a long check verdict (`check: declined: <reason>`) is cut to its verdict when the bar
    -- would overflow; the full text goes to the message line when it arrives (QA2-01)
    let right := if ("IDEiL  ".length + dirty.length + mid.length + right.length + 16 ≤ s.cols) then right
      else s!"| {eng} | {s.kernelLabel} | {compactCheck (checkShown s)}"
    let fixed := "IDEiL  ".length + dirty.length + mid.length + right.length
    -- keep up to 15 characters of the file name; a too-narrow window cuts the labels instead
    let base := (System.FilePath.mk s.doc.displayName).fileName.getD s.doc.displayName
    -- FV (QA7-505): the chrome bar passes the file label's slot (`nameW?`), so the name does not
    -- change with the engine text
    let name := shortenPath s.doc.displayName (nameW?.getD (max (s.cols - fixed) (min (base.length + 1) 16)))
    let base := s!"IDEiL  {name}{dirty}{mid}{right}"
    -- E3: ` | 1 fix (Alt-Enter)` when it fits (before the git part and the help hint)
    let fixPart := if s.fixesStatus.isEmpty then "" else s!" | {s.fixesStatus}"
    let base := if !fixPart.isEmpty && base.length + fixPart.length ≤ s.cols then base ++ fixPart else base
    -- WP3-U6: ` | ⑂ main` only when the whole status fits with it (it is dropped first)
    let gitPart := if s.git.branch.isEmpty then "" else s!" | ⑂ {s.git.branch}"
    let base := if !gitPart.isEmpty && name == s.doc.displayName && eng == engFull &&
        right == s!"| {eng} | {s.kernelLabel} | {checkShown s}" && base.length + gitPart.length ≤ s.cols
      then base ++ gitPart else base
    -- round 4 B5: ` | ? N sorries` after the git part when it fits (dropped before git)
    let soPart := let t := Chrome.sorryItem s.sorries; if t.isEmpty || s.prefs.chrome.statusItems then "" else " | " ++ t
    let base := if !soPart.isEmpty && base.length + soPart.length ≤ s.cols then base ++ soPart else base
    -- round 4 C1: ` | Markdown` for a non-Lean tab when it fits (dropped first)
    let langPart := statusLangPart s
    let base := if !langPart.isEmpty && base.length + langPart.length ≤ s.cols then base ++ langPart else base
    -- round 4 B1: ` | blueprint [:port]` when the workspace has one and it fits (dropped before git)
    let bpPart := let b := Chrome.blueprintPlain (Chrome.bpOf s); if b.isEmpty || s.prefs.chrome.statusItems then "" else " | " ++ b
    let base := if !bpPart.isEmpty && base.length + bpPart.length ≤ s.cols then base ++ bpPart else base
    let help := " | F1 help"
    if base.length + help.length ≤ s.cols then base ++ help else base

/-- FV (QA7-505): the engine label's room when the chrome bar's file label slot is decided: the
longest label seen in practice (`external ◦ L1 [v4.34.1] (updating…)` is 35). -/
def chromeEngineReserve : Nat := 36

/-- FV (QA7-505): the width of the chrome bar's file label slot (`left`: `Chrome.statusLeft`):
the name (and whether the tab counter is kept) as `statusPlain` shows them with every right
item dropped and the engine label (without its ` (pid N) rss=NM` tail) given `chromeEngineReserve` cells. It depends on the window width,
the left items, the tab counter, the cursor item and the kernel / check labels, not on the engine
text, so the label (`…/Defs.lean` or `RokickiConstant/Defs.lean`) stays put across engine updates. -/
def chromeNameSlot (s : State) (left : String) : Nat × Bool :=
  let dn := s.doc.displayName
  let eng := match s.engineLabel.splitOn " (pid " with | a :: _ :: _ => a | _ => s.engineLabel
  let eng := eng ++ String.ofList (List.replicate (chromeEngineReserve - min chromeEngineReserve eng.length) ' ')
  let r := { s with git := { s.git with branch := "" }, engineLabel := eng,
                    cols := s.cols - min s.cols (left.length + 2) }
  let t := statusPlain r
  -- the widest `shortenPath dn w` that the reference bar shows right after `IDEiL  `, and whether
  -- it kept the tab counter (`  [i/n]`, dropped first when the bar is narrow)
  let w := ((List.range (dn.length + 1)).reverse.find? fun w =>
    (t.splitOn ("IDEiL  " ++ shortenPath dn w)).length > 1).getD dn.length
  (w, s.docs.size ≤ 1 || (t.splitOn s!"  [{s.active + 1}/{s.docs.size}]").length > 1)

/-- WP3-U8: `IDEiL  ⑂ main  ⊗ 2 ⚠ 0  name  Ln …  | engine | …  Spaces: 2  UTF-8  LF  {} lean4`.
The branch moves to the left; the right items are dropped (Spaces, UTF-8, LF, `{} lean4`)
before the file name is shortened. -/
def statusChrome (s : State) : String := Id.run do
  let left := Chrome.statusLeft s
  let s0 := { s with git := { s.git with branch := "" } }
  let ps := Chrome.statusRightParts s
  let mut best := ""
  -- F-3 (QA6-305): the `N fixes` part is dropped last: first look for a bar that keeps it
  -- (dropping Spaces / UTF-8 / LF / `{} lean4` as needed), then for one without it
  let fixes := s.fixesStatus
  -- FV (QA7-505): the file label's slot is fixed per layout (`chromeNameSlot`): the bars below keep
  -- it, so the label and the items after it up to the engine label do not move as the engine text
  -- changes length; only a bar that does not fit with it at all shortens the name further (`slot?`
  -- none: the pre-FV rule)
  let slot := chromeNameSlot s left
  let mut found := false
  for slot? in [some slot, none] do
    let shown := match slot? with | some (w, _) => shortenPath s.doc.displayName w | none => s.doc.displayName
    for needFix in (if fixes.isEmpty then [false] else [true, false]) do
      found := false
      for k in [0:ps.size + 1] do
        let right := if k == ps.size then "" else "  " ++ "  ".intercalate (ps.extract k ps.size).toList
        -- round 4 C1: when the bar is too wide with the supervised engine's ` (pid N) rss=NM`
        -- tail (which `fitStatus` drops first anyway), try it without the tail
        let short := match s0.engineLabel.splitOn " (pid " with
          | a :: _ :: _ => some { s0 with engineLabel := a }
          | _ => none
        for s1 in [s0] ++ short.toList do
          let core := statusPlain { s1 with cols := s.cols - min s.cols (left.length + 2 + right.length) } slot?
          let core := if core.endsWith " | F1 help" then (core.dropEnd " | F1 help".length).toString else core
          -- round 4 C1: the right items carry `{} <language>`
          let lp := statusLangPart s
          let core := if !lp.isEmpty && core.endsWith lp then (core.dropEnd lp.length).toString else core
          let t := if core.startsWith "IDEiL  " then
              "IDEiL  " ++ left ++ "  " ++ (core.drop "IDEiL  ".length).toString ++ right
            else core ++ right
          if s1.engineLabel == s0.engineLabel then best := t
          if Ideil.Term.listWidth t.toList ≤ s.cols && (t.splitOn shown).length > 1 &&
              (!needFix || (t.splitOn fixes).length > 1) then
            best := t
            found := true
            break
        if found then break
      if found then break
    if found then break
  let help := " | F1 help"
  if Ideil.Term.listWidth best.toList + help.length ≤ s.cols then return best ++ help
  return best

/-- Status bar: `statusPlain`, or with `prefs.chrome.statusItems` `statusChrome`. -/
def statusText (s : State) : String :=
  -- F (QA6-513): in the GUI one cell of padding, so the first item clears the window's rounded
  -- bottom-left corner
  let pad := if s.isGui then " " else ""
  fitStatus (pad ++ if s.prefs.chrome.statusItems then statusChrome s else statusPlain s) s.cols
where
  /-- F-2 (QA6-213): a bar still wider than `cols` loses the supervised ` (pid N) rss=NM` tail
  first, then whole items from the right (cut at the last ` | ` or two-space separator that
  fits), never a label in the middle. -/
  fitStatus (t : String) (cols : Nat) : String := Id.run do
    if Ideil.Term.listWidth t.toList ≤ cols then return t  -- round 4 B1: cells (`▤` is wide)
    let t := match t.splitOn " (pid " with
      | a :: b :: rest =>
        let tail := " (pid ".intercalate (b :: rest)
        let afterPid := (tail.dropWhile (· != ')')).drop 1 |>.toString
        let afterRss := if afterPid.startsWith " rss=" then
            ((afterPid.drop 5).dropWhile (fun c => c != ' ')).toString else afterPid
        a ++ afterRss
      | _ => t
    if Ideil.Term.listWidth t.toList ≤ cols then return t
    let cs := t.toList.toArray
    let mut cut := 0
    for i in [0:min cols cs.size] do
      if cs[i]! == ' ' && (cs[i + 1]? == some '|' || cs[i + 1]? == some ' ') then cut := i
    if cut == 0 then return String.ofList (cs.extract 0 cols).toList
    return String.ofList (cs.extract 0 cut).toList

/-- Whether `(line, col)` lies in the half-open range `[a, b)`. -/
@[inline] private def inRange (a b : Pos) (line col : Nat) : Bool :=
  let p : Pos := ⟨line, col⟩
  decide (a ≤ p) && decide (p < b)

/-- Math preview: `cells` cells from (y, x) holding the Unicode approximation of `tex` (cut, or
padded with blanks), in the editor's colours over `base`'s background. -/
def drawMathCells (scr : Screen) (y x cells : Nat) (tex : String) (base : Style) : Screen := Id.run do
  let style : Style := { base with italic := false, bold := false, underline := false }
  let mut scr := scr
  let mut cx := 0
  for ch in (Ideil.Lang.TexUnicode.approx tex).toList do
    let cw := charWidth ch
    if cw == 0 then continue
    if cx + cw > cells then break
    scr := scr.set y (x + cx) { ch, style }
    if cw == 2 then scr := scr.set y (x + cx + 1) { ch := ' ', style, cont := true }
    cx := cx + cw
  while cx < cells do
    scr := scr.set y (x + cx) { ch := ' ', style }
    cx := cx + 1
  return scr

/-- WP3-U4: the error lens of buffer line `line` on screen row `y`: the first line of the most
severe diagnostic starting on that line, at `x + 2` (`x`: the cell after the drawn text), cut to
the cells before `right`, in `th.lens sev` over the row's background `bg`. Nothing when the lens
is off, when fewer than 6 cells remain, or on a row cut on the right (`»`). -/
def drawLens (scr : Screen) (s : State) (line y x right : Nat) (bg : Ideil.Term.Color)
    (cut : Bool) (w : Nat := 0) : Screen := Id.run do
  if !s.errorLens || cut then return scr
  let lx := x + 2
  if lx + 6 > right then return scr
  -- F-2 (QA6-219): a diagnostic whose first rows are all cut (`»`) shows its lens on its first
  -- row that is not
  let rowCut (l : Nat) : Bool :=
    w > 1 && Ideil.Term.listWidth ((s.buf.getLine l).toList.drop s.scrollCol) > w
  let ds := s.diagsOnLine line
  let some d := ds.find? (·.start.line == line) <|>
      ds.find? (fun d => d.start.line < line && (List.range (line - d.start.line)).all (fun k => rowCut (d.start.line + k)))
    | return scr
  let msg := (d.message.splitOn "\n").head!.trimAscii.toString
  if msg.isEmpty then return scr
  let st := s.theme.lens d.severity
  let st := if st.bg == .default then { st with bg } else st
  return scr.putStr y lx (ellipsize msg (right - lx)) st (right - lx)

/-- One editor row `r` (0-based inside the text area): line number and marker in the gutter,
then the visible slice of the line, styled as a layered pass (`docs/plan2/editor.md` §1, later
layers win):

1. base (`theme.editor`), 2. current line bg, 3. lexer kind (`theme.token`), 4. semantic
overlay (already merged into the frame spans by `State.prepareFrame`), 5. trailing whitespace
bg (not on the cursor line), 6. selection bg, 7. find matches (`State.findMatches?`, P4),
8. matching bracket pair (bold + bg), 9. pending abbreviation underline (`State.pendingAbbrev?`,
P2b), 10. diagnostics: underline, and error/warning set the fg to the `std` severity colour
(info keeps a token fg). Without frame data (no `prepareFrame` since the last edit) layers 3-4
are skipped. -/
private def drawEditorLine (scr : Screen) (s : State) (l : Layout) (r line : Nat) : Screen := Id.run do
  if line ≥ s.buf.lineCount then return scr
  let th := s.theme
  let y := l.text.y + r
  let gx := l.gutter.x
  let mut scr := scr
  let cur := s.buf.cur
  let numStyle : Style := if line == cur.line then th.gutterCurrent else th.gutter
  -- F1b (QA5-14): the number cells follow the gutter's width (`Layout.gutterWidthFor`)
  let numW := l.gutter.w - min l.gutter.w 2
  scr := scr.putStr y gx (padLeft (toString (line + 1)) numW) numStyle numW
  -- WP3-U8: the declaration mark in the leading cell(s) (`✓✓` only when two cells are blank)
  -- round 5 V6: with pixel chrome the mark is a codicon (`PxGutter.declOps`) over the blank cells
  if let some (g, k) := Chrome.declMark s line then
    let free := numW - min numW (toString (line + 1)).length
    let g := if g.length > free then "✓" else g
    let pxDecl := s.pxGeom.isSome && l.gutter == (layout s).gutter && s.uiMetrics.icons
    if free ≥ 1 && !pxDecl then scr := scr.putStr y gx g (Chrome.markStyle th k) free
  let diags := s.diagsOnLine line
  -- F-3 (QA6-305): the code-action mark on the cursor line wins over an info marker (`I`, e.g.
  -- `Try this:`); errors and warnings keep the cell
  let bulb := s.lightbulbLine? == some line
  let strong := diags.any (·.severity != .info)
  -- round 5 V5 (VIS-053): with pixel chrome the severity and the lightbulb are codicons drawn by
  -- `PxGutter` over the blank cell (the sample of the theme editor, its own layout, keeps letters)
  let pxMarks := s.pxGeom.isSome && l.gutter == (layout s).gutter
  if h : 0 < diags.size ∧ (strong || !bulb) then
    let d := diags[0]
    scr := scr.set y (gx + numW + 1)
      { ch := if pxMarks then ' ' else severityMarker d.severity, style := { fg := (th.diag d.severity).fg, bold := true } }
  else if bulb && !strong then
    scr := scr.set y (gx + numW + 1) { ch := if pxMarks then ' ' else if s.isGui then '✦' else '*', style := { th.accent with bold := true } }
  else if s.cur.progressLine.any (· ≤ line) then
    -- WP3-U4: the elaboration progress bar, from the engine's line down (the leading cell
    -- stays U8's declaration mark)
    scr := scr.set y (gx + numW + 1) { ch := '▎', style := th.progress }
  else if let some g := s.cur.gitHunks.bind (Git.gutterMark · line s.buf.lineCount) then
    scr := scr.set y (gx + numW + 1) { ch := g.glyph, style := g.style th }  -- WP3-U6: after diag / progress
  let w := l.text.w
  let lineText := s.buf.getLine line
  let right := l.text.x + w
  -- math preview: the line through its display map (the identity without math)
  let m := s.lineMap line
  -- layer 2: the cursor line's background (default in the terminal theme: nothing changes)
  let onCur := line == cur.line && th.currentLineBg != .default
  let base : Style := if onCur then { th.editor with bg := th.currentLineBg } else th.editor
  if onCur then
    scr := scr.fill y l.text.x w { ch := ' ', style := base }
  -- layers 3-4: lexer spans with the semantic overlay (frame data from `prepareFrame`)
  let spans : Array Ideil.Lang.Lex.Span := (s.cur.hl.spansFor? line).getD #[]
  let mut si := 0
  -- layer 5: trailing whitespace from column `trail` (not on the cursor line)
  let len := lineText.length
  let trail := if line == cur.line then len + 1
    else len - (lineText.toList.reverse.takeWhile fun c => c == ' ' || c == '\t').length
  -- layer 6: selected columns of this line: [selFrom, selTo); a selected line break shows as
  -- one cell
  let (selFrom, selTo) : Nat × Nat := match s.selection? with
    | some (a, b) =>
      if line < a.line || line > b.line then (0, 0) else
      let from_ := if line == a.line then a.col else 0
      let to_ := if line == b.line then b.col else lineText.length + 1
      (from_, to_)
    | none => (0, 0)
  let selBg := th.selection.bg
  -- layer 7: find matches touching this line
  let finds := match s.findMatches? with
    | some ms => ms.filter fun (ab : Pos × Pos) => ab.1.line ≤ line && line ≤ ab.2.line
    | none => #[]
  let findCur := s.findCurrent?
  -- layer 8: bracket pair cells on this line
  let brackets : Array Nat := match s.cur.hl.bracket? with
    | some (a, b) =>
      (if a.line == line then #[a.col] else #[]) ++ (if b.line == line then #[b.col] else #[])
    | none => #[]
  -- layer 9: pending abbreviation
  let abbrev? := s.pendingAbbrev?.bind fun (p, n) =>
    if p.line == line then some (p.col, p.col + n) else none
  -- round 6 M2: formulas KaTeX failed on show their source, squiggled while the caret is outside
  let mathBad : Array (Nat × Nat) := if !s.mathBitmaps || !s.mathActive then #[] else
    (s.cur.math.on line).filterMap fun sp =>
      if sp.singleLine && (s.mathError? sp).isSome && !(sp.line == cur.line && sp.start ≤ cur.col && cur.col ≤ sp.stop)
      then some (sp.start, sp.stop) else none
  let mut col := s.scrollCol
  let mut x := l.text.x
  for seg in m.segs do
    if x ≥ right then break
    match seg with
    | .conceal sp cells =>
      -- math preview: the formula's cells (the approximation until round 6 M2's bitmap is drawn:
      -- blank cells under it)
      let n := min cells (right - x)
      match (if n == 0 then none else s.mathReadyKey? sp) with
      | some key =>
        scr := scr.fill y x n { ch := ' ', style := base }
        -- the bitmap is narrower than its cells: the slack goes next to a blank neighbour, so
        -- `$\mathbb{R}$.` reads `ℝ.` (QA9-115): flush right (5) before text after a blank,
        -- flush left (9) after text before a blank, else centred (1)
        let blank (c? : Option Char) : Bool := c?.all fun c => c == ' ' || c == '\t'
        let prevB := sp.start == 0 || blank m.chars[sp.start - 1]?
        let nextB := blank m.chars[sp.stop]?
        let place := if prevB && !nextB then 5 else if !prevB && nextB then 9 else 1
        let d : ImageDraw := { src := .mem key, x, y, w := n, h := 1, place,
                               clip := some (l.text.x, l.text.y, l.text.w, l.text.h) }
        scr := { scr with images := scr.images.push d }
      | none => scr := drawMathCells scr y x n sp.tex base
      x := x + cells
      col := sp.stop
    | .text a b =>
      col := a
      for i in [a:b] do
        let ch := m.chars[i]!
        if x ≥ right then break
        let mut style : Style := base
        -- 3-4: token colour
        while h : si < spans.size do
          if spans[si].stop ≤ col then si := si + 1 else break
        if h : si < spans.size then
          let sp := spans[si]
          if sp.start ≤ col then
            let t := th.token sp.kind
            style := { style with fg := if t.fg == .default then style.fg else t.fg,
                                  bold := style.bold || t.bold, italic := style.italic || t.italic }
        -- 5
        if col ≥ trail then style := { style with bg := th.trailingWsBg }
        -- 6
        if selFrom ≤ col && col < selTo then
          style := { style with bg := selBg, reverse := th.selection.reverse }
        -- 7
        if finds.any (fun (a, b) => inRange a b line col) then
          style := match findCur with
            | some (a, b) =>
              if inRange a b line col then { style with bg := th.findCurrentBg }
              else { style with bg := th.findMatchBg }
            | none => { style with bg := th.findMatchBg }
        -- 8
        if brackets.contains col then style := { style with bold := true, bg := th.bracketMatchBg }
        -- 9
        if let some (a, b) := abbrev? then
          if a ≤ col && col < b then style := { style with underline := true, fg := th.abbrevFg }
        -- round 6 M2: a formula KaTeX failed on: an error's squiggle
        if mathBad.any fun (a, b) => a ≤ col && col < b then
          style := { style with fg := (th.diag .error).fg, underline := true }
        -- 10: diagnostics last, most severe first (the first covering one wins); error and
        -- warning keep today's `std` fg, info keeps a token colour
        for d in diags do
          if d.covers line col then
            let ds := th.diag d.severity
            let fg := match d.severity with
              | .info => if style.fg == base.fg then ds.fg else style.fg
              | _ => ds.fg
            style := { style with fg, underline := ds.underline || style.underline }
            break
        let ch := if ch.toNat < 0x20 || ch.toNat == 0x7f then ' ' else ch
        -- x advances by the cell width (WP2-D): a wide glyph and its continuation share the
        -- style (so an underline covers both), a zero-width mark is dropped, a wide glyph
        -- that does not fit before the right edge shows as a space
        let cw := charWidth ch
        if cw == 2 then
          if x + 2 > right then
            scr := scr.set y x { ch := ' ', style }
          else
            scr := scr.set y x { ch, style }
            scr := scr.set y (x + 1) { ch := ' ', style, cont := true }
        else if cw == 1 then
          scr := scr.set y x { ch, style }
        col := col + 1
        x := x + cw
  -- the selected line break after the text
  if selFrom ≤ col && col < selTo && x < right then
    scr := scr.set y x { ch := ' ', style := { base with bg := selBg, reverse := th.selection.reverse } }
  -- F1b (QA4-03): `»` in the last column of a line cut on the right, `«` in the first when the
  -- view is scrolled right past the start of a non-empty line
  let mark : Style := { th.dim with bg := base.bg }
  -- WP3-U8: indent guides in the leading blanks (never over a selected or diagnostic cell)
  -- round 5 V4: with pixel chrome VS Code's guides: a 1 point line at the left edge of every indent
  -- level (columns 0, 2, 4 … inside the indentation), decorations in points
  if s.prefs.chrome.indentGuides && s.pxGeom.isSome && s.mode != .help then
    let ind := Chrome.indentOf s.buf line
    let mut c := 0
    while c < ind do
      if c ≥ s.scrollCol then
        let gx := l.text.x + (c - s.scrollCol)
        if gx ≥ right then break
        scr := { scr with decos := scr.decos.push (.vline gx y 1 .left th.indentGuide.fg) }
      c := c + 2
  else if s.prefs.chrome.indentGuides then
    for c in Chrome.indentGuideCols s.buf line do
      if c < s.scrollCol then continue
      let gx := l.text.x + (c - s.scrollCol)
      if gx ≥ right then break
      if selFrom ≤ c && c < selTo then continue
      if diags.any (·.covers line c) then continue
      let cell := scr.get y gx
      if cell.ch != ' ' then continue
      scr := scr.set y gx { ch := '│', style := { cell.style with fg := th.indentGuide.fg } }
  -- WP3-U4: the error lens after the text (never on a `»` row)
  scr := drawLens scr s line y x right base.bg (w > 1 && m.cells > w) w
  if w > 1 && m.cells > w then
    scr := scr.set y (right - 1) { ch := '»', style := mark }
  if w > 1 && s.scrollCol > 0 && len > 0 then
    scr := scr.set y l.text.x { ch := '«', style := mark }
  return scr

/-- One editor row `r` showing buffer line `scrollLine + r` (the theme editor's sample). -/
private def drawEditorRow (scr : Screen) (s : State) (l : Layout) (r : Nat) : Screen :=
  drawEditorLine scr s l r (s.scrollLine + r)

/-- Math preview: block row `k` (from 1) below buffer line `line` on screen row `r`: the `k`-th
display formula ending on the line, indented two cells past the line's leading blanks. -/
private def drawMathBlockRow (scr : Screen) (s : State) (l : Layout) (r line k : Nat) : Screen :=
  match s.mathBlockAt? line k with
  | none => scr
  | some (sp, sub) =>
    let lead := ((s.buf.getLine sp.line).toList.takeWhile (· == ' ')).length + 2
    if lead < s.scrollCol then scr else
    let x := l.text.x + (lead - s.scrollCol)
    let right := l.text.x + l.text.w
    if x ≥ right || sub > 0 then scr else
    -- round 6 M2: the bitmap over the block's rows (clipped to the text area), or KaTeX's message
    match s.mathReadyKey? sp, s.mathError? sp with
    | some key, _ =>
      let d : ImageDraw := { src := .mem key, x, y := l.text.y + r, w := right - x, h := s.mathBlockRows sp,
                             place := 2, clip := some (l.text.x, l.text.y, l.text.w, l.text.h) }
      { scr with images := scr.images.push d }
    | none, some e =>
      scr.putStr (l.text.y + r) x (State.mathErrorText e) { s.theme.dim with fg := (s.theme.diag .error).fg } (right - x)
    | none, none =>
      let n := listWidth (Ideil.Lang.TexUnicode.approx sp.tex).toList
      drawMathCells scr (l.text.y + r) x (min n (right - x)) sp.tex s.theme.editor

/-- Tab bar (shown from 2 open documents, WP2-C): one label per document (` name* ` when
dirty, `EditorDoc.tabLabel`), the active one in `tabActive`. -/
def drawTabBar (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.tabBar
  if r.isEmpty then return scr
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := s.theme.tabBar }
  -- F1b (QA4-02): labels cut to 24 cells, the bar scrolled so the active tab shows, `‹` / `›`
  -- when tabs are hidden on that side (`State.tabBarItems`)
  let (left, more, items) := s.tabBarItems r.w
  let active := s.active
  for (i, dx, label) in items do
    let x := r.x + dx
    if x ≥ r.x + r.w then break
    let st := if i == active then s.theme.tabActive else s.theme.tabBar
    scr := scr.putStr r.y x label st (r.x + r.w - x)
  let mark : Style := { s.theme.tabBar with bold := true }
  if left then scr := scr.set r.y r.x { ch := '‹', style := mark }
  if more && r.w > 0 then scr := scr.set r.y (r.x + r.w - 1) { ch := '›', style := mark }
  return scr


/-- WP3-U8: the breadcrumbs row: `dir › dir › File.lean › Ns › decl` in `breadcrumbFg`, the
file and the symbols in the editor's colour (the file bold). -/
def drawBreadcrumbs (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.breadcrumbs
  if r.isEmpty then return scr
  let th := s.theme
  let base : Style := { th.breadcrumbFg with bg := th.editor.bg }
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := base }
  let (t, parts) := Chrome.breadcrumbLayout s
  scr := scr.putStr r.y r.x (ellipsize t r.w) base r.w
  for (a, b, c) in parts do
    match c with
    | .dir _ => pure ()
    | _ =>
      for x in [a:b] do
        if x < r.w then
          scr := scr.modifyStyle r.y (r.x + x) fun st => { st with fg := th.editor.fg, bold := c == .file }
  return scr

/-- WP3-U7: one half of a diff row: `text` from `scrollCol` in `[x0, x0 + w)` on `bg`. -/
private def drawDiffHalf (scr : Screen) (s : State) (y x0 w : Nat) (text : Option String)
    (bg : Option Color) : Screen := Id.run do
  let base : Style := match bg with
    | some b => { s.theme.editor with bg := b }
    | none => s.theme.editor
  let mut scr := scr
  if bg.isSome then scr := scr.fill y x0 w { ch := ' ', style := base }
  let some t := text | return scr
  let right := x0 + w
  let mut x := x0
  for ch in t.toList.drop s.scrollCol do
    let ch := if ch.toNat < 0x20 || ch.toNat == 0x7f then ' ' else ch
    let cw := charWidth ch
    if x + cw > right then break
    if cw == 2 then
      scr := scr.set y x { ch, style := base }
      scr := scr.set y (x + 1) { ch := ' ', style := base, cont := true }
    else if cw == 1 then scr := scr.set y x { ch, style := base }
    x := x + cw
  if w > 1 && listWidth (t.toList.drop s.scrollCol) > w then
    scr := scr.set y (right - 1) { ch := '»', style := { s.theme.dim with bg := base.bg } }
  return scr

/-- WP3-U7: row `r` of a diff tab: the text area splits at `w / 2` into the left line (on
`diffRemovedBg` for removed / changed rows), a `│`, and the right line (on `diffAddedBg` for
added / changed rows); the gutter shows the right-hand line number and a dim `-` / `+` / `~`. -/
def drawDiffRow (scr : Screen) (s : State) (l : Layout) (d : DiffData) (r : Nat) : Screen := Id.run do
  let i := s.scrollLine + r
  let some row := d.rows[i]? | return scr
  let th := s.theme
  let y := l.text.y + r
  let gx := l.gutter.x
  let numW := l.gutter.w - min l.gutter.w 2
  let numStyle : Style := if i == s.buf.cur.line then th.gutterCurrent else th.gutter
  let num := match row.right with | some j => toString (j + 1) | none => ""
  let mut scr := scr.putStr y gx (padLeft num numW) numStyle numW
  let mark := match row.kind with
    | .removed => '-' | .added => '+' | .changed => '~' | .equal => ' '
  scr := scr.set y (gx + numW + 1) { ch := mark, style := th.dim }
  let w := l.text.w
  if w < 3 then return scr
  let lw := w / 2
  let rw := w - lw - 1
  let lbg := if row.kind == .removed || row.kind == .changed then some th.diffRemovedBg else none
  let rbg := if row.kind == .added || row.kind == .changed then some th.diffAddedBg else none
  scr := drawDiffHalf scr s y l.text.x lw (row.left.map fun j => d.left.getD j "") lbg
  scr := scr.set y (l.text.x + lw) { ch := '│', style := th.dim }
  scr := drawDiffHalf scr s y (l.text.x + lw + 1) rw (row.right.map fun j => d.right.getD j "") rbg
  return scr

/-- Round 4 C3: an image tab. The gutter is blank; the toolbar `[Fit] [1:1] [+] [−]` and the
`fit`/`150%` indicator on the first row, `a.png 2×3 PNG 75 B` on the last; the rows between are
the editor background, which the GUI covers with the texture (`images`), and the terminal shows
a centred `[image 2×3 PNG]` box there. -/
def drawImage (scr : Screen) (s : State) (l : Layout) (info : ImageInfo) : Screen := Id.run do
  let th := s.theme
  let a := RunImage.area l
  if a.w == 0 || a.h == 0 then return scr
  let bg : Style := th.editor
  let mut scr := scr
  for r in [0:a.h] do scr := scr.fill (a.y + r) a.x a.w { ch := ' ', style := bg }
  let x0 := l.text.x
  let w := l.text.w
  for (bx, label, _) in RunImage.buttons do
    if bx + label.length ≤ w then
      scr := scr.putStr a.y (x0 + bx) label { th.accent with bg := th.editor.bg, bold := true }
  let ind := Image.scaleText s.cur.img.scalePct
  if RunImage.indicatorCol + ind.length ≤ w then
    scr := scr.putStr a.y (x0 + RunImage.indicatorCol) ind { th.dim with bg := th.editor.bg }
  if a.h ≥ 2 then
    scr := scr.putStr (a.y + a.h - 1) x0 (State.imageMessage s.doc.path info) { th.dim with bg := th.editor.bg } w
  let r := RunImage.imageRect l
  if s.isGui || r.isEmpty then return scr
  let label := s!"[image {info.dimText}]"
  let bw := label.length + 4
  if bw > r.w || r.h < 3 then
    return scr.putStr (r.y + r.h / 2) r.x label { th.dim with bg := th.editor.bg } r.w
  let bx := r.x + (r.w - bw) / 2
  let by_ := r.y + (r.h - 3) / 2
  let line (l m r : String) : String := l ++ String.ofList (List.replicate (bw - 2) m.front) ++ r
  let st : Style := { th.dim with bg := th.editor.bg }
  scr := scr.putStr by_ bx (line "┌" "─" "┐") st
  scr := scr.putStr (by_ + 1) bx s!"│ {label} │" st
  scr := scr.putStr (by_ + 2) bx (line "└" "─" "┘") st
  return scr

/-- Round 4 C3: the GUI's texture over an image tab's picture rows (`RunImage.imageRect`);
nothing in the terminal, nor while an overlay or the key reference covers the editor. -/
def images (s : State) (l : Layout) : Array ImageDraw :=
  if !s.isGui || l.tooSmall || s.overlay.isSome || s.mode != .normal then #[] else
  let r := RunImage.imageRect l
  if !s.cur.kind.isImage || r.isEmpty then #[] else
  #[{ src := .file s.doc.path.toString, x := r.x, y := r.y, w := r.w, h := r.h, scalePct := s.cur.img.scalePct }]

/-- Round 4 C4: the other editor group's image tab. -/
def splitImages (s : State) (l : Layout) : Array ImageDraw :=
  if l.splitBorder.isEmpty then #[] else let s2 := s.inactiveLook; images s2 (layout s2)

/-- Round 4 C2: a Markdown preview tab. The gutter is blank; the toolbar `Preview: a.md  [Edit
source] [Open to the side]` on the first row; below it the rendered rows
(`Infoview.layoutLines md.rows`) from `scrollLine`, the cursor row in the selection colour while
the editor has the focus. -/
def drawMarkdown (scr : Screen) (s : State) (l : Layout) (src : System.FilePath) : Screen := Id.run do
  let th := s.theme
  let a := RunMarkdown.area l
  if a.w == 0 || a.h == 0 then return scr
  let mut scr := scr
  for r in [0:a.h] do scr := scr.fill (a.y + r) a.x a.w { ch := ' ', style := th.editor }
  let x0 := l.text.x
  let w := l.text.w
  scr := scr.putStr a.y x0 (RunMarkdown.displayName src) { th.dim with bg := th.editor.bg } w
  for (bx, label, _) in RunMarkdown.buttons src do
    if bx + label.length ≤ w then
      scr := scr.putStr a.y (x0 + bx) label { th.accent with bg := th.editor.bg, bold := true }
  let b := Infoview.layoutLines s.cur.md.rows w
  for r in [0:a.h - 1] do
    let i := s.scrollLine + r
    let some row := b.rows[i]? | break
    -- round 6 M2: the formulas' bitmaps over their no-break spaces (`Markdown.LB.math`)
    for (c0, c1, ref) in b.spans.getD i #[] do
      if let some key := ref.name? then
        if (ref.kind == "math" || ref.kind == "mathBlock") && c0 < w then
          let inl := ref.kind == "math"
          let d : ImageDraw := { src := .mem key, x := x0 + c0, y := a.y + 1 + r, w := min c1 w - c0,
                                 h := if inl then 1 else max ref.line 1, place := if inl then 1 else 2,
                                 clip := some (x0, a.y + 1, w, a.h - 1) }
          scr := { scr with images := scr.images.push d }
    let cur := s.focus == .editor && i == s.buf.cur.line
    for x in [0:min row.size w] do
      let c := row[x]!
      let st := c.style
      let st := { st with fg := if st.fg == .default then th.editor.fg else st.fg
                          bg := if st.bg == .default then th.editor.bg else st.bg }
      let st := if !cur then st else if th.selection.reverse then { st with reverse := true }
        else { st with bg := th.selection.bg }
      scr := scr.set (a.y + 1 + r) (x0 + x) { c with style := st }
  return scr

/-- The editor: gutter and text rows. -/
def drawEditor (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  if s.cur.kind == .themeEditor then return ThemeEditor.draw scr s l drawEditorRow  -- WP3-U10b
  if s.cur.kind == .welcome then return Welcome.draw scr s l  -- WP4-W1
  if let some info := s.cur.kind.image? then return drawImage scr s l info  -- round 4 C3
  if let some src := s.cur.kind.markdownSrc? then return drawMarkdown scr s l src  -- round 4 C2
  if s.cur.kind.isWeb then return RunWebTab.draw scr s l  -- round 5 B8: toolbar + the native page
  let mut scr := scr
  -- math preview: rows through `viewRows` (one row per line without display math)
  let rows := s.viewRows l.text.h
  for r in [0:l.text.h] do
    scr := match s.cur.kind with  -- WP3-U7: a diff tab draws side by side
      | .diff d => drawDiffRow scr s l d r
      | _ => match rows.rowAt r with
        | some (line, 0) => drawEditorLine scr s l r line
        | some (line, k) => drawMathBlockRow scr s l r line k
        | none => scr
  return scr

/-- WP3-U1: the pane border cells: `│` in the terminal, blank in the GUI (where
`decorations` draws the line in points). -/
def borderGlyph (s : State) : Char := if s.isGui then ' ' else '│'

/-- Infoview (WP2-P5): a `│` border column, then `Infoview.render` at the pane's text width:
the title row on top, the body rows from the scroll position. -/
def drawInfoview (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let rc := l.infoview
  if rc.isEmpty then return scr
  let left := rc.x
  let w := rc.w - 1
  let mut scr := scr
  for r in [0:rc.h] do
    scr := scr.set (rc.y + r) left { ch := borderGlyph s, style := s.theme.border }
  let st := s.infoState
  let rows := Infoview.render st s.theme w
  let put (scr : Screen) (y : Nat) (row : Array Cell) : Screen := Id.run do
    let mut scr := scr
    for x in [0:row.size] do
      scr := scr.set y (left + 1 + x) row[x]!
    return scr
  if let some row := rows[0]? then scr := put scr rc.y row
  let first := 1 + min st.scroll (st.maxScroll w (rc.h - 1))
  for i in [0:rc.h - 1] do
    if let some row := rows[first + i]? then
      scr := put scr (rc.y + 1 + i) row
  return scr

/-- The sidebar: the file tree (P6, `FileTree.draw`) with a `│` border on its right. Dirty
open files get a `●`, the active one is bold, the selection shows while the pane is focused. -/
def drawSidebar (scr : Screen) (s : State) (l : Layout) : Screen :=
  if l.sidebar.isEmpty then scr else
  let abs := fun (p : System.FilePath) => FileTree.absOf s.tree.cwd p
  let dirty := s.allDocs.filterMap fun d => if d.doc.dirty then some (abs d.doc.path) else none  -- round 4 C4
  -- WP3-U8: the tree keeps `h - outlineRows` rows, the OUTLINE section the rest
  let orc := Chrome.outlineRect s l
  let scr := FileTree.draw scr s.tree s.theme { l.sidebar with h := l.sidebar.h - orc.h } dirty
    (some (abs s.doc.path)) (s.focus == .sidebar)
    (borderGlyph s) (fun p => (s.git.markOf p).map fun m => (m.glyph, m.style s.theme))  -- WP3-U6
    (s.git.dirs.contains ·)
  -- F-1 (W1 open issue, mouse parity): no folder open: an `[Open Folder…]` button on the first row
  let scr := if !s.tree.root.toString.isEmpty || l.sidebar.h ≤ orc.h then scr else
    scr.putStr l.sidebar.y l.sidebar.x (" " ++ FileTree.openFolderButton)
      { s.theme.accent with bg := s.theme.sidebarBg } (l.sidebar.w - 1)
  drawOutline scr s orc
where
  /-- WP3-U8: `▾ OUTLINE` and one row per symbol (kind glyph + name), the current one in
  `accent`. -/
  drawOutline (scr : Screen) (s : State) (rc : Rect) : Screen := Id.run do
    if rc.isEmpty then return scr
    let th := s.theme
    let bg : Style := { bg := th.sidebarBg }
    let inner := rc.w - 1
    let mut scr := scr
    for r in [0:rc.h] do
      scr := scr.fill (rc.y + r) rc.x inner { ch := ' ', style := bg }
      scr := scr.set (rc.y + r) (rc.x + rc.w - 1) { ch := borderGlyph s, style := { th.border with bg := th.sidebarBg } }
    let head := (if s.outlineOpen then " ▾ " else " ▸ ") ++ "OUTLINE"
    scr := scr.putStr rc.y rc.x head { bg with bold := true } inner
    if !s.outlineOpen then return scr
    let body := rc.h - 1
    let ss := s.cur.symbols
    if ss.isEmpty then
      -- F-2 (QA6-218), WP5-O1: without an engine request (read-only tab, `engine: off`) the
      -- outline is the computed one (syntactic for Lean): "unavailable" only before it ran; the
      -- external engine answers like the others
      -- F-12 (QA8-102): the wording is `State.outlineEmptyText` (nothing on a non-text tab)
      let some msg := s.outlineEmptyText | return scr
      if body > 0 then scr := scr.putStr (rc.y + 1) rc.x msg { th.dim with bg := th.sidebarBg } inner
      return scr
    let cur := Chrome.currentSymbol? s
    let sc := Chrome.outlineScroll s body
    for i in [0:body] do
      let k := sc + i
      if h : k < ss.size then
        let st : Style := if cur == some k then { th.accent with bg := th.sidebarBg, bold := true } else bg
        scr := scr.putStr (rc.y + 1 + i) rc.x (ellipsize ("   " ++ Chrome.symbolRow ss[k]) inner) st inner
    return scr

/-- Round 4 M2: the panel header's ` [+]` / ` [⟳]` (`Panel.headerButtonCells`), in accent, right
before ` ⤢ ×` (with the chrome's panel buttons). -/
def drawPanelHeaderButtons (scr : Screen) (s : State) (l : Layout) : Screen :=
  if !s.prefs.chrome.panelButtons || l.panel.isEmpty then scr else
  let (text, cells) := Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w
  match cells[0]? with
  | none => scr
  | some (x, _, _) =>
    let scr := scr.putStr l.panel.y (l.panel.x + x - 1) text { s.theme.accent with bg := s.theme.panelHeader.bg, bold := true } (text.length + 2)
    -- A3: the Search tab's toggles that are on, highlighted
    cells.foldl (fun scr (a, w, c) => if !Panel.searchToggleOn s.panel.search c then scr else
      let lab := ((Panel.headerButtons s.panel.tab).find? (·.cmd == c)).map (·.label) |>.getD ""
      scr.putStr l.panel.y (l.panel.x + a) s!"[{lab}]" { s.theme.panelSel with bold := true } w) scr

/-- The bottom panel in its rectangle: Build / Problems / References tabs (P4, `Panel.draw`). -/
def drawPanel (scr : Screen) (s : State) (l : Layout) : Screen :=
  if l.panel.isEmpty then scr else
  -- F-2 (QA7-205): the header's right-hand cells (` ⤢ ×`, ` [⟳]` / ` [+]`) are reserved
  let reserve := if !s.prefs.chrome.panelButtons || l.panel.w < 8 then 0
    else 4 + Ideil.Term.listWidth (Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w).1.toList
  let scr := Panel.draw scr s.panel s.build s.problems l.panel s.theme reserve
  let scr := if s.panel.tab == .terminal then Terminal.draw scr s.term l.panel s.theme else scr  -- WP3-T3
  let scr := if s.panel.tab == .scratch then s.scratch.draw scr l.panel s.theme (Panel.buttonRows .scratch) else scr  -- round 4 B6
  -- WP3-U8: ` ⤢ ×` on the right of the header
  let scr := if !s.prefs.chrome.panelButtons || l.panel.w < 8 then scr else
    scr.putStr l.panel.y (l.panel.x + l.panel.w - 4) " ⤢ ×" s.theme.panelHeader 4
  let scr := drawPanelHeaderButtons scr s l  -- round 4 M2: ` [+]` / ` [⟳]` before them
  -- round 5 V4: with pixel chrome the body is on `panel.background` (VS Code's #191A1B), not the
  -- editor's: the default-background cells of the body take it
  let scr := if s.pxGeom.isNone then scr else Id.run do
    let pbg := s.theme.panelHeader.bg
    let mut scr := scr
    for r in [l.panel.y + 1:l.panel.y + l.panel.h] do
      for c in [l.panel.x:l.panel.x + l.panel.w] do
        let cell := scr.get r c
        if cell.style.bg == .default then scr := scr.set r c { cell with style := { cell.style with bg := pbg } }
    return scr
  -- WP3-U1: the sidebar's border column ends in `┴` on the header row (terminal only)
  if s.isGui || l.sidebar.isEmpty then scr else
  scr.set l.panel.y (l.sidebar.x + l.sidebar.w - 1) { ch := '┴', style := s.theme.border }

/-- P4: the find bar above the message line, and its cursor when it has the focus. -/
def drawFind (scr : Screen) (s : State) (l : Layout) : Screen × Option (Nat × Nat) :=
  match s.find? with
  -- F1b (QA5-13): the GUI names its own replace key (F-A: Ctrl-Alt-F / Cmd-Alt-F)
  | some f => f.draw scr l.find s.theme
      (if s.isGui then ((KeyMap.guiKeysFor .findReplace)[0]?).getD "Ctrl-F" else "Ctrl-F")

  | none => (scr, none)

/-- The key reference box (status bar kept visible); M1: `KeyMap.helpRect`. -/
def helpRect (cols rows : Nat) (gui : Bool) : Rect := KeyMap.helpRect cols rows gui

/-- The key reference box: the title row stays, the body scrolls by `scroll` rows. F (QA6-111):
in the GUI the `+--+` cells are blank and `decorations` draws the rounded outline, as for the
palette. -/
private def drawHelp (scr : Screen) (th : Theme) (cols rows scroll : Nat) (gui : Bool) : Screen := Id.run do
  let helpLines := KeyMap.helpLines gui  -- F-1 (QA6-109)
  let ⟨left, top, w, h⟩ := helpRect cols rows gui
  let border : Style := th.helpBorder
  let body := helpLines.size - 1
  let shown := h - 3
  let scroll := min scroll (body - min body shown)
  let mut scr := scr
  for r in [0:h] do
    scr := scr.fill (top + r) left w Cell.blank
  let horiz := if gui then String.ofList (List.replicate w ' ') else
    "+" ++ String.ofList (List.replicate (w - 2) '-') ++ "+"
  let vert := if gui then ' ' else '|'
  scr := scr.putStr top left horiz border
  scr := scr.putStr (top + h - 1) left horiz border
  for i in [0:h - 2] do
    scr := scr.set (top + 1 + i) left { ch := vert, style := border }
    scr := scr.set (top + 1 + i) (left + w - 1) { ch := vert, style := border }
    let line := if i == 0 then helpLines.getD 0 "" else helpLines.getD (i + scroll) ""
    let st : Style := if i == 0 then { bold := true } else {}
    scr := scr.putStr (top + 1 + i) (left + 2) line st (w - 4 - (if i == 0 then 4 else 0))
  -- M1: the `[×]` close button at the right of the title row (`KeyMap.helpCloseCells`)
  let (cx, cw) := KeyMap.helpCloseCells ⟨left, top, w, h⟩
  scr := scr.putStr (top + 1) cx "[×]" { th.accent with bold := true } cw
  return scr

/-- Round 4 M1: the shared dialog (`Overlay.prompt`), centred (`Dialog.rect`); in the GUI the
frame cells are blank and `decorations` draws the rounded outline. -/
def drawDialog (scr : Screen) (s : State) (d : Dialog) : Screen :=
  d.draw scr (d.rect s.cols s.rows) s.theme s.isGui

/-- A popup anchored in the text (below the anchor when there is room, else above), clipped
to the text area. -/
def drawPopup (scr : Screen) (s : State) (p : Popup) : Screen := Id.run do
  let rc := s.popupRect p
  if rc.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  for i in [0:rc.h] do
    let st := if p.sel == some i then th.popupSel else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
    scr := scr.putStr (rc.y + i) rc.x (p.lines.getD i "") st rc.w
  return scr

-- P7 begin: hover box and completion popup (`Ideil/UI/Hover.lean`, `Ideil/UI/Completion.lean`)

-- M1: `cellOf`, `hoverRect` and `completionRect` live in `Ideil/UI/RunNav.lean` (the mouse needs them)

def drawHover (scr : Screen) (s : State) (l : Layout) (h : HoverState) : Screen := Id.run do
  let rc := hoverRect s l h
  if rc.isEmpty then return scr
  let th := s.theme
  -- round 4 C2: the docstring rows styled by `Markdown.render` (code spans, bold, links) where
  -- a rich row has the same text as the plain one (else, e.g. the `…` row, the plain row)
  let w := rc.w - min rc.w 2
  let rich := if h.doc.isEmpty then {} else Infoview.layoutLines (Markdown.render h.doc w th) w
  let richText := Infoview.rowStrings rich.rows
  let mut scr := scr
  let vis := h.visible  -- M1: the wheel's window into `all`
  let textRows := rc.h - (if h.hasLink then min rc.h 1 else 0)
  for i in [0:textRows] do
    let k := i + h.scroll  -- M1: the row's index in `all` (the signature rows are its first ones)
    let st : Style := if k < h.sigRows then { th.popup with bold := true } else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := th.popup }
    let plain := vis.getD i ""
    match (if k < h.sigRows then none else (rich.rows[k - h.sigRows]?).filter fun _ =>
        richText[k - h.sigRows]? == some plain) with
    | some row =>
      for x in [0:min row.size (rc.w - min rc.w 1)] do
        let c := row[x]!
        let cs := c.style
        scr := scr.set (rc.y + i) (rc.x + 1 + x) { c with style := { cs with
          fg := if cs.fg == .default then th.popup.fg else cs.fg
          bg := if cs.bg == .default then th.popup.bg else cs.bg } }
    | none => scr := scr.putStr (rc.y + i) (rc.x + 1) plain st (rc.w - 1)
  -- M1: the `Go to Definition` link row (a hand in the GUI; a click runs it)
  if h.hasLink && textRows < rc.h then
    scr := scr.fill (rc.y + textRows) rc.x rc.w { ch := ' ', style := th.popup }
    scr := scr.putStr (rc.y + textRows) (rc.x + 1) HoverState.linkText { th.accent with bg := th.popup.bg, underline := true } (rc.w - 1)
  return scr

def drawCompletion (scr : Screen) (s : State) (l : Layout) (c : CompletionState) : Screen := Id.run do
  let rc := completionRect s l c
  if rc.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  let texts := c.rowTexts rc.w
  for i in [0:rc.h] do
    let isSel := c.scroll + i == c.sel
    let st := if isSel then th.popupSel else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
    let (t, n) := texts.getD i ("", 0)
    let label := String.ofList (t.toList.take n)
    let rest := String.ofList (t.toList.drop n)
    scr := scr.putStr (rc.y + i) (rc.x + 1) label st (rc.w - 1)
    let dst : Style := if isSel then st else { th.popup with fg := th.dim.fg }
    scr := scr.putStr (rc.y + i) (rc.x + 1 + n) rest dst (rc.w - 1 - min (rc.w - 1) n)
  return scr

-- WP3-U2 begin: the context menu (`Ideil/UI/ContextMenu.lean`, `Ideil/UI/RunMenu.lean`)

/-- The context menu's box, clipped to the screen. -/
def contextMenuRect (s : State) (m : ContextMenu) : Rect :=
  let r := m.rect
  if r.x ≥ s.cols || r.y ≥ s.rows then {} else
  ⟨r.x, r.y, min r.w (s.cols - r.x), min (min r.h m.items.size) (s.rows - r.y)⟩

/-- The completion popup's style: `popup` rows, the selected one in `popupSel`, the title on
the left, the key dim on the right. -/
partial def drawContextMenu (scr : Screen) (s : State) (m : ContextMenu) : Screen := Id.run do
  -- round 4 M3: a submenu's parent level first (its row selected), then the submenu over it
  let scr := match m.toParent? with
    | some p => drawContextMenu scr s p
    | none => scr
  let rc := contextMenuRect s m
  if rc.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  -- F-3 (QA7-302): a menu taller than its box scrolls: its first and last row are the `▲` / `▼`
  -- indicators (dim when nothing is that way), the rows between show `scroll` onwards
  let ov := m.overflow
  for i in [0:rc.h] do
    if ov && (i == 0 || i + 1 == rc.h) then
      let down := i != 0
      let on := if down then m.canScrollDown else m.canScrollUp
      let st : Style := if on then th.popup else { th.popup with fg := th.dim.fg }
      scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
      let t := if down then s!"▼ {m.items.size - m.scroll - m.bodyRows} more" else s!"▲ {m.scroll} more"
      let t := if on then t else (if down then "▼" else "▲")
      scr := scr.putStr (rc.y + i) (rc.x + 1) t st (rc.w - min rc.w 1)
      continue
    let k := if ov then m.scroll + i - 1 else i
    let it := m.items.getD k default
    let st := if k == m.sel then th.popupSel else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
    scr := scr.putStr (rc.y + i) (rc.x + 1) it.title st (rc.w - min rc.w 1)
    let kw := listWidth it.keys.toList
    if kw > 0 && kw + 2 ≤ rc.w then
      let dst : Style := if k == m.sel then st else { th.popup with fg := th.dim.fg }
      scr := scr.putStr (rc.y + i) (rc.x + rc.w - 1 - kw) it.keys dst kw
  return scr

/-- GUI: the pane decorations with the parts under the menu box `r` cut out (a line over the menu
would cross its rows), then the menu's rounded outline. -/
def clipDecos (ds : Array Deco) (r : Rect) : Array Deco :=
  ds.foldl (init := #[]) fun out d =>
    match d with
    | .hline row col len e c t =>
      if row < r.y || row ≥ r.y + r.h || col + len ≤ r.x || col ≥ r.x + r.w then out.push d else
      let out := if col < r.x then out.push (.hline row col (r.x - col) e c t) else out
      if col + len > r.x + r.w then out.push (.hline row (r.x + r.w) (col + len - r.x - r.w) e c t) else out
    | .vline col row len e c t =>
      if col < r.x || col ≥ r.x + r.w || row + len ≤ r.y || row ≥ r.y + r.h then out.push d else
      let out := if row < r.y then out.push (.vline col row (r.y - row) e c t) else out
      if row + len > r.y + r.h then out.push (.vline col (r.y + r.h) (row + len - r.y - r.h) e c t) else out
    | .box x y w h .. | .boxFill x y w h .. =>
      if x + w ≤ r.x || x ≥ r.x + r.w || y + h ≤ r.y || y ≥ r.y + r.h then out.push d else out
-- WP3-U2 end

/-- The editor's popups, hover under completion. -/
def drawNavPopups (scr : Screen) (s : State) (l : Layout) : Screen :=
  if s.pxGeom.isSome then scr else  -- round 5 V5: `PxHover` draws them
  let scr := match s.hover? with | some h => drawHover scr s l h | none => scr
  match s.completion? with | some c => drawCompletion scr s l c | none => scr
-- P7 end

/-- Rows the message may take (the bottom one is the message line). -/
def maxMessageRows : Nat := 3

/-- Message-line text colour (`Theme.dark`'s; kept for callers). -/
def messageFg : Severity → Color := Theme.messageFgDefault

/-- Message line: a transient message, else the diagnostic at the cursor. A long message
wraps onto up to 3 rows, growing upwards over the editor but never over the cursor's row
(QA1-09). -/
def drawMessage (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let th := s.theme
  let cols := l.message.w
  let msgRow := l.message.y
  let mut scr := scr
  let msg? : Option (String × Style) :=
    if !s.message.isEmpty then
      let confirming := match s.mode with | .confirmQuit | .confirmClose _ => true | _ => false
      some (oneLine s.message, if confirming then th.confirm else {})
    else
      let cur := s.buf.cur
      let ds := s.diagsOnLine cur.line
      -- prefer the diagnostic under (or just before) the cursor, else the most
      -- severe one on the line
      let under (d : Diag) := d.covers cur.line cur.col || (cur.col > 0 && d.covers cur.line (cur.col - 1))
      (ds.find? under <|> ds[0]?).map fun (d : Diag) =>
        (s!"{severityName d.severity}: {oneLine d.message}", ({ fg := th.messageFg d.severity } : Style))
  -- nothing to say and no room for `| F1 help` in the status bar: a dim hint on the right of
  -- the message line, so help is discoverable at 80 columns (QA2-03)
  if msg?.isNone && s.mode == .normal && !(statusText s).endsWith "F1 help" && cols ≥ 20 then
    scr := scr.putStr msgRow (cols - 8) "F1 help" th.dim
  if let some (text, st) := msg? then
    let pieces := wrapLine cols text
    let curRow := s.buf.cur.line - s.scrollLine
    -- P4: with the find bar open the message keeps to its own row (the bar sits above it)
    -- F-1 (QA6-122): and the editor keeps at least as many rows as the message covers
    let n := if l.find.h > 0 then 1 else
      max 1 (min (min (min pieces.size maxMessageRows) (l.text.h - curRow)) ((l.text.h + 1) / 2))
    for i in [0:n] do
      let row := msgRow + 1 + i - n
      scr := scr.fill row 0 cols Cell.blank
      scr := scr.putStr row 0 (pieces.getD i "") st
  return scr

/-- Status bar. -/
def drawStatus (scr : Screen) (s : State) (l : Layout) : Screen :=
  let bar := s.theme.status
  (scr.fill l.status.y 0 l.status.w { ch := ' ', style := bar }).putStr l.status.y 0 (statusText s) bar

-- WP3-U9 begin: the command bar, the dragged border, the quick pick's box

/-- The command bar's centre box as the quick pick's anchor (`none`: the bar is off). -/
def barAnchor (l : Layout) : Option (Nat × Nat × Nat) := l.barAnchor?  -- WP4-P1: moved to `Layout`

/-- The quick pick's box: hung under the bar when it is shown, else centred. -/
def quickPickRect (s : State) (l : Layout) (q : QuickPickState) : Rect :=
  let (x, y, w, h) := match barAnchor l with
    | some a => q.anchoredRect a s.rows
    | none => q.rect s.cols s.rows
  ⟨x, y, w, h⟩

/-- The command bar: ` ◀ ▶` (dim when there is nothing to go back / forward to), the centre
box `file — workspace` in `commandBar`, the layout glyphs `▯ ▭ ▯` (sidebar, panel, infoview;
shown ones in `accent`). -/
def drawCommandBar (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.commandBar
  if r.isEmpty then return scr
  let th := s.theme
  let base : Style := if s.isGui then { bg := th.tabInactiveBg } else {}
  let on (b : Bool) : Style := if b then { th.accent with bg := base.bg } else { base with fg := th.dim.fg }
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := base }
  let (cb, cf, cs, cp, ci) := l.barCols
  let arrow (b : Bool) : Style := if b then base else { base with fg := th.dim.fg }
  scr := scr.set r.y cb { ch := '◀', style := arrow !s.nav.back.isEmpty }
  scr := scr.set r.y cf { ch := '▶', style := arrow !s.nav.fwd.isEmpty }
  let b := l.barBox
  -- round 4 M3: the `≡` button (the menu tree); in `accent` while its menu is open
  let menuOpen : Bool := match s.overlay with
    | some (.contextMenu m) => m.«from» == .commandBar && (m.parent?.isSome || m.items.any fun it => match it.action with | .submenu _ => true | _ => false)
    | _ => false
  if Layout.barMenuCol < b.x then scr := scr.set r.y Layout.barMenuCol { ch := '≡', style := if menuOpen then on true else base }
  if b.w ≥ 4 then
    scr := scr.fill b.y b.x b.w { ch := ' ', style := th.commandBar }
    let ws := s.tree.root.fileName.getD ""
    let t := if ws.isEmpty then s.cur.tabName else s!"{s.cur.tabName} — {ws}"
    let t := ellipsize t (b.w - 2)
    let tw := listWidth t.toList
    scr := scr.putStr b.y (b.x + (b.w - tw) / 2) t th.commandBar tw
  if cs > b.x + b.w then
    scr := scr.set r.y cs { ch := '▯', style := on !l.sidebar.isEmpty }
    scr := scr.set r.y cp { ch := '▭', style := on !l.panel.isEmpty }
    scr := scr.set r.y ci { ch := '▯', style := on !l.infoview.isEmpty }
  return scr

/-- Terminal: the border being dragged (its column, or the panel header row) in `borderActive`.
The GUI draws a thick accent line instead (`decorations`). -/
def drawDragHighlight (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  if s.isGui then return scr
  let st := s.theme.borderActive
  let mut scr := scr
  match s.drag with
  | some .sidebarBorder =>
    for i in [0:l.sidebar.h] do
      scr := scr.modifyStyle (l.sidebar.y + i) (l.sidebar.x + l.sidebar.w - 1) fun _ => st
  | some .infoBorder =>
    for i in [0:l.infoview.h] do
      scr := scr.modifyStyle (l.infoview.y + i) l.infoview.x fun _ => st
  | some .panelHeader =>
    for i in [0:l.panel.w] do
      scr := scr.modifyStyle l.panel.y (l.panel.x + i) fun c => { c with fg := st.fg }
  | some .splitBorder =>  -- round 4 C4
    for i in [0:l.splitBorder.h] do
      scr := scr.modifyStyle (l.splitBorder.y + i) l.splitBorder.x fun _ => st
  | some (.tab _) =>  -- round 4 C4: the drop target's tab bar
    if s.splitDropHover then
      let r := if l.tabBar2.isEmpty then l.tabBar else l.tabBar2
      for i in [0:r.w] do
        scr := scr.modifyStyle r.y (r.x + i) fun c => { c with fg := st.fg, bold := true }
  | _ => pure ()
  return scr

/-- Round 4 C4: the split editor's other group, drawn by the real functions on the swapped state
(`State.inactiveLook`: nothing looks focused), and the `│` border column between the groups
(blank in the GUI, where `decorations` draws the line). -/
def drawSplit (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  if l.splitBorder.isEmpty then return scr
  let s2 := s.inactiveLook
  let l2 := layout s2
  let mut scr := drawEditor (drawBreadcrumbs (drawTabBar scr s2 l2) s2 l2) s2 l2
  let b := l.splitBorder
  for i in [0:b.h] do
    scr := scr.set (b.y + i) b.x { ch := borderGlyph s, style := s.theme.border }
  return scr
-- WP3-U9 end

/-- WP3-U1: the tab bar `r`'s lines: its bottom line split around the active tab, which is lifted
(a box with rounded top corners and an accent line on top). Round 4 C4: factored out of
`decorations` so the split editor's other group gets its own. -/
def tabDecos (s : State) (r : Rect) : Array Deco := Id.run do
  let th := s.theme
  let mut out : Array Deco := #[]
  if !r.isEmpty then
    let (_, more, items) := s.tabBarItems r.w
    -- F-1 (QA6-119): the `›` marker's cell is outside the active tab's box
    let edge := r.x + r.w - (if more then 1 else 0)
    let act := (items.find? (·.1 == s.active)).map fun (_, dx, label) =>
      let x := r.x + dx
      (x, min (Ideil.Term.listWidth label.toList) (edge - min edge x))
    match act with
    | some (x, w) =>
      if x > r.x then out := out.push (.hline r.y r.x (x - r.x) .bottom th.borderLine)
      if x + w < r.x + r.w then out := out.push (.hline r.y (x + w) (r.x + r.w - x - w) .bottom th.borderLine)
      if w > 0 then
        out := out.push (.box x r.y w r.h th.borderLine th.radiusPx .top)
        out := out.push (.hline r.y x w .top th.tabUnderline)
    | none => out := out.push (.hline r.y r.x r.w .bottom th.borderLine)
  return out

/-- WP3-U1: the GUI's decorations for `l` (the terminal gets none): the sidebar's and the
infoview's border lines, the tab bar's bottom line split around the active tab, which is lifted
(a box with rounded top corners and an accent line on top), the panel's and the find bar's top
edges. None under the help box or a modal overlay (prompt, popup, quick pick); the hover box
and the completion popup stay inside the text area, which no line crosses. -/
def decorations (s : State) (l : Layout) : Array Deco := Id.run do
  -- the help box and the modal overlays are drawn in cells over the panes: no lines through them
  -- WP3-U2: the context menu is a box over the panes (their lines cut out under it)
  let menu? := match s.overlay with | some (.contextMenu m) => some m | _ => none
  -- WP3-U9: the quick pick is a box over the panes too (rounded outline, lines cut out under it)
  let pick? := match s.overlay with | some (.quickPick q) => some q | _ => none
  let dialog? := s.dialog?  -- M1: the dialog is a rounded box over the panes too
  -- F (QA6-111): the key reference keeps the pane lines (clipped under its rounded box)
  if !s.isGui || l.tooSmall || (s.overlay.isSome && menu?.isNone && pick?.isNone && dialog?.isNone) then return #[]
  let th := s.theme
  let mut out : Array Deco := #[]
  -- WP3-U9: the border being dragged is a thick accent line
  let line (d : Drag) : Color × Bool := if s.drag == some d then (th.accent.fg, true) else (th.borderLine, false)
  -- round 5 V3: with pixel chrome the side bar is a card (`PxSide`, the sashes `PxFrame`)
  if !l.sidebar.isEmpty && s.pxGeom.isNone then
    let (c, t) := line .sidebarBorder
    out := out.push (.vline (l.sidebar.x + l.sidebar.w - 1) l.sidebar.y l.sidebar.h .right c t)
  if !l.infoview.isEmpty then
    let (c, t) := line .infoBorder
    out := out.push (.vline l.infoview.x l.infoview.y l.infoview.h .left c t)
  -- round 5 V3: with pixel chrome the tab strips are `PxTabs`'
  let px := s.pxGeom.isSome
  if !px then out := out ++ tabDecos s l.tabBar
  -- round 4 C4: the other group's tab bar, the border between the groups (thick accent while
  -- dragged), a dragged tab's drop target (a thick accent line on that tab bar)
  if !l.splitBorder.isEmpty then
    let s2 := s.inactiveLook
    if !px then out := out ++ tabDecos s2 (layout s2).tabBar
    let (c, t) := line .splitBorder
    out := out.push (.vline l.splitBorder.x l.splitBorder.y l.splitBorder.h .left c t)
  if s.splitDropHover then
    let r := if l.tabBar2.isEmpty then l.tabBar else l.tabBar2
    if !r.isEmpty then out := out.push (.hline r.y r.x r.w .bottom th.accent.fg true)
  if !l.panel.isEmpty && !px then  -- round 5 V3: the panel card and `PxPanel` in pixels
    let (c, t) := if s.drag == some .panelHeader then (th.accent.fg, true) else (th.panelEdge, false)
    out := out.push (.hline l.panel.y l.panel.x l.panel.w .top c t)
    -- WP3-U8: the active panel tab underlined in accent
    if s.prefs.chrome.panelButtons then
      if let some (_, _, a, z) := (s.panel.tabLabels s.build s.problems.size).find? (·.1 == s.panel.tab) then
        out := out.push (.hline l.panel.y (l.panel.x + a) (z - a) .bottom th.accent.fg)
  if !l.find.isEmpty && !px then  -- round 5 V3: `PxFind`
    out := out.push (.hline l.find.y l.find.x l.find.w .top th.findEdge)
  -- WP3-U9: rounded outlines: the command bar's centre box, the hover box, the completion popup
  let b := l.barBox
  if !b.isEmpty && pick?.isNone && !px then out := out.push (.box b.x b.y b.w b.h th.borderLine th.radiusPx .all)
  if s.overlay.isNone && !px then  -- round 5 V5: `PxHover` in pixels
    if let some h := s.hover? then
      let r := hoverRect s l h
      -- E2b: a goal-term hover can cross the infoview border: clip the pane lines under it
      if !r.isEmpty then
        out := (if h.infoAt?.isSome then clipDecos out r else out).push
          (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
    if let some c := s.completion? then
      let r := completionRect s l c
      if !r.isEmpty then out := out.push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  if let some q := pick?.filter (fun _ => !px) then
    let r := quickPickRect s l q
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  if let some d := dialog?.filter (fun _ => !px) then  -- M1
    let r := d.rect s.cols s.rows
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  out := out ++ ThemeEditor.decos s l  -- WP3-U10b: the colour picker's outline
  out := out ++ RunMarkdown.decos s l  -- round 4 C2: lines under the preview's H1 / H2
  if !px then out := out ++ s.scrollbarDecosView  -- round 4 M2: the scrollbar thumbs (V3: `PxScroll`)
  -- F (QA6-111): the key reference's rounded outline over the pane lines
  if s.mode == .help && s.isGui && !px then  -- round 5 V5: `PxHelp` in pixels
    let r := helpRect s.cols s.rows true
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  if let some m := menu?.filter (fun _ => !px) then
    -- round 4 M3: a submenu's parent box too
    if let some p := m.toParent? then
      let r := contextMenuRect s p
      if !r.isEmpty then out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
    let r := contextMenuRect s m
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  return out

/-- The cells of `render` (`s` already has `cols`/`rows`). -/
private def renderCells (s : State) (cols rows : Nat) : Screen := Id.run do
  let l := layout s
  let mut scr := Screen.blank cols rows
  if l.tooSmall then
    return scr.putStr 0 0 "IDEiL: window too small"
  scr := drawTabBar scr s l
  scr := drawBreadcrumbs scr s l  -- WP3-U8
  scr := drawSidebar scr s l
  scr := drawEditor scr s l
  scr := drawSplit scr s l  -- round 4 C4
  scr := drawInfoview scr s l
  scr := drawPanel scr s l
  let (scrF, findCursor) := drawFind scr s l
  scr := scrF
  scr := drawMessage scr s l
  scr := drawStatus scr s l
  scr := drawDragHighlight (drawCommandBar scr s l) s l  -- WP3-U9
  if s.mode == .help then
    scr := drawHelp scr s.theme cols rows s.helpScroll s.isGui
    return { scr with cursor := none }
  let p := s.buf.cur
  -- the editor cursor, unless the wheel scrolled it out of view
  let t := l.text
  -- x in cells: the width of the line from `scrollCol` to the cursor (WP2-D), through the
  -- display map (`State.editorCellOff?`, shared with `cellOf`)
  let cursor := match s.editorCellOff? t.h p with
    | some (cx, ry) => if cx > t.w then none else some (t.y + ry, t.x + cx)
    | none => none
  -- WP3-U7: in a diff tab the cursor is on the right half
  let cursor := if !s.cur.kind.isDiff then cursor else
    cursor.bind fun (y, x) => let x := x + t.w / 2 + 1; if x < t.x + t.w then some (y, x) else none
  let cursor := if s.cur.kind == .themeEditor || s.cur.kind == .welcome || s.cur.kind.isImage || s.cur.kind.isMarkdown || s.cur.kind.isWeb then none else cursor  -- WP3-U10b, WP4-W1, C3, C2, B8
  -- WP3-T3: the focused terminal shows the shell's cursor (none when DECTCEM hid it)
  let cursor := if s.focus == .panel && s.panel.tab == .terminal then
      Terminal.cursor? s.term (Terminal.bodyRect l) else cursor
  -- round 4 B6: the focused scratchpad shows its cursor in the input line
  let cursor := if s.focus == .panel && s.panel.tab == .scratch then
      s.scratch.cursor? l.panel (Panel.buttonRows .scratch) else cursor
  match s.overlay with
  | some (.prompt d) =>
    if s.pxGeom.isSome then return { scr with cursor := none }  -- round 5 V3: `PxDialog` draws it
    return { drawDialog scr s d with cursor := none }  -- M1: modal, no text cursor
  | some (.popup pp) => return { drawPopup scr s pp with cursor }
  -- P1: the quick pick overlay hook
  | some (.quickPick q) =>
    if s.pxGeom.isSome then return { scr with cursor := none }  -- round 5 V3: `PxPick` draws it
    let (scr', c) := q.drawCursor scr s.theme cols rows (barAnchor l); return { scr' with cursor := c }
  | none => return { drawNavPopups scr s l with cursor := findCursor.orElse fun _ => cursor }  -- P7
  | some (.contextMenu m) =>  -- WP3-U2: over the panes; the cursor is hidden under the box
    let rc := contextMenuRect s m
    let pr := m.parentRect  -- round 4 M3: and under a submenu's parent box
    let cursor := cursor.filter fun (r, c) => !rc.contains c r && !pr.contains c r
    if s.pxGeom.isSome then return { drawNavPopups scr s l with cursor }  -- round 5 V3: `PxMenu` draws it
    return { drawContextMenu (drawNavPopups scr s l) s m with cursor }

/-- Draw the whole UI for a terminal of `cols × rows`; every cell is placed by `layout`; in the
GUI the screen also carries `decorations` (WP3-U1). -/
def render (s : State) (cols rows : Nat) : Screen :=
  let s := { s with cols, rows }
  let l := layout s
  let c := renderCells s cols rows
  -- round 5 V4: the cells' own decorations (the pixel indent guides) first, none under the hover
  -- or the completion list (they are cells over the text)
  let pops : Array Rect := if s.pxGeom.isSome then #[] else (s.hover?.map (hoverRect s l)).toArray ++ (s.completion?.map (completionRect s l)).toArray  -- V5: pixel popups are over the guides
  let own := c.decos.filter fun | .vline x y _ _ _ _ => !pops.any (·.contains x y) | _ => true
  { c.fillDefaults s.theme.editor with
    decos := own ++ decorations s l, images := c.images ++ images s l ++ splitImages s l,  -- U10a: light; C3; C4; round 6 M2: the formulas
    webs := s.webDrawsGroup l ++ (if l.splitBorder.isEmpty then #[] else let s2 := s.inactiveLook; s2.webDrawsGroup (layout s2)) }  -- B8

end Ideil.UI
