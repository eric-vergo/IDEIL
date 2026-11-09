# GUI link: fall back to an SDK whose TAPI stubs Lean's lld can read

2026-11-08, Mac bootstrap on a new machine (Apple M2 Ultra, macOS 26.6.2, Command Line Tools
27.0.0.0.1788430756). `lake build --wfail`, the unit, stub, engine and pty tests all passed, but
`lake build ideil-gui` (so `scripts/gui-smoke.sh`, `scripts/bundle-app.sh` and three mac-smoke
rows) failed at the link:

```
ld64.lld: error: could not load TAPI file at .../MacOSX.sdk/System/Library/Frameworks/Cocoa.framework/Cocoa.tbd: malformed file
Cocoa.tbd:3:48: error: unknown target
targets:         [ x86_64-macos, arm64e-macos, arm64e.x1-macos ]
```

## Cause

CLT 27 points `MacOSX.sdk` at `MacOSX27.0.sdk`, whose `.tbd` stubs list the new `arm64e.x1`
targets. The GUI is linked by the toolchain's own `clang -fuse-ld=lld` (Lean 4.35.0), and that
`ld64.lld` predates the target name, so it refuses every framework stub. The round-3 Mac (macOS
26.5, CLT 26) never saw this. Only the GUI is affected: `ideil`, `ideil-engine`, the tests and
the native/rt tests link no frameworks.

## Options

1. Link with Apple's `ld` instead (`-fuse-ld=ld`). Fixes the stubs but changes the linker that
   WP3-U3b and F-A calibrated (`-e _ideil_gui_entry`, minos stamping, static raylib); untested.
2. `export SDKROOT=.../MacOSX26.5.sdk` in `scripts/env.sh`. Works (verified) but every caller
   must source env.sh, and Lake caches `moreLinkArgs` until `lake -R`, so a stale `.rsp` keeps
   failing after the export.
3. **Chosen**: `macSdkPath` in `lakefile.lean`: `xcrun --show-sdk-path` as before (so `SDKROOT`
   still wins), and if that SDK's `Cocoa.tbd` names `arm64e.x1`, the lexicographically newest
   sibling `MacOSX<digit>*.sdk` without it (CLT 27 keeps `MacOSX26.5.sdk` installed). C objects
   are still compiled against the default SDK's headers; the GUI uses no 27-only API.

## Consequences

- Verified: `lake build ideil-gui` links (`-F .../MacOSX26.5.sdk/System/Library/Frameworks` in
  `.lake/build/bin/ideil-gui.rsp`); `scripts/mac-smoke.sh` went from 3 FAIL (gui-smoke,
  bundle-app --test, bundle ships ideil-engine) to MAC SMOKE PASS (mathlib-check SKIP: no
  `/tmp/ideil-preflight-mathlib` yet on this machine).
- When a future CLT drops the 26.x SDK, option 1 or a Lean toolchain with a newer lld is needed;
  the error message then reappears unchanged.
- `docs/MAC-APP.md` "Limits" has the pointer.
