/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Data
import Manual.Figures.Pic

/-!
# The annotated screenshots

The User Guide's screenshots are taken by the scripted app (`scripts/docs-shots.sh`), which also
records the rectangles of the window's named targets in each shot
(`manual/static/shots/<name>-<theme>.targets.txt`). A `Shot` is drawn over the shot of its theme
(the figure's `backdrop`): a numbered callout and an outline at each target it names, and, when it
asks, a veil over everything else. The callouts are placed from the recorded rectangles, so when a
change of the layout moves a control, the next shots move the callout with it; a target that a
shot no longer has stops the manual's build (`shotProblems`).

The numbers' meanings are the marks' labels, shown under the picture by the chapter's
`{shotLegend …}` (`Manual.Figures.Legend`), so the legend and the callouts come from one list.
-/

namespace IdeilManual.Figures.Shots

open PILean PILean.Canvas PILean.Svg PILean.Trust
open IdeilManual.Figures IdeilManual.Figures.Data

/-- One callout of a shot: the named target it points at and what the legend says about it. -/
structure Mark where
  /-- The target's name in the shot's targets file. -/
  target : String
  /-- The legend's words for it. -/
  label : String
deriving Inhabited, Repr

/-- A screenshot with callouts: the shot's name (`manual/static/shots/<name>-<theme>.png`), its
targets in each theme, the marks, and whether everything but the marked targets is veiled. -/
structure Shot where
  /-- The shot's name. -/
  name : String
  /-- The targets of the light shot. -/
  light : ShotTargets
  /-- The targets of the dark shot. -/
  dark : ShotTargets
  /-- The callouts, numbered from 1 in this order. -/
  marks : Array Mark
  /-- Veil what the marks do not point at. -/
  veil : Bool := false
  /-- The text alternative of the screenshot with its callouts. -/
  alt : String
deriving Inhabited

/-- The rectangle of target `n` in `t`, in points. -/
def rectOf? (t : ShotTargets) (n : String) : Option (Float × Float × Float × Float) :=
  (t.targets.find? (·.1 == n)).map fun (_, x, y, w, h) =>
    (x.toFloat, y.toFloat, w.toFloat, h.toFloat)

/-- What disagrees between a shot's marks and its targets: a mark whose target one of the two
shots does not have. Empty when every callout has its place. -/
def shotProblems (s : Shot) : Array String :=
  s.marks.flatMap fun mk =>
    #[(s.light, "light"), (s.dark, "dark")].filterMap fun (t, th) =>
      if (rectOf? t mk.target).isNone then some s!"{s.name} ({th}): no target {mk.target}" else none

/-- The overlay of a shot in a theme: the veil with the marked targets cut out, an outline around
each target (ringed in the page's colour so it shows on any part of the picture), and its callout
at the outline's top left corner (above the middle of a small target), moved past the callouts
before it and kept inside the picture. -/
def overlay (s : Shot) (t : ShotTargets) (pal : Palette) : Shape :=
  let w := t.width.toFloat
  let h := t.height.toFloat
  let pad : Float := 3
  let rects := s.marks.filterMap fun mk => rectOf? t mk.target
  let veil : Array Shape := if s.veil then
      #[.path (veilPath 0 0 w h (rects.map fun (x, y, rw, rh) =>
        (x - pad, y - pad, rw + 2 * pad, rh + 2 * pad))) (some (.solid pal.veil))]
    else #[]
  let r := sizes.calloutRadius
  -- a disc at the outline's top left corner, or above the middle of a small target; moved right
  -- past the discs placed before it, and kept inside the picture
  let place (placed : Array Point) (x y rw : Float) : Point := Id.run do
    let (cx0, cy0) := if rw < 48 then (x + rw / 2, y - pad - r - 3) else (x - pad, y - pad)
    let mut c : Point := ⟨min (w - r - 3) (max (r + 3) cx0), min (h - r - 3) (max (r + 3) cy0)⟩
    for _ in [0:placed.size + 1] do
      if placed.any fun q => (q - c).norm < 2 * r + 3 then
        c := ⟨min (w - r - 3) (c.x + 2 * r + 4), c.y⟩
    return c
  let (_, marks) := s.marks.foldl (init := ((#[] : Array Point), (#[] : Array Shape)))
    fun (placed, acc) mk => match rectOf? t mk.target with
      | none => (placed, acc)
      | some (x, y, rw, rh) =>
        let c := place placed x y rw
        (placed.push c, acc.push (Shape.group #[
          box (x - pad) (y - pad) (rw + 2 * pad) (rh + 2 * pad) none (some pal.page) 6
            (sizes.outline + 2.5),
          box (x - pad) (y - pad) (rw + 2 * pad) (rh + 2 * pad) none (some pal.gold) 6
            sizes.outline]))
  -- the discs after every outline, so no outline crosses a number
  let (discs, _) := s.marks.zipIdx.foldl (init := ((#[] : Array Shape), (#[] : Array Point)))
    fun (acc, placed) (mk, i) => match rectOf? t mk.target with
      | none => (acc, placed)
      | some (x, y, rw, _) =>
        let c := place placed x y rw
        (acc.push (callout (i + 1) c pal), placed.push c)
  .group (veil ++ marks ++ discs)

/-- The SVG of a shot's overlay in a theme. -/
def Shot.svg (s : Shot) (dark : Bool) : String :=
  let t := if dark then s.dark else s.light
  let pal := if dark then IdeilManual.Figures.dark else IdeilManual.Figures.light
  (overlay s t pal).toSvg t.width.toFloat t.height.toFloat fontFamily

/-- The overlay's SVG output in a theme. -/
def Shot.output (s : Shot) (dark : Bool) : Output :=
  let svg := (s.svg dark).toUTF8
  { name := if dark then "-dark" else "", format := .svg, bytes := fun _ => .ok svg, spec := svg }

/-- A shot is written as its light overlay. -/
instance : ToOutputs Shot where
  outputs s := #[s.output false]

/-- On the manual's pages a shot has a light and a dark overlay, each over its theme's shot. -/
instance : PILeanVerso.SiteOutputs Shot where
  siteOutputs s := #[s.output false, s.output true]

/-! ### The shots -/

/-- The window: the parts a new user meets first. -/
@[figure]
def windowTour : Shot where
  alt := "The IDEiL window with a Lean file open, numbered: 1 the activity bar, 2 the Explorer, \
    3 the tab of the file, 4 the editor, 5 the infoview, 6 the Problems tab of the panel."
  name := "window"
  light := shot_targets% "window-light"
  dark := shot_targets% "window-dark"
  marks := #[
    ⟨"card:activity", "The activity bar: Explorer, Search, Source Control, Blueprint and \
      Documentation. Settings is at the bottom."⟩,
    ⟨"side.title", "The side bar, here the Explorer. It shows the files of the folder with their \
      icons, and the outline of the open file below them."⟩,
    ⟨"tab:Basic.lean", "A tab: the icon and the name of the file. While the status bar is \
      hidden, the tab also shows the mark of its check."⟩,
    ⟨"tile:editor", "The editor, with the messages of Lean below the lines that they are about."⟩,
    ⟨"tile:infoview", "The infoview: the goals at the cursor and the messages of the file."⟩,
    ⟨"panel.tab:Problems", "The panel: Build, Problems, References, Search and Terminal."⟩]

/-- The trust prompt on opening a Lean file of a folder IDEiL has no record for. -/
@[figure]
def trustPrompt : Shot where
  alt := "The trust prompt over the dimmed window, numbered: 1 the dialog naming the Lean file, \
    2 the Trust button, 3 the Stay restricted button."
  name := "trust"
  light := shot_targets% "trust-light"
  dark := shot_targets% "trust-dark"
  veil := true
  marks := #[
    ⟨"dialog", "The prompt names the item that can run the code of the folder. Here it is the \
      Lean file."⟩,
    ⟨"dialog.button:Trust", "Trust: records the trust and starts the engine and Git."⟩,
    ⟨"dialog.button:Stay_restricted", "Stay restricted: no part of the folder runs, and IDEiL \
      remembers the choice for this folder."⟩]

/-- Restricted mode: the banner under the title bar. -/
@[figure]
def restrictedBanner : Shot where
  alt := "The window in restricted mode with the banner under the title bar, numbered: 1 its \
    Trust… control, 2 its close button."
  name := "restricted"
  light := shot_targets% "restricted-light"
  dark := shot_targets% "restricted-dark"
  marks := #[
    ⟨"banner.trust", "Trust… opens the prompt again."⟩,
    ⟨"banner.close", "× hides the banner. Restricted mode stays on."⟩]

/-- The Library page. -/
@[figure]
def library : Shot where
  alt := "The Library page in its tab, numbered: 1 the Library tab, 2 a Get button, 3 an Open in \
    Browser button, 4 a Website button."
  name := "library"
  light := shot_targets% "library-light"
  dark := shot_targets% "library-dark"
  marks := #[
    ⟨"tab:Library", "The Library opens in a tab of its own."⟩,
    ⟨"library:mil:Get", "Get downloads a book into the folder of IDEiL, after the license of \
      the book."⟩,
    ⟨"library:tpil:Open_in_Browser", "Books that IDEiL does not download open in the browser."⟩,
    ⟨"library:reference:Website", "Website opens the site of the book in the browser."⟩]

/-- The find widget. -/
@[figure]
def findWidget : Shot where
  alt := "The find widget at the top right of the editor, numbered: 1 the replace toggle, 2 the \
    search field, 3 to 5 the case, whole word and regular expression toggles, 6 the previous and \
    next buttons, 7 close."
  name := "find"
  light := shot_targets% "find-light"
  dark := shot_targets% "find-dark"
  veil := true
  marks := #[
    ⟨"find.toggle", "Shows or hides the replace row."⟩,
    ⟨"find.input", "The text to find. IDEiL finds the matches while you type."⟩,
    ⟨"find.case", "Match case."⟩,
    ⟨"find.word", "Whole words."⟩,
    ⟨"find.regex", "A regular expression."⟩,
    ⟨"find.prev", "The previous and next match."⟩,
    ⟨"find.close", "Close (Escape)."⟩]

