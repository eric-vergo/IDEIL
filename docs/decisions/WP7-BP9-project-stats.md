# WP7-BP9: project statistics captured with the render model

The owner decided (2026-11-12) that blueprint sites get a Project Stats page ("first look plus
trust rows"), with whole-project numbers computed in the verso-blueprint fork and no git data.
This package captures the data; BP10 adds the headline, BP13 the page. The fork work is on
branch `feat/project-stats`: `Stats/Source.lean` (line scanner), `Stats/Repo.lean` (identity),
`Stats/Data.lean` (the structure), `Stats/Collect.lean` (capture), `RenderModel.lean` (fourth
tuple member, `stats` overview), the JSON schema `doc/schemas/project-stats.schema.json`.

## Choices

1. **Which modules are the project's.** The design says "environment modules whose source lies
   under the workspace root and not under `.lake`". Lake does not pass `LEAN_SRC_PATH` to the
   modules it compiles (checked: it is unset inside `lake build`), so the source directories are
   found from what is there: the project root, every package directory inside it (the parent of
   each library directory `…/.lake/build/lib/lean` on the library search path that is not under
   `.lake/packages`), their non-hidden subdirectories, and any `LEAN_SRC_PATH` entries inside
   the project. A module is the project's when its file exists in one of them. Alternatives:
   loading Lake's workspace configuration in the capture (rejected: heavy, ties the capture to
   Lake's API), or requiring `LEAN_SRC_PATH` (rejected: absent where the capture runs).
2. **"Not in the build" is decided per file, in three classes**: imported by the generator (a
   module of its environment), compiled (not imported, but a library directory of the project
   holds its `.olean`) or in no build. Alternative: imported or not (rejected: Rokicki's
   `RokickiConstant.lean` is built by `lake build` but not imported by the blueprint, and would
   have been reported as outside the build).
3. **Files are read again when the generator runs** (`ProjectStats.refreshWorkspace`, called
   by both generator entry points after the resident substitution). The model is captured when
   the generator is compiled, and Lake does not rebuild it when only the README, the licence or
   a module nothing imports changes. The refresh keeps the environment-derived parts and does
   nothing when the working directory's manifest names another root package.
4. **Per-chapter progress is computed when page addresses are known** (`chapterProgress`,
   `ProjectStats.withChapters` over the finished graph nodes), since node addresses do not
   exist at capture time. The captured `chapters` list is empty; BP13 fills it when rendering.
5. **Progress buckets are the graph's fill statuses** (`Graph.ProofStatus`: not ready, ready,
   incomplete, formalized, formalized with ancestors), so the bars and the graph colours (BP11's
   shared tokens) say the same thing. Unknown-reference placeholders are not nodes.
6. **The headline is a reserved `headline : Option Json`**, `null` until BP10 defines its shape
   (the Comparator challenge rule).
7. **Trust classes come from BP8's `AxiomClass`** on each node declaration's captured axioms;
   "sorry of its own" is the recorded proof status's direct evidence
   (`ProvedStatus.containsExplicitSorry`), "through a dependency" any other `sorryAx` or sorry
   evidence.

## Defaults taken, pending the owner's review

- **What counts as a declaration**: theorems, definitions (abbreviations included), instances
  (any declaration registered as an instance), structures, classes, inductives, axioms and
  opaques. Not counted: constructors, recursors, `noConfusion`, matchers, structure projections,
  equation lemmas, constructor injectivity and `sizeOf` theorems, and names Lean marks internal.
  Private declarations count. Declarations of `module` files imported without `import all` are
  counted as far as the importing environment has them.
- **Line classes**: a whitespace-only line is blank wherever it is (also inside a comment); a
  line with anything outside comments is code; a last line without a final newline counts.
  Noperthedron therefore has 13,616 lines where `wc -l` says 13,615 (one file has no final
  newline).
- **What is scanned**: every `.lean` file under the project root outside hidden directories
  (`.lake`, `.git`, …), symbolic links not followed. Vendored or generated Lean files inside the
  root count (Noperthedron's `CayleyKernel/Gen`, 95 files).
- **README description**: the first block of prose after headings, badges, HTML, tables and
  code; inline Markdown reduced to plain text; cut at a word after 600 characters.
- **Licence guess**: an `SPDX-License-Identifier:` line wins; otherwise phrases of the common
  licences. GNU licences get the version's identifier without `-only`/`-or-later` (the licence
  text does not say which). JSON field name `license` (the SPDX spelling); the page text may
  say "licence".
- **Package addresses** lose any user name or password before they are recorded.
