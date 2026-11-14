# Review RV-PV, reviewer AB: Provenance, Library and disk image

Reviewed: the main branch at `91db8396`, packages PV1, PV3, PV4, PV5, LB1, LB2, LB3, DM1, DM2, DM3, BP4c.
Lenses: behaviour and safety, evidence and structure. Runs were made in `/Users/eric/Github/IDEIL-wt-qa`
(head `91db8396`, built), under a scratch HOME (`scripts/home-isolate.sh`), with scratch files under
`/tmp/rev-rv-pv-*`. Nothing was built, fetched or downloaded; no GUI was started; no image was attached.

## Verdict

**Sound with changes.** The Library's fetch is well guarded, the removal paths are link-safe, the
disk-image script keeps every mount in a scratch folder and detaches on every exit, the book-page
gate is sound, and Verify This Build's manifest reader is bounded. One finding meets the brief's P1
definition ("a wrong result shown as right"), in the printed command's form only:
`ideil --verify-build <app>/` with a trailing slash, which shell completion produces, reports
"matches" (exit 0) for a build whose terminal editor was changed. The rest are minor (P3).

## Findings, most serious first

### AB1 (P1, ran). With a trailing slash, `ideil --verify-build` skips a changed terminal editor and says "matches"

- Where: `Ideil/Project/BuildVerify.lean:543`
  (`extraPaths := outputs.extra.map fun (n, _) => (app.parent.getD ".") / n`), fed by
  `Ideil/Cli.lean:75` (`| [_, a] => pure (some (System.FilePath.mk a))`, the argument as typed).
- What: Lean's `FilePath.parent` of `/x/IDEiL.app/` is `/x/IDEiL.app`, so the terminal editor is
  looked for *inside* the app. It is not found there, and the check reports "absent", which by design
  is not a difference.
- Scenario (ran): a test app from `tests/build/verify-build.sh fixture`, with one byte of the
  terminal editor `ideil` beside it flipped.
  - `ideil --verify-build /tmp/rev-rv-pv-vb/term/IDEiL.app`: exit 1, "Terminal editor differs",
    "ideil (beside the app): changed".
  - `ideil --verify-build /tmp/rev-rv-pv-vb/term/IDEiL.app/`: exit 0, "This build matches its build
    manifests.", "Terminal editor absent ideil is not beside the app".
- Consequence: a user who checks their installed app by typing the path with tab completion (zsh and
  bash both append `/` to a folder, and an `.app` is a folder) gets "matches" and a false "absent",
  while the terminal editor they run has been changed. A script that trusts the exit code passes too.
  The menu command is not affected, because it locates the app from the running program.
- Direction: normalise the app path inside `check`, so that both callers benefit (drop trailing
  separators, or resolve it once). Add the trailing-slash form to `tests/build/verify-build.sh` (the
  `term` variant) and to the stub test.
- Package: PV4.

### AB2 (P3, ran). An exception out of the manual's walk leaves Verify with no answer

- Where: `Ideil/Project/BuildVerify.lean:542`. The manual's `walk` is not in a `try`, unlike the
  app's walk at `:538`. The `codesign` spawn at `:478` is unguarded too.
  `Ideil/UI/App/Loop.lean:183` (`| .error _ => pure ()`) drops a job that threw.
- Scenario (ran): a test app with `chmod 000` on a folder inside `Contents/Resources/docs/html-multi`.
  `ideil --verify-build` prints `uncaught exception: permission denied (error code: 13)` and no
  report. The same fault in the app's own tree is reported cleanly ("This build could not be
  verified: permission denied …").
- Consequence: in both UIs the job's exception is dropped, so the dialog stays on "Checking the
  files…" until the user presses Cancel. No verdict and no reason are given.
- Direction: wrap the manual's walk (and the spawn) as the app's walk is wrapped, and turn any
  exception of the `verifyBuild` job into `error?`.
- Package: PV4.

### AB3 (P3, ran). The fetched repository's `lean-toolchain` can rewrite the Library's record

- Where: `Ideil/Project/Library.lean:337` reads the file with the unbounded `readFile`, although
  `Ideil.Rt.IO.readControl`, whose docstring names `lean-toolchain`, exists for exactly this.
  `:111-114` writes the value unescaped into the record (`KeyValue.render` only joins lines).
  `parseRecord` (`:117-126`) keeps the last value of a key. The page shows
  "In the Library: <commit> · … · <toolchain>" from the record (`Ideil/UI/Library.lean:147`).
