# WP5-B9: blueprint freshness (fingerprint, record, behaviour, measurements)

2026-11-10, B9. Spec: `docs/PLAN-5.md` §B9 and Eric's requirement ("a slick hashing function that tracked
the state of the site and the lean code in a way that knew what was up to date"). Code:
`Ideil/Project/BlueprintCache.lean` (fingerprint, records, verdict), `Ideil/UI/BlueprintFresh.lean` (types,
pure debounce / queue), `Ideil/UI/RunBlueprintFresh.lean` (reducer), `EngineBridge.startBlueprintBuild` /
`bpFinished` (build start / end), `c/ideil_gui_webeval.m` (page scripts). Status: `docs/status/WP5-B9.md`.
All state is IDEIL's; the forks are not involved (IDEIL only passes their generic `--reproducible` when the
project's VersoBlueprint has it), and sites built by upstream verso-blueprint work the same way.

## The fingerprint (exactly)

Inputs, all paths relative to the workspace root:

1. **Global**: `lean-toolchain`, `lake-manifest.json` (all package revisions, hence VersoBlueprint / verso /
   subverso), `.lake/package-overrides.json` if present, the root lakefile, the lakefile of every
   `"type": "path"` package of the manifest, the generator flags IDEIL passes (`--reproducible` or nothing),
   and a format tag (`ideil-b9-fingerprint-1`).
