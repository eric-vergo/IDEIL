# WP7-FX-FE1b: smart case, the scroll kept by commands, the symbol picker's pace, the wheel in a drag

Four fixes from the QA pass QA-FE1 ("editor behaviour"). VS Code is the reference throughout.

## 1. What a capital is for smart case

Smart case makes a query case-sensitive when it holds a capital. The case-insensitive matcher folds
with `Ideil.Core.foldCase`; smart case used `Char.isUpper`, which is ASCII-only in Lean 4.35. A query
whose only capitals were Greek or Latin-1 was therefore searched folded, and Replace in Files rewrote
the lowercase letters too.

**The rule now:** a capital is a character that `foldCase` changes (`Ideil.Core.isCapital`), for the
literal and the pattern path (`SearchQuery.caseOn`, `Regex.hasUpperLiteral`; inside a pattern, escapes
still do not count). Smart case and folding agree by construction: a query is case-sensitive exactly
when it holds a character the matcher would otherwise have matched with another case.

What the folding covers (unchanged by this package):

| Covered | Not covered (no case: matched exactly, never a capital) |
|---|---|
| ASCII `A`–`Z` | Latin Extended (`Ā`, `Ł`, `Ő`, …), `ß`, `ÿ`, `µ` |
| Latin-1 `À`–`Þ` except `×` | Greek capitals with accents (`Ά`, `Έ`, …) and the final sigma `ς` (`Σ` folds to `σ`) |
| basic Greek `Α`–`Ω` (no U+03A2) | Cyrillic (`Д`, `д`), Armenian, Georgian and every other script |
| | the mathematical alphabets Lean users type (`𝔸`, `𝕒`, `ℝ`, `ℕ`, `ℤ`): they have no case partner in Unicode either |

Alternatives:

- **Unicode's full case mapping** (what VS Code does: `toLowerCase() !== text` for smart case, and a
  Unicode-aware case-insensitive regex). It would need Unicode's case tables in Lean and a matching
  widening of `foldCase`; then `д` would also find `Д`. A larger change than this fix, and not what
  the QA defect asked for; left for the owner (below).
- **Keep `Char.isUpper` and fold ASCII only**: would make Greek searches case-sensitive always, a
  regression for `γ` finding `Γ`.

## 2. When the editor scrolls to its caret after a key or a command

Every key, menu command and dialog answer ended in `ensureVisible`, so commands that change neither
the caret nor the text (toggling a pane, Esc, Copy without a selection) brought a scrolled-away view
back to the caret. VS Code keeps the scroll for those.

**The rule now** (`State.revealWanted`, applied by `State.revealAfterKey` at the end of `keyEvent`,
its dialog arm and both arms of `menuCommand`): reveal only when the step moved the caret, changed the
text, switched, opened or closed a tab, changed the editor group, or set `centerJump` (a jump);
otherwise keep the scroll and only clamp it (`clampScroll`, the resize rule of decision 25). The same
clamp replaces `ensureVisible` in the pane-size changes that called it themselves: the divider drags in
cells (side bar, infoview, panel, split), Ctrl-Shift-Left/Right on the side bar, the infoview's width
keys, the panel's maximise toggle, a double click on a divider.

How "the text changed" is told: by the step's `Cmd.docChanged`, the command every edit emits and
the one that bumps the tab's `EditorDoc.editGen` right after the reducer. Rejected: comparing
`editGen` itself (it is bumped after `keyEvent` returns, in `State.update`), and comparing the line
arrays (linear in the line count when an edit makes a new array; the large-file rules forbid that per
key). The line count is compared as well, as before.

The find bar keeps revealing the match it goes to, also when the caret is already on it (a single
match, the view scrolled away): `findShow` reveals itself, as VS Code reveals the match.

A sweep in `LeanTests/ResizeScroll.lean` runs every command of `Command.all` from the menu and from
the palette and checks that each one that leaves the caret, the text, the tab and the group alone
leaves the scroll alone, so a new command is covered without a new test.

## 3. Go to Symbol in Workspace: on every tick, and a wake

The search was started and collected in `Hooks.poll`, which runs every 100 ms, so a query waited up
to 100 ms to start and its answer up to 100 ms to be shown. Now a separate hook, `Hooks.pollSymbols`
(`EngineBridge.pollWsTick`), runs the same step on every tick of the shared loop, beside FX3's
`pollGoals`; a finished search ends the frame loop's idle wait (`answerWake`) after it is marked
finished, so the tick it starts can also start a newer query; the answer's frame is an answer's
(`Shell.answerFrame`), never held as background work (which matters after the index's first load,
seconds after the key). A separate hook rather than a step inside `pollGoals`: the goals step belongs
to another package's area, and the two have nothing in common but the cadence.

Measured on a copy of `/tmp/pnt7` (21 queries, key to row drawn, hidden instance, timing lock): before
median 200 ms, max 226 ms, 5 of 21 over 200 ms (load 13); after median 26 and 34 ms, max 100 and
108 ms, none over 200 ms (two runs, load 6–7). The longest query is `a`, whose search alone takes
about 90 ms. These figures were taken before Go to Symbol in Workspace began to wait 200 ms after
the last key (decision 108): a key-to-row time now includes that wait; they were not measured
again.

## 4. The wheel during a selection drag

After a wheel turn while a selection drag is held, the caret goes to the text now under the drag's
pointer, the anchor kept, the view left where the wheel put it (`dragAfterWheel`), as VS Code's
`MouseDownOperation` re-applies the last pointer position when the editor scrolls under a held
button. The pointer is the last drag motion's, or the press's when there was no motion yet
(`State.dragMouse?`, with its point and the part of the cell); the wheel event's own position is not
used, so the result is the same however the wheel event reports where it happened.

## Defaults taken, pending the owner's review

- Case folding stays ASCII, Latin-1 and basic Greek; Cyrillic and the other scripts have no case in
  search (VS Code folds them all). Widening it means Unicode case tables in Lean.
- The pane-size changes (divider drags, the side bar's and infoview's width keys, maximising the
  panel) keep the editor's scroll, as a window resize does, instead of keeping the caret in view.
- A wheel turn right after the press, before any drag motion, also extends the selection (VS Code
  does the same: its last mouse event is the press).

## For the owner's list, not built

- **Find in Files searches only on Enter** (QA10-QAFE1-06, judged a recorded design, `docs/PLAN-3.md`).
  VS Code's Search view searches as you type, 300 ms after the last key. To build: the Find in Files
  query box starts a search 300 ms after the last key (the debounce pattern of `RunMarkdown`), the
  running search is superseded by id as today; the search tab updates live. Size M (the reducer's
  query step, the job's cancellation, scenario and stub updates).
- **Go to File on a file open in the other editor group** focuses that group's tab; VS Code by default
  opens it in the active group (`workbench.editor.revealIfOpen` is off). To build: `openPath` opens a
  second tab in the active group instead of switching groups. Size S, plus the tests that pin today's
  behaviour.
- **A build's output line appears on the next background frame** (up to half a second later, the
  documented hold of `bgFrameMs`). To build: mark a frame that shows new build output as an answer's
  (`Shell.answerFrame`) while the Build panel is visible. Size S; it costs frames while a long build
  streams.
