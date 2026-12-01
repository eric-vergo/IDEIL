/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Color
import Ideil.UI.ThemeSpec

/-!
# Theme rules

The written rule behind each of the 190 theme slots. It tells how the foreground and background of
the slot follow from some seed colors and controls. It also tells for which contrast target IDEiL
solves each color. A recipe (`Ideil/UI/ThemeRecipe.lean`) holds the seeds. `ThemeRecipe.derive`
evaluates these rules into a full `ThemeSpec`, in the dark or the light mode.

* **Seeds** (`Seed`): the background (one for each mode), and eleven hues: the accent, the four
  statuses and six syntax colors.
* **Ladder steps** (`Step`): the neutral surfaces. Each is a WCAG contrast ratio against the editor
  background `S0`, away from it (lighter in a dark theme, darker in a light one).
* **Tiers** (`Tier`): what a foreground is solved for. Each has a design ratio (the aim of the rule)
  and a minimum. The minimum is the WCAG 2 target to which the Check page holds it. This is 4.5 for
  text and 3 for marks, or 7 and 4.5 under the high contrast control.
* **The table** (`rule`): a `SlotRule` for each slot (foreground rule, background rule, flags).

A rule (`Rule`) is one of these:

* a ladder step;
* a neutral text tier, solved on the surfaces of the slot;
* a seed in a tier. It stays as it is where it meets its target in the mode in which it was picked.
  Otherwise, its lightness is solved.
* a solid fill that carries white text;
* a tint of a seed at a ladder step;
* a link to the color of another slot;
* a fixed color, or the default color;
* one rule for each mode.

The module also has the declared contrast pairs of a spec (`declaredPairs`: each foreground against
each surface that `ThemeSlot.surfaces` lists). It also counts for each page the pairs below their
target (`failuresOnTab`).

## Main definitions

* `ThemeMode`, `Seed`, `Contrast`, `Step`, `Tier`, `Ch`, `Rule`, `SlotRule`.
* `rule`: the table with 190 rows. `Seed.anchor`: the slot that shows a seed as it is.
* `Rule.carriesWith`, `carries`, `Rule.seedsWith`, `chanSeeds`, `linkDepth`: what a rule reads.
* `Pair`, `declaredPairs`, `failures`, `failuresOnTab`.

## Implementation notes

All is pure, and has no loops, apart from the solver of the color core. The recursive walks over the
table take a fuel argument (`fuelSlots`, more than the number of slots), so they are structural.
Each link in the table refers to a slot earlier in `ThemeSlot.all`, and no background rule reads a
foreground. A unit test checks this. The derive evaluates backgrounds first, then foregrounds.
-/

namespace Ideil.UI.ThemeRules

open Ideil.Term (Color Style)
open Ideil.Core.Color (Rgb)

/-! ### Modes, seeds, controls -/

/-- The mode of a theme. One recipe derives both modes. -/
inductive ThemeMode where
  /-- Light text on a dark background. -/
  | dark
  /-- Dark text on a light background. -/
  | light
deriving Repr, BEq, Inhabited, DecidableEq

/-- Both modes, dark first. -/
def ThemeMode.all : Array ThemeMode := #[.dark, .light]

/-- The word of the mode in the recipe lines. -/
def ThemeMode.key : ThemeMode → String
  | .dark => "dark"
  | .light => "light"

/-- The mode of a word of the recipe lines. -/
def ThemeMode.ofKey? : String → Option ThemeMode
  | "dark" => some .dark
  | "light" => some .light
  | _ => none

/-- The other mode. -/
def ThemeMode.other : ThemeMode → ThemeMode
  | .dark => .light
  | .light => .dark

