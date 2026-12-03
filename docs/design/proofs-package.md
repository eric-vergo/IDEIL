# The proofs package: theorems about IDEiL's own code

IDEiL carries theorems about its own definitions: properties of the functions the app calls, stated and proved
in Lean about those definitions as IDEiL's source defines them. They live in a separate Lake package,
`proofs/`, which requires IDEiL by path and which IDEiL never imports, so the app is built without them. A gate
builds them, has the second checker judge an export of every constant they declare, checks every declaration's axioms against Lean's three standard
axioms, scans the sources for what the package's rule bans, and generates the manual's chapter "Proved
Properties" from the same modules, so the chapter and the gate cannot disagree about which theorems exist.

The parts:

- `proofs/lakefile.lean`: the package (`require ideil from ".."`), the library `IdeilProofs` (every module under
  `proofs/IdeilProofs/`, found by a glob), the checker executable `ideil-proofs-check` and the planted-fault
  library `ProofsPlanted` (`tests/fixtures/proofs/`).
- `proofs/IdeilProofs/`: the theorems, one module per IDEiL module they are about, at the same path
  (`proofs/IdeilProofs/Core/Undo.lean` is about `Ideil.Core.Undo`; `Gui/` for the GUI shell's `IdeilGui`
  modules), and `proofs/IdeilProofs/Support.lean`, the lemmas several modules share.
- `proofs/ProofsCheck.lean`: the axiom, docstring and source check, and the generator of the chapter and of
  its index.
- `scripts/proofs-check.sh`: the gate, the `proofs` stage of `scripts/qa.sh`.
- `manual/Manual/ProvedProperties.lean` (generated): the chapter; `manual/proved.tsv` (generated): the index
  from which `scripts/api-coverage.sh` adds a line to each API page naming the theorems about its module.
- `docs/STYLE.md`, "Pure code" and "Proofs (`proofs/`)": the rules for writing code that can be proved about and
  for writing the theorems.

## The problem

A theorem about an IDEiL function is worth something to a reader only if:

1. it is about the function the app runs, not a copy, a simplified model of it, or a function the app does not
   call;
2. the kernel has checked its proof, and the proof rests on nothing beyond Lean's three standard axioms:
   no `sorry`, no axiom of the package, no `native_decide` (which trusts compiled code), no option that skips
   the kernel or hides a `sorry`;
3. it says, in a docstring a reader can follow, what it proves and where the property stops;
4. the list a reader sees is exactly the list the gate checked.

## The design

### What the theorems are about

The package imports IDEiL's modules unchanged and states properties of their definitions. The groups cover the
text buffer and its undo history, line diffs and text helpers, indentation, the GUI's packed key and mouse
words, the terminal's character filter and colour queries, layout (rectangles, cells, split views, scrolling,
the wheel), the theme recipe, rules and slots, trust and web policy, and the project layer's security-relevant
functions (the file-tree walk, the site server's path handling, recovery, IDEiL's own source links, blueprint
anchors, git argument guards, ignore rules, theme files, workspaces), the colour contrast solver, the
bidirectional and invisible characters, the recovery copy reader, the Library page's actions and the page-script
string escaper. The chapter's opening states the count
and the groups; the generated chapter is the list.

Which definitions a theorem may be about is constrained in four ways:

- **What the product calls.** A theorem states a property of the definition the app's code path calls. Where
  the app called one function and the tests another, the product is changed so that both call the same pure
  function (for example, `Recovery.dir` makes its choice through `Recovery.dirFrom`, which the unit tests check,
  and `dir_some` in `proofs/IdeilProofs/Project/Recovery.lean` states the property of `dir` itself).
