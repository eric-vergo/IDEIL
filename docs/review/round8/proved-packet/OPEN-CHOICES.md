# Choices the owner has not confirmed

The wording and design choices made in this round that are recorded as "defaults taken, pending the owner's
review" (`docs/decisions/WP8-R8-X5-what-proved-means.md`, `docs/decisions/WP8-FX-V-verdicts-and-permits.md`,
`docs/status/R8-X5.md`, `docs/status/WP8-FX-V.md`, `docs/status/WP8-FX-QA8.md`). Each: what was chosen, the
alternatives, and the argument for each side. A reviewer's opinion on any of them is welcome.

## 1. The verb "proved" in "Lean statement proved" (changed since the first version of this packet)

- **Now.** The badge says "Lean statement proved" only when a kernel replay (the toolchain's `leanchecker`, run
  while the site is generated) accepted the judged theorem with every constant it depends on, in the project,
  in its dependencies and in Lean's own library, starting from an empty environment
  (`docs/decisions/WP8-FX-SITE-replay-what-is-reached.md`). Otherwise it says "Proof
  rejected by the kernel checker", or the stricter wording "Same Lean statement as the challenge; no sorry;
  permitted axioms: as the compiled files report, not replayed by a kernel" (`SITES.md`; `MATRIX.md` rows M1, M10
  to M13).
- **Still a choice.** Whether "proved" is the right verb even after this replay: it does not rebuild from source
  in a sandbox, it shares its kernel with the elaborating `lean`, and it checks an export that the generator
  itself writes. The band under the headline says so. The alternative is to reserve "proved" for a result of
  `lake comparator` and say "Same Lean statement; kernel replay accepted".
- **Also a choice.** One export holds what every node and every judged theorem depends on, checked within a time
  limit (480 s in IDEiL, 900 s in `vbp build`); a rejected replay takes the positive mark from every node of the
  site. Lean's own library is checked with everything else. An unchanged project still pays for writing the
  export on every build.

## 2. "Lean complete" versus "sorry-free"

- **Chosen.** "Lean complete" for "no sorry in a node's Lean code or in what it uses", for theorems and
  definitions alike; the bar's other states ("dependencies too", "a dependency is not") are about completeness.
- **Alternative.** "sorry-free", or "no sorry".
- **For "complete".** Consistent with the bar; reads naturally for definitions, which are never "proved".
- **Against.** "Complete" suggests "finished, nothing more to check". The count includes nodes whose proof rests
  on a project axiom or on compiled code (`fork:src/VersoBlueprint/Stats/Collect.lean` `leanProgressOf`), which
  the node marks show with `⚠`, not `✓`: the count and the marks disagree in tone for those nodes. "sorry-free"
  says exactly what is counted. The colours now follow the kernel replay (`SITES.md` "Colour"): the count's
  words stay "Lean complete" and "Fully closed" in every state, with "as the compiled files report, not
  replayed by a kernel" or "this build was rejected by the kernel checker" beside them when no accepted replay
  of every node stands behind them.
- **Settled** (`docs/decisions/WP8-FX-SITE-replay-what-is-reached.md`): a node that rests on an axiom outside
  the standard three is no longer filled green, and one such node keeps the site's counts, bars and legends
  grey with the reason. It is still counted under "Lean complete". The alternative that remains: take such
  nodes out of that count, or show them as a segment of their own.

## 3. The mark of a file no second checker has checked (changed since the first version of this packet)

- **Now.** One tick: `✓✓` in the success colour (saved, and an independent check accepted this text). The state
  "Lean's elaborator reported no errors or warnings; no second checker" is a dimmed dash (`–`), on the tab and
  in the gutter, and its words claim no kernel verdict. The engine item's idle mark is the word `idle`.
- **For the dash.** A tick is read as "right" whatever its colour; the state establishes only that one program
  reported nothing bad, and a forged theorem is in exactly this state until it is saved. The dash also differs
  from the tick by shape, at every gutter width and without colour.
- **Against.** Most of the time a user is in this state (typing; the re-check runs on save), and some will miss
  the tick beside a theorem Lean has just finished. A ring, a dot or no mark at all were the other candidates
  (`docs/decisions/WP8-FX-V2-replay-and-marks.md` §2).
- **Also a choice.** The accepted mark stays a double tick, though a single green tick would now be unambiguous.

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
| With Lean's own kernel switched off (`IDEIL_KERNEL=skip`) a saved file the re-check accepted gets `✓✓`; its hover names what was skipped | keep a warning mark as long as the kernel is off | the mark follows what was checked; `HISTORY.md` J2 |
