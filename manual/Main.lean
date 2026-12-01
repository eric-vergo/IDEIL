/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual
import Manual.Style
import PILeanVersoManual

/-!
# `ideil-manual`: build the IDEiL manual

`lake exe ideil-manual --output _out` (run in `manual/`, as `scripts/docs-build.sh` does) writes
the site to `_out/html-multi`. The options are Verso's (`manualMain`); this file adds the
configuration:

* the logo, the Welcome mark drawn by PILean into the root's `.lake/build/art/logo.png`
  (`IDEIL_MANUAL_LOGO` overrides the path) and written as `-verso-data/ideil-logo.png`: the
  header shows it and the landing page's banner uses it;
* the stylesheet of `Manual.Style`;
* the screenshots, `static/shots/` (written by `scripts/docs-shots.sh`), as `shots/`;
* the licence texts, the repository's `vendor/licenses/`, as `licenses/` (the *Licences* page links
  each file; the app bundle carries the same folder);
* three levels of pages (`htmlDepth`): the API reference's module pages sit below its layer pages;
  the User Guide's and the Architecture's chapters keep their sections on one page
  (`htmlSplit := .never` in each chapter);
* the build footer on every page: `IDEiL` and the build identity between two HTML comment
  markers (`ideil-identity` and its closing one), which say "development build" here and
  which `scripts/bundle-app.sh` fills in with the identity of the bundle (`scripts/identity.sh
  html`), and a link to the "This Build" page;
* `IDEIL_MANUAL_SOURCE_URL` (default `defaultSourceUrl`, the repository's `main`
  branch): the address of the source in a repository browser, e.g.
  `https://example.org/ideil/blob/<commit>`. The pages name it in a
  `<meta name="ideil-source-url">` tag and a small script turns each source location into a link
  `<url>/<path>#L<line>` when the page is not shown by IDEiL; the table of contents gets a
  "Source Code" link. Set to the empty string, a source location outside IDEiL is plain text;
* the figures: every `:::figure` and `:::annotated` block's picture is drawn by PILean when the
  manual is generated (`PILeanVerso.Manual.withFigures` around `manualMain`, with the table of
  every `@[figure]` declaration the manual imports, `site_figures%`), written below
  `-verso-data/pilean-figures/` with its manifest, and checked after the site is written; every
  figure gets a page of its own below the figures page (its picture, standing, code and
  provenance), so the generator renders the document `withFigures` hands it, the manual with
  those pages added; a figure's source line links its declaration's file like the API
  reference's source locations (`figureDeclStyle`);
* the links to the public addresses of the books that IDEiL bundles (`bundledBooks`): a small
  script points them at the bundled copies when IDEiL serves the page, and leaves them on the
  public addresses elsewhere, as on the published site;
* the footer's "Source" and "Issues" links, which point into the same repository
  (`repositoryUrl`), the public GitHub repository.
-/

open Verso.Genre.Manual

/-- The logo's path: `IDEIL_MANUAL_LOGO`, else the Welcome mark the root's build draws
(`.lake/build/art/logo.png` above `manual/`, the Lake target `ideil-art-logo`). -/
def logoPath : IO System.FilePath := do
  if let some p ← IO.getEnv "IDEIL_MANUAL_LOGO" then return p
  for c in ["../.lake/build/art/logo.png", ".lake/build/art/logo.png"] do
    if ← System.FilePath.pathExists c then return c
  throw <| IO.userError
    "ideil-manual: .lake/build/art/logo.png not found (lake build ideil-art-logo in the root, \
      or set IDEIL_MANUAL_LOGO)"

/-- The public repository that holds IDEiL's source and its issues. -/
def repositoryUrl : String := "https://github.com/eric-vergo/IDEIL"

/-- The source address used when `IDEIL_MANUAL_SOURCE_URL` is unset: the repository's `main`
branch. -/
def defaultSourceUrl : String := repositoryUrl ++ "/blob/main"

/-- The footer of every page (raw HTML; see the module docstring). -/
def footer : String :=
  "<footer class=\"ideil-build\">IDEiL <span class=\"ideil-identity\"><!--ideil-identity-->" ++
  "development build, not stamped<!--/ideil-identity--></span> · " ++
  "<a href=\"This-Build/\">This build</a> · " ++
  s!"<a href=\"{repositoryUrl}\">Source</a> · " ++
  s!"<a href=\"{repositoryUrl}/issues\">Issues</a></footer>"