- **No compiled replacement.** No theorem's statement may reach, through IDEiL's definitions, a definition that
  compiled code replaces (`implemented_by`, `extern`, `csimp`): the theorem would be about a value the app never
  computes. The checker refuses such a theorem. One `implemented_by` is not such a replacement: the
  constructor index `T.ctorIdx` Lean generates for every inductive type with more than one constructor, which
  Lean 4.36 compiles as `T.ctorIdx._impl`, an unsafe definition reading the tag of the value's object
  (`getObjTagNat`). That is the compiler's own representation of constructors, trusted as its compilation of
  `T.casesOn` is, and every derived `DecidableEq` or `BEq` of an enumeration reaches it; the check recognises it
  by its name, its unsafety and that tag primitive (`compilerCtorIdx` in `proofs/ProofsCheck.lean`, the
  planted case `ProofsPlanted.CtorIdx`). Refusing it was set aside: it would refuse every theorem about a
  value of an enumeration.
- **Code in C** is stated as a Lean model of the C expression over the same bits (the packed mouse and key
  words of `c/ideil_native_queue.c` and `c/ideil_gui_words.c`, in
  `proofs/IdeilProofs/Gui/Mouse.lean` and `proofs/IdeilProofs/Gui/Keys.lean`), and the theorem proves that the
  product's Lean decoder gives every field back. That the C computes what the model states is read off the
  source, not proved; the docstrings say so.
- **Code in `IO`** is stated in one of two ways. Short `IO` definitions without loops are stated directly, for
  whatever their system calls return: the action is run from a world (`IdeilProofs.Support.runIO`, with lemmas
  for bind, `pure`, `tryCatch` and map) and the statement says what must have happened for a given result
  (`Tree.walkEntry_descend` in `proofs/IdeilProofs/Project/Tree.lean`, `Recovery.dir_some`). Code whose effects
  are passed in as a record of functions is stated over a model of them: `respond_reads_inside` in
  `proofs/IdeilProofs/Project/Serve.lean` runs the site server's `respond` over `traceFS`, a file system whose
  link resolution, kinds and contents are arbitrary functions and whose reads are logged, and proves that every
  logged read is inside one of the roots the site serves. The system calls are trusted, not modelled.

A private product definition is reached through an equation proved by `rfl` that states what the public
definition computes (`moveUp_eq` and `moveDown_eq` in `proofs/IdeilProofs/Core/Buffer.lean` unfold
`Buffer.moveUp` and `Buffer.moveDown` past the private `setLineKeepGoal`), not by making it public. Where a
public definition cuts a line with `Text.splitAtCol`, its equation (`insertInline_def`, `insertNewline_def`,
`backspace_def`, `delete_def`, `deleteRange_def`) is proved from `IdeilProofs.Core.Text.splitAtCol_eq`.
IDEiL's own modules hold no `theorem` declaration; a proof a product definition needs is written inside that
definition.

**Non-vacuity.** Most main statements have beside them a proved `example` (`decide`, `simp`, `rfl`) or, where
the kernel cannot reduce the definition, a `#guard` that evaluates it, showing that the hypotheses can be met
and that the statement does not hold only because a definition is constant. The statements about `IO`
definitions in `Project/Tree.lean` and `Project/OwnSource.lean`, and `UI/Library.lean`, have none.

### What a theorem is "about"

A theorem is *about* the IDEiL modules of the definitions its statement mentions. Types, constructors and
structure projections count only when the statement mentions no definition; otherwise every theorem about the
undo history would be listed on the buffer's page because its statement mentions `Buffer × Pos`. That set gives
the chapter's *About* links and the rows of `manual/proved.tsv`.

### The gate

`bash scripts/proofs-check.sh` runs, with the pinned toolchain's `lake` and `leanexport` by full path (from
`scripts/env.sh`; it fails when that toolchain is missing and never calls elan's proxies, so nothing is
downloaded):

1. **Build** the library and the checker with warnings as errors (`lake build --wfail`), then the modules of
   the shipped GUI (`lake build +IdeilGui.ProductMain`), which step 4 reads.
2. **Second check**: every constant the package declares (the names come from `ideil-proofs-check
   --names`) is exported with the toolchain's `leanexport` (`LEAN_SYSROOT` set) and the export is judged by
   `ideil-engine --check-export EXPORT NAMES`, which applies the rule of `Ideil.Kernel.Verify.judge`: con-leche
   must accept every named constant. The IDEiL modules the package imports are taken as checked (they were
   compiled by the same toolchain).
