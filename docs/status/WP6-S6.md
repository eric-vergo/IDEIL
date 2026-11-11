# WP6-S6 status: dark theme for VersoManual + `find/` title (fork `eric-vergo/verso`)

Done 2026-11-10, Opus agent (no subagent used), in `/Users/eric/Github/verso`. Design and rationale:
`docs/decisions/WP6-S6-manual-dark-theme.md`. Nothing pushed to `upstream`, no PR or issue opened.

## Branches (pushed to `origin` only)

| Branch | Base | Head | Content |
|---|---|---|---|
| `feat/manual-dark-theme` | `304b8561` (`sbs`, tag `v4.35.0`) | `4c9108e7` | dark theme + Light/Dark/Auto control, `theme-preload.js`, `theme-toggle.js`, variables for the Manual's fixed colours, release note `ManualDarkTheme.lean` (4.36.0), browser test `test_theme.py` (added to `ci.yml`), `static-web/jsconfig.json` |
| `fix/find-page-title` | `304b8561` | `6602a5c8` | `find.js` keeps the page title without `?name=`; browser test in `test_redirect.py` |
| **`sbs`** | | **`bcdd9406`** | `--no-ff` merges of both (only merges) |

Commits `type: summary` with the trailers; new files carry the Lean FRO / Apache header with Eric as
author.

## What the theme covers

Page background and text, header (background, shadow, title), table of contents (background, links,
triangles, divider, resize handle, burger), prev/next links, links (`a:link`/`a:visited`, zero
specificity), highlighted Lean code (all `--verso-code-*` tokens), hovers (tippy `lean` and message
themes, separators, arrows), diagnostics (info/warning/error underline, hover backgrounds, message
colours, output bars), proof states and their toggles, docstring boxes and labels, the index header,
example files and syntax-error line numbers, marginalia popovers, search box/results/full-page
search (through the variables the search CSS already read), `color-scheme` for form controls and
scrollbars. Default: follows `prefers-color-scheme`; choice persisted in `localStorage["verso-theme"]`,
applied before first paint. Not covered: other genres (Blog, verso-html; literate already has its
own), SVG diagrams with fixed colours, KaTeX (inherits the text colour, fine).

## Tests

| Run | Tree | Result |
|---|---|---|
| `lake build` | base `304b8561` (first build on this clone) | 1 failure: `DemoSite.Blog.Subprojects` ("unknown module prefix 'Examples'", first-time build of the `website-examples` subproject); not reproduced on any later build (environmental, first clone build) |
| `lake build` | feature branch, then `sbs` `bcdd9406` | exit 0 (838 / 840 jobs) |
| `lake test` | feature branch | exit 0: `766 passed, 0 failed, 0 errors`, interactive `17/17` (7 min 30) |
| `lake test` | `sbs` `bcdd9406` | exit 0: same counts |
| `lake exe demosite` | feature branch and `sbs` | exit 0 |
| `lake exe usersguide` (HTML) | feature, fix and `sbs` | exit 0 |
| `./generate.sh` | — | **not run as a whole**: needs `inkscape` (not installed) for the TeX/PDF half; the HTML half was run directly (`lake exe usersguide`) |
| browser (`uv run --project browser-tests --extra test pytest`; Chromium + Firefox) `test_theme test_toc_resize test_search test_redirect test_katex test_search_page test_search_priority` | feature branch | `116 passed` (incl. 10 new theme tests: 5 × 2 browsers) |
| same | `sbs` | `118 passed` (+ the find-title test × 2) |
| `prettier@3.7.4 --check` on the changed JS/CSS/JSON/YAML | | clean |
| `tsc --noEmit -p static-web/jsconfig.json` (TypeScript 5.8.3) | | exit 0 (both new scripts are `@ts-check`) |
| Not run | | `lake exe simplepage`, `tutorial-example`, VersoHtml/package-manual/literate/errata browser suites, `npm run typecheck:widget` (untouched code) |

### verso-blueprint (`/Users/eric/Github/verso-blueprint`, `sbs` `9971dcf8`) against verso `sbs` `bcdd9406`

Via `.lake/package-overrides.json` → APFS copy `/tmp/s6-verso` of the verso clone at `bcdd9406`
(removed afterwards; clone clean on `sbs`). PATH with GNU coreutils as the round rules say.

| Run | Result |
|---|---|
| `scripts/lean-low-priority lake build` | exit 0 (1101 jobs) |
| `scripts/lean-low-priority lake test` | exit 0 |
| `generate-test-blueprints.sh && validate-test-blueprints.sh` | panel regression **OK**; browser **6 failed, 92 passed, 94 skipped** = the F12 baseline exactly (same 6: slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment) |

Note: the blueprint clone's `.lake` was built against the override; its next plain build recompiles
against its manifest's verso.

### Noperthedron site (`/tmp/s6-noper`, APFS copy of `/tmp/noper5`; originals untouched)

`lake update verso` in the copy → manifest diff is only `verso 304b8561 → bcdd9406` (pushed `sbs`);
`lake build` exit 0 (6145 jobs, 3 min 48), `lake exe vbp build --output _out/site --reproducible`
exit 0. Before/after shots (headless Chromium, 1440 px, light/dark via `colorScheme`): the pages are
identical except the theme control in the sidebar foot — Verso's Light/Dark/Auto segmented control
now stands where blueprint's sun/moon switch was (blueprint's sidebar script omits its own switch
when the ToC has `[data-verso-theme-toggle]`, by design). Dark palette, attribute, storage key and
auto default unchanged, so dark-mode behaviour is the same; the control's look is what changed.
`/tmp/rok5` was not rebuilt (brief: rok5 *or* noper5; disk had 13 GiB free).

## Screenshots (`docs/qa/round7/s6/`, headless Chromium via `tests/harness/node_modules/playwright`, DPR 1, 256 colours)

Verso users' guide built on `feat/manual-dark-theme`: `guide-home-{light,dark}-1440`,
`guide-home-dark-820`, `guide-extensions-{light,dark}-1440`, `guide-hover-{light,dark}-1440`
(docstring boxes), `guide-tooltip-{light,dark}-1440` (signature hover open).
Noperthedron: `noper-{before,after}-cayley-{light,dark}-1440`, `noper-{before,after}-home-light-1440`.
Reviewed: text, code and tooltips readable in dark; light identical to before; docstring borders and
labels visible; the control reads on both the default ToC and blueprint's blue sidebar. Pre-existing
(both themes, upstream): at 820 px the search box covers the end of the header title.

## Open

- Blueprint sites now show Verso's three-way control instead of blueprint's switch (see above). If
  Eric prefers the switch look, verso-blueprint's sidebar CSS can restyle `.theme-toggle` (a
  blueprint change, not a Verso one).
- No opt-out config for the Manual's dark theme (decision file).
- `find.js` writes the `name` query parameter with `innerHTML` (script injection via a crafted
  `find/?name=` link) — found, not fixed, not reported; Eric's call.
- `/tmp/rok5` not rebuilt on the new `sbs`; `/tmp/noper5` itself still pins verso `304b8561` (only the
  copy was updated). The round's "after each push to a fork's `sbs`" refresh of both test projects is
  the overseer's.
