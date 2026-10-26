# WP3-E3 status: code actions ("Try this", quick fixes)

**Done.** The engine answers code actions for a range: Lean's own providers through
`handleCodeAction` (`Try this:` from `exact?`/`apply?`/`simp?`…, the `#guard_msgs` update, and any
Mathlib/Batteries provider in the environment), lazy ones resolved, normalised to this document's
codepoint edits (other files / overlaps / no edit → `unavailable?`), plus IDEIL's own
"Prefix unused variable `x` with `_`". Embedded computes, supervised forwards, external has none.
In both shells the cursor line's actions are asked 300 ms after the cursor rests (never
blocking typing; stale answers dropped by line and edit generation), shown as a lightbulb in the
free marker cell (`*` TUI, `✦` GUI) and `N fixes (Alt-Enter)` (GUI `Cmd-.`) in the status bar;
Alt-Enter (GUI also Ctrl-. / Cmd-.), the palette / Edit menu "Quick Fix…" and the text context
menu open a pick (preferred first, unavailable ones with their reason); Enter applies the edit as
one undo step.

Engine: `CodeAction`, `Engine.codeActionsAt` (`Types.lean`), `Ideil/Engine/Embedded/CodeActions.lean`
(new: `normalise`, `sortEditsDesc`, `unusedVariableActionsOf`, `codeActionsAt`),
`Protocol`/`Worker`/`Supervised`/`Embedded` lines, CLI `--code-actions L:C FILE`
(`EngineMain.lean`), fixture `tests/engine/fixtures/actions.lean` with
`actions.actions.{2_3,3_17,6_1}.expected` and `actions.diags.expected`, `run.sh` `actions` mode.

UI: `State.lean` (`NavKind.codeActions`, `UICodeAction`, `CodeActionTrack`,
`NavAnswer.codeActions`, `EngineUpdate.codeActions`, `EditorDoc.codeActions/editGen/caTrack`,
`navAnswered`/`navSeenAt`), `Ideil/UI/CodeActions.lean` (new: kick/debounce, answer, pick,
apply, `RunCodeActions.handle`), `EngineBridge.lean` (`uiCodeActionOf`, tag 7, external
answer), `RunNav.lean` (answer, `navAnswered`), `Update.lean` (pick accept, hook line),
`Run.lean` (handler), `View.lean` (lightbulb, status part), `Commands.lean` (`quickFix`),
`KeyMap.lean` (Alt-Enter, GUI Ctrl-.), `QuickPick.lean` (`PickAction.codeAction`),
`ContextMenu.lean`/`RunMenu.lean` (Quick Fix…), `IdeilGui/Keys.lean` (KEY_PERIOD),
`IdeilGui/Menu.lean` (Edit menu).

Tests: `ideil-engine-test` (+15), `ideil-test` `CodeActionsT` (+36), `GuiFeatures` 20 (+2),
scenario `tests/scenarios/71_code_actions.txt`. Docs: `docs/decisions/WP3-E3-code-actions.md`,
`docs/MAC-APP.md`, `tests/scenarios/README.md`.

Deviations (decision file): `TextEdit.newText` kept; `codeActionsAt` appended last; the answer's
`Nat` is the request id; `editGen` instead of the engine version; the automatic request waits for
a free nav slot; `✦` not `💡`; Alt-Enter replaces Replace All's binding (still replace all with
the replace row open); `no edits` as a fourth unavailable reason; the unknown-identifier action
returns nothing without a watchdog.
