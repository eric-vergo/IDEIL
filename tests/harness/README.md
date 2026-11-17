# tests/harness: drive the real `ideil` binary with keys, screenshots and text dumps

This directory is the "computer use" surface for exploring the terminal UI by script. `daemon.mjs` runs one app under
`node-pty` and feeds its output to two terminals:

- an `@xterm/headless` terminal, the **oracle** for text, cursor and per-cell attributes
  (`text`, `attrs`, `expect`), and
- xterm.js in headless Chromium (Playwright, deviceScaleFactor 2), used for **PNG screenshots**
  (`shot`). The page is `page/index.html`. xterm.js is served from `node_modules` by the
  daemon's own HTTP server on 127.0.0.1, so no CDN is needed.

`cli.mjs` is the client. `start` launches the daemon detached in the background. Later
commands find it through `tests/harness/.port`, or `$IDEIL_HARNESS_PORT` if set. Daemon
log: `tests/harness/.daemon.log`.

Setup: `source scripts/env.sh` (puts Lean on PATH; on Linux also sets `PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers`, on macOS Playwright's own browser cache is used),
`lake build --wfail`, and `npm install` in `tests/harness` (done by `scripts/bootstrap.sh`).

## Worked example (copy this)

```sh
H="node tests/harness/cli.mjs"
cp tests/fixtures/ok.lean /tmp/demo.lean
$H start --cols 120 --rows 40 -- ./.lake/build/bin/ideil /tmp/demo.lean
$H expect "IDEiL  "                       # wait for the first frame (status bar)
$H key C-End Enter Enter                  # go to the end, add two lines
$H type "theorem t : 1 = 1 := rfl"        # typed one char at a time (20 ms)
$H expect "Ln 10, Col 25"                 # status bar: Ln/Col are 1-based
$H shot demo                              # -> tests/harness/shots/demo.png (open it)
$H text                                   # screen with ruler, row numbers, cursor
$H attrs 39                               # colours/bold/underline runs of the status bar
$H key C-s && $H expect "Saved"
$H key C-q                                # clean buffer: exits at once
$H status                                 # shows "exited": {"code": 0, ...}
$H stop                                   # stops the daemon (and the app, if running)
```

`expect` exits 0 on a match. On a timeout it exits 1 and prints the grid. Chain steps with
`&&` so the first failure stops the run.

## CLI vocabulary

| command | meaning |
|---|---|
| `start [--cols N] [--rows N] [--env K=V]... [--no-browser] -- <cmd> [args]` | start (or restart) the app; default 120x40. Relative `cmd` paths resolve against your cwd. Starts the daemon if needed. |
| `key <Name> [<Name>...]` | named keys, sent in order. A lone `Esc` is followed by 300 ms so it is not merged with the next key. |
| `type "<text>" [--delay MS]` | one codepoint at a time (default 20 ms apart). `\n` is sent as Enter (`\r`). |
| `keys "<text>"` | raw bytes, written at once. C escapes are decoded: `\r \n \t \e \xNN \uNNNN \\`. Example of a paste: `keys "\e[200~a\nb\e[201~"`. |
| `tokens "<text>"` | text with `<Name>` tokens, the same syntax as `App.send_keys` in Python: `tokens "def a := 1<Enter><C-s>"` |
| `text [--plain] [--json]` | the screen. The default adds a column ruler, row numbers, the cursor and alive/exited status. |
| `attrs <row> [<toRow>]` | attribute runs per row: `[from-to] fg=.. bg=.. bold underline inverse "text"`. A colour is `default`, a palette index 0-255, or `#rrggbb`. |
| `expect [--timeout MS] [--not] "<regex>"` | waits (default 10 s) until the joined screen text (rows joined by `\n`) matches, or with `--not` stops matching. JS regex syntax. |
| `shot <name>` | PNG of the xterm.js rendering, written to `tests/harness/shots/<name>.png`. Prints the path. |
| `resize <cols> <rows>` | resizes the pty, the oracle and the browser terminal. |
| `signal <SIG> [app\|child:<name>\|<pid>]` | e.g. `signal TERM app`, `signal KILL child:lean`. Children are found with `pgrep -P`, recursively, matched on `/proc/<pid>/comm`. |
| `proc` | JSON: `rssKb`, `hwmKb`, `threads`, `cpuSeconds`, `cpuPercentSinceLast`, `bytesOut`, `children[]`. |
| `status` | daemon health, app pid, `exited: {code, signal}`, browser state. |
| `stop` | stops the app (SIGTERM, then SIGKILL after 1.5 s) and the daemon. |

Named keys: `Enter Tab S-Tab Space BS Backspace Del Ins Up Down Left Right C-Up C-Down
C-Left C-Right Home End C-Home C-End PgUp PgDn Esc F1..F12 C-a..C-z PasteStart PasteEnd`,
the further keys (`S-*`, `C-S-*`, `C-PgUp`, `A-Left` ..., full list in
`tests/scenarios/README.md`),
plus `M-<key>` (Esc prefix) and any single character. Defined in `keys.mjs` and mirrored as
`<Name>` in `tests/pty/harness_py.py`.

IDEiL bindings (the full key map is docs/decisions/WP2-P1-keymap.md): Ctrl-S save, Ctrl-Q quit (twice when dirty; Esc cancels),
Ctrl-Z / Ctrl-Y undo / redo, F9 goals pane (needs at least 57 columns), F1 command palette,
Ctrl-L redraw, Ctrl-Home / Ctrl-End start/end of file. Status bar (last row):
`IDEiL  <path>[*]  Ln L, Col C  | engine: .. | kernel: .. | check: ..`. The row above it is
the message line ("Saved ...", the quit confirmation, the diagnostic under the cursor).

## HTTP API (127.0.0.1:`$(cat tests/harness/.port)`)

`POST /start {cmd, args, cols, rows, env, cwd}` · `POST /keys {text}` | `{named: [...]}` | `{tokens}` ·
`POST /type {text, delayMs}` · `GET /text` → `{rows: [...], cursor: {x, y}, cols, nrows, exited, alive}` ·
`GET /attrs?from=&to=` (or `?row=`) → `{rows: [{row, cells: [{ch, fg, bg, bold, underline, inverse, italic, dim}]}]}` ·
`POST /expect {regex, timeout, flags}` → `{ok, rows, ...}` · `GET /shot?name=` → `{path}` ·
`POST /resize {cols, rows}` · `POST /signal {name, target}` · `GET /proc` · `GET /health` ·
`POST /stop {keepDaemon?}`. Errors come back as `{ok: false, error}` with HTTP 4xx/5xx. Keys
sent after the app exited get a 409 that says `app exited: {...}`. The daemon keeps running
after the app exits, so `text`, `status` and `start` still work.

## Monkey soak

```sh
node tests/harness/monkey.mjs --seconds 30 --seed 1 [--file F] [--cols 120 --rows 40] \
     [--allow-quit-save] [--no-shot] [--env K=V]
```
The monkey runs its own private daemon on a random port, so it does not disturb a `cli.mjs`
session. By default it edits a temp copy of `tests/fixtures/big5k.lean`. It sends random
printable characters (with Unicode), arrows, Enter, BS, Del, PgUp/PgDn, Home/End, Ctrl-Z/Y,
F9, F1 + Esc, Esc, Ctrl-L, bracketed pastes and resizes (40-160 x 8-50). It never sends
Ctrl-Q or Ctrl-S unless given `--allow-quit-save`. Every 2 s it checks the screen is not
empty and the app is alive, and samples RSS. At the end it prints a JSON summary
(`keystrokes`, `rssKb.{first,max,last}`, `exits`, `failures`, `shot`) and takes
`shots/monkey-seed<N>.png`. It exits 0 only if the app is alive and no check failed.
Replay a failure with the same `--seed`. Timing still varies, so replays are close but not exact.

## Pitfalls

- **Resize races.** The app reads the window size once per tick (about 100-200 ms). Two
  resizes inside one tick look like one, and if the size ends where it started there is no
  repaint. After `resize`, `expect` text that only the new layout can produce.
- `expect "IDEiL"` matches stale frames too. Prefer something that changed, such as
  `Ln 3, Col 7` or `\*` for dirty.
- Key latency is up to ~200 ms (stdin latency). Never sleep a fixed time. Use `expect`.
- `shot` waits until the browser has consumed all the output so far, plus two animation
  frames. If it times out (10 s), check `status` for the browser error.
- Only one app per daemon. For two at once, set a different `IDEIL_HARNESS_PORT` and
  `IDEIL_HARNESS_PORT_FILE` for each.
