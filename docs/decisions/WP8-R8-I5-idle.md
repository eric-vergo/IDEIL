# WP8-R8-I5: what an idle window does

The parity row M9 (idle CPU) and the report of "a background frame of about 16 ms every few seconds with the
engine on" asked what wakes the GUI when nothing changes. The frame trace now says it: every drawn frame's
`why` field (the pacing flags and the causes the loop noted, `Ideil.UI.noteCause`) and one `fi` line per idle
wait (`IdeilGui.FrameTrace.noteWake`).

## What the trace showed (an idle window on `ok.lean`, the engine on, 30 s)

- The idle wait times out every 200 ms (`bgIdleMs`), about five wakes a second; each runs the tick (the engine
  poll, the disk check every 2 s, the lexing of the visible rows, which is cached) and draws nothing.
- After the file is checked, the frames come from engine updates: `engine:path+workers` every few seconds
  while the worker's memory changes (the watchdog's sample, shown in the status bar's engine item), and
  `engine:path+label` once.
- The watchdog sampled its worker every 3 s by starting `ps`, a process spawn by the editor itself.

## Choices

1. **A background frame that would show what is shown is not drawn** (`IdeilGui.sameShown`,
   `IdeilGui.sameScreen`): only for a frame that background work alone asked for (no input for 300 ms, nothing
   due, fading, wanted by the backend or answering a move), and only when its cells, chrome, decorations,
   images, tiles, caret and web views are the ones drawn. With the status bar hidden (the default) the worker's
   memory is not on screen, so its updates draw nothing. *Rejected*: a per-field rule ("a `workers` update
   needs no frame while the status bar is hidden"), which every new place that shows engine data would have to
   keep in step; the screen comparison costs one pass over the cells, and only in such frames.
2. **The watchdog reads the worker's memory and CPU time in process** (`Ideil.Rt.Proc.sample`,
   `c/ideil_procinfo.c`: `proc_pidinfo`), with `ps` as the fallback. *Rejected*: sampling less often, which
   would slow the watchdog's restarts of a runaway worker.
3. **The 200 ms idle wait stays.** *Rejected for now*: a longer wait when nothing is pending. Background jobs'
   answers, the terminal panel's output and the engine's progress are polled, not pushed, so each would need
   to wake the loop first; until they do, a longer wait would delay what they show by up to that wait.

## Defaults taken, pending the owner's review

None that a user sees: VS Code also draws nothing while idle.
