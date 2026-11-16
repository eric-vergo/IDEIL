# WP8-R8-X5: every string that says something was checked

The inventory behind `docs/decisions/WP8-R8-X5-what-proved-means.md`. Each row: where the words are shown, what
they said, the state they read, which of the seven claims of the vocabulary that state supports (1 no errors, 2
accepted by Lean's kernel at elaboration, 3 replayed by a second checker, 4 no `sorry`, 5 which axioms, 6 the
Comparator relation, 7 the Lean statement says what the informal text says), the verdict, and what they say now.
"exact" rows are unchanged. Rows marked *(state: FX-QA8)* are displays whose state the batch FX-QA8 fixed
(`docs/status/WP8-FX-QA8.md`); only their words are judged here. Rows marked *(state: FX-V)* are the words of
the batch FX-V (`docs/decisions/WP8-FX-V-verdicts-and-permits.md`), which replace the tick of rows E1 and E10:
the engine item says `idle`, and a tab has two positive marks, a dimmed `✓` and a `✓✓` in the success colour.

Counts: 62 rows; 31 exact, 15 overstated, 16 ambiguous. Every overstated and ambiguous row is reworded, three
with a change of what is computed (rows S13, S1, C4), except the three listed under "Left as they are".

## The generated site (the verso-blueprint fork)

