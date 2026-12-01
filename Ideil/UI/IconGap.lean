/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.UiText

/-!
# Icon–label gaps

One table for the gap between an icon and the label after it in the pixel chrome. The values come
from the workbench CSS of VS Code 1.145.2, so no drawing site has its own constant. All values are
points.

* `label` (tabs, tree rows, file breadcrumbs, the links of the Welcome page): 6 after,
  `.monaco-icon-label:before { padding-right: 6px }`.
* `symbolCrumb` (the symbol icon of a breadcrumb): 1 before, 6 after,
  `.codicon[class*=codicon-symbol-] { padding: 0 1px }` and
  `.shows-symbol-icon … { padding-right: 6px }`.
* `status` (the codicon of a status bar item): a space at 12 points, the literal space of
  `$(icon) text`.
* `paneHeader` (the chevron and title of a pane header): 2 on each side,
  `.pane-header > .codicon:first-of-type { margin: 0 2px }`.
* `toast` (the icon of a notification): 4 after,
  `.notification-list-item-icon { margin-right: 4px }`.
* The twistie of a tree row (not a `Site`: `treeIndent`, `twistieGlyph`, `twistieBox`): the
  chevron 3 into a 22-point box, `.monaco-tl-twistie { width: 16px; padding-right: 6px;
  transform: translate(3px) }`.

## References

* `docs/design/chrome.md`: the measurements.
-/

namespace Ideil.UI.IconGap

/-- Where a label follows an icon. -/
inductive Site
  /-- The icon of a tab, a tree row, a file breadcrumb or a Welcome link. -/
  | label
  /-- The symbol icon of a breadcrumb. -/
  | symbolCrumb
  /-- The codicon of a status bar item. -/
  | status
  /-- The chevron of a pane header. -/
  | paneHeader
  /-- The icon of a notification. -/
  | toast
deriving Repr, BEq, Inhabited

/-- The width of the icon box in points (16: the codicon font size). -/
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

/-- Where the label starts when the leading gap of the icon (`before`) starts at `x` (points). -/
def labelX (m : UiMetrics) (s : Site) (x : Nat) : Nat := x + before s + icon + after m s

/-- The width that an icon and its gaps take before the label (points). -/
def lead (m : UiMetrics) (s : Site) : Nat := before s + icon + after m s

/-- The twistie padding of a tree row in points at `depth`. This is the `TreeRenderer` of VS Code:
`DefaultIndent + (depth − 1) × indent`, with `workbench.tree.indent` 8. -/
def treeIndent (depth : Nat) : Nat := 8 + 8 * depth
/-- The offset of the chevron glyph into its 16-point box (points). -/
def twistieGlyph : Nat := 3
/-- The width of the twistie box (16) plus its padding (6). The contents of a row start after it.
-/
def twistieBox : Nat := 16 + 6
/-- An indent guide of ancestor level `k` (`.monaco-tl-indent { left: 16px }`, `indent` apart). -/
def guideX (k : Nat) : Nat := 16 + 8 * k

end Ideil.UI.IconGap
