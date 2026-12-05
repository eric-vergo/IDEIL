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
- **No compiled replacement.** No theorem's statement may reach, through the definitions of any module the
  toolchain does not ship (IDEiL's and those of the packages it requires), a definition that compiled code
  replaces (`implemented_by`, `extern`, `csimp`): the theorem would be about a value the app never computes. The
  checker refuses such a theorem. Lean refuses `implemented_by` and `extern` on a declaration of another module,
  but a `csimp` lemma can replace any function, a core one included, in the compiled code of every module that
  imports it. So no module outside the toolchain, in the imports of the theorems or of any program root
  (`programRoots`: the terminal editor, the engine and the GUI, each in its product and its test build), may add
  a `csimp` rewrite (read from the extension's entries of each module, global and scoped), declare anything of
  the form of a `csimp` lemma (`@f = @g`, both constants: a local attribute leaves no entry, so the form is what
  can be read), or `@[export]` a declaration (a symbol of its own choosing could stand for a function of the
  toolchain at link time) (`compiledFaults`, the planted case `ProofsPlanted.CompiledRewrite`, in both the
  theorem and the definition form). The compiled code a theorem's subject runs is then the toolchain's
  compilation of the definitions the theorem reaches, with the toolchain's own replacements. One `implemented_by` is not such a replacement: the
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

1. **Build** the library and the checker with warnings as errors (`lake build --wfail`), then the roots of
   every program (`+IdeilGui.ProductMain +IdeilGui.Main +ProductMain +Main +EngineProductMain
   +EngineTestMain`), which step 4 reads.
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
   a missing module title, a theorem reaching a definition with a compiled replacement, and compiled code
   replaced outside the toolchain: a `csimp` theorem, a `csimp` definition with a local attribute, a `csimp`
   attribute on a lemma of the toolchain and an `export`, `CompiledRewrite`) and must pass
   `Generated` (lemmas Lean generates under reserved names) and `PropInstance` (an instance of a `Prop` class)
   and refuse `EqName` (an undocumented theorem named like an internal form), listing exactly the expected
   theorems of all three. For the guarded state it uses a state of its own in the caches' form (`Cell`, with
   its operations as data, its interpreters and their theorems, and `CellRef`, a reference written in the three
   allowed forms, also inside an `if`, a loop and a hook's initializer): it must pass both, and refuse a set, a
   swap, writes with any function other than `run op` or `runGet op` (an operation called directly, `run`
   expanded into a lambda, a local function named `run`), a read that is not bound and a read whose state
   escapes, the reference passed to a function and named in a declaration's type (`RefForms`); a namesake
   private to another module beside a reference that is read whole into a second reference and set back
   (`RefSaved`, `RefNamesake`); a public reference of an unfolded type (`RefDeclared`); a constant with the
   reference's exact private name declared in another module by a metaprogram (`RefMoved`); a read through an
   `unsafe` `Bind` that keeps what it binds, and a cast back to a state (`RefLeak`); an initializer that hands
   the fresh reference out through a hook and a call (`RefInit`) or starts from another value
   (`RefInitStart`); the reference, an operation of the state, the private constructor and the starting value
   named outside their modules, through a metaprogram that names private constants, the starting value named
   in a `Prop`-valued instance and in a theorem's proof, and a state whose compiled code is a cast of `()`
   (`RefElsewhere`); declarations that can hold a state outside its module: a function that gives a
   reference, an array of references, an optional state, a structure field, a class instance and an alias
   (`Holders`); uses that a macro, an `unsafe` definition that is the compiled code of a harmless one, and a
   hook's initializer write (`RefMeta`); a state that holds its predecessor, written back by a `match`
   (`RecState`); operations whose fields hold a state, a function into one, a state behind an alias or inside
   a wrapper, and one that gives a state as its value (`OpFields`); and a public constructor, a starting value
   and an interpreter with compiled code of their own, a function returning a state that is not listed, a
   listed one that does not exist, an interpreter of an unfolded type, a theorem about one operation only and
   a missing theorem (`OwnerForms`). It also checks the C scan on two inline sources and the test-module rule
   on a planted import.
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
   - no theorem reaches a definition with a compiled replacement, through the definitions of any module the
     toolchain does not ship (`toolchainModules`: the modules whose `.olean` the search path finds under the
     toolchain's `lib/lean`);
   - no module the toolchain does not ship, in the theorems' imports or in the imports of any program root
     (`programRoots`), adds a `csimp` rewrite, declares anything of the form of a `csimp` lemma or exports a
     symbol (`compiledFaults`); no program root imports a test module (`LeanTests`, `testModuleFaults`);
   - the state of the texture caches is guarded by construction (`guarded`, `guardFaults`). Every change of it
     is a value of one of two closed types of operations, `IdeilGui.CacheState.Op` (the operations that give no
     value) and `IdeilGui.CacheState.OpGet α` (those that give a value of type `α`), carried out by the
     interpreters `run : Op → State → State` and `runGet : OpGet α → State → α × State`, which are defined
     in the module that owns the state's private constructor. The checker imports each of the GUI's two roots
     (`guiRoots`: `IdeilGui.ProductMain`, which `IDEiL.app` ships, and `IdeilGui.Main`, the test build the
     goldens and the GUI suites run; no initializer run) with the theorems, applies the same rules to both
     with no exemption, and decides them exactly, on the elaborated declarations, with nothing reduced. The
     walked code is every module of the root's imports that the toolchain does not ship, other than the
     theorems' own:
     1. the state's constructor is private. The reference is exactly the private name of
        `IdeilGui.Caches.state` in the module `IdeilGui.Caches` (`Lean.mkPrivateNameCore`), declared in that
        module, of type exactly `IO.Ref State`, and no other constant of the environment has
        `IdeilGui.Caches.state` as its user name: a namesake private to another module, which could sort
        first in a search by user name, is refused, and so is that exact private name declared elsewhere;
     2. the reference's initializer is exactly `IO.mkRef {}` as it elaborates (`IO.mkRef` of the
        `EmptyCollection` instance, lifted by the standard instances): a `do` block, a hook, a call that could
        keep the fresh reference, or another starting value is refused;
     3. every declaration of the walked code whose value or type names the reference (unsafe, partial and
        private ones, the target of an `implemented_by`, the initializer of another reference, what a macro, a
        metaprogram or a name past the privacy made) is in the reference's module, names it only in its
        value, and uses it only in one of three forms: `ST.Ref.modify state (run op)`,
        `ST.Ref.modifyGet state (runGet op)`, or `bind (ST.Ref.get state) (fun s => b)` where `s` occurs in
        `b` only as the one argument of the projections `State.view`, `State.atlas` and `State.masks`, so a
        read gives out only what they project. In each form the world, the monad, the instances and the
        state's type are exactly those of `IO` as `do` elaborates them (`refArgs`: `IO.RealWorld`, `IO`, the
        lift of `ST IO.RealWorld` through `BaseIO` by the standard instances, `State`; `bindArgs`: `IO`,
        `Monad.toBind IO (instMonadEIO IO.Error)`, `State`), so an instance of the code's own (a `Bind` that
        keeps what it binds) cannot come between. `op` is any term: the operation is data, and the theorem
        holds for every one;
     4. no declaration of the walked code outside the state's module, of any kind (theorems and `Prop`-valued
        instances included), names a declaration of that module that mentions the state, directly or through
        another one (the least set closed under mention: the constructor, the operations of `State`, an
        alias, a family, an instance), except the type, `run`, `runGet` and the three projections; the
        starting value only in the reference's initializer. The one exception is the proof Lean generates that
        the reference's type is inhabited (`state._proof_1`, of type exactly `Nonempty (ST.Ref IO.RealWorld
        State)`), which compiled code erases. The declarations of that module whose type mentions the state
        after its leading binders are exactly the list `returners`, so a new one needs a deliberate edit;
     5. the operations are plain data: `Op` is a `Type` and `OpGet` a `Type → Type`, without parameters, and
        the type of every field of every constructor, and the value type every `OpGet` constructor gives, is
        built from a short list of data types (`Nat`, `Bool`, `String`, `ByteArray`, the fixed-width numbers,
        `Float32`, applied by `Array`, `List`, `Option`, `Prod`) and inductive types of IDEiL's own code
        without parameters whose fields are again such data. The state itself, a function type, a variable,
        a sort, an alias, an opaque type or another library's type is refused, so no operation can carry a
        state or a function into one back into the caches; `run` and `runGet` have exactly the types above;
     6. the theorems `IdeilProofs.Gui.Caches.run_view` and `runGet_view` exist and their statements are exactly
        `∀ op s, (run op s).view = s.view ∨ s.view.gen < (run op s).view.gen` and the same of
        `(runGet op s).2`, compared with an expression the checker builds;
     7. compiled code replaces nothing that `run`, `runGet` or the starting value reach outside the
        toolchain, nor `ST.Ref.get`, `modify` or `modifyGet`;
     8. outside the state's module, no declaration of the walked code has a type that names the state or a
        type that holds one, and no such type is defined there (`holdingTypes`: the least set with the state
        and every alias, structure, class or family outside its module whose type, value or constructors name
        a member), except the reference, its initializer and the proof that its type is inhabited. A second
        reference, a function that gives a reference or a state, an array or an option of them, a structure
        field, a class instance and a `Prop`-valued instance such as `Nonempty State` are each refused,
        whatever their kind;
     9. no declaration of the walked code applies `unsafeCast` or the compiler's `lcCast` or `lcUnreachable`
        with a type argument that names the state or a type that holds one: no state is forged from another
        value, and none is cast into another type.

     The C sources under `c/` are scanned for the reference's compiled symbol (its user name mangled, which
     every form of the symbol contains: `lp_ideil___private_IdeilGui_Caches_0__IdeilGui_Caches_state`).
     Together these give the property by construction: the reference starts as the empty state and every
     change of it is one application of `run op` or `runGet op` to the state it holds, so each change keeps
     the view or makes a larger generation, whatever the operation;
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
- **A check that follows each write of the caches' reference to the operations**, by reduction: a theorem for
  each operation of the state, every declaration whose result type can hold a state found by reducing its
  type as the kernel would, and each function given to `modify` followed through projections, `match`es, `if`s
  and folds back to the state it gets. Not taken: whether a type can hold a state is not decidable by its
  syntax (an alias, a definition's value, an instance's type field, a dependent type), so the check needed a
  search with bounds and an answer for what it could not decide, and its rules left escapes that are hard
  to rule out (an initializer that hands the fresh reference out, a state taken from under its own
  constructor and written back, a type beyond the search's reach). The closed types of operations make every rule
  syntactic: the reference is used in three exact forms, the operations are plain data read from their
  constructors' types, and one theorem per interpreter covers every operation and every state, so nothing
  about other values of the state needs to be decided.
- **A theorem per operation, with the operations found in the built environment**, without an interpreter.
  The writers then pass functions made of the operations to `modify`, and holding a write to "made of the
  operations" is the reduction-based check above. Not taken for the same reason; the per-operation lemmas
  remain as the cases of the two theorems.
- **The operations as one indexed type**, `OpGet Unit` for the operations that give no value. It would leave
  one interpreter and one theorem, but every write that gives no value would go through `modifyGet` and
  discard a `Unit`. Two types keep `state.modify (run op)` for those writes; the check holds both.
- **A `run_cmd` in the proofs module** that does the check's walk is refused by the source scan (no
  metaprogram runs in a proofs file), and **the reach gate** (`LeanTests/Reach/Theorems.lean`) has the
  product's environment but not the theorems' statements, only the names in `manual/proved-subjects.tsv`;
  the checker has both and a self-test with planted modules.
- **The reference found by its user name**, the first constant with that name taken. Any module can declare
  a private constant with the same user name (its private prefix names its own module), and the one that sorts
  first was checked while the real reference went unchecked. Rejected for the exact private name in the fixed
  module and a fault for every other constant with that user name.
- **A list of the reference types to refuse** (`IO.Ref State`, `ST.Ref _ State`) beside the reference. A state
  can be kept in many other shapes (an option, an array, a structure field, a class instance, a function, an
  alias). Rejected for rule 8: outside the state's module no type may name the state or a type that holds one,
  read syntactically, so the set of refused shapes needs no list.
- **Skipping theorems and `Prop`-valued instances in rule 4**, since a proof is erased from compiled code. A
  `Nonempty State` instance then fed `Classical.ofNonempty` in a definition whose compiled code was a cast, and
  the reference started from it. Rejected: every declaration counts, whatever its kind, and the generated proof
  that the reference's type is inhabited is named exactly.
- **Use forms that leave their instance arguments free.** `@Bind.bind IO b …` with an `unsafe` `b` that stores
  what it binds kept a whole state from a read in the allowed form. Rejected for forms whose monad, instances
  and state type are compared with the expressions of `IO` the checker builds, as the initializer is.
- **Refusing only the `csimp` lemmas that a theorem reaches**, as `implemented_by` is refused. A `csimp` rewrite
  is keyed by the function it replaces, often a core one that no IDEiL definition declares, and a local
  attribute leaves no entry at all. Rejected for refusing every rewrite, every declaration of its form and every
  export outside the toolchain, which no code of IDEiL or of its packages needs today.
- **Checking only the product GUI's imports.** The test build (`ideil-gui`), which the goldens and the GUI
  suites run, imports the test hooks besides; its code would go unchecked. Rejected: the rules are syntactic
  and an import costs seconds, so both roots are checked with the same rules, and no program root may import a
  test module.
- **Allowing `bv_decide`.** On Lean 4.35 its SAT certificate is checked by reflection and its proofs use the
  standard axioms, but the rule asks for proofs by hand or by `decide`; widening it is a design decision, as
  widening the allow-list is.

## What is tested and what is proved

- The gate's self-test: the planted faults of `tests/fixtures/proofs/ProofsPlanted/` (`Sorry.lean`,
  `QuietSorry.lean`, `Axiom.lean`, `NativeDecide.lean`, `NativeExample.lean`, `BvDecide.lean`,
  `Undocumented.lean`, `Untitled.lean`, `Replaced.lean`, `EqName.lean`, `CompiledRewrite.lean`, the rules of
  the guarded state in `RefForms.lean`, `RefSaved.lean` (with `RefNamesake.lean`), `RefDeclared.lean`,
  `RefMoved.lean`, `RefLeak.lean`, `RefInit.lean`, `RefInitStart.lean`, `RefElsewhere.lean`, `Holders.lean`,
  `RefMeta.lean`, `RecState.lean`, `OpFields.lean` and `OwnerForms.lean`, and `SkipKernel.lean` for the second
  check) must each be refused with the expected reason; `Clean.lean`, `Generated.lean`, `PropInstance.lean`, `CtorIdx.lean`, `Cell.lean` and
  `CellRef.lean` must pass, and `Generated.lean`, `EqName.lean` and `PropInstance.lean` must list exactly the
  expected theorems.
- The caches' interpreters against the operations: `LeanTests/TextureCaches.lean` (`interpreterChecks`) runs a
  scripted sequence through `run` and `runGet` and through the operations of `State` called directly, and
  compares the states, the texture commands and the values.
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

1. **A theorem is about the logical value of a definition.** The app runs it compiled. The compiled-code trust
   that remains is the toolchain's as shipped: the compiler, the runtime, and core Lean's own replacements
   (native implementations of strings and arrays, its `csimp` lemmas, its `implemented_by` and `extern`
   declarations). No module outside the toolchain may replace compiled code (`compiledFaults`, and
   `replacedBy?` on what a theorem reaches). That the toolchain's replacements agree with the definitions is
   Lean's promise, not a theorem of this package; `LeanTests/EditDiff.lean` tests the editor's path through
   them. `@[inline]` and `@[macro_inline]` change how a definition is compiled, not what a terminating pure
   definition computes, and are not refused.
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
7. **The caches' rules read the elaborated declarations.** Every declaration of the environments of the GUI's
   two builds is read, whatever made it: a macro, a metaprogram, a name past `private` (a metaprogram's `mkConst` of
   the private name; Lean 4 has no `open private`), `unsafe` and `partial` code, the target of an
   `implemented_by`. Each is planted (`RefElsewhere`, `RefMeta`). What the rules do not read:
   - C code, except a text scan of `c/` for the reference's compiled symbol: C code that reached the
     reference another way (an address computed at run time, a symbol looked up by a string built in pieces)
     is not found;
   - code that the compiler is given without a kernel declaration that names the reference (an IR declaration
     that a metaprogram adds straight to the compiler's tables): the IR is not read;
   - the compiled code: the compiler is trusted to run the declarations as the kernel has them (limit 1).
     A compiled replacement of anything the interpreters or the starting value reach outside the toolchain,
     or of `ST.Ref.get`, `modify` and `modifyGet`, is refused. Lean refuses `implemented_by` and `extern` on a
     declaration of another module, but a `csimp` lemma can give any function a replacement, a core one
     included; no module outside the toolchain may declare one (`compiledFaults`). The interpreters are
     `@[inline]`, which changes how they are compiled, not what they compute;
   - values forged by `unsafe` code of types that do not name the state: rule 9 refuses a cast to or from a
     type that names it, but an operation whose number or string is cast from another object (`unsafeCast ()
     : Nat`) is not refused. The theorems hold for every operation, and the rules hold for values that are
     what their types say;
   - test code: `LeanTests` builds states directly and calls the operations of `State`; no program root may
     import it, and it is not walked;
   - the state's own module beyond the rules: it may hold other values or references of the state, which no
     other module can name (rule 4) and none of which is the reference; the list of its functions that
     return a state is read from their types, while an alias or an instance that hides the state there is
     kept out of other modules by the closure of rule 4, not by the list;
   - what reads the reference's view. `IdeilProofs.Gui.Lower.frame_bytes` and `valid_of_gen_lt` hold for
     whatever view is passed to the store. Nothing proves that the frame uses the current view (that
     `Native.sendFrame` lowers with the view it reads from `Caches.view` and that no change comes between the
     read and the draw), or that the view names only live textures. The GUI suites and the goldens test
     these.

   A read's continuation is read syntactically, so a read that renames the state (`let t := s`) or passes it
   to a helper of its own is refused even when the helper only projects the view; such a reader is written
   with the projections in place.
