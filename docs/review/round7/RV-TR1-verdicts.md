# RV-TR1 batch 1: verifier's verdicts

Reviewed code: main at `1e100b1b` (files read with `git show 1e100b1b:<path>`). Runs: the QA copy
`/Users/eric/Github/IDEIL-wt-qa`, head `1e100b1b` exactly, clean tree; nothing built, no GUI started.
Probes and their outputs: `/tmp/rev-rv-tr1-verify/` (`a1.lean`, `a2probe.py`, `b1probe.py`,
`b1probe.out`). My scratch homes were removed after the runs; no process of mine is left. Nothing
was downloaded (`lake` was checked to be the pinned toolchain's binary before `lake env lean`
ran; the A4 runs only sourced `env.sh` and looked names up with `command -v`).

| id | verdict | severity | fix size |
|---|---|---|---|
| A1 | CONFIRMED | P1 | medium |
| A2 | CONFIRMED | P3 | small |
| A3 | CONFIRMED | P2 | small |
| A4 | CONFIRMED | P2 | small |
| B1 | REFUTED: duplicate of A3 | | |
| B2 | REFUTED: duplicate of A4 | | |

## A1: CONFIRMED, P1, medium

**Any page in a web tab can put code into the Scratchpad with one press; it takes the focus (from a
detached page, the keyboard too), shows only the end of the code, and the next Enter runs it.**

Read at 1e100b1b:
- `Ideil/UI/RunWebJump.lean` 110-115: `parse?` accepts `lean:scratch/` whatever page sent it.
  Lines 501-512 (`webTabEvent`): the only conditions are `WebGate.pageLink` and the tab's recent
  press (`WebGate.admit .jump`). There is no origin check here or natively:
  `c/ideil_gui_webview5.m` 51-52 pushes `jump` for any `lean:` link activation that WebKit marks
  user-initiated, and `c/ideil_gui_webview3.m` 56 pushes `focus` (the press the gate needs) for
  every left press in the page.
- Lines 218-226: `.scratch` leads to `scratchFill`, then `showScratch`, which sets
  `focus := .panel` (`RunScratch.lean` 86-94, 141-143). Lines 479-483 (`webJumpFrom`): a
  detached tab also gets `webTabGo id "main"`, and `ideil_webview_raise_main`
  (`c/ideil_gui_webview4.m` 38-42) activates the app, makes the main window key and makes its GL
  view first responder.
- `Ideil/UI/Scratch.lean` 110-111, 285-288 and 320-326: the input row is a single line, scrolled to
  the cursor, which `setInput` leaves at the end. The pixel layer draws only the panel's buttons.
- Enter runs `scratchRun`, which sends the whole input (`RunScratch.lean` 106-118, 154). The input
  is also kept in the hot-exit copy (`Ideil/UI/App/Files.lean` 279-284).
- Open URL in Web View opens any https page (`RunWeb.lean` 13-16, 38-46).

Ran: `a1.lean` with `lake env lean` under `scripts/home-isolate.sh`, on a tab showing
`https://example.org/page`.
- Without a press the link does nothing.
- After one press: `focus=panel`, `scratchCaptures=true`, a 250-byte input, and an input row of
  `λ> … ⏎#eval 1 + 1` (the first command is scrolled off).
- Docked, one group: Enter is refused while the web tab is current, so the code waits in the input.
- Detached: the commands are `#[webTabGo 1 main]`, the current tab is `/w/a.lean`, and the message
  is "Enter runs it…". Typing `List.map` and then Enter sends a 258-byte scratch request for
  `/w/a.lean` that starts with `#eval (IO.println "first command ran")`.

Nothing on the path prevents it:
- LB1's default 1 ("a page cannot make IDEiL run code") is still pending the owner's review, and
  it assumes the user sees what Enter runs.
- The FX4 stub check expects the Scratchpad to be filled from `file:///tmp/fx-page.html`.
- A docked page keeps the native keys: `packed()` in `webview3.m` forwards only Cmd, Ctrl and F
  keys. So only the detached path moves the user's typing. The docked path relies on the hidden
  start of the code and on the input persisting.
- The window-focus state (`windowFocused`) changes only how the window is drawn.

Not run: the AppKit/WebKit focus behaviour itself (a GUI run under the lock would settle it).

Severity: untrusted web content gets code run with the user's rights through one click and one
Enter that the user gave for another purpose.

Fix:
- Honour `lean:scratch/` only while the tab's current page is on one of IDEiL's own served bases:
  the documentation server that serves the books, or the blueprint site (the bases
  `WebLocation.shown` already uses). Refuse it elsewhere with a message.
- Do not raise the main window or move the keys for a fill.
- Draw a filled input from its start, or all its lines.

Tests:
- A pressed link from `https://example.org/page` leaves the input empty and the message says why.
- The same link from a page on the documentation server's base fills the input.
- A detached tab's fill sends no `webTabGo … main`.
- After a fill, the input row shows the code's first characters.
- Update FX4's restricted-folder check.

## A2: CONFIRMED, P3, small

**With TMPDIR naming a shared folder, the terminal UI's stderr log opens through a hard link to a
file the user owns.**

Read:
- `c/ideil_errlog.c` 35: `log_dir` takes `$TMPDIR` as it is.
- Lines 43-47: `O_APPEND|O_CREAT|O_NOFOLLOW` without `O_EXCL`; any regular file owned by this user
  is kept; there is no `st_nlink` check.
- `ideil_user_temp_dir` (54-60) in the same file does make the private-folder test.
- The header (line 3) and TR4's decision both say "never the shared /tmp". That contract is false
  when TMPDIR is `/tmp`.
