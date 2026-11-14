# RV-TR2, reviewer B: Trust 2 (evidence and structure)

Scope: the code of TR6, TR7, TR8, TR9, TR10, TR4b, TR15, FX5 and FX8 as it stands at `4f24d848`.
Reviewer B did not build any of it. Nothing in any checkout was edited, committed or built.

Runs were made with the executables of `/Users/eric/Github/IDEIL-wt-sentinel` at head `2fb81d45`
(an ancestor of `4f24d848`). Every file a confirmed finding rests on is byte-identical between
`2fb81d45` and `4f24d848`, and none changed on main after `4f24d848`.

## Verdict: sound with changes

The security core of the track holds up. By reading every spawn site in the product, each process
that runs the folder's code passes a workspace-trust check (the list is under "Claims confirmed by
reading"). The product binaries hold none of the 16 hook names (checked by running `strings`). The
link rules of the delete and of the workspace walks are what FX5 and FX8 say they are.

The recovery and hot-exit work (TR15) has one P1 and one P2 that lose unsaved text. The delete
dialogs (FX8) miss VS Code's unsaved-changes form, which also loses text. Two fuzz oracles never
run. B1 should be fixed before hot exit ships as the default.

## Findings, most serious first

### B1 (P1, TR15): a quit without the prompt drops every unsaved buffer that got no recovery copy

- **Where:** `Ideil/UI/RunCore.lean:105-118` (`quitAsks` and `quitCommand`).
  `Ideil/UI/App/Files.lean:80-97`: `writeCopyLater` drops a text over 128 MiB and swallows every
  write error. `Ideil/UI/App/Files.lean:193,198`: `wantedCopies` skips a tab whose path fails
  `goodAbsPath`, or an untitled tab whose name fails `goodTabName`. `Ideil/UI/App/Loop.lean:206`:
  the result of `keepCopies` is thrown away.
- **What:** with copies switched on (`backupsOn`, the product default), Ctrl-Q, the menu's Quit,
  the close button and a quit request from macOS all quit at once. Nothing checks that each dirty
  buffer's copy was actually written.
- **Scenario (ran it):** `IDEIL_HOME=<tmp>/home`, with `<tmp>/home/recover` made a regular file
  so that copies cannot be written. Type into `a.lean`, wait 2.5 s, press Ctrl-Q. The app exits
  with no prompt. The file on disk is unchanged, and the typed text is in no file under the scratch
  folder: the edit is gone. The script is `/tmp/rev-rv-tr2-hotexit/check_hotexit.py`
  (`silent_loss`), run on the sentinel's `ideil` under the pty harness.
- **Other triggers, from reading:** a full disk (the write fails with ENOSPC); a recovery folder
  that cannot be written; a buffer over 128 MiB; a file path that ends in a space or holds a
  control character, U+2028 or U+2029, or is longer than 4096 bytes.
- **Consequence:** unsaved work is lost with no message. The decision file promises the opposite
  ("unsaved text is never lost without a word"). VS Code's pinned copy (1.145.3) has the message
  for this case, "The following editors with unsaved changes could not be saved to the backup
  location.", and then asks.
- **Direction:** have `writeCopyLater` report each write's success to the shell. Before a quit
  that keeps copies, compare the dirty buffers with the copies actually written. For any buffer
  without a copy, fall back to the save prompt naming those buffers. Treat a skipped buffer
  (size, path) the same way.

### B2 (P2, TR15): a restored copy whose file cannot be read promises a save prompt, then overwrites without one

- **Where:** `Ideil/Project/Recovery.lean:258-263`: `loadFor` turns a read error into
  `disk = none` while keeping `diskMtime = some m`. `Ideil/UI/RunBackup.lean:80`:
  `restoreFresh` then builds a fresh document with `existed := false` and no `mtime`.
  `Ideil/UI/RunBackup.lean:112-113`: the copy's `mtime` is applied only when `disk` is some.
  `Ideil/UI/RunBackup.lean:54-56`: the notice still says "changed on disk".
  `Ideil/Project/Document.lean:75`: `save` checks the mtime only when `existed` is true.
- **Scenario (ran it):** type into `a.lean` and wait for its copy. SIGKILL the app. Replace
  `a.lean` with bytes that are not UTF-8 (`\xff\xfe newer bytes…`). Start on the folder (the
  harness runs with the session off, so the tab comes from `restoreFresh`).
  - The tab shows the copy's text, and the message says "the file changed on disk since (a save
    asks before overwriting it)".
  - Ctrl-S asks nothing, and the newer bytes are overwritten.
  - The script is `/tmp/rev-rv-tr2-hotexit/check_hotexit.py` (`unreadable_restore`).
