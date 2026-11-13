# WP7-BP7: leanblueprint folders, honest build messages, the named import warning

Status: accepted (round 7, package BP7), from `docs/PLAN-7.md` §3.4 BP7 (SCALE-PNT-6 and -8).
Evidence: `docs/status/WP7-BP7.md`.

## 1. What counts as a Verso blueprint, and what as a LaTeX one

**Chosen: a Verso blueprint is a generator file at the root (`BlueprintMain.lean`,
`VbpMain.lean`) or `VersoBlueprint` in `lake-manifest.json` (`Ideil.Project.versoMarker?`); a
`blueprint/` folder alone is not one.** A `blueprint/` folder in leanblueprint's layout (one of
`web.tex`, `plastex.cfg`, `content.tex` in `blueprint/src/` or the folder itself, else a `\lean{…}`
macro in one of its first 64 TeX files) is a LaTeX blueprint (`latexBlueprintAt?`), recorded
separately so a project can have both.

- `lake exe vbp` cannot run without VersoBlueprint in the manifest, so a `blueprint/` folder alone
  never made a buildable Verso blueprint; counting it only produced `unknown executable vbp`.
- Rokicki (generator file at the root, Verso chapters in `blueprint/`) and Noperthedron (manifest)
  keep their detection; BP4's `CodeSite.versoBlueprint` now calls the same rule, so the reducer
  and the shell cannot disagree.
- Rejected: keeping `blueprint/` as a Verso marker and excluding leanblueprint's layout. An empty
  or unknown `blueprint/` folder would still send Build to `lake exe vbp`.
- The detection only reads files, so it runs in a restricted folder too (the messages can say what
  the folder has before the trust prompt is answered).

## 2. Where the import warning learns the module and the target

**Chosen: the file's own header (Lean's `parseImports'`, the parser Lake uses) checked against the
`.olean` files of the project's and the toolchain's library directories, then Lake's own
`✖ … Building M` lines; the default target read from the lakefile text (`DefaultTarget`), never by
running Lake.**

- Lake's `--no-build` report lists the leaves of the out-of-date graph (on PrimeNumberTheoremAnd
  it named `KLN`, `ZetaAppendix` and LeanCert modules for a file whose direct import was the
  unbuilt one), so it is the fallback, not the first choice: the file's direct import is what the
  user sees in the header and what `lake build <Module>` should name.
- Asking Lake for its default targets would add a Lake run (about a second, more under load) to
  every warning, also on the late check path behind a quick start. The lakefile forms in use
  (`defaultTargets`, `[[lean_lib]]` with `roots` / `globs`, `@[default_target] lean_lib … where
  roots := … globs := …`) are read directly; anything unrecognised gives "not known".
- "Not known", and a module of a dependency package, get the explicit `lake build <Module>`: it is
  right in every case, while F7 is offered only when the module is certainly in what a plain
  `lake build` builds.

## Defaults taken, pending the owner's review

- **Blueprint: Build and Rebuild (force) on a LaTeX blueprint** say the leanblueprint message
  first and then generate the site from the compiled code (BP4's behaviour for a project without a
  Verso blueprint); the plan's text ("says … IDEiL does not build it and, once BP4 lands, offers the
  generated site") is read as generating it, as BP4 read "offers" for Open.
- **Blueprint: Build and Serve without a Verso blueprint** serves the generated site in process
  (generated first when there is none), where it used to run `lake exe vbp build --serve`.
- **The restricted case**: the trust prompt opens first and its first line says that the project
  has a LaTeX blueprint IDEiL does not build; after **Trust** the kept command runs.
- **The warning's wording**: `imports not built: A.B; run build (F7)` inside the default target,
  `imports not built: A.C is outside the default target; run lake build A.C` outside it,
  `imports not built: D.E; run lake build D.E` for a dependency's module or an unreadable
  lakefile. The key name stays `F7`, as the existing warning had it.
- **The status line**: a failed run with no parsed error quotes its last `error:` line (Lake's
  closing `error: build failed` only when there is no other), else its last output line, cut at
  120 characters.
