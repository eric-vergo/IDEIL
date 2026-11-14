# RV-TR1, reviewer B: Trust 1 (evidence and structure)

Reviewed: the code of TR1, TR2, TR3, TR4, TR5, TR14, FX1 and FU1 as it stands on main at `1e100b1b`.
Everything I ran, I ran from the built copy `/Users/eric/Github/IDEIL-wt-qa`, whose head is exactly
`1e100b1b`, under a scratch HOME (`source scripts/home-isolate.sh`, real `ELAN_HOME`, the toolchain pinned).
Only windowless things were run: `ideil-gui-test` unit selectors, `ideil-fuzz`, the terminal UI under the pty
harness, `git` on a scratch repository, and sourcing `scripts/env.sh` / `home_isolate.pin_toolchain` with fake
environments. Nothing was built, no GUI was started, nothing was downloaded. Every process I started has ended.
I did not read reviewer A's file.

## Verdict: sound with changes

The security fixes these packages claim hold, and each one has a test that attacks it. I ran the tests
at `1e100b1b` and all 148 checks pass: ServeHardening 23, RepoHardening 19, WebGate 42, LocalHardening 38,
InvisibleChars 26. The fuzz targets web-location, web-gate, web-jump, serve-request and serve-resolve also
pass at seed 7.

- **Site server:** bound to the loopback address only, with a Host check (DNS rebinding), a per-server
  32-hex token from `IO.getRandomBytes`, and real-path containment per mounted site. The proofs about
  `respond` state what the prose says.
- **Git calls:** filters that come in through `include.path` are covered too, because git reports them
  with scope `local` (checked with git 2.54).
- **Toolchain names:** a `lean-toolchain` can only become one directory name under `toolchains/`.
- **Glob matcher:** structurally recursive and agrees with the backtracking reference.
- **Web-tab gate:** sits in Lean for both the web tabs and the terminal's viewer.

What needs changing:

- **B1 (P2, TR4).** The new 16 MiB line cut silently drops the worker's diagnostics. The editor then shows
  the engine idle with no output. I reproduced it in the app.
- **B2 (P2, TR5).** The suites' toolchain set-up fails open into elan's proxies when the pinned toolchain
  is not found. elan's proxies download toolchains on their own, which is the download incident of this
  round.
- **B3–B11 (P3).** Smaller defects and gaps, listed below.