- Scenario (ran with the toolchain's `lean` on a scratch file importing `Ideil.Project.Library`): a
  toolchain value `leanprover/lean4:v4.34.0\ncommit = 2222…` gives a record whose round trip reads
  commit `2222…` instead of the fetched `1111…`.
- Consequence: the repository the catalogue names, at whatever its default branch holds (Mathematics
  in Lean has no commit pin yet), decides which commit the page says is installed. A very large
  `lean-toolchain` is also read whole into memory. Display only: Update and Remove do not use these
  fields.
- Direction: read with `readControlText` and keep the first line only. Validate the record's values
  (commit: 40 hex digits; no control characters), or make the parser keep the first value of a key.
- Package: LB3.

### AB4 (P3, read). A download that never returns leaves a hidden partial folder that is never removed

- Where: `Ideil/Project/Library.lean:290-291, 315`.
- What: the partial folder `.<id>.partial-<ns>` is removed only when `fetchInto` returns a failure.
  Nothing sweeps old ones: not the scan, not a later fetch, and not quit, which does not cancel the
  fetch job (`libraryCancel` is the only caller of `Library.cancel`). The page does not show them,
  and Remove cannot reach them.
- Scenario: quit IDEiL, or crash it, during Get of a book. The folder (up to the book's size, about
  70 MB) stays in `~/Library/Caches/ideil/library`. Each interrupted download adds another.
- Consequence: disk space lost without the user knowing. The docstring of `fetchInto` ("Nothing in
  `d` changes unless the whole fetch succeeded") does not hold for this case.
- Direction: at scan or fetch start, remove partial folders that no running fetch owns (with
  `removeAll`). Or stop git and remove the folder on quit.
- Package: LB3.

### AB5 (P3, read). Update and Remove promise the Trash even when the files are deleted for good

- Where: `Ideil/UI/RunLibrary.lean:54-65` (both dialogs always say "goes to the Trash");
  `Ideil/Project/Library.lean:279-287` (`trashOrRemove` deletes with `removeAll` when there is no
  Trash).
- Scenario: `IDEIL_TRASH=off`. Update of a book the user worked in deletes the old copy, with the
  user's changes, for good, while the dialog said it goes to the Trash. The Explorer's Delete
  changes its wording in this case (FX5); the Library does not.
- A second, smaller point: Update (`:346-347`) and Remove (`:381`) drop the folder's trust record
  before the move. When the move then fails, the message says "nothing changed", but the trust is
  gone. That fails safe, but the message is untrue.
- Direction: pass whether a Trash is available into the two dialogs and word them as the Explorer
  does. Drop the trust record only after the move succeeded.
- Package: LB3.

### AB6 (P3, ran). The layout reader's "never another exception" does not hold

- Where: `scripts/dmg-layout-read.py:236-242`. An `icvp` record of a type other than `blob` is
  stored as a tuple (`:240`), and then `.get` is called on it (`:241-242`).
- Scenario (ran): a file written by `dmg-layout.py --out`, with the `vSrn long` record renamed
  `icvp`. The reader raises `AttributeError: 'tuple' object has no attribute 'get'` and exits 1 (the
  "check failed" status, not 2 "unreadable"), with a traceback. The fixed-seed fuzz
  (`tests/build/dmg_layout_test.py:293-311`) never produces this shape.
- Consequence: small. `dmg-build.sh check` still fails closed. The docstring and the test claim more
  than the code holds.
- Direction: accept `bwsp` and `icvp` only as blobs (raise `StoreError` otherwise), make `bounds()`
  check that its argument is a string, and add the case to `crafted()`.
- Package: DM1.

### AB7 (P3, read). The excerpt's staleness check misses a declaration that grew at its end

- Where: `manual/Manual/Meta/Excerpt.lean:89-97`; `manual/Manual/Meta/Checks.lean:175-177`.
- What: the check uses the range stored in the highlighted JSON (`d.range`), and "contains". The
  JSON is the file that may be stale.
  - Lines added at the end of a declaration (a new field or constructor) leave the old range
    covering an unchanged prefix, so the old excerpt passes.
  - A command without a range skips the check silently.
- Consequence: only when the manual is built without `scripts/docs-build.sh`, which refreshes the
  facets first. The decision file's "an excerpt cannot go stale" claims more than the check gives.
  The ratchet is unrelated: it counts plain spans and never looks at excerpts.
- Direction: compare against the environment's current range (`findDeclarationRanges?`, already read
  for `pos?`), requiring the source at that range to equal the command after its leading blank lines.
  Fail when the JSON has no range.
- Package: PV1.

### AB8 (P3, read). Lean quality in new pure and near-pure code

- `Ideil/Project/BuildVerify.lean:341-349`: `findSpec?`, "the specification `find?` is tested
  against", uses two `while` loops in pure code. STYLE forbids `while` in new pure code, and a
  specification that a proof cannot unfold defeats its purpose.
- `BuildVerify.walk` (`:402`) and `Library.sizeOf` (`Ideil/Project/Library.lean:268`) are `partial`
  although each carries a depth bound: `termination_by maxWalkDepth - depth` and structural
  recursion on `depth` are within reach.
- `scanJson` and `firstNewline` index with `b[i]!` inside `for i in [0:b.size]`, where
  `for h : i in` gives checked access.
- Packages: PV4, LB3.

### AB9 (P3, read). A second copy of the git filter read, with the opposite failure rule

- Where: `Ideil/Project/Library.lean:251-264` (`guardedGit`) repeats `Git.git`'s filter read
  (`Ideil/Project/Git.lean:162-172`).
- What: the Library's copy proceeds with no filter switched off on any non-zero exit, including a
  failed read. `Git.git` makes no call unless the exit is 0 or 1.
- Consequence: none today, because the repository is IDEiL's own fresh one. The copies will drift.
- Direction: one helper returning the filters or a refusal, with the runner as a parameter.
- Package: LB3.

## The track's questions, answered

- **Library catalogue as data.**
  - Ids are `[a-z0-9-]` and never start with `-`.
  - Refs are ASCII letters, digits and `._/-`, with no leading `-` and no `..`; `:`, `+` and `@` are
    impossible, so no refspec can write a local ref.
  - Sources are `https://` or `file:///` only.
  - A `get` row without a licence becomes a link.
  - The bundle copy is the catalogue in use. The other places it is looked for are beside the
    executable, and only the user can write there.
- **Fetch.**
  - `git init --template=` gives no hooks.
  - `protocol.allow=never` is set, with only the source's protocol allowed (https, or file).
  - `core.hooksPath=/dev/null` and `core.symlinks=false`; submodules are off.
  - `--depth 1 --no-tags`, and `--end-of-options` before the source and the ref.
  - The repository's own filters are switched off; the user's global ones, such as a large-file
    extension's, stay on by design (TR2).
  - `GIT_TERMINAL_PROMPT=0`, and the repository-choosing variables are cleared.
  - Nothing fetched during this review.
- **Partial folder.** It is renamed into place only after the whole fetch succeeded; leftovers:
  AB4.
- **Update and Remove.** They move the folder to the Trash, or remove it with FX5's descriptor-based
  `removeAll`, which never follows a link. Wording: AB5.
- **Trust.** The prompt asks for exactly the new folder's restricted subjects (`libraryTrustChecked`).
- **Cancel.** It ends git's whole tree (`killTree` → `stopTree`); a zombie's pid cannot be reused
  before `wait`.
- **Licence dialog.** It starts on Cancel.
- **Books.**
  - `books-build.sh` fetches only with `--fetch` and checks the pinned commit.
  - It does execute the books' own generators at build time; that is inherent and documented.
  - The documentation server's book list is its mounts, and `Serve.start` reuses a server only for
    identical mounts.
  - `WebSource.inBook` refuses `.` and `..`, also percent-encoded.
  - `Serve` forbids `..` after decoding and reads only inside the mount's real root.
  - A blueprint page cannot pass as a book page.
  - `Url.percentEncode` escapes everything but RFC 3986's unreserved ASCII, so a link cannot break
    its HTML attribute.
- **Provenance.**
  - The Lean normalisation equals the reference script's: the cut at `dataoff`, the four fields
    zeroed, the slot reset.
  - The Lean checker is stricter: links are reported, not followed, and the load-command walk is
    bounded.
  - Manifests are read with bounds.
  - No path from a manifest is opened, except the validated terminal-editor name beside the app.
  - raylib is pinned by hash, with a drift check against the configured prefix.
  - A "matches" for a differing bundle: AB1. Probed and correctly reported (ran):
    - bytes appended after a program's signature (caught by `codesign --strict`, though the
      Programs line reads "matches");
    - an extra file in `_CodeSignature/`;
    - the manual replaced by a link;
    - a flipped byte, a missing file, an extra file.
  - Not a finding, by design: an app changed and re-signed ad hoc, with BUILD-OUTPUTS.json rewritten,
    passes. Any self-check can be defeated by patching the checker, and the identity does not name
    the outputs.
