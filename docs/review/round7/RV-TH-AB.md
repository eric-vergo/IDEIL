# RV-TH, reviewer AB: the theme designer track

Reviewed: the code of TH1, TH2, TH3, TH4, TH5, TH5b, TH6, TH7, TH8, TH9, TH12, TH13, TH14, TH15, TH16 and
TH18 as it stands on main at `31a5740b`. Both lenses: behaviour and safety, then evidence and structure.
I changed nothing in any checkout. I ran things in the built copy `IDEIL-wt-qa` at `9dc814c1` (an
ancestor of `31a5740b`; `git diff 9dc814c1 31a5740b` touches no theme, terminal-input, colour or paint
file, only `Ideil/Term/Screen.lean` among the `Term` files), under a scratch home from
`scripts/home-isolate.sh`. Nothing was downloaded.

## Verdict

**Sound with changes.** The colour core, the theme file's hostile-line filter, the VS Code import's
limits, the caching of the designer's background jobs and the macOS appearance reader hold up under
reading, and the theme suites pass. Three defects need a change:

- the terminal input decoder types out the tail of any OSC string longer than 65 bytes, with a Ctrl-G at
  the end (AB1);
- the Fix that is proved and unit-tested (`fixPairIn`) is no longer the one the designer runs, which is
  `fixOn`/`fixJointOn` (AB2);
- a pin pushes no undo entry, so the next `z` reverts the previous edit and the pin together (AB3).

The rest are minor: file writing, cost and docstring contracts, and style.

## Findings, most serious first

### AB1 (P2, TH16): an OSC string longer than 65 bytes is typed as keys, its BEL as Ctrl-G

- **Where**: `Ideil/Term/Input.lean:307-315` (`scanOsc`: past `ColorQuery.maxBody` bytes it returns
  "not terminated" with the rest of the input) and `:330` (`oscStep`: `.reply .dropped rest`, decoding
  resumes in the middle of the string).
