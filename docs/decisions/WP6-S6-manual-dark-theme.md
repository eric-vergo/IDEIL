# WP6-S6: dark theme for VersoManual (fork `eric-vergo/verso`)

2026-11-10, S6. Branches `feat/manual-dark-theme` and `fix/find-page-title` off `sbs` = `304b8561`
(upstream tag `v4.35.0`), merged into `sbs`. Generic and upstreamable; nothing IDEiL- or
blueprint-specific. Not proposed upstream (verso's talk-first rule; round rule: branch only).

## Mechanism (compatible with verso-blueprint's dark theme, `WP5-S4-blueprint-design.md`)

- One attribute, one storage key, shared with verso-blueprint's sidebar switch and verso-literate:
  `data-theme="light" | "dark"` on `<html>`, `localStorage["verso-theme"]`. No attribute = auto.
- CSS triggers exactly as blueprint's: `html[data-theme="dark"]`, and inside
  `@media (prefers-color-scheme: dark)` `html:not([data-theme="light"])`. `color-scheme` follows
  (`light dark` by default, pinned by the attribute), so form controls and scrollbars match.
- No flash: inline head script `static-web/theme-preload.js` (same pattern as Verso's existing
  `toc-resize-preload.js`) applies a stored choice before the stylesheets paint; a deferred
  `theme-toggle.js` (emitted next to `toc-resize.js`) wires the control. "Auto" removes both the
  attribute and the stored key (blueprint's init script then also does nothing).
- The control reflects changes made by other scripts (MutationObserver on `data-theme`) and by
  other tabs (`storage` event), so two controls never disagree.

## Where the control lives: the foot of the ToC (`#toc .last`), marked `data-verso-theme-toggle`

verso-blueprint's sidebar script (S4) only adds its own sun/moon switch when the ToC has no
`[data-verso-theme-toggle]` element: it was written to defer to a Verso toggle. Placing Verso's
control in the ToC therefore gives exactly one theme control on every site. The header was
rejected: blueprint moves the header into the sidebar top, and a second control would appear
there next to blueprint's own switch.

Consequence on blueprint sidebar sites: the control in the sidebar foot is now Verso's three-way
"Light / Dark / Auto" segmented control instead of blueprint's two-state switch. Same attribute,
key, default (auto) and dark palette, so the dark-mode *behaviour* is unchanged; the control's
look differs (it uses `currentcolor` mixes, so it reads on blueprint's blue sidebar). Deliberate:
the alternative (hiding Verso's control) would need blueprint-specific code in Verso.

## Dark values: variables only, generated once for both triggers

- `book.css` (`Html/Style.lean`): `darkThemeVariables` (one Lean array) is rendered twice
  (attribute trigger and media-query trigger) by `darkThemeStyle`, appended to `pageStyle`. A single
  source of truth, as in blueprint's `darkTokens`. Links get dark colours through
  `:where(<trigger> a:link)` / `a:visited` (zero specificity, so code links, ToC links and
  prev/next keep their own rules).
- Variable names reuse the vocabulary that verso-literate's `literate.css` and the search CSS
  already use (`--verso-background-color`, `--verso-surface-color`, `--verso-border-color`,
  `--verso-muted-color`, `--verso-link-color`, `--verso-link-visited-color`).
- Hard-coded colours in the Manual's stylesheets now go through variables whose defaults equal the
  old literals (header background and shadow, header title, ToC links/hover, ToC triangles,
  prev/next links, docstring box border/label, index header, example-file and syntax-error line
  numbers, search placeholder). New light defaults: `--verso-background-color: white`,
  `--verso-header-shadow-color`, `--verso-toc-link-color`, `--verso-toc-link-hover-color`,
  `--verso-toc-triangle-color`; the others are `var(--x, <old literal>)` fallbacks defined only in
  dark. Light rendering is unchanged (checked on the users' guide shots).
- Page background/text are set on `html` (not `body`), so a site's own `html`/`body` background
  in `extraCss` still wins.
- Highlighting: Verso's code highlighting is already fully variable-driven (`--verso-code-*`,
  monochrome: bold keywords, italic variables), so its dark theme is light text on the dark page;
  hovers (tippy `lean` / message themes), proof states and diagnostics come from the dark tooltip,
  tactic-state and message variables.
- `verso-vars.css` is **not** changed: it is shared with the Blog, verso-html and literate genres,
  and a `prefers-color-scheme` block there would recolour sites that have no dark background.

## Rejected / not done

- A config switch to turn the dark theme off: not added (keeps the diff small; a site with custom
  light colours provides dark values with the same selectors, which the release note says). Worth
  raising with the maintainers if this is ever proposed upstream.
- Blog / verso-html / literate genres: out of scope (literate already has its own dark mode).

## `find/` page title (`fix/find-page-title`)

Verso's `find.js` set `document.title = "No name provided"` for `find/` without `?name=`, which
named the browser tab (QA finding in `WP5-F12.md`). The heading still says "No name provided"; the
title stays the page's own "Cross-Reference Redirection". Browser test
`TestFindWithoutName.test_keeps_page_title`. No release note (small fix; an upstream PR body would
carry `No-Changelog:`).

Noticed, not fixed (outside the brief): `find.js` writes the `name` query parameter into the page
with `innerHTML` ("Not found: name '…'" and the "Ambiguous" case), so a crafted `find/?name=<img
onerror=…>` link runs script on any Verso manual site. Should be reported to Verso privately / fixed
with `textContent`; left for Eric to decide.