/-- A seed color of a recipe. The background has one value for each mode. The other seeds give a hue
and a chroma (and the lightness that they keep in the mode in which they were picked). -/
inductive Seed where
  /-- The editor background, the `S0` of the ladder. The neutrals take its hue. -/
  | background
  /-- The accent: selection, focus, buttons, links, badges. -/
  | accent
  /-- Errors. -/
  | error
  /-- Warnings. -/
  | warning
  /-- Information, and also the "modified" of git. -/
  | info
  /-- Success, and also the "added" of git. -/
  | success
  /-- Keywords and commands. -/
  | keyword
  /-- Strings and characters. -/
  | string
  /-- Numbers. -/
  | number
  /-- Function names. -/
  | function
  /-- Attributes and modifiers, and the turnstile of the infoview. -/
  | attribute
  /-- Variables and properties. -/
  | variable
deriving Repr, BEq, Inhabited, DecidableEq

/-- Each seed, in the order of the Palette page. -/
def Seed.all : Array Seed :=
  #[.background, .accent, .error, .warning, .info, .success, .keyword, .string, .number, .function,
    .attribute, .variable]

/-- The word of the seed in the recipe lines. -/
def Seed.key : Seed → String
  | .background => "background"
  | .accent => "accent"
  | .error => "error"
  | .warning => "warning"
  | .info => "info"
  | .success => "success"
  | .keyword => "keyword"
  | .string => "string"
  | .number => "number"
  | .function => "function"
  | .attribute => "attribute"
  | .variable => "variable"

/-- The label of the seed on the Palette page. -/
def Seed.label : Seed → String
  | .background => "Background"
  | .accent => "Accent"
  | .error => "Error"
  | .warning => "Warning"
  | .info => "Info"
  | .success => "Success"
  | .keyword => "Keyword"
  | .string => "String"
  | .number => "Number"
  | .function => "Function"
  | .attribute => "Attribute"
  | .variable => "Variable"

/-- The seed of a word of the recipe lines. -/
def Seed.ofKey? (k : String) : Option Seed := Seed.all.find? (·.key == k)

/-- The contrast control: the targets for which IDEiL solves text and marks. -/
inductive Contrast where
  /-- WCAG AA: text 4.5, marks 3. -/
  | normal
  /-- Text 7, marks 4.5 (WCAG AAA for text). -/
  | high
deriving Repr, BEq, Inhabited, DecidableEq

/-- The word of the control in the recipe lines. -/
def Contrast.key : Contrast → String
  | .normal => "normal"
  | .high => "high"

/-- The control of a word of the recipe lines. -/
def Contrast.ofKey? : String → Option Contrast
  | "normal" => some .normal
  | "high" => some .high
  | _ => none

/-! ### The neutral ladder -/

/-- A step of the neutral ladder: a surface at a contrast ratio from the editor background `S0`, on
the side away from it. `shadow` is on the other side. -/
inductive Step where
  /-- The editor background itself. -/
  | s0
  /-- Chrome: side bar, panel, status bar, title bar, inactive tabs. -/
  | s1
  /-- Raised surfaces: popups, menus, hovers and widgets. -/
  | s2
  /-- The current line, headers inside widgets. -/
  | s3
  /-- Hover rows, inactive selections, the selection's lightness. -/
  | s4
  /-- Selected rows. -/
  | s5
  /-- Strongly selected rows (completion). -/
  | s6
  /-- The scrollbar slider. -/
  | slider
  /-- The scrollbar slider under the pointer. -/
  | sliderHover
  /-- The scrollbar slider when it is dragged. -/
  | sliderActive
  /-- Shadows, on the dark side of the background. -/
  | shadow
deriving Repr, BEq, Inhabited, DecidableEq

/-- Each step, in ladder order. -/
def Step.all : Array Step :=
  #[.s0, .s1, .s2, .s3, .s4, .s5, .s6, .slider, .sliderHover, .sliderActive, .shadow]

/-- The contrast ratio of the step against `S0` at spread 100. -/
def Step.ratio : Step → Float
  | .s0 => 1
  | .s1 => 1.06
  | .s2 => 1.12
  | .s3 => 1.18
  | .s4 => 1.3
  | .s5 => 1.55
  | .s6 => 1.85
  | .slider => 2.4
  | .sliderHover => 2.7
  | .sliderActive => 3
  | .shadow => 1.12

