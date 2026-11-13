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

- [ ] 1. lakefile
- [ ] 2. build-manifest.py
- [ ] 3. identity.sh
- [ ] 4. bundle-app.sh
- [ ] 5. tests, qa.sh, accept.sh rows
- [ ] 6. docs, gate, merge

## Resume notes

- Scratch: `/tmp/pv3-*`.
