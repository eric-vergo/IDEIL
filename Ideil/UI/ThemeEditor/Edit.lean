/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Layout

/-!
# The theme designer's edits

Each edit of the designer changes the recipe (`ThemeRecipe`: seeds, overrides, pins, links) and
derives the theme from it again, live. `State.setTheme` gives the full window the new theme, and the
preview follows on the next step.

The recipe is prepared off the main thread (`AppJob.themeRecipe`). `ThemePreview.kick` issues the
job when the designer shows a theme without a current recipe. The recipe is one of these:

* the recipe of the theme file, when the theme in use is that of the file;
* else the recipe of a recipe-native preset itself;
* else the theme fitted to seeds (`ThemeRecipe.fit`, exact, about 150 ms).

Until the recipe arrives, the source column of the list shows `preset`. An edit is kept as data
(`ThemeRecipe.Edit`, `queueEdit`) and applied, in order, when the recipe arrives (`recipeMsg`). A
Save is kept in the same way. An answer for a theme that is not the theme in use now is dropped. No
designer key derives the full theme on the main thread. Edits derive again what they reach, and undo
and Fix read the spec that the designer holds.

`rederive` derives again only the slots that an edit can reach. These are the slots whose rules use
the edited seed (or the edited slot itself). The set is closed under what the value of a slot is
read from. This is the links of the rule table, the links of the recipe, and the surfaces that its
text is solved on. A change of the background seed or of a control derives all slots again. A test
checks the result against a full `derive`.

Undo and redo keep the theme and its recipe (`ThemeSnap`). Cancel restores the theme that the
designer opened with.
-/

namespace Ideil.UI

open Ideil.Term (Color Style)
open Ideil.Core.Color (Rgb)
open ThemeRules

namespace ThemeEditor

/-! ### What an edit reaches, derived again -/

/-- True if a rule uses seed `sd` directly. -/
def Rule.uses (sd : Seed) : Rule → Bool
  | .seed s _ | .solid s _ | .tint s _ _ => s == sd
  | .dual d l => Rule.uses sd d || Rule.uses sd l
  | _ => false

/-- The slots a slot's value is read from: its recipe link, its rules' links and the surfaces its
text is solved on. -/
def readsFrom (r : ThemeRecipe) (sl : ThemeSlot) : List ThemeSlot := r.readsOf sl

/-- `start` (by `ThemeSlot.index`) closed under `readsFrom`: every slot whose value can change when
the slots in `start` change. -/
def closure (r : ThemeRecipe) (start : Array Bool) : Array Bool := Id.run do
  let deps := ThemeSlot.all.map (readsFrom r)
  let mut set := start
  -- each pass adds the slots one step further on; a chain is at most `fuelSlots` long
  for _ in [0:fuelSlots] do
    let mut more := false
    for i in [0:ThemeSlot.all.size] do
      if set.getD i false then continue
      if (deps.getD i []).any fun d => set.getD d.index false then
        set := set.set! i true
        more := true
    if !more then break
  return set

/-- The slots whose rules use seed `sd`, by index. -/
def usersOf (sd : Seed) : Array Bool :=
  ThemeSlot.all.map fun sl => Rule.uses sd (rule sl).fg || Rule.uses sd (rule sl).bg

/-- The set that holds only slot `sl`. -/
def only (sl : ThemeSlot) : Array Bool := ThemeSlot.all.map (· == sl)

/-- The spec of recipe `r` in its mode, with its environment: a whole `derive`. -/
def deriveAll (r : ThemeRecipe) : ThemeSpec × ThemeRecipe.Env := r.deriveEnv

/-- What an edit changed in the recipe, for `rederive`. -/
inductive Touch
  /-- Seed `sd` (not the background). -/
  | seed (sd : Seed)
  /-- The entry of slot `sl` itself (override, pin, link). -/
  | slot (sl : ThemeSlot)
  /-- Anything else: everything is derived again. -/
  | all

