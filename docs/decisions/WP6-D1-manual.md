# WP6-D1: the IDEiL manual — package, linking, serving, conventions

2026-11-11, D1 (Opus). Brief: `docs/PLAN-6.md` "D1 — Docs package + plumbing". Status and acceptance:
`docs/status/WP6-D1.md`.

## 1. The package: `manual/`

A separate Lake package next to IDEiL's, so the app's `lake build` never builds Verso:

- `manual/lakefile.lean`: `require subverso` and `require verso` from `eric-vergo/*` at `sbs`,
  `require ideil from ".."` (path: the docstrings of the API reference are IDEiL's own); pinned revs in
  `manual/lake-manifest.json` (verso `bcdd9406` = S6's dark theme, subverso `7202fb62`; Verso's own deps
  as its manifest pins them); toolchain `leanprover/lean4:v4.35.0` (IDEiL's). `lean_lib Manual`,
  `lean_exe ideil-manual` (`Main.lean`: `manualMain` with IDEiL's configuration).
- Updating the forks is a deliberate act: `cd manual && lake update verso subverso`, rebuild, look at the
  site, commit the manifest. Nothing follows `sbs` by itself.
- `require ideil from ".."` builds IDEiL's modules into IDEiL's own `.lake` (shared with the app build).
  IDEiL's `lean4lean` path dependency resolves through IDEiL's manifest (`../vendor/lean4lean`).
- Disk: `manual/.lake` ≈ 0.73 GB after the first build (Verso and its deps' oleans, the 210 MB
  `ideil-manual` executable); output `manual/_out/html-multi` ≈ 3.3 MB (`.gitignore`d).

## 2. The linking risk (checked first)

The manual's executable imports every page, so it imports — and links — every IDEiL module a page
documents. Three experiments on the spike (`manual/` with one page, `lake build`):

| Imported | Result |
|---|---|
| `Ideil.Core.Buffer`, `Ideil.Project.Serve` (externs in `libideil_c`), then `Ideil.UI.App` (all of `Ideil` that the editor uses, including `Lean.*` through the engines) | **links**: Lake links the `extern_lib`s of every package in the executable's dependency closure, so `libideil_c` (`lakefile.lean:39`) comes with `require ideil`. Nothing to do. |
| `IdeilGui.Raylib` | **fails**: 65 `@[extern]` functions whose C (`c/ideil_gui_*.{c,m}`) is not an `extern_lib` but the `moreLinkObjs` of the `ideil-gui` executable (plus raylib, AppKit, WebKit) |
| `IdeilSys.Mem` | **fails**: the globals `ideil_rt_root` (thread-local) and `ideil_rt_heaps` that `c/ideil_mem.h` declares and `rt-test`'s C defines |

**Decision: link stubs, generated.** `manual/lakefile.lean` has a target `docs_stubs_o` that, at build time,
reads `IdeilGui/Raylib.lean` (every `@[extern "name"]`) and `c/ideil_mem.h` (every `extern …;` line) and
writes `build/c/docs_stubs.c`: one `void name(void) { abort(); }` per function and a definition per global;
`extern_lib ideil_manual_stubs` links it. The manual never calls them (it runs no GUI code; the modules'
`initialize` blocks only make `IO.Ref`s). With it, the spike imported `Ideil.UI.App`, `IdeilGui.Raylib`,
`IdeilGui.Menu` and `IdeilSys.Mem` together, built, linked and generated the site; `{docstring
IdeilGui.Raylib.logoPath}` rendered. Generated from the sources, so a new extern needs no edit here; nothing
tracked is C (`docs/PURITY.md`, "The manual").

Rejected: (a) linking the real GUI objects and frameworks into the manual (`moreLinkArgs` copied from
`ideil-gui`, cross-package target fetches): duplicates the most fragile part of the lakefile (the SDK
selection, `docs/decisions/mac-sdk-tapi.md`) for no benefit; (b) leaving `IdeilGui.Raylib` / `IdeilSys`
undocumented: the API reference is to cover every module; (c) a separate docstring-extraction step
writing JSON: loses Verso's signature rendering, hovers and links, which need the declarations in the
environment.

Known limit for D4: **`IdeilGui.Main` cannot be imported** (it defines `main`, as does the manual's
`Main.lean`; two `main` symbols do not link). Its page shows its module docstring and declarations
another way (D4: a page that imports nothing from it and quotes the source, or the module moves its
`main` into a tiny root file). Not tried in D1. The same holds for the other executables' roots
(`Main.lean`, `EngineMain.lean`, test mains).

## 3. The API-reference mechanism (for D4)

Proven on one real module, `Ideil.Project.Serve` (`manual/Manual/Api/Ideil/Project/Serve.lean`):

- one page per module, file `manual/Manual/Api/<module path>.lean`, title = the module name, `tag :=
  "api-<module name>"`, `shortTitle` = the last component; included from `manual/Manual/Api.lean`
  (D4 adds a level per namespace if the list gets long);
- the page imports the module, opens with `{moduleDoc <Module>}` — a block command of `Manual/Meta.lean`
  that renders the module's `/-! … -/` docstrings as Markdown (headings as bold lines; code elaborated as
  Lean where it can be, as `{docstring}` does) — then `{docstring <Name>}` per public declaration, in
  sections if they help (Serve: "Servers", "Requests and Responses");
- `{docstring}` fails the build on a missing docstring (fields and constructors included) unless
  `verso.docstring.allowMissing` is set: the pages must not set it, so an undocumented public
  declaration breaks the docs gate. D1 added the missing field / constructor docstrings to `Serve.lean`
  (`Request`, `Resolved.forbidden`/`bad`, `Server`), behaviour unchanged;
- D4's generator can emit exactly this shape (module list from the libraries, declarations from the
  environment, filtered like C1's `ideil-doc-check`); `scripts/api-coverage.sh` regenerates and diffs.

## 4. Serving several sites: `Serve` keyed

`Ideil.Project.Serve` had one `current` server (a second root stopped the first). Now (interface contract):
`Serve.start root key` returns the running server of `key` when it serves `root`, else replaces that key's
server only; `Serve.stop key`, `Serve.stopAll` (the editor quits), `Serve.get? key`; the raw listener is
`Serve.listen root port?` (was `start`; tests). Keys: `Serve.docsKey = "docs"`; a blueprint's key is the
realpath of the project root (`Session.canonical`, computed in `App` — `Serve` stays free of `IO.FS`).
`AppJob.serveSite` / `.stopSite` keep their shape (the shell derives the key from `State.bpRoot`); the manual
has its own job `AppJob.serveDocs` and answer `AppMsg.docsServed`. Ports stay stable per root
(`preferredPort`), so the manual's `localStorage` (its Light / Dark / Auto choice) survives restarts; two
roots that hash to the same port fall back to a free one.

## 5. Help menu, commands

- `MenuTree` gains `Help` (last): Documentation (`helpDocs`), Key Reference (`help`, moved from View; the
  pinned name `helpKeys` is a `@[match_pattern]` alias of `help` — renaming the constructor would touch 32
  sites and the palette's stored MRU key for no behaviour change), separator, About IDEiL (`helpAbout`).
- macOS bar: `… Terminal, Window, Help` (AppKit's order); the C side sets `NSApp.helpMenu` (AppKit adds its
  menu search field). In the bar, About IDEiL is the native About panel (`orderFrontStandardAboutPanel:`, as
  in the app menu); from the palette or the terminal's `≡` menu, `helpAbout` shows the product line and the
  version as a message (there is no About panel in the terminal, and adding a backend hook for one palette
  entry was not worth a Backend/C change).
- Help: Documentation → `AppJob.serveDocs` → `Project.Docs.locate` (`IDEIL_DOCS=<dir>|off`, else
  `Contents/Resources/docs/html-multi` next to the executable, else `manual/_out/html-multi` from
  `.lake/build/bin`) → `Serve.start dir "docs"` → a web tab "IDEiL Documentation" (reused when one shows
  it); the terminal opens the standalone viewer, else the browser (B8's rules). No manual → the message
  says why (`IDEIL_DOCS=off`, a bad `IDEIL_DOCS`, or "run scripts/docs-build.sh").
- `IDEIL_DOCS` is not a config or cache file, so no harness default is needed; the tests that open the
  manual set it (gui-smoke's `d1_help_mouse`).

## 6. Bundle, freshness, gate

- `scripts/docs-build.sh`: fingerprint = sha256 over (path, sha256) of `manual/**/*.lean`, the manual's
  lakefile / manifest / toolchain, `mac/logo.png` and every IDEiL `.lean` (the docstrings' source);
  `manual/_out/.fingerprint` equal and the site present → "fresh", no build. Otherwise `lake build` in
  `manual/` (any warning fails), `lake exe ideil-manual --output _out`, then checks (pages, logo, local
  `marked`, dark theme, no network script/stylesheet). Shell `shasum` rather than `BlueprintCache`'s Lean
  fingerprint: it must run before anything is built and the inputs are plain files.
- `scripts/bundle-app.sh` runs it and copies the site to `Contents/Resources/docs/html-multi`; `--no-docs`
  skips both; `--test` checks the pages are there.
- `scripts/qa.sh` stage `docs` (after pty; `IDEIL_QA_DOCS=off` skips).

## 7. Offline: `marked`

Verso's Manual page template loads `marked` (the Markdown renderer of docstring hovers) from
`cdn.jsdelivr.net`. Offline that request fails and hovers show raw Markdown. Not a fork change (forks are
read-only for D1 unless blocked, and the page works): `Main.lean` adds Verso's own vendored copy
(`Verso.Code.Highlighted.WebAssets.marked`, MIT) as `-verso-data/marked.min.js`, which defines the same
global; the CDN tag stays and fails harmlessly offline. Worth an upstream fix (emit the vendored file and
reference it) when the forks next change: then this entry goes.

## 8. Conventions for D2 / D3 / D4 authors

- One Verso file per chapter under `manual/Manual/<Part>/`, imported and `{include 1 …}`d by the part's
  file (`Manual/Guide.lean`, `Manual/Architecture.lean`, `Manual/Api.lean`, `Manual/NonLean.lean`). Every
  chapter and section gets a `tag` (kebab-case, unique) so other pages can `{ref "tag"}[text]` it; D2's
  docs-coverage table can point at tags.
- Header: the four-line licence and authors block (C1's rule as changed by H1; no copyright line), `import VersoManual`, `import Manual.Meta`, `open
  Verso.Genre Manual`, `open IdeilManual`. Lines ≤ 100 codepoints; never break inside `{kbd}[…]`.
- Markup of `Manual/Meta.lean`: `{kbd}[Cmd-Shift-P]` (keys as the macOS menus show them; chords separated by a
  space; a backslash key is written `Cmd-\\`), `{menu}[Help ▸ Documentation]`, `{cmd}[Help: Documentation]`,
  `:::callout "note" | "tip" | "warning"`, `:::cards` (one block per card, first strong text the card's
  title), `:::hero` (landing page only), `{moduleDoc M}`.
- Write for a newcomer: no ticket names (WP…, QA…, round N), "IDEiL" spelling (brand-check), the user's
  words (menus and palette titles as they are). Facts checked against the code or a test.
- Screenshots (D2): `manual/static/shots/` is the plan's place; add it to `Config.extraFiles` in
  `Main.lean` when the first one lands.
- Run `bash scripts/docs-build.sh` before committing; it fails on warnings (a missing docstring, a bad
  `ref`, a bad role argument).