/-- The short name of the step on the ladder. -/
def Step.label : Step → String
  | .s0 => "S0"
  | .s1 => "S1"
  | .s2 => "S2"
  | .s3 => "S3"
  | .s4 => "S4"
  | .s5 => "S5"
  | .s6 => "S6"
  | .slider => "K1"
  | .sliderHover => "K2"
  | .sliderActive => "K3"
  | .shadow => "SH"

/-- True if the step is on the own side of the background (darker in a dark theme). -/
def Step.below : Step → Bool
  | .shadow => true
  | _ => false

/-! ### Contrast tiers -/

/-- What a foreground is solved for. -/
inductive Tier where
  /-- Body text. -/
  | text
  /-- Text on selected rows. -/
  | strong
  /-- Secondary text: descriptions, line numbers, inactive labels. -/
  | muted
  /-- Comments. -/
  | comment
  /-- Marks that are not text: borders, guides, icons, focus lines. -/
  | mark
  /-- The color of a seed as text (syntax, statuses, links). -/
  | syntax
  /-- A brighter variant of a seed (the bright ANSI colors). -/
  | bright
deriving Repr, BEq, Inhabited, DecidableEq

/-- True if the foreground of the tier is text (its minimum is the text target), not a mark. -/
def Tier.isText : Tier → Bool
  | .mark => false
  | _ => true

/-- The WCAG 2 target against which the tier is checked: text 4.5 (high 7), marks 3 (high 4.5). -/
def Tier.minimum (c : Contrast) (t : Tier) : Float :=
  match c, t.isText with
  | .normal, true => 4.5
  | .normal, false => 3
  | .high, true => 7
  | .high, false => 4.5

/-- The ratio at which the rule of the tier aims (never below its minimum). -/
def Tier.design (c : Contrast) : Tier → Float
  | .text => if c == .high then 13 else 9
  | .strong => if c == .high then 16 else 12
  | .muted => if c == .high then 7.5 else 5
  | .comment => if c == .high then 7.5 else 5.5
  | .mark => if c == .high then 4.6 else 3.2
  | .syntax => Tier.minimum c .syntax
  | .bright => Tier.minimum c .bright

/-- The factor by which this tier raises the own contrast of a seed (the bright ANSI colors are
above the plain ones). -/
def Tier.gain : Tier → Float
  | .bright => 1.25
  | _ => 1

/-- True if a seed in this tier is kept exactly as picked where it meets the target (`syntax` and
`mark`). The other tiers always solve the lightness. -/
def Tier.asIs : Tier → Bool
  | .syntax | .mark => true
  | _ => false

/-- The label of the tier in the source column of the designer. -/
def Tier.label : Tier → String
  | .text => "text"
  | .strong => "strong text"
  | .muted => "muted text"
  | .comment => "comment"
  | .mark => "mark"
  | .syntax => "text"
  | .bright => "bright"

/-! ### Rules -/

/-- A color channel of a slot. -/
inductive Ch where
  /-- The foreground. -/
  | fg
  /-- The background. -/
  | bg
deriving Repr, BEq, Inhabited, DecidableEq

/-- How IDEiL calculates one color of a slot. -/
inductive Rule where
  /-- The default color (the color of the editor, or the own color of the terminal). -/
  | none
  /-- A fixed color. -/
  | fixed (c : Rgb)
  /-- A neutral ladder step. -/
  | step (s : Step)
  /-- A neutral, solved for the tier on each surface on which the slot is drawn. It has the hue of
  the background, with the chroma from the tint control. -/
  | text (t : Tier)
  /-- A seed in a tier. Where it meets the tier on each surface, this is the seed itself in the mode
  in which it was picked. Otherwise, it is its hue and chroma at the lightness that reaches its own
  contrast on the surfaces of the slot. That contrast is at least the contrast of the tier. -/
  | seed (s : Seed) (t : Tier)
  /-- A fill that carries white text: the seed, made darker until white on it reaches the text
  target (more for `hover`). -/
  | solid (s : Seed) (hover : Bool)
  /-- The hue of a seed at `pct` percent of its chroma, at the lightness of a ladder step. -/
  | tint (s : Seed) (pct : Nat) (st : Step)
  /-- The color of another slot. -/
  | link (sl : ThemeSlot) (ch : Ch)
  /-- One rule in the dark mode, another in the light mode. -/
  | dual (dark light : Rule)
