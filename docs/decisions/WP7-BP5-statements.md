# WP7-BP5: informal statements on generated blueprint sites

Status: accepted (round 7, package BP5), from `docs/PLAN-7.md` §3.4 BP5 and the package brief (the
statement sources, extraction with plugins, page declarations after a rebuild). Evidence:
`docs/status/WP7-BP5.md`. The fork work is on verso-blueprint `feat/code-site-statements` (merged
into `sbs`); the fork's MANUAL ("Sites from Compiled Code") describes the data and the rendering.

## Choices

1. **Who reads the TeX.** IDEiL reads the project's sources and writes a statement per declaration
   into the generator's data; the fork renders whatever statement the data carries. The
   alternative, the fork reading a leanblueprint folder itself (`vbp code-site --latex DIR`), would
   put a TeX reader, LeanArchitect's attribute syntax and a Verso manifest reader into a generator
   whose input is otherwise plain data; any tool can now produce statements, and the fork stays
   one concern ("render a statement given as Markdown with TeX math").
2. **The statement's form in the data: Markdown with TeX math** (`$…$`, `$$…$$`), with an optional
   proof and title, and a project-level `texPrelude`. Docstrings are Markdown already; TeX prose is
   converted to it (every Markdown-active ASCII character of the prose escaped, formulas kept as
   written, display environments such as `align*` wrapped in `$$…$$`). A structured form (a list
   of paragraphs of text and formula runs) was the alternative: safer by construction, but it
   would need IDEiL to parse Markdown for docstrings; the Markdown form is read by the generator
   with md4c's no-HTML flag, so raw HTML is text in any case.
3. **Formulas as Blueprint math.** The generator turns each formula into the fork's own math
   element (`Informal.Math.Inline.bpMath`) with the prelude, not Verso's plain math: only the
   fork's element is rendered when the graph inserts a node view, and it is what carries a TeX
   prelude (as a written blueprint's `tex_prelude`). Macros therefore need no expansion in IDEiL:
   leanblueprint's `\newcommand` and `\DeclareMathOperator` become KaTeX `\def` lines (`\def`,
   because KaTeX predefines `\R` and refuses a `\newcommand` of it).
4. **Order of trust**, per declaration, first found wins: a built Verso blueprint's manifest, a
   leanblueprint folder's TeX, LeanArchitect's attribute docstring, a docstring with math. The
   manifest is read back from its rendered HTML (the written blueprint's own text, with its
   prelude from the front page's prelude table); the HTML reader keeps formulas, emphasis, code,
   lists and web links and drops every other element's markup and every attribute.
5. **What is followed.** TeX files are those BP7's detection lists plus what they `\input` or
   `\include`, only when the real path is inside the blueprint folder; PrimeNumberTheoremAnd's
   `\input{../../.lake/build/blueprint/…}` (LeanArchitect's generated TeX) is therefore not read,
   and its statements come from the attributes in the sources instead. Limits: 4 MiB per file, 256
   files and 16 MiB in all, 64 MiB for a manifest, 64 KiB of Markdown per statement, nesting 32.
6. **Extraction with plugins.** The extraction worker is `SharedRuntime.workerCommand`'s, with its
   check and its fallback; the plugins are what `lake --no-build setup-file` lists for a header
   importing the modules to read (asked only when a lakefile of the project precompiles, so a
   plain Mathlib project pays no Lake call). On Rokicki the code modules import nothing
   precompiled (Lake lists 0 plugins: the precompiled packages are imported only by the blueprint
   chapters, which the extractor leaves out as documents), so the difference there is the runtime
   alone; the fixture `tests/fixtures/autobp-plugin` shows a project the built-in engine cannot
   extract at all.
7. **Page declarations after a rebuild.** At the end of a successful blueprint build, and of a
   generated site's background regeneration, every web tab of the site forgets its page
   declarations and asks again (`State.webDeclsRefresh`), whether or not its page changed: the
   graph page's node declarations come from the manifest, which a rebuild can change alone.

## Defaults taken, pending the owner's review

- **The Lean side keeps the docstring** when the statement comes from that docstring (BP2: the
  Lean side always has signature and docstring), so a docstring-math statement appears in both
  columns.
- **A docstring counts as a statement only when it has a formula**; a docstring without math
  stays on the Lean side alone (the plan's "math in the docstring").
- **The proof is shown** (folded in the node view, below the statement in the card) when the
  source gives one (TeX `proof` environment, LeanArchitect's `proof :=`, the manifest's proof).
- **`\uses{…}` is read but does not add edges**: the generated graph's edges stay those of the
  compiled code.
- **The message line after generating counts the statements per source** ("statements 82 from the
  blueprint, 5 without").
- **A title is Markdown** like the text (TeX titles converted), shown bold before the statement.
