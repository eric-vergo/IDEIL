# WP3-E3: code actions ("Try this", quick fixes)

Status: accepted (E3)

Design: docs/plan3/engine.md §4 (with its UI contract paragraph) and the E3 row of
docs/PLAN-3.md. This file records where the implementation chose or differs.

## Engine

- `Types.lean` (`-- E3 begin/end`): `CodeAction {title, kind?, isPreferred, edits, unavailable?}`,
  `BEq, Repr, Inhabited, ToJson, FromJson`. `TextEdit` already existed (round 2 rename) with the
  field **`newText`**, not `text`: kept (renaming it would break `renameAt` and its wire format).
- `Engine.codeActionsAt (range)` is the **last** `Engine` field (after `hoverGoalTerm`), as E2b
  did: append-only. Engine field checklist: `Protocol.Req.codeActionsAt range`,
  `Resp.codeActions`, `Worker.query`, `Supervised` (query timeout), `Embedded.create`; external:
  the default `#[]`.
- `Ideil/Engine/Embedded/CodeActions.lean`: `handleCodeAction` (every registered provider; core
  4.35 gives `Try this` and `#guard_msgs`, Mathlib/Batteries providers come through the
  environment), lazy actions resolved with `handleCodeActionResolve` in the same request
  context, `runRequest` with the goal timeout (an `update` cancels it: the answer is then `#[]`).
- `handleUnknownIdentifierCodeAction` is called only when an `Unknown identifier` error meets the
  range. **It answers `#[]` in IDEIL today**: it asks the watchdog (`$/lean/queryModule`) which
  modules declare the name, and the embedded engine has no watchdog (its `serverRequestEmitter`
  fails, the handler then returns nothing). Wiring it would need a module index of the search
  path; left open.
- `normalise uri text ca`: edits from `changes?[uri]` and `documentChanges?` `.edit` entries for
  the document, converted with `Range.ofLsp` (UTF-16 → codepoints), sorted descending (start,
  then stop). `unavailable?` (edits cleared): `edits another file` (any non-empty edit for another
  URI, or a create/rename/delete), `overlapping edits` (two edits overlap, or start at the same
  place and one replaces text), the provider's `disabled?` reason, and **`no edits`** (an action
  with no edit at all, i.e. command-only, or an empty `WorkspaceEdit`; the spec's "empty" case).
- `unusedVariableActionsOf`: one action per visible diagnostic tagged `unusedVariable` that meets
  the range, title `` Prefix unused variable `m` with `_` ``, kind `quickfix`, **preferred**, an
  insertion of `_` at the name's start; skipped when the name already starts with `_`. Lean's own
  hint (`[apply] _m` in the message) is a widget, not a code action, so there is no duplicate.
- Ranges meet inclusively (`rangesMeet`): a cursor `p-p` hits a diagnostic containing `p`.
- CLI `--code-actions L:C FILE` (1-based): queries the empty range `p-p`; output as specified,
  plus: a newline in an edit's text prints as `⏎` (the `#guard_msgs` update replaces a docstring
  line), kind `-` when the provider gave none. `--engine external` prints `unavailable` like
  every other editor feature.
- Fixture `tests/engine/fixtures/actions.lean` exactly as §4. Expected:
  `actions.actions.2_3` (`Try this: exact Nat.add_comm a b	quickfix	preferred=false`,
  `  2:3-2:9 -> exact Nat.add_comm a b`), `actions.actions.3_17` (the `_` fix,
  `  3:17-3:17 -> _`), `actions.actions.6_1` (`Update #guard_msgs with generated message`),
  `actions.diags` (all three engines agree). `run.sh` gains the `actions` mode (embedded and
  supervised, compared with each other) and two `expect_line`s.

## Bridge