deriving Repr, BEq, Inhabited

/-- The rule in mode `m` (the side of a `dual`). -/
def Rule.inMode (m : ThemeMode) : Rule → Rule
  | .dual d l => if m == .dark then d.inMode m else l.inMode m
  | r => r

/-- The rules of a slot: one for each color, and its flags. -/
structure SlotRule where
  /-- The rule of the foreground. -/
  fg : Rule := .none
  /-- The rule of the background. -/
  bg : Rule := .none
  /-- True if the slot is bold. -/
  bold : Bool := false
  /-- True if the slot is italic. -/
  italic : Bool := false
  /-- True if the slot is underlined. -/
  underline : Bool := false
  /-- True if the slot is in reverse video. -/
  reverse : Bool := false
deriving Repr, BEq, Inhabited

/-- The rule of channel `ch`. -/
def SlotRule.get (r : SlotRule) : Ch → Rule
  | .fg => r.fg
  | .bg => r.bg

/-- The flags of the rule on a style with the given colors. -/
def SlotRule.style (r : SlotRule) (fg bg : Color) : Style :=
  { fg, bg, bold := r.bold, italic := r.italic, underline := r.underline, reverse := r.reverse }

/-- True if style `st` has the flags of the rule. -/
def SlotRule.flagsOf (r : SlotRule) (st : Style) : Bool :=
  st.bold == r.bold && st.italic == r.italic && st.underline == r.underline &&
    st.reverse == r.reverse

/-! ### The table -/

section Table

/-- Text of a tier. -/
private def tx (t : Tier) : SlotRule := { fg := .text t }
/-- A ladder step as the background. -/
private def fl (s : Step) : SlotRule := { bg := .step s }
/-- Text of a tier on a ladder step. -/
private def tf (t : Tier) (s : Step) : SlotRule := { fg := .text t, bg := .step s }
/-- A ladder step as a line color. -/
private def ln (s : Step) : SlotRule := { fg := .step s }
/-- The color of a seed in a tier. -/
private def sd (s : Seed) (t : Tier) : SlotRule := { fg := .seed s t }
/-- The foreground of another slot. -/
private def fgOf (sl : ThemeSlot) : SlotRule := { fg := .link sl .fg }
/-- The tint of a seed as the background. -/
private def tn (s : Seed) (pct : Nat) (st : Step) : SlotRule := { bg := .tint s pct st }
/-- White text on a solid fill of a seed (the fill is solved for it). -/
private def sol (s : Seed) : SlotRule := { fg := .fixed Rgb.white, bg := .solid s false }
/-- A mark solved on the surfaces of the slot. -/
private def mk : SlotRule := tx .mark