A page of an untrusted project's blueprint cannot read another site's files, the docs listing or the
manual. Only the docs server mounts several sites (IDEiL's manual and its bundled books) under one token.
A blueprint gets its own server, port, origin and token. Without the token every request is answered 403,
and cross-origin reads are blocked by the browser. I confirmed this by reading the code; the per-server
checks are covered by tests I ran.

## Findings, most serious first

### B1 (P2, TR4): a worker diagnostics push over 16 MiB is dropped silently; the editor shows "idle, no output"

- **Where:** `Ideil/Engine/Supervised.lean:354` (the worker's stdout read with `LineReader.new stdout`, default
  `maxLineBytes` = 16 MiB, `Ideil/Rt/IO.lean:532`), and `Supervised.lean:401-407`: a cut line fails
  `decodeLine` and only goes to the tail. The worker pushes *all* of a file's diagnostics as one JSON line
  (`Ideil/Engine/Worker.lean:138`). Requests travel the same way in the other direction (`Worker.lean:201`).
  There, the 10,000-line routing limit to the external engine makes a cut unlikely.
- **Scenario:** in the default engine (supervised), a file whose messages total more than 16 MiB loses its
  whole diagnostics push. Examples: a large `#eval` result, `#print` of a big term, a `trace.*` option. The
  status notification is small and still arrives, so the status bar shows `supervised ✓`. The last
  diagnostics that did arrive stay on screen: none, for a fresh file.
- **Evidence (ran):** I ran the terminal UI under the pty harness, with the error lens on, on one-line files
  `#eval "".pushn 'a' N`:

  | N | Result |
  |---|---|
  | 1,000 | `I` marker and the output after 0.8 s |
  | 16,000,000 | `I` marker and the output after 2.7 s |
  | 17,500,000 | idle (`supervised ✓`), no marker, no output |
  | 18,000,000 | idle (`supervised ✓`), no marker, no output |

  The cut falls at 16 MiB (16,777,216 bytes). Probe: `/tmp/rev-rv-tr1-big/probe.py`.
- **Worse than recorded:** the decision file says such a message "goes to the worker's tail like any other
  stray line". In the app, the result is that a file's output vanishes while the editor reports a finished,
  clean check. That is a wrong result shown as right. I rank it P2, not P1, only because the size is
  unusual.
- **Direction:**
  - Exempt IDEiL's own JSON protocol channel from the cut, or give it a much larger bound. The worker is
    IDEiL's own process, and the message is already in its memory.
  - In the worker, cap each message's text with a visible "… n more bytes" marker.
  - Treat a cut protocol line as a protocol error that the user sees, not as a stray line.

### B2 (P2, TR5): `scripts/env.sh` fails open to elan's proxies when the pinned toolchain is not found

- **Where:** `scripts/env.sh:32-46`.
  - When `$ELAN_HOME/toolchains/<pinned>` is missing, the script only prints a warning, returns 0, and leaves
    elan's proxies (`$ELAN_HOME/bin`, and whatever PATH already held) in front of every bare `lean` and `lake`.
  - It defaults `ELAN_HOME` to `$HOME/.elan`. Under a scratch HOME that is the empty scratch folder. Its Python
    twin (`scripts/home_isolate.py:86`) uses `IDEIL_REAL_HOME` instead.
- **Evidence (ran, sourcing only; no `lean` was started):**
  - With an empty `ELAN_HOME`: `rc=0`, `IDEIL_SUITE_TOOLCHAIN_DIR` unset, `command -v lean` →
    `/Users/eric/.elan/bin/lean`, which is elan's proxy.
  - With `HOME=<scratch>`, `IDEIL_REAL_HOME=/Users/eric` and `ELAN_HOME` unset: `env.sh` picks
    `ELAN_HOME=<scratch>/.elan` and falls through to the proxy. `home_isolate.pin_toolchain()` in the same
    environment picks `/Users/eric/.elan/toolchains/leanprover--lean4---v4.35.0`.
- **Consequence:** a suite started on a scratch HOME without `ELAN_HOME`, or on a machine without the pinned
  toolchain, runs its bare calls through elan. elan then installs a whole toolchain on its own: the
  metered-connection download this round already suffered once. The header's promise "elan is never asked"
  holds only while the toolchain is found.
- **Context:** `~/.elan/toolchains/leanprover--lean4---garbage.lock`, dated 2026-11-12 09:39, before TR5.
  It shows that an earlier run of the bad-toolchain flow (`t1b.sh badtc`) reached elan in the real
  `ELAN_HOME`. I left the file alone; the owner may want to remove it.
- **Direction:**
  - Fail when the pinned toolchain is missing: return non-zero, and have `home-isolate.sh` and the runners
    stop.
  - Default `ELAN_HOME` from `IDEIL_REAL_HOME`, as the twin does.
  - Add the missing-toolchain case to the self-test of `toolchain-suites-check.py` (rule F).
  - Consider a dead proxy (`https_proxy=http://127.0.0.1:9` and the upper-case and `ALL_PROXY` forms) in the
    suites' environment, so that no suite can reach the network at all.

### B3 (P3, TR4): the stderr logs follow `$TMPDIR` unchecked, so "never /tmp" fails with `TMPDIR=/tmp`

- **Where:** `c/ideil_errlog.c:33-48`. `log_dir` takes `$TMPDIR` as it is. The Lean side's
  `ideil_user_temp_dir`, in the same file, refuses a folder that is group- or world-writable, but the log
  path does not. The header (`:3`), the decision and SECURITY S-8 all say "never the shared /tmp".
- **Scenario:**
  - With `TMPDIR=/tmp`, the log is `/tmp/ideil-stderr-<pid>.log`.
  - `O_NOFOLLOW` stops a planted symbolic link. A planted *hard link* to a file the user owns passes the
    owner check, and IDEiL's stderr is appended to it. My home is mode 0750 with group `staff`, so another
    standard account can traverse it.
- **Evidence (ran):**
  - The terminal UI under the pty harness with `TMPDIR=/tmp` wrote `/tmp/ideil-stderr-<pid>.log` (mode 0600,
    one link).
  - 190 zero-byte `ideil-stderr-<pid>.log` files dated 2026-11-13 sit in the shared /tmp. The only suite that
    sets `TMPDIR=/tmp` is `tests/pty/test_crash.py`'s `test_shared_tmp_not_used`, which SIGKILLs the app, so
    its log is never removed. That test asserts the recovery copy stays out of /tmp, while the log goes there.
- **Direction:**
  - Choose the log folder with the same check as `ideil_user_temp_dir`, falling back to `confstr`.
  - Refuse a log file whose `st_nlink != 1`.
  - Make that test clean up after itself, or assert that its log is not in /tmp.

### B4 (P3, TR1): the token travels on command lines that every account on the Mac can read

- **Where:**
  - `Ideil/Project/Viewer.lean:64`: `ideil-gui --viewer <url>`, the URL with its token, for the viewer's
    whole lifetime.
  - `Ideil/UI/App/Files.lean:176`: `/usr/bin/open <url>`, briefly.
- **Evidence:** `ps -axo user,args` lists other users' arguments; I saw root and `_accessoryupdater`
  processes with their arguments (ran). The code paths I read.
- **Consequence:** another local account can read the token from `ps` and fetch the site over loopback.
  That includes a private project's built blueprint, which the 0750 home folder would otherwise hide. This
  is the "knowing the port is not enough" property the decision gives the token.
- **Direction:** hand the viewer its URL over the pipe it already has, or another inherited descriptor. For
  `open`, accept the exposure and document it.

### B5 (P3, TR3): a page can make IDEiL load any non-http(s) URL in its tab, and Open in Browser passes on any scheme

- **Where:**
  - `c/ideil_gui_webview5.m:75-84`. For a pop-up (`window.open` or `target=_blank`) that is neither
    `lean:`/`ideil:` nor an external http(s) origin, the delegate calls `[v loadRequest:a.request]`. That
    covers `file:`, `data:` and custom schemes, with no press needed. macOS lets scripts open windows by
    default.
  - `Ideil/UI/RunWebTab.lean:257-258` with `:266-278` and `:302-308`. The toolbar's Open in Browser runs
    `/usr/bin/open w.url`, and `w.url` follows the page through `done` and `fail` events. After a script's
    `location = 'vnc://…'` (or `smb:`, `ssh:` and the like) fails, the tab keeps that URL.
- **Scenario:**
  - A page script navigates to a handler scheme. The tab shows "⚠ Cannot load vnc://host". Open in Browser
    then starts that handler, not a browser.
  - A pop-up to `file:` turns a navigation WebKit itself would refuse into an app-initiated load.
- **Evidence:** read. The code paths are certain; WebKit's exact behaviour (the failing URL in the error, and
  `loadRequest` of a `file:` URL) is unverified, so this is a suspect.
