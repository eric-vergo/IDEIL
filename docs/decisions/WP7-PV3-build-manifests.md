# WP7-PV3: build manifests in every bundle; the manual's Source links at the build commit

PLAN-7 section 3.7 (PV3), SECURITY S-13, the owner's decision 60; research in
`docs/research/round7/DOCS-CODE-PROVENANCE-BUILDS.md`.

## Decision

- **Two manifests in `IDEiL.app/Contents/Resources/`**, written by `scripts/build-manifest.py`
  (called from `scripts/identity.sh source` and `scripts/bundle-app.sh`), as sorted, indented
  JSON:
  - `BUILD-INPUTS.json` (`ideil-build-inputs/1`): `version`, `flavour` (`product` or `test`),
    `source` (`commit`, `tree`, `dirty`, `manifest_sha256` = the sha256 of `src/MANIFEST`'s entry
    lines, `manual_source_links`), `toolchain` (`name`, `lean --version`, sha256 of `bin/lean`,
    `bin/lake`, `bin/clang`, `bin/ld64.lld`, `lib/lean/libleanrt.a`, `include/lean/lean.h`),
    `lake_manifest_sha256`, `vendored` (lean4lean commit and patch hash; KaTeX, Codicons, the VS
    Code theme and the licence texts as tree hashes), `raylib` (prefix, version, the pinned files'
    sha256, `pinned`), `compiler` (`cc`, the toolchain's clang and lld, `ld -v`), `sdk` (the SDK the
    GUI was linked against, read from its link response file, its version and the hash of its
    `SDKSettings.json`), `manual` (the docs build's fingerprint and `manual/lake-manifest.json`'s
    hash, or `null` with `--no-docs`), `settings` (`SOURCE_DATE_EPOCH`, `signing` ad-hoc or named,
    `MACOSX_DEPLOYMENT_TARGET`, `SDKROOT`, `RAYLIB_PREFIX`), `host` (macOS version and build, CPU,
    architecture).
  - `BUILD-OUTPUTS.json` (`ideil-build-outputs/1`): `inputs_sha256`, `files` (every file of the
    bundle but `_CodeSignature/`, the manual and the manifest itself: `sha256`, `bytes`, `macho`),
    `manual` (file count and tree hash of `docs/html-multi`), `extra` (the terminal editor
    `<out>/ideil`), and the normalisation in words.
- **Normalisation of a Mach-O file**: the bytes before the code signature (`LC_CODE_SIGNATURE`'s
  `dataoff`), with that command's `dataoff` and `datasize` and `__LINKEDIT`'s `vmsize` and
  `filesize` set to zero, and the 240 bytes after `@ideil-identity@` set to `#`. The linker's
  ad-hoc signature, `codesign`'s and a stamped identity all give the same hash (measured: the
  linker-signed `ideil-product` and a re-signed copy, 8bd4d912…), so the bundle's executables hash
  like `.lake/build/bin`'s, which `bundle-app.sh` checks (`check --same`).
- **The identity names the inputs**: `<version> (commit …, source …, inputs <12 hex>, Lean …,
  <date>)`, `inputs` the hash of `BUILD-INPUTS.json`. `source` keeps its meaning (and
  `identity.sh verify` its check).
- **Order in `bundle-app.sh`**: the input manifest with the source; the identity stamped into the
  pages and binaries; the Source links rewritten; the product check; `BUILD-OUTPUTS.json`; then the
  signature, which seals both manifests; then `build-manifest.py check` of the signed bundle and the
  path check. `--test` repeats them and requires `flavour: test`; `--provenance-only` runs them on
  an existing bundle (accept.sh row `provenance`, both bundles).
- **Dirty**: a tracked file differs from `HEAD`, or a file of the shipped source is untracked
  (before, only the first counted, so a new untracked module shipped under a clean commit).
- **Source links (decision 60)**: the manual is generated once with `<repository>/blob/main`
  (`manual/Main.lean`, PV5), and `identity.sh srclinks` rewrites the bundle's copy: the meta tag
  `ideil-source-url` and every link with that prefix become `<repository>/blob/<40-digit commit>`.
  `manual/_out` is never rewritten, so a local docs build links `main`.
- **No home path**: `-ffile-prefix-map=<toolchain>=/lean` for the Lean-generated C
  (`leancPrefixMap`, as `weakLeancArgs`), beside the shims' `prefixMap`; `build-manifest.py paths`
  refuses a shipped binary holding a `/Users/` string that the toolchain's `lib/lean/*.a` do not
  hold; manifest values are written relative to the tree or as `~/…`, and `check` refuses
  `/Users/`, the home folder or the account name as a path part.