/-- The rule table: the foreground rule, background rule and flags of each slot. -/
def rule : ThemeSlot → SlotRule
  -- Editor
  | .editor => tf .text .s0
  | .gutter => tf .muted .s0
  | .gutterCurrent => fgOf .editor
  | .currentLineBg => fl .s3
  | .selection => tn .accent 60 .s4
  | .trailingWsBg => tn .error 50 .s4
  | .bracketMatchBg => tn .accent 50 .s3
  | .findMatchBg => tn .accent 50 .s3
  | .findCurrentBg => tn .accent 70 .s4
  | .abbrevFg => sd .accent .syntax
  | .indentGuide => mk
  -- unset, as VS Code's presets that give the current line a background leave it
  | .currentLineBorder => {}
  | .indentGuideActive => tx .muted
  | .bracketMatchBorder => mk
  | .selectionHighlightBg => tn .accent 40 .s2
  | .wordHighlightBg => tn .accent 40 .s2
  | .inactiveSelectionBg => tn .accent 30 .s3
  | .cursor => fgOf .editor
  -- the selection's blanks are glyphs: secondary text on the selections
  | .whitespace => tx .muted
  | .hoverHighlightBg => fl .s3
  | .ruler => mk
  | .codeLens => tx .muted
  | .linkActive => sd .accent .syntax
  | .stickyScrollBg => fl .s0
  -- Syntax
  | .tokKeyword => sd .keyword .syntax
  | .tokHashCommand => fgOf .tokKeyword
  | .tokComment => tx .comment
  | .tokDocComment => fgOf .tokComment
  | .tokString => sd .string .syntax
  | .tokInterp => fgOf .tokKeyword
  | .tokChar => fgOf .tokString
  | .tokNumber => sd .number .syntax
  | .tokAttribute => sd .attribute .syntax
  | .tokSorry => { sd .error .syntax with italic := true }
  | .tokSymbol => {}
  | .tokIdent => {}
  | .tokText => {}
  | .semFunction => sd .function .syntax
  | .semVariable => sd .variable .syntax
  | .semProperty => fgOf .semVariable
  -- Workbench and widgets
  | .tabBar => tf .muted .s1
  | .tabActive => tf .text .s0
  | .tabActiveBg => fl .s0
  | .tabInactiveBg => fl .s1
  | .tabUnderline => sd .accent .mark
  | .border => mk
  | .borderLine => mk
  | .borderActive => sd .accent .mark
  | .header => { tf .text .s1 with bold := true }
  | .dim => tx .muted
  | .status => tf .muted .s1
  | .confirm => sol .accent
  | .popup => tf .text .s2
  | .popupSel => sol .accent
  | .promptBorder => mk
  | .helpBorder => mk
  | .commandBar => tf .text .s1
  | .accent => sd .accent .syntax  -- drawn as text (a find widget's, a hover's links)
  | .breadcrumbFg => tx .muted
  | .success => sd .success .syntax
  | .sidebar => fl .s1
  | .sidebarFg => tx .text
  | .sidebarTitle => tx .text
  | .sectionHeader => { tf .text .s1 with bold := true }
  | .sectionHeaderBorder => mk
  | .activityBar => tf .mark .s1
  | .activityBarInactiveFg => tx .mark
  | .activityBarActiveBorder => fgOf .activityBar
  | .activityBarActiveBg => fl .s5
  | .activityBarBorder => mk
  | .badge => sol .accent
  | .tabBorder => mk
  | .tabBarBorder => { fg := .text .mark, bg := .step .s2 }
  | .tabHover => tf .text .s0
  | .tabInactiveFg => tx .muted
  | .tabUnfocusedActiveFg => tx .muted
  | .breadcrumbBg => fl .s0
  | .breadcrumbFocusFg => tx .text
  | .statusBarBorder => mk
  | .statusItemHoverBg => fl .s4
  | .statusItemProminent => sol .accent
  | .statusItemError => sol .error
  | .statusItemWarning => sol .warning
  | .scrollbarSliderBg => fl .slider
  | .scrollbarSliderHoverBg => fl .sliderHover
  | .scrollbarSliderActiveBg => fl .sliderActive
  | .scrollbarShadow => ln .shadow
  | .focusBorder => sd .accent .mark
  | .widget => tf .text .s2
  | .widgetBorder => mk
  | .widgetShadow => ln .shadow
  | .input => tf .text .s1
  | .inputBorder => mk
  | .inputPlaceholder => tx .muted
  | .dropdown => tf .text .s1
  | .dropdownBorder => mk
  | .button => sol .accent
  | .buttonHoverBg => { bg := .solid .accent true }
  | .buttonBorder => sd .accent .mark
  | .buttonSecondary => tf .text .s4
  | .listActiveSel => tf .strong .s5
  | .listInactiveSel => tf .strong .s4
  | .listHover => tf .text .s4
  | .listFocusOutline => sd .accent .mark
  | .listHighlight => sd .accent .syntax
  | .menu => tf .text .s2
  | .menuSel => { fg := .text .text, bg := .tint .accent 40 .s4 }
  | .menuBorder => mk
  | .menuSeparator => mk
  | .suggest => tf .text .s2
  | .suggestSelBg => fl .s6
  | .suggestBorder => mk
  | .suggestHighlight => sd .accent .syntax
  | .hover => tf .text .s2
  | .hoverBorder => mk
  | .notification => tf .text .s2
  | .notificationBorder => mk
  | .notificationHeader => tf .text .s3
  | .peekBorder => sd .accent .mark
  | .peekTitle => tf .text .s3
  | .peekEditorBg => fl .s1
  | .peekResult => tf .text .s1
  | .peekMatchBg => tn .accent 50 .s4
  | .titleBar => tf .muted .s1
  | .titleBarBorder => mk
  | .commandBarBorder => mk
  | .editorGroupBorder => mk
  | .iconFg => tx .mark
  | .toolbarHoverBg => fl .s4
  | .sashHover => sd .accent .mark
  | .pickerGroup => tx .text
  | .pickerGroupBorder => mk
  | .banner => { fg := .link .listActiveSel .fg, bg := .link .listActiveSel .bg }
  | .bannerIcon => fgOf .banner
  -- Infoview
  | .infoGoal => fgOf .editor
  | .infoHyp => sd .warning .syntax
  | .infoTurnstile => sd .attribute .syntax
  | .infoCase => sd .success .syntax
  | .infoStale => tx .muted
  -- Panel
  | .panelHeader => tf .text .s1
  | .panelSel => tf .strong .s5
  | .panelError => sd .error .syntax
  | .panelEdge => sd .accent .mark
  | .findEdge => mk
  | .progress => sd .accent .mark
  | .panel => tf .text .s1
  | .panelBorder => mk
  | .panelTitleInactive => tx .muted
  -- Diagnostics
  | .diagError => { sd .error .syntax with underline := true }
  | .diagWarning => { sd .warning .syntax with underline := true }
  | .diagInfo => { sd .info .syntax with underline := true }
  | .msgError => sd .error .syntax
  | .msgWarning => sd .warning .syntax
  | .msgInfo => sd .info .syntax
  | .lensError => { fgOf .diagError with italic := true }
  | .lensWarning => { fgOf .diagWarning with italic := true }
  | .lensInfo => { fgOf .diagInfo with italic := true }
  | .diagHint => tx .muted
  -- Git
  | .gitAdded => sd .success .syntax
  | .gitModified => sd .info .syntax
  | .gitDeleted => sd .error .syntax
  | .diffAddedBg => tn .success 40 .s3
  | .diffRemovedBg => tn .error 40 .s3
  | .diffAddedTextBg => tn .success 60 .s4
  | .diffRemovedTextBg => tn .error 60 .s4
  | .gitTreeAdded => sd .success .syntax
  | .gitTreeModified => sd .info .syntax
  | .gitTreeDeleted => sd .error .syntax
  | .gitTreeUntracked => sd .success .syntax
  | .gitTreeIgnored => tx .muted
  | .gitTreeConflict => sd .warning .syntax
  -- Terminal
  | .terminal => tf .text .s1
  | .terminalCursor => fgOf .terminal
  | .terminalSelectionBg => tn .accent 60 .s4
  | .ansiBlack => { fg := .dual (.text .muted) (.text .strong) }
  | .ansiRed => sd .error .syntax
  | .ansiGreen => sd .success .syntax
  | .ansiYellow => sd .warning .syntax
  | .ansiBlue => sd .info .syntax
  | .ansiMagenta => sd .function .syntax
  | .ansiCyan => sd .string .syntax
  | .ansiWhite => { fg := .dual (.text .text) (.text .muted) }
  | .ansiBrightBlack => tx .muted
  | .ansiBrightRed => sd .error .bright
  | .ansiBrightGreen => sd .success .bright
  | .ansiBrightYellow => sd .warning .bright
  | .ansiBrightBlue => sd .info .bright
  | .ansiBrightMagenta => sd .function .bright
  | .ansiBrightCyan => sd .string .bright
  | .ansiBrightWhite => { fg := .dual (.text .strong) (.text .muted) }

