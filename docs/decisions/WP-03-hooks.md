# WP-03: changes to `Hooks`, `Cmd` and `EngineUpdate`

## Decision
`Ideil.UI.Hooks` (in `Ideil/UI/App.lean`) changed shape:

| Field | WP-01 | WP-03 |
|---|---|---|
| `onOpen : State → IO Unit` | — | new; called once before the first frame |
| `poll` | `IO (Array EngineUpdate)` | `State → IO (Array EngineUpdate)` |
| `onDocChanged : State → IO Unit` | same | same |
| `onSaved` | `State → IO Unit` | `State → IO (Array EngineUpdate)` |
| `onRestart : State → IO Unit` | — | new; Ctrl-R |
| `onQuit : IO Unit` | — | new; runs in the `finally` after the terminal is restored |

- `Cmd.restartEngine` is new (Ctrl-R). The reducer also sets the message to `Restarting engine`.
- `EngineUpdate.message : Option String` is new. It sets the transient message line, so engine errors can be shown.

## Cursor moves
No `Cmd.cursorMoved` was added. `poll` gets the `State`, and the bridge compares `s.buf.cur` and an op counter with the key of the last goals request. This keeps the reducer unchanged. It also covers moves from any source: keys, undo, paste, and opening the goals pane.

## Why
- `poll` needs the cursor and `showGoals` to decide when to ask for goals.
- `onSaved` returns updates so WP-07 can set `check: pending` on the same frame as the save.
- `onQuit` runs after the terminal is restored, because the external engine's `shutdown` can wait up to 4 s.

## Other choices
- `Main` ends with `IO.Process.exit`. Without it, an embedded elaboration still running (a long `#eval`) delays process exit. Quitting takes about 0.3 s in both modes, even while busy.
- `--engine off` and `IDEIL_ENGINE=off` run the editor without an engine. `tests/pty/test_editor.py` uses this so its frame comparisons are deterministic. Its `app()` helper sets the env var, and that is the only change to the file.