3. **Self-test** (not with `--update`): build `ProofsPlanted`, require the second check to accept
   `ProofsPlanted.Clean` and to reject `ProofsPlanted.SkipKernel` (a declaration Lean's kernel never checked),
   and run `ideil-proofs-check --selftest`, which must refuse each planted fault of
   `tests/fixtures/proofs/ProofsPlanted/` with the expected reason (a `sorry`, a `sorry` hidden by
   `warn.sorry`, an axiom, `native_decide` in a theorem and in an `example`, `bv_decide`, a missing docstring,
   a missing module title, a theorem reaching a definition with a compiled replacement) and must pass
   `Generated` (lemmas Lean generates under reserved names) and `PropInstance` (an instance of a `Prop` class)
   and refuse `EqName` (an undocumented theorem named like an internal form), listing exactly the expected
   theorems of all three; it must also refuse an operation of the caches' state without a theorem
   (`OpWithoutTheorem`), one typed through an alias (`OpThroughAlias`), a theorem of the right name about
   something else (`TheoremOffTopic`), a guarded type with a public constructor (`PublicCtor`) and an
   exemption without a reason.
4. **Check** (`ideil-proofs-check --out DIR`):
   - every declaration of the modules, auxiliary ones included, has its axioms collected as `#print axioms`
     does (`Lean.collectAxioms`) and compared with `allowedAxioms` (`propext`, `Classical.choice`,
     `Quot.sound`); `sorryAx` is refused even if it were put on the list (`axiomAllowed`);
   - every source file is scanned (`scanSource`, comments, docstrings, strings and character and name literals
     skipped, interpolation holes scanned) for what the rule bans (`refusal?`): `sorry`, `native_decide` and
     `decide +native`, `bv_decide`, `ofReduceBool` and `trustCompiler`, `warn.sorry`, any `debug.` option,
     `addDecl` and its relatives, `run_cmd`, `run_elab`, `run_meta` and `#eval`. The scan is what sees an
     `example`, which is elaborated and then dropped, so its axioms never reach the built environment. IDEiL's
     own modules are scanned for `theorem` declarations (`productRefusal?`);
   - no theorem reaches a definition with a compiled replacement;
   - every operation of a guarded type has its theorem (`guarded`, `coverFaults`). The guarded type is the
     state of the texture caches, `IdeilGui.CacheState.State`, whose operations each keep the view or make a
     larger generation. The checker imports the shipped GUI's root (`IdeilGui.ProductMain`, no initializer
     run) with the theorems, and takes every definition or opaque constant of the modules it imports (the
     theorems' own left out) whose type, after its arguments, mentions the state (`State`, `State × α`,
     `IO.Ref State`, an instance on it), also through a type alias (`abbrev Op := State → State`). Each must be
     the subject of the theorem named for it (`State.glyphs` ↦ `IdeilProofs.Gui.Caches.glyphs_view`), whose
     statement mentions it and `State.view`, or be exempt with its reason (the starting values: the
     `Inhabited` and `EmptyCollection` instances; the derived `SizeOf` instance; a blank reason fails). The
     constructor of the state must be private, and so must each reference that holds one (`IdeilGui.Caches.state`). Left out
     are only names a macro made (an `initialize`'s action), private declarations Lean generates (the
     flat form of the private constructor) and the eliminators Lean generates (`casesOn`, `noConfusion`). An
     exemption or a reference that names nothing fails as stale;
   - every theorem written in the source has a docstring and every module a module docstring opening with a
     `# Title`. Which declarations are such theorems is decided by kind and origin (`isPublicTheorem`: a theorem
     with declaration ranges of its own, which the elaborator records only for a declaration written in the
     source; not private, not an instance, not a projection of a `Prop` field), with Lean's exact internal forms
     (`eq_1`, `proof_2`) and reserved names (`f.induct`, `g.congr_simp`) as a second filter; their axioms are
     still checked.
5. **Compare** the generated `ProvedProperties.lean` and `proved.tsv` with the committed ones; a difference
   fails the gate. `--update` writes them instead.

