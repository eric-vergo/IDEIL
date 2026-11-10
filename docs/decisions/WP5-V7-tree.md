# WP5-V7: the Explorer's inline name input (VIS-080)

Model: VS Code 1.145.2's explorer (`ExplorerView` `renderInputBox`, the `JK` edit box wrapper and
`validateFileName` in `workbench.desktop.main.js`; `.explorer-item .monaco-inputbox` and
`.monaco-inputbox-message` in the CSS; `inputValidation.*` from `2026-dark.json` / `2026-light.json`).

- The prompt stays the reducer's quick-pick input (`treeOpPrompt`: keys, Enter → `treeOpAccept`,
  Esc); with pixel chrome and the side bar showing its place (`State.treeInline?`) it is drawn in
  the tree instead of the centred widget (`pickGeo?` is `none` then, so no box, no `pick.*` target).
  The terminal and `IDEIL_PX_CHROME=off` keep the quick input unchanged.
- Place: rename on the row itself; New Folder right under the folder's row; New File after the
  folder's sub-folders (where VS Code's empty placeholder sorts). The rows below an inserted row are
  drawn one lower; a press on them is translated back to the tree row it shows
  (`treeInlineMouse?`), so selection / open act on what was clicked.
- Blur as VS Code (`_finish(inputBox.isInputValid())`): a press anywhere but the input commits a
  valid name (else cancels), then the press acts as usual. Enter validates first: an invalid name
  keeps the input open with its message (VS Code: `validate() || finish(true)`).
- Messages: VS Code's strings (empty, leading slash, duplicate with the name bold, `.`/`..`
  invalid, leading/trailing whitespace as a warning); IDEIL also refuses a `/` inside (VS Code
  would create the folders on the way; IDEIL's job cannot). Box: the input's width under it, 12 pt
  on 17, padding 5, wrapped. Colours: Dark 2026 / Light 2026 values by the editor background's
  brightness (no theme slots for `inputValidation.*`; other presets get the 2026 ones).
- Kept from IDEIL: the default name (`new-file.lean` / `new-folder`) prefilled and selected (VS
  Code starts empty) — it is the mouse-only path (`targets_mouse`: a press elsewhere commits it);
  rename selects the whole name (VS Code the base name; the quick-pick input has no partial
  selection). No toast with the place (the tree shows it).