- **Contract:** `WebPolicy`'s module doc says "Everything else is refused".
- **How to settle:** a hidden-instance `t1b.sh` flow.
  1. A page runs `window.open('file:///etc/hosts')`, then `location = 'vnc://127.0.0.1:1'`.
  2. `probe target web:url` shows the tab's URL.
  3. Open in Browser is pressed, with `IDEIL_OPEN_URL` logging its argument.
- **Direction:**
  - In `createWebViewWithConfiguration`, load only same-origin http(s) and push everything else as
    `blocked`.
  - In Lean, let Open in Browser and `open` act only on http(s), or on the URL IDEiL itself loaded. Make
    that a pure, tested rule.

### B6 (P3, FU1): the terminal viewer's Lean button prints the whole address with its token, and does nothing else

- **Where:** `Ideil/UI/RunWebJump.lean:498` (`viewer-jump` → `webJump`) and `:227`
  (`Not a Lean link: {url}`).
- **Scenario:** the viewer's Lean button sends the page's own address (`IdeilGui/Entry.lean` forwards a
  non-`lean:` jump without the gate, as designed). The terminal answers
  `Not a Lean link: http://127.0.0.1:<port>/<token>/…`. That is a status message about an IDEiL site page
  with the token in it, against FU1's "status messages show the site path". The button also never reaches
  the page's declarations, as the GUI's detached-window button does through `webJumpFrom` → `webLean`.
  `tests/pty/test_b8.py`'s fake viewer only sends a `lean:` link, so nothing covers this path.
- **Evidence:** read.
- **Direction:** route `viewer-jump` through the same choice as `webJumpFrom`, use `siteShown` in the
  fallback message, and add a fake-viewer line that sends the page's URL.

### B7 (P3, TR3): the flood half of S-6's fix has no committed test