/-- `rederive` from the set of slots that changed (`none`: all), by index. `seeds` is set when a
seed changed (its tints move with it). -/
def rederiveSet (r' : ThemeRecipe) (e : ThemeRecipe.Env) (sp : ThemeSpec)
    (start? : Option (Array Bool)) (seeds : Bool) : ThemeSpec × ThemeRecipe.Env :=
  let inOrder := sp.styles.size == ThemeSlot.all.size &&
    (sp.styles.zip ThemeSlot.all).all fun ((a, _), b) => a == b
  match start?, inOrder && e.m == r'.mode with
  | some start, true => Id.run do
    let touched := closure r' start
    -- a seed's tints move with it; the ladder does not
    let tints := if seeds then (ThemeSlot.all.zip e.tints).map fun (sl, old) =>
          if touched.getD sl.index false then ThemeRecipe.tintOf? r' r'.mode sl else old
      else e.tints
    let e' : ThemeRecipe.Env := { e with r := r', tints }
    let mut bgs := sp.styles.map (·.2.bg)
    for sl in ThemeSlot.all do
      if touched.getD sl.index false then
        bgs := bgs.set! sl.index (ThemeRecipe.bgCh e' fuelSlots sl)
    let memo := ThemeRecipe.memoOf e' bgs (fun sl => touched.getD sl.index false)
    let mut styles := sp.styles
    for sl in ThemeSlot.all do
      if touched.getD sl.index false then
        styles := styles.set! sl.index (sl, ThemeRecipe.styleIn e' bgs sl memo)
    return ({ name := r'.name r'.mode, radiusPx := r'.radiusPx, styles }, e')
  | _, _ => deriveAll r'

/-- The spec of the edited recipe `r'`, from the spec `sp` and environment `e` of the recipe before
the edit. Only the slots that the edit reaches are derived again (`closure`). A background or
control edit, or a spec not in slot order, derives all slots. -/
def rederive (r' : ThemeRecipe) (e : ThemeRecipe.Env) (sp : ThemeSpec) (t : Touch) :
    ThemeSpec × ThemeRecipe.Env :=
  let start? : Option (Array Bool) := match t with
    | .seed .background | .all => none
    | .seed sd => some (usersOf sd)
    | .slot sl => some (only sl)
  rederiveSet r' e sp start? (t matches .seed _)

/-! ### The other mode of a pair -/

/-- What mode `m` of recipe `r` is derived from: the recipe shown in `m`. It is without what only
the other mode reads (its overrides, its name), and without what derives nothing (pins, the pair and
follow flags). Two recipes that give mode `m` the same theme compare equal. The background of the
other mode stays when `m` is not the mode that the seeds were picked in. There, a seed keeps the
contrast that it has on the background of its own mode. -/
def inputsFor (r : ThemeRecipe) (m : ThemeMode) : ThemeRecipe :=
  let o := m.other
  let r := (r.withOverrides o #[]).setName o ""
  -- the seeds' own mode derives without the other mode's background
  let r := if m == r.native then r.setSeed .background o Rgb.black else r
  { r with mode := m, pins := #[], paired := false, follow := false }

/-- The slots (by index) whose style in mode `m` can be different between recipes `a` and `b` (as
`inputsFor m` reduces them). These are the users of a changed seed and the slots whose override or
link changed, closed by `rederiveSet`. The value is `none` (all slots) when a control, the native
mode, the radius or a background changed. The flag tells if a seed changed. -/
def changedIn (a b : ThemeRecipe) (m : ThemeMode) : Option (Array Bool) × Bool := Id.run do
  if a.native != b.native || a.contrast != b.contrast || a.tint != b.tint ||
      a.spread != b.spread || a.radiusPx != b.radiusPx ||
      ThemeMode.all.any (fun md => a.seeds.get .background md != b.seeds.get .background md) then
    return (none, true)
  let mut set := ThemeSlot.all.map fun _ => false
  let mut seeds := false
  for sd in Seed.all do
    if sd != .background && a.seeds.get sd m != b.seeds.get sd m then
      seeds := true
      set := (set.zip (usersOf sd)).map fun (x, y) => x || y
  for sl in ThemeSlot.all do
    if a.override? m sl != b.override? m sl || a.linkOf? sl != b.linkOf? sl then
      set := set.set! sl.index true
  return (some set, seeds)

/-- The theme of the other mode of recipe `r` for the Pair view, from the theme that is held.
`held?` is the inputs that it was derived from, its spec and environment. The result is the same
when the inputs did not change, else it is derived again where they changed (`changedIn`,
`rederiveSet`), or fully. -/
def otherSpec (r : ThemeRecipe) (held? : Option (ThemeRecipe × ThemeSpec × ThemeRecipe.Env)) :
    ThemeRecipe × ThemeSpec × ThemeRecipe.Env :=
  let m := r.mode.other
  let n := inputsFor r m
  match held? with
  | some (n0, sp, e) =>
    if n0 == n then (n0, sp, e) else
    let (start?, seeds) := changedIn n0 n m
    let (sp', e') := rederiveSet n e sp start? seeds
    (n, sp', e')
  | none => let (sp, e) := deriveAll n; (n, sp, e)

/-! ### The theme's mode and recipe -/

/-- The mode of a spec (`ThemeRecipe.modeOfSpec`): that of its recipe for the presets of IDEiL. Else
it is light when the editor background is an explicit light color. -/
def modeOf (sp : ThemeSpec) : ThemeMode :=
  match (ThemeSpec.recipe? sp) with
  | some (_, m) => m
  | none => ThemeRecipe.modeOfSpec sp

/-- The names a generated mode is never given: the built-in themes'. -/
def takenNames : Array String := ThemeSpec.presets.map (·.name)

/-- The name of an edited theme: `<name> (edited)` (one time). -/
def editedName (n : String) : String := if n.endsWith " (edited)" then n else n ++ " (edited)"

/-- The color of a seed in a spec without a recipe: the color of its anchor slot (`Seed.anchor`). -/
def anchorRgb? (sp : ThemeSpec) (sd : Seed) : Option Rgb :=
  let (sl, ch) := Seed.anchor sd
  let st := sp.get sl
  rgbOf? (if ch == .fg then st.fg else st.bg)

/-- The recipe as a design: without the names, which an edit changes to `<name> (edited)`. -/
def design (r : ThemeRecipe) : ThemeRecipe := { r with nameDark := "", nameLight := "" }

/-- The undo and redo histories after an edit of the theme `now` (the state before the edit). `now`
is pushed on undo (at most 100 entries kept), and redo is cleared. This does not occur when the
color picker is open, because its edits share the entry pushed when it opened. -/
def pushUndo (te : ThemeEditorState) (now : ThemeSnap) : Array ThemeSnap × Array ThemeSnap :=
  if te.picker.isSome then (te.undo, te.redo) else
  ((if te.undo.size ≥ 100 then te.undo.extract 1 te.undo.size else te.undo).push now, #[])

/-- What the hint row says after the name of an edit when the recipe job works on it. -/
def preparing : String := "being prepared…"

end ThemeEditor

namespace State

open ThemeEditor

/-- `s` with the active tab's theme editor state `te`. -/
def setThemeEd (s : State) (te : ThemeEditorState) : State := s.modifyDoc fun d =>
    { d with themeEd := te }

/-- The designer's message on its hint row (it raises no toast). -/
def hintMsg (s : State) (m : String) : State := s.setThemeEd { s.cur.themeEd with hint := m }

/-- The recipe of the designer when the recipe is that of the theme in use (`recipeFor`). The value
is `none` when the recipe job runs. -/
def recipeNow? (s : State) : Option ThemeRecipe :=
  let te := s.cur.themeEd
  match te.recipe?, te.env? with
  | some r, some _ => if te.recipeFor == ThemePreview.specHash s.themeSpec then some r else none
  | _, _ => none

/-- Keeps edit `ed` until the recipe arrives, or until the recipe job worked on the edit before it,
and says so on the hint row. It replaces the previous edit when that edit is of the color of the
same slot or seed, as a picker drag makes them. -/
def queueEdit (s : State) (ed : ThemeRecipe.Edit) (what : String) : State :=
  let te := s.cur.themeEd
  let pending := match te.pending.back? with
    | some last => if last.supersedes ed then te.pending.pop.push ed else te.pending.push ed
    | none => te.pending.push ed
  (s.setThemeEd { te with pending }).hintMsg (if te.work?.isSome then
    s!"{what}: applied after the edit being prepared" else
    s!"{what}: applied when the recipe is ready (it is being prepared)")

/-- The theme now, for undo. -/
def themeSnap (s : State) : ThemeSnap := { spec := s.themeSpec, recipe? := s.cur.themeEd.recipe? }

/-- Makes recipe `r'` the theme, live. `r'` is an edit of the recipe `r0` of the designer, and its
spec in its mode is `sp` with environment `e`. The theme is renamed `<name> (edited)`, and the
previous theme goes on the undo history. The slots whose style changed are remembered for the `●`
counts of the page pills. An edit that changes the design but no style (a pin, a link to an equal
color) is also an undo step of its own. -/
def applyDerived (s : State) (r0 r' : ThemeRecipe) (sp : ThemeSpec) (e : ThemeRecipe.Env) :
    State × Array Cmd :=
  let te := s.cur.themeEd
  let old := s.themeSpec
  let r' := r'.setName r'.mode (editedName (r0.name r'.mode))
  let sp := { sp with name := r'.name r'.mode }
  -- a pair that follows the macOS appearance follows its edits
  let s := if s.themeFollow.on && s.themeFollow.ofRecipe then
    { s with themeFollow := s.themeFollow.withRecipe r' } else s
  if sp.styles == old.styles then
    if te.recipe?.map design == some (design r') then
      (s.setThemeEd { te with recipe? := some r', env? := some e }, #[]) else
    let (undo, redo) := pushUndo te s.themeSnap
    (s.setThemeEd { te with recipe? := some r', env? := some e, undo, redo }, #[.redraw]) else
  let changed := (sp.styles.zip old.styles).zipIdx.filterMap fun (((_, a), (_, b)), i) =>
    if a != b then some i else none
  let (undo, redo) := pushUndo te s.themeSnap
  let s := s.setTheme sp
  (s.setThemeEd { te with recipe? := some r', env? := some e, undo, redo, lastChanged := changed,
                          recipeFor := ThemePreview.specHash sp }, #[.redraw])

/-- `applyDerived` for recipe `r'`. It derives again only what `t` reaches from the theme in use. -/
def applyRecipe (s : State) (r0 r' : ThemeRecipe) (t : Touch) : State × Array Cmd :=
  let (sp, e) := match s.cur.themeEd.env? with
    | some e => rederive r' e s.themeSpec t
    | none => deriveAll r'
  s.applyDerived r0 r' sp e

/-- The part of the main thread of a heavier edit `ed` of the recipe of the designer. The recipe job
gave the work `w` (`ThemeRecipe.work`). The recipe that the job made becomes live, with the theme
that it derived when the shown theme changes (`applyDerived`). Nothing is derived here. -/
def applyWork (s : State) (ed : ThemeRecipe.Edit) (w : ThemeRecipe.Work) : State × Array Cmd :=
  let shown (s : State) (dflt : Array Cmd) : State × Array Cmd :=
    match w.shown? with
    | some (r0, r', sp, e) => s.applyDerived r0 r' sp e
    | none => (s, dflt)
  match ed with
  | .generate =>
    let te := s.cur.themeEd
    let s := if s.themeFollow.on && s.themeFollow.ofRecipe then
      { s with themeFollow := s.themeFollow.withRecipe w.recipe } else s
    let (undo, redo) := pushUndo te s.themeSnap
    (s.setThemeEd { te with recipe? := some w.recipe, undo, redo }, #[.redraw])
  | .follow on =>
    let s := { s with themeFollow := if on then ThemeFollow.ofPair w.recipe
                                     else { s.themeFollow with on := false } }
    shown (s.setThemeEd { s.cur.themeEd with recipe? := some w.recipe }) #[.redraw]
  | _ => shown s #[]

/-- Shows and edits mode `m` of the recipe `r` of the designer, live (the Mode switch). The other
mode is generated first when the recipe is not a pair yet (`ThemeRecipe.pairUp`). -/
def showMode (s : State) (r : ThemeRecipe) (m : ThemeMode) : State × Array Cmd :=
  if r.mode == m then (s, #[]) else
  let r1 := if r.paired then r else r.pairUp r.mode takenNames
  s.applyRecipe r1 { r1 with mode := m } .all

/-- Applies edit `ed` to the recipe `r` of the designer (`applyRecipe`). An edit that changes
nothing (a link that makes a cycle, a pair that Fix leaves alone) leaves the theme as it is. -/
def applyEdit (s : State) (r : ThemeRecipe) (ed : ThemeRecipe.Edit) : State × Array Cmd :=
  match ed with
  | .override sl st =>
    if s.themeSpec.get sl == st then (s, #[]) else
    s.applyRecipe r (r.setOverride r.mode sl st) (.slot sl)
  | .seed sd c =>
    if r.seeds.get sd r.mode == c then (s, #[]) else
    s.applyRecipe r (r.setSeed sd r.mode c) (.seed sd)
  | .reset sl => s.applyRecipe r (r.reset r.mode sl) (.slot sl)
  | .togglePin sl =>
    s.applyRecipe r (if r.isPinned sl then r.unpin sl else r.pinWith s.themeSpec sl) (.slot sl)
  | .toggleLink sl to? =>
    match r.linkOf? sl with
    | some _ => s.applyRecipe r (r.unlink sl) (.slot sl)
    | none =>
      match (to? <|> (r.follows sl).head?) >>= r.link? sl with
      | some r' => s.applyRecipe r r' (.slot sl)
      | none => (s, #[])
  | .fixOn fg inkBg ink surfaces =>
    let res := match surfaces with
      | #[(b, t)] => r.fixOn s.themeSpec fg inkBg ink b t
      | _ => r.fixJointOn s.themeSpec fg inkBg ink surfaces
    match res with
    | .fixed r' _ _ => s.applyRecipe r r' (.slot fg)
    | _ => (s, #[])
  -- the heavier edits: the recipe job's work, done here (`designEdit` issues the job instead)
  | .mode _ | .generate | .follow _ | .contrast _ =>
    s.applyWork ed (r.work s.sysLight? takenNames ed)

/-- The digest that the recipe job is asked with for edit `ed` on the theme in use. An answer is
taken only when the theme and the edit are still these. -/
def workKey (s : State) (ed : ThemeRecipe.Edit) : UInt64 :=
  mixHash (ThemePreview.specHash s.themeSpec) (hash (reprStr ed))

/-- Asks the recipe job for the work of the heavier edit `ed` of recipe `r` (`ThemeRecipe.heavy`).
The frame shows the theme as it is until the job answers (`workMsg`). The edits made in that time
wait in order. -/
def startWork (s : State) (r : ThemeRecipe) (ed : ThemeRecipe.Edit) (what : String) :
    State × Array Cmd :=
  let key := s.workKey ed
  (s.setThemeEd { s.cur.themeEd with work? := some (key, ed), hint := s!"{what}: {preparing}" },
    #[.io (.themeWork r ed s.sysLight? key)])

/-- Applies the edits that wait in `pending`, in order, with the recipe that the designer holds,
until one is a heavier edit. That edit is asked of the recipe job (`startWork`), and the rest
continue to wait. -/
def drainPending (s : State) : State × Array Cmd := Id.run do
  let mut s := s
  let mut cmds : Array Cmd := #[]
  for _ in [0:s.cur.themeEd.pending.size] do
    let te := s.cur.themeEd
    if te.work?.isSome then break
    let some ed := te.pending[0]? | break
    let some r := s.recipeNow? | break
    s := s.setThemeEd { te with pending := te.pending.extract 1 te.pending.size }
    let (s', c) := if r.heavy s.sysLight? ed then s.startWork r ed "An edit" else s.applyEdit r ed
    s := s'
    cmds := cmds ++ c
  return (s, cmds)

/-- Applies edit `ed` now when the recipe is ready (a heavier edit is asked of the recipe job,
`startWork`). Else it keeps the edit until the recipe is ready, or until the edit in preparation is
done (`queueEdit`, with `what` for the hint row). -/
def designEdit (s : State) (ed : ThemeRecipe.Edit) (what : String) : State × Array Cmd :=
  match s.recipeNow? with
  | some r =>
    let te := s.cur.themeEd
    if !te.pending.isEmpty || te.work?.isSome then (s.queueEdit ed what, #[])
    else if r.heavy s.sysLight? ed then s.startWork r ed what
    else s.applyEdit r ed
  | none => (s.queueEdit ed what, #[])

/-- Gives slot `sl` style `st`, live, as an override of the recipe. -/
def setSlotStyle (s : State) (sl : ThemeSlot) (st : Style) : State × Array Cmd :=
  if s.themeSpec.get sl == st && s.cur.themeEd.pending.isEmpty then (s, #[]) else
  s.designEdit (.override sl st) sl.key

/-- Sets seed `sd` (in the mode of the recipe) to `c`, live. -/
def setSeedColor (s : State) (sd : Seed) (c : Rgb) : State × Array Cmd :=
  s.designEdit (.seed sd c) s!"{sd.label} seed"

/-- The color of a seed now: that of the recipe, else that of its anchor slot in the theme. When the
recipe is in preparation, it is the last color queued. -/
def seedRgb? (s : State) (sd : Seed) : Option Rgb :=
  let te := s.cur.themeEd
  let queued := te.pending.foldl (init := none) fun acc ed =>
    match ed with
    | .seed sd' c => if sd' == sd then some c else acc
    | _ => acc
  -- an imported theme in the preview has no recipe yet: its anchors' colours
  if te.importing?.isSome then anchorRgb? s.themeSpec sd else
  match queued, te.recipe? with
  | some c, _ => some c
  | none, some r => some (r.seeds.get sd r.mode)
  | none, none => anchorRgb? s.themeSpec sd

/-- Restores a snapshot of the theme. The environment of its recipe is built again. The spec is that
of the snapshot, so nothing is derived. -/
def restoreSnap (s : State) (sn : ThemeSnap) : State :=
  let te := s.cur.themeEd
  let env? := sn.recipe?.map fun r => ThemeRecipe.env r r.mode
  (s.setTheme sn.spec).setThemeEd
    { te with recipe? := sn.recipe?, env?, lastChanged := #[],
              recipeFor := ThemePreview.specHash sn.spec }

/-- `z`: undo the last edit. -/
def undoTheme (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  if !te.pending.isEmpty then
    (s.setThemeEd { te with pending := te.pending.pop, hint := "Undone (it was not applied yet)" },
      #[]) else
  if te.work?.isSome then
    (s.setThemeEd { te with work? := none, hint := "Undone (it was not applied yet)" }, #[]) else
  match te.undo.back? with
  | none => (s.hintMsg "Nothing to undo", #[])
  | some sn =>
    let now := s.themeSnap
    let s := s.restoreSnap sn
    let te := s.cur.themeEd
    (s.setThemeEd { te with undo := te.undo.pop, redo := te.redo.push now, hint := "Undone" },
      #[.redraw])

/-- `Z`: redo the last undone edit. -/
def redoTheme (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.redo.back? with
  | none => (s.hintMsg "Nothing to redo", #[])
  | some sn =>
    let now := s.themeSnap
    let s := s.restoreSnap sn
    let te := s.cur.themeEd
    (s.setThemeEd { te with redo := te.redo.pop, undo := te.undo.push now, hint := "Redone" },
      #[.redraw])

/-- Cancel: the theme the designer opened with, again (undoable). -/
def cancelTheme (s : State) : State × Array Cmd :=
  match s.cur.themeEd.atOpen? with
  | none => (s, #[])
  | some sn =>
    if sn.spec == s.themeSpec then (s.hintMsg "No changes to cancel", #[]) else
    let now := s.themeSnap
    let s := s.restoreSnap sn
    let te := s.cur.themeEd
    (s.setThemeEd { te with undo := te.undo.push now, redo := #[],
                            hint := s!"Changes cancelled: {sn.spec.name}" }, #[.redraw])

/-- Saves from the designer (`AppJob.saveThemeHome`), with the recipe. If the save was asked for
before the recipe arrived, it is made when the recipe arrives (`recipeMsg`). -/
def saveThemeEd (s : State) : State × Array Cmd :=
  match s.recipeNow? with
  | some r => (s.hintMsg "Saving theme…", #[.io (.saveThemeHome s.themeSpec (some r))])
  | none =>
    ((s.setThemeEd { s.cur.themeEd with saveWanted := true }).hintMsg
      "Saving when the recipe is ready (it is being prepared)", #[])

/-- The hint row's note about slots whose line in the theme file was edited outside the designer:
their lines won and are overrides now. -/
def outsideNote (outside : Array ThemeSlot) : String :=
  match outside.toList with
  | [] => ""
  | [sl] => s!"{sl.key} was edited outside the designer: its line in the theme file is kept, \
      as an override"
  | sl :: _ =>
    s!"{outside.size} slots were edited outside the designer ({sl.key}, …): their lines in the \
      theme file are kept, as overrides"

/-- `AppMsg.themeRecipe`: the recipe of the designer for the theme of digest `key` arrived. It is
taken when that theme is still the theme in use and the designer has no recipe yet. Else it is
dropped, because a newer job, issued by `kick`, prepares the correct recipe.

When the recipe is taken, the edits made in that time are applied in order, and a Save asked for in
that time is made. The hint row says one time which slots the theme file had edited outside the
designer. When the designer is not the active tab, the answer is dropped, and `kick` asks again when
the designer is the active tab. -/
def recipeMsg (s : State) (key : UInt64) (r : ThemeRecipe) (outside : Array ThemeSlot) :
    State × Array Cmd :=
  let forget (te : ThemeEditorState) : ThemeEditorState :=
    if te.recipeWant? == some key then { te with recipeWant? := none } else te
  if s.cur.kind != .themeEditor then
    (s.mapAllDocs fun d => if d.kind != .themeEditor then d else
      { d with themeEd := forget d.themeEd }, #[]) else
  let te := forget s.cur.themeEd
  let s := s.setThemeEd te
  if key != ThemePreview.specHash s.themeSpec || s.recipeNow?.isSome then (s, #[]) else
  let s := s.setThemeEd
    { te with recipe? := some r, env? := some (ThemeRecipe.env r r.mode), recipeFor := key,
              saveWanted := false }
  -- the edits made while it was prepared, in order (a heavier one through the recipe job, the
  -- rest after it)
  let (s, cmds) := s.drainPending
  let waiting := s.cur.themeEd.work?.isSome
  let (s, cmds) := if te.saveWanted && waiting then
      (s.setThemeEd { s.cur.themeEd with saveWanted := true }, cmds)
    else if te.saveWanted then
      let (s, c) := s.saveThemeEd; (s, cmds ++ c) else (s, cmds)
  let n := te.pending.size
  let parts := #[outsideNote outside,
    if n == 0 then "" else s!"recipe ready: {n} {if n == 1 then "edit" else "edits"} applied",
    if te.saveWanted then "saving theme…" else ""]
  let note := " · ".intercalate (parts.filter (!·.isEmpty)).toList
  (if note.isEmpty then s else s.hintMsg note, cmds)

/-- `AppMsg.themeWork`: the work of the recipe job for the edit asked for with `key`. It is taken
when that edit is still the edit in preparation and the theme is still the theme in use. Else it is
dropped (a theme set from outside the designer drops the edits that wait with it). Then the edits
made in that time are applied in order (`drainPending`). A Save asked for before the recipe arrived
is made after nothing waits. -/
def workMsg (s : State) (key : UInt64) (w : ThemeRecipe.Work) : State × Array Cmd :=
  if s.cur.kind != .themeEditor then (s, #[]) else
  let te := s.cur.themeEd
  match te.work? with
  | some (k, ed) =>
    if k != key then (s, #[]) else
    -- the hint that said the edit was being prepared goes with it
    let hint := if te.hint.endsWith preparing then "" else te.hint
    let s := s.setThemeEd { te with work? := none, hint }
    if s.recipeNow?.isNone || s.workKey ed != key then
      ((s.setThemeEd { s.cur.themeEd with pending := #[] }).hintMsg
        "The theme changed: the edits waiting for the edit being prepared were dropped", #[]) else
    let (s, c) := s.applyWork ed w
    let (s, c2) := s.drainPending
    let te := s.cur.themeEd
    if te.saveWanted && te.pending.isEmpty && te.work?.isNone then
      let (s, c3) := (s.setThemeEd { te with saveWanted := false }).saveThemeEd
      (s, c ++ c2 ++ c3) else
    (s, c ++ c2)
  | none => (s, #[])

/-! ### The contrast control -/

/-- The value of the contrast control now. It is the last value queued when the recipe is in
preparation, else that of the recipe, else normal (WCAG AA). -/
def contrastNow (s : State) : Contrast :=
  let te := s.cur.themeEd
  let queued := te.pending.foldl (init := none) fun acc ed =>
    match ed with
    | .contrast c => some c
    | _ => acc
  match queued, te.recipe? with
  | some c, _ => c
  | none, some r => r.contrast
  | none, none => .normal

/-- True if the designer checks and fixes against the high targets (`Contrast.high`: text 7, large
text and marks 4.5). It does not use those of WCAG AA (text 4.5, large text and marks 3). -/
def contrastHigh (s : State) : Bool := s.contrastNow == .high

/-- The contrast control's name for a value: `Normal` (WCAG AA) or `High` (AAA for text). -/
def _root_.Ideil.UI.ThemeRules.Contrast.label : Contrast → String
  | .normal => "Normal"
  | .high => "High"

/-- `C` and the Contrast control of the header: the other contrast level (`Edit.contrast`), live.
The rules solve for its targets, and the counts, the Check page and Fix judge against them. -/
def stepContrast (s : State) : State × Array Cmd :=
  let c : Contrast := if s.contrastNow == .high then .normal else .high
  let what := match c with
    | .normal => "Contrast Normal: text 4.5, large text and marks 3 (WCAG AA)"
    | .high => "Contrast High: text 7, large text and marks 4.5 (WCAG AAA for text)"
  let (s, cmds) := s.designEdit (.contrast c) s!"Contrast {c.label}"
  (if s.cur.themeEd.pending.isEmpty then s.hintMsg what else s, cmds)

/-! ### The Mode switch, the Pair view and following the macOS appearance -/

/-- `m` and the header's Mode switch: show and edit the other mode, live (`Edit.mode`). -/
def switchMode (s : State) : State × Array Cmd :=
  let m := match s.recipeNow? with
    | some r => r.mode.other
    | none => (modeOf s.themeSpec).other
  s.designEdit (.mode m) s!"Mode {if m == .light then "Light" else "Dark"}"

/-- `o`: generate the other mode again from the shown one (`Edit.generate`). -/
def generateOther (s : State) : State × Array Cmd :=
  let (s, c) := s.designEdit .generate "The other mode"
  if s.cur.themeEd.pending.isEmpty then
    (s.hintMsg "The other mode was generated from this one (z undoes it)", c) else (s, c)

/-- `M` and the header's Follow macOS control: follow the macOS appearance with this pair, or
stop (`Edit.follow`). -/
def toggleFollow (s : State) : State × Array Cmd :=
  let on := !s.themeFollow.on
  let (s, c) := s.designEdit (.follow on) "Follow macOS"
  let what := if on then "Following the macOS appearance: this pair's dark and light modes"
    else "No longer following the macOS appearance"
  (if s.cur.themeEd.pending.isEmpty then s.hintMsg what else s, c)

/-- `P` and the Pair control of the tray: the Pair view on or off. The window can have no room for
the two previews (the preview is hidden, or too narrow for two). Then the hint row says that a wider
window is necessary. The view stays on, and it shows after the window is wide enough. -/
def togglePair (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  let on := !te.pairView
  let s := s.setThemeEd { te with pairView := on, other? := if on then te.other? else none }
  let room := !s.themeRegions.other.isEmpty
  (s.hintMsg (if !on then "One preview"
    else if room then "Pair: the scene in both modes (P again: one preview)"
    else "Pair: needs a wider window to show the scene in both modes (P again: one preview)"),
    #[.redraw])

/-- The appearance of the system is now `light` (the GUI reads it, `AppMsg.appearance`). When the
theme follows the macOS appearance, the matching theme is applied, live:

* the pair of the designer in that mode. On the tab of the designer, this goes through its Mode
  switch, so its edits and its undo stay. On any other designer tab, its recipe follows;
* else the theme chosen for that appearance (`ThemeFollow`).

The title bar of the window and the web tabs follow the appearance of the theme. When the follow is
off, only the reading is kept. -/
def followSystem (s : State) (light : Bool) (force : Bool := false) : State × Array Cmd :=
  let changed := s.sysLight? != some light
  let s := { s with sysLight? := some light }
  let f := s.themeFollow
  if !f.on || !(changed || force) then (s, #[]) else
  let m : ThemeMode := if light then .light else .dark
  -- the designer's tab with the pair: its own Mode switch
  match f.get m, s.cur.kind == .themeEditor, s.recipeNow? with
  | .recipe _, true, some r => s.showMode r m
  | c, _, _ =>
    let sp := c.specIn m
    if sp == s.themeSpec then (s, #[]) else
    let old := ThemePreview.specHash s.themeSpec
    let s := s.setTheme sp
    -- a designer tab that holds this pair keeps it, in the new mode
    let s := match c with
      | .recipe r => s.mapAllDocs fun (d : EditorDoc) =>
          if d.kind != DocKind.themeEditor || d.themeEd.recipeFor != old || d.themeEd.recipe?.isNone
          then d
          else
            let r := { r with mode := m }
            { d with themeEd := { d.themeEd with recipe? := some r,
                                                 env? := some (ThemeRecipe.env r m),
                                                 recipeFor := ThemePreview.specHash sp } }
      | .spec _ => s
    (s.themeSay s!"Color theme: {sp.name} (the macOS appearance is \
      {if light then "light" else "dark"})", #[.redraw])

/-- Preferences: Follow macOS Appearance (GUI), on or off. On the tab of the designer, it is the
Follow macOS control of the designer (`toggleFollow`: this pair). In other places, the follow starts
with the pair in use when the theme in use is one. This is IDEiL Dark or Light, the pair that a
designer tab holds for it. Else it starts with the themes chosen for each appearance (Dark 2026 and
Light 2026 until one is picked, as VS Code does). The theme for the present appearance is applied
immediately.
-/
def followMacCmd (s : State) : State × Array Cmd :=
  if !s.isGui then (s.themeSay "Following the macOS appearance needs the GUI", #[]) else
  if s.cur.kind == .themeEditor then s.toggleFollow else
  if s.themeFollow.on then
    ({ s with themeFollow := { s.themeFollow with on := false } }.themeSay
      "No longer following the macOS appearance", #[]) else
  let key := ThemePreview.specHash s.themeSpec
  let held := s.docs.findSome? fun d =>
    if d.kind == DocKind.themeEditor && d.themeEd.recipeFor == key then
      d.themeEd.recipe?.filter (·.paired) else none
  let f := match ThemeSpec.recipe? s.themeSpec, held with
    | _, some r => ThemeFollow.ofPair r
    | some (r, m), none => ThemeFollow.ofPair { r with mode := m }
    | none, none => { s.themeFollow with on := true }
  let s := { s with themeFollow := f }.themeSay "Following the macOS appearance"
  match s.sysLight? with
  | some light => s.followSystem light (force := true)
  | none => (s, #[.redraw])

end State

end Ideil.UI