- **raylib pinned** in `lakefile.lean` (`raylibPin`: version 6.2 and the sha256 of `libraylib.a`
  and the four headers). `CFlags.raylib` runs `raylibCheck` before any of the GUI's raylib objects
  is compiled, so `lake build ideil-gui` (and `-product`) fails on another bottle, naming each
  difference; `lake build raylib_pin` runs the check alone.

## Alternatives

1. *Generate the bundle's manual a second time with `IDEIL_MANUAL_SOURCE_URL=<repo>/blob/<commit>`*
   (the hook PV5 left). Either it writes into `manual/_out`, whose freshness fingerprint does not
   see the variable (a later local build would be "fresh" with commit links), or into a second
   output folder at the cost of a second generation of every page. Rejected for the rewrite of the
   bundle's copy, which touches only the two places the generator writes the address (and any
   link with that prefix) and is checked against the manifest.
2. *Replace the identity's `source` by the inputs hash* (the research's suggestion). It would change
   what `source` means and what `identity.sh verify` checks; an added field keeps both.
3. *Normalise with `codesign --remove-signature`.* The result still differs between the linker's
   signature and `codesign`'s (`__LINKEDIT`'s `vmsize` is left as each signer set it), and a
   re-signed ad-hoc copy differs too; the structural cut is the same for any signer and is short
   enough to port to Lean (PV4).
4. *Patch the Lean release's `/Users/runner/work/lean4/…` strings out of the binaries*, to have no
   `/Users/` at all. They name the Lean project's CI runner, not the builder, are the same for
   every build with this toolchain, and patching would make the shipped bytes differ from the
   link's. Rejected; the check allows exactly the toolchain's own strings.
5. *Check raylib at configuration time (`run_io` in `guiLinkArgs`).* Every Lake command, the plain
   library and the tests too, would fail on a machine without the pinned raylib. Rejected for the
   check in the raylib flag group, which only the GUI's objects use.
6. *`-ffile-prefix-map` for the Lean C compile as `moreLeancArgs`.* Traced: every object of every
   checkout would compile again for a flag that changes no byte today. Rejected for
   `weakLeancArgs` (not traced; a fresh build uses it).

## Defaults taken, pending the owner's review

1. **A dirty tree's Source links point at `main`** (not at its base commit): the base commit does
   not hold the shipped source, and `main` is what a local docs build shows; the identity says
   `-dirty` and `BUILD-INPUTS.json` records `manual_source_links: blob/main`.
2. **"No `/Users/` string" allows the Lean toolchain's own release paths**
   (`/Users/runner/work/lean4/lean4/src/…`, eight strings from `libleanrt.a` and `libleancpp.a`),
   and nothing else.
3. **No override of the raylib pin**: a different raylib (a Homebrew upgrade) stops the GUI build
   until the pin is updated in `lakefile.lean`.
4. **The host (macOS version, CPU) is part of `BUILD-INPUTS.json`** and so of the identity's
   `inputs` hash; the signing identity is recorded only as "ad-hoc" or "named identity", never by
   name.
5. **The links use the full 40-digit commit**, the identity keeps 12.

## Notes for Verify This Build (PV4)

- Verify the source: `src/MANIFEST` entry lines, sha256 = `BUILD-INPUTS.json` `source.manifest_sha256`
  (its first 12 digits are the identity's `source`).
- Verify the inputs record: sha256 of `BUILD-INPUTS.json` = `BUILD-OUTPUTS.json` `inputs_sha256`, and
  its first 12 digits are the identity's `inputs`.
- Verify the outputs: for each `files` entry, the file's sha256 and size after the normalisation
  above (Mach-O files only) equal the entry; the manual's tree hash is the sha256 of the sorted
  (by path bytes) lines `<sha256>  <relative path>` joined with `\n` plus a final `\n`.
  `python3 -I scripts/build-manifest.py check IDEiL.app` is the reference implementation.

## References

- `scripts/build-manifest.py`, `scripts/identity.sh`, `scripts/bundle-app.sh`, `lakefile.lean`
  (`raylibPin`, `raylibCheck`, `raylib_pin`, `leancPrefixMap`).
- `tests/build/provenance.sh` (qa.sh stage `provenance`); `scripts/accept.sh` row `provenance`.
