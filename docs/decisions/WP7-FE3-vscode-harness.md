# WP7-FE3: the VS Code side-by-side harness

Status: in force from round 7. Package FE3 (`docs/PLAN-7.md` §3.1), decisions 12, 23 and 29.

## What it is

`tests/parity/vscode/` measures the VS Code column of the parity metrics M1–M12 on the same Mac, files and window
size as IDEiL's runner (FE2), with a pinned copy of VS Code that is separate from the owner's.

| File | Role |
|---|---|
| `pins.txt` | VS Code 1.145.3 (`dcd3ad6e`), darwin-arm64 zip from Microsoft's host, SHA-256; lean4 extension 0.0.241 from Open VSX, SHA-256 |
| `fetch.sh` | fetch (resumable), verify the hashes, check Microsoft's signature, give the copy its own identity, install the extension into the scratch extensions folder |
| `isolate.sh` | remove the environment that links a shell to the owner's running VS Code (`VSCODE_*`, `ELECTRON_*`, `GIT_ASKPASS`, `TERM_PROGRAM`) |
| `vscode_guard.py` | before / after guard of the installed VS Code, its data, its processes and the real `~/Library` folders |
| `drive.mjs` | launch inside the fence, Playwright over CDP, page probes, Chromium tracing, process-tree usage |
| `metrics.mjs` | the sessions and what each metric's method can and cannot see |
| `run.sh` | one guarded session: scratch HOME, guard, GUI lock, timing lock, session, guard |

Run: `bash tests/parity/vscode/fetch.sh` once (again after a reboot only if the scratch folder is gone), then
`bash tests/parity/vscode/run.sh <prepare|launch|feel|large|lean|pnt> [--runs 5] [--project DIR]`. Results:
`$VSCODE_SCRATCH/results/<date>/<session>.json` (default `/tmp/ideil-vscode`); the summary is `docs/qa/round8/parity/VSCODE.md`.

## Decisions

1. **The scratch folder is `/tmp/ideil-vscode`** (`VSCODE_SCRATCH` overrides it; no user path in any script):
   outside the home folder, every checkout and `/Applications`. A reboot empties it; `fetch.sh` re-creates it from
   the pinned URLs and SHA-256s (about 361 MB of downloads) and `run.sh prepare` re-creates the profile template.
   (The first sessions used a folder in the home directory, which was not agreed; it was moved, see the status file.)
2. **The copy gets its own identity.** After Microsoft's signature is verified on the unpacked archive, its
   `Info.plist` gets the bundle id `local.parityharness.code` (no product prefix that a home guard watches), loses its
   URL schemes, document types and type declarations (Launch Services can never offer it as a handler), and is
   re-signed ad hoc. The extension is unpacked from the pinned `.vsix` and indexed by hand: the copy's CLI
   would also fetch the extension's pack member (`tombi-toml.tombi`) from the Marketplace. Its name stays `Code`: Electron finds its helper apps by that name (a renamed bundle crashed at
   start). After every session `lsregister -u` is run on the copy's path only.
3. **Every process of the copy runs inside a seatbelt fence** (`sandbox-exec`, `drive.mjs` `fence`): no preferences
   write at all (cfprefsd writes an app's defaults to the real `~/Library/Preferences` whatever `HOME` and
   `CFFIXED_USER_HOME` say: that is how the first sessions left a plist there, see the status file), no file write
   under the real `~/Library`, `~/.vscode`, `~/.vscode-shared` or `/Applications`, and no read of the owner's VS Code
   data or app. macOS does not allow Chromium's own sandbox inside another profile, so the copy runs with
   `--no-sandbox`; the fence takes its place. Effect on the numbers: none measurable expected (the sandbox costs a few
   ms per helper start; M4 may read slightly low), stated in VSCODE.md.
4. **Isolation of each launch**: a fresh APFS clone of the prepared profile as `--user-data-dir`, the scratch
   `--extensions-dir`, a scratch `HOME` and `CFFIXED_USER_HOME` (`scripts/home-isolate.sh`), `argv.json` with the
   crash reporter off, `--use-mock-keychain` (never the login keychain), `--disable-workspace-trust`,
   `--skip-welcome`, `--disable-telemetry`, `--disable-updates`, settings with telemetry, updates, extension updates,
   experiments, AI features and the secondary side bar off, `crashpad-off` around it. DevTools on `127.0.0.1` only,
   on a free port.
5. **Driving is CDP only**: Playwright's `connectOverCDP` and raw CDP (`Input.dispatchKeyEvent`,
   `Input.dispatchMouseEvent`, `Input.synthesizeScrollGesture`, `Tracing`, `Emulation.setFocusEmulationEnabled` so
   the page acts focused without taking the owner's focus); window size by `window.resizeTo` (Electron's endpoint has
   no `Browser.setWindowBounds`). No OS input, no global tap, no AppleScript. Sessions run under the GUI lock
   because the window is visible; measuring sessions also take `/tmp/ideil-timing.lock`, inside the GUI lock so
   that no timing lock is held while waiting for the screen.
6. **Latency from VS Code's own traces** (decision 29): Chromium's `EventLatency` (event creation to the end of the
   swap, `LatchToSwapEnd`, and to presentation feedback), `PipelineReporter` frames, `requestAnimationFrame` times in
   the page, VS Code's performance marks, the Lean server's own message log (`lean4.logging`) for elaboration.
   IDEiL's counterpart is FE1's trace: compare **key → swap** (IDEiL `ftc.s − arrival`, VS Code event creation →
   `LatchToSwapEnd`); presentation is VS Code-only.
7. **The guard decides by evidence, not by mtime alone**: the owner's VS Code runs beside the harness and writes its
   folders constantly, so a changed mtime there is listed, not failed. Failures: the installed app changed; a path
   named for the copy (bundle id, commit, bundle folder, scratch path) appears or changes anywhere watched,
   including one level of the real `~/Library` folders and crash reports whose header names the copy; the owner's
   VS Code main process ends or restarts; the copy's process tree has a file open under the owner's folders (sampled
   every 5 s with `lsof`). The compare waits 15 s for ReportCrash.

## Not done, and why

- A real live resize, physical wheel / trackpad events and momentum: CDP cannot produce them; the owner's hand
  checks cover them.
- A capture tool: decision 29.