- **Where:** `c/ideil_gui_webq.c:22-39`. `nav`, `open` and `blocked` may take at most 48 of the 64 places.
- **Evidence (read):**
  - The status records a scratch C harness for the 48/16 share.
  - `LeanTests/WebGate.lean` never touches the C queue.
  - `tests/gui/t1b_web_gate.txt` pushes 8 bulk events.
  - Removing `bulk()` would fail nothing, although SECURITY S-6 lists those two tests for the fix.
- **Direction:** a scripted step that triggers more than 64 same-document navigations, then a press and a
  jump that must still land; or a small extern-backed unit over the queue.

### B8 (P3, TR5): the elan-default proof's read-only folders do not stop a download

- **Where:** `scripts/elan-default-check.sh:51-60`. `toolchains/` and `bin/` are mode 0555, but the scratch
  root stays writable, for `known-projects`. The decision claims "cannot install anything: no download".
- **Scenario:** a suite inside the proof calls a proxy for a toolchain that is not installed. elan fetches and
  unpacks under the writable root (`tmp/`, `downloads/`) before it fails to move the result into
  `toolchains/`.
- **Evidence:** suspect. This rests on elan's install order, which I did not run. It is the failure the proof
  exists to catch, and it would still use the metered connection.
- **Direction:** run `under` with a dead proxy, as in B2.

### B9 (P3, proofs as cited by TR2's S-4 row): two git theorems are weaker than their docstrings

- **Where:** `proofs/IdeilProofs/Project/Git.lean:50-73`.
  - `guardedArgs_filters` proves only `∀ x ∈ filterOffArgs n, x ∈ argv`. `"-c"` is a member trivially, and
    the statement would still hold if the switch-offs came after the subcommand, where git would read them
    as pathspecs. The docstring says "before the subcommand".
  - `guardedArgs_textconv` proves membership. Its docstring says "right after the subcommand".
  - The private lemma `shape` has the real fact.
- **Evidence:** read.
- **Direction:** state the prefix shape publicly (`argv = baseArgs ++ fs.flatMap filterOffArgs ++ rest` with
  `rest[0]? = args[0]?`) and the position of `--no-textconv`.

### B10 (P3, FU1): `WebLocation.decodePart` is new pure code with a `while` loop

- **Where:** `Ideil/UI/WebPolicy.lean:150-173`: `while` and `cs[i]!`. STYLE's "Pure code" rule forbids this
  in new pure code.
- **Evidence:** read. `proofs/IdeilProofs/UI/WebPolicy.lean` says outright that the display rule is
  unproved because of this loop.
- **Direction:** structural recursion over the character list, so that `forDisplay` can be proved against
  FX1's reference decoder.

### B11 (P3, TR1): a request head that is not UTF-8 gets no answer after 10 s

- **Where:** `Ideil/Project/Serve.lean:374-386`. `readHead` decodes the whole buffer with `fromUTF8? … getD ""`,
  so it never finds `\r\n\r\n` in a head with a non-UTF-8 byte. It waits out the deadline and closes without
  an answer. A head cut at 64 KiB is parsed as if it were complete.
- **Evidence:** read.
- **Consequence:** browsers percent-encode, so normal use rarely meets this. The module doc promises "then it
  is answered and closed".
- **Direction:** search the bytes for CRLFCRLF and answer 400 or 431 at once.

## Claims of the status files

**Confirmed by running (at `1e100b1b`, QA copy):**

- TR1: real-server checks. A link out of the site gets 403 (file and directory). A foreign Host, Origin or
  `Sec-Fetch-Site: cross-site` gets 403. A missing or wrong token gets 403. Four encodings of `..` get 403.
  `localhost:<port>` and the own origin are answered. The 33rd connection gets 503. A silent connection is
  dropped at the deadline. (`ServeHardening.run`, 23/23.)
- TR2: on a live fixture, `Git.status`, `diffU0` and `show` run no monitor, filter, textconv or external diff,
  while plain `git status` does. `.`-names are refused. The glob agrees with the reference and decides 20
  stars in under 1 ms. (`RepoHardening.run`, 19/19.) Also: git 2.54 reports a filter from `include.path` with
  scope `local`, so `localFilters` switches it off.
- TR3 and FU1:
  - Gate through the reducer: no jump or open without a press, one action per press, the open limit, the
    detached window's Lean button.
  - Location and messages: no token in the toolbar, the tab name or the messages.
  - (`LeanTests.WebGate.run`, 42/42; fuzz web-gate and web-jump at seed 7.)