- **Contracts this breaks**: `Input.lean:22-28` ("Neither ever becomes an event … everything else is
  dropped"), `ColorQuery.lean:17-22` ("anything else is dropped"), and the TH16 decision §1.5
  ("Answers are never typed").
- **Scenario (ran)**: I fed a decoder with the window open and `hold` on, in one read, `ESC ] 52;c;`,
  100 × `A` and then `BEL`, the shape of an OSC 52 clipboard reply. The events were 40 × `char 'A'`,
  then `Key.ctrl 'g'`.
  - `ESC ] 4;` + 70 digits + `BEL` gave 7 typed `1`s and Ctrl-G.
  - A short colour answer was consumed correctly, with typed text after it kept.
  - The same thing happens to an OSC body holding a byte ≥ 0x7F. That rule was meant for a stray
    `ESC ]` + digit typed by the user, but it also applies inside a long reply.
  - (Script: `/tmp/rev-rv-th-decoder/Dec.lean`, run with `lake env lean` in the built copy.)
- **How it is reached**: IDEiL itself only asks short questions. But anything that makes the terminal
  send a long digit-led OSC reply while IDEiL runs ends up as typed text. Examples are a process
  writing an OSC 52 read request or an iTerm2 OSC 1337 report request to the same tty, or a terminal
  that answers at length.
- **Consequence**: text inserted into the open document (or into a prompt), and Ctrl-G (Go to Line or
  Find Next) run as a command. This is exactly what TH16 set out to prevent.
- **Why the tests miss it**: the fuzz target `input-answers` only puts well-formed colour answers into
  typed text (`LeanTests/Fuzz/Term.lean:24-26`), and `test_th16.py` sends only those.
- **Direction**:
  - Once a digit-led OSC string passes `maxBody`, keep discarding until BEL, ST, or CAN/SUB (or a
    bounded count), across reads: a decoder flag such as "skipping an OSC string". Never resume in
    the middle of it.
  - Add a unit and fuzz case with an over-long OSC 52 reply.
  - (Outside TH16's stated scope, but the same class: OSC replies that start with a letter, such as
    title reports `ESC ] l…`, and DCS replies are still decoded as keys.)

### AB2 (P2, TH7 replaced the path; TH3/TH5b tests and the proofs package): the Fix that is proved and tested is not the Fix the designer runs

- **What the designer runs**:
  - `f`: `fixSel` → `fixFailure` → `ThemeCheck.edit?` (`Ideil/UI/ThemeCheck.lean:281-282`) builds
    `Edit.fixOn` → `ThemeRecipe.fixOn` / `fixJointOn`.
  - The Check page's Fix button: the same path.
  - `a`: `fixAll` (`Ideil/UI/ThemeEditor/Check.lean:212-266`) → `fixJointOn`.
- **What is now unreachable**: nothing in the product builds `Edit.fix` or `Edit.fixJoint`. Their arms
  in `applyEdit` (`Ideil/UI/ThemeEditor/Edit.lean:293-300`) are never reached. So
  `ThemeRecipe.fixPairIn` (`ThemeRecipe.lean:647`) and `fixPair` (`:782`) are reachable only from tests
  and proofs.
- **What the proofs and tests cover**:
  - `proofs/IdeilProofs/UI/ThemeRecipe.lean` proves `fixPairIn_fixed` and `fixPair_pinned` and describes
    them as "the one-click Fix … a pinned slot is never moved". The manual's Proved Properties chapter
    repeats this (`manual/Manual/ProvedProperties.lean:1066-1091`).
  - The TH3 and TH5b Fix checks (`LeanTests/ThRecipe.lean:309-335`, `LeanTests/ThRecipeJobs.lean:266-299`)
    exercise `fixPairIn`/`fixPair`.
  - `ThemeRecipe.lean:34`'s module doc still calls `fixPairIn`/`fixPair` "the one-click Fix".
- **How I know (read)**: grep for every construction of `.fix`/`.fixJoint` edits and every caller of
  `fixPairIn`/`fixPair` at `31a5740b`.
- **Consequence**:
  - The proved property and those unit tests cannot fail when the real Fix regresses.
  - The manual tells readers something is proved about a function the app does not call.
  - `fixOn` behaves differently: it moves the background of a reversed cell, so "moves the foreground
    only" does not carry over.
  - `fixOn`/`fixJointOn` do check `isPinned`, and TH7's key-driven checks ("a … moves no pin") cover
    the live path behaviourally. The pin property most likely holds; it is just not proved.
- **Direction**:
  - Restate and prove the theorems for `fixOn` and `fixJointOn`: never a pin; the only change is the ink
    channel's override; the new colour meets the target on the rounded colour.
  - Remove `Edit.fix`, `Edit.fixJoint`, `fixPairIn` and `fixPair` (`fixJointIn` stays, for `pairUp`),
    or route the card's `f` through them.
  - Point the TH3/TH5b checks at the live functions.

### AB3 (P2, TH5): a pin, or a link to an equal colour, pushes no undo entry; the next `z` reverts the previous edit and drops the pin

- **Where**: `Ideil/UI/ThemeEditor/Edit.lean:247`. `applyDerived` returns early when the derived styles
  are unchanged: it keeps the new recipe but pushes nothing onto `undo`. Pinning (`pinWith`) never
  changes a style. Linking or unlinking a slot whose colour equals the target's doesn't either.
- **Scenario (ran)**, IDEiL Dark in the designer, recipe ready
  (script: `/tmp/rev-rv-th-undo/Undo.lean`):
  1. Make `token.number` bold (undo depth 1).
  2. Select `token.string` and press `p`. The hint says "pinned (Fix never moves it)"; undo depth is
     still 1.
  3. Press `z`. The hint says "Undone". `token.number` is no longer bold, and `token.string` is no longer
     pinned: one `z` undid two edits.
  4. A pin made with nothing before it gives "Nothing to undo" and stays.
- **Consequence**: undo does not undo the last edit. A pin the user meant to keep can disappear along
  with an unrelated undo, and then Fix may move that slot.
- **Direction**: push the snapshot whenever the recipe changes (`r' != r0`), not only when the styles
  do. `restoreSnap` already restores the recipe. Add a check for "p then z unpins".

### AB4 (P3, TH8): Export replaces an existing VS Code theme in place, with no rename and no confirmation

- **Where**: `Ideil/Project/ThemeImport.lean:794` writes `Ideil.Rt.IO.writeFile p (exportText sp)` over
  an existing file whenever that file parses as a colour theme.
- **What is recorded**: the decision file records "an existing colour theme is replaced without asking"
  as a default pending review.
- **What is not recorded**: the write truncates the file and then writes. It is not a temporary file
  renamed into place.
- **Scenario (read)**: Enter in the export prompt on the name of the user's own hand-made
  `*-color-theme.json`, with the disk full or an I/O error during the write. The user's theme file is
  left truncated or empty.
- **Direction**: write through `ConfigDir.writeText` or `Rt.IO.writeDurable` (temporary file, then
  rename). Consider asking before replacing an existing file, as a native save panel does.

### AB5 (P3, TH5b; the writer is the pre-existing `ConfigDir.writeText`): theme saves share one fixed temporary name and nothing serialises them

- **Where**: every theme save (`AppJob.saveTheme`, `AppJob.saveThemeHome`, `Ideil/UI/App/Jobs.lean:135`
  and `:161`) runs as its own `IO.asTask`. `ConfigDir.writeText` (`Ideil/Project/ConfigDir.lean:152-161`)
  then writes `<file>.tmp` and renames it.
- **Gaps**:
  - Nothing guards a save in flight: `saveThemeEd` and `RunTheme`'s `.saveTheme` issue a job on every
    press.
  - The temporary name is fixed.
  - The data is not flushed before the rename.
  - On a failed write the `.tmp` file is left behind.
- **Scenario (suspect)**: two saves a few milliseconds apart (Ctrl-S twice; Save Theme and the designer's
  Save; two IDEiL processes). Each first spends milliseconds reconciling or deriving, then they write the
  same `.tmp` concurrently. The truncate/write interleaving can leave a mixed file that one of them
  renames into `theme.conf`, while the other reports a failed save.
  - My attempt to stress this from the interpreter failed: it cannot call the C file primitives.
  - A compiled stress test of two tasks calling `ConfigDir.writeText` with contents of different
    lengths would settle it.
- **Direction**:
  - Serialise theme saves (one job at a time, or a save in flight absorbing the next).
  - Use a unique or `O_EXCL` temporary name; `Rt.IO.writeDurable` already has the flush and the cleanup.

### AB6 (P3, TH4): `theme.conf` is read with no size or file-kind check, up to three times at launch

- **Where**: `ThemeFile.read?`, `readContents?`, `loadContents`, `loadFollow` and `badLinesReport`
  (`Ideil/Project/ThemeFile.lean:199-215`, `:305-311`) read through `ConfigDir.readText?`, which reads
  the whole file and follows links. At launch: `App.lean:180` (`load`), `:182` (`loadFollow`) and
  `:187` (`badLinesReport`); then once per designer recipe job.
- **The stricter copy**: TH8 wrote `ThemeImport.readCapped`, which refuses non-files and anything over
  2 MiB.
- **Scenario (read)**:
  - A huge `theme.conf` is read whole, three times, before the first frame.
  - A FIFO named `theme.conf` blocks launch.
  - A file with one invalid UTF-8 byte is ignored silently (no launch message; the error is swallowed),
    and the next Save replaces it. This part predates TH4.
- **Direction**: one capped reader shared by both, for example `readCapped` moved to `Rt.IO` or
  `ConfigDir`, used for `theme.conf`, with a message when the file is refused.

### AB7 (P3, TH9/TH18): the "no whole derive on the main thread" contract is false for `m`, `o`, `M` and `C`

- **The contract**: `Ideil/UI/ThemeEditor/Edit.lean:19-21`'s module doc, and the TH5b decision's §4:
  "No designer key derives the whole theme on the main thread".
- **What actually happens**:
  - `C` runs `applyRecipe … .all`, a whole derive.
  - The first `m` on an unpaired recipe (`showMode`, `:268-271`) runs `pairUp`, and so do `M` and `o`
    (`:310`, `:318`). That is several whole derives plus joint fixes, then a whole derive, all in the
    reducer.
  - Interpreted, `pairUp` cost about 9 whole derives on Dark 2026's fitted recipe (450 ms against 51 ms
    per derive; script `/tmp/rev-rv-th-pair/Pair.lean`). TH18 measures a compiled whole derive at about
    2 ms, so the first Mode switch is likely around 20 ms on the main thread.
  - None of these keys is in `ThBudget.timing` or the other timing harnesses.