`IdeilProofs.Support` sits inside the library's glob, so it is exported, axiom-checked and scanned like every
module; it is not listed in the chapter. A library outside the glob would escape the second check and the scan, and a
theorem there could carry an unchecked declaration into a listed one.

### The chapter

`ideil-proofs-check` writes the chapter's Verso source: one section per module (its title, its source location,
the rest of its module docstring), then per theorem its source location, Verso's `{docstring}` block (the
statement as the API reference shows declarations, with hovers and links, and the docstring rendered as
Markdown) and *About* links to the API pages of the modules it is about. The manual requires `proofs/` by path
for that block. A hash of the statements and docstrings shown is written into the chapter's header, so a
docstring edit changes a file under `manual/` and with it the docs build's fingerprint, which hashes
`manual/**/*.lean` and not `proofs/`.

The proofs package also ships in the app's `Contents/Resources/src` (its Lean files, lakefile, toolchain and
manifest; `scripts/identity.sh`), so the chapter's source links resolve in the app.

### Pins

`proofs/` (like `manual/`) has its own `lean-toolchain` and `lake-manifest.json`, because Lake and the manual's
build read each package's own files. `scripts/toolchain-suites-check.py` (rule H) requires them to name the
root's toolchain and the git packages they share with the root's manifest to be at its revisions.

## Alternatives considered

- **A root module `IdeilProofs.lean` importing every file**, with a check that none is missing. Every new group
  would edit the root, and two at once conflict. Rejected for the glob and a checker that walks the directory
  as Lake does.
- **`#print axioms` lines in a Lean file**, compared with expected output by a script. Every theorem is listed
  twice, and a missed line is a theorem unchecked. Rejected for a Lean program over the built environment that
  covers every declaration with nothing to list, and that also writes the chapter.
- **Statements pretty-printed into the chapter as text.** No hovers or links, and a second rendering of
  signatures beside the API reference's. Rejected for Verso's `{docstring}` block.
- **A replay by the toolchain's `leanchecker`.** It re-runs Lean's own kernel, so a flaw shared with the
  kernel passes both. Rejected for an export judged by the project's one second checker, which is the rule the
  editor applies and which rejects the planted declaration and accepts the real modules.
- **The axiom check alone** is blind to `example`s and to `bv_decide`; **a linter every file imports** depends on
  an import convention a file can leave out or switch off. Rejected for the source scan beside the axiom check
  and the second check.
- **Checking theorems where they are, in product modules.** It needs the whole product imported into the
  checker. Rejected: theorems live in `proofs/` and the scan refuses one in `Ideil/` or `IdeilGui/`.
- **Restating `IO` code over a capability record** to prove it. It changes product code for a proof. Taken only
  where the product already passes its effects in (`Serve.FS`); elsewhere the statement is about the `IO`
  definition itself.
- **`decide` over every packed key and mouse word.** The key word has 2¹⁶ codes times 16 modifier sets and the
  kernel does not finish. **`bv_decide`** is refused by the package's rule (below). Rejected for proofs by hand:
  the word as a number with disjoint bit fields, masks as `%`, shifts as `/`, one-bit masks through
  `Nat.testBit`, and `omega`.
- **Operations kept on a hand-made list**, in the module docstring of `IdeilProofs.Gui.Caches` or a table
  of the checker. A new operation that nobody adds to the list passes. Rejected for the walk over the built
  environment of the shipped GUI. **A `run_cmd` in the proofs module** that does the same walk is refused
  by the source scan (no metaprogram runs in a proofs file), and **the reach gate**
  (`LeanTests/Reach/Theorems.lean`) has the product's environment but not the theorems' statements, only the
  names in `manual/proved-subjects.tsv`; the checker has both and a self-test with planted modules.
- **Allowing `bv_decide`.** On Lean 4.35 its SAT certificate is checked by reflection and its proofs use the
  standard axioms, but the rule asks for proofs by hand or by `decide`; widening it is a design decision, as
  widening the allow-list is.

## What is tested and what is proved

