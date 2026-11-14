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
* **Which side was edited.** A file written with a recipe ends with a `#@ digest` line
  (`digestLine`): a digest of its slot colours (`slotDigest`) and one of its recipe lines
  (`recipeDigest`). On load, when the slot lines still match theirs and the recipe lines do not,
  only the recipe was edited by hand: the recipe wins, the theme is derived from it and nothing
  becomes an override (`Contents.recipeEdited`). When the slot lines differ they win as overrides,
  as above; when both differ, the same, and the launch message says that both were edited
  (`Contents.bothEdited`). A file without the line (written by an older build) or with one that
  is not understood (reported as an ignored line) loads as described above; a wrong digest only
  means "edited".
* A `#@` line is rejected, by line number and with the file's one message about ignored lines,
  when it is longer than `maxRecipeLine`, holds a control, direction-changing or invisible
  character (`hostileChar`), comes after the first `maxRecipeLines` `#@` lines, or is not
  understood (`ThemeRecipe.ofLines`). The rest of the file still loads.

`ofText (toText sp (some r))` gives back `sp.complete` and the recipe `r` (names cleaned by
`cleanName`, the shown mode's name and the radius taken from `sp`), with nothing reported and no
slot edited outside, when `sp` is what `r` derives in its shown mode.

**Reading.** The file is read through the settings folder's bounded reader
(`ConfigDir.readText?`, at most `ConfigDir.themeCap` bytes; a link to a regular file is followed):
a file that is refused (not a regular file, too large) or is not UTF-8 is not used, and the
message line says so once; the default theme is used. At launch the file is read once
(`atLaunch`: the start theme, the "Custom" entry, following the appearance and the launch message).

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

/-! ### The digest line -/

/-- The 64-bit FNV-1a hash of `s`'s UTF-8 bytes: a digest that is the same in every build and on
every machine (`String.hash` is not promised to be). -/
def fnv1a64 (s : String) : UInt64 :=
  s.toUTF8.foldl (init := 0xcbf29ce484222325) fun h b => (h ^^^ b.toUInt64) * 0x100000001b3

/-- `h` as 16 lowercase hex digits. -/
def hex16 (h : UInt64) : String :=
  let d := Nat.toDigits 16 h.toNat
  String.ofList (List.replicate (16 - min 16 d.length) '0' ++ d)

/-- The digest of a theme's slot colours: every slot's key and style, in `ThemeSlot.all`'s order
(not the name or the radius, which the slot lines always give). -/
def slotDigest (sp : ThemeSpec) : String :=
  let sp := sp.complete
  hex16 (fnv1a64 (String.join (ThemeSlot.all.toList.map fun sl =>
    s!"{sl.key}={ThemeSpec.styleStr (sp.get sl)}\n")))

/-- The digest of a recipe's `#@` lines as they are printed (`ThemeRecipe.toLines`). -/
def recipeDigest (r : ThemeRecipe) : String :=
  hex16 (fnv1a64 ("\n".intercalate r.toLines.toList))

/-- The key of the digest line, `#@ digest = <slots> <recipe>`. -/
def digestKey : String := "digest"

/-- The digest line of a file with the slot lines of `sp` and the recipe lines of `r`. -/
def digestLine (sp : ThemeSpec) (r : ThemeRecipe) : String :=
  s!"#@ {digestKey} = {slotDigest sp} {recipeDigest r}"

/-- The two digests of a digest line's value: two words of 16 lowercase hex digits; `none` for
anything else. -/
def digestOf? (v : String) : Option (String × String) :=
  let ok (w : String) := w.length == 16 && w.all fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')
  match (v.splitOn " ").filter (!·.isEmpty) with
  | [a, b] => if ok a && ok b then some (a, b) else none
  | _ => none

/-- The trimmed `#@` line `t` as a digest line: `some (some d)` when it is one and understood,
`some none` when its key is the digest's but its value is not understood, `none` when it is
another line. -/
def digestLine? (t : String) : Option (Option (String × String)) :=
  match Ideil.Core.KeyValue.splitKV? (String.ofList (t.toList.drop 2)) with
  | some (k, v) => if k == digestKey then some (digestOf? v) else none
  | none => none

/-! ### Reading and writing -/

/-- A theme file as read (`ofText`). -/
structure Contents where
  /-- The theme: the slot lines' (exactly `ThemeSpec.ofText`), which win, except when only the
  recipe lines were edited (`recipeEdited`): then what the recipe derives, with the slot lines'
  name and radius. -/
  spec : ThemeSpec
  /-- The recipe, made to agree with the slot lines; `none` without the `#@ recipe 1` line. -/
  recipe : Option ThemeRecipe := none
  /-- The slots whose line disagreed with the recipe (now overrides): edited outside the designer.
  -/
  editedOutside : Array ThemeSlot := #[]
  /-- The (1-based, ascending) numbers of every ignored line: slot lines and `#@` lines. -/
  bad : Array Nat := #[]
  /-- Only the recipe lines were edited by hand (the digest line says the slot lines were not):
  the theme is the recipe's. -/
  recipeEdited : Bool := false
  /-- Both the slot lines and the recipe lines were edited by hand: the slot lines won. -/
  bothEdited : Bool := false
deriving BEq, Inhabited

/-- A file's spec, its recipe as written (not yet reconciled), its digest line's two digests and
its ignored lines (an unreadable or repeated digest line among them), without deriving anything. -/
def scanAll (t : String) : ThemeSpec × Option ThemeRecipe × Option (String × String) × Array Nat :=
  let ls := Ideil.Core.KeyValue.lines t
  let (sp, bad) := ThemeSpec.ofLinesReport ls
  -- the digest line, taken out before the recipe reader sees the lines
  let (ls', dg?, dbad) := ls.zipIdx.foldl (init := (Array.mkEmpty ls.size, none, #[]))
    fun (acc, dg?, dbad) (l, i) =>
      let t := l.trimAscii.toString
      if !t.startsWith "#@" || t.length > maxRecipeLine then (acc.push l, dg?, dbad) else
      match digestLine? t with
      | none => (acc.push l, dg?, dbad)
      | some (some d) =>
        if dg?.isSome then (acc.push "", dg?, dbad.push (i + 1)) else (acc.push "", some d, dbad)
      | some none => (acc.push "", dg?, dbad.push (i + 1))
  let (r?, rbad) := recipeOf ls'
  match r? with
  | some r => (sp, some r, dg?, (bad ++ rbad ++ dbad).qsort (· < ·))
  | none => (sp, none, none, (bad ++ rbad).qsort (· < ·))

/-- A file's spec, its recipe as written (not yet reconciled) and its ignored lines, without
deriving anything (the launch message needs only the lines). -/
def scan (t : String) : ThemeSpec × Option ThemeRecipe × Array Nat :=
  let (sp, r?, _, bad) := scanAll t
  (sp, r?, bad)

/-- The recipe `r` with the shown mode's name and the radius of the slot lines `sp` (names
cleaned): what the file's recipe is before anything is derived. -/
def withSlotNames (sp : ThemeSpec) (r : ThemeRecipe) : ThemeRecipe :=
  cleanRecipe { r.setName r.mode sp.name with radiusPx := sp.radiusPx }

/-- A theme file's text read: the slot lines, the recipe (reconciled with them, or winning when
only it was edited) and every ignored line (module doc). -/
def ofText (t : String) : Contents :=
  let (spec, r?, dg?, bad) := scanAll t
  match r? with
  | none => { spec, bad }
  | some r =>
    let slotsSame := dg?.any fun (ds, _) => ds == slotDigest spec
    let recipeSame := dg?.any fun (_, dr) => dr == recipeDigest r
    if slotsSame && recipeSame then
      -- written so by IDEiL and not edited
      { spec, recipe := some (withSlotNames spec r), bad }
    else if slotsSame then
      -- only the recipe lines were edited: the theme is the recipe's
      let r := withSlotNames spec r
      let d := r.derive r.mode
      { spec := { d with name := spec.name, radiusPx := spec.radiusPx }, recipe := some r, bad,
        recipeEdited := true }
    else
      let (r', editedOutside) := reconcile spec r
      { spec, recipe := some r', editedOutside, bad,
        bothEdited := dg?.isSome && !recipeSame }

/-- The theme of a file's text, deriving only when it must: the slot lines' theme, except when
the digest line says that only the recipe lines were edited (`ofText`'s spec, without its
reconciling). -/
def specOfText (t : String) : ThemeSpec :=
  let (spec, r?, dg?, _) := scanAll t
  match r?, dg? with
  | some r, some (ds, dr) =>
    if ds == slotDigest spec && dr != recipeDigest r then (ofText t).spec else spec
  | _, _ => spec

/-- The file's text: `sp`'s complete slot lines (`ThemeSpec.toText`, as without a recipe), then,
with a recipe, its `#@` lines (reconciled with `sp`, so that the slot lines and the recipe agree)
and the digest line (`digestLine`), written only when the reconciled recipe derives exactly the
slot lines. -/
def toText (sp : ThemeSpec) (r? : Option ThemeRecipe := none) : String :=
  let sp := sp.complete
  match r? with
  | none => sp.toText
  | some r =>
    let r' := (reconcile sp r).1
    let exact := (r'.derive r'.mode).styles == sp.styles
    Ideil.Core.KeyValue.render
      (sp.toLines ++ r'.toLines ++ (if exact then #[digestLine sp r'] else #[]))

/-- What is used in place of a theme file that is not read (`ConfigDir.readText?`'s note). -/
def unreadNote : String := "the default theme is used"

/-- The text of the theme file `f`, through the settings folder's bounded reader (at most
`ConfigDir.themeCap` bytes); a file that is refused or not UTF-8 is `none`, said once on the
message line (`unreadNote`). -/
def readText? (f : System.FilePath) : IO (Option String) :=
  ConfigDir.readText? f ConfigDir.themeCap unreadNote

/-- The theme in `f` (`specOfText`), if it can be read. -/
def read? (f : System.FilePath) : IO (Option ThemeSpec) := do
  return (← readText? f).map specOfText

/-- The contents of `f` (`ofText`), if it can be read. -/
def readContents? (f : System.FilePath) : IO (Option Contents) := do
  return (← readText? f).map ofText

/-- The launch message about a theme file's text `t` named `file`: its ignored lines (slot lines
and rejected `#@` lines), and that both its slot lines and its recipe lines were edited by hand
(the slot lines won); `none` when there is nothing to say. -/
def launchNote (file t : String) : Option String :=
  let (spec, r?, dg?, bad) := scanAll t
  let both :=
    match r?, dg? with
    | some r, some (ds, dr) => ds != slotDigest spec && dr != recipeDigest r
    | _, _ => false
  let bothNote := s!"{file}: its colour lines and its recipe lines were both edited by hand; \
    the colour lines win"
  match ThemeSpec.badLinesMessage file bad, both with
  | some m, true => some s!"{m}; {bothNote}"
  | some m, false => some m
  | none, true => some bothNote
  | none, false => none