- **How I know**: read, plus an interpreted ratio. The compiled cost is suspect until measured.
- **Direction**: correct the docstring and the decision. Add `m` on an unpaired recipe, and `C`, to
  `ThBudget.timing`. If it is over budget, run `pairUp` in the recipe job.

### AB8 (P3, TH4 default #4 and TH9): Preferences: Save Theme outside the designer tab never writes the designer's recipe

- **Where**: `ThemeFile.save` / `keptRecipe` (`Ideil/Project/ThemeFile.lean:248-257`) writes the file's
  old recipe when the slot lines are unchanged, else none, even while a designer tab holds the recipe of
  the theme in use (`recipeFor` matches).
- **What is recorded**: the rule itself ("Save Theme writes no recipe"). It was set before TH9.
- **Scenario (read)**: the user turns Follow macOS on in the designer, and the appearance matches the
  shown mode, so no style changes. They then save from an editor tab. The save reports success but
  writes the file's old recipe, without `#@ follow = on` / `#@ pair = on`, so the next launch does not
  follow. After any colour edit, the seeds, pins, links and the other mode are dropped as well.
- **Direction**: when a designer tab holds the recipe for the theme being saved, write that recipe.

### AB9 (P3, TH5/TH5b/TH8/TH14): Lean quality and style

