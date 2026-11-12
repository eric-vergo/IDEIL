/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.UiText

/-!
# Icon–label gaps (round 5 V5, VIS-023)

One table for the gap between an icon and the label after it in the pixel chrome, from VS Code
1.145.2's workbench CSS (`docs/decisions/WP5-V5-spacing.md`), so no drawing site has its own
constant:

| Site | Gap | CSS |
|---|---|---|
| `label`: tabs, tree rows, file breadcrumbs, the Welcome page's links | 6 | `.monaco-icon-label:before { padding-right: 6px }` |
| `symbolCrumb`: a breadcrumb's symbol icon | 1 before, 6 after | `.codicon[class*=codicon-symbol-] { padding: 0 1px }`, `.shows-symbol-icon … { padding-right: 6px }` |
| `status`: a status bar item's codicon | a space at 12 | `$(icon) text`: the label's literal space |
| `twistie`: a tree row's chevron and its contents | 3 in, 22 box | `.monaco-tl-twistie { width: 16px; padding-right: 6px; transform: translate(3px) }` |
| `paneHeader`: a pane header's chevron and title | 2 each side | `.pane-header > .codicon:first-of-type { margin: 0 2px }` |
| `toast`: a notification's icon | 4 | `.notification-list-item-icon { margin-right: 4px }` |
-/

namespace Ideil.UI.IconGap

/-- Where an icon is followed by its label. -/
inductive Site | label | symbolCrumb | status | paneHeader | toast
deriving Repr, BEq, Inhabited

/-- The icon box (16: the codicon font size). -/
def icon : Nat := 16

/-- The gap after the icon box (points). -/
def after (m : UiMetrics) : Site → Nat
  | .label => 6
  | .symbolCrumb => 6
  | .status => m.widthPt 12 400 " "
  | .paneHeader => 2
  | .toast => 4

/-- The space before the icon box. -/
def before : Site → Nat
  | .symbolCrumb => 1
  | .paneHeader => 2
  | _ => 0

/-- An icon at `x` and its label: where the label starts. -/
def labelX (m : UiMetrics) (s : Site) (x : Nat) : Nat := x + before s + icon + after m s

/-- The width an icon and its gaps take before the label. -/
def lead (m : UiMetrics) (s : Site) : Nat := before s + icon + after m s

/-- A tree row (VS Code's `TreeRenderer`): the twistie's padding `8 + 8 × depth`
(`DefaultIndent + (depth − 1) × indent`, `workbench.tree.indent` 8), the chevron glyph 3 into its
16 point box, the contents after the 16 + 6 box. -/
def treeIndent (depth : Nat) : Nat := 8 + 8 * depth
def twistieGlyph : Nat := 3
def twistieBox : Nat := 16 + 6
/-- An indent guide of ancestor level `k` (`.monaco-tl-indent { left: 16px }`, `indent` apart). -/
def guideX (k : Nat) : Nat := 16 + 8 * k

end Ideil.UI.IconGap
