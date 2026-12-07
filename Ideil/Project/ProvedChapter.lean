/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Version
import Ideil.Project.ConfigDir
import Ideil.Project.Docs
import Ideil.Rt.SharedRuntime

/-!
# The release's Proved Properties chapter

Help ▸ Proved Properties opens the manual's chapter Proved Properties. Only in a release does the
web tab show it at the chapter's own origin, with the mark "Written by this build from its proof
check" (`State.chapterShown`). This module decides whether the running program is such a release,
and reads the chapter's pages once, into memory, for that origin (`Serve.startChapter`).

`release` gives a chapter only when all of these hold:

1. `IDEIL_DOCS` is not set;
2. the manual is the one in the running program's own bundle: the real path of the executable is
   `<name>.app/Contents/MacOS/<program>`, and the manual is that bundle's
   `Contents/Resources/docs/html-multi` (`ownManual?`), by real paths;
3. the program carries a release record (`Ideil.provedChapter?`): the digest of the chapter that the
   trusted phase of a release wrote into the identity slot of the GUI program. No bundle of a
   checkout, test bundle or development build has one;
4. the chapter folder holds only the pages that `scripts/proved-pages.py` writes (`pagesOf`): its
   `index.html` and one `<group>/index.html` per group, regular files with plain names, no link;
5. the digest of those pages (`digest`) is the stamped one.

The pages are then served from memory (`Chapter.pages`), so what the origin answers is exactly what
was compared with the stamped digest.

## Who can write each input

* The executable's path comes from the kernel (`IO.appPath`), not from the environment.
* The identity slot is in the program's own bytes. In a release, the trusted phase stamps it after
  it wrote the chapter, then signs the program; the program comes from the sealed build, whose
  normalised digest the final verification compares, and phase A cannot write it.
* The chapter's pages are written by the trusted phase from the verdict; the final verification
  compares each with the verdict's (`proved-pages.py same`) and the stamped digest with the pages
  (`proved-pages.py record`).

A page of the manual, an `IDEIL_DOCS` folder, a test bundle's chapter (written from the committed
`manual/proved-chapter.json`) and a development build's chapter have no release record and give no
chapter. A program copied into another folder finds that folder's pages and their digest.
-/

namespace Ideil.Project.ProvedChapter

open Ideil.Rt.IO

/-- The largest page read (16 MiB): the honest chapter's largest page is far smaller. -/
def pageMax : Nat := 16 * 1024 * 1024

/-- The most entries the chapter folder may hold (its first page and one folder per group). -/
def entryMax : Nat := 4096

/-- True if `n` is a plain group folder name: ASCII letters, digits, `-` and `_` only, not empty,
at most 200 bytes (the names `scripts/proved-pages.py` gives, `page_of`). -/
def plainName (n : String) : Bool :=
  !n.isEmpty && n.length ≤ 200 && n.all fun c => c.isAlphanum || c == '-' || c == '_'

/-- The digest of the pages `pages` (paths below the chapter folder, with their bytes): the SHA-256
of the lines `<SHA-256 of the page>  <path>`, each ended by a line feed, sorted by path. The same
as `scripts/proved-pages.py digest`. -/
def digest (pages : Array (String × ByteArray)) : String :=
  let lines := (pages.qsort (·.1 < ·.1)).foldl (init := "") fun acc (p, b) =>
    acc ++ s!"{Ideil.Rt.sha256Bytes b}  {p}\n"
  Ideil.Rt.sha256Bytes lines.toUTF8

/-- The entry `p`'s kind without following a link (`none`: nothing readable there). -/
private def kindOf (p : System.FilePath) : IO (Option Kind) :=
  try return some (← lstat p).kind catch _ => return none