- **`while` loops in new pure code**, against `docs/STYLE.md` "Pure code": `ThemeImport.specificity?`
  (`ThemeImport.lean:424`, also with `stack[i]!`), `ThemeRecipe.dependsOn` (`ThemeRecipe.lean:542`),
  `ThemeEditor.closure` (`ThemeEditor/Edit.lean:59`) and `Paint.allocateCodes` (`Paint/Probe.lean:174`).
  All are bounded, so this is not a correctness issue.
- **Ticket hot-spot markers in code comments** (`-- TH8 begin` / `end`): `Ideil/UI/App/Jobs.lean:494,508`,
  `Ideil/UI/AppMsg.lean:213,220`, `Ideil/UI/State/Cmd.lean:234`, and 64 in `LeanTests/Gui.lean`
  (`TH5` to `TH18`, `TX6`, `FX-TX`). Both STYLE.md and AGENT-RULES say these markers are deleted.
- **Direction**: `for` loops with fuel; replace the markers with plain section comments.

## Claims of the status files

### Confirmed by running (built copy `9dc814c1`, scratch home, timing checks off)

- `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1 ideil-gui-test`: 229 passed, 0 failed (TH12's "IDEIL_TH_ONLY (no
  timing) 229/0").
- `IDEIL_TH18_ONLY=1`: 30 / 0 (`ThHeader`, 30 checks).
- `IDEIL_TH9_ONLY=1`: 84 / 0.
- `IDEIL_TH7_ONLY=1`: 31 / 0 (32 with its timing check).
- TH7: "IDEiL Dark and IDEiL Light have no contrast failure in any front end" is a real check: it opens
  the designer on each preset in each front end and reads the Check list. It passed. The VS Code
  presets' counts were printed and left unchanged.
- TH16: a colour answer, whole or followed by typed text, is consumed and stored, and the typed text
  kept. Refuted for OSC strings longer than 65 bytes (AB1).