/-- Find in Files. -/
@[figure]
def searchFiles : Shot where
  alt := "Find in Files in the panel, numbered: 1 Search in the activity bar, 2 a file of \
    results, 3 a match."
  name := "search-files"
  light := shot_targets% "search-files-light"
  dark := shot_targets% "search-files-dark"
  marks := #[
    ⟨"activity:search", "Search in the activity bar opens Find in Files."⟩,
    ⟨"panel.file:Lemmas.lean", "The results by file. A press on a file folds its matches."⟩,
    ⟨"panel.row:0", "A match. A press opens the file at the match."⟩]

/-- The command palette. -/
@[figure]
def palette : Shot where
  alt := "The command palette, numbered: 1 its input, 2 the first match."
  name := "palette"
  light := shot_targets% "palette-light"
  dark := shot_targets% "palette-dark"
  veil := true
  marks := #[
    ⟨"pick.input", "Type part of the name of a command."⟩,
    ⟨"pick.row:0", "The best match is first. Enter runs it."⟩]

/-- Completion. -/
@[figure]
def completion : Shot where
  alt := "The completion list in the editor, numbered: 1 the suggestions, 2 the details of the \
    selected suggestion."
  name := "completion"
  light := shot_targets% "completion-light"
  dark := shot_targets% "completion-dark"
  veil := true
  marks := #[
    ⟨"suggest", "The suggestions that Lean gives at the cursor."⟩,
    ⟨"suggest.details", "The signature and documentation of the selected suggestion."⟩]

