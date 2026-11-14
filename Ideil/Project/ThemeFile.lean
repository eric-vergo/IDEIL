/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Core.Invisible
import Ideil.UI.ThemeRecipe
import Ideil.Project.ConfigDir

/-!
# Theme file

`~/.config/ideil/theme.conf` holds a `ThemeSpec` in the text format of `ThemeSpec.toLines`.
`IDEIL_THEME` picks the start theme:

* unset: the file if it exists, else the built-in default theme;
* `off`: the built-in default theme, no file is read (the pty harness default);
* `dark` / `light`: that preset (the file, if any, is still offered as "Custom");
* anything else: a path to read instead of the default file (and to save to).

The built-in default is `none`: each shell then picks its own variant (`State.darkPreset`: Dark
2026 in the GUI, its terminal variant on a full-colour terminal, Dark+ on a 256-colour one, the
16-colour tokens otherwise). Read synchronously at launch (`initialState`); saved by the shell's
`Cmd.io (.saveTheme spec)` job.

## The recipe

A theme made in the designer also has a recipe (`ThemeRecipe`: seeds, controls, overrides, pins,
links, the light and dark pair). The file keeps it as `#@` lines after the slot lines
(`ThemeRecipe.toLines`), which older builds skip as comments; the slot lines are written out in
full as before and stay authoritative:

* `toText sp (some r)` writes `sp`'s slot lines, then `r`'s `#@` lines; `toText sp none` is the
  file of today.
* A recipe made in both modes (a light and dark pair, `ThemeRecipe.paired`) keeps both modes'
  overrides and says so with `#@ pair = on`; `#@ follow = on` when the theme follows the macOS
  appearance. A recipe of one mode writes neither line, so its file is as before; the slot lines
  are the shown mode's.
* `ofText` reads both (`Contents`). Without the `#@ recipe 1` line the file has no recipe and its
  `#@` lines are comments, exactly as before. A slot line that disagrees with what the recipe
  derives becomes an override (`ThemeRecipe.exactify`, seeds kept) and its slot is listed as
  edited outside (`Contents.editedOutside`): the slot line wins.
* A `#@` line is rejected, by line number and with the file's one message about ignored lines,
  when it is longer than `maxRecipeLine`, holds a control, direction-changing or invisible
  character (`hostileChar`), comes after the first `maxRecipeLines` `#@` lines, or is not
  understood (`ThemeRecipe.ofLines`). The rest of the file still loads.