end Table

/-- The slot that shows the seed exactly as picked, and its channel. `Fit` reads the seed back from
it. Its rule keeps the seed as it is where it meets its target. -/
def Seed.anchor : Seed → ThemeSlot × Ch
  | .background => (.editor, .bg)
  | .accent => (.accent, .fg)
  | .error => (.diagError, .fg)
  | .warning => (.diagWarning, .fg)
  | .info => (.diagInfo, .fg)
  | .success => (.success, .fg)
  | .keyword => (.tokKeyword, .fg)
  | .string => (.tokString, .fg)
  | .number => (.tokNumber, .fg)
  | .function => (.semFunction, .fg)
  | .attribute => (.tokAttribute, .fg)
  | .variable => (.semVariable, .fg)

/-! ### What a rule reads -/

/-- More than the number of slots: the fuel of the walks along links. -/
def fuelSlots : Nat := 200

/-- The seeds whose color the value of the rule carries. This is the hue of a seed rule, and the hue
and lightness of the background for the neutrals and tints. It follows links through `via`. -/
def Rule.carriesWith (via : ThemeSlot → Ch → List Seed) : Rule → List Seed
  | .none | .fixed _ => []
  | .step _ | .text _ => [.background]
  | .seed s _ | .solid s _ => [s]
  | .tint s _ _ => [s, .background]
  | .link sl ch => via sl ch
  | .dual d l => d.carriesWith via ++ l.carriesWith via

