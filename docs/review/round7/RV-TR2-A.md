# RV-TR2, reviewer A: Trust 2 (behaviour and safety)

Reviewed: TR6, TR7, TR8, TR9, TR10, TR4b, TR15, FX5, FX8 as they stand on main at `4f24d848`
(sources read from `git archive 4f24d848`). Runs used the built copy `IDEIL-wt-sentinel` at
`2fb81d45` (FX8's last commit; the landings after it, TH8, BP5 and DM3, do not touch the code below
except two classification lines in `TrustPolicy.lean`). Every run used a scratch `HOME` under
`/tmp/rev-rv-tr2-home`, scratch fixtures under `/tmp/rev-rv-tr2-*`, and stopped every process it
started. Nothing in any checkout was changed.

## Verdict: not sound

Two P1s. The app's launch runs elan inside the opened folder before any trust check, so the trust
chokepoint TR6 describes as covering "every process-starting path" does not. And the quit without
a prompt (TR15) throws away unsaved text, without a word, whenever that buffer's recovery copy was
not written (an unwritable recovery folder, a full disk, a file name the copy format refuses, a
buffer over 128 MiB). I reproduced the second under the pty harness. Five P2s follow: three
reproduced by running, one read, one checked with `strings`.

The rest of the track held up when I checked it. The job and engine chokepoints are where the
decision says, the product binaries hold none of the hook names, the recovery-copy decoder is
total and bounded, FX5's removal never follows a link, and FX8's `walkCapped` ends on cycles and
stays inside.

## Findings, most serious first

### A1 (P1, TR6): the app's launch runs elan in the opened folder before trust

`c/ideil_gui_cocoa.m:28-32, 38-46, 91-92`.

