# WP-03: when the UI refreshes diagnostics, goals and the engine label

## Diagnostics refresh
Right after `update`, the embedded engine's `diagnostics` is empty. It refills as snapshots finish. Copying it every tick would make markers flicker on every keystroke. The bridge works like this:
- While the engine is busy, it keeps the old diagnostics. After busy for 1 s (`Config.progressiveAfterMs`), it shows the partial set, so a slow file still shows early errors.
- When busy turns to idle, it always pushes the engine's set, even if it is unchanged. The reducer may have shifted the old one.
- While idle, it re-reads the set every 500 ms and pushes it if it changed. The external server can publish its last diagnostics after the final `fileProgress`.

"Busy" means the engine says busy, an op (create, update or restart) is in flight, or an edit is still being debounced.

## Line shifting
`State.shiftDiags` / `State.mapPos` run in `State.edit` (typing, Enter, Backspace, Delete, paste). They move stale positions after the edit point:
- whole lines, when lines are inserted or joined;
- columns on the cursor line, for edits within one line.

Undo and redo do not shift. The next engine update fixes those positions.

## Display
- A range that ends at column 0 of a later line does not mark that later line (`Diag.lastLine`).
- The message line shows the diagnostic under the cursor or just before it. If there is none, it shows the most severe one on the cursor line.
- The info marker is now `I` (it was `i`) so the markers read `E`/`W`/`I`.

## Engine label
The label is `embedded ✓|⟳|✗` or `external ✓|⟳|✗`, using the engine kind rather than `status.label`. `lean --server (pid N)` would push `kernel:`/`check:` off an 80-column status bar.

## Errors
- A new `status.lastError` or op exception is shown once on the message line as `engine error: <first line>`.
- External engine: one automatic restart, 1 s after the error. Another automatic restart is allowed only after the engine next reaches idle without an error. If it fails again before that, the message says `(Ctrl-R restarts)`.
- The embedded engine is never restarted automatically. Its errors come from in-process exceptions such as `goalsAt` or the processor, and restarting does not help with those.
- An engine that could not be created (for example, no sysroot) shows `✗` and the error. Ctrl-R tries to create it again.

## Goals
- Goals are requested only while the goals pane is open. Opening the pane counts as a key change.
- At most one `goalsAt` request is in flight. An answer whose key (cursor, op epoch) is stale is dropped.
- `none` shows `(no goals at cursor)`, `#[]` shows `no goals`, and a term goal is shown under `expected type:`.
- Both engines return `no goals` (not `none`) on the blank line right after a finished proof. That is engine behaviour.
- Long lines wrap at the pane width (`wrapLine`) and continuation lines are indented by 4.