- **Generator.**
  - It is built offline unless `--fetch` (Lake with `GIT_ALLOW_PROTOCOL=file` and `--no-cache`).
  - Generation checks trust before anything runs; the project's own `vbp` is reached only in a
    trusted folder.
  - No licence question beyond the three the package flagged.
- **Disk image.**
  - Every attach uses `-nobrowse -noautoopen` and a mount point under the scratch folder, which must
    lie under `/tmp`.
  - The EXIT trap detaches, then removes the scratch (never while mounted); the trap is not
    inherited by command substitutions.
  - No Finder scripting and no `open`; paths are quoted.
  - The test checks that a failing step leaves nothing attached.
  - `bundle-app.sh --test --dmg` is refused before anything is built.
  - The writer and the reader share no code (standard library only).
- **Tests and tooling.**
  - No Library test reaches `/usr/bin/trash`: each passes a scratch Trash or `off`, and the GUI flow
    sets `IDEIL_TRASH=off` and a scratch Library folder.
  - The cancel test kills only its own uniquely marked processes.
  - verify-build.sh and the stub fixture sign only scratch copies.

## Claims confirmed by running (QA copy at `91db8396`)

- Stub units, `IDEIL_TEST_UNITS=…` on `ideil-gui-test`: 163 passed, 0 failed.
  - LeanTests.Library: 48 checks, as LB3 states.
  - BuildVerifyTests: 47, as PV4 states.
  - LeanTests.SiteGenerator: 19, as BP4c states.
  - LeanTests.DocsBooks: 23.
  - Books: 26 (LB1 reported 23; a later package added checks).
