/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Keys

/-!
# The theme designer tab

"Preferences: Color Theme Editor" (`openThemeEditor`) opens a read-only tab of kind
`DocKind.themeEditor`, labeled `Color Theme`. This is the theme designer, "preview first". Its
buffer holds one line for each `ThemeSlot` (`ThemeSlot.all`, the slot keys), so the cursor line and
`Ln N` are the selected slot. The own state of the designer is `EditorDoc.themeEd`
(`ThemeEditorState`).

The regions (`ThemeEditor/Layout.lean`), drawn in cells for each front end:

* the header (`ThemeEditor/Header.lean`): toolbar, theme name, mode and counts, and the page pills
  with their `●` and `✗` counts;
* the list column (`ThemeEditor/List.lean`): the rows of the page, and the card of the selection
  under its row (`ThemeEditor/Card.lean`);
* the preview (`ThemeEditor/Preview.lean`): a built-in scene drawn by the own code of the app
  (`Ideil/UI/Scene.lean`). It is copied from the cache that `ThemePreview.kick` fills at the end of
  each reducer step. The reach of the selection is underlined, and the probe line is under it.
* the tray (`ThemeEditor/Tray.lean`): seeds and the ladder, and the hint row.

The keys and the mouse are in `ThemeEditor/Keys.lean`. The edits (recipe, derive again, undo) are in
`ThemeEditor/Edit.lean`. The pages and counts are in `ThemeEditor/Pages.lean`. Each edit gives the
whole window the new theme live (`State.setTheme`). Cancel puts back the theme with which the
designer opened. The designer shows no toast: its messages are on its hint row.

## References

* `docs/design/theme-designer.md`: the theme editor.
* `docs/design/theme-designer.md`: the theme editor by mouse.
* `docs/design/theme-designer.md`: the designer in cells.
* `docs/design/pixel-chrome.md`: the designer in pixels.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace ThemeEditor

/-- The text of the theme sample (`tests/fixtures/theme_sample.lean`). A unit test keeps them equal.
The editor of the workbench scene shows it. -/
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

/-- The canned diagnostics of the sample: a warning on `comm`, and an error on `oops`. -/
def sampleDiags : Array Diag := #[
  { start := ⟨11, 8⟩, stop := ⟨11, 12⟩, severity := .warning,
    message := "declaration uses 'sorry'" },
  { start := ⟨14, 20⟩, stop := ⟨14, 24⟩, severity := .error,
    message := "unknown identifier 'oops'" }]

/-- The canned goals of the sample (`n : Nat ⊢ n + 0 = n`, with spans). -/
def sampleGoals : UIGoals := { goals := #[{
  hyps :=
    #[{ names := #["n"], type := "Nat",
        typeSpans := #[#[{ start := 0, stop := 3, kind := "const", name? := some "Nat" }]] }],
  type := "n + 0 = n",
  typeSpans :=
    #[#[{ start := 0, stop := 1, kind := "local" }, { start := 4, stop := 5, kind := "literal" },
                   { start := 8, stop := 9, kind := "local" }]] }] }

/-- Draws the theme designer into the area of the editor. It does not use `drawRow`
(`View.drawEditorRow`), because the preview is the own frame of the scene from the cache. -/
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

/-- GUI: the rounded outline of the picker. -/
def decos (s : State) (l : Layout) : Array Deco :=
  match pickerRect s l with
  | some r =>
    if r.isEmpty then #[] else #[.box r.x r.y r.w r.h s.theme.borderLine s.theme.radiusPx .all]
  | none => #[]

/-- True if the cell is a click target of the designer (the pointing hand of the GUI). These are the
targets:

* the controls of the picker;
* a toolbar button or a page pill;
* a row that can be selected;
* a place of the preview with a slot to select;
* a seed chip.

With pixel chrome, the point of the pointer (`hoverPt`) decides where the cell does not. That is,
the place of the composed preview, and the row of the list scrolled by part of a row. -/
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
