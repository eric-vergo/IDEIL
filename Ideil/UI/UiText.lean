/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Width
import Ideil.Term.Screen
import Ideil.Core.Text

/-!
# UI font metrics

The pixel chrome lays out text in the proportional UI font. The layout and the hit test are pure
(the reducer runs them). Thus the widths come from a table for which the GUI shell asks the back end
one time (`Backend.uiAdvances`, for each size and weight). The table has the height of the line box
and the advance of each character of `UiMetrics.chars`, in hundredths of a point.

* The real back end draws text with exactly these advances (no kerning), so a width calculated here
  is the drawn width.
* A character outside the table, or a face not in the table (the terminal, the stub, the tests),
  gets the fixed rule `defaultAdvance`. That rule gives 0.55 em (a wide character 1 em) and a line
  box of 1.2 em.
* A character is measured as the GUI draws it (`Ideil.Term.Screen.safeChar`). A bidirectional
  control or an invisible character is measured as its marker, and a control character as a space or
  U+FFFD.

## References

* `docs/design/pixel-chrome.md`: the pixel chrome.
-/

namespace Ideil.UI

/-- One size and weight of the UI font. -/
structure UiFace where
  /-- The font size in points. -/
  size : Nat
  /-- The weight (400 regular, 700 bold, and 600 and above counts as bold). -/
  weight : Nat := 400
  /-- Line box height (ascender to descender), points × 100. -/
  lineBox : Nat
  /-- Advances of `UiMetrics.chars`, points × 100. -/
  adv : Array Nat
deriving Repr, BEq, Inhabited

/-- The measured faces of the UI font, and the resources of the GUI that the pure layout must know.
-/
structure UiMetrics where
  /-- The measured faces (`faceKeys`). Empty outside the GUI. -/
  faces : Array UiFace := #[]
  /-- True if the Codicons font is available. Otherwise, the chrome draws its text stand-ins. -/
  icons : Bool := false
  /-- The PNG of the logo mark (`IdeilGui.Native.logoPath`). When it is empty, there is none, and
  the Welcome page shows its title alone. -/
  logo : String := ""
  /-- True if the shell stored the drawn file icons (`IdeilGui.FileIconStore`).
  `Ideil.UI.PxIcons.iconOp` draws them. -/
  fileIcons : Bool := false
deriving Repr, BEq, Inhabited

namespace UiMetrics

/-- The sizes and weights that the shell measures: 11 of VS Code (section headers, bold), 12 (status
bar) and 13 (tabs, lists). -/
def faceKeys : Array (Nat × Nat) :=
  #[(11, 400), (11, 700), (12, 400), (12, 700), (13, 400), (13, 700)]

/-- The symbols that the chrome shows in addition to ASCII and Latin-1. Then come the characters
that Lean source shows in the lists drawn in the UI font (search and reference rows, the outline).
These are Greek, subscripts and superscripts, and the common operators.

`defaultAdvance` measures a character outside the table, but the character is drawn with its real
advance. Thus each character that a row can hold must be here. A missing character, for example `₄`,
leaves a gap before a search hit. -/
def extraChars : String := "…•·⑂⊗⚠▤✓✗◦×‹›↑↓←→▸▾▴◂⟳⤢‖⌖⊢∀∃λ→↦≤≥≠∧∨¬ℕℤℝ⟨⟩▶◀▯▭─│" ++ leanChars ++
  "⇄\uFFFD"

where
  /-- Greek, sub- and superscripts and the operators of Lean and Mathlib source. -/
  leanChars : String :=
    "αβγδεζηθικμνξοπρςστυφχψωΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩ" ++
    "₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₒₓₕₖₗₘₙₚₛₜᵢⱼ⁰⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿᵀ" ++
    "∑∏∫∘≃≅≈≡∣∈∉⊆⊂⊇⊃∪∩⊓⊔⊤⊥∞↔⇒⇔⇐∅∂∇√⋯⬝∖≪≫ℚℂℓ∙⊕⊗′″†"

