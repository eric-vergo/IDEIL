# WP5-S3: the Lean source anchor contract as implemented

2026-11-09, S3. Code: `eric-vergo/verso-blueprint` `feat/lean-source-anchors` (module
`src/VersoBlueprint/LeanSourceAnchor.lean`, documented in `doc/MANUAL.md` § "Lean source anchors for
embedding viewers"). Consumers: B8 (jumps, "Reveal in Blueprint"), B9.

## Contract (as shipped)

| Where | Attribute / link | Value |
|---|---|---|
| root element of every node facet (statement **or** proof) that has `(lean := …)` references; this is the `bp_wrapper` element that also carries the node's `id` | `data-lean-decls` | the declared (canonical) names, space separated, in authoring order, deduplicated; **includes names that were missing when the site was built** (so "Reveal in Blueprint" works for a declaration that is being written) |
| element rendering one declaration (`li.bp_external_decl_item` in the code panel; the declaration card in the side-by-side layout) | `data-lean-decl` | the declaration name |
| same element, when module and range are known (declaration present at build time) | `data-lean-source` | `<path>:<startLine>:<startCol>-<endLine>:<endCol>` |
| Lean code panel heading (`summary`), one per present declaration | `<a class="bp_lean_jump" href="lean:decl/<Name>" data-lean-decl="<Name>">` | jump link |
| (accepted by viewers, emitted by the side-by-side layout) | `lean:source/<path>:<line>:<col>` | jump link to a position |

- `<path>`: the declaring module's source path relative to its package source directory, derived from
  the module name (`Cayley.Soundness.CayleyMatrix` → `Cayley/Soundness/CayleyMatrix.lean`). The viewer
  resolves it against its workspace's source roots (for Noperthedron the module lives under
  `Noperthedron/`, for Rokicki at the root). Chosen over a workspace-relative path because it is
  independent of where packages are checked out and identical to Lean's module ↔ file mapping.
- Lines 1-based; columns 0-based **UTF-16** code units (Lean's `DeclarationRange.charUtf16` /
  `endCharUtf16`, recorded at elaboration time, so no conversion from SubVerso's codepoint columns is
  needed for anchors). The range is Lean's declaration range: it starts at the doc comment or the first
  modifier, not at the keyword.
- Names: `Name.toString` (Lean's escaping, e.g. `«foo bar»`). In `href`s they are percent-encoded as
  UTF-8 outside `A-Z a-z 0-9 . _ ~ - ' ! / :` (`lean:decl/Foo.%C2%ABbar%E2%89%A4%C2%BB`); viewers
  percent-decode. Attribute values are not encoded (HTML attribute escaping only).
- Proof facets carry `data-lean-decls` only when the proof block itself has Lean references (the proof
  references panel); the statement root carries the node's statement declarations.

## Deviation from PLAN-5: jump links hidden unless the viewer opts in

PLAN-5 asks for `lean:decl/<Name>` links on the Lean panel heading. They are emitted, but a stylesheet
rule hides `.bp_lean_jumps` unless the document element has a `data-lean-links` attribute. Reason:
browsers have no handler for `lean:`; Chrome ignores the click, Safari shows an error sheet, so on a
public GitHub Pages site the links would be broken UI. **B8 must set the attribute** (WKWebView user
script at document start: `document.documentElement.setAttribute("data-lean-links", "")`) and cancel
`lean:` navigations in `decidePolicyForNavigationAction`.

## Tests

`tests/VersoBlueprintTests/BlueprintLeanSourceAnchors.lean` (compile-time `#guard_msgs` checks, part of
`lake test`): module-path mapping, percent-encoding, `formatSource`, root/decl attributes for missing and
located declarations, and a rendered document with exact `data-lean-source` ranges and both jump links.

## Upstream

Self-contained (one commit on top of `4943d33`, no new dependency). PR title
`feat: add Lean source anchors for embedding viewers`.