/-- The seeds that a channel carries (`Rule.carriesWith` along the links of the table). -/
def carries : Nat → ThemeSlot → Ch → List Seed
  | 0, _, _ => []
  | n + 1, sl, ch => ((rule sl).get ch).carriesWith (carries n)

/-- Each seed on which the value of the rule can depend: what it carries, and the surfaces on which
it is solved (`surf`). For a seed rule, also the background on which its own contrast is measured.
-/
def Rule.seedsWith (via : ThemeSlot → Ch → List Seed) (surf : List Seed) : Rule → List Seed
  | .none | .fixed _ => []
  | .step _ => [.background]
  | .text _ => .background :: surf
  | .seed s _ => s :: .background :: surf
  | .solid s _ => [s]
  | .tint s _ _ => [s, .background]
  | .link sl ch => via sl ch
  | .dual d l => d.seedsWith via surf ++ l.seedsWith via surf

/-- Each seed on which a channel can depend, through links and the surfaces on which it is solved.
-/
def chanSeeds : Nat → ThemeSlot → Ch → List Seed
  | 0, _, _ => []
  | n + 1, sl, ch =>
    let surf := sl.surfaces.flatMap fun su => chanSeeds n su .bg
    ((rule sl).get ch).seedsWith (chanSeeds n) surf

/-- The links a rule follows directly. -/
def Rule.links : Rule → List (ThemeSlot × Ch)
  | .link sl ch => [(sl, ch)]
  | .dual d l => d.links ++ l.links
  | _ => []

/-- The length of the longest chain of the links of the table from a channel. The value is `none`
when it is longer than the fuel (a cycle, with fuel above the number of slots). -/
def linkDepth : Nat → ThemeSlot → Ch → Option Nat
  | 0, _, _ => none
  | n + 1, sl, ch =>
    ((rule sl).get ch).links.foldl (init := some 0) fun acc (t, c) => do
      let a ← acc
      let d ← linkDepth n t c
      return max a (d + 1)

/-- A short description of the rule for the source column of the designer. -/
def Rule.describe : Rule → String
  | .none => "default"
  | .fixed c => c.hex
  | .step s => s.label
  | .text t => s!"neutral {t.label}"
  | .seed s t => s!"{s.label} {t.label}"
  | .solid s h => s!"{s.label} fill{if h then " (hover)" else ""}"
  | .tint s p st => s!"{s.label} {p}% at {st.label}"
  | .link sl ch => s!"follows {sl.key}{if ch == .bg then " background" else ""}"
  | .dual d l => s!"{d.describe} / {l.describe}"

/-! ### Declared contrast pairs -/