/-- The script that links source locations into a repository when one is configured and the page
is not shown by IDEiL (which marks its pages `data-lean-links` and opens `ideil:` links itself). -/
def sourceLinkJs : String :=
  "document.addEventListener('DOMContentLoaded', () => {\n" ++
  "  const m = document.querySelector('meta[name=\"ideil-source-url\"]');\n" ++
  "  if (!m || document.documentElement.hasAttribute('data-lean-links')) return;\n" ++
  "  for (const s of document.querySelectorAll('.ideil-src-text')) {\n" ++
  "    const a = document.createElement('a');\n" ++
  "    a.href = m.content.replace(/\\/$/, '') + '/' + s.dataset.path + '#L' + s.dataset.line;\n" ++
  "    a.textContent = s.textContent; s.replaceChildren(a);\n" ++
  "  }\n" ++
  "});\n"

/-- The public addresses of the books that IDEiL bundles, each with the bundled copy's path
relative to the manual's root (IDEiL serves the books next to the manual). Each page's `<base>` is
the manual's root, so the path is right on every page. -/
def bundledBooks : List (String × String) :=
  [("https://lean-lang.org/doc/reference/latest/", "../reference/"),
   ("https://lean-lang.org/learn/", "../")]

/-- The script that points the links to a bundled book's public address at the bundled copy when
IDEiL's server serves the page (a loopback address: the app's web tabs, or a browser that the
terminal UI opens). Elsewhere, as on the published site, the links keep their public
addresses. -/
def bundledBookJs : String :=
  let pairs := ", ".intercalate (bundledBooks.map fun (u, p) => s!"['{u}', '{p}']")
  "document.addEventListener('DOMContentLoaded', () => {\n" ++
  "  if (!['127.0.0.1', 'localhost', '[::1]'].includes(location.hostname)) return;\n" ++
  s!"  for (const [u, p] of [{pairs}])\n" ++
  "    for (const a of document.querySelectorAll('a[href=\"' + u + '\"]'))\n" ++
  "      a.setAttribute('href', p);\n" ++
  "});\n"

/-- The manual's configuration, with the logo's bytes and the repository address, if any. -/
def config (logo : ByteArray) (sourceUrl? : Option String) : RenderConfig :=
  let base : RenderConfig := {}
  let headTags : Array Verso.Output.Html := match sourceUrl? with
    | some u => #[.raw s!"<meta name=\"ideil-source-url\" content=\"{u}\"/>"]
    | none => #[]
  { base with
    htmlDepth := 3
    extraContents := base.extraContents.push (.raw footer)
    extraHead := base.extraHead ++ headTags
    sourceLink := sourceUrl?
    extraJs := (base.extraJs.insert ⟨sourceLinkJs⟩).insert ⟨bundledBookJs⟩
    logo := some "-verso-data/ideil-logo.png"
    extraCss := base.extraCss.insert ⟨IdeilManual.css⟩
    extraDataFiles := base.extraDataFiles.insert { filename := "ideil-logo.png", contents := logo }
    extraFiles := base.extraFiles ++ [((("static" : System.FilePath) / "shots"), "shots"),
      ((".." : System.FilePath) / "vendor" / "licenses", "licenses")]
    sectionTocDepth := some 2
    rootTocDepth := some 1 }

/-- A module's file as a path of the repository: the manual's modules are in `manual/`, the
proofs' in `proofs/`, IDEiL's at the root. -/
def repoPath (module file : String) : String :=
  if module.startsWith "Manual." || module == "Manual" then "manual/" ++ file
  else if module.startsWith "IdeilProofs" then "proofs/" ++ file
  else file

/-- How the figures' source lines show a declaration: its name as code, and its file and line as
the API reference shows a source location (`IdeilManual.srcLinkHtml`: in IDEiL a link that opens
the file read-only, elsewhere a link into the repository). -/
def figureDeclStyle : PILeanVerso.DeclStyle where
  decl n := .element "code" #[("class", "pilean-decl")] (.text n)
  place r _ :=
    let path := repoPath r.module r.file
    IdeilManual.srcLinkHtml path r.line (.text s!"{path}:{r.line}")

def main (args : List String) : IO UInt32 := do
  let logo ← IO.FS.readBinFile (← logoPath)
  let url? := match ← IO.getEnv "IDEIL_MANUAL_SOURCE_URL" with
    | none => some defaultSourceUrl
    | some u => if u.isEmpty then none else some u
  PILeanVerso.Manual.withFigures (%doc Manual) site_figures% args (declStyle := figureDeclStyle)
    fun doc args => manualMain doc (options := args) (config := config logo url?)
