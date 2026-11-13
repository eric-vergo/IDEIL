# WP7-PV3 status: build manifests and inputs in every bundle; Source links to the build commit

Branch `wt-pv3` in `../IDEIL-wt-pv3`, from `b4b995e6`. Model: Opus. Precondition TR9 merged (marker
present).

## Plan

1. `lakefile.lean`: raylib pinned by version and sha256 (the GUI's raylib objects and a
   `raylib_pin` target refuse another bottle); `-ffile-prefix-map=<toolchain>=/lean` for the Lean C
   compile (`weakLeancArgs`), as `cObj` already has for the shims.
2. `scripts/build-manifest.py` (new): `inputs` (BUILD-INPUTS.json), `outputs` (BUILD-OUTPUTS.json:
   Mach-O files with the identity slot reset and the signature removed, every other file, the
   manual's tree hash), `check` (both manifests valid, outputs re-hashed), `paths` (no `/Users/`
   string in a binary but the toolchain's own), with a self-test.
3. `scripts/identity.sh`: the identity names the input manifest (`inputs <12 hex>`); `dirty` also
   when a shipped file is untracked; `srclinks` (the bundled manual's Source links at the commit,
   `main` for a dirty tree).
4. `scripts/bundle-app.sh`: writes both manifests, runs the path check, rewrites the links;
   `--test` checks them.
5. Tests: `tests/build/provenance.sh` (fake raylib prefix, identity and links on planted trees,
   the manifest self-tests), a `qa.sh` stage in a marked block; `accept.sh` rows in a marked block.
6. Docs: decision file, MAC-APP / architecture, This Build page format line, PURITY, FEATURES,
   SECURITY S-13, BUGS; gates; main merged.

## Steps

- [x] 1. lakefile (`2e3260ad`): `raylibPin`/`raylibCheck` in `CFlags.raylib`, target `raylib_pin`;
      `leancPrefixMap` as `weakLeancArgs` (seen on the leanc command line with `lake build -v`)
- [x] 2. build-manifest.py (`ad8529b5`), self-test PASS
- [x] 3. identity.sh: `inputs` in the identity, `dirty` with untracked shipped files, `srclinks`/`links`
- [x] 4. bundle-app.sh: manifests, path check, links, `--provenance-only`; product bundle with the manual:
      provenance PASS, 400 pages linked at the commit, `manual/_out` still `blob/main`; test-flavour
      assembly: provenance PASS (`flavour: test`); a flipped byte in a bundle copy is reported
- [x] 5. tests/build/provenance.sh (qa.sh stage `provenance`), accept.sh row `provenance` (not run)
- [x] 6. docs, ledgers; qa.sh --quick QA PASS; main merged (`77b6adf5`), rebuilt with --wfail and every
      test executable, provenance.sh PASS, bundle PASS, qa.sh --quick QA PASS (207 s)

Not run (end batch): accept.sh (its new row `provenance`), `bundle-app.sh --test` (launches under the GUI
lock), `--dmg`.

## Resume notes

- Scratch: `/tmp/pv3-*` logs only (bundles and fake prefixes removed at the end).
