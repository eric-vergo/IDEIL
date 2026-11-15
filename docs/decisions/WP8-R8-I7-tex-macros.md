# A project's own TeX macros in the editor (R8-I7)

## Where the definitions come from

- **Chosen:** the places the generated sites read them. A Verso blueprint's `tex_prelude` string
  literals, found in its Lean files (only when the project is a Verso blueprint, `versoMarker?`), and a
  leanblueprint folder's TeX files through `CodeSiteStatements.texFilesRead`, the reader the generated
  code site uses (inside the blueprint folder only, following `\input`). Each text goes through
  `CodeSiteTex.prelude`, the sites' own parser, so the editor and the site understand the same
  definitions.
- Rejected: the built site's front page (`window.bpTexPreludeTable`), which the code site reads for a
  Verso blueprint. It is cheap, but it changes only after a rebuild, so a macro edited in the source
  would not take effect until the next build.
- Rejected: `.sty` files and the whole project tree. The sites do not read them; reading more than the
  site would make a formula draw in the editor and fail on the site.

## How LeAnTeX gets them

- **Chosen:** `LeAnTeX.Settings.macros` (KaTeX's `macros` option: name and body, the arguments counted
  from the `#n` in the body). One hash map per layout, no extra source text.
- Rejected: prepending the `\def` lines to every formula, as the sites do. It is exact for a
  definition that declares more arguments than its body uses, but every formula would then parse up to
  2,000 definitions and could pass `maxSourceChars`.
- The declared argument count is kept with `Settings.macros` as it is: a body that uses fewer arguments
  than it declares is given as `\@firstoftwo{body}{#k…#n}` (`TexMacros.bodyFor`), so LeAnTeX counts the
  declared number and drops the unused ones, as TeX does (`\newcommand{\f}[2]{#1}` takes two arguments
  in the editor, as on the site).
- `\let` is read in order as TeX reads it (`TexMacros.meaningsOf`): `\let\A\B` copies the project's body of
  `\B` at that point, or refers to LeAnTeX's built-in `\B` (a built-in string macro is copied by its body);
  a definition that is its own name is dropped, so the leanblueprint template's
  `\let\oldmathbb\mathbb` / `\let\mathbb\oldmathbb` leaves `\mathbb` as it is. The one case `Settings.macros`
  cannot express: a name let to a built-in command that the project then redefines (`\let\oldbb\mathbb`,
  then `\renewcommand{\mathbb}…`); the alias is left out, and a formula using it is rejected rather than
  drawn with the project's `\mathbb`. Expressing it would need LeAnTeX to accept `\let` aliases of its
  built-ins among its settings.

## When they are read

- **Chosen:** when the workspace root or its trust changes, after a save, and when the window gains the
  focus (the moments IDEiL already checks files changed elsewhere), one read at a time. The job stats
  the files first and answers "unchanged" when their stamp (paths, sizes, times) is the one it was asked
  with, so a focus change costs a listing and stats, not a read.
- Rejected: polling with the active tab's disk check (every 2 s): it would list and stat a blueprint's
  Lean files every two seconds.

## Trust

A folder in restricted mode reads nothing: the reducer does not ask, and the job checks
`Trust.forWorkspace` again. Reading the definitions runs nothing, but the brief asks that a restricted
folder be read for nothing; the formulas there use KaTeX's own macros until the folder is trusted.