2. **Sources**: the generator file, found as `lake exe vbp build` finds it (`<Package>Main.lean`, `Main.lean`,
   `BlueprintMain.lean` that contain `def main` and `blueprintMain` / `PreviewManifest`, else the first root
   `.lean` file that does; IDEIL's detected `BlueprintMain.lean` / `VbpMain.lean` as a last resort), and the
   transitive closure of its imports **inside the workspace**: module `A.B` is `A/B.lean` under the root, a
   `srcDir` of the root lakefile, a path package directory or one of its `srcDir`s (first hit). Imports that
   resolve nowhere there (Mathlib, Verso, …) are covered by the manifest revision instead of their files.
   Headers are read by a small scanner (`parseImports`: `module`, `prelude`, `public` / `private` / `meta`
   `import [all] M`, comments; the header ends at the first other token).
3. Each file contributes `(path, ByteArray.hash of its bytes)`: 64-bit, the hash Lake's own trace files use
   (not SHA-256: collisions are irrelevant at this scale and it costs nothing to compute).

Outputs: `total` = hash of the format tag, the global inputs and every `(path, hash)` of the sources sorted by
path; `global` = the global inputs alone; `top` = generator + document module; `chapters` = for each workspace
import of the **document module** (the `X` of the generator's `%doc X`, else the generator), the hash of that
module's closure. Noperthedron: 66 files, 12 chapters (`Contents` imports); Rokicki: 19 files, 7 chapters.

**Prefilter**: every file's size and mtime (s, ns) are kept with its hash and its imports. A file whose size
and mtime are unchanged is not read; its hash and import list are reused. So an unchanged project costs one
`stat` per input and reads nothing (Noperthedron 200 stats incl. failed module lookups, 1 ms; Rokicki 64, 1 ms).
The stat cache lives in memory per process and is seeded from the record after a restart.

### Why source hashes, not Lake's traces / `.olean` hashes (deviation from PLAN §B9's preference)

Lake writes `.trace` / `.olean.hash` only when it builds. After an edit that has not been built yet (the case
that matters: "I changed a proof, is the blueprint stale?") they still describe the old file, so they cannot
answer the question before a build runs. The source bytes can, and with the prefilter they are just as cheap.

## The record and the verdict

The **record** of a project is the fingerprint the site was built from — taken when the build *starts*
(edits made during a build are therefore seen as stale afterwards) and saved when it exits 0 — plus the **site
stamp** (size + mtime of `-verso-data/blueprint-manifest.json`, which every build writes; `index.html` if
absent). `check` (pure part: `verdict`):

| Situation | Verdict |
|---|---|
| no `<site>/index.html` | `missing` |
| same `total`, same site stamp | `fresh` |
| the site changed since the record (or there is none) and is newer than every input | `fresh (adopted)`, recorded (a site built outside IDEIL, e.g. by `lake exe vbp build` on the command line) |
| no record and an input is newer than the site | `stale (all)` |
| `global` differs | `stale (all)`: toolchain, packages, lakefile or flags |
| `top` differs | `stale (all)`: generator or document module |
| chapters differ | `stale [those chapters]` |
| only an input outside every chapter differs | `stale (all)` |

Storage: one JSON file per project, `hex(hash(realpath)).json` (`Session.canonical`, so `/tmp/x` and
`/private/tmp/x` share it; no new `realPath` call site), in `IDEIL_BLUEPRINT_CACHE=<dir>` (`off`: memory only);
unset: `IDEIL_CONFIG=off` → memory only, `IDEIL_CONFIG=<file>` → `<its directory>/blueprint-cache/` (manual
isolated runs never touch `~/Library`), else `~/Library/Caches/ideil/blueprint/` (macOS), `$XDG_CACHE_HOME/
ideil/blueprint/` or `~/.cache/ideil/blueprint/`. Never under `~/.config/ideil`. The test executables set
`BlueprintCache.disabled`; the pty harness and `gui-drive.sh` set `IDEIL_BLUEPRINT_CACHE=off`; `bundle-app
--test` runs with `IDEIL_CONFIG=off`. Writes go to `<file>.tmp` and are renamed.

## What is and is not detected

Detected: any byte change in the generator, the document module, a chapter, any workspace Lean module those
import (also in path packages such as Noperthedron's `Noperthedron/`), a newly imported file, the toolchain,
the manifest (package bumps, `lake update`), lakefiles, package overrides, IDEIL's flags; a deleted site; a
site rebuilt outside IDEIL (adopted when newer than every input).

Not detected (documented limits): edits *inside* a git package checkout under `.lake/packages` without a
manifest change (e.g. hacking `.lake/packages/VersoBlueprint` in place: use a path override, which is
detected); environment variables or Lake options passed on another command line; a file restored with an old
mtime **and** a site adopted in between (adoption trusts mtimes); non-Lean assets a generator reads by path
(images, `.bib` files read at run time; Noperthedron's and Rokicki's are Lean modules). Touching a file without
changing it is not a change (it is re-read once: same hash).

F-12 (QA8-206, known limit): **a same-size edit whose mtime is restored** is not seen, even with no adoption in
between: the prefilter skips a file whose size and mtime (s, ns) both match the record, so its hash is never
recomputed. Tools that preserve times produce exactly this: `cp -p`, `rsync -t` / `-a`, `touch -r <old> <file>`,
`git stash` / checkout of a file whose recorded time happens to match, an editor that restores the time. Checked
by QA-2 on Rokicki (one letter's case changed, `touch -r` back: `ideil --blueprint-status` said `fresh`). The
remedy is **Blueprint: Rebuild (force)** (palette, Blueprint menu, the status item's menu), which builds without
consulting the fingerprint and records fresh hashes. Not changed in code: comparing the inode change time
(`ctime`, which no user tool can restore) would close the hole, but `Ideil.Rt.IO.stat` exposes no ctime today
and adding it to the C stat shim for this case alone is not worth the risk this round; noted for a later round.

## Behaviour

- (a) **Up to date**: Blueprint: Open serves and shows the existing site at once and asks for a check; the
  verdict is `fresh`, nothing else runs (no `vbp`, no `lake`; trace line `check fresh in N ms`). Blueprint:
  Build is fingerprint-aware too: the bridge computes the fingerprint before spawning and, when fresh, shows
  "The blueprint is up to date … nothing to build" in the Build panel without spawning (`skipped: fresh (no
  vbp)` in the trace).
- (b) **Stale**: the site is shown as it is; the status item says `▤ blueprint :<port> · rebuilding: Cayley,
  Main` (then `stale: …` while waiting / after a failure); the page gets a small banner injected by the viewer
  (`#ideil-bp-banner`, bottom right, click to hide); `lake exe vbp build --verbose [--reproducible]` runs in the
  background without popping up the Build panel. When it exits 0, the record is saved and every blueprint tab
  whose page bytes changed reloads: its URL (with the anchor) and `scrollX/Y` go into the page's
  `sessionStorage`, `location.reload()`, and on the next `done` the position is restored (again at 60 ms, 300 ms
  and after `document.fonts.ready`, since the page's own scripts re-flow formulas). Tabs on unchanged pages are
  not reloaded; their banner goes.
- (c) **Stale map**: the chapters from the import graph are shown in the status item and in its click menu
  (one row per stale chapter, Rebuild Now / Cancel Build, Rebuild (force), Open, the rebuild-on-save switch).
  **Deviation**: the reload decision uses the pages the build actually changed (the bridge hashes every
  `.html` before and after the build: 16 pages / 8.9 MB on Noperthedron) instead of predicting it from the
  chapter map. The prediction is coarse where it matters (Noperthedron's `CayleyMatrix.lean` is imported by
  all 8 Lean-backed chapters, yet a statement change there changed one page); the hashes are exact.
- (d) **Rebuild on save**: a save of a `.lean` / Lake file while the site is served schedules a check 2 s
  later (each save restarts the debounce); `stale` → background rebuild, `fresh` (an unrelated file) →
  nothing. A check due while a build runs is queued (one), run when the build ends; builds never overlap.
  Setting `blueprintAutoRebuild` (UI config, default on; Blueprint: Toggle Rebuild on Save).
- (e) **Cancel / quit**: the rebuild is an ordinary build-slot run: Build: Cancel ends it and its descendants
  (B1), the queue is dropped, the site is marked stale again; quit ends it as before. A failed rebuild keeps
  the last good site with a red `rebuild failed (exit N)` banner and status.
- (f) **Blueprint: Rebuild (force)** (palette, Blueprint menu, status menu): `BlueprintOp.buildForce`, no
  fingerprint check; queued when a build runs.
- (g) **Speed**: the fingerprint of an unchanged project takes 1 ms (Noperthedron, Rokicki), with nothing read.

## Generator flags investigated

- `--reproducible` (fork only; detected by the string `"--reproducible"` in the project's
  `VersoBlueprint/src/VersoBlueprint/VbpMain.lean`, `IDEIL_BLUEPRINT_REPRODUCIBLE=off` disables): **adopted**.
  Without it `index.html` carries the build time, so every rebuild changes the home page and its tab would
  reload for nothing (WP5-S3: it is the only difference between two builds). With it, a no-op rebuild changes
  0 pages (measured below: manifest whitespace → 0 pages on both projects).
- `--delay-html-multi` / `--resume-html-multi` (Verso): **not adopted**. They split traversal from emission
  (save the traversed document, emit later); the expensive parts of a blueprint build are Lake's no-op check,
  elaborating changed modules and loading the highlighted sources (2.5 s of a 10.6 s Noperthedron no-op), which
  both halves still pay. Traversal itself is 92 ms there. No measurable gain.
- **Avoiding the no-op build** (10.6 s Noperthedron, 14.7 s Rokicki on this machine): **done** by the
  fingerprint: Open, Build and rebuild-on-save run no `vbp` at all when the inputs are unchanged, and a change
  outside the generator's import closure (README, an unrelated Lean file) is not a change.

## Measured (M2 Ultra, APFS clones `/tmp/b9-noper`, `/tmp/b9-rok`; `/tmp/b9-logs/measure.py`)

Fingerprint = `ideil --blueprint-status` (files, stats, reads, compute ms); rebuild = `lake exe vbp build
--verbose --reproducible` wall time; pages = `.html` files whose bytes changed.

| Case | Noperthedron: verdict | fp | rebuild | pages | Rokicki: verdict | fp | rebuild | pages |
|---|---|---|---|---|---|---|---|---|
| unchanged open | fresh, no vbp | 1 ms, 0 read | — | — | fresh, no vbp | 1 ms, 0 read | — | — |
| touch (same bytes) | fresh | 1 ms, 1 read | — | — | fresh | 2 ms | — | — |
| unrelated file (README) | fresh | 1 ms | — | — | fresh | 1 ms | — | — |
| one chapter's text | stale [Cayley] | 2 ms | 27.0 s | 3 (chapter, `find/`, home) | stale [PartialSums] | 2 ms | 41.5 s | 3 |
| one Lean proof body (`CayleyMatrix.lean` / `RokickiConstant/PartialSums.lean`) | stale [8 chapters] | 2 ms | 34.7 s | 2 | stale [4 chapters] | 1 ms | 45.9 s | 3 |
| one Lean statement (same files) | stale [8 chapters] | 1 ms | 21.0 s | 1 | stale [4 chapters] | 1 ms | 20.3 s | 2 |
| `lake-manifest.json` (whitespace) | stale (all) | 1 ms | 11.9 s | 0 | stale (all) | 1 ms | 15.1 s | 0 |
| no-op `vbp build` (for reference) | — | — | 10.6 s | — | — | — | 14.7 s | — |

The proof-body edit was a comment line inside the `by` block (same proof, new source: Lake re-elaborates the
module and its dependants exactly as for any proof change); the statement edit added parentheses around the
statement. Times include Lake re-elaborating the edited module and everything importing it; another agent's
work ran on the machine at the same time (±30 %). First paint of an up-to-date open: see the status file.
