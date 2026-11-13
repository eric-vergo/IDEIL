/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Edit
import Ideil.UI.Paint.Pairs

/-!
# The theme designer's pages

The pages are TH2's tabs (`ThemeSlot.Tab`, keys `1`–`9`): Palette lists the seeds by group, the
seven slot pages list their slots under their headings (`ThemeSlot.headings`, `onTab`), and Check
holds the contrast audit. A row is a heading, a slot or a seed.

The counts come from the measured pairs of every scene (`ThemePreview.Cache.pairs`, re-scored under
the edited theme): a page's `✗` count is the number of distinct failing pairs whose foreground
belongs to a slot on that page (where Fix acts); `none` while the pair job runs (shown `…`).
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
deriving BEq, Inhabited

/-- The seeds by group, in the Palette page's order. -/
def seedGroups : Array (String × Array Seed) :=
  #[("Neutral", #[.background]), ("Accent", #[.accent]),
    ("Status", #[.error, .warning, .info, .success]),
    ("Syntax", #[.keyword, .string, .number, .function, .attribute, .variable])]

/-- The rows of page `tb`. -/
def rowsOf : ThemeSlot.Tab → Array Row
  | .palette => seedGroups.flatMap fun (h, ss) => #[Row.heading h] ++ ss.map .seed
  | .check => #[.heading "Contrast check", .heading "the audit comes with the Check page"]
  | tb => (ThemeSlot.headings tb).toArray.flatMap fun h =>
      let ks := (ThemeSlot.onTab tb).filter (·.heading == h)
      if ks.isEmpty then #[] else #[Row.heading h] ++ ks.map .slot

/-- Every page's rows, in `Tab.all` order. -/
def allRows : Array (Array Row) := ThemeSlot.Tab.all.map rowsOf

/-- The position of a page in `Tab.all`. -/
def pageIndex (tb : ThemeSlot.Tab) : Nat := (ThemeSlot.Tab.all.findIdx? (· == tb)).getD 0

/-- The rows of page `tb`. -/
def rows (tb : ThemeSlot.Tab) : Array Row := allRows.getD (pageIndex tb) #[]

/-- The page's short label (pills of a narrower header). -/
def shortLabel : ThemeSlot.Tab → String
  | .statusGit => "Status" | .infoPanel => "Info" | .terminal => "Term"
  | tb => tb.label

/-- The channel a slot's row selects first: its foreground when it draws one, else its
background. -/
def firstChannel (k : ThemeSlot) : Paint.Channel := if k.paints.usesFg then .fg else .bg

/-- What selecting a row selects (`none` for a heading). -/
def Row.sel? : Row → Option Selection
  | .slot k => some (.slot k (firstChannel k))
  | .seed s => some (.seed s)
  | .heading _ => none

/-- Whether a row shows the selection (a slot's row for either channel). -/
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

/-- A pair's identity across scenes: its paints and role. -/
def pairId (p : Paint.Pair) : UInt64 := mixHash (mixHash p.fg.key p.bg.key) (hash p.role)

/-- The distinct failing measured pairs, worst first, with their ratios; `none` while the pair
job runs. -/
def failures (c : Cache) : Option (Array (Paint.Pair × Float)) := do
  let _ ← c.pairs
  let mut seen : Std.HashMap UInt64 Unit := {}
  let mut out : Array (Paint.Pair × Float) := #[]
  for (p, r?) in c.scoredPairs do
    if !failing p r? then continue
    let k := pairId p
    if seen.contains k then continue
    seen := seen.insert k ()
    out := out.push (p, r?.getD 0)
  return out.qsort fun a b => a.2 < b.2

/-- The failing pairs on page `tb`: those whose foreground's slot is on it. -/
def failuresOn (fs : Array (Paint.Pair × Float)) (tb : ThemeSlot.Tab) :
    Array (Paint.Pair × Float) :=
  fs.filter fun (p, _) => (paintSlot? p.fg).any (·.1.tab == tb)

/-- The scored pairs a slot channel draws: as the foreground's slot (`fg`) or the background's
(`bg`). -/
def pairsOf (c : Cache) (k : ThemeSlot) (ch : Paint.Channel) :
    Array (Paint.Pair × Option Float) :=
  c.scoredPairs.filter fun (p, _) =>
    if ch == .fg then paintSlot? p.fg == some (k, .fg) else paintSlot? p.bg == some (k, .bg)

/-- The worst ratio among pairs (measurable ones only) and its target. -/
def worst (ps : Array (Paint.Pair × Option Float)) : Option (Float × Float) :=
  ps.foldl (init := none) fun acc (p, r?) =>
    match r? with
    | none => acc
    | some r =>
      if p.role == .surface then acc else
      match acc with
      | some (a, _) => if r < a then some (r, p.role.target) else acc
      | none => some (r, p.role.target)

/-- Whether a slot appears in no measured pair of any scene (as drawn or owner, on either side):
it is not drawn in the window with this theme. -/
def notDrawn (c : Cache) (k : ThemeSlot) : Bool :=
  match c.pairs with
  | none => false
  | some ps =>
    let has (p : Paint.Paint) : Bool :=
      (p.owner?.any (·.1 == k)) || match p.drawn with
        | .slot k' _ | .viaDefault k' _ => k' == k
        | _ => false
    !ps.any fun p => has p.fg || has p.bg

/-- The terminal's reported colours the designer measures with: the state's in the terminal, none
in the GUI. -/
def renditionTerm (s : State) : Option (Array UInt32) :=
  if s.frontEnd == .terminal then s.termColors? else none

/-- What a figure measured with the terminal's own colours is marked with. -/
def termMark : String := "measured against your terminal's colours"

/-- A ratio as the list shows it: `4.52`. -/
def ratioText (r : Float) : String :=
  let n := (r * 100 + 0.5).floor.toUInt64.toNat
  s!"{n / 100}.{if n % 100 < 10 then "0" else ""}{n % 100}"

/-- A ratio with its verdict against a target: `4.52✓`, `3.94✗`. -/
def verdict (r target : Float) : String := s!"{ratioText r}{if r < target then "✗" else "✓"}"

end ThemeEditor

end Ideil.UI
