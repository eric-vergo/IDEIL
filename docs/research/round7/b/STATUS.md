# Agent B (round-7 research) — progress

Branch `wt-r7b` from main `fb090bb9`. Documents under `docs/research/round7/`.

| Document | State |
|---|---|
| TEX-RENDERER.md | done (spike in b/texspike) |
| AUTO-BLUEPRINT.md | done |
| NON-LEAN-PORTING.md | done |
| PORTING.md | done |
| DOCS-CODE-PROVENANCE-LITERATE.md | done |

## Log
- start: purity totals regenerated (`purity-doc.py totals`, read-only): product 94.8 % Lean (68,183 / 3,744 lines, 50 files).
- TEX-RENDERER.md written; spike: KaTeX parity 1e-4 em h/d, 0.0016 em w on 20 formulas, 2.4 µs/formula.
- auto-blueprint extractor experiment done (b/autobp): rok5 81 decls in 5.6 s, noper5 180 decls in 14.5 s cold.
- AUTO-BLUEPRINT.md written; black box = Verso search-highlight bar (?terms=), reproduced in Chromium.
- PORTING.md written.
- NON-LEAN-PORTING.md written (lean --run 0.19 s / 0.63 s measured; USE_GMP option checked).
- DOCS-CODE-PROVENANCE-LITERATE.md written. All five documents done.
