# RV-TR1, reviewer A: Trust 1 (behaviour and safety)

Reviewed: the code of TR1, TR2, TR3, TR4, TR5, TR14, FX1 and FU1 as it stands on main at `1e100b1b`.
Runs were made in `/Users/eric/Github/IDEIL-wt-qa`, whose head is exactly `1e100b1b`, under the
harness's scratch home (`source scripts/home-isolate.sh`). Nothing was built, nothing was downloaded,
and nothing in the copy's `.lake` was written. The files behind the findings are unchanged on main up
to `62907642`, except for one-line changes that do not touch them.

## Verdict: sound with changes

The hardening these packages claim is real, and their tests attack it. I ran every reviewed
package's test units at `1e100b1b` and all of them pass:

- the site server refuses a foreign `Host` or `Origin`, a missing token, links out of the root and a
  33rd connection;
- automatic git calls run none of a hostile repository's programs;
- `.`/`..` toolchain names are refused;
- the linear glob agrees with the backtracking reference;
- the web gate allows one action per recent press;
- a 1 GiB child line is cut;
- recovery copies are private and live outside the project folder;
- bidirectional controls are drawn as markers.

There is one P1, at the web-tab boundary: one press in any page, including an internet page, puts
code that page chose into the Scratchpad, hides the start of it, and (from a detached page) hands the
Scratchpad the keyboard, so the next Enter runs it. Three P2s follow:

- TR4's stderr log can still be opened through a hard link in a shared `TMPDIR`;
- TR4's 16 MiB cut silently drops the worker's whole-document diagnostics push;
- TR5's `env.sh` fails open to elan's proxies, which install toolchains on demand.

The rest are P3.

## Findings, most serious first

### A1 (P1) Any page in a web tab can put code into the Scratchpad with one press; the Scratchpad takes the focus (from a detached page, the keyboard too) and shows only the end of the code; the next Enter runs it

