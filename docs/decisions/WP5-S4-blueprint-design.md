# WP5-S4: design choices of the side-by-side blueprint polish

2026-11-10, S4 (fork `eric-vergo/verso-blueprint`, branches `feat/side-by-side-nodes`,
`feat/sidebar`, `feat/work-queue-page`, `feat/dark-theme`, `fix/source-link-owner`). Style target:
`SBS.png` (plasTeX side-by-side blueprint).

## Typography (`sbs` style)

- **One serif text face for reading text: KaTeX_Main** (Computer Modern), for chapter prose, page and
  section headings, node headings, statements and proofs. Chosen over a system serif (Georgia,
  Iowan, Times) because KaTeX ships it on every Verso page (the four faces are declared by
  `katex.css` on all pages, checked on home, summary and work-queue pages) and it is the math face,
  so text and formulas match exactly, which is what SBS.png's look comes from. Fallbacks: Latin
  Modern Roman, CMU Serif, Times New Roman, serif. Size 17 px (CM reads small at 16 px), KaTeX at
  1.04 em (KaTeX's default 1.21 em is tuned for sans text).
- Navigation and controls (sidebar, prev/next, chips, captions, summary cards, graph controls) stay in
  Verso's structure face (Helvetica Neue stack): `main` now sets it, so nothing falls back to the
  browser's Times as before.
- Code: `ui-monospace`, SF Mono, Menlo, Consolas, Liberation Mono (Verso's default `monospace`
  rendered Courier in Chromium); Lean variables upright (SBS.png), comments italic.
- Statements upright; italics only for emphasis and the "Proof" caption (SBS.png).
- Scoped to the `sbs` style (`html:has(meta[default-style=sbs])` unless another style is chosen), so the
  other styles and non-side-by-side sites are unchanged. Overridable: `--bp-sbs-text-font-family`,
  `--bp-sbs-code-font-family`, `--bp-sbs-text-size`, `--bp-sbs-measure`.

## Page frame

- **Header in the sidebar**: Verso's fixed header (title + search) is restyled into the top of the
  sidebar on screens > 700 px (pure CSS; a small script keeps `#toc` below it as the title wraps).
  Search stays in place and fully functional; the result list is allowed wider than the sidebar.
  ≤ 700 px keeps Verso's bar with the menu button (slim title). No Verso change needed.
- **All pages of an sbs site use the wide content area** (92 rem), so prev/next stay in the same place
  on chapter, graph, summary and home pages; direct-child prose keeps a 48 rem measure.
- **Controls in the sidebar foot**: the style switcher (created by `StyleSwitcher.lean`, unchanged) is
  adopted into the foot by the sidebar script; without a sidebar it still floats as upstream.
- **Status legend**: one Lean table `StatusGlyphKind.all` renders the glyphs, their tooltips and the
  legend (a `<template>` in the head); the page script puts it in the sidebar foot when there is one,
  else at the end of the page. Only pages with glyphs show it.

## Lean column

- Code first, so `align-items: first baseline` puts the first code line on the title baseline; the
  module path (link ` ↗`) and "Lean proof [show]" are a caption row after the code (flex `order`, no
  markup change). Hanging indent per line = own indentation + 4 columns (`--bp-indent` emitted per
  source line). Columns 0.92 : 1.08.
- Display formulas wider than the left column are scaled to fit (≥ 70 %), else scroll.

## Rejected

- Hiding Verso's header entirely (loses search) or moving it with JS (layout flash, breaks without JS).
- A Verso change for the header: not needed (verso-blueprint CSS suffices), so verso is untouched.
- Stacking nodes at 1100 px (container < 900 px): keeps formulas whole but loses the side-by-side
  identity at a common laptop width; formula fitting solves the clipping instead.
