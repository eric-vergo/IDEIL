# WP3-E2b: hover inside goals, coloured goal spans in the infoview

Status: accepted (E2b)

Design: docs/plan3/engine.md §3.2 (with §3.1 and docs/decisions/WP3-E2a-spans.md). This file
records where the implementation chose or differs.

## Engine

- `Types.lean` (`-- E2b begin/end`): `GoalPart (target | hyp i | value i)` and
  `GoalTermHover {kind : String, name? : Option String, typeText, doc?, defOf? : Option Location}`,
  both `BEq, Repr, Inhabited, ToJson, FromJson`. **Deviation from engine.md §1** (which has
  `hypType/hypValue` and `kind : SpanKind`): the task brief's shape is used; `kind` is the span
  kind's word (`const`, `local`, `sort`, `literal`, `mvar`) and `name?` carries the constant's full
  name or the local's user name, so the UI mirror is a plain copy.
- `Engine.hoverGoalTerm pos goalIdx part line col (width := 120)` is the **last** `Engine` field
  (after `verify`, not after `goalsStructuredAt`): append-only, no reordering of the structure.
  Engine field checklist: `Protocol.Req.hoverGoalTerm pos goalIdx part line col width`,
  `Resp.goalHover`, `Worker.query`, `Supervised` (query timeout), `Embedded.create`; external:
  the default (`none`).
- `Ideil/Engine/Embedded/GoalHover.lean`: the goals are recomputed with the same lookup and order
  as `tacticGoalsStructured` / `termGoalStructured` (`findGoalsAt?`, `useAfter` → `mctxAfter`,
  goals concatenated over the results; else the term goal with a fresh mvar). Hypothesis index `i`
  is the index into `Goal.hyps` (a bundle), so `goalHypExprs` replays `goalToPlain`'s bundling
  (same `pp.auxDecls` / `implementationDetailHyps` filters, same `instantiateMVars`). A hidden
  `let` value (`⋯`) answers `none`.
- `hoverInExpr`: `ppExprWithInfos` + `prettyTagged` at the request's width, then `flatten` (E2a)
  to find the **span** under `(line, col)` and `innermostTagAt` for its info. The span decides
  the kind, so the answer agrees with the colour the user sees: `other`/`keyword`/blank → `none`;
  a `const` span that is an application head (E2a's `TagKind.head?`, the innermost tag is the
  application) takes the head constant (with its levels) from the tag's expression, else
  `mkConstWithLevelParams`. Types run under the tag's own `lctx` (bound variables of `∀`/`fun`
  are in the delaborator's local context), `inferType` + `ppExpr … |>.pretty width`; failures
  give an empty `typeText` rather than no hover. `doc? := findDocString?`, `defOf?` = the first
  `declTargets n` resolved by `resolveTargets`, factored out of `definitionAt` (same SrcPath
  resolution, same `""` path when the source is missing).
