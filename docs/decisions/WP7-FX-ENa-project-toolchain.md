# WP7-FX-ENa: which program runs for a project, and what its files can do before trust

Status: accepted (round 7, package FX-ENa). Inputs: the independent review RV-EN of the Engine track
(findings A1, B7, B1, A4, A2, A3, A9, A10, B5, B4, A16), EN2's routes (`WP7-EN2-lsp-client.md`), EN4's
elan reading (`WP7-EN4-other-toolchains.md`), EN9's shared-runtime worker
(`WP7-EN9-shared-runtime-worker.md`).

## The rule

Lake never runs under a toolchain other than the project's, whichever path starts it. Lean's file worker
runs `lake setup-file` with the `lake` beside it whenever a lakefile is in the server's working directory,
so the working directory decides as much as the program does:

- the server runs in the project root only on the project's own toolchain (routes `own`, `beam`,
  `plain`) and only when no dependency is missing (`Engines.serverCwd`); otherwise in `/`;
- `Setup.lakeFor` throws `Workspace.toolchainProblem?`'s message, so every Lake lookup (and the
  extractor's plugin question) refuses a toolchain that cannot be used; builds already refused it;
- every server, Lake lookup and build gets its toolchain's environment (`Workspace.toolchainEnv`):
  `LEAN_SYSROOT` that toolchain's root, and `LEAN_WORKER_PATH`, `LAKE`, `LAKE_HOME`,
  `LAKE_OVERRIDE_LEAN`, `LEAN`, `LEAN_GITHASH`, `LEAN_PATH`, `LEAN_SRC_PATH` unset (the server gets
  Lake's search paths when it has them);
- nothing on the engine path is looked up on `PATH` (`Engines.ownLean`).

Places read for the same rule and left as they were: the builds and the blueprint build
(`Build.startWith`, `startBlueprint`: they refuse on `toolchainProblem?`), the extractor's script route
(the project's installed toolchain by full path, with `LEAN_SYSROOT` and `LEAN_PATH` set), the embedded
and supervised engines (no Lake of their own; their setup goes through `lakeFor`), the kernel check (in
process, no Lake), the code-site generator (no Lake).

## Alternatives

1. **Route `missing`: start nothing** (as route `unresolved` does) instead of IDEiL's server in `/`.
   Starting it keeps what the user can still do: a file that imports nothing from the project is checked
   (by Lean 4.35.0), and a file that does sees one clear import error beside the warning. Starting
   nothing would leave every file without diagnostics, and the brief's test (the import error reported)
   would have nothing to report. Route `unresolved` (no `lean-toolchain`, elan names nothing usable)
   keeps EN4's choice of starting nothing.
2. **Unset `LEAN_SYSROOT` for the server** instead of setting it: Lean's watchdog then starts workers
   from its own path, which is the same toolchain. Setting it names the toolchain explicitly, as the
   extractor's script route already does, and is what the reviewers proposed.
3. **The launcher unsets the DYLD_ variables itself and re-executes**: dyld reads them at launch, so the
   launcher can only refuse; IDEiL starts it without them (`SharedRuntime.loaderEnv`), and the launcher
   refuses any `DYLD_` variable rather than a list of four (a list can miss one; a run with
   `DYLD_PRINT_LIBRARIES` set is refused too, which is harmless).
4. **Keep `find?` resolving the toolchain for every caller**, now that its reads are bounded: the trust
   check needs only the root, and a crafted file it never reads cannot cost anything; `find?
   (toolchain := false)` returns `ToolchainOrigin.notRead`, which every use of the toolchain refuses.
5. **One resolver**: the project's own `lean-toolchain` goes through the same `ElanToolchain.resolve`
   as elan's default (short form, channel, linked name), so the route, the builds' `lake`, the tag and
   the problem all see one name.

## Defaults taken, pending the owner's review

1. **A `lean-toolchain` naming a toolchain that is not installed**: the external engine checks the file
   with IDEiL's Lean 4.35.0 outside the project (in `/`), with the warning "toolchain v4.99.0 is not
   installed (install it with `elan toolchain install v4.99.0`; IDEiL does not install toolchains): IDEiL
   checks this file with its own Lean 4.35.0 outside the project, so imports from the project are not
   found and nothing of the project is built". VS Code's Lean extension in that case asks elan, which
   installs the toolchain; IDEiL never installs one.
2. **An empty, malformed or unread `lean-toolchain` is route `missing`** (before: an empty one was route
   `own`, IDEiL's server in the root, whose Lake built the project with 4.35.0 while the builds refused
   it). IDEiL's own engines (embedded, supervised) still run there, without Lake, as before.
3. **Control files are read only when they are regular files, not through a symbolic link**: a project
   whose `lean-toolchain` is a link gets route `missing` with "… is a symbolic link"; a link as elan's
   `settings.toml` reads as no settings; a linked lakefile gives the folder's name as the package name;
   a linked `lake-manifest.json` counts as none for the path-package check. elan follows links; the
   alternative is to follow a link whose target is a regular file inside the repository.
4. **A `lean-toolchain` above a project that is there but not read** (a FIFO, a link, too large) stops
   elan's walk with that reason: no engine and no build (`unresolved`), as elan itself could not read it.
5. **Size limits**: `lean-toolchain` 4 KiB, elan's `settings.toml` 64 KiB (refused above), a lakefile
   64 KiB for the package name (read up to the limit), `lake-manifest.json` 1 MiB for the path-package
   check (counts as none above).
6. **IDEiL's toolchain not found**: the external engine does not start (the message says what is missing
   and how to install it) instead of running a `lean` from `PATH`.
7. **A missing toolchain's warning wins over the missing dependencies' warning** when both apply (the
   server runs in `/` either way).
8. **The engine suite fails, not skips, when the suite's toolchain is not installed** (`engine tests: the
   suite's toolchain … is not installed`): nothing in it can run without that toolchain, and a bare `lake`
   would be elan's proxy.
