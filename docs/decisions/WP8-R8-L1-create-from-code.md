# R8-L1: Blueprint: Create from Code (BP6)

Status: accepted (round 8, batch R8-L1), from `docs/PLAN-7.md` §3.4 BP6 and the batch brief. Evidence:
`docs/status/WP8-R8-L1.md`.

## Choices

1. **Input: the generated site's data, not a new extraction.** The command reads `code-site.json`
   (`verso-blueprint-code-1`) in the project's generated-site folder: the declarations, their
   modules and uses, and the informal statement and proof the generator already found (a built
   Verso blueprint's, a leanblueprint folder's TeX, a LeanArchitect attribute's, a docstring with
   math). Without that data the command says to open the generated site first; it does not start a
   generation itself, which would run the project's code behind a command that only writes files.
2. **Where: a new folder beside the library.** `blueprint/` in the project root, or `blueprint-2/`
   … when taken, after a dialog (Cancel selected). An existing folder is never written to, so there
   is no Replace: the brief's "nothing overwritten without a question" is met by never overwriting.
   The folder is filled under a temporary name in the project root and renamed into place.
3. **A Lake package of its own.** The blueprint requires the project by path (`..`) and the forks
   by git at the revisions of `generator/lake-manifest.json`, compiled into IDEiL, so the pins move
   with the generator's. Its `lake-manifest.json` is written, not resolved (resolving would need the
   network): the project as a path entry, each package of the project's own manifest as a path entry
   into the project's packages folder (so Mathlib and the rest are the project's built copies and
   nothing is written into the project), then the generator's pinned packages the project lacks, in
   the blueprint's own `.lake/packages` (Lake fetches them on the first build unless the project
   already has them). Alternatives: sharing the project's packages folder (`packagesDir`), which
   would write the forks into the project's `.lake`; or no manifest, which needs `lake update` and
   the network.
4. **Untrusted text.** Names, docstrings, statements and TeX reach the generated Lean and Verso
   source only through `litOf` (Lean's own string quoting) and Verso inline text with every ASCII
   punctuation character escaped, white space folded and control characters dropped; formulas and
   inline code as code spans, which hold anything but a backtick (one with a backtick stays text).
   Labels are made by IDEiL from letters, digits and `_` (a label with a guillemet or a control
   character does not survive verso-blueprint's label handling); chapter files are numbered;
   module names go into `import` lines only as guillemet-quoted components without guillemets or
   control characters, else the module is left out and named in the README.
5. **What a node holds.** The statement the generator found, else the docstring (a plain docstring
   too: the plan's "docstrings as statements"), else a placeholder; a proof block for every theorem;
   statement and proof uses as labels of the declarations the blueprint shows. Private declarations
   are left out (a `(lean := …)` cannot name them). Every non-theorem kind is a definition, as the
   generated site numbers them.

## Defaults taken, pending the owner's review

- The command's name and place: **Blueprint: Create from Code**, palette only (menu exemption list),
  as Extract from Code and Open Site Generated from Code.
- The folder name `blueprint/`, then `blueprint-2/`, `blueprint-3/` …; no free-form name.
- In a restricted folder the command opens the trust prompt and does not run itself after Trust
  (run it again); VS Code re-runs nothing either.
- After writing, the new folder's `BlueprintMain.lean` opens (VS Code shows the result of a command
  that creates files by opening one).
- The project's TeX prelude (`texPrelude` of the site data) is not carried over; formulas that use
  project macros need the prelude added by hand.
- Private declarations are left out of the blueprint.
