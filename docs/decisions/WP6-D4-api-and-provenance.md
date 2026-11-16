# WP6-D4: the API reference, one build identity, the source in the app

2026-11-12, D4 (Opus). Brief: `docs/PLAN-6.md` "D4" with the owner's addition ("ship the code in the
binary, generate the verso docs pointing at it"). Status and acceptance: `docs/status/WP6-D4.md`.

## 1. The API reference is generated

`scripts/api-coverage.sh --update` writes, from `lake exe ideil-doc-check --tsv` (every public
declaration with its kind, line and documented flag; "public" as `docs/STYLE.md` defines it),
`scripts/layers.txt` and the sources:

- `manual/Manual/Api.lean`: the part page, the layers bottom first;
- `manual/Manual/Api/Layer/<Layer>.lean`: one index page per layer, each module with the `# Title`
  of its docstring as its one-line summary (ticket references that pending modules' titles still
  carry are stripped with the style gate's own patterns);
- `manual/Manual/Api/<module path>.lean`: one page per importable module: a context line (layer,
  the Architecture chapters that name the module in backticks — the same mapping
  `scripts/docs-coverage.sh` reads), `{apiModule M}`, then `{apiDecl N}` per public declaration,
  types first, then the other definitions, each group in source order. Fields and constructors
  are not listed separately: Verso's docstring block of a structure / inductive shows them with
  their types (and fails on an undocumented one);
- `manual/Manual/Api/Program/<prog>.lean`: the three executables' roots (`Main`, `EngineMain`,
  `IdeilGui.Main`). They define `main`, as the manual's own `Main.lean` does, so the manual cannot
  import them (D1 §2): their pages are built from the source (module docstring, each declaration's
  docstring, as Markdown) and the program's `--help` output, and say so.

Every generated file has the licence header and a "GENERATED … Do not edit" comment. The pages
name declarations, never their lines or docstrings: `apiDecl` reads the position and the docstring
from the environment when the page is built. So a page changes only when a module or a public
declaration appears, disappears or is renamed — or when an allow-list line goes (§3).

