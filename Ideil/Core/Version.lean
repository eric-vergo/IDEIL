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
* `Ideil.provedChapter?`: the digest of the Proved Properties chapter that a release stamped.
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
executables, the About texts, the Help menu and the Proved Properties chapter use it. Thus, a stamp
never causes a build again.

## The release record

The trusted phase of a release (`scripts/release-build.sh`, release mode only) writes one more field
into the slot of the GUI program `IDEiL`, after the identity: `chapterTag` and the 64 hexadecimal
digits of the digest of the Proved Properties chapter that it wrote from the verdict of its sealed
build (`scripts/proved-pages.py digest`). No other build writes this field: a bundle of a checkout,
a test bundle and a development build have none. `provedChapter?` reads it, and
`Ideil.Project.ProvedChapter` serves the chapter at its own origin only when the pages in the
program's own bundle have exactly this digest.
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

/-- The text of a slot `slot` after its 16-byte marker, up to the first `#` of its padding. -/
def slotText (slot : String) : String := ((slot.drop 16).takeWhile (· != '#')).toString

/-- The separator of the release record in the identity slot: the identity comes before it, the
digest of the Proved Properties chapter after it (see the module docstring). No identity holds a
`|`. -/
def chapterTag : String := "|proved-chapter="

/-- The identity in the slot text `t` (`slotText`): the text before `chapterTag`'s `|`, without
blanks at its ends. `none` when it is empty. -/
def identityOf? (t : String) : Option String :=
  let s := ((t.splitOn "|").headD "").trimAscii.toString
  if s.isEmpty then none else some s

/-- The digest of the Proved Properties chapter in the slot text `t` (`slotText`): `some d` exactly
when `t` is a non-empty identity, `chapterTag` and `d`, 64 lowercase hexadecimal digits, with no
other `|`; `none` for every other text. -/
def provedChapterOf? (t : String) : Option String :=
  match t.splitOn "|" with
  | [ident, rest] =>
    let d := (rest.drop (chapterTag.length - 1)).toString
    if !ident.trimAscii.isEmpty && rest.startsWith (chapterTag.drop 1).toString &&
        d.length == 64 && d.all (fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')) then some d
    else none
  | _ => none

/-- The identity stamped into this binary, or `none` for a build without a stamp. An example is
`0.0.1 (commit 1a2b3c4d5e6f, source 0123abcd4567, inputs 89ab0123cdef, Lean 4.36.0, 2026-11-23)`.
`inputs` is there only when the stamp was given an input manifest, as the stamp of a bundle is. -/
def identity? : Option String := identityOf? (slotText identitySlot)

/-- The digest of the Proved Properties chapter that the trusted phase of a release stamped into
this binary (`provedChapterOf?`), or `none` for every build that is not a release's GUI program. -/
def provedChapter? : Option String := provedChapterOf? (slotText identitySlot)

/-- The version line `--version` prints after `IDEiL `: the identity, else the version marked as
an unstamped development build. -/
def versionLine : String :=
  identity?.getD s!"{version} (development build, not stamped)"

end Ideil
