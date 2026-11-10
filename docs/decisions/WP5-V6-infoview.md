# WP5-V6: the infoview body on the pixel layer (VIS-060)

Model: the Lean 4 extension's infoview (leanprover.lean4-0.0.240, `dist/lean4-infoview/index.css`
and its React tree, read-only). Its body has no font of its own, so prose is the webview's UI font
(`--vscode-font-family`, 13 px): the `<summary>` heads ("Tactic state", "Messages", "All Messages"),
the goal count `<strong class="goal-goals">` (`lean4.infoView.goalCount`); the goals are `font-code`
(the editor font, 12 / 18): hypothesis names `.goal-hyp` (`lean4.infoView.hypothesisName`, dark
`#FFCC00`), the turnstile `<strong class="goal-vdash">` (`lean4.infoView.turnstile`, `#569CD6`), case
labels `.goal-case` (`lean4.infoView.caseLabel`, `#A1DF90`); messages carry `codicon-error /
warning / info`; "Restart File" is a `vscode-button` (primary).

Decisions:
- The body keeps its cell rows (`Infoview.render`): every row's toggle, jump target, hover spans,
  selection and copy are unchanged, and the code rows are drawn by the cell tile (the cell font is
  the editor font). `PxInfoBody` draws over the prose / control rows on their own row bands
  (the infoview tile's rows, the cell height): section heads (UI font 13, `chevron-down/right` 16,
  the count bold in the turnstile colour, which equals `goalCount` in every preset), goal heads (a
  14 point chevron over the `▾ ` cells), message heads (the severity codicon in the three leading
  blank cells), and the restart row (a 26 point primary button reaching into the blank row above;
  a point on it is the restart row's cell).
- Rows stay 18 points (the cell height), not the `<summary>`'s 8 px margins: the rows are the
  reducer's rows, and keeping one row band per row keeps every cell rule exact.
- Twisties: VS Code's tree chevrons rather than the browser's `<summary>` triangle (the rest of the
  chrome uses the chevrons).
- Colours: `InfoviewState.gui` (set when the state has pixel geometry) styles the names, the
  turnstile, the case labels and the goal text from the theme's `infoview.*` slots; the terminal (and
  `IDEIL_PX_CHROME=off`) keeps the old styles (cyan bold target). The V2 slots `infoview.hyp`,
  `infoview.turnstile`, `infoview.case` are generated from the extension's `contributes.colors`
  (`scripts/gen-theme-vscode.py`, new key kind `lean4:<id>`); V2 had approximated them with token
  colours it could not check against an infoview. Light 2026 takes the extension's light values
  (`#CC7A00`, `#367CB6`, `#1F7A1F`); the first two are below 4.5:1 on white and are listed as the
  extension's own in the contrast check.
- Not changed: the header (file:line:col, pin, pause) is V3's strip; the selection is the cell row's
  selection (a section head redraws it); hover on terms is the existing span hover.
