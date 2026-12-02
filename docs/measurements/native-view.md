# The native view: the time from an event's arrival to Lean's drain

What the native view's arrival stamps measure on the test program, and the figures. The design is in
[`docs/design/native-view.md`](../design/native-view.md).

## Set-up

`bash tests/gui/native_view.sh` (the program `ideil-native-test`, `LeanTests/NativeView.lean`), three
runs, under the machine-wide timing lock, on the M2 Ultra, 2 December 2026, one-minute load average
3.4. The window is the hidden one (never on a screen, the app never active).

For each of 200 key presses, one at a time, the Lean thread:

1. reads `IO.monoNanosNow` (`t0`), posts one key-down `NSEvent` (the test program's `inject`, which stamps the
   event with `systemUptime` as it makes it);
2. polls (`NativeView.poll`: the main thread dispatches the event, and the view packs and stamps it with
   the event's own timestamp on the trace clock);
3. drains the key words and the stamps (`NativeView.keyWords`, `NativeView.stamps`) and reads
   `IO.monoNanosNow` (`t1`).

The figure is `t1` less the arrival stamp: from the event's timestamp to the moment the Lean thread
holds its word. It includes four hand-offs from the Lean thread to the main thread and back
(`ideil_gui_on_main`: the post's window lookup, the poll, the two drains), AppKit's dispatch through
`sendEvent:` and the text input (`interpretKeyEvents:`). It does not include the window server's
path, which a posted event does not take: on a real key the timestamp is set when the system
received the event, so the same stamp also counts that path. The check beside it holds every stamp
between `t0` and `t1`.

## Figures

| Run | Median | p95 | Max |
|---|---|---|---|
| 1 | 0.341 ms | 0.446 ms | 0.626 ms |
| 2 | 0.336 ms | 0.411 ms | 0.699 ms |
| 3 | 0.347 ms | 0.445 ms | 0.606 ms |

The GLFW path gives no such figure: its callbacks run inside the poll, so their time is when IDEiL
polled the event, and the frame trace keeps only bounds (`docs/design/frame-pacing.md`, "The input's
arrival").

## Not measured

- Real keys and pointer events through the window server (they need the frontmost window and the GUI
  lock); the arrival stamp is the same code for them.
- The figure inside the GUI's frame loop: the app does not use the native view yet.
