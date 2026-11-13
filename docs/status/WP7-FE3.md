# WP7-FE3 status: the VS Code side-by-side harness

Branch `wt-fe3` (worktree `../IDEIL-wt-fe3`), cut from `ae46c73d`. Model: Opus, role `ideil-qa`.
Spec: `docs/PLAN-7.md` §3.1 FE3. Decision file: `docs/decisions/WP7-FE3-vscode-harness.md`.

## Pins and scratch folder

- VS Code 1.145.3 (`dcd3ad6e`), darwin-arm64 zip from Microsoft's host, 356,157,412 bytes, SHA-256 in
  `tests/parity/vscode/pins.txt`; lean4 extension 0.0.241 from Open VSX, 5,571,991 bytes.
- Scratch folder `/tmp/ideil-vscode` (`VSCODE_SCRATCH`; outside the home folder, every checkout and `/Applications`;
  `.metadata_never_index`). After a reboot: `bash tests/parity/vscode/fetch.sh` (re-fetches and verifies), then
  `bash tests/parity/vscode/run.sh prepare`.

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

## Downloads, and the scratch folder's first place (overseer's request)

| What | Size | Host | SHA-256 |
|---|---|---|---|
| `VSCode-darwin-arm64.zip` 1.145.3 | 356,157,412 bytes (stated before the fetch; under the 400 MB limit) | `vscode.download.prss.microsoft.com` (via `update.code.visualstudio.com`) | `c81d0770…aa945167` (pins.txt; Microsoft's API value, matched) |
| `leanprover.lean4-0.0.241.vsix` | 5,571,991 bytes | `open-vsx.org` → `openvsx.eclipsecontent.org` | `874950b4…9985f2c0` (computed at the first fetch; Open VSX published none) |
| `tombi-toml.tombi` 1.11.2 darwin-arm64 — **not planned** | 22 MB unpacked (download size not logged) | the VS Code Marketplace, fetched by the copy's CLI during `--install-extension` because lean4 0.0.241 lists it in its `extensionPack` | not recorded |
| JSON metadata queries | a few KB | `update.code.visualstudio.com` (`/api/releases/stable`, `/api/versions/…`, `/api/update/…/latest`), `open-vsx.org/api/leanprover/lean4/…` | — |

The tombi extension was moved out of the extensions folder (to `/tmp/ideil-vscode/removed/`): the measured setup is
lean4 alone, and `fetch.sh` now unpacks the vsix itself, so a re-fetch downloads only the two pinned files.

The scratch folder was first `~/ideil-scratch/vscode` (created 15:32; 1.6 GB: the unpacked app 956 MB, the
two downloads 345 MB, run profiles and traces 318 MB, extensions 35 MB, profile template 22 MB, the CLI's data folder
10 MB). At 17:23 it was moved with `mv` (same volume) to `/tmp/ideil-vscode`; **the empty folder
`~/ideil-scratch` is left in the home directory** for the owner to remove. Other folders this package made outside
the repository: `/tmp/rok5-fe3` and `/tmp/pnt7-fe3` (APFS copies of the fixtures; removed at the end of the package),
`/tmp/ideil-home.*` scratch homes (home-isolate's own clean-up).

## After the power loss (2026-11-12 18:05)

`/tmp` was wiped, so the scratch folder `/tmp/ideil-vscode` was gone (with the first results). `fetch.sh` re-created
it from the pins at 18:24–18:45: **a second download** of the same two files (356,157,412 + 5,571,991 bytes, both
SHA-256 matched the pins, Microsoft's signature verified again), the extension unpacked from the vsix (no
Marketplace access this time). That run is the proof that the folder can be re-created after a reboot. The test
projects were re-created by another agent (`/tmp/ideil-testprojects.ready`); this package's copies are
`/tmp/rok5-fe3` and `/tmp/pnt7-fe3`.

| Step | Commit | What |
|---|---|---|
| 3 | `a304e0f9`…`fe8293e0` | idle CPU after 20 s of quiet; Quick Open by absolute path; infoview waits by MutationObserver (animation frames are throttled in the webview) and match across no-break spaces; `--project` required; M10 fixed and a `load` session for it; a removed own-named file is a note in the guard |
| 4 | — | measured: `feel`, `launch`, `large`, `lean` (M5, M7, M8, M9), then `load` (M10) and `pnt` (M11, M12); results in `docs/qa/round8/parity/VSCODE.md` and `vscode/*.json` |

## Final state

**Guard runs after the fix** (every session since 16:08, also after the reboot: prepare, feel, launch, large,
lean, load, pnt): `vscode-guard: clean (0 failures, …)`, the listed changes being the owner's own VS Code
(`Code/User/globalStorage`, caches) and system preference files of other apps; no `lsof` hit of the copy under the
owner's folders in any session; `find ~/Library -maxdepth 3 -iname '*parityharness*'` finds nothing. One session
(`lean`, 00:55 UTC) reported a failure because `~/Library/Preferences/org.ideil.harness.vscode.plist` had been
**removed** during it — by the owner or the overseer, not by the copy (the fence forbids writes there); the guard
now lists a removed file named for the copy as a note.

**Real-home items after the reboot**: the stray plist is gone (removed by someone else); the four crash reports and
the `Code Helper_….plist` of the table above are still there; `CrashReporter/Code_….plist` was modified again at
18:08:03 local, when no copy was running (the owner's VS Code after the power loss, presumably); `~/ideil-scratch`
holds only `katex-0.19.1` (another package's), my `vscode/` folder having moved to `/tmp` at 17:23 and gone with the
reboot.

**Not done by this package**: the `/tmp/rok5-fe3` and `/tmp/pnt7-fe3` copies are removed at hand-back.

**Gate** (`bash scripts/qa.sh --quick`, branch with main `c58ac5ea`+ merged, three runs at load averages 45–130):
every stage this package touches passes (build, purity, style, doc-check, docs, brand, layer, api, crashdump,
home-guard self-test); the runs end `QA FAIL` only on load-bound stages — `unit` (the "50k first frame < 150 ms"
timing check, also on its retry alone), `pty` and once `engine-unit` (stage timeouts, 124). This package changes no
Lean source and no test those stages run. A run on a quiet machine is still owed.
