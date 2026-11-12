# WP6-F2: the menu bar ~9 s after an `open` launch (QA9-206)

2026-11-11, F-2. `scripts/mac-menu-check.sh` reported the menu bar after ~7.5 s (it used to be < 4 s).

## Measured

`IDEIL_GUI_TRACE=1` now logs the launch's phases (`gui-launch <monotonic ms> <phase>`: `main`,
`engine`, `run`, `state`, `window`, `menu`, `open`, `first frame`; `IdeilGui/Main.lean`,
`IdeilGui.Loop.launchTrace`). A harness (in the package's scratch space, not in the repo) opened
`dist/IDEiL.app` on a copy of `tests/fixtures/ok.lean` in `/tmp` as `mac-menu-check` does, timed the
phases against the `open` call and polled `mac-drive.sh menus` (GUI lock held, the app killed after).

| launch | menu bar seen | Lean `main` starts | `main` → first frame |
|---|---|---|---|
| `open -a`, before (3 runs, plus 2 at `IDEIL_GUI_SCALE=1` / `2`) | 8.8–10.6 s | (not traced: stderr went to the Finder-launch log) | — |
| the bundle's executable run directly (2 runs) | 0.74–0.76 s | — | — |
| `open -a`, after the fix (3 runs) | 2.65, 2.69, 4.36 s | 2.25, 2.27, 3.87 s | 0.17–0.20 s |

The 1× / 2× path, the docs bundle and the crash-handler detaching are not the cause: the scale
variants took the same time, and everything from Lean's `main` to the first frame is ~0.2 s. The time
was spent **before Lean starts**, in `c/ideil_gui_cocoa.m`'s prelaunch: it runs
`~/.elan/bin/lean --print-prefix` to put the real toolchain's `bin` on `PATH`. An `open` launch starts
in `/`, outside any project, so elan resolves its default toolchain, which on this Mac is the
**channel** `leanprover/lean4:stable`: elan asks the network which release that is. On the phone
hotspot that took 8.1–11.4 s (measured in a shell: 0.16 s CPU); inside a project (a `lean-toolchain`
file) the same call answers in 0.03 s. A real start-up problem, made visible by the slow link.

## Fix

The prefix is asked **after** the chdir to the document's folder (a document in a Lean project
pins its toolchain, no network), and **at most 2 s**: past that the call is stopped, a line goes to
stderr (`ideil: …/lean timed out; PATH without the toolchain's bin`) and `PATH` starts with
`~/.elan/bin` (elan's proxies, as before for everything except the bundled checkers). The remaining
~2.2 s on `mac-menu-check` is that bound (its `ok.lean` lies in `/tmp`, outside a project); a
document inside a project or a pinned default toolchain (`elan default leanprover/lean4:v4.35.0`)
avoids it. Not done: a non-blocking lookup (the Lean thread spawns tools right after, and `setenv`
is not thread-safe).
