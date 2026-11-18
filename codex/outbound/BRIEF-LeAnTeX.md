# Review brief: LeAnTeX

**For the operator:** review output stays private until the repository is public.

Repository: `https://github.com/eric-vergo/LeAnTeX`, branch `main`, commit
`dd07b4d98b328872b31f770cb4d3bd2a7c7b1452`. Review that commit. Paths are relative to the repository
root. Run the tests, try to break the claims rather than read them, and be blunt. The repository also
has a manual (`manual/`, section 5); the review covers it as well as the code.

## 1. What the project is and claims

From `README.md`:

- "A TeX math renderer in pure Lean 4, ported from KaTeX, growing into a typesetter for documents. It
  depends on Lean's `Init` and `Std` only, so it can be used from any Lean program, including code that
  may not import the `Lean` package."
- "It aims at KaTeX parity in math mode: the same formulas accepted, the same errors for the others, the
  same boxes, glyphs and positions, laid out to a neutral display list that drawing back ends consume."
- "It has two limits of its own, so that a formula from a stranger costs no more than its length
  allows: on the tokens macros produce and arguments re-read (`Settings.maxTokens`) and on nesting
  (`Settings.maxNesting`), both far above what a formula written by hand reaches."
- "Every figure in this file, in `STATUS.md` and in `docs/` is printed by the command beside it from the
  committed corpora and fixtures ... A comparison that says 'to the sp' is exact: integers compared for
  equality."
- Back ends: "the escaping function proved to leave no `<`, `>`, `"` or `'` and to decode back to its
  input (less the characters XML cannot carry; that every `&` it writes starts an entity is read from
  its definition, not stated by that theorem) (that every writer passes all text through it is tested,
  not proved)".

The README's table "The figures, and how to reproduce them" is the core claim: parser 11,885 of 11,885
cases; layout 10,855 laid out as KaTeX does and 1,030 rejected by both; text 174 of 174 paragraphs and
1,691 words; formula boxes 12,166 of 12,750 the same to the sp; documents 87 of 87 developed with, 7 of 10
fresh; first held-out set 9 of 20 (8 of 20 blind); second held-out set 5 of 10, 374 of 400 lines, "run
once, nothing changed for them".

## 2. Building and running the tests

The README's own commands (Lean toolchain from `lean-toolchain`, through elan):

```
lake build --wfail
lake test
lake exe leantex-test --text
lake exe leantex-test --math-boxes
lake exe leantex-test --doc-table
lake exe leantex-test --doc-table heldout
lake exe leantex-test --doc-table heldout-2
lake build LeAnTeXTest.TextAxioms LeAnTeXTest.DocAxioms LeAnTeXTest.BackendAxioms LeAnTeXTest.TeXMathAxioms
LEANTEX_TFM_DIRS=/nonexistent LEANTEX_FONT_DIRS=/nonexistent lake test
git checkout e04b63b && lake test        # the first held-out set's blind run
```

`lake test` includes the bounded-work checks (`--bounds`: the command-line programs on hostile sources
under CPU and memory limits). `--show PREFIX` and `--show-layout PREFIX` print mismatched cases.

Expected: `lake build --wfail` and `lake test` pass. Without a TeX installation, the comparisons that
need TeX's metric files or Latin Modern are skipped, each with a note, and `lake test` still passes; say
which were skipped in your environment. The four axiom builds print `propext`, `Classical.choice`,
`Quot.sound` and nothing else. The comparisons against a browser and against LuaLaTeX
(`tools/check-display.mjs`, `tools/tex-render-compare.sh`, `tools/doc-render-compare.sh`) need KaTeX's
distribution and Chromium, or LuaLaTeX and macOS; the README says they are not part of `lake test` and
their figures are those of the last run. The regeneration commands in "Regenerating" need a KaTeX
checkout, Node and (for text) TeX Live; run them only if you have those.

## 3. Where to start

| File | Why |
|---|---|
| `README.md`, `STATUS.md` | the claims and their figures |
| `parity/REPORT.md`, `parity/LAYOUT.md`, `parity/DOC.md`, `parity/MATHBOX.md` | the printed reports |
| `LeAnTeXTest/Main.lean`, `LeAnTeXTest/Cases.lean`, `LeAnTeXTest/Layout.lean` | what `lake test` compares and how |
| `docs/layout.md` | the tolerances of the layout comparison |
| `LeAnTeX/Parse/Base.lean` | `Settings`, `maxTokens`, `maxNesting`, `argumentReadFactor` |
| `LeAnTeX/Parse/MacroExpander.lean`, `LeAnTeX/Parse/Parser.lean` | where the limits bite |
| `LeAnTeXTest/Bounds.lean`, `fixtures/hostile/` | the bounded-work checks |
| `LeAnTeX/Backend/Escape.lean`, `Svg.lean`, `Html.lean`, `MathML.lean`, `Proofs.lean` | the output writers and the escaping theorems |
| `LeAnTeX/OpenType/` with `docs/opentype.md` | the font reader on untrusted files |
| `THIRD-PARTY.md`, `LICENSE-KaTeX`, `LICENSE-KaTeX-fonts`, `fonts/README.md`, `fonts/MANIFEST.tsv` | provenance and licences |

