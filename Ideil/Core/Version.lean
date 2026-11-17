/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Version

The application's version string, and the build identity a bundled binary carries.

## Main definitions

* `Ideil.version`: the version, `major.minor.patch`.
* `Ideil.identity?`: the build identity stamped into this binary, if it was stamped.
* `Ideil.versionLine`: what `--version` prints after `IDEiL `: the identity, else the version
  marked as an unstamped development build.

## Implementation notes

The identity (the git commit, with `-dirty` for a tree with changes; a hash of the shipped
source; for a bundle a hash of its input manifest; the Lean toolchain; the build date) is not compiled in. `lake build` writes the same
binary for the same sources whatever the commit, so builds stay reproducible and the test stamps
keyed on the binaries (`scripts/tree-stamp.sh`) survive a commit. Instead `identitySlot` is a
fixed-size string literal that `scripts/identity.sh stamp` overwrites, byte for byte, in the
copies of the binaries that `scripts/bundle-app.sh` puts into the app. The slot is the marker
`@ideil-identity@` followed by 240 `#`; a stamped slot holds the identity in those 240 bytes,
padded with `#`. Only this module reads it, and only the executables' `--version`, the About
texts and the Help menu use it, so a stamp never makes anything rebuild.
-/

namespace Ideil

/-- The IDEiL version, `major.minor.patch`. -/
def version : String := "0.0.1"

/-- The identity slot: the marker and 240 bytes that `scripts/identity.sh stamp` overwrites in a
bundled binary (see the module docstring). One literal (the line breaks are string gaps), so the
compiled binary holds it as one run of bytes. -/
@[noinline] def identitySlot : String :=
  "@ideil-identity@\
    ################################################################################\
    ################################################################################\
    ################################################################################"

/-- The identity stamped into this binary (`0.0.1 (commit 1a2b3c4d5e6f, source 0123abcd4567,
inputs 89ab0123cdef, Lean 4.35.0, 2026-11-11)`; `inputs` only when the stamp was given an input
manifest, as a bundle's is), or `none` for an unstamped build. -/
def identity? : Option String :=
  let s := ((identitySlot.drop 16).takeWhile (· != '#')).trimAscii.toString
  if s.isEmpty then none else some s

/-- The version line `--version` prints after `IDEiL `: the identity, else the version marked as
an unstamped development build. -/
def versionLine : String :=
  identity?.getD s!"{version} (development build, not stamped)"

end Ideil
