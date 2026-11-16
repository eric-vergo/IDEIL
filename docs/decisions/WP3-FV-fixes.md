# WP3-FV: fix pass for the end-of-round verification (QA6-519..523)

The bugs are in `docs/qa/BUGS.md` ("Round 3: verification"); the found-by pass is
`docs/qa/round4/VERIFY.md` (V). Tests: `LeanTests/KeySequenceRegressions.lean` (run by `ideil-gui-test`),
`LeanTests/Engine.lean` (`watchdogTests` F-V rows, `sorryActionTests`, run by
`ideil-engine-test`), `tests/engine/watchdog.sh` case 1b (sourced by `tests/engine/run.sh`), the
fixtures `tests/engine/fixtures/sorryaction.lean` and `sorryterm.lean` (`--code-actions`,
embedded == supervised, two `expect_line`s in `run.sh`), the pty scenario
`tests/scenarios/FV_QA6-519_terminal_app_shift_f10.txt`. Checked with real input (VERIFY.md,
addendum F-V).

## QA6-519: Terminal.app's shifted function keys

Measured in a Terminal.app window (default profile, `cat -v`, System Events `key code … using
shift down`): Shift-F1..F4 send **nothing**; Shift-F5..F12 send `ESC [25~ [26~ [28~ [29~ [31~
[32~ [33~ [34~`, the VT220 F13..F20 numbering; F10 is `ESC [21~`. `Input.csiEvent` maps those
eight codes to `fn 5..12` with `shift` set (an xterm modifier parameter on top is kept, so
`ESC [32;5~` is Ctrl-Shift-F10). IDEIL has no F13..F20 of its own, so nothing is lost; the xterm
`;2~` forms, F11 (`[23~`) and F12 (`[24~`) are unchanged. Shift-F1..F4 cannot be fixed in IDEIL
(Terminal.app sends no bytes); none of them is bound. The key map itself did not change (no new
binding), so NIGHT-REPORT-3 (c) only gains a note.

## QA6-520: the watchdog and the growth of a request or an elaboration

Cause: the F-2 rule measured growth from the post-import baseline at every idle poll. `exact?`
on an `import Mathlib` file builds the library-search tree (a lazily initialised, process-wide
cache: +2.1 GB) during the **elaboration** of the edited file. The elaboration was correctly not
interrupted (`busy`), but at the first idle poll after it the worker stood at 7630 MB > 5557 +
2048 and was replaced, so the replay ran `exact?` again. The in-flight flag was right; the
growth was attributed to the wrong period.

Rule now (`Supervised.watchDecide`, pure):

- Every mutation (`update`, `openDoc` replay) and every request bumps `State.workEpoch`. The
  watchdog remembers the epoch at its last idle poll of the current worker; when it changed,
  the idle poll is the first one **after work**, and the decision is `rebase rss`: the worker's
  reference (`Conn.idleRef`) becomes its current RSS. Growth that happened while the worker
  elaborated or answered is never held against it.
- Otherwise (idle, no work since the last idle poll) the growth limit applies from the
  reference: `rss > min(ref + growthMb, hardMb)` (a hard cap the post-import baseline already
  exceeds only allows growth, as before). A worker that keeps growing while it is idle (an
  interpreted loop from a deleted `#eval`, a leaking task) is still replaced, as are the stuck
  CPU rule (unchanged) and the hard cap.
- The hard cap is also checked at the poll after work, against the **post-import baseline**
  (`b < hardMb && rss > hardMb` → kill): a request that pushed the worker over 60 % of the
  machine's memory still replaces it once it is idle. Grace and gap rules unchanged; inside
  them work only rebases.
- The note keeps the post-import baseline: `worker restarted at N MB (baseline M MB)`.

Trade-off: a slow leak that only grows during elaborations (each edit a little) is no longer
caught by the growth rule; only by the hard cap. Accepted: the respawn-on-header rule already
starts a new worker for every import change, and the F-2 cases (QA6-201/202/208) were all
idle growth or CPU spin.

Test hook: `ideil-engine --watch N FILE --then FILE2` now honours `IDEIL_WATCH_THEN_MS` (wait
before the update), so the watchdog has its baseline before the slow `FILE2` elaborates
(`watchdog.sh` 1b: fake RSS 500 → 1600 while `#eval IO.sleep 2500` runs: no respawn; then
2700 while idle: one respawn, note `worker restarted at 2700 MB (baseline 500 MB)`).

