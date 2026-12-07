/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Version

The version string of the application, and the build identity that a bundled binary carries.

## Main definitions

* `Ideil.version`: the version, `major.minor.patch`.
* `Ideil.identity?`: the build identity stamped into this binary, if it was stamped.
* `Ideil.versionLine`: what `--version` prints after `IDEiL `. It is the identity, or else the
  version marked as a development build without a stamp.

## Implementation notes

The identity is not compiled in. It holds these parts:

* the git commit, with `-dirty` for a tree with changes;
* a hash of the shipped source;
* for a bundle, a hash of its input manifest;
* the Lean toolchain;
* the build date.

`lake build` writes the same binary for the same sources, whatever the commit. Thus, builds stay
reproducible, and the test stamps with keys from the binaries (`scripts/tree-stamp.sh`) stay valid
after a commit.

`identitySlot` is a string literal of fixed size. `scripts/identity.sh stamp` writes over it, byte
for byte, in the copies of the binaries that `scripts/bundle-app.sh` puts into the app. The slot is
the marker `@ideil-identity@` followed by 240 `#` characters. A stamped slot holds the identity in
those 240 bytes, padded with `#`. Only this module reads it, and only the `--version` of the
executables, the About texts and the Help menu use it. Thus, a stamp never causes a build again.
-/

namespace Ideil

/-- The IDEiL version, `major.minor.patch`. -/
def version : String := "0.0.1"

/-- The identity slot: the marker and 240 bytes that `scripts/identity.sh stamp` writes over in a
bundled binary (see the module docstring). It is one literal (the line breaks are string gaps), so
the compiled binary holds it as one run of bytes. -/
@[noinline] def identitySlot : String :=
  "@ideil-identity@\
    ################################################################################\
    ################################################################################\
    ################################################################################"

/-- The identity stamped into this binary, or `none` for a build without a stamp. An example is
`0.0.1 (commit 1a2b3c4d5e6f, source 0123abcd4567, inputs 89ab0123cdef, Lean 4.36.0, 2026-11-23)`.
`inputs` is there only when the stamp was given an input manifest, as the stamp of a bundle is. -/
def identity? : Option String :=
  let s := ((identitySlot.drop 16).takeWhile (· != '#')).trimAscii.toString
  if s.isEmpty then none else some s

/-- The version line `--version` prints after `IDEiL `: the identity, else the version marked as
an unstamped development build. -/
def versionLine : String :=
  identity?.getD s!"{version} (development build, not stamped)"

end Ideil