Theorems: `LeAnTeX/Text/Proofs.lean`, `LeAnTeX/Doc/Proofs.lean`, `LeAnTeX/TeXMath/Proofs.lean`,
`LeAnTeX/Backend/Proofs.lean`, each described under "Proved and tested" in `docs/text.md`,
`docs/documents.md`, `docs/math-boxes.md`, `docs/back-ends.md`.

## 4. Questions, by stakes

### A. The agreement figures

A1. Run every command of the README's figures table and report the number each prints beside the
number the README, `STATUS.md` and the `parity/` reports state. Any difference is a finding.

A2. Is each comparison as strict as stated? Read the comparison code: for the parse trees, are all
fields (including source positions, warnings, error class, message, position and length) compared? For
layout, is every number of the box tree compared within the tolerance of `docs/layout.md`, or only some?
For "to the sp", is it integer equality with no rounding or normalisation before it? Can a case count as
matching when one side is missing or empty?

A3. "Rejected by both": for the 1,030 layout cases, is it checked that KaTeX's recorded answer is an
error, and the same one? Could a case LeAnTeX rejects for its own reasons be counted here?

A4. The held-out sets. The second set's files have one commit (`648d738`). Run
`lake exe leantex-test --doc-table heldout-2` at `648d738` and at `main`: is the figure the same? Look at
the library commits after `648d738`: did any change behaviour on that set? Is "run once, nothing changed
for them" true as worded? Do the same for the first set's blind run at `e04b63b`.

A5. Is anything counted from outside the committed corpora? The README says: "A corpus file that is
present locally but not committed is counted too, so a checkout with one prints larger totals
(`LEANTEX_COMMITTED_CORPORA=1 lake test` leaves such a file out; the manual runs the driver that way)".
Can that inflate a figure in a clean clone? Does `LEANTEX_COMMITTED_CORPORA` leave out exactly the
corpora that `.gitignore` lists, and nothing else (`LeAnTeXTest/Main.lean`)?

A6. The baselines (`parity/baseline.tsv`, `parity/layout-baseline.tsv`, `parity/doc-baseline.tsv`):
`lake test` fails when a case that matched no longer does. Can a regression pass because the baseline
was rewritten by `--update` and nothing else checks the totals?

### B. Bounded work on untrusted input

B1. With default `Settings`, find a formula of length n whose parse, layout, display list or SVG/HTML
output takes work or memory much larger than n allows despite `maxTokens`, `maxNesting`, `maxExpand` and
`argumentReadFactor`. Candidates: nested arguments read repeatedly, `\def` and `\newcommand` chains,
arrays with many columns, `\left…\right` nesting, sizes (`maxSize` is `none` by default, as in KaTeX)
such as `\rule` or `\kern` with huge lengths, stretchy delimiters of huge height, Unicode edge cases.

B2. The document front end (`LeAnTeX/Doc/`): its fuel and loops (`Doc/Front.lean`, `Doc/Blocks.lean`).
Find a LaTeX source that makes `leantex-typeset` or `leantex-render` run long, allocate a lot or not
end.

B3. The OpenType reader: a hostile font file (truncated tables, offsets out of range, huge counts,
CFF charstring recursion, composite glyph loops in `glyf`). Does it end with an error in bounded work?

B4. `LeAnTeXTest/Bounds.lean`: are its CPU and memory limits tight enough that a real violation would
fail it, and do its inputs exercise the worst cases you found?

### C. Output safety

C1. The theorems prove that `escape` writes no `<`, `>`, `"` or `'`, and that decoding gives the input
back less the characters XML cannot carry; that every `&` it writes starts an entity is read from the
definition of `escapeChar`, not proved (`docs/back-ends.md`). Is that reading right? `docs/back-ends.md`
also says "That the writers pass every text from the
source through `escape` is not a theorem." Find a path where text or an attribute value from the TeX
source reaches SVG, HTML or MathML output without `escape`: colours (`\color`, `\textcolor`,
`errorColor`), `\htmlClass`, `\htmlId`, `\htmlStyle`, `\htmlData`, `\href` and `\url` targets, font
names, equation labels, document titles, MathML annotations.