## QA6-522: `Try exact? here` on `sorry`

No new `Engine` field (the engine field checklist does not apply): the action rides on
`codeActionsAt`, with one optional field on `CodeAction` (`runAt? : Option Pos`, JSON omitted
when `none`, so the worker protocol is unchanged otherwise) and on `UICodeAction`.

- **Engine** (`Ideil/Engine/Embedded/CodeActions.lean`, `exactActionsAt`): the `sorry` sites of
  the command at the range's start are read from its info tree (`TacticInfo` of kind
  `Lean.Parser.Tactic.tacticSorry`, `TermInfo` of kind `Lean.Parser.Term.sorry`, canonical
  source ranges only, so the `exact sorry` the tactic expands to is not a second site).
  - A range wider than a point (the bridge's whole-line request, automatic or Alt-Enter):
    the action is only **listed**: `Try exact? here`, kind `quickfix`, no edit, `runAt?` = the
    `sorry`'s start. No search runs while the cursor merely rests on a `sorry` line.
  - An empty range on a `sorry` (choosing the action; `--code-actions L:C`): `exact?` runs
    there. Tactic `sorry`: core's `Lean.Elab.LibrarySearch.exact?` (the tactic's own code, so
    the suggestion is exactly what typing `exact?` gives) through `Tactic.run` on the
    `sorry`'s goal, in a `TermElabM` on the tactic's `mctxBefore` and local context. Term
    `sorry`: `librarySearch` on a goal of the expected type + `addTermSuggestion` (as core's
    `exact?%`). The run records info trees; the answer is the `TryThisInfo` leaves (title
    `Try this: exact Nat.add_comm a b`, the edit replacing the `sorry`). The `FileMap` is the
    document's, so the edit's range is the `sorry`'s.
  - Environment: the info tree's context is the command's final one, which already contains
    the declaration being proved (`exact?` then answered `_root_.u a b` for a term `sorry` in
    `u`). `envBefore` walks the command snapshots to the one containing the `sorry` and uses the
    environment before it (the previous command's result, or the header's).
  - Bounded: `exactTimeoutMs = 6 × goal timeout` (30 s by default; the first search in a worker
    builds the library-search tree, measured 8 s on `import Mathlib` here) on a dedicated task
    with its own cancel token, cancelled on timeout or when the document changes; the
    supervised call's timeout grows by the same amount for an empty range. Nothing found →
    `Try exact? here` stays, `unavailable: exact? found nothing` (or `exact? timed out`, `the
    text changed`).
- **UI** (`Ideil/UI/CodeActions.lean`): applying an action with `runAt?` puts a code-action
  request with `NavRequest.point = true` at that position into the nav slot (the bridge asks
  the empty range `pos-pos` instead of the line), says `Running exact?… (the pick opens with
  its suggestion)`, and remembers it in `CodeActionTrack.point?`. The answer goes first in the
  line's list (the line's other actions stay, the placeholder goes) and the Quick Fix pick
  opens on it: `Try this: exact Nat.add_comm a b` (preferred, first), Enter applies it (one
  undo group, as every code action). An answer with the unavailable placeholder puts its
  reason in the status bar (`exact? found nothing`) and opens nothing.
- Engines: external answers nothing (as for every code action); embedded == supervised
  (`sorryaction.actions.1_46`, `sorryterm.actions.1_43`, `sorryterm.actions.3_3`).

## QA6-521: quick open after files appear

`refreshTree` (F5 in the sidebar / editor, `Sidebar: Refresh`, the tree context menu) now also
rescans the workspace for quick open when a scan was done before (`requestScan (force :=
true)`); a file saved under the root for the first time (Save As, a new file) is appended to the
scan at once (`markSaved`). A file created by another program is listed after F5.

## QA6-523: markdown escapes in hover boxes

`Hover.unescapeMd` (applied to the docstring part in `Hover.layoutLines`, which both the editor
hover and the goal-term hover use): a backslash before ASCII punctuation is dropped outside code
spans (`\(` → `(`, `\[` → `[`, `\*`, `\_`, `\\` → `\`); inside backticks escapes stay, as
markdown keeps them. Other markdown (emphasis, backticks) is still shown as typed.
