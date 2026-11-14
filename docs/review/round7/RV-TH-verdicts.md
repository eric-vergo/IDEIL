## RV-TH batch 1: verifier's verdicts (AB1, AB2, AB3 at 31a5740b)

Ran on `/Users/eric/Github/IDEIL-wt-qa` at `9dc814c1`, an ancestor of `31a5740b`. `git diff 9dc814c1 31a5740b` touches
none of `Ideil/Term/Input.lean`, `Ideil/Term/ColorQuery.lean`, `Ideil/UI/ThemeRecipe.lean`, `Ideil/UI/ThemeEditor/*`,
`Ideil/UI/ThemeCheck.lean`, `LeanTests/ThRecipe.lean`, `ThRecipeJobs.lean`, `ThDesigner.lean`, `ThCheck.lean`,
`ThTermColors.lean`, `Fuzz/Term.lean` or `proofs/`, and none of them changed on main after `31a5740b`. Every run:
`source scripts/home-isolate.sh` in that copy (a scratch HOME, the real ELAN_HOME, the 4.35.0 toolchain first on PATH),
then the 4.35.0 toolchain's `lean` called by its full path, with LEAN_PATH set to the copy's `.lake/build/lib/lean` and
the leantex and lean4lean build folders. No Lake, no elan proxy, no build, no GUI. Nothing was downloaded; no process
is left running. Scratch files: `/tmp/rev-rv-th-verifier/{Dec,Undo,Undo2}.lean` (written by me, not the reviewer's
scripts). Third parties: nothing to report.

| id | verdict | severity | fix |
|---|---|---|---|
| AB1 | CONFIRMED (ran) | P3 | small |
| AB2 | CONFIRMED (read) | P2 | medium |
| AB3 | CONFIRMED (ran) | P2 | small |

### AB1: CONFIRMED (ran), P3, small

**Read.**
- `scanOsc` (`Input.lean:307-315`) returns `(body, false, b :: rest)` once `acc.length > ColorQuery.maxBody` (64), that
  is at the 66th body byte.
- `oscStep` (`:330`) answers `.reply .dropped rest`, and `decodeAllRep` (`:402-415`) goes on decoding `rest` as keys.
  BEL (0x07) becomes `Key.ctrl 'g'` (`:388`), which is bound to Go to Line / Find Next (`KeyMap.lean:108-113`).
- The terminal shell hands every stdin chunk straight to `feedEvents` (`App.lean:268-277`); nothing filters before it.
  `accept` and `hold` only decide whether colours are stored, not whether the tail is typed.

**Ran** (`Dec.lean`: `feedEvents`, then one read timeout).
- `ESC ] 52;c;` + 100 × `A` + BEL: 40 × `'A'`, then `Key.ctrl 'g'`. Same with the window open and `hold` on, and with the
  window closed (the state for the rest of the session).
