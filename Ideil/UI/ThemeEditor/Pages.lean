/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Edit
import Ideil.UI.ThemeCheck

/-!
# The theme designer's pages

The pages are the tabs of the slot table (`ThemeSlot.Tab`, keys `1`–`9`):

* Palette lists the seeds by group;
* the seven slot pages list their slots under their headings (`ThemeSlot.headings`, `onTab`);
* Check lists the contrast failures (`ThemeEditor/Check.lean`, from `ThemeEditorState.check?`).

A row is a heading, a slot or a seed. On the Check page, a row is one of the two lines of a failure,
a line of information, or the controls of the page.

The counts come from the Check list (`ThemeCheck.failuresOf`). This list has the judged measured
pairs of each scene below their target, scored again under the edited theme. It also has the
declared pairs of the slots that no scene draws. The `✗` count of a page is the number of those
whose ink belongs to a slot on that page (where Fix acts). It is `none` when the pair job runs
(shown as `…`).
-/

namespace Ideil.UI

namespace ThemeEditor

open ThemeRules ThemePreview

/-- A row of a page. -/
inductive Row
  /-- A heading. -/
  | heading (t : String)
  /-- A slot. -/
  | slot (k : ThemeSlot)
  /-- A seed (the Palette page). -/
  | seed (s : Seed)
  /-- The first line of failure `i` of the Check list: its ratio, Fix's result and the ink. -/
  | check (i : Nat)
  /-- The second line of failure `i`: the surface, the place and the Fix button. -/
  | checkOn (i : Nat)
  /-- A line of information on the Check page. -/
  | note (t : String)
  /-- The controls of the Check page: the color depth, Fix all and Fit to theme. -/
  | controls
deriving BEq, Inhabited

