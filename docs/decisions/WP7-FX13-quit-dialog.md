# WP7-FX13: the quit key with a dialog open, the frame loop's wake, flows that cannot fail

## 1. Quit while a dialog is open

**Question.** The quit key (Cmd-Q; the macOS menu bar hands it on as Ctrl-Q with Cmd held) was
swallowed by every open dialog except the quit question itself. What should IDEiL do?

**Observed in VS Code** (the pinned copy 1.145.3 through the FE3 harness, session `quitdialog` of
`tests/parity/vscode/run.sh`, 2026-11-14, `files.hotExit: onExit`): an unsaved `a.lean`, Cmd-W
opens "Do you want to save the changes you made to a.lean?", then Cmd-Q:

| VS Code's dialogs | Result |
|---|---|
| native (`window.dialogStyle: native`, the macOS default) | the copy exits in 0.6 s, the unsaved buffer's backup kept |
| drawn in the page (`custom`) | the key went to the page's dialog and nothing happened in 15 s |

The key was sent to the page (Playwright), not through the native menu, so the custom case shows
what VS Code's in-page dialog does with a key it receives, not what a real Cmd-Q through the menu
bar would do there.

**Alternatives.** (a) Keep the dialog modal for the quit key (the custom case); (b) the quit key
closes a dialog that has no answer for it, unanswered, and runs the quit command (the native
case, the macOS default); (c) quit at once, whatever the dialog.

**Chosen: (b).** It is what VS Code does with the dialogs a macOS user meets by default, and it
keeps decision 80 (Quit writes the recovery copies and exits without a question): with copies
kept the app quits at once; without them the quit question replaces the dialog, as the window's
close request already did (`State.closeRequestDialog`). The quit question keeps its own answer for
the key (Discard). (c) would drop the quit question where no copies can be written.

**The harness.** `IdeilGui.Script.wrap` presses its Ctrl-Q confirmation again every 30 frames (at
most ten times) while the app still runs, so a question that comes after the first press is
answered too; with (b) one press ends every dialog.

## 2. The frame loop's wake on an engine answer

A goals answer that came while the loop idled waited for the idle wait's end (up to 200 ms) and,
once no input had come for 300 ms, for the background-frame pacing (up to 500 ms after the last
frame). Alternatives: shorten the idle wait (costs idle CPU), or wake the loop from the answer's
task and draw a frame that shows new goals at once. Chosen: the wake (`ideil_gui_wake_loop`, a few
lines of plain C beside the pacing file, calling the existing `ideil_gui_wake`) when an answer's
goals differ from the last answer's, and `Shell.answerFrame`, which `tickPlan` never holds back.
Idle CPU is unchanged (no answers come while idle).

## 3. Targets with offsets

Drags that end beside a target (a sash dragged 56 points) had only window cells to aim at.
`@<name> by <dx> <dy>` names the target and an offset in points from its centre, so such a drag
follows the target when the layout moves. Alternatives: a new named target per drop point (one per
test, nothing in the product draws them), or raw positions on the allow-list (they break silently
when the layout changes, the fault the audit removes).

## Defaults taken, pending the owner's review

- Quit from a dialog: (b) above, VS Code's behaviour with its native dialogs.
