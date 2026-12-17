# Choices open to discussion

Wording and design choices behind the marks where a careful reader could reasonably choose otherwise. Each
gives what IDEiL does, the alternatives, and the case for each side. A reviewer's view on any of them is
welcome. The design notes `docs/design/proved-and-marks.md`, `docs/design/site-kernel-replay.md` and
`docs/design/project-settings.md` record further alternatives that were weighed.

## 1. The verb "proved" in "Lean statement proved"

- **Chosen.** The badge says "Lean statement proved" only when the comparison with the challenge holds and a
  kernel replay (the project toolchain's `con-leche` and `con-ron`, run while the site is generated, both of
  which must accept) accepted the judged theorem with every constant it depends on, in the project, in its
  dependencies and in Lean's own library, each starting from its own built-in prelude, and the theorem rests on
  no axiom outside Lean's standard three. Otherwise it says "Not accepted: a kernel checker rejected this
  build", "Not accepted: the two kernel checkers disagree on this build", "Not a theorem in the challenge: …",
  "Same Lean statement as the challenge; no sorry;
  permitted axioms: as the compiled files report, with no verdict of a kernel replay" (a replay stopped),
  "…, not replayed by a kernel" (nothing replayed), or, when the theorem rests on an axiom outside the standard three (also one the challenge permits), "Same Lean
  statement as the challenge; not checked by the kernel replay: it rests on an axiom outside Lean's standard
  three (NAME), and a replay checks only what rests on the standard three alone, so it is not shown as proved"
  (`SITES.md`; `MATRIX.md` rows M1, M10 to M13).
- **Alternative.** Reserve "proved" for a result of `lake comparator` and say "Same Lean statement; kernel
  replay accepted" here.
- **For "proved".** It is what the replay establishes for that theorem as a Lean statement: two kernel checkers
  accepted the theorem and everything it rests on, each from its own built-in prelude, and it rests on no
  axiom beyond Lean's standard three. The line under the
  badge says exactly what was checked, and the text under the cards says what the comparison does not do.
- **Against.** The replay does not rebuild from source in a sandbox, the two checkers share their design (`con-ron` is a second implementation of `con-leche`'s checker, in
  another language), and it checks an export the generator itself writes; a badge is read before its
  footnote.

## 2. "Lean complete" counts nodes that rest on an axiom

- **Chosen.** "Lean complete" means "a Lean statement, and no sorry in a node's Lean code or in what that code uses", for theorems and
  definitions alike. A node whose proof rests on a project axiom or on compiled code counts as Lean complete
  (`fork:src/VersoBlueprint/Stats/Collect.lean` `leanProgressOf`), while its mark is `⚠`, its fill is grey, and
  one such node keeps the site's counts, bars and legends grey with the reason ("The kernel replay accepted the
  build, and the counts are as the compiled files report: N nodes without sorry rest on the axiom NAME, which a
  so it was not checked and is not shown as proved."; `MATRIX.md` row M5).
- **Alternatives.** Say "sorry-free" or "no sorry" instead of "Lean complete"; take such nodes out of the count;
  show them as a segment of their own in the bar.
- **For "complete" as it is.** Consistent with the bar's other states ("dependencies too", "a dependency is
  not"); reads naturally for definitions, which are never "proved"; the colour and the sentence beside the count
  already withhold the positive reading.
- **Against.** "Complete" suggests "finished, nothing more to check"; the count and the marks disagree in tone
  for those nodes (`QUESTIONS.md` Q17); "sorry-free" says exactly what is counted.

## 3. The mark of a file no second checker has checked

- **Chosen.** One tick: `✓✓` in the success colour (saved, and an independent check accepted this text). The
  state "Lean's elaborator reported no errors or warnings; no second checker" is a dimmed dash (`–`), on the
  tab and in the gutter, and its words claim no kernel verdict. The engine item's idle mark is the word `idle`.
- **Alternatives.** A dimmed tick; a ring; a dot; no mark at all; a single green tick for the accepted state
  instead of the double one.
- **For the dash.** A tick is read as "right" whatever its colour; the state establishes only that one program
  reported nothing bad, and a forged theorem is in exactly this state until it is saved. The dash differs from
  the tick by shape, at every gutter width and without colour. The dot is the mark of a tab that is not in front,
  and "no mark" would not tell "finished without a report" from "not looked at yet".
- **Against.** Most of the time a user is in this state (typing; the re-check runs on save), and some will miss
  the tick beside a theorem Lean has just finished. The double tick, kept for the accepted state, could be a
  single tick, since no other state has a tick.

## 4. A check without the project's settings is shown, with every positive mark withheld