- `c/ideil_term.c` 83-84: `enableRaw` opens the log and puts it on descriptor 2.

Ran: `a2probe.py`, the terminal UI under the pty harness.
- TMPDIR was a mode-1777 scratch folder holding `ideil-stderr-<pid>.log` hard links to a scratch
  file of mine.
- `lsof` showed the UI's descriptor 2 on that file's inode (257496241).
- With `IDEIL_GUI_TRACE=1` and a far jump in a 60,000-line file, the file grew from 18 to 87 bytes
  (`lexahead gen=1 …` appended). The links were removed afterwards.

Another account's step was read, not run: macOS `link(2)` names no ownership requirement; homes
here are `drwxr-x---+` with group `staff`; `/private/tmp` is on the same volume.

Not recorded: the S-8 row covers only an unset TMPDIR, and TR4's status lists nothing on this.

Severity P3: it needs a second local account and a TMPDIR that the user pointed at a shared folder
(macOS gives a private one), and only what the UI writes to stderr is appended.

Fix: choose the log folder with `ideil_user_temp_dir`'s test (real path, owned by the user, not
writable by group or others; else confstr's folder), refuse a descriptor with `st_nlink != 1`, and
correct the header.

Test: a `StderrLogTest` case with TMPDIR set to a mode-1777 scratch folder of planted hard links.
The target file must stay unchanged, and no log may appear in that folder.

## A3: CONFIRMED, P2, small

**A worker diagnostics push over 16 MiB is dropped silently; the editor shows a finished check
with stale diagnostics.**

Ran: `b1probe.py`, the terminal UI under the pty harness with the error lens on.
- `#eval "".pushn 'a' 16000000`: the I marker and the text show; a type error added afterwards
  (`example : Nat := "x"`) shows the E marker and "Type mismatch".
- 17,500,000: no marker and no text; the status bar reads `supervised ✓` and
  `check: con-leche ✓ 0`.
- After the same edit there is no E marker and no message. Only the declaration column's ✗ shows,
  and it comes from the separate `declStatus` query. The status bar still reads `supervised ✓`.

Read:
- `Ideil/Rt/IO.lean` 531-532 and 561: the reader's cap defaults to 16 MiB.
- `Ideil/Engine/Supervised.lean` 354 and 401-407: a line that does not decode goes only to the
  tail, which is shown only in an exit report.
- Lines 264-266: the diagnostics are set only from a decoded push.
- `Ideil/Engine/Worker.lean` 126-141: the worker records the push as sent and never sends it again.
- TR4's decision records the tail, but its stated reason (not hiding that output was lost) does
  not hold on this channel.

A3's scratch path was read, not run: a cut answer is never resolved and the deadline leads to
`restart` (Supervised.lean 893-896). The row says "scratch: no answer from the worker; the worker
was restarted", not "runaway #eval" as A3 has it.

Severity P2: a wrong result shown as right, but only once one file's messages pass 16 MiB.

Fix: in the worker, cap each diagnostic's message well below the reader's cap, with a visible
"… n more bytes" marker, in `pushState` and in the scratch answer. Optionally, read IDEiL's own
worker channel with a larger cap and report a cut protocol line as a worker error.

Test: an engine test through the supervised engine: `#eval "".pushn 'a' 17500000`, then an update
adding `example : Nat := "x"`. Expect the type-mismatch diagnostic, and the info message cut with
the marker.

## A4: CONFIRMED, P2, small

**`env.sh` fails open to elan's proxies, and takes ELAN_HOME from `$HOME`, not from
IDEIL_REAL_HOME.**

Ran (sourcing only):
- `env -i HOME=<empty scratch> PATH=/Users/eric/.elan/bin:/usr/bin:/bin bash -c 'source
  <qa>/scripts/env.sh; …'`: a warning, status 0, `ELAN_HOME=<scratch>/.elan`,
  `IDEIL_SUITE_TOOLCHAIN_DIR` unset, and `lean` and `lake` resolving to
  `/Users/eric/.elan/bin/{lean,lake}`, elan's proxies.
- With `IDEIL_REAL_HOME=/Users/eric` added: `env.sh` behaves the same, while
  `home_isolate.pin_toolchain` picks `~/.elan/toolchains/leanprover--lean4---v4.35.0`.
- With neither variable set, the Python twin also warns and leaves the proxy. Both twins fail open;
  they differ only in the ELAN_HOME default.

Read:
- `scripts/env.sh` 32 and 39-47.
- `scripts/home-isolate.sh` 24-27: ELAN_HOME is set before HOME moves, but `$HOME` is taken as the
  real home when IDEIL_REAL_HOME is unset, so a caller that already moved HOME gets
  `<scratch>/.elan`.
- Rule F of `toolchain-suites-check.py` probes only an ELAN_HOME that holds the toolchain.
- The header's "elan is never asked" is false in this case.

The download itself was not run: it is elan's behaviour, and the brief records that it happened
once this round.

Fix:
- When the pinned toolchain is missing, `env.sh` returns non-zero, leaves the proxies off PATH (or
  puts refusing stubs first), and its callers stop.
- Default ELAN_HOME from IDEIL_REAL_HOME when it is set.
- Apply the same rule in `pin_toolchain`.

Test: a rule-F probe with an ELAN_HOME that lacks the toolchain and a recording fake proxy on PATH.
Expect a non-zero status (or an exception) and `lean` and `lake` never resolving to the proxy.

## B1: REFUTED: duplicate of A3

The same defect, and my run reproduced it (see A3).

## B2: REFUTED: duplicate of A4

The same defect, and my run reproduced it (see A4). B2's `~/.elan` lock-file context was not
checked.

