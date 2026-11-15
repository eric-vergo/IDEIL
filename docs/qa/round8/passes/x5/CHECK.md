# R8-X5 check of the built test sites

Checked with headless Chromium through the IDEiL harness's Playwright, on 2026-11-15, each of the nine sites
served over HTTP on 127.0.0.1 and read as rendered text (`innerText`, whitespace collapsed), by an agent that did
not write the code under test. Rows are named as in `MATRIX.md`.

Result: 309 of 309 individual checks PASS, 0 FAIL. Every row below is PASS.

| Row | What was checked | Checks | Result | Actual text of any FAIL |
|---|---|---|---|---|
| E1 | Stats of all nine sites: both sentences of the build statement (Lean v4.35.0; "No other toolchain or revision was checked.") | 27/27 | PASS |  |
| E2 | Stats of all nine sites: section "What this page reports, and what it does not" (shown in capitals by CSS; present in the page text) and entry "Not checked by any tool" | 18/18 | PASS |  |
| E3 | four forbidden phrases absent from Stats, front page, graph page and the first chapter page of all nine sites | 144/144 | PASS |  |
| E4 | no node view title "Theorem|Definition|Lemma <digit>" in the node views of M1-M6 and M9 | 7/7 | PASS |  |
| M1 | Stats sentences, headline verdict attribute `proved`, node views of Demo.double_eq (sentences, "What this means" link to Stats, check mark) and Demo.double, chapter card sentence, no definition called "proved", docstring not repeated in code blocks | 17/17 | PASS |  |
| M2 | headline "Lean statement differs from the challenge: the statement differs (Cmp.double_even)", verdict attribute `differs`, headline section has no "Lean statement proved" | 4/4 | PASS |  |
| M3 | "Not compared: The challenge module has not been built." followed by a reason, no verdict attribute, no "Compared by this site's generator", no "The challenge states no theorem." | 4/4 | PASS |  |
| M4 | "No headline result: ..." sentence, "3 nodes: 2 theorems, 1 definition", no headline card element | 3/3 | PASS |  |
| M5 | headline sentence and verdict `axioms`, claim and attestation sentences, "Author's claims" band, counts, four ledger rows (1, 1, 2, 1), five node views with their sentences, warning mark and no check mark on Cmp.double_even and Demo.double_big, no "verified" or mark beside the attestation, no "Lean statement proved" in the headline | 30/30 | PASS |  |
| M6 | site title "OAI" (not "Readme"), headline, claim, counts, "Informal statements: none...", Lean and mathlib lines, node view title and claim, forbidden strings absent from Stats, front page and node view | 23/23 | PASS |  |
| M7 | licence, headline card and its "Lean statement proved", "This site's Theorem 2.28" as a link, "22 of 51", none of the four forbidden strings on Stats, no "Statement to be written." on any chapter page | 9/9 | PASS |  |
| M8 | headline, counts, informal-statement line, chapter card sentence, node view of the main theorem (label `main`, title Theorem 7.2), status legend ending, graph legend string, forbidden strings absent | 17/17 | PASS |  |
| M9 | chapter Demo___Basic: source line, "Author's claim", claim reference, attestation, in that order; no script or onerror/onload inside statements | 6/6 | PASS |  |

## Readings of the matrix and observations

- Every check compares exact text. The Stats page shows some headings in capitals by CSS ("AUTHOR'S CLAIM", the
  "What this page reports" heading); those were compared case-insensitively on the page text and are marked so.
- Generated-from-code sites (M1 to M6, M9) have no `data-bp-node` card element; "card" was read as the chapter page.
- M1 "a definition called proved" and "the docstring above the Lean statement" are ambiguous; the literal reading
  checked: the definition's node view and the challenge-definitions row never say "proved", and no code block shows
  the docstring (it appears once, in the informal column, with its source line).
- M2 and M5: "Lean statement proved" does occur once on Stats as the defined term under "What this page reports";
  "as a verdict" was read as the headline section, which does not contain it.
- M3: the reason after "Not compared: The challenge module has not been built." is: (Comparator.Challenge: lake build failed: error: Comparator/Challenge.lean:6:0: unexpected identifier; expected command).
- M5 marks seen: Demo.double_big warning mark, Demo.double_mono half mark, Cmp.assumed warning mark; none has a check mark.
- M7: the "empty statement" expectation was read as no "Statement to be written." text (it passed); 51 cards, none with an informal source line.
- M8 node view of the main theorem: the JSON label is `main` (title Theorem 7.2, names `rho_irrational`).
- M9: the hostile statement's text is not in the matrix; checked that no script element or onerror/onload attribute
  exists inside any statement area of its chapter pages.
- Real graph page: after clicking the node, the same sentences appeared for M1 `Demo.double_eq` and M5 `Cmp.double_even`.

## Screenshots (viewport 1100x800, scale 1, clipped to the element)

- x5_example_headline.png: 764x832 css px, 205 KB (file 204 KB)
- x5_example_progress.png: 764x364 css px, 53 KB (file 53 KB)
- x5_example_meaning.png: 764x419 css px, 99 KB (file 99 KB)
- x5_rokicki_headline.png: 764x375 css px, 65 KB (file 65 KB)
- x5_axiom_headline.png: 764x529 css px, 101 KB (file 101 KB)
- x5_axiom_ledger.png: 764x337 css px, 50 KB (file 50 KB)
- x5_created_headline.png: 1081 css px high, 242 KB (file 242 KB)
- x5_rokicki_card.png (Rokickis-constant/): 764x106, 20 KB (file 19 KB)
- x5_example_nodeview.png: 1100x449 (JSON html in graph-page styles), 124 KB (file 123 KB)

## Not checked

- The click on the real graph for M6 `graph_criterion`: no svg node containing "graph_criterion". The node view of M6 was read from the
  JSON, and the screenshot x5_example_nodeview.png shows that HTML in the graph page's styles, not the live panel.
- The real graph click for the other rows (M2, M3, M4, M7, M8, M9): node views read from the JSON only.
- Dark theme, other window sizes, and the terminal UI: not part of this check.