- **Chosen.** When Lake gives no answer for a file (an import not built, a lookup over its limit, a toolchain
  not installed), IDEiL still elaborates it, shows the errors found, and withholds every positive mark: `L?`,
  no dash and no tick in the gutter, no `✓` in the bar (`VOCABULARY.md`, "A qualifier").
- **Alternative.** Elaborate nothing when Lake gives no answer, as Lean's own server reports the failure at the
  import line.
- **For showing.** Errors found without the options are real problems far more often than not, and a project
  that is only partly built still shows its files' errors; bad news is not a positive mark.
- **Against.** A file elaborated with the wrong options can show errors that `lake build` would not, and
  warnings that differ; the cleaner rule has one state fewer to explain.

## 5. Refusing the user's git commands in repositories with filter drivers

- **Chosen.** In a trusted folder the user's commit, stash, add and reset from IDEiL run the repository's hooks,
  as `git` in a terminal does; in a repository whose own configuration defines a filter driver (as a large-file
  extension set up per repository does) they are refused with a message naming the drivers
  (`Ideil/Project/Git.lean` `filtersRefusal`).
- **Alternative.** Run the drivers in a trusted folder and say so in the trust prompt.
- **For refusing.** Running the commands with the drivers off would store other contents than the repository
  means; running the drivers runs a program the repository's configuration names, on every file.
- **Against.** Users of such repositories lose IDEiL's git commands entirely; trust already lets the folder's
  code run (Lake, `#eval`), so one more program is not a new kind of risk once the folder is trusted.

## 6. The restricted folder's terminal

- **Chosen.** A restricted folder's terminal starts in the user's home folder with a line that says why and gives
  the `cd` (`restrictedShellNotice`).
- **Alternative.** Start in the folder and say so.
- **For the home folder.** A shell prompt that shows the git branch runs `git` with the repository's settings
  (for example its file-monitor program) before the user types anything; starting elsewhere closes that common
  case.
- **Against.** It surprises users who expect the terminal in the project; entering the folder is one `cd`
  away and then runs the same prompt anyway.

## 7. No numbering on generated sites

- **Chosen.** A site generated from code numbers nothing, also no chapters; nodes are titled "Theorem
  FULL.NAME". A written blueprint keeps its author's numbers. A paper's number appears only from
  `informal-claims.json`.
- **Alternative.** Keep numbers with a prefix ("node 2.28").
- **For none.** A prefixed number is still quoted as a number: in the example port, the blueprint Create from
  Code writes numbers the main theorem 2.28, while the paper's result is its Theorem 2.2 (`MATRIX.md` rows M6
  and M7; on the written blueprint the link says "This site's Theorem 2.28").
- **Against.** Long declaration names are harder to cite and to scan; chapter numbers carry no such risk.

## 8. Attestations unsigned

- **Chosen.** An attestation in `informal-claims.json` is free text (who, when, a note), shown as "Attested by
  NAME, DATE: NOTE" with "An attestation is a person's statement, not a check."; IDEiL does not verify who wrote
  it; no mark, colour or count depends on it.
- **Alternatives.** Signed attestations (for example a signature over the declaration's name, its statement's
  hash and the claim); attestations only from the repository's commit history; no attestations at all.
- **For unsigned.** Simple; honest about what it is; anything shown is labelled as a person's statement.
- **Against.** Anyone who can edit the file can attest in anyone's name; a signature would at least bind a key to
  the statement as it was.

## 9. The site's kernel checkers are the project toolchain's programs

- **Chosen.** The site's replay runs the `con-leche` and `con-ron` of the project's own Lean installation (IDEiL
  passes the installation as `LEAN_SYSROOT`; `vbp build` gets it from Lake), and the page names each program with
  its Lean version and the first digits of its SHA-256. IDEiL's pin of con-leche (`Ideil/Kernel/CheckerPins.lean`:
  size and SHA-256, which the editor's re-check compares before it runs a private copy of the program) does not
  apply to them (`SITES.md`, "The kernel replay"). The product removes the generator's checker variables from the
  environment of every generator it starts, so the environment IDEiL was started with cannot name other programs.
- **Alternative.** Compare the site's checkers with a recorded size and SHA-256 too, as the editor's re-check does, and
  give no verdict from any other program.
- **For the project's program.** The site reports on the project's build; its compiled modules were written by
  that toolchain, and a site built with `vbp build` outside IDEiL says the same as one IDEiL builds. A project on
  another Lean version has no pin IDEiL could know.
- **Against.** A toolchain folder can hold any program under that name; the editor's strongest mark already
  refuses that, and the site's strongest word could follow the same rule for IDEiL's own toolchain. The page
  shows the first digits of each program's SHA-256, so a reader can compare them.