- The gate's self-test: the planted faults of `tests/fixtures/proofs/ProofsPlanted/` (`Sorry.lean`,
  `QuietSorry.lean`, `Axiom.lean`, `NativeDecide.lean`, `NativeExample.lean`, `BvDecide.lean`,
  `Undocumented.lean`, `Untitled.lean`, `Replaced.lean`, `EqName.lean`, `OpWithoutTheorem.lean`,
  `OpThroughAlias.lean`, `TheoremOffTopic.lean`, `PublicCtor.lean`, and `SkipKernel.lean` for the second check)
  must each be refused with the expected reason; `Clean.lean`, `Generated.lean` and `PropInstance.lean` must pass,
  and `Generated.lean`, `EqName.lean` and `PropInstance.lean` must list exactly the expected theorems.
- What each theorem is about against what the app runs: `scripts/proofs-check.sh` writes each theorem's IDEiL
  definitions (`manual/proved-subjects.tsv`), and `lake exe ideil-reach check` (`LeanTests/Reach/Theorems.lean`)
  imports each shipped program's root and requires every theorem to mention a definition that program can run,
  any other IDEiL definition it mentions being one written to state the property (`specificationDefs`), unless
  the theorem is named with why in `theoremsNotRun` (`LeanTests/Reach/Allow.lean`: the plain buffer's newline,
  which only the tests run, and two split-view operations); stale entries fail, and its self-test plants each
  case.
- `scripts/toolchain-suites-check.py`: the nested pins (rule H), with its own planted cases.
- `LeanTests/EditDiff.lean`: the differential editor test that drives the editor through the compiled string
  operations and compares every step with a list-of-characters model, the check on the path the theorems cannot
  reach (below).
- The theorems themselves, by file: `manual/Manual/ProvedProperties.lean` lists them with their statements;
  `docs/SECURITY.md` names, per security row, the theorems that state part of it.

## Known limits

1. **A theorem is about the logical value of a definition.** The app runs it compiled, and core Lean's library
   is partly replaced in compiled code by native implementations (strings, arrays), which are trusted here.
   That the two agree is Lean's promise, not a theorem of this package; `LeanTests/EditDiff.lean` tests the
   editor's path through them.
2. **C code is a model read off the source.** The theorems about the packed words prove the decoder against the
   model, not the C.
3. **`IO` statements trust the system calls.** They hold for whatever the calls return; a disk that changes
   between a check and a read (a link swapped in) is not modelled, and the docstrings say so.
4. **The second check takes the imported IDEiL modules as checked.** They are compiled by the same toolchain
   and their constants are not exported by the gate.
5. **Not everything is provable as written.** Code with `while` loops or `partial` definitions is opaque or
   costly to proofs (`Ideil.Core.Url.percentDecode` is a `while` loop; `IO` code that loops over directory
   listings or a path's ancestors is not stated). `docs/STYLE.md` "Pure code" asks new code to avoid them; old
   code is changed when a proof needs it.
6. **A theorem's docstring says where the property stops**, and some stop early: the split views' path
   independence is proved only for a proportional split view with every proportion saved and one not 0
   (`layout_layout_proportional`), and sash drags and the rule that a window resize changes only the High view
   are tested by property tests (`LeanTests/SplitView.lean`), not proved; the
   colour module's gamut mapping, a statement about `Float` comparisons, is not proved.
7. **`private` is the boundary of the guarded types.** The check holds the constructor of the caches' state and
   the reference that holds the caches to being private, and every declaration of the shipped GUI that makes a
   state to its theorem. A metaprogram that names a private declaration, and `unsafe` code, can still reach
   it; no product module does either, and the check does not look for them. **The writes of the reference
   inside its own module are not checked.** `IdeilGui.Caches` writes `Caches.state` only with the operations
   (`touchDrawn` folds `State.touch` in a lambda, a composition of operations that each have their theorem),
   but a write there of a starting value or of an older state, or a public function there that writes a state
   it is given, would pass the check; that module is read in review. **What a theorem states is not checked**
   beyond its name and the two constants it must mention: a statement that holds for any operation (the view
   after the operation equal to itself) would pass, so each new `_view` theorem is read in review.