`ofText (toText sp (some r))` gives back `sp.complete` and the recipe `r` (names cleaned by
`cleanName`, the shown mode's name and the radius taken from `sp`), with nothing reported and no
slot edited outside, when `sp` is what `r` derives in its shown mode.

## References

* `docs/THEMES.md`: the theme file format.
-/

namespace Ideil.Project.ThemeFile

open Ideil.UI

/-- The file to read and save: `IDEIL_THEME`'s path, else `theme.conf` in the settings
directory `dir` (`ConfigDir.dir`); `none` with `IDEIL_THEME=off` or no directory. -/
def pathIn (env : Option String) (dir : Option System.FilePath) : Option System.FilePath :=
  ConfigDir.resolveIn env dir "theme.conf" (defaultWords := ["light", "dark"])

/-- `pathIn` in the default directory of `$HOME` (`~/.config/ideil/theme.conf`). -/
def pathFor (env home : Option String) : Option System.FilePath :=
  ConfigDir.resolve env home "theme.conf" (defaultWords := ["light", "dark"])

/-- Set by the test executables: the theme file is never read or written (as
`IDEIL_THEME=off`, and the editor's Save has nowhere to write). -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

/-- `IDEIL_THEME`, or `off` while `disabled`. -/
def themeEnv : IO (Option String) := do
  if ← disabled.get then return some "off"
  IO.getEnv "IDEIL_THEME"

/-- The theme file in use (`none`: off, or `disabled` is set); see `pathFor`. -/
def path : IO (Option System.FilePath) := do
  return pathIn (← themeEnv) (← ConfigDir.dir)

/-! ### The recipe lines -/

/-- The longest `#@` line read, in characters (trimmed); a longer one is rejected. A complete
recipe line is under 100 characters, a name at most `maxName`. -/
def maxRecipeLine : Nat := 512

/-- The most `#@` lines read; the ones after them are rejected. A complete recipe of both modes
has at most about 800 lines (a seed per line, an override per slot and mode, pins and links). -/
def maxRecipeLines : Nat := 4096

/-- The longest theme name the recipe keeps, in characters. -/
def maxName : Nat := 256

/-- A character a `#@` line may not hold: a control character (C0, DEL, C1), or a character every
name shows marked (`Ideil.Core.Invisible.isFlagged`: the bidirectional controls and the characters
that show as nothing or a blank, the line and paragraph separators among them). -/
def hostileChar (c : Char) : Bool :=
  let n := c.toNat
  n < 0x20 || (0x7F ≤ n && n ≤ 0x9F) || Ideil.Core.Invisible.isFlagged c

/-- A theme name as the recipe keeps it: without `hostileChar`s, at most `maxName` characters,
trimmed (so that its `#@` line reads back the same). -/
def cleanName (n : String) : String :=
  (String.ofList ((n.toList.filter (!hostileChar ·)).take maxName)).trimAscii.toString

/-- The recipe with both names cleaned (`cleanName`). -/
def cleanRecipe (r : ThemeRecipe) : ThemeRecipe :=
  { r with nameDark := cleanName r.nameDark, nameLight := cleanName r.nameLight }

/-- The recipe of a file's lines and the (1-based, ascending) numbers of its rejected `#@` lines:
`ThemeRecipe.ofLines` on the lines left after the hostile ones (too long, a `hostileChar`, past
`maxRecipeLines`) are set aside, names cleaned. Without the header line: no recipe and no
rejected line (the `#@` lines are comments, as in older builds). -/
def recipeOf (ls : Array String) : Option ThemeRecipe × Array Nat := Id.run do
  let ls := Ideil.Core.KeyValue.dropBom ls
  let mut kept : Array String := Array.mkEmpty ls.size
  let mut hostile : Array Nat := #[]
  let mut n := 0
  for l in ls do
    let t := l.trimAscii.toString
    if !t.startsWith "#@" then
      kept := kept.push ""
    else
      n := n + 1
      if n > maxRecipeLines || t.length > maxRecipeLine || t.any hostileChar then
        hostile := hostile.push (kept.size + 1)
        kept := kept.push ""
      else
        kept := kept.push t
  let (r?, bad) := ThemeRecipe.ofLines kept
  match r? with
  | some r => return (some (cleanRecipe r), (hostile ++ bad).qsort (· < ·))
  | none => return (none, #[])

/-- The recipe made to agree with the slot lines `sp`, and the slots that disagreed. The shown
mode's name and the radius are `sp`'s; every slot whose derived style in the shown mode differs from
`sp`'s becomes an override (`ThemeRecipe.exactify`, no links inferred, seeds and the other mode
kept), until the recipe derives `sp` (a few passes at most: an override of a surface can move a
slot solved on it). -/
def reconcile (sp : ThemeSpec) (r : ThemeRecipe) : ThemeRecipe × Array ThemeSlot := Id.run do
  let sp := sp.complete
  let m := r.mode
  let mut r := cleanRecipe { r.setName m sp.name with radiusPx := sp.radiusPx }
  let differs (r : ThemeRecipe) : Array ThemeSlot :=
    let d := r.derive m
    ThemeSlot.all.filter fun sl => d.get sl != sp.get sl
  let edited := differs r
  if edited.isEmpty then return (r, #[])
  for _ in [0:4] do
    r := r.exactify sp m false
    if (differs r).isEmpty then break
  return (r, edited)

/-! ### Reading and writing -/

/-- A theme file as read (`ofText`). -/
structure Contents where
  /-- The theme of the slot lines (exactly `ThemeSpec.ofText`); they always win. -/
  spec : ThemeSpec
  /-- The recipe, made to agree with the slot lines; `none` without the `#@ recipe 1` line. -/
  recipe : Option ThemeRecipe := none
  /-- The slots whose line disagreed with the recipe (now overrides): edited outside the designer.
  -/
  editedOutside : Array ThemeSlot := #[]
  /-- The (1-based, ascending) numbers of every ignored line: slot lines and `#@` lines. -/
  bad : Array Nat := #[]
deriving BEq, Inhabited

/-- A file's spec, its recipe as written (not yet reconciled) and its ignored lines, without
deriving anything (the launch message needs only the lines). -/
def scan (t : String) : ThemeSpec × Option ThemeRecipe × Array Nat :=
  let ls := Ideil.Core.KeyValue.lines t
  let (sp, bad) := ThemeSpec.ofLinesReport ls
  let (r?, rbad) := recipeOf ls
  (sp, r?, (bad ++ rbad).qsort (· < ·))

/-- A theme file's text read: the slot lines, the recipe (reconciled with them) and every ignored
line (module doc). -/
def ofText (t : String) : Contents :=
  let (spec, r?, bad) := scan t
  match r? with
  | none => { spec, bad }
  | some r =>
    let (r, editedOutside) := reconcile spec r
    { spec, recipe := some r, editedOutside, bad }

/-- The file's text: `sp`'s complete slot lines (`ThemeSpec.toText`, as without a recipe), then,
with a recipe, its `#@` lines (reconciled with `sp`, so that the slot lines and the recipe agree).
-/
def toText (sp : ThemeSpec) (r? : Option ThemeRecipe := none) : String :=
  let sp := sp.complete
  match r? with
  | none => sp.toText
  | some r => Ideil.Core.KeyValue.render (sp.toLines ++ (reconcile sp r).1.toLines)

/-- The spec in `f`, if it can be read. -/
def read? (f : System.FilePath) : IO (Option ThemeSpec) := do
  return (← ConfigDir.readText? f).map ThemeSpec.ofText

/-- The contents of `f` (`ofText`), if it can be read. -/
def readContents? (f : System.FilePath) : IO (Option Contents) := do
  return (← ConfigDir.readText? f).map ofText

/-- The message about the theme file's ignored lines, slot lines and rejected `#@` lines, once at
launch (`none`: no file, or every line read). -/
def badLinesReport (env : Option String) (dir : Option System.FilePath) :
    IO (Option String) := do
  let some f := pathIn env dir | return none
  try
    unless ← Ideil.Rt.IO.fileExists f do return none
    let (_, _, bad) := scan (← Ideil.Rt.IO.readFile f)
    return ThemeSpec.badLinesMessage (f.fileName.getD f.toString) bad
  catch _ => return none

/-- `(start, custom)` for an `IDEIL_THEME` value: the theme to start with (`none` = the
built-in default, which each shell resolves) and the file's spec (the "Custom (theme.conf)"
entry). -/
def choose (env : Option String) (dir : Option System.FilePath) :
    IO (Option ThemeSpec × Option ThemeSpec) := do
  let file ← match pathIn env dir with
    | some f => read? f
    | none => pure none
  match env with
  | some "off" | some "dark" => return (none, file)
  | some "light" => return (some ThemeSpec.light, file)
  | _ => return (file, file)

/-- `choose` with the process environment. -/
def load : IO (Option ThemeSpec × Option ThemeSpec) := do
  choose (← themeEnv) (← ConfigDir.dir)

/-- The contents of the theme file in use (`path`); `none` when there is none or it cannot be
read. -/
def loadContents : IO (Option Contents) := do
  let some f ← path | return none
  readContents? f

/-- Write `sp`, and the recipe `r?` if any (`toText`), to the theme file; `false` when there is
none (`IDEIL_THEME=off`, or `disabled`) or the write failed. -/
def saveWith (sp : ThemeSpec) (r? : Option ThemeRecipe) : IO (Bool × String) := do
  let some f ← path | return (false, "")
  return (← ConfigDir.writeText f (toText sp r?), f.toString)

/-- The recipe a save of `sp` keeps from the file's contents `c?`: the file's recipe when the file
has one and its slot lines are `sp`'s (a theme saved unchanged keeps its design), else none. -/
def keptRecipe (sp : ThemeSpec) (c? : Option Contents) : Option ThemeRecipe :=
  c?.bind fun c => if c.spec.complete.styles == sp.complete.styles then c.recipe else none

/-- Write `sp` to the theme file (`saveWith`), keeping the file's recipe only when its slot lines
are already `sp`'s (`keptRecipe`): a theme never edited in the designer gets no recipe, and saving
the file's own theme again does not lose the design it was made with. -/
def save (sp : ThemeSpec) : IO (Bool × String) := do
  let some f ← path | return (false, "")
  let c? ← try readContents? f catch _ => pure none
  return (← ConfigDir.writeText f (toText sp (keptRecipe sp c?)), f.toString)

/-- Write `sp` and its recipe `r` to the theme file (`saveWith`). -/
def saveRecipe (sp : ThemeSpec) (r : ThemeRecipe) : IO (Bool × String) := saveWith sp (some r)

/-- The theme designer's Save: `sp` with the designer's recipe (`saveRecipe`), or, without one,
exactly `save` (the file of `path`; with `IDEIL_THEME=off`, or while `disabled`, nothing is written
and the answer is `(false, "")`, which the hint row reports as "Theme not saved (no theme file
…)"). -/
def saveHome (sp : ThemeSpec) (r? : Option ThemeRecipe := none) : IO (Bool × String) :=
  match r? with
  | some r => saveRecipe sp r
  | none => save sp

/-- The recipe the theme designer edits for the theme in use `sp`, and the slots edited outside
it: the theme file's (its contents `c?`) when the file has a recipe and its slot lines are `sp`'s,
with the slots whose line disagreed with it (`Contents.editedOutside`); the file's recipe shown in
its other mode when it is a pair and `sp` is that mode (the theme follows the macOS appearance, or
the mode was switched); else `ThemeSpec.designRecipe sp` (a recipe-native preset's own, or a fit)
and none. -/
def designerRecipe (sp : ThemeSpec) (c? : Option Contents)
    (contrast? : Option ThemeRules.Contrast := none) : ThemeRecipe × Array ThemeSlot :=
  match c? with
  | some c =>
    match c.recipe with
    | some r =>
      if c.spec.complete.styles == sp.complete.styles then (r, c.editedOutside)
      else if r.paired && (r.derive r.mode.other).styles == sp.complete.styles then
        ({ r with mode := r.mode.other }, #[])
      else (sp.designRecipe contrast?, #[])
    | none => (sp.designRecipe contrast?, #[])
  | none => (sp.designRecipe contrast?, #[])

/-- Following the macOS appearance at launch, from the theme file's contents `c?` and the start
theme `start?`: on with the file's pair when the file is the start theme and its recipe is a pair
that follows (`#@ follow = on`), else off. -/
def followOf (start? : Option ThemeSpec) (c? : Option Contents) : ThemeFollow :=
  match start?, c? with
  | some sp, some c =>
    match c.recipe with
    | some r =>
      if r.follow && r.paired && c.spec.complete.styles == sp.complete.styles then
        ThemeFollow.ofPair r else {}
    | none => {}
  | _, _ => {}

/-- `followOf` for the theme file in use: the file is read with its recipe (one derive) only when
its `#@` lines say it follows. -/
def loadFollow (start? : Option ThemeSpec) : IO ThemeFollow := do
  if start?.isNone then return {}
  let some f ← path | return {}
  let some t ← ConfigDir.readText? f | return {}
  let (_, r?, _) := scan t
  if !r?.any (·.follow) then return {}
  return followOf start? (some (ofText t))

end Ideil.Project.ThemeFile
