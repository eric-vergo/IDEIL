# WP7-BP5 status: the LaTeX column on generated sites, extraction with plugins, reload after a rebuild

Worktree `../IDEIL-wt-bp5`, branch `wt-bp5` (from `e9217b50`). Spec: `docs/PLAN-7.md` §3.4 BP5 and
the task brief (three added points: the statement sources including attribute docstrings, the
shared-runtime worker for extraction, the web tab's page declarations re-read on build end).

Preconditions BP4, BP4b, BP7, BP3, FX4, EN9: all in `/tmp/ideil-merged/`.

## Steps

- [x] 0. Worktree, the two links, `.lake`, `manual/.lake`, `proofs/.lake` cloned; `leantex` at the
      pinned `370b7f88` in all three.
- [x] 1. Fork: verso-blueprint `feat/code-site-statements` off `sbs` `5c89fe5d` (worktree
      `.worktrees/code-site-statements`, the fork's `create-worktree`, reference sync skipped):
      `Declaration.statement` (text, proof, title, source; Markdown with TeX math) and
      `Project.texPrelude` in the data and schema; the statement as the node's statement block
      (its formulas as Blueprint math after the prelude, so the graph's node view renders them),
      the proof as its proof block; front page counts; search; Lean and browser checks; MANUAL.
- [x] 2. IDEiL: `Ideil/Project/CodeSiteTex.lean` (leanblueprint environments, macros as a KaTeX
      prelude, TeX prose to Markdown; linear with a brace table, bounded nesting and output),
      `Ideil/Project/CodeSiteStatements.lean` (manifest HTML back to Markdown, TeX files inside
      the blueprint folder only, LeanArchitect attribute docstrings, docstrings with math; merged
      in that order of trust, counted per source); `CodeSite.dataJson` and the message carry them.
