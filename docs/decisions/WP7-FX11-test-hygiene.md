# WP7-FX11: checks that measured the machine, and the defects two of them hid

Checks that failed under load were each read for what their limit measures. A limit on the machine
was moved off the machine (a wait by time instead of by count, a latency apart from the function, a
timing unit under the timing lock); two "flaky" checks turned out to show real product defects, which
were fixed in the product.

## 1. A bracketed paste across a read timeout (product)

`test_qa6_a10_big_paste_is_fast` did not time out from slowness: it spent 265-361 s of the app's CPU
where 0.5 s is normal. The terminal UI feeds the decoder an empty chunk after 50 ms of stdin silence;
inside an unfinished paste that ended the paste, and the rest of a 2 MB paste whose writer had stalled
(a starved process under load) arrived as typed keys, through abbreviation expansion and bracket
closing. Alternatives:

- never end a paste on silence: a terminal that sends the start marker and never the end would leave
  every later key inserted as text;
- deliver what came on each timeout as a paste and stay in paste mode: the same hazard;
- **keep the paste open until its end marker or 5 s of silence** (`Input.pasteQuietMs`,
  `Decoder.timeout`): a writer that pauses delivers one paste; a broken terminal costs 5 s. Chosen.

## 2. Cancel of the Library's git (product)

`runGit`'s cancel listed git's descendants with `pgrep -P`, then signalled them; a child git started in
between escaped and kept git's pipes open. Starting git in a process group of its own would need a
change of the C spawn (`c/ideil_sys.c`) and a group per spawn; **stopping each process (SIGSTOP)
before listing its children, then killing the stopped tree** (`Rt.IO.stopTree`, `killTree`) needs
none and is exact, since a stopped process cannot start another. Chosen.

## 3. Timing checks of the unit suite and the engine suite

The unit suite got FX9's units (`units% do`): five timing units run in a `unit-timing` stage under the
timing lock, not comparable above the core-count load. The engine suite has two latency bounds inside
a flow of real worker processes (EN6's Back within 1 s, a respawn within 5 s); moving them into units
would split the flow. Each became a check of its own through `loadBoundCheck` (not comparable above
the core-count load), beside a functional check that waits without measuring the machine.

## 4. The gate's runner and process groups

`par.py` ends each job's process group once the job's own process has exited; on macOS it learns of
the exit through kqueue before reaping, so the group id cannot have been reused when it signals.
`timeout --foreground` stays (it keeps the command in the job's group); the retry of a failed stage
runs through `par.py` too. Only that group is signalled.

## 5. The raylib prefix and Lake's cached configuration

The GUI's link arguments name `$RAYLIB_PREFIX/lib/libraylib.a` and are computed when Lake elaborates
the lakefile (`run_io`); Lake keeps that until `lake build -R`. Moving `libraylib.a` into
`moreLinkObjs` as a target read at build time would be exact, but each executable's `moreLinkObjs`
literal is at its 32-entry limit. **The build refuses a prefix other than the configured one, naming
both and the reset** (`raylibPrefixDrift`), in `raylib_pin` and in the GUI's raylib flags. Chosen.

## 6. Smaller choices

- A terminal scenario's alarm is 90 s or three times its longest `timeout` step, whichever is more:
  the alarm guards against hangs, the steps bound the waits.
- The `th-provenance` stage's checks (201 of its 229 ran nowhere else) became units of the stub
  suite's shards; `IDEIL_TH_ONLY=1` still runs them alone for `accept.sh`.
- The golden `pane_math` was re-baselined once: TH12's cursor-line outline, drawn in the line's own
  background when the theme leaves the border unset, covers the first glyph's overhang (4 px).

## Defaults taken, pending the owner's review

1. A bracketed paste stays open through up to 5 s of stdin silence (`Input.pasteQuietMs`); after
   that the text received so far is delivered as the paste. VS Code's terminal and editors that
   read bracketed paste wait for the end marker; the bound only limits a broken terminal.