/-- The seeds by group, in the Palette page's order. -/
def seedGroups : Array (String × Array Seed) :=
  #[("Neutral", #[.background]), ("Accent", #[.accent]),
    ("Status", #[.error, .warning, .info, .success]),
    ("Syntax", #[.keyword, .string, .number, .function, .attribute, .variable])]

/-- The rows of page `tb`. -/
def rowsOf : ThemeSlot.Tab → Array Row
  | .palette => seedGroups.flatMap fun (h, ss) => #[Row.heading h] ++ ss.map .seed
  | .check => #[.heading "Contrast check", .controls]
  | tb => (ThemeSlot.headings tb).toArray.flatMap fun h =>
      let ks := (ThemeSlot.onTab tb).filter (·.heading == h)
      if ks.isEmpty then #[] else #[Row.heading h] ++ ks.map .slot

/-- Every page's rows, in `Tab.all` order. -/
def allRows : Array (Array Row) := ThemeSlot.Tab.all.map rowsOf

/-- The position of a page in `Tab.all`. -/
def pageIndex (tb : ThemeSlot.Tab) : Nat := (ThemeSlot.Tab.all.findIdx? (· == tb)).getD 0

/-- The rows of page `tb`. -/
def rows (tb : ThemeSlot.Tab) : Array Row := allRows.getD (pageIndex tb) #[]

/-! ### The filter -/

/-- True if `t` contains `q`, with case ignored (an empty `q` is in each text). -/
def hasText (t q : String) : Bool :=
  q.isEmpty || (t.toLower.splitOn q.toLower).length > 1

/-- Each slot's VS Code keys (`ThemeVsCode.keyMap`), by `ThemeSlot.index`, for the filter. -/
def vsKeys : Array String :=
  ThemeSlot.all.map fun sl =>
    match ThemeVsCode.keyMap.find? (·.slot == sl) with
    | some r => s!"{r.fgKey} {r.bgKey}"
    | none => ""

/-- True if filter `q` keeps slot `sl`: its key, its heading, its group or its VS Code keys contain
it. -/
def slotMatches (q : String) (sl : ThemeSlot) : Bool :=
  q.isEmpty || hasText sl.key q || hasText sl.heading q || hasText sl.group q ||
    hasText (vsKeys.getD sl.index "") q

/-- True if filter `q` keeps seed `sd` of group `g`: its name or its group contain it. -/
def seedMatches (q : String) (g : String) (sd : Seed) : Bool :=
  q.isEmpty || hasText sd.label q || hasText g q || hasText "seed" q

/-- True if filter `q` keeps a failure of the Check list: its ink, its surface or its place contain
it. -/
def failureMatches (q : String) (f : ThemeCheck.Failure) : Bool :=
  q.isEmpty || hasText f.inkName q || hasText f.surfaceName q || hasText f.place q

/-- The rows of a page that filter `q` keeps: its slots and seeds that match, with the headings that
have one of them under them. The rows of the Check page itself are filtered by its report. -/
def filterRows (q : String) (rs : Array Row) : Array Row := Id.run do
  if q.isEmpty then return rs
  let group (i : Nat) : String :=
    ((rs.extract 0 i).reverse.findSome? fun | .heading h => some h | _ => none).getD ""
  let keep := (Array.range rs.size).map fun i =>
    match rs[i]! with
    | .slot k => slotMatches q k
    | .seed sd => seedMatches q (group i) sd
    | .heading _ => false
    | _ => true
  let mut out : Array Row := #[]
  for i in [0:rs.size] do
    match rs[i]! with
    | .heading h =>
      -- a heading stays when a kept row follows it before the next heading
      let next := ((rs.extract (i + 1) rs.size).findIdx? (· matches .heading _)).getD
        (rs.size - i - 1)
      if (List.range next).any fun j => keep.getD (i + 1 + j) false then
        out := out.push (.heading h)
    | r => if keep.getD i false then out := out.push r
  return out

/-- The page's short label (pills of a narrower header). -/
def shortLabel : ThemeSlot.Tab → String
  | .statusGit => "Status" | .infoPanel => "Info" | .terminal => "Term"
  | tb => tb.label

/-- The channel a slot's row selects first: its foreground when it draws one, else its
background. -/
def firstChannel (k : ThemeSlot) : Paint.Channel := if k.paints.usesFg then .fg else .bg

/-- What a selected row selects. The value is `none` for a heading, and for the rows of the Check
page, which select a failure (`ThemeEditorState.checkSel`). -/
def Row.sel? : Row → Option Selection
  | .slot k => some (.slot k (firstChannel k))
  | .seed s => some (.seed s)
  | _ => none

/-- True if a row shows the selection (the row of a slot for either channel). -/
def Row.holds (r : Row) (sel : Selection) : Bool :=
  match r, sel with
  | .slot k, .slot k' _ => k == k'
  | .seed s, .seed s' => s == s'
  | _, _ => false

/-- The page a selection's row is on. -/
def pageOf : Selection → ThemeSlot.Tab
  | .slot k _ => k.tab
  | .seed _ => .palette

/-- The row index of the selection on page `tb`. -/
def rowOf? (tb : ThemeSlot.Tab) (sel : Selection) : Option Nat :=
  (rows tb).findIdx? (·.holds sel)

/-- The selectable rows' indices of page `tb`. -/
def selectable (tb : ThemeSlot.Tab) : Array Nat :=
  (Array.range (rows tb).size).filter fun i => ((rows tb)[i]!).sel?.isSome

end ThemeEditor

namespace ThemePreview

open ThemeRules

/-- The slot a selection stands for (a seed's anchor slot). -/
def Selection.slotOf : Selection → ThemeSlot
  | .slot k _ => k
  | .seed s => (Seed.anchor s).1

/-- A selection's name: `token.keyword · foreground`, `Keyword seed`. -/
def Selection.name : Selection → String
  | .slot k ch => s!"{k.key} · {if ch == .fg then "foreground" else "background"}"
  | .seed s => s!"{s.label} seed"

end ThemePreview

namespace ThemeEditor

open ThemeRules ThemePreview

/-! ### Counts from the measured pairs -/

/-- The Check list (`ThemeCheck.failuresOf`): the judged measured pairs below their target, worst
first, then the declared pairs of the slots that no scene draws. They are under spec `sp`, resolved
as front end `fe` draws it. The value is `none` when the pair job runs. -/
def failures (c : Cache) (sp : ThemeSpec) (fe : ThemeSlot.FrontEnd)
    (term? : Option (Array UInt32) := none) (high : Bool := false) :
    Option (Array ThemeCheck.Failure) := do
  let ps ← c.pairs
  return ThemeCheck.failuresOf ps c.scoredPairs sp (ThemeCheck.palFor fe sp) term? high

/-- What the Check list of the active tab is judged from, as a digest. This is the edited theme, the
measured pairs and their scores, and the front end. It also includes the colors of the terminal and
the level of the Contrast control. -/
def failuresKey (s : State) : UInt64 :=
  let te := s.cur.themeEd
  let term? := if s.frontEnd == .terminal then s.termColors? else none
  let c := te.preview.getD default
  mixHash (mixHash (specHash s.themeSpec) (mixHash c.pairsKeys.1 c.pairsKeys.2))
    (mixHash (mixHash c.scored (if c.pairs.isSome then 1 else 0))
      (mixHash (hash (reprStr s.frontEnd))
        (mixHash (hash term?) (if s.contrastHigh then 7 else 3))))

/-- The Check list of the active tab, calculated again (`failuresNow?` reads it one time in each
step). -/
def failuresFresh? (s : State) : Option (Array ThemeCheck.Failure) :=
  let term? := if s.frontEnd == .terminal then s.termColors? else none
  s.cur.themeEd.preview.bind (failures · s.themeSpec s.frontEnd term? s.contrastHigh)

/-- The Check list of the designer on the active tab (`none` when the pair job runs), judged at the
level of the Contrast control. It is the list that the step calculated
(`ThemeEditorState.failsMemo`) when its inputs did not change, else it is calculated again. -/
def failuresNow? (s : State) : Option (Array ThemeCheck.Failure) :=
  match s.cur.themeEd.failsMemo with
  | some (k, fs) => if k == failuresKey s then some fs else failuresFresh? s
  | none => failuresFresh? s

/-- The failures on page `tb`: those whose ink belongs to a slot on it (for the Check page, all). -/
def failuresOn (fs : Array ThemeCheck.Failure) (tb : ThemeSlot.Tab) : Array ThemeCheck.Failure :=
  ThemeCheck.failuresOn fs tb

/-- The scored pairs a slot channel draws: as the foreground's slot (`fg`) or the background's
(`bg`). -/
def pairsOf (c : Cache) (k : ThemeSlot) (ch : Paint.Channel) :
    Array (Paint.Pair × Option Float) :=
  c.scoredPairs.filter fun (p, _) =>
    if ch == .fg then paintSlot? p.fg == some (k, .fg) else paintSlot? p.bg == some (k, .bg)

/-- The worst ratio among the judged pairs (`ThemeCheck.kindOf`) and its target (`high`: the high
targets). -/
def worst (ps : Array (Paint.Pair × Option Float)) (high : Bool := false) :
    Option (Float × Float) :=
  ps.foldl (init := none) fun acc (p, r?) =>
    match r? with
    | none => acc
    | some r =>
      if p.role == .surface || ThemeCheck.kindOf p r? != .judged then acc else
      match acc with
      | some (a, _) => if r < a then some (r, p.role.target high) else acc
      | none => some (r, p.role.target high)

/-- True if a slot is in no measured pair of any scene (as drawn or owner, on either side). Such a
slot is not drawn in the window with this theme. -/
def notDrawn (c : Cache) (k : ThemeSlot) : Bool :=
  match c.pairs with
  | none => false
  | some ps =>
    let has (p : Paint.Paint) : Bool :=
      (p.owner?.any (·.1 == k)) || match p.drawn with
        | .slot k' _ | .viaDefault k' _ => k' == k
        | _ => false
    !ps.any fun p => has p.fg || has p.bg

/-- The reported colors of the terminal that the designer measures with: those of the state in the
terminal, and none in the GUI. -/
def renditionTerm (s : State) : Option (Array UInt32) :=
  if s.frontEnd == .terminal then s.termColors? else none

/-- What marks a figure that is measured with the colors of the terminal itself. -/
def termMark : String := "measured against your terminal's colours"

/-- A ratio as the list shows it: `4.52`. -/
def ratioText (r : Float) : String := ThemeCheck.ratioStr r

/-- A ratio with its verdict against a target: `4.52✓`, `3.94✗`. -/
def verdict (r target : Float) : String := s!"{ratioText r}{if r < target then "✗" else "✓"}"

/-! ### The Check page's rows -/

/-- The Check page's information lines from its report. -/
def noteRows (rp : ThemeCheck.Report) : Array Row := Id.run do
  let n := rp.notes
  let plural (k : Nat) (one many : String) : String := if k == 1 then one else many
  let mut out : Array Row := #[]
  if n.terminal > 0 then
    out := out.push (.note (if rp.termKnown then
      s!"{n.terminal} {plural n.terminal "pair is" "pairs are"} measured against your \
        terminal's colours"
      else s!"{n.terminal} {plural n.terminal "pair uses" "pairs use"} your terminal's own \
        colours: not measurable"))
  if n.program > 0 then
    out := out.push (.note s!"{n.program} {plural n.program "pair is" "pairs are"} the \
      terminal program's own colours: the program chooses them")
  if n.ownColour > 0 then
    out := out.push (.note s!"{n.ownColour} {plural n.ownColour "outline is" "outlines are"} \
      drawn in {plural n.ownColour "its" "their"} own fill's colour")
  if n.constant > 0 then
    out := out.push (.note s!"{n.constant} {plural n.constant "pair has" "pairs have"} a fixed \
      colour that is not part of the theme")
  for p in n.computed do
    out := out.push (.note s!"{ThemeCheck.paintName p.fg} on {ThemeCheck.paintName p.bg}: \
      computed, not judged")
  return out

/-- The rows of the Check page for report `rp?` (`none` when the scenes are measured). They are the
heading and the controls, then the two lines of each failure, then the information. The declared
failures are under their own heading. -/
def checkRows (rp? : Option ThemeCheck.Report) (q : String := "") : Array Row :=
  match rp? with
  | none => #[.heading "Contrast check", .controls, .note "The scenes are being measured…"]
  | some rp =>
    let name := match rp.depth? with
      | some c => if c.has256 then "256 colours" else "16 colours"
      | none => "Contrast check"
    if rp.measuring then
      #[.heading name, .controls, .note "Measuring the scenes at this colour depth…"] else
    let fs := rp.failures
    -- at a reduced depth, the values the 16-colour border swap draws in another colour
    let swapped := rp.fallbacks.foldl (init := #[]) fun acc (p, _) =>
      let n := ThemeCheck.paintName p.fg
      if acc.contains n then acc else acc.push n
    let fallback : Array Row := if swapped.isEmpty then #[] else
      #[.note s!"16-colour fallback: {", ".intercalate swapped.toList} \
        ({rp.fallbacks.size} {if rp.fallbacks.size == 1 then "pair" else "pairs"})"]
    let top : Array Row := #[.heading s!"{name} · {fs.size} below target", .controls] ++ fallback
    let measured := (Array.range fs.size).filter fun i =>
      !(fs[i]!).declared && failureMatches q fs[i]!
    let declared := (Array.range fs.size).filter fun i =>
      (fs[i]!).declared && failureMatches q fs[i]!
    -- each failure's two lines, and a third saying why Fix leaves it, or that Fix gives a default
    -- colour its own colour
    let why (i : Nat) : Option String :=
      let pv? := rp.preview? i
      match pv?.bind fun pv => ThemeCheck.reason? pv.result with
      | some w => some s!"↳ {w}"
      | none =>
        if rp.apartAt i then
          some "↳ Fix all leaves it: no one lightness meets all its surfaces"
        else if pv?.any (·.makesOverride) then
          some "↳ Fix gives it its own colour (an override)"
        else none
    let two (i : Nat) : Array Row :=
      #[.check i, .checkOn i] ++ ((why i).map fun w => #[Row.note w]).getD #[]
    let body := if fs.isEmpty then #[Row.note "No pair below its target"] else
      if measured.isEmpty && declared.isEmpty then #[Row.note s!"No failure matches \"{q}\""] else
      measured.flatMap two ++
      (if declared.isEmpty then #[] else #[Row.heading "Declared, not drawn by any scene"] ++
        declared.flatMap two)
    let notes := noteRows rp
    top ++ body ++ (if notes.isEmpty then #[] else #[Row.heading "Not judged"] ++ notes)

/-- The rows of page `tb` in the designer state `te` (the Check page's from its report), those the
filter keeps (`ThemeEditorState.filter`). -/
def pageRows (te : ThemeEditorState) (tb : ThemeSlot.Tab) : Array Row :=
  if tb == .check then checkRows te.check? te.filter else filterRows te.filter (rows tb)

/-- The row index at which the selection shows on page `tb` (on the Check page, the first line of
the selected failure). The value is `none` when the filter hides it. -/
def selRow? (te : ThemeEditorState) (tb : ThemeSlot.Tab) : Option Nat :=
  if tb == .check then (pageRows te tb).findIdx? (· == .check te.checkSel)
  else (pageRows te tb).findIdx? (·.holds te.sel)

/-- The selectable rows' indices of page `tb` as the designer state `te` shows it (the filter's
rows). -/
def selectableIn (te : ThemeEditorState) (tb : ThemeSlot.Tab) : Array Nat :=
  let rs := pageRows te tb
  (Array.range rs.size).filter fun i => ((rs[i]!).sel?).isSome

end ThemeEditor

end Ideil.UI
