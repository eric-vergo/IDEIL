# WP7-FE3 status: the VS Code side-by-side harness

Branch `wt-fe3` (worktree `/Users/eric/Github/IDEIL-wt-fe3`), cut from `ae46c73d`. Model: Opus, role `ideil-qa`.
Spec: `docs/PLAN-7.md` §3.1 FE3. Decision file: `docs/decisions/WP7-FE3-vscode-harness.md`.

## Pins and scratch folder

- VS Code 1.145.3 (`dcd3ad6e`), darwin-arm64 zip from Microsoft's host, 356,157,412 bytes, SHA-256 in
  `tests/parity/vscode/pins.txt`; lean4 extension 0.0.241 from Open VSX, 5,571,991 bytes.
- Scratch folder `/Users/eric/ideil-scratch/vscode/` (outside every checkout and `/Applications`; kept across reboots;
  `.metadata_never_index`). Re-fetch: `bash tests/parity/vscode/fetch.sh`.

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | — | worktree; pins; fetch.sh, isolate.sh, vscode_guard.py (self-test PASS), drive.mjs, metrics.mjs, run.sh drafted; guard baseline taken before any launch (`guard/baseline0.json`) |
| 2 | — | first sessions; isolation breach found by another package's home guard (below), fixed |

## Isolation breach of 2026-11-12 and its fix (overseer's request)

**What happened.** The copy's processes wrote into the owner's real home although HOME and CFFIXED_USER_HOME were
scratch: cfprefsd writes an app's defaults domain to the real `~/Library/Preferences` whatever those variables say,
and ReportCrash writes crash reports and its per-process state to the real `~/Library` for any crash. In addition
the first `fetch.sh` run sourced `crashpad-off.sh` / `home-isolate.sh` from a wrong relative path, so its extension
install (`Code` CLI in node mode, `--user-data-dir` / `--extensions-dir` in the scratch folder) ran with the real
HOME (it left no file of its own in the real home: checked below).

**Every path in the real home the harness created or changed** (nothing deleted or restored; the owner decides):

| Path | When | What |
|---|---|---|
| `~/Library/Preferences/org.ideil.harness.vscode.plist` | created 16:03:39 | 199 bytes, the copy's defaults domain (its first bundle id): `AppleTextDirection = true`, `NSForceRightToLeftWritingDirection = false`, `NSTreatUnknownArgumentsAsOpen = NO` (Electron / Chromium start-up defaults), `SKPurchaseIntentUpdatesLastChecked` (StoreKit) |
| `~/Library/Logs/DiagnosticReports/Code-2026-11-12-155712.ips` | created 15:57:12 | 10 KB crash report of the copy's main process (bundle id org.ideil.harness.vscode): "Unable to find helper app" after the first rename of its CFBundleName |
| `~/Library/Application Support/CrashReporter/Code_34FACC06-….plist` | **modified** 15:57:13 (file exists since Jul 8, shared by every process named `Code`, so also the owner's VS Code) | ReportCrash's per-process bookkeeping, updated by that crash |
| `~/Library/Logs/DiagnosticReports/Code Helper-2026-11-12-160650.ips`, `…-160651.ips`, `…-160651.000.ips` | created 16:06:50–51 | crash reports of the copy's helpers (Chromium's sandbox cannot start inside a seatbelt profile; the first fenced launch) |
| `~/Library/Application Support/CrashReporter/Code Helper_34FACC06-….plist` | created 16:06:51 | 240 bytes, ReportCrash bookkeeping for those helper crashes |
| `~/Library/Keychains/login.keychain-db` | mtime 15:51:00 | **not attributed**: inside the extension-install window (15:51:00–03); no keychain item under the copy's names exists (`security find-generic-password` for "Code Harness Safe Storage", "Electron Safe Storage", the bundle ids: none); the owner's "Code Safe Storage" item was deliberately not queried |
| `~/Library/Application Support/com.apple.sharedfilelist` | mtime changed during the 16:08 probe | **not attributed** (recent-items lists; TCC denies listing it): possibly Launch Services recording the copy as a recently launched app |

**The fix** (`tests/parity/vscode/drive.mjs` `fence`, `vscode_guard.py`, `run.sh`, `fetch.sh`):
1. Every process of the copy runs under `sandbox-exec` with a seatbelt profile (children inherit it): `(deny
   user-preference-write)` — cfprefsd refuses the defaults write at its source —, no file write under the real
   `~/Library`, `~/.vscode`, `~/.vscode-shared` or `/Applications`, and no read of `~/Library/Application Support/Code`,
   `~/.vscode*` or `/Applications/Visual Studio Code.app`. macOS refuses Chromium's own nested sandbox inside it, so
   the copy runs with `--no-sandbox` (its helpers are inside the fence instead).
2. The copy's bundle id is now `local.parityharness.code` (no product prefix the home guards watch).
3. The guard also scans one level of `~/Library/{Preferences, Application Support, Caches, Saved Application State,
   HTTPStorages, WebKit, Logs/DiagnosticReports, Application Support/CrashReporter}`: every new or changed entry is
   listed; an entry named for the copy, or a crash report whose header names the copy's bundle id, its bundle folder
   (`VSCode-1.145.3.app`) or the scratch folder, fails the session. The compare waits 15 s for late crash reports.
   Self-test: a planted preferences file named for the copy fails (PASS).
4. `fetch.sh` and `run.sh` source the isolation scripts from the right path and stop when they cannot.

**Guard run after the fix** (probe session 16:08, results `…/results/20261112/probe.json`): session exit 0;
`vscode-guard: clean (0 failures, 6 owner-side changes listed)` — the six are the owner's VS Code
(`Code/User/globalStorage`, `agent-host-config.json`) and system files (`ContextStoreAgent.plist`,
`com.apple.corespotlightui.plist`, `com.apple.spaces.plist`, the sharedfilelist folder above); no new file named for
the copy anywhere under `~/Library` (`find ~/Library -maxdepth 3 -iname '*parityharness*'`: none), no new crash report.
