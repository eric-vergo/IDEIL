# WP3-E2b status: hover inside goals, coloured goal spans

**Done.** The infoview colours goal text by the delaborator's spans in both shells (constants in
the function colour, locals in the variable colour, keywords/sorts as keywords, literals as
numbers, metavariables dim; other text keeps the row's style) without changing a single
character or wrap of the layout, and shows `Goals accomplished ✓` (theme `success`) when the
declaration is done. With the pane focused, Left/Right on a goal/hypothesis row move a span
cursor (fold/unfold on toggle rows as before), F4 / Ctrl-K Ctrl-I shows the term's hover (name,
type, kind, where it is defined, docstring) in the hover box under the row, Enter on a constant
goes to its definition, a click on a span shows its hover (Ctrl-click: definition), and in the
GUI the mouse resting 600 ms on a span shows it (hand pointer over spans). The engine answers
lazily, one `hoverGoalTerm` per request: embedded computes, supervised forwards, external has
none.

Engine: `GoalPart`, `GoalTermHover`, `Engine.hoverGoalTerm` (`Types.lean`),
`Ideil/Engine/Embedded/GoalHover.lean` (new), `resolveTargets` factored out of `definitionAt`
(`GoTo.lean`), `Protocol`/`Worker`/`Supervised`/`Embedded` lines, CLI `--hover-goal L:C G P
LINE:COL FILE` (`EngineMain.lean`), `tests/engine/run.sh` `hovergoal` cases
(`features.hovergoal.18_24_0_{h1_0_0,h2_0_0,t_0_2}.expected`, Prelude `expect_line`).

UI: `Infoview.lean` (mirrors, `spanStyle`, `spanSegs`, `goalLines`, `wrapLineCellsSpans`,
`buildAll`/`rowSpans`/`selectedSpan?`/`spanAtCell?`, span cursor in `update`, highlight in
`render`, accomplished row), `Theme.lean`/`ThemeSpec.lean` (`success`, `infoStale` fields),
`State.lean` (`NavKind.goalHover`, `UIGoalTermHover`, `NavAnswer.goalHover`,
`EngineUpdate.goalHover`, `goalHoverAnchor?`), `Hover.lean` (`infoAt?`), `EngineBridge.lean`
(`uiSpanOf`, `uiGoalsOf` spans/accomplished, `spans := true`, nav tag 6 with the goals width),
`RunInfoview.lean` (`spanUnder`, `requestGoalHover`, F4, Enter, click, `clickable`), `RunNav.lean`
(`goalTermHoverText`, answer handling, mouse rest), `View.lean` (`hoverRect` for infoview anchors,
`clipDecos` under the box).

Tests: `ideil-engine-test` (goal-hover and `uiGoalsOf` sections), `ideil-test` `GoalHoverTests` (+24), `GuiFeatures` section 18
(+3), scenario `tests/scenarios/67_goal_hover.txt`, GUI script `tests/gui/goal_hover.txt`,
fixture `tests/fixtures/goalhover.lean`. Docs: `docs/decisions/WP3-E2b-goal-hover.md`,
`docs/THEMES.md` (which slots colour the infoview).

Deviations: see the decision file (`GoalPart`/`GoalTermHover` shape from the brief, field
appended last, 0-based `LINE:COL` in the CLI, `NavKind.goalHover … jump`, `Theme.success` /
`infoStale` fields, hand pointer over every hoverable span, box content order).
