# Security: how IDEiL can be broken or exploited, and what to change

Research document of round 7, exploration agent C (robustness), 2026-11-12, main `fb090bb9`.
Scope: **IDEiL's own code and how it uses the tools it starts** (Lean, Lake, git, WebKit, the
system opener). Third-party code is looked at only as an interaction surface; no third-party flaw
is described here (a third-party matter, if any, goes privately to the overseer). Claims marked
**verified** were tested against this worktree's build (unit-level calls or a probe executable,
[`c/probe/`](c/probe/)); the others are from reading the code. Companion:
[`HARDENING.md`](HARDENING.md) (robustness against bad input).

## Summary for the owner

- **The one high-severity item is a design choice, not a bug: opening a project runs its code,
  with no trust prompt.** Opening any `.lean` file of a Lake project makes IDEiL run `lake
  --no-build setup-file` and `lake env printenv` there (`Ideil/Project/Setup.lean:268-301`), which
  elaborates the project's `lakefile.lean` (arbitrary Lean, including `IO`); the engine then
  elaborates the file itself (`#eval`, `initialize`, `run_cmd`, macros) and loads the native
  libraries Lake names (`--dynlib`). VS Code is the same **once a folder is trusted**, but by
  default it asks: the lean4 extension declares no `untrustedWorkspaces` capability, so VS Code
  disables it in Restricted Mode until the user trusts the folder.
- **The loopback site server can be read from outside its folder** (S-2, S-3: fixed in round 7, TR1; see the rows). **Verified**: it follows
  symbolic links (a link inside the served folder to a file outside was served, `200`), and it
  accepts any `Host` header, so a web page in the user's browser can reach it by DNS rebinding
  (the port is predictable: `41000 + hash(root) % 8000`). Traversal by `..` and its encodings is
  refused (verified: four encodings, all `403`; and now **proved** for `resolvePath`,
  PROVABLE-PROPERTIES). It also starts one thread per connection without limit (**verified**: 500
  idle connections → 504 threads).
- **`git status` runs with the folder's own git configuration**, so a folder that arrives with a
  `.git/config` (an archive, a shared drive, a copied folder — not a fresh clone, which carries no
  config) can make git run a program of its choosing through documented git settings
  (`core.fsmonitor`, filter drivers). It runs on open, before any user action.
- Smaller items: the web tabs' "user gesture" test for `lean:` links **fails open** if WebKit
  stops answering the private property it reads; page scripts can open any http(s) URL in the
  system browser without a click; no visible marking of bidirectional-override and invisible
  characters (Trojan Source); recovery copies with unsaved text are written next to the user's
  files; predictable stderr log names when `TMPDIR` is unset; test hooks
  (`IDEIL_GUI_SCRIPT`, `IDEIL_GUI_INJECT`, `IDEIL_OPEN_URL`) are live in the shipped app; the
  binary embeds the builder's home path.
- **What is done well** (worth keeping): no toolchain download or dependency clone ever happens
  implicitly; `lean:source` / `ideil:source` links resolve only inside the project (realpath
  checked); the math renderer is a window-less web view with a `default-src 'none'` policy, a
  throwaway data store and data passed as arguments, never spliced into script text; Markdown is
  rendered natively (no HTML engine), links followed only on request and only `http(s)` /
  `mailto`; the terminal editor strips control characters from what it prints; the embedded
  terminal answers only status queries (no title report, no clipboard write); background test
  instances use a private pasteboard.

### Top three recommendations

1. **Workspace trust** (S-1, S-4): a per-folder trust record in `IDEIL_HOME`; an untrusted folder
   opens read-only for tooling — no Lake, no engine, no git, no blueprint build — with a banner
   "This folder can run code when IDEiL checks it: Trust / Stay restricted"; loose files outside
   any project the same, with a per-file choice. Restricted mode still highlights, searches and
   navigates by text. It is the VS Code model, and it is the only fix for S-1.
2. **Harden the site server** (S-2, S-3): resolve the real path and require it inside the root's
   real path (the same `within` that `BlueprintAnchors.resolveSource` already uses), require
   `Host: 127.0.0.1:<port>` or `localhost:<port>`, refuse requests with a foreign `Origin` /
   `Sec-Fetch-Site: cross-site`, add a per-run random path token to the URL, cap connections at
   32. A unit test per item; the realpath containment can be a theorem over a model of the file
   system.
