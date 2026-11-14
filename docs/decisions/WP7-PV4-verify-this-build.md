# WP7-PV4: Verify This Build

PLAN-7 section 3.7 (PV4); the manifests of PV3 (`docs/decisions/WP7-PV3-build-manifests.md`, "Notes for
Verify This Build"); the owner's decision 77 (the toolchain's runtime is the engine's own check, EN9).

## Decision

- **One check, in Lean, two ways to run it.** `Ideil.Project.BuildVerify.check` re-hashes an app against
  `BUILD-INPUTS.json` and `BUILD-OUTPUTS.json` by the rules of `scripts/build-manifest.py check` (the
  reference). **Help: Verify This Build** runs it in both UIs as a shell job (`AppJob.verifyBuild`, a
  dedicated task; progress at most every 100 ms; a cancel flag read between files) and shows a dialog:
  progress with **Cancel** (Esc), then the report. `ideil --verify-build [APP]` prints the same report
  and exits 0 or 1. No Python and no test hook: the product runs the same code; tests drive it on a test
  app through the printed command, the pty runner and the stub suite.
- **The report has seven groups**: Source (src/MANIFEST's hash = `source.manifest_sha256` = the identity's
  `source`; each listed file), Build record (BUILD-INPUTS.json's hash = `inputs_sha256` = the identity's
  `inputs`), Programs (Mach-O files, normalised), Other files, Manual (the tree hash), Terminal editor
  (`extra.ideil` beside the app) and Signature (`/usr/bin/codesign --verify --deep --strict`). Each says
  matches, differs or absent, with its first problem in the dialog and every problem (up to 200 a group,
  the rest counted) in the printed form. One line says the toolchain's runtime is not in the app and is
  checked by the engine when it starts; the manual's This Build page links that section.
- **Untrusted input.** A manifest is read only below 64 MiB, after a byte scan that refuses nesting deeper
  than 16, fractions, exponents and numbers longer than 20 digits (Lean's JSON parser would otherwise
  recurse or build `10^999999999`); at most 200,000 entries; every path relative with no empty, `.` or `..`
  part and no control character; every extra name a plain file name; every hash 64 hex digits. A
  manifest that breaks a rule is "damaged" with the rule named. **The check never opens a path a
  manifest names**: it walks the app with `lstat` (never through a link; a link, a special file or a
  folder deeper than 32 is reported, not read) and looks each walked file up in the manifest. The
  terminal editor is read from beside the app by its validated name.
- **Hashing.** CommonCrypto through `c/ideil_rtcheck.c` (the file EN9 added for the runtime check):
  `sha256File` for plain files, a new `sha256Bytes` for a program's normalised bytes; the identity slot is
  found with a new `bytesFind` (the C library's `memmem`). The marker is read from the program's own
  slot (`Ideil.identitySlot`), never written as a literal, which would be a second slot in the binary.
- **The app is located** from the running program: `X.app` around `Contents/MacOS/<exe>`, else an
  `IDEiL.app` beside the program (the terminal editor beside the app it was built with); otherwise "this
  program is not part of an app".
- **Two-folder rebuild**: `tests/build/rebuild-compare.sh` clones HEAD into a scratch folder (local, no
  network) with this checkout's Lake packages and lean4lean copied without their build folders, builds
  the shipped targets there under a scratch `HOME`, builds them here and compares the normalised hashes,
  naming each difference; `--compare A B` compares two build folders. A full build: it runs in the
  end-of-round batch.

## Measured (shared machine, load 12-19)

| App | Files | Bytes hashed | `ideil --verify-build`, warm | cold | `build-manifest.py check` |
|---|---|---|---|---|---|
| test bundle, no manual or books | 555 + ideil | 405 MB app + 215 MB ideil | 1.20 s (1.02 s user) | 2.89 s | n.m. |
| the same with the Reference (864 files) and the manual (765) | 2,185 | 886 MB normalised | 1.45 s (1.25 s user) | 3.21 s | 0.90 s (no signature check; `codesign --verify` alone 0.38 s) |

In the terminal editor on the full-size app the dialog redrew six times during the 1.5 s check (0 → 3
→ 4 → 777 of 2,185 files, then "Checking the signature…"): the check runs beside the frame loop.
Before `bytesFind`, a Lean loop over the 215 MB terminal editor took 2.8 s of the check's user time; with
`memmem` the whole check of the small app took 0.30 s user.

## Alternatives

1. *A report tab (read-only document) instead of a dialog.* It would keep the report open beside the code,
   but the check is short and its answer is one verdict; a dialog with Cancel is the shared surface both
   UIs already draw, and the printed form keeps the full list. Chosen: the dialog.
2. *Hash in Lean.* A Lean sha256 over 900 MB costs seconds (EN9 measured the same for 170 MB); the C shim
   already exists. Chosen: CommonCrypto.
3. *Open each path the manifest names (after checking it).* Every check of a path is then a guard against
   a hostile manifest; walking the app and looking walked paths up makes a hostile path harmless by
   construction. Chosen: the walk.
4. *Follow symbolic links as the reference does (it hashes a link's target).* A link in a signed app is
   unusual and following it would read outside the app. Chosen: report it, not follow it (stricter than
   the reference).
5. *Name the changed manual page.* BUILD-OUTPUTS.json records the manual as one tree hash, so the check
   can only say the manual differs. A per-file list would need a manifest field (noted for the owner of
   `scripts/bundle-app.sh` and `scripts/build-manifest.py`); not added here.
6. *Verify the signature with Security.framework.* New native code for what `codesign` already answers.
   Chosen: `/usr/bin/codesign` (a system tool on IDEiL's own app: effect `tool`, allowed in restricted
   mode).

## Defaults taken, pending the owner's review

1. **The result is a modal dialog** (progress with Cancel, then the report with Close), in both UIs; the
   message line keeps the short verdict. VS Code has no such command; its long tasks show a progress
   notification with Cancel.
2. **Help ▸ Verify This Build sits just above About IDEiL** (after the separator), in the macOS bar and
   the terminal's menu; the macOS About panel is AppKit's and cannot run it.
3. **A symbolic link inside the app is a difference** (not followed), stricter than the reference.
4. **No terminal editor beside the app is "absent", not a difference** (an app copied to
   /Applications alone is whole).
5. **The dialog names the toolchain line and points at Help ▸ Documentation ▸ This Build**; the link to
   the engine's section is on that page (a dialog holds no links).
6. **A changed manual page is reported as "the manual differs"** without its name, until the manifest
   records the manual's files one by one.

## References

- `Ideil/Project/BuildVerify.lean`, `Ideil/UI/VerifyBuild.lean`, `Ideil/UI/RunVerify.lean`,
  `c/ideil_rtcheck.c`, `Ideil/Cli.lean` (`--verify-build`).
- Tests: `LeanTests/BuildVerify.lean` (stub), `tests/build/verify-build.sh`,
  `tests/pty/test_verify_build.py`, fuzz targets `build-manifest` and `build-normalise`
  (`LeanTests/Fuzz/Manifest.lean`), accept.sh row `verify-build`; `tests/build/rebuild-compare.sh`.