- `tests/build/verify-build.sh`: PASS, with 31 result lines (PV4 says 33).
- Verify This Build reports each of these as a difference: appended bytes after a signature, an extra
  file in `_CodeSignature`, the manual as a link, a changed terminal editor (without the trailing
  slash). An unreadable folder in the app's own tree gives a clean "could not be verified".
- The DM1 writer's file reads back through the independent reader.

## Claims confirmed by reading

- LB3: the fetch guards and the order of the git calls; the rename only on success; link-safe
  removal; the trust prompt for the new folder; Cancel through `stopTree`; the licence dialog's
  default.
- LB1 and LB2: the book-page gate; the mounts; the server's path rules; the link encoder; the books
  fetched only on `--fetch`, at the pinned commit.
- PV3: the normalisation matches PV4's; `inputs` in the identity; the raylib pin and drift check.
- PV4: the manifest reader's bounds; the walk without links; the report's verdict computed from
  problem counts, so a group line overwritten to "absent" cannot turn the headline into "matches".
- DM3: the scratch, attach and trap rules, and the test of the failure path.
- DM1: no shared code.
- BP4c: trust before generation; offline fill.
- PV1: the ratchet's gate and self-test.

## Not confirmed (needs a bundle, a GUI run or a build)

- Provenance PASS on the product bundles, and `build-manifest.py paths` on shipped binaries. Settled
  by `bash scripts/bundle-app.sh --provenance-only` on a fresh product bundle.
- `licence_problems` and `books_problems` with their planted faults, and the bundle-books and
  bundle-codesite GUI flows.
- `tests/build/rebuild-compare.sh` (a second full build).
- DM3's full `--dmg` run, and `tests/build/dmg_build_test.py` / `dmg_layout_test.py`. I did not run
  them because they attach images; that is the QA pass's job.
- The Reference's shipped fonts against LB2's notices: neither checkout holds a built Reference.
- Sizes and timings in the decision files.
- `-ffile-prefix-map`'s effect on the objects.
- `t1b.sh library` and `books`.

## Not covered

- DM2's drawing code beyond its file writes.
- PV5.
- LB1's `BookLinks` insertion logic (only its encoder was read).
- PV1's `{file}`, `{env}` and `{cfun}` role checks, and the `docs-build.sh` changes.
- `identity.sh` (dirty flag, `srclinks`), `tests/build/provenance.sh` and the `product-check.sh`
  changes.
- The Library's pixel page, mouse and wheel.
- The terminal UI's pty test of Verify This Build.
- FX-TR1's link-source tests (outside this track).

## Cleanup

- Removed: the scratch folders `/tmp/rev-rv-pv-*`, and the two scratch homes this review created by
  name.
- Left: the scratch homes created by the test script's own `home-isolate.sh` (`/tmp/ideil-home.*`,
  names unknown, tiny). The harness's daily sweep removes them.
- No process or mounted image was left.
