# R8-P4 status: PILean figures in blueprint sites and in the IDE

Seat O3, worktree `IDEIL-wt-r8-p4`, branch `wt-r8-p4`.

## Done

- **PILean** (`eric-vergo/PILean`, public, `main`): `Svg.isInert` / `Svg.inertProblem?` (strict check
  that an SVG runs no script and loads nothing; 78 checks on hostile SVG, every gallery SVG accepted);
  the adapter package `verso/` (`pilean-verso`, library `PILeanVerso`): the directive `figure`, the role
  `figref`, the page `{figure_list}`, the term `site_figures%`, the generator wrapper `withFigures`
  (render, inert check, folder check, `--check-figures`, `--strict-figures`, `--figure-repo`,
  `--figure-commit`, `--figure-source-prefix`); the worked example `verso/example/` (function plot, data
  plot, graph of a relation, animation, each with its theorem), its checks (`lake test`,
  `tests/check-site.sh`, `tests/browser_check.py`).
- **Fork**: no change needed; no hook branch. The adapter uses Verso's public extension points
  (`block_extension`, `inline_extension`, `@[directive]`, `@[role]`, `@[part_command]`,
  `TraverseState.extraDataFiles`, domains) and verso-blueprint's public numbering and anchor helpers.
- **IDEiL**: image tabs read PILean's source record (`Ideil/UI/ImageSource.lean`), the manifest verdict
  (`App.imageVerdict`), the source line in the GUI (`PxImage`, target `image.source`) and the terminal,
  `g` / a press goes to the declaration (`RunImageSource`); unit `LeanTests.ImageSource.run`, scenario
  `image_source_line`, flow `image_source`; manual guide and architecture lines, FEATURES row, S-28.

## Pins

None moved: the adapter pins the forks at the heads IDEiL already pins (verso `ea2e2ab3`, subverso
`7202fb62`, verso-blueprint `cd3f3c51`).

## Defaults taken, pending the owner's review

1. Directive name `figure` (a directive with an optional caption body), not a block command.
2. Figures numbered with their own counter in the Blueprint's numbering scheme (`sub`: "Figure 1.1.1";
   `global`/`local`: "Figure 3").
3. Dark twins only for plots and graphs in PILean's light colours; other figures shown as they are.
4. SVG by default, shown with `<img>` (no inline SVG, no `<object>`); animations: animated SVG with the
   still frame under `prefers-reduced-motion`; no play/pause control.
5. `proves :=` refuses a theorem with `sorry` or a non-standard axiom, and one whose statement mentions
   neither the figure nor a declaration of the figure's module that the figure uses directly.
6. Repository links in GitHub's form `<repo>/blob/<commit>/<prefix><file>#L<line>`; the commit defaults to
   `git rev-parse HEAD` when a repository is given.
7. A file left in the figures folder from an earlier build is reported, not fatal (`--strict-figures` makes
   it fatal).
8. IDE: an SVG file still opens as text (no SVG image tab); the record is shown on PNG, APNG and GIF tabs.
   The key `g` goes to the declaration (no VS Code equivalent).