**The gate** (`scripts/api-coverage.sh`, stage `api` of `scripts/qa.sh`, ~6 s): it regenerates
into a `mktemp` directory and fails on any difference with the committed pages (a new public
declaration, a renamed module, a stale page). It writes nothing else, so worktrees can run it at
once. It also fails on an undocumented public declaration of an enforced (not allow-listed)
module, and the docs build fails on it too (`apiDecl` calls Verso's `{docstring}`, which errors).

**Cross-links.** Verso links a constant in a signature or a `{name}` role to its `{docstring}`
block, so with the API pages in the manual every `{name}` of the Architecture and User Guide
chapters links to the declaration's entry with no change to those chapters. Module names, which
the chapters wrote as plain code, are now `` {api}`Ideil.Core.Buffer` `` (a role of
`Manual/Meta.lean` producing a `{ref "api-<module>"}`; 175 mentions in 12 files converted): a
module without a page breaks the build. Each module page links back to its Architecture chapter.

**Page depth.** The module pages sit below their layer pages, at depth 3, so `htmlDepth` is 3 and
every User Guide and Architecture chapter says `htmlSplit := .never` (their sections stay on one
page, as before; `scripts/docs-reference.sh` writes it into the two generated chapters).

## 2. Allow-list for directories still in their style pass

`manual/api-allow.txt`: one line per style package, `<package> <selector>...` (the selector forms
of `scripts/style-enforced.txt`). It started with three lines — `C2c`, `C2d-A`, `C2d-B`, all of
`Ideil/UI` (166 modules, 1,653 undocumented declarations); `Ideil/{Core,Edit,Lang,Term,Rt,Kernel}`
(C2a), `Ideil/Engine`, `Ideil/Project`, `IdeilGui` and the roots were enforced from the start. The
three UI packages finished while this package ran; each time main was merged the gate named the
files that had become enforced ("on the allow-list but enforced: delete it") and the lines went.
**The list is empty now**: all 6,963 public declarations of the 277 production modules are
documented, every page is written without `+pending`, and `scripts/api-coverage.sh --strict`
passes. A file both on the list and in `scripts/style-enforced.txt` fails the gate (enforced means
documented), so a later package that uses the list cannot forget its line.

A listed module's declarations are `{apiDecl N +pending}`: when something is undocumented the
block is shown with what it has (Verso's block with `allowMissing` for this call only, its warnings
dropped) and a warning callout names the missing docstrings, so the gap is visible on the page.
`allowMissing` is never set as an option. A package that finishes deletes its line and runs
`--update`; the flag goes and a gap fails the docs build. The gate prints every line with its
counts and says "documented: delete this line" once a package's modules are clean;
`--strict` fails while the list is not empty (for the round's close).

## 3. A Verso crash, and how the pages avoid it

> Update: the crash is fixed in the verso fork (`fix/docstring-raw-html`, in `sbs` at `3ed2a180`: raw
> inline HTML renders as text). The guard below stays, for the reason in `ApiMeta.rawTags`: other
> Markdown renderers (an editor's hover) drop such a tag, so placeholders stay in backticks.

Verso's Markdown conversion crashes `lean` (exit 139, a stack overflow) on an unclosed raw HTML
tag in a docstring: `Command.run`'s module docstring says `"Not available yet: <title>"`, which
crashed the page of `Ideil.UI.Run`. A fork bug, not fixed here (forks are not this package's);
reproduced in two lines (`/-- a <title> b -/ def zz …` + `{docstring zz}`). The API blocks escape
`<` before a letter, `/` or `!` outside code in module docstrings and the program pages' Markdown,
and `apiDecl` refuses a declaration docstring with one (an error naming it, or for a pending module
a callout). Three such texts exist today (`Ideil/UI/Run.lean`, `Ideil/UI/Update.lean`,
`EngineMain.lean`'s `t|h<i>|v<i>`). Worth a fix in the fork: render unknown inline HTML as text.

## 4. One build identity

`0.0.1 (commit 913101e47b3c-dirty, source 19ab60023b61, Lean 4.35.0, 2026-11-12)`: the version, the
git commit (12 digits, `-dirty` when a tracked file differs from it), the first 12 digits of the
SHA-256 of the shipped source's manifest (so a dirty tree's identity names its actual content), the
toolchain of `lean-toolchain`, the build date (UTC; `SOURCE_DATE_EPOCH` when set).

**Not compiled in.** `Ideil.identitySlot` (`Ideil/Core/Version.lean`) is a 256-byte string literal,
`@ideil-identity@` and 240 `#`; `scripts/identity.sh stamp` overwrites those bytes in the copies
of the binaries that go into the app (exactly one slot per binary, checked), before they are
signed. `lake build` writes the same binaries for the same sources whatever the commit, so:

- nothing rebuilds for a commit or a new day (one leaf module, unchanged);
- `scripts/tree-stamp.sh` keys (tree content + `.lake/build/bin` hashes) survive a commit, as before;
- the goldens are unaffected: the Welcome page shows no version, and the palette's About message
  keeps `Ideil.version`.

`Ideil.version` is unchanged; `Ideil.identity?` and `Ideil.versionLine` are new. `--version` (all
three programs, new) prints `IDEiL <versionLine>`: the identity, or `0.0.1 (development build, not
stamped)`; `--help` prints the usage on stdout (the API pages quote it).

**Where it shows**, all written by `scripts/bundle-app.sh` from one computed value: the three
binaries (`IDEiL`, `ideil-engine`, and a stamped terminal `ideil` written beside the app as
`<out>/ideil`), `Info.plist` key `IDEiLBuildIdentity`, `Credits.html` (the About panel's text;
`CFBundleVersion` stays the plain version, which is what macOS expects there), the footer of
every manual page and the manual's "This Build" page (the manual is built unstamped; the bundle's
copy gets the identity between `ideil-identity` comment markers, so the manual's cache is not
invalidated by a commit), and the first line of `Contents/Resources/src/MANIFEST`. `--test` fails
unless all of them carry the same line and the manifest matches the shipped files.

## 5. The source in the app

`Contents/Resources/src/` (`scripts/identity.sh source`): the tracked and untracked-not-ignored
Lean sources of `Ideil/`, `IdeilGui/`, the four roots, `lakefile.lean`, `lean-toolchain`,
`lake-manifest.json`, `LICENSE` and the C / Objective-C of `c/` and `mac/`; no tests, docs or
manual. 325 files, 3.2 MB (3.8 MB on disk), read-only; `MANIFEST` = `# identity: …` then
`<sha256>  <bytes>  <path>` per file.

**Links.** Each `apiDecl` and `apiModule` writes a location block: `ideil:source/<path>:<line>:1`.
The `ideil:` scheme already reached the editor through the web views' user-activation check
(`docs/decisions/WP6-F2-web-links.md` §1: a link activation that WebKit reports user-initiated);
the parser now reads `ideil:source/…` as `Jump.ownSource` — a different root from `lean:source/…`
(the project). `Project.OwnSource`:

- `locate`: `IDEIL_SOURCE` (`off`: no links), else `Contents/Resources/src` next to the
  executable, else the checkout three levels above `.lake/build/bin` (a tree = `Ideil.lean` +
  `lakefile.lean`);
- `relOk`: F2's rules (relative, no `..`, no `~`, backslash or NUL) with the file types `.lean`,
  `.c`, `.m`, `.h`;
- `resolve`: `relOk`, exists, inside the tree once links are resolved (`BlueprintAnchors.within`).

The answer `AppMsg.ownSourceFound` opens the file with `readOnly := true` at the line (the other
group when split, as other jumps) and remembers the tree (`State.ownSourceRoot`), so the status
bar says `[read-only: IDEiL source]` on such a tab. Tests: `LeanTests/OwnSourceLinks.lean` (16
checks: parsing, the job, the read-only open, the status bar, the messages, and the bounds on a
temp tree with a link pointing outside) and the scripted flow `tests/gui/d4_source.txt`
(`t1b.sh ownsrc`); in the bundle `tests/gui/d4_bundle_source.txt` (bundle-app `--test`).

**Outside IDEiL.** The stylesheet shows the link only under `html[data-lean-links]` (IDEiL marks
every page it shows); an ordinary browser shows the location as text. `IDEIL_MANUAL_SOURCE_URL`
(unset by default) is the knob for a hosted manual: the pages then carry a
`<meta name="ideil-source-url">`, a small script turns each location into `<url>/<path>#L<line>`,
and the table of contents gets Verso's "Source Code" link.

The Help menu gains nothing: the manual's links are the way in (Help ▸ Documentation → API → a
location); an "IDEiL Source" Explorer root would need a read-only workspace mode the editor does not
have, for little gain.

## 6. Compiled interface files: measured, not shipped

Hover and go-to-definition on IDEiL's own files would need the engine to elaborate them, i.e. the
`.olean`s of every IDEiL module they import (and lean4lean's for the kernel modules):

| What | Size |
|---|---|
| IDEiL's `.olean` (`Ideil*`, `IdeilGui*`, roots) | 274 MB |
| IDEiL's `.ilean` | 9 MB |
| lean4lean's build output | 19 MB |
| the IDEiL part, tar + gzip -6 | 76 MB |

The app needs elan with Lean 4.35.0 anyway, so the toolchain's own `.olean`s are there and match.
But ~300 MB uncompressed (the app is 382 MB today) or 76 MB compressed plus an unpacking step is
far over the ~50 MB bound, and the bundle is signed and read-only, where Lake would want to write
traces. **Recommendation: do not ship them.** If wanted later: "Open IDEiL's Source as a Project"
copying `Resources/src` to a cache folder and running `lake build` there once (about a minute on
this Mac with `-j`), after which the ordinary supervised engine gives hovers and definitions.

## 7. Size and time

See `docs/status/WP6-D4.md`: 344 pages (57 before), the site 75 MB (16 MB), the manual's build from
a clean `Manual` 114 s at ~13 cores (36 s) plus 11 s to write the site (6 s). Every API page is its
own module, so Lake builds them in parallel; no split of the build was needed. Most of the size is
Verso's per-token hover data of the signatures.