C2. With `trust := false` (the default), are `\href`, `\url`, `\includegraphics` and the `\html…`
commands refused or neutralised in every back end? With `trust := true`, is the URL protocol check
(`LeAnTeX/Parse/Ops.lean`) sound against `javascript:` written with entities, case, whitespace or
control characters?

C3. `exists_def_of_mem_picture_body`: is every `<use>` in the output of the function the back end calls
covered, including HTML output with inline SVG?

### D. Theorems and dependencies

D1. For each theorem in the four `Proofs.lean` files: is it stated about the function the library
calls, is it non-vacuous, and does the prose in `docs/` say exactly what the statement says?

D2. "Depends on Lean's `Init` and `Std` only": check `lakefile.lean` and every `import` of the library
(not the tests and tools).

### E. Licences and provenance

E1. `THIRD-PARTY.md` lists what is derived from KaTeX 0.19.1. Is anything derived from KaTeX, or from
another source, not listed, or listed without its module docstring's "References"? Is the MIT notice
reproduced as the licence requires?

E2. Fonts: do the files in `fonts/newcomputermodern/` match `fonts/MANIFEST.tsv` (size and SHA-256)? Is
the GUST Font License's text present as its terms require?

E3. Read the section on data from KaTeX's fonts (metrics, fixed paths, measured advances). Is the
reasoning about the SIL Open Font License sound as written, and is anything missing (the MnSymbol paths
are attributed only through KaTeX's comment)?

### F. Documentation

F1. **Give a list of every statement in `README.md`, `STATUS.md`, `docs/` and the manual's sources
(`manual/`) that is stronger than what the code, the tests and the proofs support**, with file and line.

## 5. The manual

`manual/` is a Lake package that builds a Verso site (Verso is the Lean documentation tool) from Lean
sources: the manual is itself a Lean program. Review it as a document a newcomer would use and as a
set of claims, and review the machinery that is meant to keep it from drifting away from the code.

**What it is and how to build it.** From the README's "Manual" section:

```
cd manual
lake exe leantex-manual        # writes the site to manual/_out/html-multi
```

(`lake exe leantex-manual-api` in `manual/` writes the API reference's pages after a module is added,
removed or renamed.) Open `manual/_out/html-multi/index.html` through a local web server, for instance
`python3 -m http.server --directory _out/html-multi` from `manual/`. The build compiles every Lean
example, typesets every picture with LeAnTeX, quotes lists from `docs/` and runs the test driver for
the agreement chapter. The first build fetches pinned dependencies (Verso) and builds them, which is a
large download: ask the operator before running it, and if you do not, review the sources and say so
under **Not reviewed**. The workflow `.github/workflows/manual.yml` builds the site and uploads it as
an artifact; it runs only when started by hand and has not been run on GitHub. The site is not
published anywhere.

**Parts** (sources in `manual/LeAnTeXManual/`):

- Getting Started: adding LeAnTeX to a project; a formula, a paragraph and a small document, each
  written as SVG.
- Guide (`Guide/`): math (parser, the KaTeX-compatible layout, the TeX-rule layout, when each is
  used, fallbacks); text; documents (including "What a Full LaTeX Has That This Does Not"); fonts and
  metrics; back ends (SVG, HTML, MathML, "What the Back Ends Do Not Do"); macros; untrusted input.
- Agreement with TeX and KaTeX (`Agreement.lean`, `AgreementMeta.lean`): the README's figures table
  quoted, a table of the same figures beside what the test driver printed in the build, and the
  text, formula-box and document agreement sections of `docs/`.
- What Is Proved (`Proofs.lean`): each main theorem restated, what it establishes and does not, and
  a table of every theorem of the four `Proofs` modules with the axioms it rests on.
- API Reference (`Api.lean`, `Api/`): a page per module, from the docstrings.
- Licences (`Licences.lean`): quotes the repository's notices.

**What is meant to keep it true.**

- Every code block is compiled by the build; pictures are the library's output for the code shown
  (`{svgOf}`, `{pagesOf}`, `{htmlOf}` in `Meta.lean`).
- Theorems are restated as `example`s that must be proved by the real theorem. If a theorem is
  weakened, renamed or its hypotheses change, the manual stops building. A theorem made stronger is
  not noticed.
- The axiom table is read from the compiled library; the build fails on an axiom other than
  `propext`, `Classical.choice`, `Quot.sound`.
- The agreement page runs the test driver (`leantex-test`, with `LEANTEX_COMMITTED_CORPORA` set so
  that an uncommitted local corpus is left out) and looks for whole numbers (`containsNumber`: no
  digit before or after) in the line the driver prints for each figure of the README; the figure's
  wording must occur in the README's section; a figure that needs TeX's metric files or Latin Modern
  is marked "not regenerated" when the build machine lacks them.
- Lists of what is supported and what is not are quoted from `docs/*.md` at build time
  (`{quoteSection}`), not retyped.
- A public declaration without a docstring fails the build unless `manual/api-allow.txt` names it;
  the file lists six `where`-clause helpers, each with its reason, and the build fails on a line no
  longer needed.
- Each embedded SVG or HTML sample is checked for script, event handlers, embedded documents and
  external references before it is embedded (`inertProblem?` in `Meta.lean`).

**Known gaps, so you need not rediscover them.**

- Pictures are embedded as `data:` URLs in `<img>` elements, so the glyphs in them cannot be
  selected, copied or searched (the HTML samples, shown in a frame, are text).
- The agreement chapter's regenerated rows depend on the TeX metric files (and Latin Modern) being
  installed on the machine that builds it; without them the rows say they were not regenerated and
  the README's figure is the committed record.
- Verso's own search page logs a preload warning in the browser.
- The workflow has not been run on GitHub; the site is not published.

**Questions about the manual.** Cite the page (its title) and the source file.

M1. Accuracy. Does any sentence in "Agreement with TeX and KaTeX" or "What Is Proved" claim more than
the code, the theorem statements or the recorded figures establish? Name the sentence and the source
that falls short. Are the tuned-to sets (the reference documents, the fresh documents, the formula
boxes) and the held-out sets described without overstatement wherever a figure appears, including in
the Guide and Getting Started? Is the second held-out set's "run once, never tuned to" supported by
the repository's history?

M2. Exactness of scope. Is the description of which LaTeX is supported and which is not (the Guide's
"What a Full LaTeX Has That This Does Not", "What the Front End Understands", "What It Does Not Do",
"What the Back Ends Do Not Do") exact: is each thing listed as supported supported, each thing listed
as unsupported unsupported, and is anything a LaTeX user would expect missing from both lists?

M3. Can the checking machinery be fooled? In each case describe the input or edit that keeps the
build green while the page says something false, or say why you could not find one.

- The restated theorems: what does an `example` proved by the real theorem fail to notice besides a
  strengthened theorem (a restatement weaker than the prose beside it; prose that says more than the
  restatement)?
- The axiom table: does it cover every theorem and helper of the four modules, and could one be
  omitted or listed with fewer axioms than it uses?
- The agreement page: can a figure be matched by a different number in the same line, or by the wrong
  line (the text row matches the line breaker's line, the documents row a total of the two sets)? Does
  "regenerated" mean what a reader would take it to mean? Can the row for a figure that needs metric
  files be misread as regenerated?
- Quoting of `docs/*.md` at build time: can a heading rename or a moved section silently quote the
  wrong text or nothing?
- The six allow-listed helpers, and the rule that a public declaration without a docstring fails.
- The safety check on embedded SVG and HTML output (`inertProblem?`): it looks for substrings after
  lower-casing and for event-handler attributes. Find output of the library, from a hostile formula
  or document source, that passes it and still runs script or loads something.

M4. Completeness and usability for a newcomer. From "Getting Started" alone, can someone add
LeAnTeX to a Lake project (including supplying the fonts, which Lake does not copy), typeset a
formula, a paragraph and a document, and get an SVG or HTML file? What is missing, misleading or out
of order? Which public API a user will meet (`Settings`, the back ends' options and fonts, error
values, the command-line programs) is undocumented, or documented unhelpfully?

M5. Examples. Are they idiomatic Lean and the intended way to use the library? Would they compile in a
fresh project the way a reader would write them?

M6. Presentation. Structure and navigation (the API reference has a page for each of about a hundred
modules), page weight (pictures are embedded in the pages), the alternative text of pictures (it is
the source the picture was typeset from: is that what a reader who cannot see the picture needs?),
light and dark rendering, narrow screens.

## 6. What to send back

One Markdown file. For each finding: **severity** (S1 a wrong result shown as right, a stated bound or
figure that does not hold, or unsafe output; S2 another defect; S3 wording), **where** (file and line at
the commit above), **what**, **reproduction** (commands or a minimal input; say **run** or **read**), and a
one-line suggested fix if you have one (for a finding about the manual, give the page title and source
file in place of file and line, and say whether you built it). Then the list asked for in F1, the table of figures you
reproduced (command, printed, stated), and a section **Not reviewed**: what you did not reach and every
command you could not run, with why.
