# WP5-V5: IDEIL pages on the pixel layer (VIS-047, VIS-053)

These pages have no VS Code original; they follow the rest of the chrome.

- Key reference (`Ideil/UI/PxHelp.lean`): a centred widget like the quick pick (widget background,
  1 point border, r8, `shadow-xl`), a 35 point header ("Keyboard Shortcuts", a hint, a 22 point close
  action), 22 point rows: the command's title left, its keys as VS Code's key caps right
  (`PxPick.keyCapOps`, shared with the quick pick's caps), the legend dim. The reducer's box, scroll
  (Up / Down / PgUp / wheel) and close rules are unchanged; the rows scroll by the same fraction.
  No search: the key reference never had one. Targets `help`, `help.close`. The cell tile of the
  reference is no longer drawn.
- Theme editor (`Ideil/UI/PxThemeEd.lean`): the slot list in pixels over its cells (a 32 point bar
  with Save as a primary button and Reset / Light+ as secondary ones, 22 point rows with group headers,
  the key, the colours as rounded chips with their hex, the B I U R flags, the selection with the focus
  outline, the action row as small buttons). Each control stands for its cell; the rows scroll so the
  selected slot is in view. The live sample stays cells (it is the editor drawing the sample text) and
  so does the colour picker (the list's ops are clipped around its box). Targets `theme.list`,
  `theme.slot:<key>`, `theme.button:<label>`, `theme.action:<label>`.
- Gutter marks (`Ideil/UI/PxGutter.lean`): the marker column's letters became codicons (VIS-053).
- Left as cells (VISUAL VIS-047, partly fixed): the theme editor's sample and colour picker, Find in
  Files results, references, the sorry tracker list, the scratchpad and terminal headers, the image
  viewer's info row. Each would follow the same pattern (rows standing for their cells); time went to
  items 1–6.
