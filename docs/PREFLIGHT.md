# Preflight for the Mac session

Run this before dispatching any agent. It exercises every capability the overnight build needs, in the order agents need them, so permission prompts and environment snags appear while the user is present.

## 1. Script

```
scripts/preflight.sh
```

Checks: machine (sleep disabled, caffeinate, Xcode CLT), toolchain 4.35.0 and bundled checkers, `lake build --wfail`, unit tests, engine tests (spawns `lean --server`), pty tests (pexpect raw mode, killing the `lean` child), harness (node-pty, xterm.js, Playwright Chromium screenshot of the real app), git worktree creation, `git push --dry-run`, network (github, lean-lang.org, npm), vendor clone, and on macOS a Mathlib `lake exe cache get` into `/tmp/ideil-preflight-mathlib`.

Exit code is the number of FAIL lines. WARN lines are advisory; each names the fix.

## 2. Tool-level checks the script cannot do (the session does these itself)

Paste this as the first prompt of the new CLI session:

> Read `docs/HANDOFF.md`, then run `scripts/preflight.sh` and fix any FAIL it reports (ask me only if a fix needs my credentials). Then test the orchestration tools: (1) spawn one general-purpose subagent with `model: "opus"` and `isolation: "worktree"` whose only job is to add a line to `docs/status/PREFLIGHT-AGENT.md` in its worktree and commit on its branch; merge that branch and push. (2) Confirm you have a way to wake yourself up later for the 40-minute heartbeat (a scheduling tool such as `send_later`, `CronCreate`, or `/loop`); if none exists, say so and we will use agent-completion notifications plus a background `until` loop instead. (3) Run `node tests/harness/cli.mjs start -- ./.lake/build/bin/ideil tests/fixtures/ok.lean`, take a screenshot, open the PNG with your Read tool, describe what you see, then `stop`. (4) Run one 20-second `node tests/harness/monkey.mjs --seconds 20 --seed 1` and report RSS. (5) Report which of these tool calls prompted me for permission; I will adjust the permission settings so the night runs unattended. Do not start any work package until I say go.

## 3. Permissions to allow up front

Agents will run, without a human present: `lake`, `lean`, `node`, `npm`, `python3`, `bash tests/engine/run.sh`, `scripts/*.sh`, `git` (commit, worktree, merge, push to the current branch only), `curl` to github.com and lean-lang.org, `pgrep`, `kill` on processes they spawned, `ps`, `cc`, `tmux`, `pip3 install`, and file edits anywhere inside the repo. Nothing outside the repo and `/tmp` should be needed; treat a request outside that as a snag to report.

## 4. Known macOS differences already handled

Harness and pty helpers fall back to `ps` where Linux `/proc` is absent; `scripts/qa.sh` uses `timeout` or `gtimeout` (install `coreutils`) and runs unbounded if neither exists. `llvm-mc`/`llvm-objdump` for WP-12 come from `brew install llvm` (not on PATH by default).

Found and fixed on the first Mac run (2026-10-24, Apple Silicon, macOS 25.5, Node 25, system Python 3.9):
- `npm install -g playwright` puts the module in `/opt/homebrew/lib/node_modules`, which Node does not search from the repo. `daemon.mjs` now tries that directory; `bootstrap.sh`/`preflight.sh` check with `NODE_PATH=$(npm root -g)`.
- npm strips the exec bit from node-pty's prebuilt `spawn-helper`, so every `pty.spawn` failed with `posix_spawnp failed`. `bootstrap.sh` restores it (`chmod +x tests/harness/node_modules/node-pty/prebuilds/*/spawn-helper`); `preflight.sh` repairs and warns.
- The harness defaulted `PLAYWRIGHT_BROWSERS_PATH` to the container's `/opt/pw-browsers`; it now does so only when that directory exists, so Playwright's own cache (`~/Library/Caches/ms-playwright`) is used on the Mac.
- `tempfile.mkdtemp` lands under `/var/folders/<long>/T` on macOS; that path overflows the 80-column status bar (QA1-08) and 19 of 22 pty tests timed out waiting for `Ln/Col` or the dirty marker. `tests/pty/harness_py.py` sets `tempfile.tempdir = "/tmp"` on darwin. The app bug stays open for WP-08.
- `Mathlib.Logic.Basic` does not exist at Mathlib v4.35.0 (it moved under `Mathlib/Basic/`); the preflight smoke file imports `Mathlib.Logic.Function.Basic` instead, and the Mathlib step no longer wipes `/tmp/ideil-preflight-mathlib` (7.2 GB cache) between runs. With the cache, a Mathlib-importing file builds in about 2 s.
- `preflight.sh` ran the pty suite up to three times when it failed (a `&&`/`||` chain over `timeout`/`gtimeout`/bare); it now picks one runner.
- With elan, `lean` on PATH is a proxy. Two consequences: (1) `con-leche`, `leanchecker`, `leanexport` are not proxied, so `tests/kernel/run.sh` failed with `con-leche: command not found`; (2) the external engine spawns `lean --server` with the file's directory as cwd, and for a file in `/tmp` elan found no `lean-toolchain` and no default, so every external-engine pty test failed with `no default toolchain configured`. `bootstrap.sh` now runs `elan default leanprover/lean4:v4.35.0`, and `scripts/env.sh` puts `$(lean --print-prefix)/bin` first on PATH on macOS. Note for WP-05: the external engine should pin the toolchain it spawns (full path from the sysroot, or `ELAN_TOOLCHAIN`) instead of relying on elan's default.
- Homebrew was on PATH only at the tail end (not from any profile), so Apple's `python3` 3.9 shadowed Homebrew's. `~/.zprofile` now runs `brew shellenv` (before the elan line); `python3` is Homebrew's 3.14 with pexpect/pyte installed via `pip --user --break-system-packages` (bootstrap falls back to that flag). Keg-only LLVM is appended to PATH by `scripts/env.sh` so `llvm-mc`/`llvm-objdump` resolve without shadowing Apple's `cc`.
- The toolchain's `bin/` on macOS bundles the same checkers as Linux (`con-leche`, `con-ron`, `nanoda_bin`, `lean4lean`, `leanchecker`, `leanchecker-paranoid`, `leanexport`).