- The same string split into two reads: the same events. With ST as the terminator: 40 × `'A'`, then Alt-`\`.
- A body of exactly 65 bytes is dropped whole; at 66 bytes the result is `'A'` + Ctrl-G.
- `ESC ] 4;` + 70 × `1` + BEL: 7 × `'1'` + Ctrl-G.
- The TH16 test's short OSC 52 reply is dropped whole. A body holding `é` types `'é'`, `'B'`, `'B'`, Ctrl-G.

**What it contradicts.**
- `Input.lean:22-28` ("Neither ever becomes an event … everything else is dropped"), `ColorQuery.lean:17-20`
  ("anything else is dropped"), and the TH16 status plan item 2 ("everything else dropped").
- TH16 knew that decoding resumes (`LeanTests/ThTermColors.lean:159`, a comment; the check at `:162` looks only at the
  stored colours). It also meant OSC 52 replies to be dropped (`:155`, with a 9-byte payload).
- Decision §1.5 records the 64-byte bound, not that the tail of a longer string is typed.
- It is not recorded in BUGS.md or in any status file's open items. The `input-answers` fuzz target builds only valid
  answers of at most 23 bytes (`Fuzz/Term.lean:210-233`).

**Severity: P3, not P2.** IDEiL never provokes a long digit-led reply itself:
- its other OSC writes are an OSC 52 set, which terminals do not answer, and OSC 2 with control characters removed
  (`Ansi.lean:49-55`);
- the integrated terminal answers or ignores OSC queries itself and forwards none (`Vt.lean:715-763`).

It takes another process writing a query to the same tty, or a terminal that sends such strings unasked. When it does
happen, junk is typed into the document or prompt and Ctrl-G runs.

### AB2: CONFIRMED (read), P2, medium

**The Fix the product runs.**
- The Check page's Fix button (`Keys.lean:118`, `fixCheck`) and `f` (`Keys.lean:267-268`) both reach `fixFailure`
  (`ThemeEditor/Check.lean:176-190`).
- That goes to `ThemeCheck.preview` (`ThemeCheck.lean:270-278`, `fixOn`) and `ThemeCheck.edit?` (`:281-282`, `.fixOn`),
  then `applyEdit`'s `.fixOn` arm (`ThemeEditor/Edit.lean:301-307`).
- `a` goes to `fixAll` (`Check.lean:212-264`, `fixJointOn`).

**Dead code.**
- `git grep` at `31a5740b` finds no construction of `Edit.fix` or `Edit.fixJoint` in `Ideil/`, `IdeilGui/`,
  `LeanTests/` or `proofs/`: only the constructors (`ThemeRecipe.lean:1090`, `:1092`) and the match arms
  (`Edit.lean:293-300`).
- TH7 (`5d62ab28`) removed the last ones: the old `fixFailure`'s `.fix …` and `fixPage`'s `.fixJoint …`.
- So `fixPairIn`'s only product caller is a dead arm, and `fixPair` has none. Both are still reached from
  `LeanTests/ThRecipe.lean:309-335`, `LeanTests/ThRecipeJobs.lean:266-353` and
  `proofs/IdeilProofs/UI/ThemeRecipe.lean`.

**Why the proofs do not carry over.**
- `fixOn` (`ThemeRecipe.lean:730-742`) is a separate copy of `fixPairIn`'s body (`:647-664`), not defined through it,
  and no theorem relates the two.
- TH7's decision §3 ("fixPairIn and fixJointIn are fixOn and fixJointOn on the slots' own colours") describes their
  behaviour, not their definitions, so nothing proved about `fixPairIn` transfers to `fixOn`.
- With `inkBg`, `fixOn` writes the background (`setInk`, `:718-721`), which is outside the theorem's "foreground
  override" statement.

**What the tests cover.**
- No test calls `fixOn` or `ThemeCheck.preview` directly.
- The pin guard of the live `f` path (`fixOn`'s `.pinned`) is exercised by no test; the "a … moves no pin" checks go
  through `fixJointOn`.
- Meanwhile "TH3: Fix never moves a pinned slot", "TH5b: Fix never moves a pin", the 120-case "lightness only, never a
  pin" property check, `fixPair_pinned` and `fixPairIn_fixed` all exercise `fixPairIn` / `fixPair`.

**Docstrings with a wrong contract.** `ThemeRecipe.lean:34` ("the one-click Fix"), `fixPairIn`'s docstring (`:639`),
`FixResult` (`:615`), and the proofs' module doc as the manual repeats it (`ProvedProperties.lean:1066-1075`). None of
this is recorded as open anywhere.

**Severity: P2.** Checks and theorems named for the user's Fix cannot fail when it regresses: removing `fixOn`'s pin
check would leave every check and both theorems passing. Today the live functions carry the same pin guard and solver,
so the user sees no defect now.

### AB3: CONFIRMED (ran), P2, small

**Read.**
- `pinSel` (`Keys.lean:232-241`) goes through `applyEdit .togglePin` (`Edit.lean:284-285`), then `applyRecipe`, then
  `applyDerived`.
- `pinWith` (`ThemeRecipe.lean:568-575`) adds only the pin and overrides equal to the current values, so the derived
  styles do not change.
- `applyDerived` then takes its early return (`Edit.lean:247-248`): it keeps the new recipe, pushes nothing onto undo
  and leaves redo as it was.
- `undoTheme` (`:370-382`) restores the newest snapshot, recipe included (`restoreSnap`, `:362-367`).
- No decision exempts pins from undo. `undoTheme`'s contract is "`z`: undo the last edit"; TH5b §2 says "`z` takes back
  the newest kept edit".
- By reading, the same path applies to any edit that changes the recipe but no style (a link or reset to an equal
  value, a contrast step that moves nothing). My link case (`l` on token.ident) did change the style, and it pushed an
  entry.

**Ran** (`Undo.lean`, `Undo2.lean`): IDEiL Dark, the designer opened, its jobs run in place, keys only.
- `i` on token.number: italic, undo depth 1.
- `p` on token.string: pinned, hint "token.string: pinned (Fix never moves it)", undo depth still 1.
- `z`: hint "Undone"; token.string is no longer pinned and token.number is no longer italic; undo depth 0.
- `p` with nothing before it, then `z`: "Nothing to undo", and the pin stays.
- `i`, `z`, `p`, `Z`: hint "Redone"; the italic is back and the pin is gone.

**Severity: P2.** An ordinary sequence (pin, then undo) undoes two edits and silently removes a pin, after which Fix
may move that slot. `Z` recovers it only until the next edit.
