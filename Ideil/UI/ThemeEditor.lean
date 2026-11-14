/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Keys

/-!
# The theme designer tab

"Preferences: Color Theme Editor" (`openThemeEditor`) opens a read-only tab of kind
`DocKind.themeEditor` labelled `Color Theme`: the theme designer, "preview first". Its buffer holds
one line per `ThemeSlot` (`ThemeSlot.all`, the slot keys), so the cursor line and `Ln N` are the
selected slot; the designer's own state is `EditorDoc.themeEd` (`ThemeEditorState`).

The regions (`ThemeEditor/Layout.lean`), drawn in cells for every front end:

* the header (`ThemeEditor/Header.lean`): toolbar, theme name, mode and counts; the page pills
  with their `●` and `✗` counts;
* the list column (`ThemeEditor/List.lean`): the page's rows; the selection's card under its row
  (`ThemeEditor/Card.lean`);
* the preview (`ThemeEditor/Preview.lean`): a built-in scene drawn by the app's own code
  (`Ideil/UI/Scene.lean`), copied from the cache that `ThemePreview.kick` fills at the end of each
  reducer step; the reach of the selection underlined; the probe line under it;
* the tray (`ThemeEditor/Tray.lean`): seeds and the ladder; the hint row.

The keys and the mouse are in `ThemeEditor/Keys.lean`; the edits (recipe, re-derive, undo) in
`ThemeEditor/Edit.lean`; the pages and counts in `ThemeEditor/Pages.lean`. Every edit re-themes
the whole window live (`State.setTheme`); Cancel restores the theme the designer opened with. The
designer raises no toast: its messages are on its hint row.

## References

* `docs/decisions/WP3-U10b-theme-editor.md`: the theme editor.
* `docs/decisions/WP4-W5-theme-mouse.md`: the theme editor by mouse.
* `docs/decisions/WP7-TH5-designer.md`: the designer in cells.
* `docs/decisions/WP7-TH6-pixel-chrome.md`: the designer in pixels.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace ThemeEditor

/-- The theme sample's text (`tests/fixtures/theme_sample.lean`; a unit test keeps them equal):
the workbench scene's editor shows it. -/
def sampleText : String :=
"/-- Adding zero changes nothing. -/
@[simp] theorem add_zero' (n : Nat) : n + 0 = n := by
  rfl

-- a line comment
def greet (name : String) : String :=
  s!\"Hello, {name}!\"

def answer : Nat := 42
def letter : Char := 'x'

theorem comm (a b : Nat) : a + b = b + a := by
  sorry

def broken : Nat := oops
#eval greet \"world\"
"

/-- The sample's canned diagnostics: a warning on `comm`, an error on `oops`. -/
def sampleDiags : Array Diag := #[
  { start := ⟨11, 8⟩, stop := ⟨11, 12⟩, severity := .warning,
    message := "declaration uses 'sorry'" },
  { start := ⟨14, 20⟩, stop := ⟨14, 24⟩, severity := .error,
    message := "unknown identifier 'oops'" }]

/-- The sample's canned goals (`n : Nat ⊢ n + 0 = n`, with spans). -/
def sampleGoals : UIGoals := { goals := #[{
  hyps :=
    #[{ names := #["n"], type := "Nat",
        typeSpans := #[#[{ start := 0, stop := 3, kind := "const", name? := some "Nat" }]] }],
  type := "n + 0 = n",
  typeSpans :=
    #[#[{ start := 0, stop := 1, kind := "local" }, { start := 4, stop := 5, kind := "literal" },
                   { start := 8, stop := 9, kind := "local" }]] }] }

/-- Draw the theme designer into the editor's area. `drawRow` (`View.drawEditorRow`) is not used:
the preview is the scene's own frame from the cache. -/
def draw (scr : Screen) (s : State) (l : Layout)
    (_drawRow : Screen → State → Layout → Nat → Screen) : Screen := Id.run do
  let th := s.theme
  let a := area l
  if a.w == 0 || a.h == 0 then return scr
  let mut scr := scr
  for r in [0:a.h] do scr := scr.fill (a.y + r) a.x a.w { ch := ' ', style := th.editor }
  let rg := s.themeRegions l
  scr := drawHeader scr s rg
  scr := drawList scr s rg
  scr := drawCard scr s rg
  scr := drawPreview scr s rg
  scr := drawOther scr s rg
  scr := drawProbe scr s rg
  scr := drawTray scr s rg
  scr := drawHint scr s rg
  -- the picker box
  if let (some p, some r) := (s.cur.themeEd.picker, pickerRect s l) then
    scr := p.draw s.cur.themeEd.flagsCol scr th r.x r.y r.w r.h
  return scr

/-- GUI: the picker's rounded outline. -/
def decos (s : State) (l : Layout) : Array Deco :=
  match pickerRect s l with
  | some r =>
    if r.isEmpty then #[] else #[.box r.x r.y r.w r.h s.theme.borderLine s.theme.radiusPx .all]
  | none => #[]

/-- Whether the cell is a click target of the designer (the GUI's pointing hand): the picker's
controls, a toolbar button, a page pill, a selectable row, a place of the preview with a slot to
select, a seed chip. With pixel chrome the pointer's point (`hoverPt`) decides where the cell does
not: the place of the composed preview, and the row of the list scrolled by part of a row. -/
def clickable (s : State) (col row : Nat) : Bool :=
  if s.cur.kind != .themeEditor || s.overlay.isSome then false else
  let l := layout s
  let rg := s.themeRegions l
  match pickerRect s l with
  | some r => r.contains col row && Picker.clickable (col - r.x) (row - r.y)
  | none =>
    match previewAt? s col row s.hoverPt l with
    | some (x, y) => ((markAt? s x y).bind (pick? ·)).isSome
    | none =>
    let lrow := s.listRowAt rg col row s.hoverPt l
    if rg.toolbar.contains col row then
      let dx := col - rg.toolbar.x
      (tools s rg.toolbar.w).any (fun (x, label, _) => x ≤ dx && dx < x + label.length) ||
        (headerCtls s rg.toolbar.w).any fun (x, w, c) =>
          x ≤ dx && dx < x + w && c != .mode (shownMode s)
    else if rg.pages.contains col row then
      let dx := col - rg.pages.x
      (1 ≤ dx && dx < 1 + (filterField s rg.pages.w).1) ||
        (pills s rg.pages.w).any fun (x, w, _) => x ≤ dx && dx < x + w
    else if rg.list.contains col row then
      !((cardRect? s rg).any (·.contains col lrow)) &&
        match (pageRows s.cur.themeEd s.cur.themeEd.page)[listTop s rg + (lrow - rg.list.y)]? with
        | some (.check _) | some (.checkOn _) | some .controls => true
        | r? => (r?.bind (·.sel?)).isSome
    else if rg.tray.contains col row then
      let dx := col - rg.tray.x
      (chips rg.tray.w).any (fun (r, x, sd) =>
        r == row - rg.tray.y && x ≤ dx && dx < x + sd.label.length + 3) ||
      (pairCtl rg.tray.w).any fun (x, label) =>
        row - rg.tray.y == 2 && x ≤ dx && dx < x + label.length
    else false

end ThemeEditor

end Ideil.UI