- CLI `--hover-goal L:C G P LINE:COL FILE`: `L:C` 1-based like every other position flag,
  **`LINE:COL` 0-based** (the `@<k>: s-e` coordinates `--goals-structured --spans` prints, i.e.
  into the part's text, not the infoview row). Output: `kind[ name]`, type lines, `---`, doc,
  `def <location>` with `$SYSROOT`/`$ROOT`/`$DIR` substituted. Fixtures
  `features.hovergoal.18_24_0_h1_0_0` (`Nat`, `def $SYSROOT/src/lean/Init/Prelude.lean …`),
  `…_h2_0_0` (local `p : Prop`), `…_t_0_2` (the `∧`: `none`); embedded = supervised;
  `expect_line` checks the Prelude target.

## UI

- Mirrors in `Infoview.lean`: `UISpan {start stop kind name?}`, `UIHyp.typeSpans/valueSpans`,
  `UIGoal.typeSpans`, `UIGoals.accomplished`, `UIGoalPart`, `SpanRef`; `UIGoalTermHover` in
  `State.lean` (needs `UILocation`). `EngineBridge.uiGoalsOf` copies spans and `accomplished`; the
  bridge now always asks `goalsStructuredAt … (spans := true)` (the text is byte-identical, E2a).
- `NavKind.goalHover goalIdx part line col (jump := false)` (tag 6), `EngineUpdate.goalHover`,
  `NavAnswer.goalHover`; `NavRequest.pos` is the infoview's goals position (cursor or pinned),
  and the bridge passes the same width it asks goals with (`infoWidth - 6`, min 20), so the
  engine re-prints exactly the shown text. Single flight per kind as every nav request.
  **Addition:** `jump` (Enter / Ctrl-click on a `const` span) makes the answer go to `defOf?`
  (`gotoLocation`: nav push, read-only outside the workspace) instead of showing the box.
- Colours (`Infoview.spanStyle`, both shells, no new theme slot): `const` → `token .function`,
  `local` → `token .variable`, `keyword`/`sort` → `token .keyword`, `literal` → `token .number`,
  `mvar` → `infoStale`'s fg, `other` → the row's style. Only fg/bold/italic of the token style
  are taken, the row's bold is kept (targets stay bold). The text and wrapping are unchanged:
  `goalLines` splits each row into the same characters (unit-checked: rows with and without
  spans are identical); the style travels per character through `wrapItems`, so wrapped rows
  stay aligned. **`Theme` gains `success` and `infoStale`** (slots existed since U10a; `ofSpec`
  / `themeSlot?` read them, `dark16.success := green` as `extras16`), so the
  `Goals accomplished ✓` row (when `accomplished`, no goals and no note) is `th.success`.
- Span cursor: `InfoviewState.spanSel` indexes the selected row's hoverable spans
  (`rowSpans`: per row, `[c0, c1)` cell columns, computed by `wrapLineCellsSpans` alongside the
  cells). Left/Right on a toggle row fold/unfold as before (U11); on any other row with spans they
  move the cursor (Right from none = first span, Left from the first = none); other keys, a new
  goal set and a press clear it. The span is drawn underlined/bold and not reversed inside the
  reversed selected row (`popupSel` with `underline` when it is not reverse video).
- Hover: F4 / Ctrl-K Ctrl-I with the infoview focused (`RunInfoview.handle .hover`, before
  RunNav) asks for the span under the cursor, else the row's first span, else says so. Enter on
  a span: `const` → jump, other kinds → hover. A left click on a span selects it and asks for its
  hover (Ctrl-click on a `const` jumps). GUI: the editor's mouse-rest timer (`hoverRestMs` 600 ms,
  `navTick`) also fires over an infoview span (`RunInfoview.spanUnder`), moving away closes it
  (unchanged `byMouse` logic). The pointer is a hand over every hoverable span (all of them
  react to a click), not only `const`.
- The box: `HoverState.infoAt? = (row, cellCol)`; `View.hoverRect` places it below/above that
  infoview row inside the infoview plus the text area to its left (so a 60-column box fits), and
  hides it when the row scrolled out. The GUI clips the pane edge lines under it (`clipDecos`).
  Content: `name : type` (bold), `(kind) defined in File.lean:L (Module)`, then the docstring
  (the definition line comes before the doc so the 8-row cap never cuts it). Esc closes it (the
  existing popup Esc), as does any key.
- Laziness: nothing is computed per span on cursor moves; one `hoverGoalTerm` per F4/Enter/
  click/mouse rest.

## Tests

`ideil-engine-test`: `GoalPart`/`GoalTermHover`/protocol round trips, `hoverInExpr` on a const
(`Nat.succ : Nat → Nat`, Prelude target), a local, an `other` span (`none`), past the line end;
`uiGoalsOf` copies spans and `accomplished`. `ideil-test` (`GoalHoverTests`, 24 checks): colours,
unchanged rows, wrapped target alignment and `rowSpans` on the continuation row, span cursor
moves / highlight / fold on a header, F4 → `NavKind.goalHover` with the anchor, the box under the
row, Enter → `openFile` + nav push, click → hover, `clickable`, `Goals accomplished ✓`.
`GuiFeatures` 18: `Nat` in the function colour in the GUI frame, its own stub run, the hand.
Scenario `67_goal_hover` (embedded, 24-bit). GUI script `tests/gui/goal_hover.txt`
(`scripts/gui-drive.sh … tests/fixtures/goalhover.lean`, `IDEIL_INFOVIEW_AUTO=off`).

## Open

- Stretch `HoverInfo.signatureSpans` not done.
- A hover asked while the goals are stale (the engine re-elaborated after the goals arrived)
  may describe the new goals' term at the same coordinates; the UI does not refuse it.
- Scenarios 35/36 and `test_engine_ui.test_goals_pane` now expect `Goals accomplished ✓` where they expected `No goals` after the finished proof (same row; external engine still `No goals`).
- In the GUI, F6 reaches the sidebar before the infoview; the drive script focuses the pane
  with a click on its title.