- `NavKind.codeActions (line)`, tag **7** (the slot E1b's comment reserved); `NavAnswer.codeActions`;
  `EngineUpdate.codeActions : Option (Nat × Array UICodeAction)` where the `Nat` is the
  **request id** (as every other nav answer), not the line: the reducer knows the line and
  version from the request it recorded. `UICodeAction {title, kind?, isPreferred, edits :
  Array UITextEdit, unavailable?}`, reusing round 2's `UITextEdit {start stop newText}`.
- The bridge asks `codeActionsAt ⟨⟨line, 0⟩, ⟨line, len⟩⟩` (the request's `pos` is the line end):
  the whole cursor line, so a fix anywhere on it shows (Lean's `Try this` provider matches by
  line anyway). External engine: `unavailableAnswer` answers an empty list, with the message
  `Not available with the external engine` for an explicit request only (none for the automatic
  ones); a read-only tab answers empty too.

## UI

- **Edit generation instead of the engine version.** The reducer does not see the bridge's
  version numbers, so `EditorDoc.editGen` counts `Cmd.docChanged` (one hook line in
  `State.update`: `codeActionsKick`). `EditorDoc.codeActions : Option (line × editGen ×
  actions)`; `currentCodeActions` is non-empty only while both are the cursor's. The bridge only
  starts a nav request once the engine holds the current text, and an `update` cancels the
  embedded request, so an answer always belongs to the generation it was asked at.
- **The single nav slot is shared, so the automatic request waits for it** (otherwise it would
  replace a pending completion or hover and the bridge would never start it): it goes into
  `navReq?` only when no completion is pending and the latest request has been answered
  (`State.navAnswered`, one line in `navTick`), is itself a code-action request, or is older
  than 5 s (`navSeenAt`; requests that never get an answer, e.g. a hover on the external engine,
  must not block code actions forever). Debounce: the cursor's (line, generation) must stay the
  same for 300 ms of ticks; each pair is asked once.
- Lightbulb: TUI `*`, GUI `✦`, both in `th.accent` bold, in the marker cell of the cursor line,
  last in the chain (diagnostic `E/W/I` > progress `▎` > git > lightbulb). Not `💡`: the GUI's
  fallback glyph loader has no colour emoji, and it is two cells wide.
- Status bar: ` | 1 fix (Alt-Enter)` / ` | N fixes (Alt-Enter)` (GUI `Cmd-.`), appended before
  the git part and the help hint, only when the whole bar fits with it.
- Keys: **Alt-Enter was Replace All** (global, round 2). It is now Quick Fix (the only Alt-Enter
  row, so `no TUI key collision` holds); Quick Fix runs Replace All instead while the find bar's
  replace row is open, and the focused find bar handles Alt-Enter itself as before (scenario
  `32_replace_all` unchanged). GUI: Ctrl-. (`IdeilGui/Keys.lean` maps KEY_PERIOD with Ctrl to
  `.char '.'` + ctrl; Cmd-. arrives the same way). Palette `Quick Fix…` (`Command.quickFix`), the
  Edit menu entry, and "Quick Fix…" in the text context menu when the line has actions.
- Quick pick: the `symbols` list mode with `titleOverride? := "Quick Fix (Enter applies, Esc
  closes)"`, a new `PickAction.codeAction i`; preferred first, then the engine's order;
  unavailable rows keep their title and show `unavailable: <reason>` in the dimmed detail column
  (Enter on one says `Cannot apply "<title>": <reason>`). Alt-Enter before the answer arrived
  asks at once (not automatic) and opens the pick when it comes (`No code actions here` when
  empty; the external engine's message is kept).
- Apply: `applyTextEdits` inside one `State.edit` with undo groups broken before and after (one
  Ctrl-Z reverts), cursor at the end of the edit that comes first in the document (start +
  extent of its new text), message `Applied: <title>`.

## Tests

`ideil-engine-test` (+15): `normalise` sort / `changes?` map / overlap / other URI / empty /
preferred, unused-variable title and range, `CodeAction`/`Req`/`Resp` JSON round trips,
`uiCodeActionOf`, `unavailableAnswer` (message only for explicit requests), tag 7. `ideil-test`
`CodeActionsT` (+36): lightbulb only on the cursor line and only when the marker cell is free (diag
and progress win), GUI `✦`, status text, debounce (not before 300 ms, once), stale drop by id,
generation and line, typing restarts the debounce, an unanswered hover keeps the slot until 5 s,
pick order, Alt-Enter → pick → apply → one Ctrl-Z, two edits, unavailable refused, Ctrl-.,
palette, Replace All with the replace row open, Alt-Enter before the answer, external message,
context menu. `GuiFeatures` 20 (+2): `✦` in the frame and the stub's run, Ctrl-. opens the pick.
Scenario `71_code_actions`.

## Open

- `handleUnknownIdentifierCodeAction` needs a module index (see above).
- `exact?`/`simp?` on Mathlib-backed goals (QA-3): the suggestion is computed during elaboration,
  the code action only reads the info tree, so the request is fast once the command finished;
  while it elaborates, `handleCodeAction` waits for the snapshot up to the goal timeout and the
  answer is empty (the next cursor move or edit asks again). Not measured on Mathlib here.
- The lightbulb is not shown on lines whose marker cell holds a diagnostic, which is where most
  fixes are (the `Try this` info, the unused-variable warning); the status part is the reliable
  hint there.
