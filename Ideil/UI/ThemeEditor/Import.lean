/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Tray
import Ideil.UI.FileTree

/-!
# The theme designer's import preview

An imported VS Code color theme (`AppJob.importTheme`, `Project.ThemeImport`) is shown before it is
accepted. `startImport` makes it the theme in use, so the preview shows it (and the window, as the
Color Theme pick of VS Code previews a theme). It records the theme that it replaced
(`ThemeEditorState.importing?`). The header shows Accept and Cancel and what the import counted. The
hint row says what Enter and Esc do.

* `acceptImport` (Enter, Accept): the imported theme becomes the edited theme, and the theme that it
  replaced goes on the undo history. The recipe job fits its recipe, off the main thread
  (`ThemePreview.kick` issues it, because the designer has no recipe for this theme), as for any
  theme set from outside the designer. Nothing is saved until Save.
* `cancelImport` (Esc, Cancel): the theme that it replaced, as it was. The recipe, undo history and
  all other parts of the designer were not touched.

When the import is shown, the recipe job is not issued and the designer refuses edits. Only the keys
that view act (pages, rows, scenes, steps). A theme set from outside in this time (a preset picked)
ends the import (`ThemePreview.kick`). When the user closes the tab of the designer, the import is
canceled.
-/

namespace Ideil.UI

open ThemeRules

namespace State

/-- The line of the hint row when an imported theme is shown (the toolbar shows the counts). -/
def importHint (r : ThemeImportReport) : String :=
  s!"Previewing \"{r.name}\" from {r.file}: Enter accepts, Esc cancels (the theme stays as it was)"

/-- Shows the imported theme `sp` (its counts `r`) in the preview of the designer, live, before it
is accepted. A second import when one is shown replaces it, and keeps the theme that the first
import replaced. -/
def startImport (s : State) (sp : ThemeSpec) (r : ThemeImportReport) : State × Array Cmd :=
  let te := s.cur.themeEd
  let prev := (te.importing?.map (·.prev)).getD s.themeSpec
  let s := (s.setTheme sp).setThemeEd
    { te with importing? := some { spec := sp, report := r, prev }, picker := none,
              cardOpen := false, step? := none, hint := importHint r }
  (s, #[.redraw])

/-- Accepts the imported theme. It becomes the edited theme, and the recipe job fits its recipe
(module doc).
-/
def acceptImport (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.importing? with
  | none => (s, #[])
  | some v =>
    -- the theme it replaced, with its recipe when the designer held it, goes on the undo history
    let prevRecipe := if te.recipeFor == ThemePreview.specHash v.prev then te.recipe? else none
    let s := s.setThemeEd
      { te with importing? := none, recipe? := none, env? := none, recipeWant? := none,
                pending := #[], saveWanted := false, fitAsked := false, lastChanged := #[],
                undo := te.undo.push { spec := v.prev, recipe? := prevRecipe }, redo := #[] }
    let (s, c) := s.applyTheme v.spec
    (s.themeSay s!"Imported \"{v.report.name}\": its recipe is being fitted (Ctrl-S saves it, \
      z undoes the import)", c ++ #[.redraw])

/-- Cancels the import: the theme that it replaced, as it was (module doc). -/
def cancelImport (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.importing? with
  | none => (s, #[])
  | some v =>
    let s := (s.setTheme v.prev).setThemeEd { te with importing? := none }
    (s.hintMsg s!"Import of \"{v.report.name}\" cancelled: the theme is as it was", #[.redraw])

/-- A key when an imported theme is shown:

* Enter accepts, and Esc cancels;
* the keys that view (`↑` `↓`, pages, scenes, `v`) and the chords that the designer leaves to the
  key map act as always (`none`: continue to the keys of the designer);
* each other letter and Ctrl-S only say what to do. -/
def importKey? (s : State) (k : Ideil.Term.Key) (m : Ideil.Term.Mods) :
    Option (State × Array Cmd) :=
  if s.cur.themeEd.importing?.isNone then none else
  let say := some (s.hintMsg "Enter accepts the imported theme, Esc cancels it", #[])
  match k with
  | .enter => some s.acceptImport
  | .esc => some s.cancelImport
  | .ctrl 's' => say
  | .char c =>
    if m.ctrl || m.alt || ('1' ≤ c && c ≤ '9') || "[]sSv".contains c then none else say
  | _ => none

/-- The hint for a press that the import preview does not take (only the toolbar and the page pills
act when an imported theme is shown). -/
def importPressHint (s : State) : State :=
  s.hintMsg "Enter or Accept accepts the imported theme, Esc or Cancel cancels it"

/-- Where a theme file pick starts: the workspace root, else the directory IDEiL was started in. -/
def themePickDir (s : State) : System.FilePath :=
  if !s.tree.root.toString.isEmpty then s.tree.root
  else if s.tree.cwd.toString.isEmpty then "/" else s.tree.cwd

/-- Preferences: Import VS Code Color Theme… (and `I` in the designer): the native Open panel, or
the path prompt where there is none (`PickKind.themeImport`). The file is read off the main thread
(`AppJob.importTheme`). -/
def importThemePick (s : State) : State × Array Cmd :=
  (s.themeSay "Import: choose a VS Code colour theme file (.json)",
    #[.io (.pickPath .themeImport s.themePickDir)])

/-- Preferences: Export Color Theme for VS Code… (and `E` in the designer): the path prompt (no
shell has a native save panel, so `PickKind.themeExport` is answered `unsupported`). Its query is a
file name made from the name of the theme. Enter writes it (`AppJob.exportTheme`). -/
def exportThemePrompt (s : State) : State × Array Cmd :=
  (s, #[.io (.pickPath .themeExport s.themePickDir)])

/-- `AppMsg.themeExported`: what the export did, on the designer's hint row or the message line. -/
def themeExportedMsg (s : State) (msg : String) : State × Array Cmd := (s.themeSay msg, #[])

/-- The question before an export replaces the color theme at `p`: `… already exists. Replace it?`,
`[Replace] [Cancel]`, with Cancel selected, as each question that destroys something starts (the
message line also says it). `link` means that `p` is a symbolic link to a theme. The export replaces
the link by the new file, and leaves the file that the link refers to as it is. -/
def themeExportAskDialog (p : System.FilePath) (link : Bool) : Dialog :=
  let name := String.ofList ((p.fileName.getD p.toString).toList.filter fun c =>
    c.toNat ≥ 0x20 && !Ideil.Core.Invisible.isFlagged c)
  { title := "Export Color Theme for VS Code",
    body := #[s!"{name} already exists. Replace it?"] ++
      (if link then #["It is a symbolic link: the link is replaced by the new file, and the file",
        "it points to is left as it is."] else #["The new theme takes its place."]),
    buttons := #[("Replace", .exportTheme p), ("Cancel", .cancel)], sel := 1 }

/-- `AppMsg.themeExportAsk`: asks before it replaces the color theme at `p`
(`themeExportAskDialog`). -/
def themeExportAskMsg (s : State) (p : System.FilePath) (link : Bool) : State :=
  let d := themeExportAskDialog p link
  (s.withMessage (d.body.getD 0 "")).openDialog d

end State

end Ideil.UI
