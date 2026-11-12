/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.UiText

/-!
# Icon–label gaps

One table for the gap between an icon and the label after it in the pixel chrome, from VS Code
1.145.2's workbench CSS, so no drawing site has its own constant. All values are points.

* `label` (tabs, tree rows, file breadcrumbs, the Welcome page's links): 6 after,
  `.monaco-icon-label:before { padding-right: 6px }`.
* `symbolCrumb` (a breadcrumb's symbol icon): 1 before, 6 after,
  `.codicon[class*=codicon-symbol-] { padding: 0 1px }` and
  `.shows-symbol-icon … { padding-right: 6px }`.
* `status` (a status bar item's codicon): a space at 12 points, the literal space of
  `$(icon) text`.
* `paneHeader` (a pane header's chevron and title): 2 on each side,
  `.pane-header > .codicon:first-of-type { margin: 0 2px }`.
* `toast` (a notification's icon): 4 after, `.notification-list-item-icon { margin-right: 4px }`.
* A tree row's twistie (not a `Site`: `treeIndent`, `twistieGlyph`, `twistieBox`): the chevron 3
  into a 22-point box, `.monaco-tl-twistie { width: 16px; padding-right: 6px;
  transform: translate(3px) }`.

## References

* `docs/decisions/WP5-V5-spacing.md`: the measurements.
-/

namespace Ideil.UI.IconGap

/-- Where an icon is followed by its label. -/
inductive Site
  /-- A tab's, tree row's, file breadcrumb's or Welcome link's icon. -/
  | label
  /-- A breadcrumb's symbol icon. -/
  | symbolCrumb
  /-- A status bar item's codicon. -/
  | status
  /-- A pane header's chevron. -/
  | paneHeader
  /-- A notification's icon. -/
  | toast
deriving Repr, BEq, Inhabited

/-- The icon box's width in points (16: the codicon font size). -/
def icon : Nat := 16

/-- The gap after the icon box (points). -/
def after (m : UiMetrics) : Site → Nat
  | .label => 6
  | .symbolCrumb => 6
  | .status => m.widthPt 12 400 " "
  | .paneHeader => 2
  | .toast => 4

/-- The space before the icon box (points). -/
def before : Site → Nat
  | .symbolCrumb => 1
  | .paneHeader => 2
  | _ => 0

/-- Where the label starts when the icon's leading gap (`before`) starts at `x` (points). -/
def labelX (m : UiMetrics) (s : Site) (x : Nat) : Nat := x + before s + icon + after m s

/-- The width an icon and its gaps take before the label (points). -/
def lead (m : UiMetrics) (s : Site) : Nat := before s + icon + after m s

/-- A tree row's twistie padding in points at `depth` (VS Code's `TreeRenderer`: `DefaultIndent +
(depth − 1) × indent`, `workbench.tree.indent` 8). -/
def treeIndent (depth : Nat) : Nat := 8 + 8 * depth
/-- The chevron glyph's offset into its 16-point box (points). -/
def twistieGlyph : Nat := 3
/-- The twistie box's width (16) plus its padding (6), after which a row's contents start. -/
def twistieBox : Nat := 16 + 6
/-- An indent guide of ancestor level `k` (`.monaco-tl-indent { left: 16px }`, `indent` apart). -/
def guideX (k : Nat) : Nat := 16 + 8 * k

end Ideil.UI.IconGap
