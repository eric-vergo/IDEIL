# WP-05: Lake as a subprocess, `--no-build` setup, toolchain selection

## Lake is run as a subprocess, not linked

PLAN.md's "Reuse from the toolchain" names "Lake as a library for workspace loading
and `setup-file`". WP-05 runs the `lake` binary instead (`lake --no-build setup-file`,
`lake env printenv LEAN_PATH`, `lake build`). The reasons:

- A project can pin a different toolchain. Only that toolchain's Lake can load its
  lakefile and manifest. A Lake linked into IDEIL is always 4.35.0's.
- Loading a `lakefile.lean` elaborates it, and `lake build` runs arbitrary build code.
  Both belong in another process: a crash or hang there must not take down the editor.
- Linking `Lake` would add a large dependency to `Ideil` and to every executable that
  imports it. A subprocess needs nothing new.

Workspace detection is done in Lean: walk up to `lakefile.lean` or `lakefile.toml`,
read `lean-toolchain`, and get the package name from the lakefile with a line scan
(`Ideil/Project/Workspace.lean`).

## `setup-file` JSON shape (Lake 5.0.0-src)

On this Lake, `setup-file` is hidden from `lake help`. It prints
`{"dynlibs":[…],"importArts":{"Mod":[["/abs/…/Mod.olean", …]]},"name":…,"options":{},…}`.
The old `paths.oleanPath` shape is gone. The search path is built from the `lib/lean`
roots of the listed oleans: drop as many trailing path components as the module name
has. The parser also accepts the old `paths.oleanPath` shape. Passing the per-module
artifact map straight to `importModules` was not tried, because the search path is
enough for the embedded engine.

## `--no-build`, then `printenv`

`lake setup-file` builds out-of-date imports before it prints anything. On a large
project that has never been built, that hangs the engine for minutes. IDEIL passes the
global `--no-build` flag. Lake then exits with code 3 at once, and the message line says
`project: imports not built: run build (Ctrl-B)`. In that case, or on any other
failure, IDEIL falls back to `lake env printenv LEAN_PATH`, minus the toolchain's own
`lib/lean`. That fallback returns the right directories even when they are still empty.
When a build finishes and the file had that warning, or has an error on line 1 (an
import error), the bridge restarts the engine so the new oleans are imported. Every
subprocess call has a timeout (30 s by default).

Results are cached per (workspace root, file) and refreshed when the lakefile or
`lake-manifest.json` mtime changes. Results that carry a warning are not cached. A
finished build invalidates the root. The brief asked for "per workspace". It is per file
within a workspace because each file's `setup-file` lists only its own imports.

## Toolchain selection

- **Embedded**: oleans from another toolchain cannot be imported into this 4.35.0
  process. A project pinned elsewhere still gets the search path, but the message line
  says `project toolchain … differs …: use --engine external`.
- **External**, project on 4.35.0: `lean` from PATH, with `cwd :=` the root. With elan
  on PATH, the proxy honours `lean-toolchain` because cwd is the root. With
  `scripts/env.sh`, PATH holds the real 4.35.0 `bin`. Both give the same toolchain.
  Spawning by full path here would also break `tests/engine/run.sh`'s fake-`lean`
  dead-server test, since every repo fixture now lies inside IDEIL's own workspace.
- **External**, project on another toolchain: that toolchain's `lean` by full path
  (`$ELAN_HOME/toolchains/<spec with / → -- and : → --->/bin/lean`), so neither PATH
  order nor elan's default can pick the wrong one (PREFLIGHT §4). If the toolchain is not
  installed, IDEIL falls back to its own sysroot's `lean` and warns. It never installs a
  toolchain.
- The status bar shows a foreign toolchain as a tag on the engine label,
  e.g. `external ✓ [v4.36.0]`. The tag is appended to the existing label, so no new
  status-bar segment is added (WP-08 owns the status bar).
- `lake build` and `lake setup-file` always use the project's toolchain `bin/lake` when
  it is installed, else the sysroot's.

## Keys and layout

- **Ctrl-B** runs `lake build`. **Ctrl-E** or **F8** jumps to the next error (warnings
  only when there are no errors). **Esc** hides the panel. The help overlay lists them.
- The panel is a bottom pane, full width, above the message line. It takes a third of
  the rows, at most 10: 8 at 80x24 (1 header and 7 output lines). It is not drawn below
  12 rows. The goals pane shrinks with the editor.
- A jump into the open file moves the cursor. Lake prints a 1-based line and a 0-based
  column, as Lean messages do. A jump to another file only shows
  `build i/n: file:line:col (not the open file)`. Opening the other file was a stretch
  goal and is not done.
- Unsaved edits are not built. The panel says so, and Ctrl-S first is up to the user.

## Side effect: repo files are inside IDEIL's own workspace

`tests/fixtures/*.lean` and `tests/engine/fixtures/*.lean` sit under the IDEIL
`lakefile.lean`, so they are now treated as files of the `ideil` package. For embedded,
`lake setup-file` runs on IDEIL's lakefile, which adds about 0.3 s to open. For external,
the server's cwd is the repo root. The pty tests copy fixtures to `/tmp` and are not
affected. All engine tests still agree with their `.expected` files.
