# WP5-V5: icon–label gaps from one table (VIS-023) and VS Code's tree geometry

`Ideil/UI/IconGap.lean` holds every icon-to-label gap the chrome uses, each from VS Code 1.145.2's
CSS (the table is the module doc): tabs, tree rows, file breadcrumbs and the Welcome links 16 + 6
(`.monaco-icon-label:before { padding-right: 6px }`); a breadcrumb's symbol icon 1 + 16 + 6 (V3 had
16 + 3 for both); a status bar codicon its label's space (`$(icon) text`; the language status `{}`
is now the `bracket` codicon, VIS-023); pane headers 2 + 16 + 2. Tree rows follow `TreeRenderer`:
the twistie padded `8 + 8 × (depth − 1)` (`DefaultIndent` 8, `workbench.tree.indent` 8), its
chevron 3 into its 16 point box (`translate(3px)`), the 22 point twistie (16 + `padding-right` 6)
before the icon, so the label is 44 after the indent at every depth; indent guides at `16 + 8k`
(`.monaco-tl-indent { left: 16px }`). V4 had taken these from the CSS without the running VS Code's
side bar open and had the chevron 3 and the label 2 points too far left.
