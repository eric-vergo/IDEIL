# Choices the owner has not confirmed

The wording and design choices made in this round that are recorded as "defaults taken, pending the owner's
review" (`docs/decisions/WP8-R8-X5-what-proved-means.md`, `docs/decisions/WP8-FX-V-verdicts-and-permits.md`,
`docs/status/R8-X5.md`, `docs/status/WP8-FX-V.md`, `docs/status/WP8-FX-QA8.md`). Each: what was chosen, the
alternatives, and the argument for each side. A reviewer's opinion on any of them is welcome.

## 1. The verb "proved" in "Lean statement proved"

- **Chosen.** The headline badge says "Lean statement proved", qualified by the sentence under the card
  ("Compared by this site's generator from the compiled modules of this build: not rebuilt in a sandbox and not
  replayed in a kernel, as lake comparator does.").
- **Alternative.** "Same Lean statement, no sorry, permitted axioms" (the decision's own stricter wording), or
  "Matches the challenge" plus the axiom list.
- **For "proved".** It is what a reader looks for; the qualifier is on the same card; the words before it
  ("Lean statement") stop it being read as the paper's theorem.
- **Against.** Nothing on the site's side checks the proof: no kernel replays it. A solution whose proof rests on
  a constant added with the kernel switched off satisfies the computation (`SITES.md`, "What follows from no
  replay"; on `MATRIX.md` row M10 the built site says "Lean statement proved" for a proof `leanchecker` rejects). A badge is read before its footnote. The
  stricter wording says exactly what was computed.

## 2. "Lean complete" versus "sorry-free"

- **Chosen.** "Lean complete" for "no sorry in a node's Lean code or in what it uses", for theorems and
  definitions alike; the bar's other states ("dependencies too", "a dependency is not") are about completeness.
- **Alternative.** "sorry-free", or "no sorry".
- **For "complete".** Consistent with the bar; reads naturally for definitions, which are never "proved".
- **Against.** "Complete" suggests "finished, nothing more to check". The count includes nodes whose proof rests
  on a project axiom or on compiled code (`fork:src/VersoBlueprint/Stats/Collect.lean` `leanProgressOf`), which
  the node marks show with `⚠`, not `✓`: the count and the marks disagree in tone for those nodes. "sorry-free"
  says exactly what is counted.

## 3. The dimmed tick being a tick at all

- **Chosen.** Two positive marks on a tab: `✓✓` in the success colour (saved, and an independent check accepted
  this text) and a single dimmed `✓` (elaborated without errors or warnings, Lean's kernel inline, no second
  checker). The gutter follows. The engine item's idle mark is the word `idle`.
- **Alternatives** (from the decision): a ring, a tilde, a word ("elaborated"), or no mark.
- **For a dim tick.** It is what most users want to see while typing: the file is clean as Lean sees it. It
  never takes the success colour, and the hover says what is missing.
- **Against.** It is a tick: on a forged buffer it is the mark shown (`MARKS.md`, "What is not detected", item
  1), on the external engine it is the strongest mark there is, and in the GUI gutter it has the same shape as
  the success-coloured tick of an accepted definition (only the colour differs). Its hover also states a kernel
  verdict the state does not claim (open finding J in `HISTORY.md`); fixing the words is needed under either
  choice.

## 4. Refusing the user's git commands in repositories with filter drivers

- **Chosen.** In a trusted folder the user's commit, stash, add and reset from IDEiL run the repository's hooks,
  as `git` in a terminal does; in a repository whose own configuration defines a filter driver (as a large-file
  extension set up per repository does) they are refused with a message naming the drivers
  (`Ideil/Project/Git.lean` `filtersRefusal`).
- **Alternative.** Run the drivers in a trusted folder and say so in the trust prompt.
- **For refusing.** Running the commands with the drivers off would store other contents than the repository
  means; running the drivers runs a program the repository's configuration names, on every file.
- **Against.** Users of such repositories lose IDEiL's git commands entirely; trust already lets the folder's
  code run (Lake, `#eval`), so one more program is not a new kind of risk once the folder is trusted.

## 5. The restricted folder's terminal

- **Chosen.** A restricted folder's terminal starts in the user's home folder with a line that says why and gives
  the `cd` (`restrictedShellNotice`).
- **Alternative.** Start in the folder and say so.
- **For the home folder.** A shell prompt that shows the git branch runs `git` with the repository's settings
  (for example its file-monitor program) before the user types anything; starting elsewhere closes that common
  case.
- **Against.** It surprises users who expect the terminal in the project; entering the folder is one `cd`
  away and then runs the same prompt anyway.

## 6. No numbering on generated sites

- **Chosen.** A site generated from code numbers nothing, also no chapters; nodes are titled "Theorem
  FULL.NAME". A written blueprint keeps its author's numbers. A paper's number appears only from
  `informal-claims.json`.
- **Alternative.** Keep numbers with a prefix ("node 2.28").
- **For none.** A prefixed number is still quoted as a number; in the example the site's "Theorem 2.28" was the
  paper's Theorem 2.2.
- **Against.** Long declaration names are harder to cite and to scan; chapter numbers carry no such risk.

## 7. Attestations unsigned

- **Chosen.** An attestation in `informal-claims.json` is free text (who, when, a note), shown as "Attested by
  NAME, DATE: NOTE" with "An attestation is a person's statement, not a check."; IDEiL does not verify who wrote
  it; no mark, colour or count depends on it.
- **Alternatives.** Signed attestations (for example a signature over the declaration's name, its statement's
  hash and the claim); attestations only from the repository's commit history; no attestations at all.
- **For unsigned.** Simple; honest about what it is; anything shown is labelled as a person's statement.
- **Against.** Anyone who can edit the file can attest in anyone's name; a signature would at least bind a key to
  the statement as it was.

## 8. Without `comparator.json` the permitted axioms are the standard three

- **Chosen.** The `Comparator/Challenge.lean` layout without a configuration file judges every theorem of the
  challenge and permits Lean's standard three (before: any axiom).
- **For.** A project axiom is never hidden behind "proved". **Against.** `lake comparator` is configured by
  that file (the fork reads it as `lake comparator` does and requires its `permitted_axioms` field,
  `ChallengeConfig.parse`), so for the layout without it the rule is the site's own.

## 9. Smaller ones

| Chosen | Alternative | Note |
|---|---|---|
| The feature keeps the name "the verified re-check" (manual, the tab's hover lines) | "the re-check", "the second check" | "verified" names the checker's mode (`con-leche --verified`); labels that state an outcome no longer use the word |
| The image tab says "matches its manifest" | "verified" (before) | the manifest ships with the image |
| The Comparator audit says "Printed statements match" | "Solution matches" (before) | printed text can be equal for different terms |
| The chapter table's last column counts nodes whose own Lean code has no `sorry` | only those whose dependencies are complete too (before) | |
| A tab whose text changed while hidden shows `?` "Changed since its last check" | keep the old mark (VS Code keeps its decorations) | |
| Gutter marks of declarations below an edit disappear until the next statuses | keep them | |
| The claims file is `informal-claims.json` | fields in `comparator.json`; a blueprint option | the judge's file would make a claim read as judged |
| The line under chapter-card statements on every card with both columns | only on cards without a claim | |
| With the kernel inline (`cpp`), "accepted by the kernel" means Lean's kernel accepted what it was given; a file that turns the kernel off is caught only by the re-check | — | see item 3 and `HISTORY.md` J |
