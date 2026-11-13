# WP7-BP11: one shared set of status colour tokens; the dependency graph on tokens

The owner decided (2026-11-12, stats page) that the dependency graph's status colours move onto
one shared set of status tokens, with light and dark values, used by the graph, the Summary and
the Project Stats page. The work is in the verso-blueprint fork, branch `feat/status-tokens`:
`src/VersoBlueprint/StatusColors.lean` (the token table), `Commands/Common.lean` (declares them
in the light block and the dark theme), `Graph.lean` (SVG classes, generated stylesheet rules,
legend), `Commands/Summary/*` and `summary.css` (status cards).

## Choices

1. **One Lean table is the source of truth** (`Informal.StatusColors.all`: name, light value,
   dark value). The token stylesheet, the dark theme, the graph's DOT colours, the generated
   graph rules and the legend all read it. Alternative: write the tokens into the stylesheet
   text and keep the graph's own literals (rejected: two sources that drift; the acceptance
   asks for no status literal in the graph code).
2. **How a Graphviz graph follows the theme.** Graphviz needs concrete colours, and
   d3-graphviz writes them into SVG presentation attributes, which a stylesheet overrides. So
   DOT keeps the light values (renderers without the stylesheet, such as the editor widget, look
   as before), every status node gets Graphviz `class` attributes
   (`bp_graph_status_<proof status>`, `bp_graph_statement_<statement status>`,
   `bp_graph_status_unresolved`), and rules generated from the table repaint fill, border and
   label from `var(--bp-color-status-…)`. Alternatives: post-process the SVG in JavaScript
   after each render (rejected: more runtime code, and theme switches would need a re-render);
   put `var()` into DOT (impossible: Graphviz rejects it and draws black).
3. **Token family and names** extend the existing `--bp-color-status-*` family (the discovery's
   finding): fills named after `Graph.ProofStatus` (`not-ready`, `definition`, `ready`,
   `incomplete`, `formalized`, `formalized-with-ancestors`, `unresolved`), label colours
   (`fill-text`, `formalized-with-ancestors-text`, `unresolved-text`) and borders named after
   `Graph.StatementStatus` (`blocked-border`, `ready-border`, `formalized-border`,
   `mathlib-border`, `unresolved-border`). Fifteen tokens rather than the spec's five, because
   the graph draws three colours per node (fill, border, label); the stats page's buckets are
   the five fills.
4. **Legend swatches** use `var(--token, <light value>)`, so the page legend follows the theme
   and the editor widget, which has no Blueprint stylesheet, still shows the light colours.
5. **The public graph data is unchanged**: `NodeVisual` keeps the light hex values
   (`schemaVersion` stays 3); `GraphNode` gains `svgClass`, derived from the node's statuses.

## The dark graph: what moved

Light values are unchanged (the light graph renders as before; the computed colours of every
node in both test sites are identical before and after). In the dark theme the nodes used to
keep the light colours; now:

| Status | Fill before → after | Border before → after | Label before → after |
|---|---|---|---|
| not ready (theorem-like) | `#f8fafc` → `#262c37` | (per statement) | `#111827` → `#e5e7eb` |
| nothing formalized (definition-like) | `#ffffff` → `#1b1f27` | | `#111827` → `#e5e7eb` |
| ready | `#dbeafe` → `#1e3a5f` | | `#111827` → `#e5e7eb` |
| incomplete | `#fef3c7` → `#42300a` | | `#111827` → `#e5e7eb` |
| formalized, ancestors open | `#dcfce7` → `#163a24` | | `#111827` → `#e5e7eb` |
| formalized with ancestors | `#166534` → `#15803d` | | `#ffffff` → `#ffffff` |
| unresolved reference | `#fee2e2` → `#450a0a` | `#b91c1c` → `#f87171` | `#7f1d1d` → `#fecaca` |
| statement blocked | | `#f59e0b` → `#fbbf24` | |
| statement ready | | `#2563eb` → `#60a5fa` | |
| statement formalized | | `#16a34a` → `#4ade80` | |
| statement in Mathlib | | `#14532d` → `#bbf7d0` | |

Both test sites have only "formalized with ancestors" nodes with "formalized" borders (Rokicki
58 nodes; Noperthedron 68, plus one "ready" with a "ready" border), so on them the visible
change is the green fill (`#166534` → `#15803d`) and the border (`#16a34a` → `#4ade80`), and on
Noperthedron the one ready node (`#dbeafe` → `#1e3a5f`, border `#2563eb` → `#60a5fa`, label
`#111827` → `#e5e7eb`).

## Contrast (WCAG 2 ratio)

Graph background: light `#ffffff`, dark `#1b1f27`.

| Token | Light | Ratio | Dark | Ratio | Against |
|---|---|---|---|---|---|
| `not-ready` | `#f8fafc` | 1.05 | `#262c37` | 1.18 | graph background |
| `definition` | `#ffffff` | 1.00 | `#1b1f27` | 1.00 | graph background |
| `ready` | `#dbeafe` | 1.22 | `#1e3a5f` | 1.44 | graph background |
| `incomplete` | `#fef3c7` | 1.11 | `#42300a` | 1.30 | graph background |
| `formalized` | `#dcfce7` | 1.10 | `#163a24` | 1.31 | graph background |
| `formalized-with-ancestors` | `#166534` | 7.13 | `#15803d` | 3.29 | graph background |
| `unresolved` | `#fee2e2` | 1.22 | `#450a0a` | 1.02 | graph background |
| `blocked-border` | `#f59e0b` | 2.15 | `#fbbf24` | 9.89 | graph background |
| `ready-border` | `#2563eb` | 5.17 | `#60a5fa` | 6.49 | graph background |
| `formalized-border` | `#16a34a` | 3.30 | `#4ade80` | 9.48 | graph background |
| `mathlib-border` | `#14532d` | 9.11 | `#bbf7d0` | 13.62 | graph background |
| `unresolved-border` | `#b91c1c` | 6.47 | `#f87171` | 5.97 | graph background |
| `fill-text` | `#111827` | 14.54–17.74 | `#e5e7eb` | 9.29–13.34 | the five pale fills |
| `formalized-with-ancestors-text` | `#ffffff` | 7.13 | `#ffffff` | 5.02 | its fill |
| `unresolved-text` | `#7f1d1d` | 8.20 | `#fecaca` | 11.16 | its fill |

Every label is above 4.5:1 on its fill in both themes, and every dark border is above 3:1
against the dark graph background (the browser test holds both). The pale fills are close to
the background in both themes by design: a node is told apart from the background by its
border. The light `blocked-border` (2.15) is below 3:1; it is the existing light colour, left
unchanged because the light graph is not to move.

## Defaults taken, pending the owner's review

- **Dark values** as in the table above (Tailwind-like steps that mirror the light palette:
  pale fills become dark tinted fills, borders become their lighter variants).
- **Group-overview nodes** (a graph with grouped nodes shows a group view whose tab nodes mix
  their members' colours) keep the mix of the light values in both themes; they carry no status
  class. Neither test site has groups. Theming them would need the mix per theme in the SVG,
  which only a JavaScript pass could add.
- **Summary**: the cards "Ready now", "Fully closed" (Overview) and "Ready to formalize",
  "Formalized, ancestors open", "Fully closed", "Blocked or incomplete" (Structure and
  coverage) carry a left stripe in the status colour: ready border blue, formalized border
  green, formalized-with-ancestors dark green, blocked amber. This is visible in the light theme
  too.