- **Consequence:**
  - The newer file is silently replaced, contrary to the notice on screen.
  - The restore also bypasses the guard a normal open applies to such a file ("Cannot open … saving
    is disabled").
  - Undo shows an empty buffer instead of the file.
  - In normal use this happens after a crash, for a tab opened since the last session save, whose
    file was rewritten before the restart.
- **Direction:** when the file exists but cannot be read, restore with a load error (no save), or
  keep `existed := true` with the disk's `mtime` so that the save conflict fires. Add a pty test
  next to `test_file_changed_on_disk`, started on the folder.

### B3 (P2, FX8; the tab closing comes from an earlier package): deleting a file with unsaved changes drops them without a word

- **Where:** `Ideil/UI/RunTreeOps.lean:219-239`: `treeDeleteDialog` has no unsaved-changes form.
  `Ideil/UI/RunTreeOps.lean:340-346`: after the delete, `closeAll` closes each tab under the path
  with `closeTabNow`, dirty or not, and `clearRecovery` then removes those tabs' copies.
- **Scenario (ran it):** make `a.lean` dirty and wait for its copy. Explorer: Delete. The dialog
  reads "Are you sure you want to delete 'a.lean'? / You can restore this file from the Trash."
  Confirm. The tab closes, and the typed text is nowhere: not in the Trash's copy, not in a
  recovery copy. The script is `/tmp/rev-rv-tr2-hotexit/check_delete_dirty.py`. (Its
  "mentions unsaved" line read `True` only because the typed text itself contains the word
  "unsaved"; the dialog lines it printed show no warning.)
- **Consequence:** unsaved edits are lost on an Explorer delete.
  - FX8's claim of "delete dialogs in VS Code's words" misses VS Code's form for this case. The
    pinned copy's `nls.messages.json`, the same table FX8 read, holds "You are deleting {0} with
    unsaved changes. Do you want to continue?", its folder and many-files variants, and "Your
    changes will be lost if you don't save them."
  - The dialog says "You can restore this file from the Trash", but that is not true of the edits.
- **Direction:** when a dirty tab lies under the path, use VS Code's wording and detail, keeping
  Cancel selected. After a confirmed delete, close the dirty tabs only on that yes, or keep them
  open as modified, as VS Code's setting text describes ("editors with unsaved changes will never
  close").

### B4 (P2, TR10 and TR15): two fuzz targets never reach their oracle, so they test only that nothing panics

- **Where:** `LeanTests/Fuzz/Project.lean:164-170` (`recovery-copy`) and `:211-217`
  (`settings-session`). Both check only on `.ok` or `some`, and pass every refused input.
- **Evidence (ran it):** the stage's generator streams, rebuilt with the harness's own
  `startState`, `Gen.tokens` and the targets' token lists
  (`/tmp/rev-rv-tr2-fuzz/CopyRate.lean`, `Reach.lean`):
  - `recovery-copy`: 0 of the stage's 2,000 inputs decode (61 start with the magic line). None of
    200,000 decode either. The stage line `recovery-copy: 2000 inputs, 2 ms` (1 µs an input) fits:
    almost every input is refused at the first line.
  - `settings-session`: 0 of the stage's 2,000 inputs parse.
  - For comparison, the security-relevant Net oracles are exercised: `serve-resolve` reaches its
    oracle on 1,288 of 4,000 inputs (899 of them holding `..` or `%2e`), and `web-jump` on 1,813
    of 2,000.
- **Consequence:**
  - The round trips these targets claim ("a copy it reads writes and reads back the same";
    `Session.ofText (toText s) = some s`) are never checked by fuzzing, and the long run's larger
    counts do not change that.
  - `decode_valid` is proved, so the copy's validity is covered; the round trip is not, beyond one
    `#guard` sample.
- **Direction:** give both targets a structured generator, as `replyGen` and `recipeGen` already
  are: a valid copy or session with random fields, then mutations. Have `runTarget` count the
  inputs that reached the oracle, and fail a target whose oracle was never reached.

### B5 (P3, TR15): the `Backup` docstring states a round trip that does not hold

- **Where:** `Ideil/UI/BackupText.lean:46-47` says "`decode (encode b) = .ok b` for every `b`
  that `valid` accepts". `valid` (`:132-138`) does not bound `time`, `index`, `line`, `col` or
  `mtime`, while `num?` (`:156-157`) refuses more than 20 digits.
- **Evidence (ran it):** `{ kind := .scratch, time := 10 ^ 20 }` is `valid`, and its `decode`
  gives `error: a bad \`time\``.
- **Consequence:** none in practice, since IDEiL's own values are far smaller, but the docstring
  states a wrong contract.
- **Direction:** bound the numbers in `valid` (at most `maxDigits` digits), or narrow the claim.

### B6 (P3, TR9): program-naming variables are still honoured by the product, so S-12's "Fixed" is broader than the code

- **Where:**
  - `Ideil/Engine/SharedRuntime.lean:203` and `Ideil/Engine/Supervised.lean:620`: `IDEIL_WORKER_EXE`,
    the engine worker run for every Lean file of a trusted folder.
  - `Ideil/Project/Viewer.lean:28`: `IDEIL_GUI_BIN`, the viewer program.
  - `Ideil/Project/SiteGenerator.lean:143`: `IDEIL_BLUEPRINT_GENERATOR`.
  - `Ideil/Kernel/Verify.lean:79`: `IDEIL_TOOLCHAIN`, whose `bin/con-leche` runs on each check.
  - `Ideil/Project/Docs.lean:87` and `IdeilGui/Raylib.lean:430`: `IDEIL_DOCS` and `IDEIL_KATEX`,
    whose content is loaded into IDEiL's web view.
  - `docs/research/round7/SECURITY.md:113` marks S-12 "Fixed".
- **Evidence (ran it):** `strings` on the sentinel's `ideil-product` and `ideil-gui-product` shows
  every one of these names, and none of the 16 hook names.
- **Consequence:**
  - The persistence S-12 describes (`launchctl setenv …`) still works through, for example,
    `IDEIL_WORKER_EXE=/path/evil`.
  - TR9's own rule ("diagnostics that neither drive the UI nor run a program stay") puts these
    variables on the hook side, yet the decision does not list them for the overseer.
  - `PATH` (`git`, `lean`) keeps the class open in any case.
- **Direction:** either move the developer overrides into the test build's table, or state in S-12
  and the TR9 decision what stays open (these variables and `PATH`).

### B7 (P3, FX5): the permanent delete's race window is wider than the decision records

- **Where:** `Ideil/Rt/IO.lean:326-330` (`removeAll`), and `docs/decisions/WP7-FX5-links.md`,
  "Residual race".
- **What:** each `lstat`, `listDir`, `unlink` and `rmdir` re-resolves the whole textual path
  `p/a/b/…`. Replacing any directory that was already listed with a link redirects every later
  operation below it into the link's target. That holds at any time during the subtree's removal,
  not only between one directory's `lstat` and its listing.
- **How known:** read; not run.
- **Consequence:** a concurrent writer in the folder being deleted (another local user with write
  access to a shared folder, or another process) can make IDEiL delete files outside it during a
  long removal.
- **Direction:** a descriptor-based removal (`openat` with `O_NOFOLLOW|O_DIRECTORY`, `fdopendir`,
  `unlinkat`), as FX5's own alternative says. Until then, correct the decision text.

### B8 (P3, FX8): the terminal UI's window title still shows bidirectional and invisible characters raw

- **Where:** `Ideil/Term/Ansi.lean:51-53` (`osc2` drops C0 and DEL only). It is called from
  `Ideil/UI/App.lean:65` with `State.title` (`Ideil/UI/State/Groups.lean:98-100`).
- **What:** FX8 put `Screen.safeText` on the GUI title and on every pixel text, but the terminal
  UI's title still sends U+202E, U+200B and the like raw, and passes C1 controls (U+0080–U+009F),
  which `safeChar` turns into U+FFFD everywhere else.
- **How known:** read.
- **Consequence:** a file named with U+202E shows reversed in the terminal emulator's title, unlike
  the editor, the tabs and the GUI title. The title and the cells disagree.
- **Direction:** `Ansi.osc2 (Screen.safeText title)`, plus a unit check next to FX8's title checks.

### B9 (P3, FX8, TR8, TR15): duplicate path helpers

- **Where:**
  - `Ideil/Project/Tree.lean:52` (`insideReal`, new in FX8) is `Ideil/Project/Serve.lean:268`
    (`inside`) on `String`. `Ideil/Core/Path.lean:59` (`isUnder`) and
    `Ideil/Project/BlueprintAnchors.lean:177` (`within`) are near variants.
  - `Ideil/Project/Trust.lean:65` (`canonical`: nearest existing ancestor's real path plus the rest)
    and `Ideil/Project/Recovery.lean:135` (`canonicalOf`: the real path, or the normalised path when
    it does not exist) give different spellings for a file that does not exist yet under a linked
    folder (`/tmp/x/new.lean`).
- **How known:** read.
- **Consequence:** four "inside" checks to keep in step. A not-yet-saved file's copy name differs
  between sessions, harmless today because restore goes by the header.
- **Direction:** one `withSlash`-based "inside" in `Ideil/Core/Path`, and one "canonical spelling
  of a path that may not exist" in `ConfigDir`, used by trust and recovery alike.

### B10 (P3, TR6, TR7, TR9): trust docstrings and defaults that state the pre-TR9 contract

- **Where:**
  - `Ideil/UI/TrustState.lean:109-110`: `TrustView.enabled` says "Trust is on in this process
    (`IDEIL_TRUST` is not `off`)". In the product, `IDEIL_TRUST=off` leaves trust on, since
    `enabled` comes from `Trust.mode`.
  - `Ideil/UI/TrustPolicy.lean:17`: the module docstring says `unchecked` means
    `IDEIL_TRUST=off`, without "test build only".
  - `Ideil/UI/TrustPolicy.lean:188`: `TrustMode.of`'s security parameter `offAllowed` defaults to
    `true`, which fails open.
- **How known:** read.
- **Consequence:** the contracts mislead a reader. A future caller of `TrustMode.of` that forgets
  `offAllowed` honours `off`.
- **Direction:** correct the two docstrings, and default `offAllowed` to `false`. The tests that
  rely on the default would then pass it explicitly.

## What was checked and found sound

- **(1) The trust chokepoint, read at every spawn site.**
  - Git: `runJob`, through `forGit` on the repository top. The Library's git (`.tool`) runs in
    IDEiL's own folder.
  - The engine: `createEngine`, `openOp`, `onOpen` and `onDocSwitched`. The poll short-circuits
    for a tab without an engine, so restart, switch and late check never reach a restricted file.
    The supervised worker, the shared-runtime launcher, the external server, `lake setup-file` and
    `lake env printenv` all run only inside engine creation.
  - Lake builds: `onBuild`. The blueprint, resident `prepare` included: `onBlueprint`.
  - Serving a site, Extract from Code, the code-site generator and serving it: `runJob`, through
    `forWorkspace`. Unknown jobs that run the folder's code fail closed.
  - Not gated, as decided: the Trash, `open` (Markdown links are limited to http(s) and mailto),
    the viewer, the terminal's shell, and `ps`, `pgrep`, `sysctl` and `shasum`.
  - No product module imports Lake. The lakefile is only parsed as text.
  - The classifications have no catch-all.
- **(2) The trust store.**
  - Records are real paths; macOS `realpath(3)` also fixes letter case (checked:
    `/tmp/rev-rv-tr2-case/proj/sub` resolves to `…/Proj/Sub`).
  - The store refuses a sibling that shares a prefix (`coversOne_iff` is proved).
  - A record below the Lake root or the repository top covers neither.
  - A folder that is replaced by a link resolves elsewhere and becomes restricted. A folder moved
    away leaves its record at the old path, which is inherent to path-based trust.
- **(3) Recovery input.**
  - `decode` refuses hostile headers, and `decode_valid` is proved.
  - `scan` refuses links, special files and oversize files.
  - The temporary-folder mode refuses a shared `$TMPDIR` and a planted link.
  - A crafted copy can name any absolute path, and Save then writes it. That needs write access to
    the 0700 recovery folder, so it crosses no boundary by itself.
- **(4) Walks.**
  - Go to File, Find in Files, Replace in Files, `findDecl`, the sorry scan and `filesMentioning`
    all go through `walkCapped`: inside links only, one visit per real folder.
  - The blueprint pages, anchors, ilean walks, `DefaultTarget`, `texFilesIn` and the Library's
    `sizeOf` never descend through a link.
  - Replace in Files re-checks before loading and before writing, and the mtime check in `save`
    narrows the remaining window further.
- **(5) The product build.** The 16 names are absent (checked by running); the roots are as
  described; `mode_product_ne_off` matches `Trust.mode`. Command-line flags open no hook
  (`--viewer` only shows a URL).
- **(6) Pixel text.** All of it goes through `drawOp`'s `safeText`; the measurement uses the same
  `safeChar`; the native menus hold only static titles.
- **(7) Fuzz.** The Net oracles are exercised (B4 has the two that are not).
- **Proofs.**
  - `IdeilProofs.UI.TrustPolicy` and `IdeilProofs.Project.Tree` are about the definitions the
    product calls, and their prose matches the statements.
  - In `walkEntry_follow` and `walkEntry_list`, the `realPath?` call is quantified over existential
    worlds, which is weaker than "the call the walk made", though the proof uses the actual world.
    Worth tightening, not a defect.

## Claims of the status files

**Confirmed by running** (sentinel `2fb81d45`, scratch `HOME`):

- TR9: no hook name in `ideil-product`, `ideil-gui-product` or `ideil-engine` (`strings`).
- TR10: the stage equivalent, `ideil-fuzz --seed 7 --count 2000 --no-write --found /tmp/…`, gives
  `FUZZ PASS: 24 cases replayed, 0 open, selftest ok, extremes ok, 41 targets, 81500 inputs`.
- TR15: `IDEIL_TR15_ONLY=1 ideil-gui-test` gives 61 passed, 0 failed. A quit with copies kept
  exits without a prompt. The "changed on disk" notice is shown.
- FX5: `IDEIL_FX5_ONLY=1` gives 14 passed, 0 failed.
- FX8: `IDEIL_FX8_ONLY=1` gives 23 passed, 0 failed.
- The whole stub suite (`ideil-gui-test`) gives 4,631 passed, 0 failed. It includes WorkspaceTrust,
  TrustPrompt, ProductBuild, HotExit, FX5Links and FX8.

**Confirmed by reading:**

- TR6: the chokepoints and the fail-closed default; refused jobs answer at once (the test drives
  the real `runJob` and bridge).
- TR7: decision 68 is in the model and proved; the prompt records exactly the subjects it names;
  Enter and Esc never trust.
- TR8: trust is on by default; new-file canonicalisation under linked folders (QA10-TR801) is
  tested.
- TR4b: the temporary-folder rules in `c/ideil_errlog.c`.
- FX5: removal by `lstat`; the walks by `isRealDir`; the Trash fallback asks, with Cancel selected.
- FX8: links inside the workspace only; Replace in Files' two checks; `safeText` at the draw op;
  the restated walk proofs.

**Not confirmed:**

- Everything that needs a GUI run: `t1b.sh trust`, `trust-fsmonitor`, `hotexit`, `hotexit-quit`,
  `recover-off` and `recover-nohome`, and `product-check.sh launch`.
- `product-check.sh static` itself (`strings` was run directly instead).
- TR15's timing numbers (durable write 20–30 ms; the large-file bench). Not re-measured: no timing
  lock was taken, and the stub run's own printout (8 ms / 12 ms) was at another load.
- The full pty suites `test_hot_exit.py` and `test_crash.py` (only the scratch checks above were
  run).
- The terminal scenarios FX5 and FX8 name.
- TR10's long-run figures.
- FX8's bootstrap and raylib-pin items.

## Not covered

- TR8's shell scripts and `trust-suites-check.py`, beyond the decision.
- TR9's `bundle-app.sh`, `product-check.sh`, `identity.sh` and the `accept.sh` rows.
- TR10's Text, Term, Streams, Regex, Wheel and Extreme targets, beyond spot checks, and
  `fuzz-long.sh`.
- TR15's GUI probe, parity scripts and the C signal handler.
- FX8 items 4 and 5, and the `WebPolicy` change beyond the decision.
- TR7's pixel layout of the banner, beyond the shared hit rule.

## Incident during this review

The first scratch evaluation (`lake env lean`) ran with a scratch `HOME` and no `ELAN_HOME`. elan
then downloaded and installed the Lean 4.35.0 toolchain into `/tmp/rev-rv-tr2-home/.elan` (2.8 GB
unpacked; the download size was not recorded). That is a large download made without the brief's
permission, on a possibly metered connection. It was removed at once. Later runs called the
installed toolchain's `lake` by its full path. Nothing outside `/tmp` was touched.

## Third parties

None found.
