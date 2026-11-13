# WP7-BP4c: the blueprint site generator shipped in the app

Status: accepted (round 7, package BP4c). Evidence: `docs/status/WP7-BP4c.md`. Builds on
`docs/decisions/WP7-BP4-generated-site.md` (where IDEiL looks for the generator),
`WP7-BP4b-generated-site-complete.md` (Graphviz, the headline, `LEAN_SYSROOT`) and
`WP7-EN9-shared-runtime-worker.md` (the launcher and the runtime check).

Before this package the generated blueprint site needed `IDEIL_BLUEPRINT_GENERATOR` or a `vbp` built
inside the project: the installed app said "no site generator" (`QA10-BP4c-01`).

## 1. Where the generator is built

**Chosen: a Lake package of its own, `generator/`, beside `manual/` and `proofs/`.** It requires
verso-blueprint, verso and subverso from the owner's forks; `generator/lake-manifest.json` pins them
and their dependencies at the revisions the shared test projects use (`/tmp/rok5`, `/tmp/noper5`;
`docs/PLAN-6.md` "Test projects", BP4b's step 12): VersoBlueprint `5c89fe5d`, verso `ea2e2ab3`,
subverso `7202fb62`, verso-slides `b43d452d`, ProofWidgets `df72b022`, lean-vir `225218e1`, Cli
`c24fe607`, Illuminate `f77493ba`, plausible `dfa4f381`, MD4Lean `31907cc1`.
`tests/build/generator_build.sh` checks that the first three equal the test projects'.

| Way | Verdict |
|---|---|
| `generator/`, its own workspace (chosen) | Nothing in IDEiL imports it, so IDEiL's library gains no Verso dependency; its workspace is the fork's, so Lake builds `vbp` exactly as a project would. |
| A `require VersoBlueprint` in IDEiL's lakefile | Rejected: IDEiL's own workspace would resolve Verso, ProofWidgets, verso-slides and lean-vir on every build, test and suite. |
| A target of `manual/` (which already has verso and subverso) | Rejected: the manual's workspace would gain verso-blueprint and its dependencies, and every docs build would resolve them; the manual's pins and the generator's would be tied together. |
| Copy a test project's built `vbp` | Rejected: not built from a pinned source by IDEiL's build, and `/tmp` goes at a reboot. |

`scripts/generator-build.sh` fills `generator/.lake/packages` from checkouts already on the machine
(in order: `IDEIL_GENERATOR_SOURCES`, the main checkout's `generator/.lake/packages`,
`manual/.lake/packages`, the forks' clones beside the repository, the test projects' packages): a
checkout at the pinned revision with no local change is copied as an APFS clone (its build comes
with it), a repository that holds the revision is cloned locally and checked out at it. It never
fetches unless given `--fetch`, and Lake then builds with `GIT_ALLOW_PROTOCOL=file` and `--no-cache`,
so a package Lake would fetch stops the build. A missing pin stops it with a message that names the
package, its revision, `IDEIL_GENERATOR_SOURCES`, `--fetch` and `bundle-app.sh --no-generator`.
Measured: with `generator/.lake/packages` removed, the fill took the fork's verso-blueprint from the
owner's clone and the rest from the manual's and the Rokicki copy's packages and built everything in
90 s, offline; the library came out the same size and wrote a byte-identical Rokicki site.

## 2. How it ships and runs

Measured (`ls -l`): verso-blueprint's statically linked `vbp` is **237,525,104 bytes**; the same
objects linked against the toolchain's shared runtime, `libideil_vbp.dylib`, are **53,608,560
bytes**. So the generator ships the way EN9 ships the engine: the library in
`Contents/Frameworks`, run by the existing launcher,

    ideil-engine-rt <IDEiL's toolchain>/lib/lean …/Contents/Frameworks/libideil_vbp.dylib code-site …

after the toolchain's runtime libraries passed the same check (`SharedRuntime.check`: sizes, then
sha256 against the hashes compiled into the app; the verdict is shared with the engine worker's).

* **The entry.** The launcher calls the library's exported `ideil_engine_main`, which
  `c/ideil_engine_entry.c` defines as a call of the hidden `main` Lean compiles for an executable's
  root. The generator package compiles that same file into its library, so the launcher and the C
  file are reused unchanged. Alternatives: a second launcher (a new C file doing the same thing), or
  an entry name chosen per library (a change to EN9's launcher and its tests); neither buys anything.
* **Which toolchain.** The generator's code is compiled by IDEiL's toolchain (4.35.0) and runs on
  that toolchain's runtime, the one the app already needs (`Ideil.Rt.sysroot`); the project's own
  toolchain is passed as `LEAN_SYSROOT`, as BP4b set up, for the headline's import. A project on
  another toolchain still gets its site; its headline reads "Not compared: The compiled challenge
  module could not be read. (failed to read file '…/Comparator/Challenge.olean', incompatible
  header)" (checked on a Lean 4.34.1 project with a Comparator challenge, through the bundled
  generator).
* **When it cannot run.** A runtime that fails the check: the project's own `vbp` when it has one,
  else the message line says "…: IDEiL's own generator cannot run: the runtime library … is not the
  one IDEiL was built with (…)". `IDEIL_BLUEPRINT_GENERATOR` still comes first.
* **Unchanged:** the generator is a child process at utility class through the existing spawn path,
  only in trusted folders.
* **Time** (Rokicki's data, `--no-comparator`, timing lock, load 9-11, three runs each, wall):
  library 1.97 / 1.42 / 1.44 s, static 1.69 / 1.37 / 1.40 s; the first run loads the library cold.
* **No builder's path.** MD4Lean's C wrapper records the paths of `lean.h` and of itself (assertion
  file names) in its object; the static `vbp` of the test projects carries them too and would fail
  PV3's `paths` check. `generator/lakefile.lean` compiles that one file again with
  `-ffile-prefix-map` and links it in place of MD4Lean's object (MD4Lean's sources unchanged); the
  library then holds no `/Users/` string.

## 3. The bundle

`scripts/bundle-app.sh` builds it after the engine (`# BP4c begin/end`), copies it to
`Contents/Frameworks/libideil_vbp.dylib`, refuses a Homebrew reference or an rpath, signs it, and
writes `BUILD-OUTPUTS.json` after it (before the app is signed); `--no-generator` leaves it out.
`BUILD-INPUTS.json` records the pins (`generator`: each package's revision and the manifest's hash).
`scripts/product-check.sh static` covers the library; PV3's provenance check covers it as a file
of `Contents/Frameworks`. `--test` adds `generator_problems` (the library equal to the build's,
runnable on the installed toolchain, its licence texts identical to the sources, Credits naming
every component) and the hidden flow `tests/gui/t1b.sh bundle-codesite`.

Sizes (all files' bytes, without the manual and the Reference, `--no-docs`): the test flavour
421,931,156 → 475,246,581 bytes (+53,315,425); the product 421,913,964 → 475,229,389 (+53,315,425).
With the manual and the Reference (LB2: 702,909,431 bytes) the product grows by the same amount.

## 4. Graphviz

The generator lays the graph out while it builds the site when `dot` is on its `PATH`, else the page
does. IDEiL does not bundle Graphviz and does not lay graphs out itself (the owner's choice). It says
which happened at the end of the build message (`SiteGenerator.layoutNote`): it finds `dot` on the
`PATH` the generator inherits as the generator does, and trusts the generator's own warning
(`Blueprint graph: no Graphviz …`) over that when the `dot` it found did not run. An app started from
the Finder puts the toolchain's, Homebrew's and `/usr/local`'s `bin` before its `PATH`
(`c/ideil_gui_cocoa.m`), so a Homebrew Graphviz is used without any setting.

The build message used to be replaced at once by "Serving…" and the tab's "Opening /" on a first
open (`QA10-BP4c-02`); it now travels with the open (`SiteOpen.note?`) and is the message once the
tab is open.

## 5. Licences

Every component in the library or in the sites it writes, with the licence its own files state;
texts in `vendor/licenses/` (shipped in `Contents/Resources/licenses`, the manual's Licences page),
named in `mac/Credits.html` and `docs/THIRD-PARTY.md`.

| Component | Where | Licence, as its files state | Text |
|---|---|---|---|
| verso-blueprint (Lean FRO LLC) | library | source headers: "Apache 2.0 license as described in the file LICENSE"; **no LICENSE file in the repository** | `Verso-Blueprint-Apache-2.0.txt` (the notice + SubVerso's Apache 2.0 text) |
| Verso, SubVerso, verso-slides, Illuminate (Lean FRO LLC) | library | Apache 2.0 (`LICENSE`) | `Verso-Apache-2.0.txt`, `SubVerso-…`, `Verso-Slides-…`, `Illuminate-…` |
| MD4Lean (Jz Pan), md4c (Martin Mitáš) | library | MIT | `MD4Lean-MIT.txt`, `md4c-MIT.txt` |
| D3 7.9.0 | library, sites | ISC | `D3-ISC.txt` |
| d3-graphviz 5.6.0 | library, sites | BSD 3-Clause | `d3-graphviz-BSD-3-Clause.txt` |
| @hpcc-js/wasm 2.20.0 (in d3-graphviz) | library, sites | Apache 2.0 | `hpcc-js-wasm-Apache-2.0.txt` |
| Graphviz 12.1.0 as WebAssembly (in @hpcc-js/wasm) | library, sites | EPL 1.0; source at gitlab.com/graphviz/graphviz, tag 12.1.0 | `Graphviz-EPL-1.0.txt` |
| Expat (in the Graphviz module) | library, sites | MIT | `Expat-MIT.txt` |
| KaTeX 0.16.22, marked, Popper, Tippy.js, elasticlunr, fuzzysort, W3C combobox (Verso's) | library, sites | as for the manual | existing files |
| reveal.js 5.1.0 (verso-slides) | library | MIT | `reveal.js-MIT.txt` |
| highlight.js styles (verso-slides) | library | BSD 3-Clause | `highlight.js-BSD-3-Clause.txt` |
| marked 11.1.1 (verso-slides) | library | MIT (same text as Verso's) | `marked-MIT.txt` |
| Source Sans Pro (reveal.js theme font) | library | SIL OFL 1.1 | `Source-Sans-Pro-OFL-1.1.txt` |
| League Gothic (reveal.js theme font) | library | its `LICENSE` names the SIL OFL and links it, **without the text** | `League-Gothic-OFL.txt` (as shipped) |
| Lato, Montserrat, Open Sans, News Cycle, Quicksand, Ubuntu (reveal.js theme fonts from Google Fonts) | library | **no licence text in verso-slides** | none; named in Credits |

Flagged for the owner, not guessed: the missing `LICENSE` of verso-blueprint (upstream too); the six
Google Fonts families without a licence text and League Gothic's licence file without the OFL text;
the app now distributes Graphviz (as WebAssembly, inside d3-graphviz) under the EPL 1.0, whose
object-code terms the notices above follow by naming where its source is. The slide decks' assets
are in the library only because verso-blueprint links verso-slides; generated sites do not use them.

## Defaults taken, pending the owner's review

1. The generator ships as a library on the shared runtime (53.6 MB), not as the static `vbp`
   (237.5 MB); a runtime that fails the check falls back to the project's own generator, else a
   message (no static fallback in the bundle).
2. The launcher and its entry file are reused; the library's entry is named `ideil_engine_main`.
3. `generator-build.sh` looks for pinned sources in the forks' clones beside the repository and in
   the test projects under `/tmp` as well as in `IDEIL_GENERATOR_SOURCES`; network only with
   `--fetch`.
4. The build message replaces the web tab's opening message on a first open.
5. `BUILD-INPUTS.json` records the generator's pins in every bundle, `--no-generator` too (the outputs
   say whether the library is there).
6. The fonts without a licence text are named in Credits as such rather than left out.