- `ThemeSpec.designRecipe` fits every built-in VS Code preset at the Normal contrast level, so the
  Contrast control does not open on High.

### Confirmed by reading

- **Colour core**: `solveL` and its theorems (`solveL_ok_meets`, `solveL_ok_colour`,
  `solveL_unreachable`) are stated about the function the product calls. Derive and Fix call `solveL`
  directly; there is no second solver.
- **Gamut mapping**: follows CSS Color 4, with a bounded loop.
- **The `#@` reader**: rejects lines over 512 characters, control/bidi/invisible characters, and lines
  past 4096. Names are cleaned on read and write (`cleanName`, proved). There is no recipe without
  `#@ recipe 1`. The slot lines win (`reconcile`).
- **Import limits**: 2 MiB per file, include chain of 4 files, no absolute, `~` or `..` paths, no links
  in the include path, nesting 64, numbers of at most 32 characters. Names cleaned. Data only (the trust
  policy row agrees).
- **Export refusal rules**: as documented.
- **Stale job answers** are dropped by key (`recipeMsg`, `ownerMsg`, `pairsMsg`, `reachMsg`,
  `depthMsg`). Edits queued before the recipe are applied in order, and dropped when the theme changes.
  The failures memo is keyed by theme, pairs, scores, front end, terminal colours and contrast level.
  The Check report's Fix memo is keyed by what each preview depends on.
- **TH9 appearance reader** (`c/ideil_gui_appear.c`): releases its CF object, 25 lines, plain C, read
  at most twice a second, and only while following.
- **Test tooling**: the test executables switch the theme file off (`LeanTests/Support/Check.lean:103`).
  The disk checks use temporary folders. `test_th16.py` drives the real binary in a pseudo-terminal
  only.

### Not confirmed

- Every timing figure in the status files (TH5, TH5b, TH6, TH7, TH9, TH14, TH15, TH16, TH18 budgets
  table): not re-measured. There was no timing lock, and the machine was shared.
- Not run:
  - the full stub suite counts;
  - the pty scenarios (TH5b restart, TH7 depth 16, TH8, TH9, TH18, 72, 86, 129) and `test_th16.py`;
  - the fuzz targets (`settings-recipe`, `settings-theme-file`, `theme-import`, `color-reply`,
    `input-answers`);
  - the hidden GUI flows and the goldens;
  - TH14's full matrix (`IDEIL_TH_FULL`);
  - `proofs-check` (the proofs were read, not built).

## What I did not cover

- **TH6 / TH15 pixel chrome and compositor** (`PxThemeEd`, `PxPicker`, `PxThemeSample`, `Draw/Embed`,
  `Draw/Frame`, `PxFrame`): read only their headers.
- **TH12's individual new drawings** in `View/Editor`, `PxSide`, `PxMenu`, `Scrollbar`, `Terminal`: read
  only the decision table and `ThDraw`'s check list.
- **TH13 scene modules** and **TH2's slot table**.
- **TH14 decode internals** beyond the shape gate and the code allocation.
- **TH18's header squeeze and Filter code** (`ThemeEditor/Header.lean`).
- **`ThemeRules`'s 188-row rule table** and the generator `scripts/gen-theme-vscode.py`.
- **The VS Code TextMate matching semantics** of `tokenOf`, against VS Code's own code.
- **How long an import of a theme with very many token rules takes**: bounded by the 2 MiB cap and run
  in a job; not measured.

## Side effects of this review

One of my scratch evaluations (`/tmp/rev-rv-th-race/Race.lean`) called C primitives the interpreter
cannot run, and `lean` aborted. That left:

- a 279 KB dump at `~/Library/Application Support/Code/Crashpad/completed/862c0518-0f7d-4c97-a432-edbd12fe4e84.dmp`;
- `~/Library/Logs/DiagnosticReports/lean-2026-11-14-034536.ips`.

Both date from 03:45. I did not touch them because they are in the editor's and the system's folders.
No process of mine is left running.
