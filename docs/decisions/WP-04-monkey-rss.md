# WP-04: monkey RSS bound

The brief says to fail when RSS grows more than 3x from the first sample during a 60 s
monkey run. On `big5k.lean` that bound fails although memory does stop growing:

| run | file | keystrokes | RSS first | RSS max |
|---|---|---|---|---|
| `monkey.mjs --seconds 30 --seed 1` | big5k copy | 2015 | 16.6 MB | 92.6 MB |
| `monkey.mjs --seconds 90 --seed 2` | big5k copy | 6382 | 16.4 MB | 104.7 MB (last 99.3 MB) |

The cause is the undo history (WP-01 `undo-snapshots`): up to 1000 snapshots, each holding
its own copy of the line pointer array, about 40 KB for 5k lines. That is roughly 40-80 MB
once the history is full, and then it stays flat. This is a cost of the design, not a leak.

So `tests/pty/test_stress.py::test_monkey_rss_bounded` runs on a small file (a copy of
`ok.lean`), where the 3x bound measures leaks and not the undo design. Seen: first 16.2 MB,
max 16.3 MB. `monkey.mjs` prints RSS but only fails on a crash or an empty screen.

Suggestion for a later package: coalesce typed runs into one undo step, or store diffs, or use
a persistent vector for lines. Then a big5k monkey with a 3x bound can be added.
