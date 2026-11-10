# WP5-B7: viewer fixes found on the real sites

2026-11-09, B7, verifying B8's viewer on `/tmp/noper5` and `/tmp/rok5` (copies `/tmp/b7-noper`,
`/tmp/b7-rok`) rebuilt with the fork's final `sbs` (`2e8337b9`). Status: `docs/status/WP5-B7.md`.

| Found | Fix |
|---|---|
| Cmd-F with a page focused did nothing: `performTextFinderAction:` reaches no responder (WKWebView on macOS has no find UI; checked in a standalone harness: `sendAction:` returns NO, no `findBarView`) | `c/ideil_gui_webfind.m` (new, 58 lines, PURITY row): Cmd-F runs a small in-page find bar (`evaluateJavaScript`): input + "n of m", every match marked with the CSS Custom Highlight API (the page's DOM, selection and focus untouched), Enter / Shift-Enter next / previous (scrolled to the centre), Esc closes and clears; hidden text (folded proofs) skipped. Persistent `Highlight` objects mutated in place: replacing them per keystroke left stale marks in the sidebar's layer. |
| The page's light / dark choice (localStorage) was lost on every restart: the in-process server took a free port, so the origin changed | `Serve.preferredPort root` (41000–48999 from the root's hash): `ensure` tries it first, else a free port. |
| Reveal in Blueprint from Rokicki's `CharacterSums.lean` said "not in the blueprint": Lean's document symbols give `section Bounded` the namespace kind, so the name was `RokickiConstant.Bounded.norm_sum_chi4_le` | `declAtCursor` skips enclosing symbols whose line starts with `section`. |
| The infoview ("Tactic state — Plain Text file; no engine") opened beside a web tab | `layout` hides it on web tabs, as on diff / Markdown / Welcome tabs. |
| `tests/fixtures/web-site` (B8's hand-written anchors) differed from real output | node roots now carry the real class list, `title`, `id` **before** `data-lean-decls`, `data-bp-node`, `data-bp-facet`; jump links the real `title`. The real sites emit `lean:decl/…` only (no `lean:source/…` links); the fixture keeps one `lean:source` link for the parser. |

Not changed: a first click on a page in a window that is not key only activates the window
(WKWebView's `acceptsFirstMouse` is NO, as in Safari); in a key window the first click acts.