| # | Where | Said | Reads | Supports | Verdict | Says now |
|---|---|---|---|---|---|---|
| S1 | node mark `✓`, tooltip, node view status, legend | "Proved in Lean" | every Lean declaration of the node has a closed inspection without `sorryAx` | 4 | overstated: said of definitions; said whatever the axioms | "Lean proof complete: no sorry in it or in what it uses" / "Lean definition complete: …"; **computed**: with an axiom outside the standard three, or compiled code, the node gets `⚠` and "Lean proof without sorry, resting on an axiom outside Lean's standard three (Name)" |
| S2 | node mark `◐` | "Stated in Lean, proof incomplete" | not proved, no gap in the statement | 4 (negative) | ambiguous ("stated") | "Lean code incomplete: a sorry in the proof or in what it uses" |
| S3 | node mark `⚠` | "Lean statement has a gap, an axiom or an unverified type" | a `sorry` in the statement, an axiom-like declaration, or a body that could not be read | 4 (unknown) | ambiguous ("unverified") | "Lean code needs a look: a sorry in the statement, an axiom (declared, or used beyond Lean's standard three), or code that could not be inspected"; an axiom node: "Declared without a proof or a body (an axiom or an opaque constant): assumed, not proved" |
| S4 | node marks `✗`, `○` | "Lean declaration missing", "No Lean declaration" | the name is not in the environment; no name attached | – | exact | |
| S5 | mark's detail (tooltips, node view) | "Statement: completed; Proof: completed" | per axis, no `sorry` found | 4 | overstated: reads as "the statement was completed", where there may be no informal statement at all | "Lean statement: no sorry; Lean proof: no sorry" ("Lean body" for a definition) |
| S6 | badge beside each Lean declaration, code summary rows | "complete", "[complete]" | that declaration's inspection found no `sorry` | 4 | ambiguous | "no sorry" |
| S7 | status legend | five meanings | – | – | ambiguous: nothing said what a mark is not about | ends "A mark is about the Lean code only. No tool checks that an informal statement says the same as the Lean statement." |
| S8 | node view "Axioms" row and its tags | "sorry", "extra axiom", "trusts compiled code", "none" | `collectAxioms` per declaration | 5 | exact | |
| S9 | graph legend, border | "Formalized" | the Lean statement has no `sorry` | 4 | ambiguous: "formalized" says an informal statement was turned into Lean | "In Lean, no sorry" |
| S10 | graph legend, fill | "locally formalized", "locally formalized + dependencies complete" | no `sorry` in the node's code; and in the nodes it depends on | 4 | ambiguous | "Lean code without sorry", "Lean code without sorry, dependencies too" |
| S11 | graph node tooltip | "Statement: formalized \| Proof: locally formalized" | as S9, S10 | 4 | ambiguous | "Lean statement: in Lean, no sorry \| Lean proof: Lean code without sorry" |
| S12 | graph legend note | "border shows statement status, fill shows proof status" | – | – | ambiguous | adds "A status is about Lean code: no tool checks that a Lean statement says what its informal statement says." |
| S13 | Stats headline badge | "Proved" | same statement as the challenge and no `sorry` | 6 without its axiom clause | overstated: a proof from a project axiom was "Proved" | "Lean statement proved"; **computed**: also requires every axiom to be permitted (the challenge's list, else the standard three); else "Same Lean statement as the challenge; the proof rests on an axiom … (Name)" |
| S14 | Stats headline badge | "Same statement; the proof uses sorry" | same statement, `sorryAx` among the axioms | 6 (partly) | exact in substance | "Same Lean statement as the challenge; the proof uses sorry" |
| S15 | Stats headline badge | "Statement differs: …" | the first declaration that differs | 6 (negative) | exact in substance | "Lean statement differs from the challenge: …" |
| S16 | Stats headline badge | "Not in the solution", "Definition hole", "Not compared" | as named | 6 | exact | |
| S17 | headline card, the challenge's docstring | the docstring directly under the badge, above the Lean statement | the challenge's source text | 7 is not supported by anything | overstated by position (R8-X2-03) | after the Lean statement and the axioms, under "Docstring in the challenge (not checked against the Lean statement)" |
| S18 | headline card, the node | "Theorem 2.28" | the site's own number of the node | – | ambiguous: read as the paper's number (R8-X2-02) | "This site's Theorem 6.1" on a written blueprint; "Its node on this site" on a site generated from code, which has no numbers |
| S19 | under the headline cards | "From the Comparator challenge X, proved in Y. A summary for readers; lake comparator is the authority." | the two modules' files | 6 | overstated ("proved in" whatever the verdict); ambiguous (what the summary leaves out) | "Comparator challenge X, solution Y. Compared by this site's generator from the compiled modules of this build: not rebuilt in a sandbox and not replayed in a kernel, as lake comparator does." Not shown when nothing was compared |
| S20 | headline, axioms | "the standard axioms of Lean's logic only", "uses an axiom the challenge does not permit" | the axiom list | 5 | exact; the second now names the axioms | caption "Axioms of the solution's proof" |
| S21 | headline, definitions | "X (same)" | the definition is the identical term | 6 | ambiguous (same as what) | "Definitions of the challenge: X (same in the solution)" |
| S22 | headline, not compared | "Not compared: …" then "The challenge states no theorem." | nothing could be read | – | overstated: the second sentence was not known | only "Not compared: …" |
| S23 | Stats "How far along", lead | "51 nodes · 100% fully proved" | nodes whose fill status is "formalized with ancestors" | 4 | overstated: definitions counted as proved; nothing proved about informal statements (R8-X2-04) | "51 nodes: 32 theorems, 19 definitions"; "Lean complete (no sorry in a node's Lean code or in what that code uses): 32 of 32 theorems, 19 of 19 definitions."; "Informal statements: none. Every node shows its Lean code alone." or "… N of M nodes have one. No tool has checked any of them against the Lean statements." |
| S24 | Stats bar and legend | "fully proved", "proved, open ancestors" | the fill statuses | 4 | overstated | "Lean complete, dependencies too", "Lean complete, a dependency is not" |
| S25 | Stats chapter table | column "Fully proved" (nodes complete with their dependencies) | as S24 | 4 | overstated | column "Lean complete": nodes whose own Lean code has no `sorry` |
| S26 | Stats "Does it build" | "3 of 3 Lean files compiled: …" | an `.olean` exists | – (not a claim about proofs; the guide says *compiled* is not *current*) | exact | |
| S27 | Stats "Does it build" | "No declaration has a sorry of its own." | the nodes' declarations | 4 | ambiguous: declarations that are no node's are not looked at | "No Lean declaration of a node has a sorry of its own." |
| S28 | Stats "Trust", title and lead | "Trust"; "Nothing in the ledger limits trust: no sorry, no extra axiom, no proof that trusts compiled code." | the ledger is empty | 4, 5 | overstated ("nothing limits trust") | "What the Lean code rests on"; "No node's Lean code uses sorry, an axiom outside Lean's standard three or the result of compiled code, as Lean reports the axioms of this build." |
| S29 | Stats ledger rows | "sorry in the proof", "trust in compiled code (native_decide)" | by axiom class | 4, 5 | ambiguous (the first: the `sorry` may be in the statement) | "a sorry of its own", "the result of compiled code (native_decide)" |
| S30 | Stats identity | name, licence, Lean version, package revisions | the project's files | – | ambiguous by omission: a port's site did not say which build was looked at | adds "This page reports on one build, made with Lean v4.35.0 and the package revisions above. No other toolchain or revision was checked." |
| S31 | site title | "Readme" (the README's first heading) | the README | – | wrong (R8-X2-07) | a heading that names no project is passed over for the package's name |
| S32 | node titles on a site generated from code | "Theorem 2.28", "Definition 1.1" | position in the module | – | ambiguous: read as the paper's numbering (R8-X2-02) | no numbers: "Theorem OAI.FiniteCongruence.graph_criterion"; chapters unnumbered; the front page says so |
| S33 | informal statement beside Lean code (cards, node view) | the text alone | the blueprint, TeX, an attribute or a docstring | 7 is not supported | ambiguous by omission | "Informal statement from the docstring · not checked against the Lean statement"; in the node view the full sentence and a link |
| S34 | Blueprint Summary cards | "Fully closed … both complete", "Formalized, ancestors open", "completed: N" | the fill statuses | 4 | ambiguous | descriptions name `sorry`; "Lean complete, dependencies open"; "Lean complete: N" |
| S35 | front page of a site generated from code | "This site was generated from the compiled Lean code: …" | the data | – | exact | adds that nodes carry no numbers and that statements are shown with their source |
| S36 | Ready to Prove page and "ready to formalize" | planning statuses | the graph | – | exact (no claim that anything was checked) | |

Tokens, not shown to a reader and unchanged: the CSS status token `fully-proved` (`data-bp-status`), the
status `proved` in the code-site data format, `verdict: "complete"` and the status texts "formalized" in the
query interface's JSON.

## The editor (terminal and window)

| # | Where | Said | Reads | Supports | Verdict | Says now |
|---|---|---|---|---|---|---|
| E1 | status bar, engine item | `supervised ✓` (now E1a) | idle, no engine error | 1 for "finished", nothing more | exact (the guide says `✓` is "Lean has finished the file") *(state: FX-QA8)* | |
| E2 | status bar, kernel item | `kernel: cpp`, `kernel: lean4lean ✓ 12`, `kernel: lean4lean ✗ 2`, `kernel: NONE` | the route and the replay's outcome | 2, 3 | exact | |
| E3 | status bar, check item | `check: con-leche ✓ 3066 (1142 ms)` | the checker's exit code 0 and its count | 3 | exact: the count is of the file's declarations and what they use | |
| E4 | check item, a file with `sorry` | `check: declined: not implemented yet: use of the sorryAx axiom` | the checker's exit code 2 and its own reason | 3 (none) | ambiguous: reads as a limit of the checker (R8-X2-06) | `check: skipped: the file uses sorry` |
| E5 | check item, other outcomes | `check: rejected: …`, `check: error`, `check: timeout`, `check: off`, `check: n/a (…)`, `check: - (unsaved)`, `partial` | as named | 3 | exact | |
| E6 | gutter `✓` beside a theorem | – | no error, no `sorry` in that declaration | 1 and 4 | exact (the guide's words corrected: "a proof elaborated without errors or sorry") | |
| E7 | gutter `✓✓`, and its message | "goals accomplished, kernel verified" | the replay or the re-check accepted the declaration's constants | 3 | ambiguous ("verified", by what) | "goals accomplished, accepted by a second checker" |
| E8 | gutter `?`, `!`, `✗`, `⟳` and messages | "contains sorry", "warning", "error", "kernel check failed", "kernel check pending" | as named | 1, 3, 4 | exact | |
| E9 | infoview | "Goals accomplished ✓" | no goals at the caret | 1, at that point | exact (Lean's own phrase; the guide says it is not the declaration's verdict) | |
| E10 | tab mark and hover | check mark; "accepted by …" lines (now E10a, E10b) | per document, current *(state: FX-QA8)* | 2 or 3 | exact after FX-QA8 | |
| E10a | tab mark `✓` (dimmed) and hover *(state: FX-V)* | "No errors or warnings; accepted by Lean's kernel while it was elaborated, not re-checked by a second checker: <why>" | the engine's statement that it finished this text, its confirmed imports, the inline kernel | 1 and 2 | exact (provisional words of FX-V; never the success colour) | |
| E10b | tab mark `✓✓` and hover *(state: FX-V)* | "No errors or warnings; this saved version was re-checked by a second checker (the re-check on save / the lean4lean replay), which accepted it" | as E10a, the buffer saved, and the re-check's or the replay's acceptance of this same text | 3 | exact (provisional words of FX-V) | |
| E10c | tab mark `?` and hover *(state: FX-V)* | "Not confirmed any more: <an import was rebuilt / its engine has not reported a finished check / no engine is kept for it while its tab is hidden> (it is checked again when its tab is shown)" | the engine's answer about the `.olean` files it imported | none (the absence of a claim) | exact (provisional words of FX-V) | |
| E1a | status bar, engine item *(state: FX-V)* | `supervised idle` (was `supervised ✓`) | the engine stated that it finished the text it holds and confirmed its imports | 1 for "finished", nothing more | exact: a word, not a tick | |
| E6a | gutter `✓` (dimmed) *(state: FX-V)* | the tick drawn dimmed, never in the success colour; its message as E6 | as E6 | 1 and 4 | exact; no tick on any declaration of a file the re-check rejected (its message: "not accepted: the re-check rejected this file") | |
| E18a | blueprint freshness, no verdict *(state: FX-V)* | "freshness unknown", a `?` badge, the banner "Whether this page is up to date is not known: no check of its sources has answered" | no verdict yet, a failed check, no site | – | exact (it looked like "fresh" before) | |
| E11 | Problems tab, empty | "No problems in the open files or the last build" | open tabs' diagnostics *(state: FX-QA8)* | 1 | exact after FX-QA8 (it counts unchecked tabs) | |
| E12 | Sorries item and tab | "No sorry" | the scan *(state: FX-QA8)* | 4 by text search, not by axioms | exact after FX-QA8 | |
| E13 | Comparator audit verdict | "✓ Solution matches: N declarations, 0 sorry, axioms of T: …" | names and **printed** types equal, no `sorry`, no extra axiom | less than 6 | overstated: printed text is not the term | "✓ Printed statements match: …" |
| E14 | audit rows | "missing in Solution", "type differs: …", "uses sorry", "extra axioms: …", "helper" | as named | – | exact | |
| E15 | Help ▸ Verify This Build | "This build matches its build manifests.", "matches" per group | hashes of this copy's files against its manifests *(state: FX-QA8)* | none of 1–7: about IDEiL's own files | exact | |
| E16 | image tab | "Generated by … · verified" | the file's SHA-256 equals the one in the manifest beside it | none of 1–7 | ambiguous: the manifest comes with the image | "· matches its manifest" |
| E17 | Library, trust prompt | "trusted", "Trusted: …" | workspace trust records | – (permission, not proof) | exact | |
| E18 | blueprint freshness | "fresh", "stale", "The blueprint is up to date: nothing to build" | the inputs' fingerprint | – (about the build, not proofs) | exact | |
| E19 | Blueprint: Open, message | "Blueprint generated from the code: 51 declarations in 2 modules; no informal statements, 51 without; …" | the extraction's counts | – | exact | |
| E20 | Blueprint: Create from Code, what it wrote | "Statement to be written." as the statement of a theorem without one | – | – | wrong by consequence: a site counted the sentence as an informal statement (R8-X2-04) | an empty statement; the lakefile names the project root, so the new site shows the project's headline (R8-X2-05) |
| E21 | Build panel | "exit 0 … 0 errors" | Lake's exit code and output | 1, 2 for what Lake built | exact | |
| E22 | `ideil-engine --check`, `--audit` output | "con-leche: accepted 26 declarations", "declined: …" | the checker's own words | 3 | exact (a command-line report quotes the checker) | |

## The manual

| # | Where | Said | Verdict | Says now |
|---|---|---|---|---|
| C1 | guide, Declaration Marks | "`✓` elaborated without errors; `✓✓` once the kernel replay below verified it too"; "an independent checker re-verifies the file's declarations" | ambiguous | "a proof elaborated without errors or sorry; `✓✓` once a second checker accepted it too"; "a second checker (con-leche by default) checks the file's declarations and everything they use again" |
| C2 | guide, Project Stats | the page's words as before | overstated with the page | rewritten with the page; links to the marks page |
| C3 | guide, Comparator audit | "with the same name and the same type" | overstated | "the same printed type", and what a pass is worth |
| C4 | architecture, Kernel Checks | "Both check only the file's own constants" | wrong for the re-check, which exports the dependency closure | corrected; **no computation changed**, the text now matches the code |
| C5 | guide, new page | – | – | "What IDEiL's Marks Mean and Do Not Mean" (`marks`) |

## Left as they are

1. **"The verified re-check"** as the feature's name (manual, a tab's hover lines in `EngineReport`). "Verified"
   names the checker's mode (`con-leche --verified`); the labels that state an outcome no longer use the word.
   Renaming the feature touches the hover texts FX-QA8 wrote and is listed for the owner.
2. **The sample labels of the theme designer's scenes** (`Ideil/UI/Scene/*.lean`: "check: declined: use of
   sorryAx"). They are sample text for colours, not a state; changing them moves recorded frame digests.
3. **`kernel check failed` / `pending`** for the second checker's states in a declaration's message: "kernel"
   there covers lean4lean and the re-check; exact enough beside "accepted by a second checker".

## The strings as batch FX-V2 left them

Where a row above and a row here name the same display, this one is the current text
(`docs/decisions/WP8-FX-V2-replay-and-marks.md`).

| Id | Where | Says now | Established by | Kind |
|---|---|---|---|---|
| S15a | headline badge | "Lean statement proved" | same statement, no `sorry`, permitted axioms, **and** an accepted kernel replay (`leanchecker`) of the project's modules the solution rests on | 6 with 3 |
| S15b | headline badge | "Proof rejected by the kernel checker" + the checker's message | the conditions hold; the replay rejected a module | 3 |
| S15c | headline badge | "Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled files report, not replayed by a kernel" + the reason | the conditions hold; no verdict of a replay | 6 |
| S19a | under the headline cards | "Compared by this site's generator from the compiled modules of this build, which it does not rebuild in a sandbox as lake comparator does. The comparison runs no kernel: a verdict says "proved" only when a kernel replay of the solution's modules accepted them." | – | – |
| S20 | Project Stats, band "Kernel replay" | "Accepted: leanchecker (Lean V) checked every constant of this project's N compiled modules again in Lean's kernel, in a process of its own." / "Rejected: … found a problem in module M. Nothing on this site counts as checked by a kernel." / "Not replayed by a kernel: REASON. The marks on this site say what the compiled files report."; then what a replay leaves trusted | the replay's result | 3 |
| S1a | node mark `✓` | "Lean proof complete: no sorry in it or in what it uses; checked again in Lean's kernel by leanchecker (Lean V)" | no `sorry`, no extra axiom, and the replay accepted the node's module | 4 with 3 |
| S1b | node mark `◇` | "Lean proof without sorry, as the compiled files report; not replayed by a kernel (REASON)" | no `sorry`; no accepted replay covers it | 4 |
| S1c | node mark `⊘` | "Lean proof not accepted: leanchecker (Lean V) rejected this build (module M)" | the replay rejected the build | 3 |
| E10a | tab mark `–` (dimmed dash) and hover | "Lean's elaborator reported no errors or warnings for this text; not checked by a second checker: WHY" | the engine's finished statement, clean diagnostics | 1 |
| E10b | tab mark `✓✓` and hover | "No errors or warnings; this saved version was re-checked by a second checker (the re-check on save), which accepted it" (+ "; Lean's own kernel was switched off while it was elaborated (kernel: NONE)") | as before | 3 |
| E10c | tab mark `K-` and hover | "No errors or warnings from Lean's elaborator, but not checked by any kernel: Lean's own kernel is switched off (kernel: NONE), and no second checker has checked this text: WHY" | kernel route `skip`, no accepted re-check | 1 |
| E10d | tab marks `Δ` and `?` | "Changed since its last check: …" / "Not confirmed any more: WHY …" | as before, two marks | – |
| E6a | gutter `–` (dimmed dash) and message | "theorem T: no errors reported by Lean's elaborator; not checked by a second checker" | Lean's "goals accomplished" message, no second checker | 1 and 4 |
| E7 | gutter `✓✓` and message | "theorem T: no errors reported by Lean's elaborator, accepted by a second checker" | the replay or the re-check accepted its constants | 3 |
