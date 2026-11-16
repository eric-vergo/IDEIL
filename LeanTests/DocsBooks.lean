/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Docs
import Ideil.Project.Library
import LeanTests.Library
import LeanTests.ServeHardening
import LeanTests.PixelChrome

/-!
# The bundled books in Help: Documentation and the Library

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`):

1. **Several sites under one token** (`Serve.Site.mounts`), over the model file system of
   `LeanTests.ServeHardening`: the listing at the root, a path in each mounted site read from its
   own root, a directory redirected with its mount's name kept, an unknown first segment 404, a
   link out of a mounted site 403 with nothing read; and on a real server: the same answers, the
   listing's text, the token and `Host` checks unchanged.
2. **Where the books are** (`Docs.booksBeside`, `booksDirOf`, `sitesIn`): the bundle's
   `Contents/Resources/books`, the source tree's `.lake/books/site`, `IDEIL_BOOKS=<dir>|off`, none
   beside a stand-in manual (`IDEIL_DOCS`); a book counts only with its `index.html`; without one
   the manual is served alone.
3. **The listing page** (`Docs.indexPage`): the manual and the Reference with its authors, licence
   (Apache-2.0 at repository level, the prose not licensed separately), its licence text and
   source; "Lean books (community)", never "official".
4. **The reducer**: the Library's **Open** of the Reference asks for the server and opens the
   Reference's page in the documentation's tab (its site the documentation's URL, so Help:
   Documentation finds it again); with that tab open, **Open** loads the page there; Theorem
   Proving in Lean is a link whose row says it will be bundled when a revision for this Lean
   version exists, with **Open in Browser** and no **Open**; a build without the Reference says
   so and offers no **Open**.
-/

namespace LeanTests.DocsBooks

open LeanTests.Support (Check withTempDir evs cmd hasJob keys)
open ServeHardening (Disk code status)
open Ideil.Core Ideil.Term Ideil.UI Ideil.Project.Serve

/-- A model disk: the manual at `/m`, the Reference at `/b/reference` (a page, a directory, a link
`out.txt → /secret/key.txt`). -/
def disk : Disk where
  real := [("/m", "/m"), ("/m/index.html", "/m/index.html"), ("/b/reference", "/b/reference"),
    ("/b/reference/index.html", "/b/reference/index.html"),
    ("/b/reference/Terms", "/b/reference/Terms"),
    ("/b/reference/Terms/index.html", "/b/reference/Terms/index.html"),
    ("/b/reference/out.txt", "/secret/key.txt")]
  dirs := ["/m", "/b/reference", "/b/reference/Terms", "/secret"]
  files := [("/m/index.html", "MANUAL"), ("/b/reference/index.html", "REFERENCE"),
    ("/b/reference/Terms/index.html", "TERMS"), ("/secret/key.txt", "SECRET")]

/-- The body of a response (after the head). -/
def body (b : ByteArray) : String :=
  ((Ideil.Rt.IO.decodeLossy b).splitOn "\r\n\r\n").drop 1 |> "\r\n\r\n".intercalate

/-- The location header of a response, if any. -/
def location (b : ByteArray) : String :=
  ((Ideil.Rt.IO.decodeLossy b).splitOn "\r\n").findSome? (fun l =>
    if l.startsWith "Location: " then some (l.drop 10).toString else none) |>.getD ""

/-- 1a. Mounts over the model. -/
def model (check : Check) : IO Unit := do
  let site : Site := { root := "/m", port := 7, token := "tok",
                       mounts := [("manual", "/m"), ("reference", "/b/reference")],
                       index := "LISTING" }
  let ask (target : String) : ByteArray × Array String :=
    let req : Request := { method := "GET", target, host? := some "127.0.0.1:7" }
    (respond disk.fs site req).run #[] |>.run
  let r (t : String) := ((ask t).1 |> code, (ask t).2)
  check "LB2 mounts: the root and index.html are the listing, nothing read"
    (r "/tok/" == ("200", #[]) && body (ask "/tok/").1 == "LISTING" &&
      r "/tok/index.html" == ("200", #[])) s!"{r "/tok/"}"
  check "LB2 mounts: each site from its own root"
    (r "/tok/manual/" == ("200", #["/m/index.html"]) &&
      r "/tok/reference/" == ("200", #["/b/reference/index.html"]) &&
      r "/tok/reference/Terms/" == ("200", #["/b/reference/Terms/index.html"]) &&
      body (ask "/tok/reference/Terms/").1 == "TERMS") s!"{r "/tok/reference/Terms/"}"
  check "LB2 mounts: a directory is redirected with its mount's name kept"
    (r "/tok/reference" == ("301", #[]) && location (ask "/tok/reference").1 == "/tok/reference/" &&
      location (ask "/tok/reference/Terms").1 == "/tok/reference/Terms/")
    s!"{location (ask "/tok/reference/Terms").1}"
  check "LB2 mounts: an unknown first segment 404, a link out of a mounted site 403, nothing read"
    (r "/tok/tpil/" == ("404", #[]) && r "/tok/Terms/" == ("404", #[]) &&
      r "/tok/reference/out.txt" == ("403", #[]) && r "/tok/manual/../reference/" == ("403", #[]))
    s!"{r "/tok/tpil/"} {r "/tok/reference/out.txt"}"
  check "LB2 mounts: without the token 403"
    (r "/reference/" == ("403", #[]) && r "/tak/manual/" == ("403", #[])) ""

/-- `curl`'s body of `url`. -/
def fetch (url : String) : IO String := do
  let c ← Ideil.Rt.IO.spawnUngated
    { cmd := "/usr/bin/curl", args := #["-s", "--max-time", "5", url], stderr := .null }
  let out ← match c.stdout? with | some f => f.readToEnd | none => pure .empty
  discard <| c.wait
  return Ideil.Rt.IO.decodeLossy out

/-- 1b and 2. A real server over scratch sites, and where the books are found. -/
def server (check : Check) : IO Unit := withTempDir fun t => do
  let res := t / "IDEiL.app" / "Contents" / "Resources"
  let manual := res / "docs" / "html-multi"
  let books := res / "books"
  IO.FS.createDirAll manual
  IO.FS.createDirAll (books / "reference" / "Terms")
  IO.FS.writeFile (manual / "index.html") "MANUAL"
  IO.FS.writeFile (books / "reference" / "index.html") "REFERENCE"
  IO.FS.writeFile (books / "reference" / "Terms" / "index.html") "TERMS"
  let exe := t / "IDEiL.app" / "Contents" / "MacOS" / "IDEiL"
  let found := (Ideil.Project.Docs.candidates exe).head!
  check "LB2 books: beside the bundle's manual, Contents/Resources/books"
    ((Ideil.Project.Docs.booksBeside found).map (·.normalize) ==
      some (exe.parent.get! / ".." / "Resources" / "books"))
    s!"{Ideil.Project.Docs.booksBeside found}"
  check "LB2 books: beside the source tree's manual, .lake/books/site"
    (Ideil.Project.Docs.booksBeside "/r/manual/_out/html-multi" == some "/r/.lake/books/site" &&
      Ideil.Project.Docs.booksBeside "/r/site" == none) ""
  check "LB2 books: IDEIL_BOOKS names the folder or turns them off; none beside IDEIL_DOCS"
    (Ideil.Project.Docs.booksDirOf (some "/x") none "/r/manual/_out/html-multi" == some "/x" &&
      Ideil.Project.Docs.booksDirOf (some "off") none manual == none &&
      Ideil.Project.Docs.booksDirOf none (some "/stand-in") "/r/manual/_out/html-multi" == none &&
      Ideil.Project.Docs.booksDirOf none none manual == some (res / "books")) ""
  let (none₀, i₀) ← Ideil.Project.Docs.sitesIn (some (t / "nothing")) manual
  let (none₁, _) ← Ideil.Project.Docs.sitesIn none manual
  check "LB2 books: without a book the manual is served alone"
    (none₀.isEmpty && i₀.isEmpty && none₁.isEmpty) ""
  let (mounts, index) ← Ideil.Project.Docs.sitesIn (some books) manual
  check "LB2 books: the manual and the Reference mounted, a listing"
    (mounts == [("manual", manual), ("reference", books / "reference")] &&
      index.contains "href=\"reference/\"") s!"{mounts}"
  let srv ← listen manual (mounts := mounts) (index := index)
  try
    let base := srv.url
    let root ← fetch base
    let ref ← fetch (base ++ "reference/Terms/")
    let man ← fetch (base ++ "manual/")
    check "LB2 serve: the listing at the root, the manual and the Reference below it"
      (root.contains "IDEiL Documentation" && ref == "TERMS" && man == "MANUAL") s!"{ref} {man}"
    let codes ← ["reference", "nothing/", "reference/../manual/"].mapM (status <| base ++ ·)
    let tok ← status s!"http://127.0.0.1:{srv.port}/reference/"
    let host ← status (base ++ "reference/") #["-H", "Host: evil.example"]
    check "LB2 serve: a redirect, a 404, a 403 for ..; the token and Host checks hold"
      (codes == ["301", "404", "403"] && tok == "403" && host == "403") s!"{codes} {tok} {host}"
  finally
    srv.stop

/-- 3. The listing page. -/
def listing (check : Check) : IO Unit := do
  let p := Ideil.Project.Docs.indexPage Ideil.Project.Docs.books
  check "LB2 listing: the manual and the Reference, its authors, licence, licence text, source"
    (p.contains "href=\"manual/\"" && p.contains "href=\"reference/\"" &&
      p.contains "The Lean Language Reference (4.35.0)" && p.contains "The Lean developers" &&
      p.contains "Apache License 2.0 at repository level; the prose is not licensed separately" &&
      p.contains "manual/licenses/Lean-Language-Reference-Apache-2.0.txt" &&
      p.contains "leanprover/reference-manual/tree/v4.35.0") p
  check "LB2 listing: Lean books (community), never official, no Theorem Proving in Lean"
    (p.contains "Lean books (community)" && !p.toLower.contains "official" &&
      !p.contains "Theorem Proving") ""
  check "LB2 listing: one book today (decision 86), its licence text shipped"
    (Ideil.Project.Docs.books.map (·.id) == ["reference"] &&
      (← System.FilePath.pathExists "vendor/licenses/Lean-Language-Reference-Apache-2.0.txt")) ""
  check "LB2 listing: text is escaped"
    (Ideil.Project.Docs.htmlText "a<b>&\"c" == "a&lt;b&gt;&amp;&quot;c") ""

/-- 4. The reducer: the Library's rows and Open. -/
def reducer (check : Check) : IO Unit := do
  let (items, _) ← LeanTests.Library.shipped
  let refIdx := (items.findIdx? (·.id == "reference")).getD 0
  let tpil := (items.find? (·.id == "tpil")).getD default
  let scan : LibraryScan := { items, dir := "/lib", lean := "4.35.0", books := #["reference"] }
  let v : LibraryView := { loaded := true, scan }
  let ref := items[refIdx]!
  check "LB2 Library: the Reference included, Open first; its row says so"
    (Library.actions v ref == #[.openBook, .openPage] &&
      Library.status v ref == "Included with IDEiL: Open shows it in Help ▸ Documentation") ""
  check "LB2 Library: Theorem Proving in Lean a link that will be bundled, Open in Browser only"
    (Library.actions v tpil == #[.openPage] &&
      Library.Action.label tpil.kind .openPage == "Open in Browser" &&
      Library.status v tpil ==
        "A link for now: it will be bundled when a revision for this Lean version exists")
    (Library.status v tpil)
  let v₀ : LibraryView := { v with scan := { scan with books := #[] } }
  check "LB2 Library: a build without the Reference says so and has no Open"
    (Library.actions v₀ ref == #[.openPage] &&
      Library.status v₀ ref == "Included with IDEiL, but not in this build") ""
  -- Open in the GUI: the server asked for, then the Reference's page in the documentation's tab
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let (s, _) := cmd s .libraryOpen
  let (s, _) := evs s [.app (.libraryScanned scan)]
  let (s1, c1) := keys (s.librarySelect refIdx 0) [.enter]
  check "LB2 Open: the Reference asks for the documentation's server, its page pending"
    (hasJob c1 (· == .serveDocs) && s1.site.docsPage == "reference/") s!"{repr c1}"
  let url := "http://127.0.0.1:4100/0123456789abcdef0123456789abcdef/"
  let (s2, _) := evs s1 [.app (.docsServed (some url) "")]
  let w? := s2.webTabs.find? (·.url == url ++ "reference/")
  check "LB2 Open: the Reference's page in a web tab on the documentation's site"
    (s2.cur.kind.isWeb && w?.any (·.site == url) && s2.site.docsPage.isEmpty &&
      s2.docsTab?.isSome) s!"{s2.webTabs.map (·.url)}"
  -- elsewhere, then Open again: the same tab loads the page
  let some w := w? | return
  let s3 := s2.setWebTab { w with url := url ++ "manual/" }
  let (s3, _) := s3.switchTab 0
  let (s4, c4) := s3.helpDocsAt "reference/"
  check "LB2 Open: with the documentation's tab open, its page is loaded there"
    (!hasJob c4 (· == .serveDocs) && s4.webTabs.size == s2.webTabs.size && s4.cur.kind.isWeb &&
      (s4.webTab? w.id).any (·.url == url ++ "reference/")) s!"{s4.webTabs.map (·.url)}"
  -- Help: Documentation opens the manual itself; the listing stays at the root
  let (h1, _) := cmd (PixelChrome.guiDocs 1440 900 #["/w/a.lean"]) .helpDocs
  let (h2, _) := evs h1 [.app (.docsServed (some url) "" ["reference"])]
  check "LB2 Help: Documentation opens the manual directly when books are served with it"
    (h2.webTabs.any (·.url == url ++ "manual/") && (h2.docsTab?.any (·.site == url)))
    s!"{h2.webTabs.map (·.url)}"
  let (h3, _) := evs h1 [.app (.docsServed (some url) "")]
  check "LB2 Help: Documentation, the manual served alone: its root is the manual"
    (h3.webTabs.any (·.url == url)) s!"{h3.webTabs.map (·.url)}"
  let (h4, _) := cmd (h2.switchTab 0).1 .helpDocs
  check "LB2 Help: Documentation again brings the documentation's tab forward"
    (h4.cur.kind.isWeb && h4.webTabs.size == h2.webTabs.size) s!"{h4.webTabs.map (·.url)}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  model check
  server check
  listing check
  reducer check

end LeanTests.DocsBooks
