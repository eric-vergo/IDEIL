# Provenance: reproducible, verifiable builds of IDEiL

Research document of round 7, exploration agent C (robustness), 2026-11-12, main `fb090bb9`.
The build half of the docs ↔ code tie: what goes into a build, what comes out, how anyone can
check that a given `IDEiL.app` was built from a given source, and what stops byte-identical
output today. (The literate half — documentation woven from the code — is agent B's.) Builds on
round 6's identity stamp (`docs/decisions/WP6-D4-api-and-provenance.md`, `scripts/identity.sh`).

## Summary for the owner

- **IDEiL's command-line binaries already build byte-identically in two different folders.**
  Measured today: the committed tree (`git archive` of `fb090bb9`'s tree plus the pinned
  `lean4lean`) copied into two scratch folders with different path lengths, each built from
  nothing (`lake build ideil ideil-engine`, 573 jobs, 43 s and 42 s): **`ideil` and `ideil-engine`
  identical** (sha256 `77352b1b…adcf6` and `ac0bcc24…ed977`), **all 261 `.olean` and 261 generated
  `.c` files identical**, the 5 C shim objects identical. No build folder path is embedded.
  Ad-hoc code signing is deterministic too (the same binary signed twice in two folders: same
  bytes).
- **What will differ on another machine**, found or expected:
  1. **the builder's home path is in the binary** (`/Users/<name>/.elan/toolchains/…/lean.h`, one
     string from an assertion in Lean's C header): another account's build differs, and a public
     binary names the builder (SECURITY S-13). Fix: `-ffile-prefix-map`.
  2. **raylib comes from Homebrew, unpinned** (6.2 here) and is linked statically into the GUI:
     the GUI's bytes depend on whichever bottle was installed. Pin and hash it, or build it from a
     vendored source.
  3. **The C compiler and SDK** (Apple clang 21.0.0, SDK 27.0 here) shape every C object and the
     link; they must be named in the manifest, and a verifier needs the same ones.
  4. **The build date** in the identity (only the date; `SOURCE_DATE_EPOCH` is honoured already),
     **Developer ID signing** (a secure timestamp: never reproducible; compare with the
     signature removed), and **the dmg** (`hdiutil` writes its own UUIDs and times: compare the
     contents, not the image).
- **The honest limit**: this gives an *attestation anyone can check* — rebuild from the named
  source with the named toolchain and get the same hashes — not a proof. The Lean compiler,
  clang, the linker and the toolchain binaries from elan are trusted; there is no verified
  compiler on this path.

### Top three recommendations

1. **Write an input manifest and an output manifest into every bundle**
   (`Contents/Resources/BUILD-INPUTS.json`, `BUILD-OUTPUTS.json`, schema in §1) and make the
   identity's hash cover the input manifest, not only the source.
2. **Remove the two known sources of difference**: `-ffile-prefix-map` for the toolchain path (C
   objects and the Lean-generated C), and raylib pinned by version and sha256 (or vendored and
   built in the lakefile as the other C is). Then test: two accounts (or a scratch `HOME` plus a
   copied toolchain in another path) build identical `ideil-gui`.
3. **"Verify This Build"** in the About panel / *This Build* page (§2): re-hash the shipped
   source against its manifest (what `identity.sh verify` does, in Lean), re-hash the running
   binaries (identity slot zeroed, signature removed) against `BUILD-OUTPUTS.json`, and show the
   one-line recipe to rebuild and compare; a CI job publishes the same hashes for each release so
   a third party can compare without building.

## 1. The manifests

**Inputs** (`BUILD-INPUTS.json`, written by `bundle-app.sh` before building):

| Field | Today's value here | How to get it |
|---|---|---|
| source commit, tree id, `dirty` | `fb090bb9…`, `git rev-parse HEAD^{tree}` | git |
| shipped source hash | identity's `source` (sha256 of `MANIFEST` entry lines) | `identity.sh source` (exists) |
| Lean toolchain | `leanprover/lean4:v4.35.0` + sha256 of `bin/lean`, `bin/lake`, `lib/lean/libleanrt.a`, `include/lean/lean.h` | hash files under `elan`'s toolchain folder |
| vendored deps | `lean4lean` commit `67f63b0` + sha256 of `vendor/patches/lean4lean.patch`; KaTeX 0.19.1, codicons 0.0.46-24 (hashes already in `docs/THIRD-PARTY.md`) | files |
| raylib | 6.2 (Homebrew), sha256 of `libraylib.a` and its headers | `RAYLIB_PREFIX` |
| C compiler, linker, SDK | `Apple clang version 21.0.0 (clang-2100.3.34.2)`, SDK 27.0 (+ sha256 of `SDKSettings.json`), `ld -v` | `cc --version`, `xcrun --show-sdk-version` |
| build settings | `SOURCE_DATE_EPOCH`, `IDEIL_SIGN_IDENTITY`, every `IDEIL_*` build flag, `MACOSX_DEPLOYMENT_TARGET` | env |
| host (informational) | macOS version, CPU | `sw_vers`, `sysctl` |

**Outputs** (`BUILD-OUTPUTS.json`, written after the build, before stamping and signing):
sha256 of each executable **with the identity slot zeroed** (the slot is a fixed marker plus 240
bytes, `Ideil.identitySlot`: a verifier zeroes it and gets the pre-stamp hash) and **without the
signature** (`codesign --remove-signature` on a copy); sha256 of every other bundle file; one tree
hash of the manual's HTML.

The **identity line** keeps its form, and its `source` hash becomes the hash of
`BUILD-INPUTS.json` (which contains the source hash), so the About line names the whole input.

## 2. "Verify This Build" (design)

In the About panel and the manual's *This Build* page:

1. **Source**: re-hash `Contents/Resources/src/*` against its `MANIFEST` → "source: matches
   (327 files)" or the first mismatch.
2. **Binaries**: for each executable of the bundle, a copy with the identity slot zeroed and the
   signature removed, hashed → compared with `BUILD-OUTPUTS.json` → "binaries: match the build
   record".
3. **Signature**: `codesign --verify --deep --strict` (ad-hoc today; Developer ID later).
4. **Reproduce**: the shown recipe, `git checkout <commit> && elan toolchain install <tc> &&
   RAYLIB_PREFIX=… SOURCE_DATE_EPOCH=… bash scripts/bundle-app.sh --repro` then
   `bash scripts/identity.sh compare dist/IDEiL.app /Applications/IDEiL.app`.
5. **Published record** (for a public release): the two manifests signed (minisign, or a GitHub
   artifact attestation) and attached to the release; the app shows whether its own record matches
   the published one (the check is offline: the record ships inside the app; the published copy
   is for third parties).

Steps 1–3 read only the bundle; they take seconds (the binaries are 180–200 MB each).

## 3. What blocks byte-identical output today

| Source of difference | Status | Evidence | Fix |
|---|---|---|---|
| build folder path | **none** in `ideil`, `ideil-engine`, `.olean`, `.c` | two folders, identical bytes (above) | — |
| builder's home path (toolchain include path in an assertion string) | **present**: 1 string in `ideil` | `strings ideil \| grep /Users/` | `-ffile-prefix-map=<toolchain>=/lean` for the shims (`cObj`) and the Lean C compile (`moreLeancArgs`) |
| Lean's runtime and the toolchain's own embedded CI paths (`/Users/runner/work/lean4/…`) | constant for a given toolchain | `strings` | none needed (same toolchain, same bytes) |
| Lake's `.trace` / `.hash` / `.rsp` files | contain absolute paths (the cloned worktree's still name the main checkout) | `ideil-test.rsp` | not shipped; irrelevant |
| link order | deterministic (identical binaries) | above | — |
| parallel build nondeterminism | none seen in 2 builds | above | a CI job building twice per release |
| raylib from Homebrew | **unpinned input**, static | `brew list --versions raylib`: 6.2 | pin version + hash; or vendor raylib and build it with `cObj` |
| clang / SDK version | an input; differs between machines | clang 21.0.0, SDK 27.0 | record; verifiers use the same CLT |
| identity date | an input (date only) | `identity.sh` | set `SOURCE_DATE_EPOCH` to the commit time in `bundle-app.sh` |
| identity stamp | patched after the build | `identity.sh stamp` | zero the slot when verifying |
| ad-hoc signature | deterministic for the same name | the same binary signed in two folders: same sha256 | — |
| Developer ID signature with secure timestamp | never reproducible | Apple's design | verify with the signature removed |
| dmg | not reproducible (`hdiutil`) | — | publish the app's hashes, not the dmg's |
| the manual (Verso HTML) | not tested | — | build twice and diff; the blueprint fork's resident build already produces byte-identical output (round 6 S5) |
| `lean4lean` in worktrees is a symlink to the main checkout | a reproducibility hazard (the build reads another tree) | `ls -la vendor/` | `bootstrap.sh` clones it per checkout at the pinned commit |

## Not verified

- `ideil-gui` and the bundle were not built twice (raylib, the GUI link, the manual, signing as
  done by `bundle-app.sh`); only `ideil` and `ideil-engine` were.
- Builds by another account or on another Mac were not tried; the home-path string is the only
  account-specific content found, but a second machine may show more (clang, SDK).
- Two builds are a weak test of parallel nondeterminism.
- The Verso manual's determinism is unknown.