/-- The message about the theme file's ignored lines and hand edits (`launchNote`), from a read of
its own (`none`: no file, or nothing to say). Launch reads the file once, in `atLaunch`. -/
def badLinesReport (env : Option String) (dir : Option System.FilePath) :
    IO (Option String) := do
  let some f := pathIn env dir | return none
  let some t ← readText? f | return none
  return launchNote (f.fileName.getD f.toString) t

/-- `(start, custom)` for an `IDEIL_THEME` value and the theme file's spec `file?`: the theme to
start with (`none` = the built-in default, which each shell resolves) and the file's spec (the
"Custom (theme.conf)" entry). -/
def chooseOf (env : Option String) (file? : Option ThemeSpec) :
    Option ThemeSpec × Option ThemeSpec :=
  match env with
  | some "off" | some "dark" => (none, file?)
  | some "light" => (some ThemeSpec.light, file?)
  | _ => (file?, file?)

/-- `chooseOf` for an `IDEIL_THEME` value, the theme file of `env` in the settings directory
`dir` read (`read?`). -/
def choose (env : Option String) (dir : Option System.FilePath) :
    IO (Option ThemeSpec × Option ThemeSpec) := do
  let file ← match pathIn env dir with
    | some f => read? f
    | none => pure none
  return chooseOf env file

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