/-- The characters measured, in table order: ASCII 32..126, Latin-1 160..255, `extraChars`. -/
def chars : Array Char :=
  ((List.range 95).map (fun i => Char.ofNat (32 + i)) ++
    (List.range 96).map (fun i => Char.ofNat (160 + i)) ++
    extraChars.toList).toArray

/-- Index of `c` in `chars`. -/
def indexOf (c : Char) : Option Nat :=
  let n := c.toNat
  if 32 ≤ n && n ≤ 126 then some (n - 32)
  else if 160 ≤ n && n ≤ 255 then some (95 + n - 160)
  else (extraChars.toList.idxOf? c).map (191 + ·)

/-- The width rule without a table: 0.55 em, a wide character 1 em (points × 100). -/
def defaultAdvance (size : Nat) (c : Char) : Nat :=
  if Ideil.Term.charWidth c == 2 then size * 100 else size * 55

/-- The measured face of `size` whose weight class (bold: 600 and above) matches `weight`. The value
is `none` when the face is not measured. -/
def face? (m : UiMetrics) (size weight : Nat) : Option UiFace :=
  m.faces.find? fun f => f.size == size && (f.weight ≥ 600) == (weight ≥ 600)

/-- Advance of `c` as drawn (`Screen.safeChar`), points × 100. -/
def advance (m : UiMetrics) (size weight : Nat) (c : Char) : Nat :=
  let c := Ideil.Term.Screen.safeChar c
  match m.face? size weight, indexOf c with
  | some f, some i => f.adv.getD i (defaultAdvance size c)
  | _, _ => defaultAdvance size c

/-- Width of `s` as drawn (each character as `Screen.safeChar` shows it), points × 100. -/
def width (m : UiMetrics) (size weight : Nat) (s : String) : Nat :=
  let f := m.face? size weight
  s.foldl (init := 0) fun acc c => acc + let c := Ideil.Term.Screen.safeChar c
    match f, indexOf c with
    | some f, some i => f.adv.getD i (defaultAdvance size c)
    | _, _ => defaultAdvance size c

/-- Width of `s` in whole points (rounded up). -/
def widthPt (m : UiMetrics) (size weight : Nat) (s : String) : Nat :=
  (m.width size weight s + 99) / 100

/-- Line box height in whole points (rounded). -/
def lineBox (m : UiMetrics) (size weight : Nat := 400) : Nat :=
  ((m.face? size weight).map (·.lineBox)).getD (size * 120) / 100 +
    (if ((m.face? size weight).map (·.lineBox)).getD (size * 120) % 100 ≥ 50 then 1 else 0)

/-- `s` cut to at most `w` points. A cut text ends in `…`, and the real advance of `…` is kept free
for it. When no room is left next to it, the result is `""` (unlike the cell rule
`Layout.ellipsize`).

This is one pass over the start of the text, which the first character past `w` points ends. The
kept part is the prefix of `Ideil.Core.Text.takeWithin`. Thus a row cut from a very long text reads
only what it shows. -/
def ellipsize (m : UiMetrics) (size weight : Nat) (s : String) (w : Nat) : String := Id.run do
  let budget := w * 100 - min (w * 100) (m.advance size weight '…')
  let mut used := 0
  let mut kept : Array Char := #[]
  let mut full := false
  for ch in s.toSlice.chars do
    let a := m.advance size weight ch
    if used + a > w * 100 then
      return if kept.isEmpty && budget == 0 then "" else String.ofList kept.toList ++ "…"
    used := used + a
    if !full && used ≤ budget then kept := kept.push ch else full := true
  return s

/-- A table from `Backend.uiAdvances`' answer for one face (line box first, then `chars`). -/
def faceOf (size weight : Nat) (ans : Array Nat) : UiFace :=
  { size, weight, lineBox := ans.getD 0 (size * 120), adv := ans.extract 1 ans.size }

end UiMetrics

end Ideil.UI