- TR4:
  - Lines: a 1 GiB line is cut with the marker, and a 15 MiB line is split in linear time.
  - Caps and controls: the LSP body is refused over 256 MiB, and C1 controls never reach the terminal.
  - Recovery and build: copies go outside the project folder, and no toolchain path is left in the binary.
  - (`LocalHardening.run`, 38/38.)
  - The 16 MiB cut itself is confirmed in the app (B1).
- TR14: markers in the terminal frame and in GUI cell runs, boxes with pixel chrome, one Problems row.
  (`LeanTests.InvisibleChars.run`, 26/26.) Scan timing printed "ten first scans 50 ms" CPU, consistent with
  the status.
- FX1: `ideil-fuzz --seed 7 --count 2000 --target web-location` gives FUZZ PASS (5 stored cases replayed,
  including the d1a1b855 one). serve-request and serve-resolve also pass.
- TR5: with the toolchain installed, the set-up puts the checkout's toolchain first on PATH (the runner
  printed `lean` = `…/leanprover--lean4---v4.35.0/bin/lean`).

**Confirmed by reading:**

- TR1:
  - Loopback bind (`INADDR_LOOPBACK`).
  - Tokens: 16 random bytes; a token per server; mounts only on the docs server, all IDEiL content.
  - `respond` reads only through `locate` and `inside`.
  - Proofs: `respond_reads_inside` and `respond_unadmitted` are stated over every file-system model, and
    `respond` is the function `serveConn` calls.
- TR2:
  - `guardedArgs` adds everything its docstring lists.
  - `--` comes before the path in `diff`, and `HEAD:./` is used in `show`.
  - `toolchainDir?` gives one component under `toolchains/`.
  - The position-set glob is structural, with the (p+1)(s+1) bound the decision states. The decision does
    not claim O(p+s).
- TR3:
  - The native side treats an unknown `_isUserInitiated` as no.
  - The viewer applies the same gate in `IdeilGui/Entry.lean`.
  - The C queue is small and documented.
- TR4:
  - Logs are opened with `O_NOFOLLOW`, mode 0600 and the owner check.
  - `LineReader` search is linear, with drop-to-newline after a cut.
  - `readLspBody` checks `Content-Length` before reading the body.
  - `safeChar` is applied in `putStr` and `Ansi.renderUpdates`.
- TR14: `startsAt`'s byte patterns match `kind?`. Flagged characters are one cell wide. The VT emulator drops
  them. Problems reads the per-tab cache.
- FX1: the reference decoder is an independent restatement (its own hex and unsafe list).

**Not confirmed:**

- All parent-commit runs: TR1's 6 of 6 on `ae46c73d`, TR2's on `6dc01e8c`, TR3's 14 checks, TR4's, TR14's 8,
  and FU1's 20 failing checks. These need builds.
- The GUI flows: `t1b.sh` gate, recover, bidi, interrupt, nodeview. GUI runs are not allowed here.
- The `elan-default` proof run and `accept.sh` rows. These need `qa.sh`.
- The pty scenario `113_bidi_markers` and `StderrLogTest`. I ran my own pty probes instead.
- TR2's 183-file measurement table.
- TR3's scratch C harness (not in the repository).
- FU1's wheel traces and its claim that the trackpad factor is 1.25.

## Not covered

- FU1's wheel work (`RunSplit.splitMouse` swapped-state scrolling, Option-wheel in the terminal, the
  trackpad factor and the 1/600 pt units): I read the diff, not the tests.
- TR4's GUI `dup2` change in `c/ideil_gui_main.c`, `c/ideil_term.c`, and `-ffile-prefix-map` in the
  lakefile. TR4b's temp-folder variant of the recovery copies I read only as far as `Recovery.lean`.
- TR5's sweep of about 19 scripts. I read `env.sh`, `home-isolate.sh`, `home_isolate.py`,
  `elan-default-check.sh` and `toolchain-suites-check.py`.
- TR3's changes in `IdeilGui/Script.lean`, `IdeilGui/WebTest.lean` and `PxWeb`.
- TR14's pixel painter beyond the stub test, and the diff halves.
- The proofs of `Ignore`: read in part.

## Scratch left for the overseer

The probe scripts are in `/tmp/rev-rv-tr1-big/` (`probe.py`, the B1 run; `tmplog.py`, the B3 run), with
`/tmp/rev-rv-tr1-run.sh` and `/tmp/rev-rv-tr1-fuzz.sh`. All are small; delete them at will.