- **Where.** `Ideil/UI/RunWebJump.lean:110-115` (`parse?` takes `lean:scratch/` from any URL),
  `:218-226` (`webJump` fills the Scratchpad), `:483` (`webJumpFrom`: a detached tab adds
  `webTabGo id "main"`), `:501-512` (the only condition is `WebGate.admit`'s recent press). Also
  `Ideil/UI/RunScratch.lean:141-143` (`scratchFill` → `showScratch`, `focus := .panel`) and
  `Ideil/UI/Scratch.lean:320-327` (the input is drawn on one row, scrolled so that the cursor, left
  at the end by `setInput`, is visible). Packages: TR3 (the gate) and FU1. The `lean:scratch/` link
  itself is LB1's, which is not in this review's list.
- **What is wrong.** Neither the gate nor the parser asks where the link came from. The only producer
  meant to send these links is the bundled books on IDEiL's documentation server (`BookLinks`). But
  web tabs routinely show internet pages: View ▸ Open URL in Web View, and the hosted-documentation tab
  of Go: Open Documentation, from which the page can go anywhere (see A8). Any click in such a page is
  the press, and a script running inside that click can make the `lean:` link activation that WebKit
  reports as the user's. TR3's own flow `t1b.sh gate` shows a gesture-run script click arriving as
  `jump`.
- **Scenario.** A trusted project, a Lean file active, an internet page in a detached web tab:
  1. The user clicks into the page's search field.
  2. The page's handler clicks a hidden link
     `<a href="lean:scratch/%23eval%20IO.Process.run%20…%20(many%20spaces)%0A%23eval%201%20%2B%201">`.
  3. IDEiL fills the Scratchpad, raises the main window with its GL view as first responder, and
     says "The code is in the Scratchpad: Enter runs it…".
  4. What the user types next goes to the Scratchpad, and Enter sends the whole input, first command
     included, to the supervised worker, which runs `#eval` with full IO.

  With a docked tab the code waits in the input, which persists and is even kept in a recovery copy,
  until the next Enter there. The row shows only `λ> … ⏎#eval 1 + 1`.
- **Evidence (ran).** A scratch evaluation (`/tmp/rev-rv-tr1-scratch/A1.lean`) drove the reducer at
  `1e100b1b` with a web tab on `https://example.org/page`, one `focus` event and the link.
  - Docked: `focus=panel`, a 344-byte input, input row `λ>` followed by blanks, then `⏎#eval 1 + 1`.
  - Detached: in addition the command `webTabGo 1 "main"`, and the message "The code is in the
    Scratchpad: Enter runs it after the active Lean file's last command".
  - Detached, with the engine label a live worker sets: Enter sends a 344-byte scratch request that
    starts `#eval IO.println "page code ran"`.

  The existing stub test `FX4 restricted folder: a lean:scratch link from a web tab fills the
  Scratchpad` sends the link from `file:///tmp/fx-page.html`, which is not one of IDEiL's sites, and
  expects the fill. The native parts (the gesture flag, the main window taking the keys) I read but
  did not run.
- **Consequence.** Code chosen by an internet page runs with the user's rights in a trusted
  workspace after one click in the page and one Enter, and the start of that code is never shown.
  This contradicts LB1's stated default: "A page cannot make IDEiL run code".
- **Direction.**
  - Honour `lean:scratch/` only while the tab's current URL is on the documentation server's base
    (`Serve.docsKey`'s `Server.url`); refuse it elsewhere with a message.
  - Never move the keys or raise the main window for a fill.
  - Draw a filled multi-line input from its start (or as several lines), and require a click on
    `[Run]` for an input that came from a page.
  - Consider the same origin rule for `lean:decl` / `lean:source`.

### A2 (P2) S-8 is fixed only when `TMPDIR` is private: in a shared `TMPDIR` the stderr log opens through a hard link to one of the user's own files

- **Where.** `c/ideil_errlog.c:35` (`log_dir` takes `$TMPDIR` as it is), `:43` (`O_APPEND | O_CREAT |
  O_NOFOLLOW`, no `O_EXCL`), `:45` (kept when it is a regular file owned by this user). The same
  file's `ideil_user_temp_dir` (`:54-58`) does check owner and no group or other write, and the file's
  header claims "never the shared /tmp". Package TR4.
- **Scenario.** The user exports `TMPDIR=/tmp` (or another shared folder) and runs the terminal UI.
  Another account on the Mac creates `/tmp/ideil-stderr-<pid>.log` for likely pids as hard links to
  the victim's `~/.zshrc`. `enableRaw` opens one: it is not a symbolic link, so `O_NOFOLLOW` does not
  refuse it, and `fstat` shows a regular file owned by the victim. stderr (runtime warnings, panics,
  `eprintln`) is then appended to `~/.zshrc`, and it is not removed at exit because it is not empty.
- **How I know.** Read. That another user may hard-link to a file it does not own is POSIX behaviour
  that macOS keeps; I believe this but did not test it on this Mac. The S-8 test (`StderrLogTest`)
  covers only `TMPDIR` unset.
- **Run that settles it.** A pty run of `ideil` with `TMPDIR` set to a world-writable sticky scratch
  folder that holds hard links `ideil-stderr-<pid>.log` (over the pid range) to a scratch file of the
  same user; check that the file grew.
- **Direction.** Choose the log folder with the same private-folder test as `ideil_user_temp_dir` (or
  call it), refuse `st_nlink != 1` after the open, or create with `O_EXCL` under a fresh name.

### A3 (P2) The 16 MiB line cap drops the worker's whole diagnostics push without a word: the editor shows a finished check with stale diagnostics

- **Where.** `Ideil/Engine/Supervised.lean:354` (the worker's stdout read with the default
  `LineReader`, `Ideil/Rt/IO.lean:532`), `:407` (a line that does not decode goes to the tail and is
  otherwise dropped), `:264-266` (diagnostics are set only from a decoded push; no reconciliation).
  `Ideil/Engine/Worker.lean:126-141` sends the whole document's diagnostics as one line and records
  it as sent. Package TR4.
- **Scenario.**
  1. A Lean file holds an `#eval` whose output is about 17 MB (`#eval List.range 2500000`).
  2. The worker's `Notify.diagnostics` line exceeds 16 MiB, is cut with ` [line truncated…]`, fails
     to decode and goes to the tail.
  3. `st.diags` keeps the previous set while the small `Notify.status` push says the worker is idle.
  4. While that output stays, every later push is dropped too. An error the user then introduces
     elsewhere is not shown, and a fixed one stays shown.

  A scratch answer over 16 MiB is lost the same way. The request then times out, the row blames a
  runaway `#eval`, and the worker is replaced.
- **How I know.** Read. TR4's decision says a cut worker message "goes to the worker's tail like any
  other stray line", but this line is the diagnostics of the whole document, which is worse than
  recorded.
- **Run that settles it.** An engine test: that document through the supervised engine, then an edit
  that adds a type error; expect the error in the diagnostics.
- **Direction.** Have the worker cap each diagnostic's text, with a marker, so that no push nears the
  reader's cap. Or read the worker's own protocol with a larger cap and treat a cut worker line as a
  protocol failure that the user sees.

### A4 (P2) `scripts/env.sh` fails open to elan's proxies, and derives `ELAN_HOME` from `$HOME`, unlike its Python twin

- **Where.** `scripts/env.sh:32` (`ELAN_HOME="${ELAN_HOME:-$HOME/.elan}"`, exported), `:43-46` (a
  missing pinned toolchain gives a warning only; `$ELAN_HOME/bin` stays on `PATH`). Its twin
  `scripts/home_isolate.py` `pin_toolchain` falls back to `IDEIL_REAL_HOME`. Package TR5.
- **Evidence (ran, without running `lean`).** `env -i HOME=/tmp/rev-rv-tr1-fakehome
  PATH=~/.elan/bin:… bash -c 'source scripts/env.sh; command -v lean'` in the QA copy gives:
  - `ELAN_HOME=/tmp/rev-rv-tr1-fakehome/.elan`, which is empty;
  - `IDEIL_SUITE_TOOLCHAIN_DIR` unset;
  - `lean` resolving to `/Users/eric/.elan/bin/lean`, elan's proxy, which would then run with an
    empty elan home and install the toolchain on first use.

  Under the same conditions the Python twin picks `~/.elan/toolchains/leanprover--lean4---v4.35.0`.
- **Consequence.** A script that sets its own scratch `HOME` before sourcing `env.sh` (the way this
  round's download happened), or any run after a toolchain bump that is not installed yet, reaches
  elan's on-demand install: a multi-hundred-MB download on a metered line. `home-isolate.sh` avoids
  it only because it sets `ELAN_HOME` before it moves `HOME`.
- **Direction.**
  - Fall back to `IDEIL_REAL_HOME` as the twin does.
  - When the pinned toolchain is missing, fail closed: return non-zero and put a refusing `lean`,
    `lake` and `elan` first on `PATH`, or leave `$ELAN_HOME/bin` off it.
  - Let `toolchain-suites-check.py` flag scripts that change `HOME` before sourcing `env.sh`.

### A5 (P3) IDEiL's git calls pass file paths as pathspecs, so glob characters (and `:` magic) in a name reach other files: wrong gutter marks, and commit, add and unstage take in other files

- **Where.** `Ideil/Project/Git.lean:155` (`git diff -U0 … -- rel`) and `Ideil/UI/RunGit.lean:128,
  140, 189, 193` (`commit`, `reset -q`, `commit --only`, `add`, each `-- <path>`). Neither `baseArgs`
  nor `spawn`'s environment sets `--literal-pathspecs` / `GIT_LITERAL_PATHSPECS`. Package TR2 (its
  hardening of git arguments; the calls themselves predate it).
- **Evidence (ran, plain git in `/tmp/rev-rv-tr1-git`, since removed).** With `a?.lean` and
  `:(glob)*` unchanged and `ab.lean` changed on two lines:
  - `git diff -U0 HEAD -- 'a?.lean'` and `-- ':(glob)*'` both print `ab.lean`'s two hunks;
  - `parseHunks` ignores the `diff --git` header, so the gutter of the unchanged file shows them;
  - with `--literal-pathspecs` both print nothing.
- **Consequence.** False gutter marks. Committing, staging or unstaging `a?.lean` also takes in
  `ab.lean`'s changes, and a glob in a parent folder's name (`[draft] proofs/`) can do the same.
- **Direction.** Add `--literal-pathspecs` to `baseArgs` (it covers `run` too), or set
  `GIT_LITERAL_PATHSPECS=1` in `spawn`.

### A6 (P3) Git's own environment from the user's shell reaches every git call (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_CONFIG_*`, `GIT_EXTERNAL_DIFF` …)

- **Where.** `Ideil/Project/Git.lean:100-104`: `spawn` adds three variables, and `Rt.IO.mergedEnv`
  (`Ideil/Rt/IO.lean:463-467`) keeps everything else. `Ideil/Project/Library.lean:175` has the same
  three. Package TR2.
- **Scenario.** The terminal UI is started from a shell with `GIT_DIR` exported (a dotfiles set-up,
  a `git rebase -x` or `bisect run` session). The tree marks and the gutter then describe that other
  repository, and Source Control's commit, add, unstage and stash act on it.
- **How I know.** Read.
- **Direction.** Unset the repository-selecting and config-injecting variables, with the `(k, none)`
  form, for IDEiL's calls.

### A7 (P3) Zero-width characters outside the marked set still hide text: U+034F and U+FE00–U+FE0F draw as nothing and raise no Problems row

- **Where.** `Ideil/Core/Invisible.lean:45` (`kind?`) against `Ideil/Term/Width.lean:22,28`, which
  gives both ranges width 0; `Screen.putStr` drops width-0 characters. Package TR14.
- **Evidence (ran, `/tmp/rev-rv-tr1-scratch/A6.lean`).** `charWidth` is 0 for both and `isFlagged`
  is false for both. The strings `def «main͏» … «main︁»` and `def «main» … «main»` draw identical
  cells, while the strings differ, and `lineCount` is 0.
- **Consequence.** A string literal or comment, and very likely a `«»` name, can differ invisibly in
  review: the class TR14 is meant to close. (TR14's decision rejected VS Code's full table, citing
  spaces that are drawn as blanks; these are not drawn at all.)
- **Direction.** Mark every character that `charWidth` gives 0 cells and that is
  `Default_Ignorable_Code_Point` (U+034F, the variation selectors when not after an emoji, U+180E,
  U+206A–U+206F, U+E0000–U+E0FFF), or show them as `▯`.

### A8 (P3) A page's own navigation to another origin by script, meta refresh or redirect stays in the tab: "links elsewhere open the browser" covers link activations and form submissions only

- **Where.** `c/ideil_gui_webview5.m:53-56`. Package TR3 (the claim "web tabs fail closed"; the policy
  is older).
- **Scenario.** A page runs `location.href = "https://elsewhere.example/"`. The navigation type is
  "other", so it is allowed and reported as `nav`, and the foreign page loads in the tab under the
  tab's press record. This is how a foreign page reaches A1's path from a tab that showed a trusted
  site.
- **How I know.** Read.
- **Direction.** Cancel and report as `open` every main-frame navigation to another origin that is
  not IDEiL's own load, server redirects included; decide in Lean as for `open`.

### A9 (P3) An accept error other than the four handled ends the server's accept loop for good, while the server stays registered as running

- **Where.** `Ideil/Project/Serve.lean:451-466` and `c/ideil_net.c:44-51`. Package TR1, whose rewrite
  of the loop this is.
- **Scenario.** `accept` fails with EMFILE (the process is out of descriptors; IDEiL does not raise
  the launchd default). The exception leaves the `repeat` and the `while`, so `fd.close` is skipped
  and `stopRef` stays false. Connections queue in the backlog and are never answered, and
  `Serve.start` / `get?` keep handing out this server's URL until IDEiL restarts.
- **How I know.** Read.
- **Direction.** Catch around the loop body: set `stopRef`, close the socket in `finally`, and let
  `start` replace a server whose loop task has finished.

### A10 (P3) The terminal viewer gets the site URL, token included, on its command line, where other local accounts can read it for as long as the viewer is open

- **Where.** `Ideil/Project/Viewer.lean:64` (`#["--viewer", url]`; line 67 on main). Package TR1 (the
  token's purpose against other local users).
- **Evidence (ran).** `ps -axo user=,args=` shows other accounts' full arguments on this Mac.
- **Consequence.** Another account reads `/<token>/` from `ps` and reads the served blueprint through
  the loopback port.
- **Direction.** Pass the URL on standard input, or in a file that only this user can read.

### A11 (P3) The S-3 deadline test cannot tell a whole-request deadline from a per-read timeout

- **Where.** `LeanTests/ServeHardening.lean:249-256`: the connection sends nothing. Package TR1.
- **What is wrong.** A silent connection is dropped by a per-read timeout as well. A client that sends
  one byte every 200 ms, under a 300 ms deadline, is the case the fix exists for, and nothing checks
  it.
- **How I know.** Read.
- **Direction.** Add a trickling client and expect it dropped within the deadline.

### A12 (P3) Responses carry no `X-Content-Type-Options: nosniff`

- **Where.** `Ideil/Project/Serve.lean:228-230` (`head`). Package TR1.
- **Consequence.** Small today: every byte served is the site's own, at its own origin. It is still a
  cheap defence in depth; add it with FX-BP's content policy.
- **How I know.** Read.

## Notes that are not findings

- **Site server**, by reading:
  - a page of a trusted project's blueprint cannot reach the documentation server's listing or
    books: another port, origin and token, and its CORS requests carry a foreign `Origin`;
  - only IDEiL's bundled content is ever mounted under one token (`Docs.sites`);
  - no site of a restricted folder is served;
  - a site root that is itself a link is resolved once at `listen`, which is by design (only trusted
    folders' sites are served).
- **`readHead`** decodes the whole buffer again for every chunk, and a request head holding a byte
  that is not UTF-8 is answered by nothing and holds its slot until the deadline. Browsers do not
  send such heads.
- **TR14** flags U+200D inside emoji sequences, so a README or a docstring with 👩‍💻 gets a ⚠
  Problems row (ran: `lineCount` 1). This is a choice the decision made; noted because users will
  see it.
- **`Serve.start`** does not compare `index` when it reuses a server.

## The reports' claims

**Confirmed by running**, in the QA copy at `1e100b1b`, unit selectors through `IDEIL_TEST_UNITS`;
all passed, 162 checks:

- **TR1.** The 23 `ServeHardening` checks (Host, Origin, Sec-Fetch-Site, token, links out of the root
  as file and as folder, the four `..` encodings, the 33rd connection 503, the silent connection
  dropped).
- **TR2.** The 19 `RepoHardening` checks:
  - no marker from fsmonitor, filter, textconv, external diff or the submodule's filter, while plain
    `git status` runs them;
  - `.`/`..` toolchain names refused, with IDEiL's own `bin`;
  - the glob equal to the reference on 1365 × 1093 exhaustive pairs, on 4000 random pairs, and on
    this repository's 154 patterns × 3356 names.
- **TR3 / FU1.** The 42 `WebGate` checks: the S-5/S-6 gate, at most three opens, the location with no
  token, decoded site paths, raw when unsafe, the status messages showing the site path.
- **TR4.** The `LocalHardening` checks:
  - a 1 GiB line arrives cut to 16 MiB with the marker; an LSP body over 256 MiB is refused before it
    is read;
  - C1 is shown as U+FFFD;
  - recovery copies are outside the project folder, folder 0700 and copy 0600, a link at the copy's
    name is not followed, the temporary-folder fallback is private;
  - no toolchain home path in the binary.
- **TR14.** The `InvisibleChars` checks (markers in rows and frames, the boxes, the Problems row, the
  emulator dropping the characters). Scan cost: ten first scans of 50k lines 50 ms CPU; 100 unchanged
  frames 20 ms.
- **FX4 (relied on by FU1 and TR3).** The `WebJumpTrust` checks, including the scratch link from a
  `file:` page.
- **FX1.** `ideil-fuzz --target web-location` passed at seeds 7 and 42, 2000 inputs each, with the
  stored cases replayed.
- **TR5 (partly).** Under a scratch home the Python twin pins the real elan's 4.35.0. `env.sh` does
  not (A4).

**Confirmed by reading:**

- **TR1.** The loopback-only bind; 10 s send and receive timeouts; GET and HEAD only; 403 for every
  refusal; a 16-byte random token per server; containment of the real path; mounts limited to
  bundled content.
- **TR2.** `guardedArgs` (`--no-textconv`, `--ignore-submodules=dirty`, local and worktree filter
  drivers off, a name `-c` cannot carry means no call); `localFilters` reads the `-z --show-scope`
  pairs; `toolchainDir?` gives one component; the position-set glob and its two fast paths are
  equivalent to the reference.
- **TR3.** `_isUserInitiated` unknown means no; the C queue keeps 16 places for events that are not
  bulk.
- **TR4.** Logs 0600 with `O_NOFOLLOW` and the owner check (except A2); the recovery folder 0700,
  copies 0600 written by atomic rename; the signal handler's copy 0600 with `O_NOFOLLOW`; the
  `LineReader` appends linearly and keeps a line of exactly `maxLine` bytes whole; header lines
  capped at 64 KiB.
- **TR14.** The UTF-8 byte patterns of `startsAt` match the set; `Scan.update` keeps the counts
  consistent; `safeText` covers the pixel chrome's texts and window titles.
- **TR5.** `home-isolate.sh` sets `ELAN_HOME` before it moves `HOME`; `elan-default-check.sh` links
  toolchains into read-only folders and fails if anything under the real `ELAN_HOME` changed.
- **FU1.** The wheel arithmetic is exact (`preciseU` 75 gives 1.25 points a point); the swap for a
  wheel over the other group restores the focus, popups and caret.

**Not confirmed:**

- Every "fails on the parent commit" claim (TR1 6/6, TR2's markers and hang, TR3's 14 checks and the
  flow, TR4's behaviour checks, TR14's 8 checks, FU1's 20 failures, TR5's 18 findings): that needs a
  build of the parent.
- `accept.sh` (TR1, TR2) and every `qa.sh --quick` result.
- The GUI flows (`t1b.sh` gate, bidi, recover, interrupt) and `gui-smoke.sh`.
- TR5's `elan-default-check.sh` proof run and `toolchain-suites-check.py`.
- TR4's pty tests (`test_crash`, `test_f6_signals`, the F1b scenarios).
- TR14's 50k first-frame timing.
- TR3's C-queue harness.
- FU1's wheel traces.

## Not covered

- TR5's `toolchain-suites-check.py` rules and the swept scripts (gui-drive, golden, v3-shots,
  gui-regress, qa2_run, fuzz-long, feel-baseline, the three pty tests).
- TR4's `c/ideil_sys.c` changes (`writePrivate` kind 3, the mkdir mode), `Rt.IO.writeDurable` and the
  `-ffile-prefix-map` rows of the lakefile.
- TR14's editor painter and diff halves (`Ideil/UI/View/Editor.lean`), the Problems and frame code
  (`State/Problems.lean`, `State/Frame.lean`) and `Vt.printChar`, seen only through the tests.
- TR3's `IdeilGui/Script.lean`, `IdeilGui/WebTest.lean`, `PxWeb` and `RunHelp` changes; FU1's
  `RunTerminal` Option-wheel and `Update` changes.
- The pty tests, scenarios and GUI flow files that the packages changed.
- `BlueprintAnchors.resolveSource`, `OwnSource.resolve` and `Ideil/UI/Git.lean`'s `parseStatus`: not
  re-read.