## 10. The permitted axioms are the challenge's own list

- **Chosen.** Each challenge's `comparator.json` (in its folder `Comparator/<Name>/`, the one layout the
  generator accepts) names the theorems judged and the `permitted_axioms`; the band judges by that file, and
  IDEiL reads none of it.
- **For.** The file is the one `lake comparator` is configured by, so the band and `lake comparator` are asked
  the same question, and a project axiom is never hidden behind "proved" (a proof resting on one gets the
  verdict `axioms` whatever the file lists).
- **Against.** A list that permits too much makes "proved" a weaker statement; the band shows the axioms of the
  proof beside the verdict so that a reader can see them.

## 11. Smaller ones

| Chosen | Alternative | Note |
|---|---|---|
| The feature keeps the name "the verified re-check" (manual, some tab hover lines) | "the re-check", "the second check" | "verified" names the checker's mode (`con-leche --verified`); labels that state an outcome do not use the word alone |
| The image tab says "matches its manifest" | "verified" | the manifest ships with the image |
| The Comparator audit says "Printed statements match" | "Solution matches" | printed text can be equal for different terms |
| The chapter table's last column counts nodes whose own Lean code has no `sorry` | only those whose dependencies are complete too | |
| A tab whose text changed while hidden shows `Δ` "Changed since its last check" | keep the old mark (VS Code keeps its decorations) | |
| Gutter marks of declarations below an edit disappear until the next statuses | keep them | |
| The claims file is `informal-claims.json` | fields in `comparator.json`; a blueprint option | the judge's file would make a claim read as judged |
| The line under chapter-card statements on every card with both columns | only on cards without a claim | |
| Lean's own kernel gets no status item and no mark in the editor: it stays on while a file is elaborated and IDEiL claims nothing from it; only con-leche's acceptance after a save gives a positive mark | a status item naming the kernel in use; a mark for the elaborating process's own check | a mark from the process that also ran the user's code would be the process's word about itself |
| A rejected site replay takes the positive mark from every node | per-node verdicts | the checker stops at its first problem, so which other declarations are sound is not known |
| An Undo back to text the checker accepted shows the dash until the next save | reuse the earlier acceptance of identical text | reuse would be a second route to the strongest mark, needing the accepted texts and their inputs kept and confirmed |

## 12. Files with items con-leche does not judge, and sites whose generator is not known

- **Chosen (the tab).** A saved file whose clean text con-leche accepted in part, because it holds an `unsafe`
  declaration, a `partial` definition or an `example` (none of which is in the export), shows `K∅` on its tab
  (the codicon `eye-closed`, dim), never the double tick, with the counts in the hover. One function decides it,
  `State.partlyJudgedTab` (`Ideil/UI/State/TabCheck.lean`), so the behaviour can be changed in one place.
  The declarations con-leche did judge keep their ticks; each declaration holding an item shows `∅`.
- **Alternatives.** Filter the gutter only, leaving the tab's double tick; tick the tab regardless and say it in
  the hover; no tick at all for such a file, the gutter included (`docs/design/second-checker.md`).
- **For.** A double tick on the tab reads as "this file was checked by two checkers", and for such a file that is
  not so of the whole; the gutter still tells which declarations were judged.
- **Against.** Many projects have an `example` or a `partial def`; for them the tab never shows the double tick,
  and a reader who wants the whole file judged has to read the hover.
- **Chosen (the glyphs).** `K∅` on the tab, `∅` in the gutter, the codicon `eye-closed` in the window: a closed
  eye for "not looked at", dim and never the success colour. The dash is the mark of "no second checker looked",
  and a warning colour would claim a defect, which these items are not.
- **Chosen (the press words).** "not judged by con-leche: an `unsafe` declaration is not in the export, so only
  Lean's own kernel can have checked it". The alternative "is checked by Lean's own kernel only" would be false
  for a file that sets `debug.skipKernelTC`; "can have checked" claims no more than the export's absence.
- **Chosen (sites).** A served blueprint site's marks are taken as the two-checker replay's only when its Project
  Stats page says schema exactly 11 (`Ideil.UI.SiteMarks.twoCheckerSchema`). Any other schema shows the frame line
  "This site's marks come from the project's own generator (…); IDEiL has not checked them": a site of an
  earlier revision of the fork (schema 9 or 10, whose counts of complete nodes have another meaning; schema 8, whose marks do not depend on whether a module's source still matches
  the build; schema 7, its Lean 4.35 revision) as well as a later schema IDEiL has not read yet. The alternative,
  schema 11 or later, would vouch for a generator IDEiL has not read; an earlier schema too, for one that can show a
  positive mark beside a source changed since the build.