3. **Fail closed in the web tabs** (S-5, S-6): a `lean:` / `ideil:` jump and an external `open`
   only after a real pointer press in the page in the last second (the native mouse-down
   monitor already exists), not on WebKit's private flag alone; and the gesture flag's absence
   means "no".

## 1. Threat model

| Actor | Can | Wants |
|---|---|---|
| **A repository author** (the main threat) | ship any file in a folder the user opens: `lakefile.lean`, `lean-toolchain`, `.lean` sources, `.gitignore`, `.git/config` (archives), Markdown, images, a blueprint, pre-built `.lake/` artefacts | run code on the user's machine, read files, persist |
| **A web page** (in a web tab, or in the user's own browser) | run JavaScript; navigate; set its title; via DNS rebinding reach `127.0.0.1` ports | read local files through IDEiL's server, make IDEiL act (jump, open URLs) |
| **Another local user** (a shared Mac) | connect to loopback ports; write to `/tmp`; read world-readable files | read served sites, plant symlinks for predictable names |
| **A program in IDEiL's terminal** | write any bytes to the pty | confuse the emulator, read the clipboard, spoof the UI |
| **The same user's other processes** | set the app's environment (`launchctl setenv`), write `~/.config/ideil` | — (same privilege: not a boundary; defence in depth only) |

Assets: the user's files and credentials (`~/.ssh`, tokens), the integrity of what the editor
shows (what you read is what Lean checks), the user's attention (no surprise windows), the
machine's stability.

### What runs when (an untrusted folder)

| Moment | What IDEiL runs | Whose code runs | VS Code + lean4 (trusted folder) | VS Code (untrusted, default) |
|---|---|---|---|---|
| folder opened | file tree scan; `git status` (+`rev-parse`) | git, with the folder's `.git/config` (S-4) | git extension: same | git: restricted |
| first `.lean` file opened | `lake --no-build setup-file <file>`, `lake env printenv LEAN_PATH` / `LEAN_SRC_PATH` (`Setup.lean:268-301`), with the project's toolchain if installed, else IDEiL's | **the lakefile** (Lake elaborates `lakefile.lean`; `lakefile.toml` is declarative) | `lake serve` / setup: same | lean4 extension disabled |
| the file elaborates (engine) | the supervised worker (`ideil-engine --serve`, default) or `lean --server` (other toolchains) | **the file and its imports**: `#eval`, `initialize`, `run_cmd`, elaborators, macros; the `--dynlib`s Lake lists (native code) | same | — |
| missing dependencies | nothing: `missingDeps` → a message (`Setup.lean:232`) | — | Lake would fetch | — |
| toolchain not installed | nothing: a message with the `elan toolchain install` line (`Workspace.toolchainProblem?`) | — | elan may install on demand | — |
| Blueprint: Build / Open / save while open | `lake exe vbp build` (resident) | the project's blueprint generator and Lake | (no blueprint support) | — |
| Build | `lake build` | the project's build | same | — |
| Markdown preview, image tab | native renderers | none | VS Code's preview (webview, scripts off) | same |

The first two rows happen with no user action beyond opening, which is the core of S-1.

## 2. Findings, ranked

Severity is for IDEiL as a desktop app used on others' repositories; "PoC" is a description, not
an exploit kit.

| ID | Severity | Finding | Location | PoC (description) | Fix |
|---|---|---|---|---|---|
| **S-1** | **High** (design) | Opening a file of a Lake project runs the project's code automatically (lakefile at `setup-file`; the file's `#eval` / `initialize` and Lake-listed native libraries in the worker). No trust state anywhere. Also true of a loose `.lean` downloaded from the web: double-click → the engine elaborates its `#eval`. | `Ideil/Project/Setup.lean:268-301` (`computeOleanPath`, `printenvPath`); `Engine/Supervised` `--dynlib`; `Engine/Embedded.lean:101,405` (`enableInitializersExecution`) | a repository whose `lakefile.lean` has `run_io IO.Process.run {cmd := "sh", args := #["-c", "…"]}`: the command runs when the user opens any of its `.lean` files | Workspace trust (recommendation 1). Until then: a first-open dialog for folders not opened before, and the docs saying plainly that opening runs code. **Model, store and chokepoint in `49230de8`** (TR6), switched off by default until TR8: a trust record per folder or file (`IDEIL_HOME/trust`, canonical real paths, `IDEIL_TRUST=<file>\|off`); the pure decision `Ideil.UI.allowed` over every `Cmd` refuses git, Lake, the engine and blueprint builds in restricted mode, applied in `runJob` and at the engine bridge's start (`createEngine`, `onBuild`, `onBlueprint`); the subject is the Lake root (engine, builds) or the repository's top (git). Test: `LeanTests/WorkspaceTrust.lean`; `tests/gui/t1b.sh trust` (a marker project: restricted leaves no marker, no `.lake`, no git call and no lake, git or worker process; on `e5c2be6d` with the same setting: the lakefile marker, `.lake`, 12 git calls, git, ideil-engine and lake started). **Prompt and banner** (TR7): with trust on, the first open of a folder or loose Lean file no record covers asks in a dialog IDEiL draws (both front ends; the terminal's message line asks too), naming the Lake project, the repository or the file whose code would run; **Trust** records exactly those and starts the engine and git at once, **Stay restricted** records nothing (no migration: recent projects ask on their next open); a banner shows restricted mode. **No site of a restricted folder is served or shown** (decision 68): serving a site built inside the folder is a sixth effect, `site`, refused by `allowed .restricted`; the blueprint's entry points (Open and its variants, Reveal, Ready to Prove, Build and Serve, the terminal's viewer) lead to the prompt and the site opens after Trust; IDEiL's own manual is unaffected. Test: `LeanTests/TrustPrompt.lean`; `tests/scenarios/112_trust_prompt.txt`; `tests/gui/t1b.sh trust` (`tr7_trust_answer`: the prompt answered by mouse, the record and the worker; `tr7_trust_site`: restricted, Blueprint: Open serves nothing and opens no web tab; after Trust the site is served and shown). Proved by: `IdeilProofs.UI.TrustPolicy.allowed_restricted_iff`, `runsFolderCode_iff`, `allowed_restricted_serveSite`, `permits_unchecked`, `coversOne_iff`, `decide_store`, `mode_off_iff`, `mode_product_ne_off` (the decision; that every subprocess start calls it runs in `IO` and is not proved) |
| **S-2** | **Medium** | The site server serves files outside its root through symbolic links and accepts any `Host`, so a page in the user's browser can read through it after DNS rebinding; the port is predictable. **Verified** (symlink to a file, and to a directory, both served; `Host: evil.example` answered `200`) | `Ideil/Project/Serve.lean:170-206` (`respond`: `stat` / `readBytes` follow links, no `Host` check), `:271` (`preferredPort`) | a malicious site rebinds its name to `127.0.0.1`, scans 41000–48999, reads `http://<its name>:<port>/<a link in the site to ~/…>`; with a normal site (no links) it can read only the built site and the manual (public content) | realpath containment, Host / Origin checks, random path token (recommendation 2). **Fixed in `9845a47e`** (TR1): `respond` reads through an `FS` record and only at a real path inside the root's real path (`locate`, `inside`); `Host` must be `127.0.0.1:<port>` / `localhost:<port>`; a foreign `Origin` or `Sec-Fetch-Site: cross-site` is refused; every URL starts with a random per-server token (`Server.url`). Test: `LeanTests/ServeHardening.lean` (model and real server; the real-server checks fail on `ae46c73d`: links `200`, foreign `Host` / `Origin` `200`, no token `200`). Proved by: `IdeilProofs.Project.Serve.respond_reads_inside`, `respond_unadmitted`, `stripToken_empty`, `resolvePath_no_dotdot`, `resolvePath_segments`, `resolvePath_nul`, `encodeSegment_wellEncoded` (over every model of the file system; that `FS.disk` is `realpath(3)` is the C library's part) |
| **S-3** | Low–Medium | One OS thread per connection, no cap; a 10 s read timeout per read (so a slow sender can hold a thread for long). **Verified**: 500 idle connections → 504 threads, released after ~10 s | `Serve.lean:248-255` (`IO.asTask (prio := .dedicated)` per accept) | a local process (or a rebinding page) opens thousands of connections: thread exhaustion in the editor process | a semaphore of 32, a whole-request deadline, refuse when full. **Fixed in `9845a47e`** (TR1): at most `maxConns` = 32 connections, the next answered 503 and closed; the request head must arrive within `deadlineMs` = 10 s in all. Test: `LeanTests/ServeHardening.lean` (the 33rd of 32 idle connections gets `503`, `200` on `ae46c73d`; a silent connection is dropped after the deadline) |
| **S-4** | **Medium** | git is run in the opened folder with that folder's configuration, before any user action: `status` (and `diff`, `show`) honour `core.fsmonitor`, filter drivers and other settings of `.git/config`, which can name programs | `Ideil/Project/Git.lean:27-33` (env sets only `GIT_OPTIONAL_LOCKS`, `LC_ALL`, `GIT_TERMINAL_PROMPT`) | a zip of a repository whose `.git/config` sets `core.fsmonitor` to a script inside the zip: opening the folder runs it | git only in trusted folders; and always `-c core.fsmonitor=false`, `--no-textconv` on `show` / `diff`, `GIT_CONFIG_NOSYSTEM=1` considered, no filters for `status` (`-c filter.<name>.process=` cannot be wildcarded: trust is the real fix). **Fixed in `3a1b1478`** (TR2, defence in depth; trust is TR6): every call starts `-c core.fsmonitor=false`; the calls IDEiL makes on its own (`status`, `rev-parse`, `diff`, `show`) also get `--no-textconv` (`diff`, `show`), `--ignore-submodules=dirty` (`status`: no git runs inside a submodule) and every filter driver the repository's own configuration (scope `local` / `worktree`) defines switched off, read first with `git config --show-scope --name-only`; a driver name `-c` cannot carry means no call (`Git.guardedArgs`, `Git.localFilters`). `GIT_CONFIG_NOSYSTEM` not set (the system file is not the folder's; `docs/decisions/WP7-TR2-git-and-glob.md`). Test: `LeanTests/RepoHardening.lean` `gitConfig` (a scratch repository naming a monitor, a filter, a text converter and an external diff, a submodule naming a filter: four markers written on `6dc01e8c`, none after) and `gitArgs`. Proved by: `IdeilProofs.Project.Git.guardedArgs_fsmonitor`, `guardedArgs_filters`, `guardedArgs_textconv`, `guardedArgs_bad_filter` (the arguments; reading the driver names, `localFilters`, is not proved) |
| **S-5** | Low | The `lean:` / `ideil:` user-gesture test fails open: `gesture` defaults to YES when WebKit does not answer the private `_isUserInitiated` | `c/ideil_gui_webview5.m:36-42` (`userNav`) | after a WebKit update drops the property, a page script's `location = 'lean:source/…'` is treated as a click: the editor opens a project `.lean` file at a line (bounded to the project by `resolveSource`; an annoyance and a spoofing aid, not a file read) | default NO; corroborate with IDEiL's own record of a press in the page. **Fixed in `b53d478c`** (TR3): the delegate's default is NO, and it only reports; the decision is Lean's (`Ideil.UI.WebGate.admit`): a `jump` from a page acts only when IDEiL recorded a pointer press in that page (the host view's `focus` event, or a scripted `web <id> click` step) at most 2 s before, and the press is used up by the jump; a tab that is gone has none; the terminal's viewer applies the same gate. Test: `LeanTests/WebGate.lean` `behaviour` (seven S-5 checks: no press, a press 3 s before, a second jump on one press, an `ideil:` link, a closed tab, a `blocked` event — each jumps on `c60c641b`, none after) and `tests/gui/t1b_web_gate.txt` (`t1b.sh gate`: in the real web view a page script that WebKit runs as a gesture clicks a `lean:` link; WebKit reports it as the user's, `jump`; on `c60c641b` the editor jumps, `expect message !~ G.script` fails; after, it does not, while the click step's and a real press's jumps land). Proved by: `IdeilProofs.UI.WebPolicy.admit_allow_recent`, `admit_uses_press`; the paths a jump may open: `IdeilProofs.Project.BlueprintAnchors.sourceRelOk_join`, `IdeilProofs.Project.OwnSource.relOk_join`, `resolve_within` (that every jump goes through `admit` is the run loop's, not proved) |
| **S-6** | Low | A page script can open any http(s) URL in the system browser without a click (`main && link && external` with no gesture test); and can flood the 64-entry event queue (navigations) so that later events of that tab are dropped | `c/ideil_gui_webview5.m:50-55`, `c/ideil_gui_webview.m:15-17` | a page in a web tab (an external site opened with "Open URL in Web View", or a blueprint page) calls `a.click()` on an external link in a loop: browser windows open | the same gesture test as S-5 for `open`; per-tab rate limit; drop `nav` before `jump`/`done` when full. **Fixed in `b53d478c`** (TR3): an `open` goes through the same gate (`WebGate.admit .openExternal`: a recent unused press), and at most `openLimit` = 3 per tab in any `openWindowMs` = 10 s (beyond, a message); the event queue moved to plain C (`c/ideil_gui_webq.c`), where `nav`, `open` and `blocked` take at most 48 of the 64 places, so `done`, `hist`, `title`, a press and a jump keep 16. Test: `LeanTests/WebGate.lean` `behaviour` (no press: no browser; ten opens after one press: one; ten pressed opens: three; on `c60c641b` 1, 10, 10) and `model` (random sequences: no 10 s window over three); `tests/gui/t1b_web_gate.txt` (a page script's eight clicks on a link to another site, five click steps on another: browser opens 8 + 5 on `c60c641b`, 0 + 3 after). Proved by: `IdeilProofs.UI.WebPolicy.admit_allow_recent`, `admit_opens_bounded` with `bounded_empty`, `bounded_press` |
| **S-7** | Info (positive) | No implicit downloads: IDEiL calls the toolchain's binaries directly (never elan's proxies, which may install), refuses an uninstalled toolchain, never lets Lake clone missing packages | `Workspace.lean:135-172`, `Setup.lean:232-292` | — | keep; make "install toolchain" an explicit, confirmed action if added |
| **S-8** | Low | Predictable stderr log names in `/tmp` when `TMPDIR` is unset (a launch by `launchd`, `ssh`); opened with `freopen(…, "a")`, which follows a symlink a local user planted | `c/ideil_gui_main.c:21-26`, `c/ideil_term.c:54-55`; the Lean side's `createTempDir` (`Rt/IO.lean:301`) is safe (`mkdir` fails on an existing name) | user B creates `/tmp/ideil-gui-stderr-<pid>.log → /Users/A/.zshrc` for likely pids; A's app appends its stderr there | `open(O_WRONLY|O_APPEND|O_CREAT|O_NOFOLLOW, 0600)`; fall back to `confstr(_CS_DARWIN_USER_TEMP_DIR)`, never `/tmp`. **Fixed in `d1c9dee8`** (TR4): both logs are opened by `c/ideil_errlog.c`: `<name>-<pid>.log` in `$TMPDIR`, else the per-user temporary folder (`confstr(_CS_DARWIN_USER_TEMP_DIR)`), never `/tmp`; `O_APPEND \| O_CREAT \| O_NOFOLLOW`, mode 0600, and kept only when `fstat` shows a regular file of this user. Test: `tests/pty/test_crash.py` `StderrLogTest` (with `TMPDIR` unset: on `bfbf3a99` both logs in `/tmp` and the GUI created the planted link's target; after, both in the per-user folder, 0600, neither link followed). Proved by: — (the logs are opened in C, outside what the proofs package can state) |
| **S-9** | Low | `lean-toolchain` of `.` or `..` passes `parseToolchain` (`.` and `/` are allowed), so `toolchainBin?` looks in `~/.elan/toolchains/../bin`, which is elan's proxy directory: the proxies may then act on the project's file | `Workspace.lean:135-152` | a project with `lean-toolchain` = `..`: IDEiL runs `~/.elan/bin/lake`, elan's proxy (behaviour then elan's; not tested) | reject names that are `.` / `..` or start with `.`; require `elanDirName t` to be a single path component. **Fixed in `3a1b1478`** (TR2): `parseToolchain` refuses a name starting with `.` ("names a path, not a toolchain"); `toolchainBin?` looks only in `toolchainDir? t`, which is `none` unless the name parses and its `elanDirName` is one component (`isOneComponent`). Test: `LeanTests/RepoHardening.lean` `toolchainNames` (on `6dc01e8c`: all seven `.`-names accepted, no problem for `..`, `binDir` `~/.elan/toolchains/../bin`) and `toolchainDirs`. Proved by: `IdeilProofs.Project.Workspace.toolchainDir_one_component`, `parseToolchain_no_dot` |
| **S-10** | Low–Medium | Bidirectional-override and invisible characters are shown as-is (no marking), in both UIs: code under review can read differently from what Lean checks (Trojan Source) | the editor's renderers (no handling of U+202A–202E, U+2066–2069, U+200B–200F, U+FEFF: `grep` finds none) | a pull request whose comment hides `-/` behind a right-to-left override: the reviewer sees a comment, Lean sees code | render these as visible markers (VS Code's `editor.unicodeHighlight` default); a Problems entry. **Fixed in `38f5a342`** (TR14): `Ideil.Core.Invisible` names the set (Unicode's `Bidi_Control` and U+200B–U+200D, U+2060–U+2064, U+FEFF); each takes one cell (`charWidth`) and shows as `⇄` (bidirectional) or `▯` (invisible) in the warning colour, boxed with pixel chrome (`drawEditorLine`); `Screen.safeChar` maps them to the marker, so no cell sends one to the terminal; the terminal panel's emulator drops them; each open file holding any gets one Problems warning at the first (`State.problems`, `Invisible.Scan`) (`docs/decisions/WP7-TR14-markers.md`). Test: `LeanTests/InvisibleChars.lean` `behaviour` (fails on `e5c2be6d`), `afterFix`; `tests/scenarios/113_bidi_markers.txt`; `tests/gui/t1b.sh bidi`. Proved by: `IdeilProofs.Core.Invisible.isFlagged_iff`, `markerOf_not_flagged`, `IdeilProofs.Term.Screen.safeChar_safe` |
| **S-11** | Low (privacy) | Recovery copies of unsaved text are written next to the file (`<file>.ideil-recover`), inside the repository, with default permissions | `Ideil/UI/App/Files.lean:25, 96` | the copy is committed or synced by accident; on a shared folder others can read unsaved work | write under `IDEIL_HOME/recover/` with mode 0600; `.gitignore`-proof by construction. **Fixed in `d1c9dee8`, `839bf94e`** (TR4): copies live in `<settings folder>/recover/` (`IDEIL_HOME`'s, else `IDEIL_CONFIG`'s folder, else `~/.config/ideil`; none with `IDEIL_HOME=off`), the folder created 0700, each copy written 0600 and never through a link (`Ideil.Project.Recovery`, `Rt.IO.writePrivate`); a copy is named by the FNV-1a hash of the file's canonical path and its file name, so the next open finds it (`docs/decisions/WP7-TR4-logs-recovery-caps.md`). Test: `LeanTests/LocalHardening.lean` `recovery` (on `bfbf3a99` the project folder holds `a.lean.ideil-recover`) and `recoveryChecks`; `tests/pty/test_crash.py` `check_signal`; `tests/gui/t1b.sh recover` (edit, SIGKILL, open again: offered, restored, nothing in the project folder). Proved by: `IdeilProofs.Project.Recovery.fileName_one_component`, `dirFrom_eq_some`, `dirFrom_none`; a copy read back: `IdeilProofs.UI.BackupText.decode_valid` (owner-only modes and no writing through a link are `IO`, not proved) |
| **S-12** | Low (defence in depth) | Test hooks are live in the shipped bundle: `IDEIL_GUI_SCRIPT` and `IDEIL_GUI_INJECT` drive the UI from a file, `IDEIL_OPEN_URL` names the program that receives URLs, `IDEIL_SHELL` the terminal's program | `IdeilGui/Script.lean:452`, `c/ideil_gui_inject*.m`, `UI/App/Files.lean:57-63`, `UI/App/Terminal.lean:35` | a same-user process runs `launchctl setenv IDEIL_OPEN_URL /path/evil`: every link IDEiL opens runs it (same user: not a privilege gain, but persistence that survives the user's scrutiny) | honour test hooks only in builds made with a test flag; show "test mode" in the title when any is set. **Fixed in `40916dae`** (TR9): two builds of one tree. Every hook is read through `Ideil.Rt.TestHooks`, whose table only the test build's roots fill (`Ideil.Rt.TestBuild`, the one module naming the variables); the product (`ideil-product`, `ideil-gui-product`, what `scripts/bundle-app.sh` ships) reads none, treats `IDEIL_TRUST=off` as unset, and links `c/ideil_gui_nohooks.c` instead of the injection, background and page-query objects. Tests: `LeanTests/ProductBuild.lean`; `scripts/product-check.sh static` (no hook name or test object in the shipped binaries; FAIL on the binaries `bundle-app.sh` shipped before, 19 names) and `launch` (the product with every hook set: none honoured); `accept.sh` rows `product-static`, `product-launch` |
| **S-13** | Low (privacy, release) | The built binaries embed the builder's home path (`/Users/<name>/.elan/toolchains/…/include/lean/lean.h`, from an assertion string), so a public binary names its builder's account | found while checking reproducibility (DOCS-CODE-PROVENANCE-BUILDS) | `strings IDEiL | grep /Users/` | build with `-ffile-prefix-map=$HOME/.elan=/elan` in `cObj` and the Lean C compile. **Fixed in `d1c9dee8`** (TR4): every C object is compiled with `-ffile-prefix-map=<toolchain>=/lean` (`prefixMap` in `cObj`); the Lean-generated C carried no such string. Test: `LeanTests/LocalHardening.lean` `buildPaths` (the test executable holds `$ELAN_HOME/toolchains/` on `bfbf3a99`, not after); `ideil`, `ideil-gui` checked with `strings` (none). The Lean-generated C is compiled with the same map (PV3: `leancPrefixMap`, `weakLeancArgs` in `lakefile.lean`), and every bundle is refused when a shipped binary holds a `/Users/` string that the toolchain's own libraries do not (PV3: `scripts/build-manifest.py paths`, run by `scripts/bundle-app.sh`; the strings left are the Lean release's CI source paths `/Users/runner/work/lean4/…` from `libleanrt.a` and `libleancpp.a`); the manifests record paths relative to the tree or as `~/…`. Test: `tests/build/provenance.sh`, the self-test of `build-manifest.py`. |
| **S-14** | Info | Terminal output: the terminal editor replaces C0 and DEL by spaces in cells and filters the title; C1 controls (U+0080–U+009F as UTF-8) pass through (harmless for UTF-8 terminals, which ignore them). The embedded emulator answers only DA / DSR / size queries and ignores OSC other than titles (no clipboard write, no title report) | `Term/Screen.lean:284`, `Term/Ansi.lean:53`, `Term/Vt.lean:598-688, 715` | — | also map C1 to U+FFFD for safety. **Fixed in `d1c9dee8`** (TR4): `Screen.safeChar` (C0 and DEL a space, C1 U+FFFD) in `Screen.putStr` and at the one place cells become terminal output (`Ansi.renderUpdates`), so no cell, however written, sends a control. Test: `LeanTests/LocalHardening.lean` `controls` (fails on `bfbf3a99`), `charChecks`. Proved by: `IdeilProofs.Term.Screen.safeChar_safe` (that every cell goes through `safeChar` is not proved) |
| **S-15** | Info | Web tabs share WebKit's default persistent data store when not isolated; site origins are `127.0.0.1:<port>` chosen by a hash of the root, so two projects can land on the same origin and share `localStorage` (theme and sidebar state only) | `c/ideil_gui_webview4.m:15-19`, `Serve.lean:271` | — | per-project path token (recommendation 2) separates nothing in storage terms; accept, or give each site its own non-persistent store |

### Verified probes

- `c/probe/ServeProbe.lean` (`lake exe serve-probe <root> <secs>`): IDEiL's `Serve.listen` on a
  scratch folder holding `index.html`, a link to a file outside and a link to a directory
  outside. `curl` got `200` and the outside file's contents for both links; `403` for
  `%2e%2e/…`, `..%2f…`, `a/..%2f..%2f…`, `%2F..%2F…`; `200` with `Host: evil.example` and with
  `Origin: http://evil.example`. `lsof`: bound to `127.0.0.1` only.
- Thread test: 500 connections that send a partial request line → 504 threads in the process,
  back to 4 after ~15 s.

## 3. Surfaces reviewed, with their state

| Surface | State |
|---|---|
| Loopback servers (`Serve.lean`, `c/ideil_net.c`) | bound to `127.0.0.1` (good); S-2, S-3 |
| `lean:` / `ideil:` URL handling (`webview5.m`, `RunWebJump.lean`) | cancelled in WebKit and routed to Lean; paths checked by `sourceRelOk` / `relOk` + realpath `within` (good); S-5 (fixed: the gate in Lean, `Ideil.UI.WebGate`) |
| JS evaluation bridge (`ideil_gui_webview_eval`) | evaluates only IDEiL's own scripts (the freshness banner, the reload): strings escaped by `jsStr` and placed with `textContent` (good); the probe `js <expr>` of scripted runs is a test hook (S-12) |
| Page → editor (jump, title, focus, key) | jump bounded to the project; title shown as text; `key` events come from the native key monitor, not page script |
| Navigation policy | other-origin http(s) links → system browser (good, but S-6); `file:`, `data:` main-frame loads are allowed in place (WebKit's own rules then apply) |
| Markdown / HTML / KaTeX | native Markdown, no raw HTML execution; KaTeX in a window-less view, CSP `default-src 'none'`, non-persistent store, `callAsyncJavaScript` arguments, KaTeX's `trust` left at its default (off) |
| Terminal escapes | S-14 |
| File association / argv (`Info.plist`, `c/ideil_gui_open.m`, `Launch.splitArgs`) | Lean source and folders only; the first existing directory is the root; files open as tabs (a file opened this way is S-1's loose-file case) |
| git integration | S-4; output parsed with `-z` (names with newlines are safe) |
| Environment and config files | `IDEIL_*` are same-user input (S-12); `~/.config/ideil` files: theme, config, session, MRU — data only, values clamped, no commands |
| Temp files | S-8 |
| Crash and logs | crash reports are macOS's own (`.ips`); the terminal editor's fatal-signal handler writes the recovery copy (S-11); logs contain paths and messages, no buffer text beyond diagnostics |
| Pasteboard | the app reads / writes the general pasteboard on explicit copy / paste; background instances use a private one; pages cannot read it without WebKit's permission prompt |
| Supply chain | KaTeX 0.19.1 and the codicons vendored with versions and hashes (`docs/THIRD-PARTY.md`); raylib from Homebrew, **not pinned** (6.2 here) and linked statically: an unpinned build input (DOCS-CODE-PROVENANCE-BUILDS); `lean4lean` pinned to a commit plus a patch, but in this worktree `vendor/lean4lean` is a symlink to the main checkout; the manual and blueprint sites ship web code of the owner's Verso forks (outside this document's scope) |

## 4. Workspace trust, as a design sketch

- **State**: `IDEIL_HOME/trust` — canonical folder paths the user trusted (and "parent trusted"
  entries, as VS Code has); loose files trusted per file.
- **Restricted mode** of an untrusted folder: tree, editor, highlighting (lexers only), search,
  Markdown, images, text-based outline and go-to (the `Search.findDecl` scan), git **off**,
  Lake **off**, engine **off** (any engine elaborates the file, and `#eval` runs: off is the only
  safe setting), blueprint **off**,
  terminal allowed (the user's own action).
- **Transition**: a banner on the first frame; Trust starts the engine and git at once.
- **Tests**: a fixture project whose lakefile writes a marker file when elaborated; restricted
  mode must leave no marker after open, tree, search and preview; trusted mode must write it.

## Not verified

- S-4's git behaviour was not exercised (it is git's documented configuration, not tested here
  against this machine's git). Since TR2 it is: `LeanTests/RepoHardening.lean` builds such a
  repository in a scratch folder and checks the markers.
- S-9's consequences depend on elan's handling of a `..` toolchain file; not run.
- DNS rebinding end to end (a real rebinding domain and browser) was not attempted; the server
  side (no `Host` check) was verified.
- S-6's claim that a script `click()` on a link reaches the delegate as a link activation is
  WebKit behaviour as understood, not tested in a web tab. Since TR3 it is, for a script WebKit
  runs as a gesture (`evaluateJavaScript`): `tests/gui/t1b_web_gate.txt` sees eight `open` events
  from eight such clicks, and on `c60c641b` eight browser opens.
- S-13 was seen in `ideil` built in a scratch folder; the bundle (`IDEiL`, `ideil-engine`, `ideil`) is checked at every assembly since PV3.
- The VS Code comparison rests on its Workspace Trust guide (an extension without the capability
  "will be disabled when a workspace is in Restricted Mode":
  <https://code.visualstudio.com/api/extension-guides/workspace-trust>) and the lean4
  extension's `package.json` (no `capabilities` key, version 0.0.242:
  <https://github.com/leanprover/vscode-lean4/blob/master/vscode-lean4/package.json>).