/-- The pages of the chapter folder of the manual `manual` (`Docs.provedDir`), read into memory:
`index.html` and, for each folder in it, `<folder>/index.html`. The result is `none` when the folder
holds anything else: a link, a file of another name, a folder with another entry or without its
`index.html`, a name that is not plain (`plainName`), more than `entryMax` entries or a page over
`pageMax` bytes. -/
def pagesOf (manual : System.FilePath) : IO (Option (Array (String × ByteArray))) := do
  let dir := Docs.provedDir manual
  unless (← kindOf dir) == some .dir do return none
  let (names, more) ← try listDirMax dir entryMax catch _ => return none
  if more || !names.contains "index.html" then return none
  let mut out : Array (String × ByteArray) := #[]
  for n in names do
    let rel := if n == "index.html" then n else s!"{n}/index.html"
    if n != "index.html" then
      unless plainName n && (← kindOf (dir / n)) == some .dir do return none
      let (inner, more) ← try listDirMax (dir / n) 2 catch _ => return none
      unless !more && inner == #["index.html"] do return none
    unless (← kindOf (dir / rel)) == some .file do return none
    let some b ← (try some <$> readBytes (dir / rel) pageMax catch _ => pure none) | return none
    out := out.push (rel, b)
  return some out

/-- The manual of the bundle whose executable has the real path `exe`:
`<name>.app/Contents/Resources/docs/html-multi` for `<name>.app/Contents/MacOS/<program>`, and
`none` for an executable outside a bundle's `Contents/MacOS`. -/
def ownManual? (exe : System.FilePath) : Option System.FilePath := do
  let macos ← exe.parent
  let contents ← macos.parent
  let app ← contents.parent
  guard (macos.fileName == some "MacOS" && contents.fileName == some "Contents" &&
    (app.fileName.getD "").endsWith ".app" && (app.fileName.getD "") != ".app")
  return contents / "Resources" / "docs" / "html-multi"

/-- A release's chapter, read and checked (`release`). -/
structure Chapter where
  /-- The manual's folder, by its real path. -/
  manual : System.FilePath
  /-- Each page: its path below the chapter folder and its bytes, as compared with the digest. -/
  pages : Array (String × ByteArray)
  /-- The digest of `pages`, equal to the stamped one. -/
  digest : String
deriving Inhabited

/-- The chapter for an executable at the real path `exe`, the release record `record?`, the value
`docsEnv?` of `IDEIL_DOCS` and the manual `manual` that Help ▸ Documentation serves: `some` exactly
when the five conditions of the module docstring hold. -/
def releaseAt (exe : System.FilePath) (record? docsEnv? : Option String)
    (manual : System.FilePath) : IO (Option Chapter) := do
  let some want := record? | return none
  if docsEnv?.isSome then return none
  let some own := ownManual? exe | return none
  let some ownReal ← ConfigDir.realPath? own.toString | return none
  let some real ← ConfigDir.realPath? manual.toString | return none
  if real != ownReal then return none
  let some pages ← pagesOf real | return none
  let d := digest pages
  return if d == want then some { manual := real, pages, digest := d } else none

/-- The chapter of this program (`releaseAt` with its own executable, its own release record and
the environment), for the manual `manual`. -/
def release (manual : System.FilePath) : IO (Option Chapter) := do
  let some app ← (try some <$> IO.appPath catch _ => pure none) | return none
  let some exe ← ConfigDir.realPath? app.toString | return none
  releaseAt exe Ideil.provedChapter? (← IO.getEnv "IDEIL_DOCS") manual

/-- The request targets of the chapter's pages below the prefix `pre` (the token and the manual's
mount, then `Proved-Properties/`, as `/<token>/Proved-Properties/`), each with its bytes: a page
`index.html` is asked for as `pre` and `pre ++ "index.html"`, a page `<g>/index.html` as
`pre ++ "<g>/"` and `pre ++ "<g>/index.html"`. -/
def targets (pre : String) (pages : Array (String × ByteArray)) : Array (String × ByteArray) :=
  pages.foldl (init := #[]) fun acc (rel, b) =>
    let dir := (rel.dropEnd "index.html".length).toString
    acc.push (pre ++ dir, b) |>.push (pre ++ rel, b)

end Ideil.Project.ProvedChapter