/-- Write `sp` and its recipe `r` to the theme file (`saveWith`). -/
def saveRecipe (sp : ThemeSpec) (r : ThemeRecipe) : IO (Bool × String) := saveWith sp (some r)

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

/-- The file's recipe when the file (its contents `c?`) has one and its slot lines are `sp`'s (a
theme saved unchanged keeps its design), else none: `designerRecipe`'s first case. -/
def keptRecipe (sp : ThemeSpec) (c? : Option Contents) : Option ThemeRecipe :=
  c?.bind fun c => if c.spec.complete.styles == sp.complete.styles then c.recipe else none

/-- The recipe a save of `sp` from outside the designer writes, from the file's contents `c?`:
the one the designer would open with and save (`designerRecipe`), so that every save of the theme
writes what the designer's Save writes. -/
def saveRecipeFor (sp : ThemeSpec) (c? : Option Contents) : ThemeRecipe :=
  (designerRecipe sp c?).1

/-- Preferences: Save Theme when no designer tab holds the recipe of `sp`: `sp` and the recipe the
designer would save (`saveRecipeFor`, from the file as it is: its own recipe when its slot lines
are `sp`'s, else a fit, off the main thread); `(false, "")` with no theme file. -/
def save (sp : ThemeSpec) : IO (Bool × String) := do
  let some f ← path | return (false, "")
  let c? ← try readContents? f catch _ => pure none
  return (← ConfigDir.writeText f (toText sp (some (saveRecipeFor sp c?))), f.toString)

/-- The theme designer's Save: `sp` with the designer's recipe (`saveRecipe`), or, without one,
exactly `save` (the file of `path`; with `IDEIL_THEME=off`, or while `disabled`, nothing is written
and the answer is `(false, "")`, which the hint row reports as "Theme not saved (no theme file
…)"). -/
def saveHome (sp : ThemeSpec) (r? : Option ThemeRecipe := none) : IO (Bool × String) :=
  match r? with
  | some r => saveRecipe sp r
  | none => save sp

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

/-- `followOf` for a theme file's text `t`: the file is read with its recipe only when its `#@`
lines say it follows. -/
def followOfText (start? : Option ThemeSpec) (t : String) : ThemeFollow :=
  if start?.isNone then {} else
  let (_, r?, _) := scan t
  if !r?.any (·.follow) then {} else followOf start? (some (ofText t))

/-- `followOf` for the theme file in use, from a read of its own (`followOfText`). Launch reads
the file once, in `atLaunch`. -/
def loadFollow (start? : Option ThemeSpec) : IO ThemeFollow := do
  if start?.isNone then return {}
  let some f ← path | return {}
  let some t ← readText? f | return {}
  return followOfText start? t

/-- What launch takes from the theme file, read once (`atLaunch`). -/
structure AtLaunch where
  /-- The theme to start with (`chooseOf`; `none`: the built-in default). -/
  start? : Option ThemeSpec := none
  /-- The file's theme, the "Custom (theme.conf)" entry. -/
  custom? : Option ThemeSpec := none
  /-- Following the macOS appearance (`followOfText`). -/
  follow : ThemeFollow := {}
  /-- The launch message about the file (`launchNote`); a file that is not read says so through
  `ConfigDir.takeNotes` instead. -/
  message? : Option String := none
  deriving Inhabited

/-- `AtLaunch` for an `IDEIL_THEME` value `env`, the theme file `f?` and its text `t?` (pure). -/
def atLaunchOf (env : Option String) (f? : Option System.FilePath) (t? : Option String) :
    AtLaunch :=
  let file? := t?.map specOfText
  let (start?, custom?) := chooseOf env file?
  match f?, t? with
  | some f, some t =>
    { start?, custom?, follow := followOfText start? t,
      message? := launchNote (f.fileName.getD f.toString) t }
  | _, _ => { start?, custom? }

/-- The theme file at launch, read once through the bounded reader (`readText?`): the start theme,
the "Custom" entry, following the appearance and the launch message (`atLaunchOf`). -/
def atLaunch : IO AtLaunch := do
  let env ← themeEnv
  let f? := pathIn env (← ConfigDir.dir)
  let t? ← match f? with
    | some f => readText? f
    | none => pure none
  return atLaunchOf env f? t?

end Ideil.Project.ThemeFile
