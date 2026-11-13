# WP7-FX3: when the infoview asks for the goals after a cursor move

## The finding

Parity metric M7 (cursor move to the goals drawn, ten moves between lines 60 and 61 of `PartialSums.lean`) was
197 ms in every move against VS Code's 91 ms. The bridge's goal-request trace (`fgo` lines, `IDEIL_GUI_TRACE=1`) and
the frame trace split it:

| Part | Before | After |
|---|---|---|
| move to the request | about 92 ms: the request went out only in the engine poll, every 100 ms (`afterTick`'s `pollMs`); the scripted move came just after a poll | 0.2 ms from rest; 50 ms inside a burst (below) |
| the engine's answer (supervised worker, `goalsStructuredAt`) | about 5 ms | 4.6 ms median |
| answer to the swap | about 100 ms: the answer was taken at the next poll | 10 ms median (the next frame, 3–4 ms, and its drawing) |
| M7 median, five runs | 197.7 ms (p95 203.8; load 9–13) | 39.2–51.7 ms (p95 64–74; load 3–12) |

The engine was never the cost; the 100 ms poll cadence was, twice.

## What changed

* `Hooks.pollGoals`, run by the shared loop on every tick (`afterTick`): the goals step
  (`EngineBridge.goalsStep`) takes a fresh answer and asks again when the key (position, op epoch, width) moved.
  `poll` runs the same step with the status it has just read. `pollGoals` reads no engine status (the supervised
  engine's status hands out a one-shot note that is `poll`'s); it decides from what the last poll saw plus the refs
  that change between polls (an op in flight, an unsent edit, a tab switch).
* `GoalsPace`: a move from rest (the previous key had stayed at least 50 ms) is asked for at once; a move within
  50 ms of the previous one waits until the cursor has rested 50 ms, and only that position is asked for. One
  request in flight at a time (as before), so a held arrow key never queues requests and a newer position replaces
  one that was waiting.
* M7 in `scripts/parity.sh` fails the gate above 91 ms (VS Code's median) in a run that opened the project
  (`--rok`, or the new `--only m7`, which runs only the open and the moves); without a project it is reported
  "not run". Tolerance: none above VS Code's figure. The script's moves alternate between a move from rest (about
  15 ms) and one 20–30 ms after the previous answer (about 65 ms), so the median sits near 40 ms; even if every move
  waited the rest time the median would be about 65 ms, so the bound leaves about 25 ms for load before a real
  regression is needed to cross it, while the old cadence (197 ms) fails it by far.

## Alternatives considered

* **Poll the whole engine bridge every tick** (`pollMs := 0`). Rejected: `poll` reads the status, the diagnostics,
  the pool and the build every time; the goals need two refs.
* **VS Code's rule exactly: wait 50 ms after every move, the first included** (`lean4.infoview.debounceTime`,
  default 50 ms, read from the lean4 extension 0.0.241's `package.json` and its infoview bundle). It would put M7
  at about 65 ms for every move. A single move does not need the wait: the request costs one engine call and the
  single flight already bounds the work. Taken: the same 50 ms for a moving cursor, none for a move from rest.
* **No wait at all, the single flight alone**: a held key (macOS repeats every 30–90 ms) would ask for about every
  other position. Rejected by the brief (no request for every intermediate position).
* **A wake from the answer's task into the GUI's idle wait**: would cut up to 16 ms (the idle wait while input is
  recent) when no script is drawing; it needs a Lean entry point for `ideil_gui_wake`, that is new C. Not done here.

## Defaults taken, pending the owner's review

* The rest time is VS Code's default, 50 ms, and not a setting.
* A move from rest is not delayed (VS Code delays it by the same 50 ms).

## Not changed (noted for the owner of the GUI loop)

* An answer that comes more than 300 ms after the last input is a "background" frame for `IdeilGui.tickPlan` and
  can be held up to 500 ms after the last frame (`bgFrameMs`); slow goal answers then show late.
* The answer does not end the GUI's idle wait (16 ms while input is recent, else 200 ms).

## The second read at open (QA10-FX204)

`guardEngine` takes the tab's lines when it has them (`kindFor` from `onOpen` and `onDocSwitched`): the 500,001-line
file's guard went from 30 ms to under 0.1 ms; the launch's guard (before the tab is loaded) still reads the file.
`onDocChanged` keeps a mark instead of the buffer, so an edit no longer leaves the tab's lines shared with the
bridge's record, and the next edit no longer copies the whole line array; `poll` sends the state's text when the
debounce ends.
