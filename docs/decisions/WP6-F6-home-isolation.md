# WP6-F6: no test or QA run reaches the real home (QA9-602)

2026-11-12, F-6.

## What happened

During the QA-2 pass the theme editor's Save wrote the owner's real `~/.config/ideil/theme.conf`
(2026-11-12 05:49:57, a 6,153-byte Dark 2026 theme; the GUI soak 05:05–05:40 may have written it
too), although the run had `IDEIL_THEME=off` and an isolated `IDEIL_CONFIG`. Two causes:

1. **Product.** `ThemeFile.saveHome` (the editor's Save) fell back to the default file
   `$HOME/.config/ideil/theme.conf` when `IDEIL_THEME=off` ("the editor always has somewhere to
   write", since U10b). And the per-file rule did not follow `IDEIL_CONFIG`: with an isolated
   config, the theme, sessions, recent files, histories still went to `$HOME/.config/ideil`.
2. **Harness.** Test and QA scripts ran the app with the real `HOME`; the isolation was a list of
   per-file variables that each launch had to repeat, and a file without one (or a code path
   that ignored it) reached the real home.

The file was left as it is: the owner decides whether to keep or delete it. F-6 did not read,
change or remove it; the guard below only lists its name, size and mtime and hashes it.

## The rule (product)

Every per-user file derives from **one settings directory** (`Ideil.Project.ConfigDir.dir`):

1. `IDEIL_HOME=<dir>`: that directory; `IDEIL_HOME=off`: none (no per-user file at all);
2. else `IDEIL_CONFIG=<file>`: that file's directory (an isolated config takes every file with
   it: `IDEIL_CONFIG=/tmp/x/config` → `/tmp/x/theme.conf`, `/tmp/x/sessions/`, …);
3. else `~/.config/ideil`.

Each file's own variable still overrides its path or switches it off (`IDEIL_THEME`,
`IDEIL_SESSION`, `IDEIL_RECENT`, `IDEIL_SCRATCH_HISTORY`, `IDEIL_BLUEPRINT_CACHE`); all existing
values keep working. The blueprint cache is `<dir>/blueprint-cache` when the directory was moved
(rule 1 or 2). WebKit's data store is non-persistent with `IDEIL_CONFIG` or `IDEIL_HOME` set. The
theme editor's Save is exactly Save Theme: with `IDEIL_THEME=off` nothing is written and the status
line says "Theme not saved (no theme file …)".

Audited writers: config, commands (beside config), scratch history, sessions, theme, recent,
projects (beside recent), blueprint cache — all through `ConfigDir`; recovery copies are beside
the edited file (not in the home); trash is `IDEIL_TRASH`; the app's start-up toolchain lookup
honours `ELAN_HOME`; `$TMPDIR` per-process files (QA9-613). NSUserDefaults cannot be redirected
(below).

## What the harness guarantees

`scripts/home-isolate.sh` (sourced right after `crashpad-off.sh` by every script that launches the
app or a test executable: `accept.sh`, `qa.sh`, `gui-drive.sh`, `v3-shots.sh`, `golden.sh`,
`gui-smoke.sh`, `gui-regress.sh`, `mac-smoke.sh`, `mac-menu-check.sh`, `bundle-app.sh`,
`docs-shots.sh`, `docs-build.sh`, `preflight.sh`, `mathlib-check.sh`, `tests/engine/*.sh`,
`tests/gui/*.sh`, the QA tools under `docs/qa/round7/tools/`, `mac-drive.sh`) and
`scripts/home_isolate.py` (the pty harness and the Python QA tools that use it) point `HOME` **and
`CFFIXED_USER_HOME`** at a fresh `/tmp/ideil-home.<random>` per run (nested scripts keep it; old
ones go after a day). There is no switch to turn it off. What still needs the real home is passed
explicitly: `ELAN_HOME` and its `bin` on `PATH` (elan and Lake find the toolchain), `PYTHONUSERBASE`
(pyte lives in the user site), `PLAYWRIGHT_BROWSERS_PATH`; `IDEIL_REAL_HOME` keeps the real home
for the tools that only read it (`crashdump-check.sh`, the guard). `open -n` does not pass the
shell's environment, so every `open` launch adds `IDEIL_OPEN_ISOLATE` (`--env HOME=… --env
CFFIXED_USER_HOME=… --env ELAN_HOME=… --env PATH=…`).

Measured with a probe program (Foundation, this Mac, macOS 26.6):

| redirected | `NSHomeDirectory()` | Caches folder | `NSUserDefaults` plist |
|---|---|---|---|
| `HOME` only | the real home | the real `~/Library/Caches` | the real `~/Library/Preferences` |
| `HOME` + `CFFIXED_USER_HOME` | the scratch home | the scratch home's | **still the real one** (cfprefsd) |

So `CFFIXED_USER_HOME` is needed for AppKit/Foundation/WebKit paths, and preferences cannot be
redirected by the environment at all: the guard watches them. The pasteboard is system-wide (the
background instances use a private one, X3). With `CFFIXED_USER_HOME` the bundled app's start-up
found no `~/.elan/bin/lean` (it used `NSHomeDirectory`): it now reads `ELAN_HOME` first.

**The home guard** (`scripts/home_guard.py`): `accept.sh` snapshots, before anything runs, the
real `~/.config/ideil` (recursively) and every entry whose name contains `ideil` in
`~/Library/{Caches, Application Support, Preferences, WebKit, HTTPStorages, Cookies, Containers,
Saved Application State}` (path, kind, size, mtime, SHA-256), and compares at the end: any added,
removed or changed path fails the `home-guard` row with the path named. It only reads; it prints
paths, never contents. `qa.sh`'s `home-guard-selftest` stage plants a write, an edit and a removal
in a fake home and requires each to fail. A user running IDEiL at the same time would also trip
it (the row names the path).

## Tests

* `LeanTests/ConfigDirectory.lean`: the directory rule, every file's `pathIn`, the cache, the editor's
  Save while the theme file is off.
* `tests/pty/test_f6.py`: real runs with `HOME` and `IDEIL_CONFIG` in two folders — theme editor
  Save, palette history, config and session at quit all land beside `IDEIL_CONFIG`; `IDEIL_HOME`
  takes them all; `IDEIL_THEME=off` writes nothing and says so; `HOME` stays empty each time.
* `scripts/home_guard.py selftest` (qa stage) and the planted-write proof of the F-6 status file
  (a scratch-branch harness that writes a fake "real home" makes `accept.sh` end `ACCEPT FAIL` on
  the `home-guard` row).