**What happens.** When IDEiL.app is opened with a document (Open With on a folder or a `.lean`
file: `mac/Info.plist` registers both), `ideil_gui_cocoa_prelaunch` changes into that folder and
then calls `setupPath()`. When a `lean-toolchain` exists in that folder or above it
(`governed()`), `setupPath` runs `$ELAN_HOME/bin/lean --print-prefix` there, with a 2 s bound. That
`lean` is elan's proxy. It reads the folder's `lean-toolchain` and resolves the toolchain the file
names, installing it on demand if it is not installed (elan's documented behaviour). The printed
prefix's `bin` is then put at the head of `PATH` for the whole process, so later `lean`, `lake`
and `git` lookups by name go through it, and so does the terminal panel's environment.

All of this runs before the Lean thread starts, so no trust check can apply.

**Scenario.** Clone a repository whose `lean-toolchain` names a toolchain that is not installed,
then use Open With → IDEiL on the folder. elan starts fetching and installing that toolchain, which
can be a large download on a metered connection. Then the `lean` of that toolchain runs
(`--print-prefix`), and its answer decides the head of `PATH`. All of this happens before the trust
prompt appears. If a `lean-toolchain` can name a toolchain from an origin its author controls (not
verified here), that is code from the untrusted folder running at launch.

**How known.** IDEiL's side: read. elan's on-demand install: documented behaviour, not run (it
would touch `~/.elan` and the network). Circumstantial evidence:
`~/.elan/toolchains/leanprover--lean4---garbage.lock` exists, the lock of an install attempt for a
toolchain called `garbage`.

**Contrast.** The Lean side already does the right thing. `Ideil.Rt.Sysroot.askPrefix` runs
`lean --print-prefix` in `/` with `ELAN_TOOLCHAIN` pinned to IDEiL's own toolchain. Projects get
their toolchain by direct path (`Workspace.toolchainBin?`), never through elan.

**Consequence.** The restricted mode the owner asked for ("nothing of the folder's runs until
trusted") is crossed at the very first step of opening a folder. The proofs package states this
property as "not proved", and here it does not hold.

**Direction.** Do not ask elan in the document's folder. Use IDEiL's own toolchain directory, as
the `else` branch already does, or `ELAN_TOOLCHAIN` pinned, `cwd /`, as `Sysroot` does. Leave the
project's toolchain to the Lean side after trust. Add `c/ideil_gui_cocoa.m` to the list of spawn
sites that the chokepoint documentation and its tests enumerate.

### A2 (P1, TR15): a quit without a prompt loses unsaved buffers whose copy was not written

`Ideil/UI/RunCore.lean:105-107` (`quitAsks`), `Ideil/UI/App/Files.lean:80-96` (`writeCopyLater`:
every error swallowed, texts over `maxTextBytes` skipped), `:185, :193, :198` (`wantedCopies` skips
tabs with a load error, untitled names `goodTabName` refuses, paths `goodAbsPath` refuses),
`Ideil/UI/App/Loop.lean:177-180, 206` (`keepCopies` writes and waits, never checks),
`Ideil/UI/RunBackup.lean:179-182` (`closeRequestQuit`), `Ideil/UI/App.lean:100` (`backupsOn` is
fixed at start).

**What happens.** Whether a quit asks depends only on `backupsOn`. That flag is computed once at
start and means "recovery is not off and a recovery folder exists". The copies are written only
at quit time (`keepCopies`), and nothing checks that each unsaved buffer got one.

**Scenario, ran.** Pty harness, terminal UI test build at `2fb81d45`, engine off, scratch settings
folder.

- **H1.** `<settings>/recover` exists but cannot be written (mode 0500, as after a `sudo` run left
  it root-owned, or on a full disk). Typed into `a.lean`, waited past the copy delay, pressed
  Ctrl-Q. It quit without asking. No copy was written. The next start restored nothing, and the
  typed text was gone.
- **H2.** A file named `notes.lean ` (the name ends in a space, which `goodAbsPath` refuses).
  Same result: no question, no copy, the text lost on Ctrl-Q.

By reading, the same holds for a buffer over 128 MiB, for a write that fails with ENOSPC or EIO,
for an untitled tab whose name holds a control character, and for the window's close button and
macOS's quit request (`closeRequestQuit`).

**Consequence.** Silent data loss. The decision file promises the opposite ("so unsaved text is
never lost without a word").

**Direction.** Have the write task report success per copy, and at quit wait for the chain and
compare. Any unsaved buffer without a current, decodable copy makes the quit ask (Save / Discard /
Cancel), naming those buffers. That is what VS Code does when a backup fails on shutdown. For the
close request, keep the copies that were written and ask about the rest. Also add a test with an
unwritable recovery folder and one with an oversized buffer.

### A3 (P2, TR15): restoring the copy of a file that exists but no longer reads as text

`Ideil/Project/Recovery.lean:258-263`, `Ideil/UI/RunBackup.lean:69-81, 108-113`,
`Ideil/Project/Document.lean:75`, `Ideil/UI/App/Files.lean:185`.

**What happens.** When the copy's file exists but `readFile` fails (no longer valid UTF-8 because
another tool rewrote it, or not readable), `loadFor` reports `disk = none` and
`diskMtime = some m`. Two outcomes follow.

1. **No session tab for the file** (the crash case: started with another file, or no session
   written). `restoreFresh` builds a tab with `existed = false`, no `loadError` and `mtime = none`.
   The notice says "the file changed on disk since (a save asks before overwriting it)". Save then
   writes without asking, because `Document.save` checks the modification time only when
   `existed`, and the "not loaded; not overwriting it" guard is bypassed.
   *Ran* (check R2 in the appendix, through `State.applyBackups` and the tab's own
   `Document.save`): the 42-byte Latin-1 file was replaced by the copy's text, with no question.
2. **The session reopened the tab** (`Document.load` set `loadError`). The copy's text goes into a
   tab that can never be saved. `wantedCopies` skips tabs with a `loadError`, so the next
   `syncRecovery` → `clearRecovery` removes the restored copy as "no longer wanted", and the hot-exit
   quit (A2) then drops the text. *Read*, not run.

**Direction.** Treat "exists but unreadable" as its own case: carry the load error into the
restored tab (`existed = true`, `loadError`, the copy's text kept read-only or as an untitled tab),
never remove a restored copy that the tab cannot save, and test both paths.

### A4 (P2, TR6/TR7): Trust on a prompt that names the repository's top trusts every Lake project below it

`Ideil/Project/Trust.lean:123-136` (`subjectsOf` adds the git top), `:146-149` (`grant`),
`:102-105` (`forWorkspace`), `Ideil/UI/TrustPolicy.lean:216` (`coversOne`: a record covers
everything below), `Ideil/UI/TrustPrompt.lean:57-66` (the prompt's text).

**What happens.** For a folder inside a repository, the prompt names two subjects, the Lake root
and the repository's top (git's subject). **Trust** records both. A record covers everything
below it, and `forWorkspace` checks a Lake root against every record. So the git top's record also
switches the engine and Lake on for every other Lake project under that folder, none of which was
ever put to the user.

**Scenario, ran** (check T1 in the appendix). Layout: `top/.git`, with Lake projects
`top/projA` and `top/projB`. `subjectsOf projA` gave `[projA (lakeRoot), top (gitTop)]`. After
`grant` of both, `forWorkspace top/projB/B.lean` changed from `restricted` to `trusted`.

With a home folder kept in git (`~/.git`, a common dotfiles setup), one **Trust** in any project
records `~`. From then on every repository cloned anywhere under home runs its lakefile and its
`#eval` on open, with no prompt.

**Consequence.** Trust granted for git configuration silently extends to code execution in
unrelated folders. The prompt does not say that a record covers everything below it. TR7's record
notes only that "a folder above the opened one can appear in the prompt".

**Direction.** Keep git's subject separate. Record the repository top as a git-only, exact record
(the `git` effect for that top only), or ask about the git top in its own words. Alternatively
check engine and Lake only against records made for a Lake root or a folder the user opened. Test
the two-project layout.

### A5 (P2, BP4 code, missed by FX5's audit and FX8's re-audit): the Project Stats walk follows links out of the workspace and never ends on a cycle

`Ideil/Project/BlueprintCache.lean:306-320` (`statsInputs`: `stat` follows links, with no seen set
and no depth or file cap). Called from `BlueprintCache.compute` (`:405-406`, and so from `check`
`:607-610`, the freshness check) and `CodeSite.inputsOf` / `check` (`Ideil/Project/CodeSite.lean:111-116,
243`), which the code-site check job runs from `codeSiteKick` on a tick
(`Ideil/UI/RunCodeSite.lean:230-245`, `Ideil/UI/App/Jobs.lean:441-447`).

**Ran** (checks S1 and L1 in the appendix).

- A root holding `out -> ../outside` and `self -> .` gave 63 entries: `out/Secret.lean` (a file
  outside the workspace), then `self/…` repeated until macOS's limit on links in a path. The same
  tree through `walkCapped` gives `[A.lean]`.
- A root with two self links `a -> .` and `b -> .` and no file: `walkCapped` returned in 1 ms, while
  `statsInputs` had not returned after 90 s and was killed. Each level doubles; the depth is bounded
  only by the 32-link limit.

`statsInputs` landed with BP4 (`3ec33103`) an hour after FX5's fix. FX5's audit row for the
blueprint cache ("reads named files, one level of the root, the import closure") no longer
describes it.

**Consequence.** In a trusted Verso-blueprint project (stats page on), or one with a generated code
site, a link cycle makes the freshness check spin a dedicated thread for good, burning a core,
with memory growing when the cycle holds `.lean` files. A link to `/` or `~` makes it read and hash
every `.lean` file it can reach on the machine. `node_modules` is walked in full (only dot names
are skipped).

**Direction.** Use `Tree.walkCapped`, or its `walkEntry` and seen-set rules with a cap, and add
`statsInputs` to the audit table and to `FX5Links`.

### A6 (P2, FX8 default 2, shown worse than recorded): Replace in Files rewrites `.git` through a link inside the workspace

`Ideil/Project/Tree.lean:116-125` (names are skipped before `walkEntry`, but a link into a skipped
folder is followed), `Ideil/Project/Search.lean:156-173`.

**Ran** (check G1 in the appendix). A repository holding `x -> .git`, which git can store and
check out. The scan listed `x/HEAD` and `x/config`. Find in Files for `main` hit them, and Replace
in Files with `other` rewrote `.git/HEAD` to `ref: refs/heads/other` and the `[branch "main"]`
section of `.git/config`.

**Consequence.** A planted link turns an ordinary project-wide replace into damage to the user's
repository: HEAD moves to a branch that does not exist, and config, refs and logs are edited. The
hits do show as `x/…`, but nothing marks them as `.git`. FX8's default 2 records that such links
are followed; it does not record this.

**Direction.** Apply the name rules (`.git`, `.lake`, `node_modules`) to the link's target real
path as well (skip when any component of the real path relative to the root is ignored). At least
never let `replaceOnDisk` write a file whose real path is inside `<root>/.git`.

### A7 (P2, TR9): the product still lets the environment name the programs IDEiL runs

`Ideil/Engine/Supervised.lean:620` and `Ideil/Engine/SharedRuntime.lean:203`
(`IDEIL_WORKER_EXE`: run at every engine start), `Ideil/Project/Viewer.lean:28` (`IDEIL_GUI_BIN`:
the terminal UI's viewer), `Ideil/Project/SiteGenerator.lean:114-117, 143`
(`IDEIL_BLUEPRINT_GENERATOR`), `Ideil/UI/TrustPolicy.lean:190-193` (`IDEIL_TRUST=<file>` honoured
by the product).

**Ran.** `strings` on the sentinel's `ideil-gui-product` and `ideil-product` finds
`IDEIL_WORKER_EXE`, `IDEIL_GUI_BIN`, `IDEIL_BLUEPRINT_GENERATOR` and `IDEIL_TRUST`, while none of the
16 hook names is present (TR9's own claim holds).

**What is wrong.** S-12's threat is a process of the same user that sets the environment of a
later launch "run[s] a program whenever IDEiL opens a link". Through `IDEIL_WORKER_EXE` it runs a
program whenever IDEiL starts an engine, the most common action. The decision's own rule is that
diagnostics "that neither drive the UI nor run a program stay in the product", yet these three run
a program. They are not in its list of variables left for the overseer (`IDEIL_FAULT`,
`IDEIL_WORKER_RSS_FAKE`, `IDEIL_WEB_EXTERNAL`, `IDEIL_WEB_TEST_URL`).

Refusing `IDEIL_TRUST=off` in the product changes nothing either: `IDEIL_TRUST=<file>` naming a
file whose one line is `/` trusts every path (`entry? "/"` gives `""`, which covers all).

**Direction.** Classify these as hooks (honoured in the test build only), or have the product
honour them only when they name a file inside the bundle. Either way, update the decision's list.

### A8 (P3, TR6): the trust store's line format mangles some paths

`Ideil/UI/TrustPolicy.lean:202-213` (`entry?` trims, `parse` splits on `\n`), `:228-233` (`add`
writes the path raw).

**Ran** (the store check in the appendix).

- `parse (add "" "/tmp/evil\n/Users")` gives `#["/tmp/evil", "/Users"]`: a folder whose canonical
  path holds a newline records other folders.
- `parse (add "" "/tmp/proj ")` gives `#["/tmp/proj"]`: a folder name ending in a blank records its
  sibling without the blank, so the prompt keeps coming back for the real folder.
- `add "" "/"` writes an empty line, so no record and the prompt returns, while a hand-written `/`
  line covers every path.

No test checks that `add` followed by `parse` gives back exactly the record. The security impact is
small, since trusting a folder already runs its code, but this is a record of trust that does not
say what the user agreed to.

**Direction.** Refuse to record (or escape) paths with control characters or blanks at either end,
treat `/` the same in `add` and `entry?`, and add a round-trip property test or fuzz target.

### A9 (P3, TR6): git's trust subject is found by lexical parents, while git uses physical ones

`Ideil/Project/Trust.lean:92-100` (`gitSubject` walks `absolutize root` upward, without resolving
links).

**Scenario, read.** Open `~/proj`, a link to `/src/repo/lean-part`, where `/src/repo/.git` exists.
`gitTop?` finds nothing lexically, so the prompt names only the Lake project. Trusting it makes
`forGit ~/proj` resolve to the Lake root's record (trusted), and `git status` then runs in
`~/proj`. Git, walking physical parents, reads `/src/repo/.git/config` (`core.fsmonitor` and the
like), a configuration no prompt named.

**Direction.** Start from `canonical root`, the real path, and walk its parents, as git does.

### A10 (P3, FX5): the recorded race window of the permanent delete is wider than recorded

`Ideil/Rt/IO.lean:326-331`.

FX5 records the window as "between the `lstat` of a directory and its listing". Every operation
below a directory, however, addresses its entry by a full path from the top (`removeAll (p / e)`).
Any directory already checked can therefore be swapped for a link at any moment until its whole
subtree is gone, and later `lstat` and `unlink` calls resolve through the swap. The window is the
duration of the subtree's deletion (seconds for a large `.lake`), not one system call. It still
needs a writer with access inside the tree. *Read.*

**Direction.** The descriptor-based removal (`openat`/`unlinkat` with `O_NOFOLLOW`) that the
decision names, and correct the decision's wording meanwhile.

### A11 (P3, FX8): the terminal UI's window title shows bidirectional and invisible characters unmarked

`Ideil/Term/Ansi.lean:51-54` (`osc2` drops C0 and DEL only), `Ideil/UI/App.lean:65`,
`Ideil/UI/State/Groups.lean:98-100`.

The outer terminal draws IDEiL's title outside IDEiL's cells, but `Screen.safeText`, which FX8
applies to the GUI's native title, is not applied here. A tab name with U+202E reorders in the
terminal's title bar and tab, and C1 controls (U+0080–U+009F) pass through. The second may let a
terminal that honours UTF-8-encoded C1 controls end the OSC early (suspect, not run). *Read.*

**Direction.** `osc2 (Screen.safeText title)`.

### A12 (P3, TR15): every start reads and decodes every copy of every workspace, on the main thread

`Ideil/Project/Recovery.lean:197-211, 245-251`, `Ideil/UI/App.lean:100-104`.

`loadFor` scans the whole recovery folder and decodes each copy in full (up to 128 MiB each)
before it filters by root, in `initialState`, before the first frame. Copies of workspaces never
reopened stay for good, since hot exit keeps them, and are read at every start of every
workspace. *Read.*

**Direction.** Read the header only (bounded by `maxHeaderBytes`) to filter by root, then read the
text of the matching copies. Consider expiring copies of roots that are gone.

### A13 (P3, TR15): the terminal's crash handler truncates the durable copy in place

`c/ideil_term.c:32-38`.

On a fatal signal, or on the fallback after a second quit signal or the 3 s alarm
(`c/ideil_signal.c`), `write_recovery` opens the active tab's copy with `O_TRUNC` and rewrites it
in place, non-durably. For a tab over `recoveryTaskLines` it can write an older text than the
chain's last durable copy. A kill mid-write, such as launchd's SIGKILL after SIGTERM at log-out,
leaves a cut copy, which the next start sets aside as `.bad`. This undoes TR15's guarantee of
"either the old copy or the whole new one". *Read.*

**Direction.** Write to `<copy>.tmp` and `rename` (both async-signal-safe), and skip when the
chain's copy is newer.

## The status files' claims

### Confirmed by running (sentinel `2fb81d45`)

- **TR9:** the 16 hook names and the C hooks' `IDEIL_WATCH_*` and `IDEIL_GUI_LIVE_MARK` are absent
  from `ideil-gui-product`, `ideil-product` and `ideil-engine` (`strings`), and present in the test
  build.
- **TR10:** `ideil-fuzz --seed 7 --count 2000 --no-write`: `FUZZ PASS` (41 targets at this head,
  24 cases replayed, 0 open, selftest ok, extremes ok).
- **TR15:** `IDEIL_TR15_ONLY=1 ideil-gui-test` 61 passed, 0 failed; `tests/pty/test_hot_exit.py`,
  10 tests OK.
- **TR4b:** `test_crash.NoSettingsRecoveryTest`, 6 tests OK.
- **FX5:** `IDEIL_FX5_ONLY=1 ideil-gui-test` 14 passed, 0 failed.
- **FX8:** `IDEIL_FX8_ONLY=1 ideil-gui-test` 23 passed, 0 failed. `walkCapped` ends on a link
  cycle and lists nothing outside through a link.
- **TR6/TR7:** `subjectsOf` names the Lake root and the repository's top, and `grant` records their
  canonical paths.
- **Whole GUI stub suite:** `ideil-gui-test` 4631 passed, 0 failed. It contains TR6's
  `WorkspaceTrust` and TR7's `TrustPrompt` checks.

### Confirmed by reading

- **TR6:** git jobs, `serveSite`, `autoBlueprint`, `codeSite` and `serveCodeSite` are checked in
  `runJob`. The engine is checked at `createEngine`, `openOp`, `onOpen` and `onDocSwitched`, and a
  restricted tab's `poll` sends nothing. `onBuild` and `onBlueprint` check the root. Loose files use
  IDEiL's own `lean` by path. A mistyped `IDEIL_TRUST` fails closed. The product treats `off` as
  unset.
- **TR7:** the prompt starts on **Stay restricted**. **Trust** records exactly the subjects it
  named. `trustGrant` is hidden from the palette and not reachable from `ideil:` links.
- **TR4b:** the per-user temporary folder is never the shared `/tmp` (owner and mode are checked on
  the real path). `privateDir` opens with `O_NOFOLLOW` and checks owner and mode.
- **TR15:** `writeDurable` (0600 `O_NOFOLLOW` temporary file, `F_FULLFSYNC`, rename, folder flush).
  `Backup.decode` refuses the listed inputs, and its size is checked before the read.
- **FX5:** `removeAll` and `remove` decide by `lstat`. The Library uses `removeAll`. `pageHashes`,
  `BlueprintAnchors.pages` and the Ilean walks descend only into real directories.
- **FX8:** Replace in Files checks the real path before the load and again before the write.
  `safeText` is applied at Render's `.text`, the native title and the detached window's title.

### Could not confirm

- **TR9:** `product-check.sh launch` and the bundle builds (they need a GUI launch or a build).
- **Parent runs:** every "fails on the parent" claim (FX5's 9 failures, the TR6/7/8/15 parent runs)
  needs a build of the parent.
- **GUI and acceptance:** the GUI flows (`t1b.sh trust`, `trust-fsmonitor`, `hotexit`,
  `hotexit-quit`, `recover-off`, `recover-nohome`), FX8's goldens at 0 px, and the `accept.sh` rows.
- **Other runs:** TR10's long run; TR15's timing figures; FX8's `bootstrap.sh` rule G and the
  raylib pin message; `qa.sh --quick` outcomes.

## Not covered

- **TR8:** the shell side (`home-isolate.sh` beyond its trust block, `trust-suites-check.py`,
  `accept.sh` rows).
- **TR9:** `bundle-app.sh`, `product-check.sh`, `c/ideil_gui_nohooks.c` and the lakefile's flavour
  split, beyond what the `strings` check shows.
- **TR10:** the harness internals (shrinking, panic capture) and most target oracles; I read the
  project and net samples only.
- **TR7:** the pixel banner (`PxTrust`) and the layout.
- **TR15:** the GUI flows and the VS Code parity scripts.
- **FX8:** items 3–5 (delete dialog wording and Retry, `bootstrap.sh`, the raylib pin) and the
  WebLocation decoder in detail.
- **Proofs:** the proofs package (TR12) itself.

## How the runs were made (to repeat them)

The scratch scripts were removed with the rest of the scratch folders; their substance follows.

**Lean checks.** Run with the toolchain's `lean` against the built copy, the C shims loaded from
the engine library: `LEAN_PATH=<copy>/.lake/build/lib/lean:<copy>/.lake/packages/leantex/.lake/build/lib/lean:<toolchain>/lib/lean`,
then `lean --load-dynlib=<copy>/.lake/build/lib/libideil_engine.dylib check.lean`, with a scratch
`HOME` and `IDEIL_HOME`.

- **T1 (A4).** Fixture `top/.git/`, `top/projA/lakefile.lean`, `top/projB/lakefile.lean`, an empty
  trust file. `Trust.override.set (some (.store (some trustfile)))`; `subjectsOf projA false`;
  `grant` each subject; `forWorkspace top/projB/B.lean` changes from `restricted` to `trusted`.
- **Store (A8).** `TrustStore.parse (TrustStore.add "" "/tmp/evil\n/Users")`, the same with
  `"/tmp/proj "`, `TrustStore.add "" "/"`, `TrustStore.parse "/\n"`.
- **R2 (A3).** A file holding the Latin-1 bytes `caf\xe9 …`, and a `RestoreItem` for it with
  `disk := none`, `diskMtime := some <its mtime>`, `backup.mtime := some (1, 2)`.
  `({} : State).applyBackups #[it] #[]`, find the tab by path, then `d.doc.save d.buf`: it answers
  `.saved` and the file now holds the copy's text.
- **S1 and L1 (A5).** Root with `A.lean`, `out -> ../outside` (holding `Secret.lean`) and
  `self -> .`; a second root with only `a -> .` and `b -> .`. Compare
  `BlueprintCache.statsInputs` with `Tree.walkCapped`. Log to a file, since a killed `lean` loses
  its buffered output.
- **G1 (A6).** `proj/.git/HEAD` = `ref: refs/heads/main`, `proj/.git/config` with
  `[branch "main"]`, `proj/A.lean` mentioning `main`, and `proj/x -> .git`. Run
  `Search.searchFiles root {text := "main"}`, then `Search.replaceOnDisk root hits "other" q`.

**Pty check (A2).** `tests/pty/harness_py.App` on the copy's `ideil`, with
`{"IDEIL_HOME": <scratch>, "IDEIL_RECOVERY": "on", "IDEIL_ENGINE": "off"}`.

- **H1.** `chmod 0500 <scratch>/recover` before the start. Type, wait 4 s, `<Esc><C-q>`; the app
  exits without "Unsaved changes", no copy is written, and the next start shows nothing restored.
- **H2.** The same with a file named `notes.lean ` (the recovery folder writable).

## Scratch

Everything created for this review lived under `/tmp/rev-rv-tr2-*` and was removed at the end;
this file stays.