/-- A hover. -/
@[figure]
def hover : Shot where
  alt := "A hover in the editor, numbered: 1 the hover, 2 its Go to Definition link, 3 the \
    expected type in the infoview."
  name := "hover"
  light := shot_targets% "hover-light"
  dark := shot_targets% "hover-dark"
  marks := #[
    ⟨"hover", "The hover: the type and documentation of the name."⟩,
    ⟨"hover.link", "Go to the definition."⟩,
    ⟨"infoview.section:Expected_type", "The infoview follows the cursor. Here it shows the \
      expected type."⟩]

/-- The theme designer. -/
@[figure]
def themeDesigner : Shot where
  alt := "The Color Theme designer in its tab, numbered: 1 the tab, 2 Save, 3 the dark and light \
    switch, 4 the contrast check, 5 the filter."
  name := "theme-editor"
  light := shot_targets% "theme-editor-light"
  dark := shot_targets% "theme-editor-dark"
  marks := #[
    ⟨"tab:Color_Theme", "The designer opens in a tab."⟩,
    ⟨"theme.button:Save", "Save writes the theme. Undo, Redo and Cancel are next to it."⟩,
    ⟨"theme.mode:dark", "Edit the dark or the light variant."⟩,
    ⟨"theme.contrast", "Contrast: the pairs of colors that are too close."⟩,
    ⟨"theme.filter", "Filter the colors by name."⟩]

/-- A blueprint in its tab. -/
@[figure]
def blueprintTab : Shot where
  alt := "A Verso blueprint open in a tab, numbered: 1 the tab, 2 back, forward and reload, 3 \
    the Lean code switch."
  name := "blueprint"
  light := shot_targets% "blueprint-light"
  dark := shot_targets% "blueprint-dark"
  marks := #[
    ⟨"tab:Noperthedron", "The site of the blueprint in a tab."⟩,
    ⟨"web:back", "Back, forward and reload."⟩,
    ⟨"web:lean", "Show the Lean code beside the text."⟩]

/-- The Markdown preview beside its source. -/
@[figure]
def markdownPreview : Shot where
  alt := "A README next to its preview, numbered: 1 the tab of the Markdown source, 2 the tab of \
    the preview."
  name := "markdown"
  light := shot_targets% "markdown-light"
  dark := shot_targets% "markdown-dark"
  marks := #[
    ⟨"tab:2:README.md", "The Markdown source."⟩,
    ⟨"tab:Preview:_README.md", "Its preview, which IDEiL updates while you type."⟩]

/-- Formulas drawn in the editor. -/
@[figure]
def mathPreview : Shot where
  alt := "A Lean file with formulas drawn in its comments, numbered: 1 a display formula, 2 an \
    inline formula."
  name := "math"
  light := shot_targets% "math-light"
  dark := shot_targets% "math-dark"
  marks := #[
    ⟨"math:1", "A display formula of a doc comment, drawn in place."⟩,
    ⟨"math:2", "An inline formula."⟩]

/-- Every annotated shot of the guide. -/
def all : Array Shot := #[windowTour, trustPrompt, restrictedBanner, library, findWidget,
  searchFiles, palette, completion, hover, themeDesigner, blueprintTab, markdownPreview,
  mathPreview]

#guard (all.flatMap shotProblems).isEmpty

end IdeilManual.Figures.Shots
