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