/-- The 8-bit color of an explicit color (`none` for the default and the ANSI colors). -/
def rgbOf? : Color → Option Rgb
  | .rgb r g b => some ⟨r, g, b⟩
  | _ => none

/-- An 8-bit color as a screen color. -/
def ofRgb (c : Rgb) : Color := .rgb c.r c.g c.b

/-- The WCAG target of the foreground of a slot: 4.5 for text and 3 for marks (`ThemeSlot.paints`).
With `high`, 7 and 4.5. -/
def target (sl : ThemeSlot) (high : Bool := false) : Float :=
  if sl.paints.isText then (if high then 7 else 4.5) else (if high then 4.5 else 3)

/-- A foreground drawn on a surface, with its ratio and target. -/
structure Pair where
  /-- The slot of the foreground. -/
  fg : ThemeSlot
  /-- The slot of the surface. -/
  surface : ThemeSlot
  /-- The ratio of the two colors. -/
  ratio : Float
  /-- The target (`target fg`). -/
  target : Float
deriving Repr, Inhabited

/-- True if the pair is below its target. -/
def Pair.fails (p : Pair) : Bool := p.ratio < p.target

/-- The color in which the foreground of a slot is drawn: its own, or the color of the editor for a
default foreground. The value is `none` when that is not an explicit color. -/
def drawnFg? (sp : ThemeSpec) (sl : ThemeSlot) : Option Rgb :=
  match rgbOf? (sp.get sl).fg with
  | some c => some c
  | none => if (sp.get sl).fg == .default then rgbOf? (sp.get .editor).fg else none

/-- The surfaces on which the foreground of a slot is drawn, from the backgrounds of the slots.

* A slot with its own surface is drawn on that surface alone, when its background is set.
* The next surfaces in `ThemeSlot.surfaces` take over when the background is the default color.
* The text of the editor is the exception. Its list is each code surface (the current line, the
  selection, the matches), all drawn under it. -/
def drawnOn (bgOf : ThemeSlot → Color) (sl : ThemeSlot) : List ThemeSlot :=
  match sl.surfaces with
  | su :: rest => if sl.paints.usesBg && su == sl && sl != .editor then
      (if bgOf sl == .default then rest else [su]) else su :: rest
  | [] => []

/-- `drawnFg?` read from the `ThemeSpec.table` of the spec (the same color). -/
private def drawnFgIn? (t : Array Style) (sl : ThemeSlot) : Option Rgb :=
  match rgbOf? (ThemeSpec.Table.get t sl).fg with
  | some c => some c
  | none => if (ThemeSpec.Table.get t sl).fg == .default then
      rgbOf? (ThemeSpec.Table.get t .editor).fg else none

/-- Each declared pair of a spec: each slot that draws a foreground, against each surface on which
it is drawn (`drawnOn`). The background of the surface must be an explicit color. The styles of the
slots are read from the `ThemeSpec.table` of the spec, built one time, not found by a scan for each
slot. -/
def declaredPairs (sp : ThemeSpec) (high : Bool := false) : Array Pair :=
  let t := sp.table
  ThemeSlot.all.flatMap fun sl =>
    if !sl.paints.usesFg then #[] else
    match drawnFgIn? t sl with
    | none => #[]
    | some f => (drawnOn (fun su => (ThemeSpec.Table.get t su).bg) sl).toArray.filterMap fun su =>
      (rgbOf? (ThemeSpec.Table.get t su).bg).map fun b =>
        { fg := sl, surface := su, ratio := Ideil.Core.Color.contrast f b,
          target := target sl high }

/-- The declared pairs below their target (`high`: the high targets). -/
def failures (sp : ThemeSpec) (high : Bool := false) : Array Pair :=
  (declaredPairs sp high).filter (·.fails)

/-- The number of declared pairs below their target whose foreground is on page `tb` (the page where
Fix acts). This is the count on the page tab of the designer. -/
def failuresOnTab (sp : ThemeSpec) (tb : ThemeSlot.Tab) : Nat :=
  ((failures sp).filter (·.fg.tab == tb)).size

end Ideil.UI.ThemeRules
