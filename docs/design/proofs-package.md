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
  its index; `proofs/ProofsCheck/Digest.lean` (SHA-256 and the digest of a declaration) and
  `proofs/ProofsCheck/Pins.lean` (the closed lists of C bindings, `unsafe` declarations, pinned digests and
  the source files of build-time code), the library `ProofsCheckParts`. The checker imports only Lean's own
  modules.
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
  toolchain does not ship (IDEiL's and those of the packages it requires), a constant that compiled code
  replaces (`replacedBy?` in `proofs/ProofsCheck.lean`): an `implemented_by` on a constant of any kind, an
  `opaque` included (the kernel knows one value of it, and an `unsafe` implementation need not give one value
  at all); an `extern` on a constant with a body; a `csimp` rewrite; or the `_unsafe_rec` of a `partial`
  definition, which is an `opaque` to the kernel. The theorem would be about a value the app never computes,
  and the checker refuses it. An `extern` on an `opaque` is a C binding: the kernel knows nothing of its value,
  so a statement over it holds for any function the C code computes (the trust in C code, below).
  Beyond what the theorems reach, the modules outside the toolchain, in the imports of the theorems and of
  every program root (`programRoots`: the terminal editor, the engine and the GUI, each in its product and its
  test build), may replace compiled code only in the forms below (`compiledFaults`, the planted cases
  `ProofsPlanted.CompiledRewrite`, `ForeignAttr`, `CtorIdxForged`, `TableEntries`, `UnsafeRec`, `ExternForms`,
  `OpaqueImpl`):
  - no `csimp` rewrite (read from the extension's entries of each module, global and scoped), nothing of the
    form of a `csimp` lemma (`@f = @g`, both constants: a local attribute leaves no entry, so the form is what
    can be read), and no `@[export]` (a symbol of its own choosing could stand for a function of the toolchain
    at link time);
  - an `implemented_by` only as the compiler's constructor index (below) or on `allowedReplacements`, each with
    its reason, its target of the declaration's own type, and both declarations pinned by their digests
    (`Digest.declDigest`: SHA-256 over the kind, safety, level parameters, type and value, every node of the
    expression tagged; `Pins.digests`), so that a change of either body (the attack that rewrote
    `samePtrImpl`) needs a deliberate edit of the pins: `Ideil.Core.sameOrEq` (`decide (a = b)` to the
    kernel; run, a pointer comparison first and then `decide (a = b)`, the same value for a type whose values
    hold no types, the condition its docstring sets; no test compares its two forms, the suites run it through
    its callers, and nothing proves the runtime's pointer comparison), `Ideil.Core.samePtr` (`false` to the
    kernel; run, a pointer comparison; its callers are caches that give back what a new calculation gives,
    whatever it says, and `LeanTests/MathCost.lean` and `LeanTests/PaneMath.lean` test that they hit), and
    four `unsafe` blocks, which Lean elaborates to an `opaque` implemented by an unsafe definition:
    `Lean.enableInitializersExecution` before the engine imports a project (`Ideil.Engine.Embedded`, twice, and `autoBlueprintHandler` in
    `EngineMain.lean`) and the blueprint extraction (`AutoBlueprintCore.extract`, from `autoBlueprintHandler`).
    No theorem may reach any of them (`replacedBy?`). `samePtr` keeps its deliberately different compiled
    value: nothing a theorem reaches may use it, and its pointer comparison is pinned;
  - every `unsafe` declaration other than the compiler's constructor index and a pinned replacement's
    compiled code on the closed list `Pins.unsafeDecls` with its digest: `AutoBlueprintCore.extract` and
    `scriptMain` (`unsafeFault?`). Safe code reaches unsafe code only through an unsafe declaration, an
    `implemented_by` or a `_unsafe_rec`, so the unsafe code of the walked modules is exactly the pinned
    bodies;
  - an `extern` only on an `opaque` whose type takes no type and no universe (so the C code cannot give a value
    of a type of the caller's choosing), with no inline C code, on the closed list `Pins.externs` (its
    declaration, its C symbol, its digest), and bound to a symbol that an object built from `c/` defines (the
    `D` lines of `scripts/c-symbols.txt`, which the reach gate holds to the built objects) and that is not
    the toolchain runtime's (named `lean_`, `l_`, `lp_` or `initialize_`, or exported by `libleanshared`,
    whose symbols the script lists with `nm`) (`externFault?`). So no binding can name `lean_st_ref_put`,
    `memcpy` or another function of the runtime or the system, and all C code that Lean code outside the
    toolchain calls is under `c/`: 131 bindings today, each to a function of `c/`;
  - a constant `p._unsafe_rec`, which the compiler compiles in place of `p` whenever it exists, only in the
    elaborator's form (`Lean.Elab.addAndCompilePartialRec`): a definition of safety `partial`, never `unsafe`,
    of the module and type of `p`, whose value names no unsafe constant (the kernel's rule for a `partial`
    declaration, read again on the declaration, since a metaprogram can add one past the kernel) and names a
    `_unsafe_rec` of its module (the elaborator makes one only for a recursive clique), beside a `partial`
    definition (an `opaque`) or a recursive definition of that module (`isRecursiveDef`: its value names a
    recursor, `brecOn`, `binductionOn` or `WellFounded.fix`, directly or through its `_unary` form). A planted
    `pick._unsafe_rec` that compares pointers beside a `pick` that names `Nat.rec` on a literal is refused
    by its safety;
  - every `initialize` (a regular initializer, which runs when a program starts and also in every `lean`
    process that builds a module importing its module) only as `initialize r : IO.Ref T ← IO.mkRef e`
    (`isMkRefInit`); start-up code of any other form is a `builtin_initialize`, which runs only when a
    program starts (`initFault?`);
  - no declaration that names a constant through which code writes an environment, its extensions or the
    compiler's tables (`envWriters`: `addDecl`, `modifyEnv`, the extensions' `modifyState` and `addEntry`, the
    LCNF and IR tables, `elabCommand`, and others), unless it is on `Pins.envWriterUsers` (empty today);
  - no entry of the tables by which the compiler compiles a call from something other than the callee's value
    that is not the elaborator's (`tableFaults`, the planted case `ProofsPlanted.TableEntries`): the
    auxiliary-recursor tag (a `casesOn` becomes a case split) and the `noConfusion` table only on machinery of
    an inductive type of the same module, and the projection table (a call becomes a field read) only on a
    declaration of the same module whose value is exactly that field read;
  - no attribute entry (`implemented_by`, `extern`, `export`, `init`, `builtin_init`, the tables above) that a
    module holds for a declaration of another module. Lean refuses `attribute [implemented_by f] g` when `g` is imported, but a
    metaprogram can write the entry, and the module's own compiled code then follows it; the attributes are
    read from each module's own entries, where its compiled code read them.

  The compiled code a theorem's subject runs is then the toolchain's compilation of the definitions the
  theorem reaches, with the toolchain's own replacements. One `implemented_by` is not such a replacement: the
  constructor index `T.ctorIdx` Lean generates for every inductive type with more than one constructor, which
  Lean 4.36 compiles as `T.ctorIdx._impl`, an unsafe definition reading the tag of the value's object
  (`getObjTagNat`). That is the compiler's own representation of constructors, trusted as its compilation of
  `T.casesOn` is, and every derived `DecidableEq` or `BEq` of an enumeration reaches it. The check recognises
  it from the declarations alone (`compilerCtorIdx`): `T`, `T.ctorIdx` and `T.ctorIdx._impl` in one module,
  the implementation unsafe and of the index's type, and its value exactly `fun xs x => getObjTagNat (T xs) x`
  (the planted case `ProofsPlanted.CtorIdx`). Refusing it was set aside: it would refuse every theorem about a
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

The steps run in this order (the process layout): the checker is built and copied out of the tree; the
source scan; the build of the theorems, the program roots and the plants; the self-test; the verdict and the
comparison of the generated files; the second check. Each step that runs the checker first compares the
copy's SHA-256 with the one recorded when it was built. The script is one function called at its end, so
bash has read all of it before any step runs.

1. **Checker, scan, build.** The checker (`lake build --wfail ideil-proofs-check`) imports only Lean's own
   modules, so its build compiles and runs nothing of IDEiL's; it is built before anything of IDEiL is, copied
   into the scratch directory (outside the repository, mode `500`) and its SHA-256 recorded. The
   toolchain runtime's symbols are listed (`nm -gjU` of `libleanshared.dylib`). Then the **source scan before
   the build** (`--scan`, below) reads the sources of every module the program roots and the theorems import.
   Only then are the library (warnings as errors), the roots of every program (`+IdeilGui.ProductMain
   +IdeilGui.Main +ProductMain +Main +EngineProductMain +EngineTestMain`) and the plants built: the build is
   where code of the walked modules first runs.
2. **Second check** (run last, after step 5: the engine is IDEiL's own program, so it runs only after the
   verdict and the comparison are done): every constant the package declares (the names come from `ideil-proofs-check
   --names`) is exported with the toolchain's `leanexport` (`LEAN_SYSROOT` set) and the export is judged by
   `ideil-engine --check-export EXPORT NAMES`, which applies the rule of `Ideil.Kernel.Verify.judge`: con-leche
   must accept every named constant. The IDEiL modules the package imports are taken as checked (they were
   compiled by the same toolchain).
3. **Self-test** (not with `--update`): build `ProofsPlanted`, require the second check to accept
   `ProofsPlanted.Clean` and to reject `ProofsPlanted.SkipKernel` (a declaration Lean's kernel never checked),
   and run `ideil-proofs-check --selftest`, which must refuse each planted fault of
   `tests/fixtures/proofs/ProofsPlanted/` with the expected reason (a `sorry`, a `sorry` hidden by
   `warn.sorry`, an axiom, `native_decide` in a theorem and in an `example`, `bv_decide`, a missing docstring,
   a missing module title, a theorem reaching a definition with a compiled replacement (`Replaced`) and one
   reaching an `opaque` with one (`OpaqueImpl`, which also plants two replacements that are not on the list),
   and compiled code replaced outside the toolchain: a `csimp` theorem, a `csimp` definition with a local
   attribute, a `csimp` attribute on a lemma of the toolchain and an `export` (`CompiledRewrite`); attribute
   entries a metaprogram writes for another module's declarations and compiled code of another type
   (`ForeignAttr`); a constructor index given compiled code of its own (`CtorIdxForged`); a projection, a
   `noConfusion` and an auxiliary-recursor entry on declarations that are none of these (`TableEntries`); a
   `_unsafe_rec` beside a
   function that is not recursive (`UnsafeRec`); an `extern` whose type takes a type, one with inline C code
   and one on a definition with a body (`ExternForms`)) and must pass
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
   and an interpreter with compiled code of their own, an interpreter of an unfolded type, a theorem about one
   operation only and a missing theorem (`OwnerForms`); a state's module with declarations that are not on
   its closed list (a second reference and a rollback named like internal declarations, `_other` and
   `_rollback`), an `unsafe` declaration and a compiled replacement there, a listed type changed and a stale
   name, with a reference compiled as that second reference, a harmless function compiled as the rollback,
   a declaration whose initializer is the rollback and a C binding in the reference's module (`HomeExtras`,
   `HomeExtrasRef`); a second reference tagged as
   an auxiliary recursor by a metaprogram, a cell forged by a cast whose type arguments are variables and
   `unsafe` declarations in the reference's module (`TaggedHolder`); a generic cast used at the state and an
   `unsafe` instance used implicitly (`GenericCast`); writes in the allowed forms through a lift of the
   module's own (`WriteLift`); an `extern` whose type names the state (`ExternForms`). It also checks the C
   scan on two inline sources and the test-module rule on a planted import.
4. **Check** (`ideil-proofs-check --out DIR`, the verdict; the script takes the stage's exit status and the
   fault count from this process alone). The process imports the modules' `.olean` data only:
   `importModules` without `loadExts`, initializers never enabled (`main` refuses to start if they are), no
   `evalConst`, no plugin, so no initializer, elaborator, attribute handler or other code of the walked
   modules runs in it. What the extensions would compute is read from each module's own entries: the
   instances (`instanceNames`), the docstrings, the declaration ranges. The axioms are walked through the
   definitions (`axiomsOf`), not read from the axiom lists each module records (which a metaprogram could
   write). Its output is the same as the extension-loading import's, byte for byte, on the product:
   - every declaration of the modules, auxiliary ones included, has its axioms collected as `#print axioms`
     does (`axiomsOf`, through the definitions) and compared with `allowedAxioms` (`propext`, `Classical.choice`,
     `Quot.sound`); `sorryAx` is refused even if it were put on the list (`axiomAllowed`);
   - every source file is scanned (`scanSource`, comments, docstrings, strings and character and name literals
     skipped, interpolation holes scanned) for what the rule bans (`refusal?`): `sorry`, `native_decide` and
     `decide +native`, `bv_decide`, `ofReduceBool` and `trustCompiler`, `warn.sorry`, any `debug.` option,
     `addDecl` and its relatives, `run_cmd`, `run_elab`, `run_meta` and `#eval`. The scan is what sees an
     `example`, which is elaborated and then dropped, so its axioms never reach the built environment. IDEiL's
     own modules are scanned for `theorem` declarations (`productRefusal?`);
   - no theorem reaches a constant with a compiled replacement (`replacedBy?`), through the definitions of any
     module the toolchain does not ship (`toolchainModules`: the modules whose `.olean` the search path finds
     under the toolchain's `lib/lean`);
   - in the modules the toolchain does not ship, in the theorems' imports or in the imports of any program root
     (`programRoots`), compiled code is replaced only in the forms above (`compiledFaults`); no program root
     imports a test module (`LeanTests`, `testModuleFaults`);
   - the state of the texture caches is guarded by construction (`guarded`, `guardFaults`). Every change of it
     is a value of one of two closed types of operations, `IdeilGui.CacheState.Op` (the operations that give no
     value) and `IdeilGui.CacheState.OpGet α` (those that give a value of type `α`), carried out by the
     interpreters `run : Op → State → State` and `runGet : OpGet α → State → α × State`, which are defined
     in the module that owns the state's private constructor. The checker imports each of the GUI's two roots
     (`guiRoots`: `IdeilGui.ProductMain`, which `IDEiL.app` ships, and `IdeilGui.Main`, the test build the
     goldens and the GUI suites run; no initializer run) with the theorems, applies the same rules to both
     with no exemption, and decides them exactly, on the elaborated declarations, with nothing reduced. The
     walked code is every module of the root's imports that the toolchain does not ship, other than the
     theorems' own: IDEiL's and those of the packages it requires (LeAnTeX, PILean), whatever their root. No
     rule trusts what a metaprogram of the walked code can set beside the declarations: no tag (an auxiliary
     recursor's, `noConfusion`'s, a matcher's), no name shape, no side table other than the attributes the
     compiler itself reads, which count as edges and are read from each module's own entries:
     1. *what a declaration names* (`namesOf`) is every constant in its type and its value (an `opaque`'s
        included; a projection `.proj` names its structure), the constructors of an inductive type, and every
        constant the compiler can run for it: the target of its `implemented_by`, its initializer
        (`initialize`, `builtin_initialize`, `@[init]`) and its `_unsafe_rec`. `extern` and `export` name C
        code, not a constant (rule 10 refuses them near the state); `@[inline]`, `@[macro_inline]` and
        `@[specialize]` compile the value, which is named already; a matcher and `casesOn` are compiled from
        the values and types named; `@[unbox]` changes no value. Rules 3, 4, 7, 10 and 11 use this set;
     2. the state's constructor is private. The reference is exactly the private name of
        `IdeilGui.Caches.state` in the module `IdeilGui.Caches` (`Lean.mkPrivateNameCore`), declared in that
        module, of type exactly `IO.Ref State`, and no other constant of the environment has
        `IdeilGui.Caches.state` as its user name: a namesake private to another module, which could sort
        first in a search by user name, is refused, and so is that exact private name declared elsewhere. Its
        initializer, found from the module's own `init` entry, is a declaration of that module whose value is
        exactly `IO.mkRef {}` as it elaborates (`IO.mkRef` of the `EmptyCollection` instance, lifted by the
        standard instances): a `do` block, a hook, a call that could keep the fresh reference, or another
        starting value is refused;
     3. every declaration of the walked code that names the reference (unsafe, partial and private ones, the
        target of an `implemented_by`, the initializer of another reference, what a macro, a metaprogram or a
        name past the privacy made) is in the reference's module, names it only in its value (not in its type,
        nor through an attribute), and uses it only in one of three forms: `ST.Ref.modify state (run op)`,
        `ST.Ref.modifyGet state (runGet op)`, or `bind (ST.Ref.get state) (fun s => b)` where `s` occurs in
        `b` only as the one argument of the projections `State.view`, `State.atlas` and `State.masks`, so a
        read gives out only what they project. In each form the world, the monad, the instances and the
        state's type are exactly those of `IO` as `do` elaborates them (`refArgs`: `IO.RealWorld`, `IO`, the
        lift of `ST IO.RealWorld` through `BaseIO` by the standard instances, `State`; `bindArgs`: `IO`,
        `Monad.toBind IO (instMonadEIO IO.Error)`, `State`), so an instance of the code's own (a `Bind` that
        keeps what it binds, a lift that runs a write twice) cannot come between. `op` is any term: the
        operation is data, and the theorem holds for every one;
     4. no declaration of the walked code outside the state's module, of any kind (theorems and `Prop`-valued
        instances included), names a declaration of that module that names the state, directly or through
        another one (the least set closed under rule 1: the constructor, the operations of `State`, an alias,
        a family, an instance, a second reference there), except the type, `run`, `runGet` and the three
        projections; the starting value only in the reference's initializer. The one exception is the proof
        Lean generates that the reference's type is inhabited (`state._proof_1`, of type exactly `Nonempty
        (ST.Ref IO.RealWorld State)`), which compiled code erases. A harmless function whose
        `implemented_by` is a declaration of the state's module is refused here too;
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
     7. compiled code replaces nothing (`replacedBy?`) that `run`, `runGet` or the starting value reach outside
        the toolchain through rule 1, nor `ST.Ref.get`, `modify` or `modifyGet`;
     8. outside the state's module, no declaration of the walked code has a type that names the state or a
        type that holds one, and no such type is defined there (`holdingTypes`: the least set with the state
        and every alias, structure, class or family outside its module whose type, value or constructors name
        a member), whatever its kind and whatever tag a metaprogram gave it, except the reference, its
        initializer and the proof that its type is inhabited. A second reference, a function that gives a
        reference or a state, an array or an option of them, a structure field, a class instance and a
        `Prop`-valued instance such as `Nonempty State` are each refused. (A declaration whose type names only
        holding types that are faults themselves, such as their recursors, is reported with them.);
     9. no declaration of the walked code applies `unsafeCast`, the compiler's `lcCast` or `lcUnreachable`, or
        `sorryAx` with a type argument that names the state or a type that holds one;
     10. nothing near the state has compiled code of its own (`replacedBy?`, an `extern` of any kind, an
         `export`): not the reference, its initializer, any declaration of `IdeilGui.CacheState` or of
         `IdeilGui.Caches`, nor any declaration that names (rule 1) the state, a type that holds one, the
         reference or the interpreters. The compiler's constructor index is not such code. The state's module
         holds no initializer;
     11. `IdeilGui.CacheState` and `IdeilGui.Caches` hold no `unsafe` declaration (the compiler's constructor
         index aside), and no `unsafe` declaration of the walked code names the state, a type that holds one,
         the reference, the interpreters or any declaration of `IdeilGui.CacheState`. Safe code reaches unsafe
         code only through an unsafe declaration (the kernel's rule; an `unsafe` block and a `partial`
         definition elaborate to one) or a compiled replacement (`compiledFaults`), so a generic cast
         (`unsafe def coerce {α β} (a : α) : β := unsafeCast a`) used at the state is refused where it is used,
         and so is an `unsafe` instance used implicitly. The product holds 8 `unsafe` declarations of its own
         outside the compiler's forms, none near the state;
     12. the declarations of `IdeilGui.CacheState` and of `IdeilGui.Caches` are exactly two closed lists in the
         check (`ProofsCheck.Closed`): every declaration other than theorems (the kernel checks that a
         theorem's type is a proposition, and compiled code erases it), constructors and recursors (the kernel
         makes those only with their inductive type, which is listed) is on the list, by its name without the
         private prefix, and every listed name is declared there. The state's list (168 names) holds each
         type's fingerprint (`typePrint`: its structural hash mixed with the 64-bit hash of its printed form),
         so a changed type is a fault as well; the reference's list (30 names) holds names only, because every
         declaration there is held by rules 3, 4, 8, 10 and 11, and the reference's initializer is found from
         its attribute and pinned by rule 2. Generated declarations (`casesOn`, `noConfusion`, `match_1`,
         `_proof_1`) are listed like the others, so a declaration named like one of them is no escape.
         `lake exe ideil-proofs-check --closed` prints both lists as they are, for a deliberate edit.
     13. no declaration of the walked code with compiled code of its own (an `extern`, an `export`, an
         `implemented_by` on either side, `unsafe` code other than the compiler's constructor index) names a
         type of the state's content (`contentTypes`: the least set of the walked code's types named by the
         fields of `State`, of their constructors and of their aliases, to any depth: `View`, `Atlas.Cache`,
         `Atlas.Glyph`, `MaskStore.Store`, `Mono` and the others). The readers hand out values of these
         types; an `extern` that takes a `View` could write the live state's object in place (the attack
         `viewGlyphsSet`, bound to `lean_st_ref_put`). Built-in containers that are also content
         (`ByteArray`, `String`, `Array`, `Std.TreeMap`) cannot be refused by name: no reader-derived value of
         them reaches a binding today (the binding calls in `IdeilGui.Caches` and `IdeilGui.Native` pass fresh
         values: the texture commands an operation gives, the requests built for the call, the bytes the
         shell read, the lowered frame), every binding takes its objects borrowed (`@&`), and the C functions
         of `c/` treat a borrowed object as read-only, which is part of the review of C code (the trusted
         base, below).

     The C sources under `c/` are scanned for the reference's compiled symbol (its user name mangled, which
     every form of the symbol contains: `lp_ideil___private_IdeilGui_Caches_0__IdeilGui_Caches_state`); no
     `extern` may carry inline C code or name a symbol that `c/` does not define, so all C code that Lean
     code outside the toolchain calls is under `c/`. The C functions the caches call are in
     their own module, `IdeilGui.CacheNative`, because rule 10 refuses an `extern` in the reference's module.
     Together these give the property by construction: the reference starts as the empty state and every
     change of it is one application of `run op` or `runGet op` to the state it holds, so each change keeps
     the view or makes a larger generation, whatever the operation. In a frame, `IdeilGui.Native.sendFrame`
     writes the caches once between its read of the view (`Caches.view`) and its hand-off (`rlFrameSet`):
     `Caches.touchDrawn u`, which is `run (.touchAll u)`, and `run_touchAll_view` proves that this write keeps
     the view. `run` returns no texture commands (its type is `Op → State → State`), and `touchDrawn` hands
     none to the native side, so no texture is freed between the read and the hand-off; that `sendFrame` calls
     nothing else in between is read off its source, not proved;
   - every theorem written in the source has a docstring and every module a module docstring opening with a
     `# Title`. Which declarations are such theorems is decided by kind and origin (`isPublicTheorem`: a theorem
     with declaration ranges of its own, which the elaborator records only for a declaration written in the
     source; not private, not an instance, not a projection of a `Prop` field), with Lean's exact internal forms
     (`eq_1`, `proof_2`) and reserved names (`f.induct`, `g.congr_simp`) as a second filter; their axioms are
     still checked.
5. **Compare** the generated `ProvedProperties.lean`, `proved.tsv` and `proved-subjects.tsv` with the committed
   ones, right after the verdict; a difference fails the gate. `--update` writes them instead (and skips the
   second check).

### The source scan before the build

A metaprogram of a walked module runs while the modules are built, with the rights of the build, before any
check of the built declarations: it could rewrite the checker, its inputs or the script, or the `.olean` files
the verdict reads (the review planted `run_cmd` blocks that added a `_unsafe_rec` past the elaborator and that
patched the compiler's LCNF table, and an initializer that forged the verdict). So the walked modules' sources
are scanned before anything of them is built (`ideil-proofs-check --scan`, `scanFaults`): the modules the
program roots and the theorems import, found from the sources' headers (`Lean.Elab.parseImports`) on the
package's source path, without the toolchain's. In each source's code (comments, docstrings, strings,
character and name literals skipped):

- a command that runs code while a module is built, or defines syntax that can expand to one, at the start of a
  command (`entryCommands`: `run_cmd`, `run_elab`, `run_meta`, `#eval`, `elab`, `elab_rules`, `macro`,
  `macro_rules`, `syntax`, `notation`, the `infix` forms, `simproc`, `register_option` and the like), an
  attribute that makes a declaration run at build time or replaces compiled code (`entryAttrs`:
  `implemented_by`, `term_elab`, `command_elab`, `tactic`, `macro`, `csimp`, `env_linter`, the `builtin_`
  forms), or `native_decide` and `run_tac` anywhere, pins the file whole: its text's SHA-256 is on
  `Pins.metaFiles`, and so is every walked file it imports. Today: `Ideil/Core/LineDiff.lean` (the two
  `implemented_by`), `Ideil/Engine/RuntimePins.lean` and `Ideil/Kernel/CheckerPins.lean` (two term elaborators
  that read the toolchain's libraries at build time) and `Ideil/Kernel/BuildHash.lean`, which they import;
- `initialize`, `builtin_initialize`, `unsafe` and the attributes `extern`, `export` and `init` are counted per
  file (`Pins.metaSites`); a new one needs a deliberate edit;
- every `initialize` is `initialize r : T ← IO.mkRef e` with a term `e` that binds nothing (`initShapeFault?`):
  such an initializer allocates a reference and evaluates a pure term when an importing module is built. The
  product's other initializers (trace switches read from the environment, a mutex, the installation of the
  trust decision) are `builtin_initialize`, which runs when a program starts and never in a build;
- every `extern` names a symbol that an object built from `c/` defines and that is not the runtime's
  (`externSymsAt`), so no binding of the runtime can be called at build time.

A token hidden by a macro is not seen by a text scan; a macro needs a file that defines one, and that file is
pinned whole. Pure code cannot run an action: an action runs at build time only through an initializer (held to
`IO.mkRef`), an elaborator or macro (pinned files), an unsafe declaration or replacement (counted, and pinned
after the build), or an `extern` (only symbols of `c/`, which no `lean` process has). After the build the verdict
holds the same surface on the declarations (`compiledFaults`: the initializer form, the closed lists, the digests,
the environment writers), so a declaration that a hidden token made is refused there too.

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

- **Skipping the declarations Lean generates by their tag or name shape** (an auxiliary recursor's or
  `noConfusion`'s tag, a name with a component that starts with `_`). A metaprogram can set the tag on any
  declaration (`markAuxRecursor`), and any module can name a declaration `_other`; both hid a second reference
  of the state. Rejected: no rule skips a declaration by a tag or a name shape. The state's and the reference's
  modules list their generated declarations like the others, and outside them a generated declaration is
  judged as any declaration is (a recursor of a holding type is reported with the type).
- **A list of the functions that return a state** (`returners`) instead of a closed list of the module. A
  declaration of another type there (a second reference, a function that writes it) was not on any list.
  Rejected for the closed lists of rule 12, which hold every declaration of the two modules.
- **Reconstructing the generated declarations of the state's module** (running Lean's generators on the
  inductive types again and comparing). Exact, but it needs the elaborator's generators in the checker and an
  environment without them. Not taken: listing them is as exact, and a change to an inductive type there is
  rare and deliberate.
- **Names with the exact type** on the state's list. A type cannot be written into the check's source; its
  fingerprint can. **Names only** for the reference's module: every declaration there is held by rules 3, 4, 8,
  10 and 11, so a changed type there is judged anyway.
- **Rules that read only a declaration's type and value.** The compiler also runs the target of an
  `implemented_by`, an initializer and a `_unsafe_rec` for a declaration, so a harmless function compiled as a
  rollback passed every rule. Rejected for `namesOf`, which counts what the compiler can run.
- **Refusing `extern` only where it names the state**, keeping the caches' C functions in the reference's
  module. A C function there can reach the reference by its symbol. Taken instead: no `extern` in that module,
  and the C functions in `IdeilGui.CacheNative`.
- **A rule for each cast form** (`unsafeCast` with a type argument that names the state). A generic cast whose
  type arguments are variables escaped it. Kept, and closed by rule 11: every use of unsafe code is inside an
  unsafe declaration, and that declaration names the state where the cast is used.
- **Comparing the `_unsafe_rec` copy of a recursive definition with its equations.** Lean makes the equation
  lemmas on demand, and only with the elaborator's extensions loaded. Not taken: the copy is held to the
  elaborator's form and, near the state, to rule 11; that its body is the equations is a stated limit.
- **Running the imported modules' initializers, or loading the extensions, in the checker.** The theorems'
  docstrings and instances were read with the extensions loaded, which ran the walked modules' initializers
  in the checker's process; a product initializer detected the checker, wrote the generated files, printed
  "0 faults" and exited 0. Rejected: the verdict process loads no extension and runs no initializer, and
  reads instances, docstrings and axioms from the modules' own data. A second process with the extensions
  loaded was not needed: the chapter is the same, byte for byte.
- **Comparing compiled code with a fresh compilation** (the strongest defence against code handed to the
  compiler by a metaprogram). Tried on `IdeilGui.Caches` with Lean 4.36's own `leanir` path: the module's
  kernel declarations compiled again in source order from the imported data, with the module's stored LCNF
  and IR emptied, and the C emitted (`Lean.Compiler.LCNF.emitC`) compared with `.lake/build/ir/IdeilGui/Caches.c`.
  A line diff of the two (about 158 KB each) has 5831 changed lines: the stored code reuses specializations from other
  modules' caches (`specCacheExt`, filled only by the extensions' import functions), names and orders its
  auxiliary declarations by the order the elaborator compiled them (not recorded for a module outside the
  module system), and the emitter needs that order (it panicked without it). Not taken: a comparison needs the
  compiler's imported caches and the original order of compilation, which Lean 4.36 records only for modules
  that postpone their compilation to `leanir`. The source scan and the declaration rules refuse the code that
  could hand the compiler anything instead.
- **Checking each `_unsafe_rec` against its definition's equations.** Without the elaborator's extensions
  Lean 4.36 made the unfolding lemma of 5 of the product's 67 recursive definitions. Not taken; the copy is
  held to the elaborator's form, and it can hold no unsafe code.
- **Tracing each argument of each C binding call back to a reader.** Exact only with a data-flow analysis of
  every caller. Rejected for the closed list of bindings to functions of `c/` and rule 13, which refuses
  every binding that takes a type of the state's content.
- **Running the build in a sandbox** (`sandbox-exec`, writes only into the build folders). A metaprogram could
  still rewrite another module's `.olean` inside the build folder. Not taken; the source scan keeps such code
  out before the build.

## What is tested and what is proved

- The gate's self-test: the planted faults of `tests/fixtures/proofs/ProofsPlanted/` (`Sorry.lean`,
  `QuietSorry.lean`, `Axiom.lean`, `NativeDecide.lean`, `NativeExample.lean`, `BvDecide.lean`,
  `Undocumented.lean`, `Untitled.lean`, `Replaced.lean`, `EqName.lean`, `CompiledRewrite.lean`, the rules of
  the guarded state in `RefForms.lean`, `RefSaved.lean` (with `RefNamesake.lean`), `RefDeclared.lean`,
  `RefMoved.lean`, `RefLeak.lean`, `RefInit.lean`, `RefInitStart.lean`, `RefElsewhere.lean`, `Holders.lean`,
  `RefMeta.lean`, `RecState.lean`, `OpFields.lean`, `OwnerForms.lean`, `HomeExtras.lean` with
  `HomeExtrasRef.lean`, `TaggedHolder.lean`, `GenericCast.lean` and `WriteLift.lean`, the compiled-code rules
  in `ForeignAttr.lean`, `CtorIdxForged.lean`, `TableEntries.lean`, `UnsafeRec.lean`, `ExternForms.lean` and
  `OpaqueImpl.lean`, and
  `SkipKernel.lean` for
  the second check) must each be refused with the expected reason; `Clean.lean`, `Generated.lean`, `PropInstance.lean`, `CtorIdx.lean`, `Cell.lean` and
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

## The trusted base

The guarantee (the caches' state changes only by `run` or `runGet` of an operation, each keeping the view or
raising its generation, and compiled code computes what the theorems are about) rests on these, and on nothing
else the check could read:

1. **The Lean toolchain** (`lean-toolchain`: its kernel, elaborator, compiler, runtime and libraries, and the
   `.olean` format it writes), and con-leche for the second check.
2. **The check's own sources and build**: `proofs/ProofsCheck.lean`, `proofs/ProofsCheck/`, `proofs/lakefile.lean`,
   `proofs/lake-manifest.json`, `proofs/lean-toolchain`, `scripts/proofs-check.sh`, `scripts/env.sh`, the
   root `lakefile.lean` and `lake-manifest.json` (Lake runs them to build anything), and the plants under
   `tests/fixtures/proofs/` (their metaprograms run when the plants are built). `scripts/trusted-base.txt`
   lists these files; `scripts/release-check.sh` prints the ones a branch changed.
3. **C code under `c/`** for the bindings on `Pins.externs`, as recorded in `scripts/c-symbols.txt`: what each
   C function computes, that it treats borrowed objects as read-only, and that no C file reaches the state by
   another way (a pasted symbol, a load-time constructor). Reviewed like code, as every C file is.
4. **The pinned build-time code**: the files on `Pins.metaFiles` (`Ideil/Core/LineDiff.lean`,
   `Ideil/Engine/RuntimePins.lean`, `Ideil/Kernel/CheckerPins.lean`, `Ideil/Kernel/BuildHash.lean`), whose code
   runs while modules are built, and the bodies of the pinned replacements and unsafe declarations. A change
   of one is a deliberate edit of the pins.
5. **What could not be closed in Lean 4.36**: the `_unsafe_rec` copy of a recursive definition computes that
   definition (the equation lemmas need the elaborator's extensions, which the verdict process does not
   load), and compiled code is the toolchain's compilation of the declarations the check reads (a fresh
   compilation in Lean 4.36 does not give back the stored code: below).

## Known limits

1. **A theorem is about the logical value of a definition.** The app runs it compiled. The compiled-code trust
   that remains:
   - the toolchain as shipped: the compiler, the runtime, and core Lean's own replacements (native
     implementations of strings and arrays, its `csimp` lemmas, its `implemented_by` and `extern`
     declarations). That they agree with the definitions is Lean's promise, not a theorem of this package;
     `LeanTests/EditDiff.lean` tests the editor's path through them;
   - the compiler's own forms in the walked code: the constructor index (`compilerCtorIdx`, recognised exactly)
     and the `_unsafe_rec` copy of a recursive definition, which the elaborator makes from the definition's
     equations and the compiler compiles in its place. The check holds the copy to the elaborator's form (a
     `partial` definition of the module and type that names no unsafe constant and recurses, beside a
     recursive or `partial` definition), not to the equations: the equation lemmas (`f.eq_def`) are made on
     demand by the elaborator, which needs the elaborator's extensions loaded, and the verdict process loads
     none (without them Lean 4.36 made 5 of the product's 67 unfolding lemmas). A copy that computes another
     safe function than its definition is refused nowhere; it can hold no unsafe code;
   - the six listed replacements (`allowedReplacements`, each with its reason above, both sides pinned by
     digest) and the two listed unsafe declarations (`Pins.unsafeDecls`); no theorem reaches one;
   - C code bound by `extern` to an `opaque` (limit 2): every binding is on `Pins.externs` and names a function
     defined under `c/`; a statement over it holds for any function the C code computes, and that it computes
     one, and treats its borrowed objects as read-only, is the trust in C;
   - code handed to the compiler without a kernel declaration: an IR or LCNF declaration (the compiled form a
     module keeps for inlining), or an attribute entry that a metaprogram sets while its module compiles and
     removes before the module is written. Writing one needs code that runs while the module is built: the
     source scan refuses such code outside the pinned files, and the verdict refuses a declaration that names
     the compiler's tables or an environment writer. The compiled code itself is not compared with a fresh
     compilation (see "Alternatives considered"), so the pinned files' build-time code is trusted;
   - the build itself: code of the walked modules runs while they are built only as the source scan allows (the
     pinned files, `IO.mkRef` initializers), the checker is built before any of it and run from a copy outside
     the tree, checked by digest, and the verdict process runs none of it. A pinned file's code (the two
     term elaborators and what they import) runs with the rights of the build and is trusted as reviewed code;
   - `@[inline]`, `@[macro_inline]` and `@[specialize]`, which change how a definition is compiled, not what a
     terminating pure definition computes, and are not refused.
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
   two builds is read, whatever made it: a macro, an `elab`, a metaprogram, a name past `private` (a
   metaprogram's `mkConst` of the private name; Lean 4 has no `open private`), `unsafe` and `partial` code, the
   target of an `implemented_by`, a declaration tagged as generated. Each is planted (`RefElsewhere`,
   `RefMeta`, `TaggedHolder`, `HomeExtras`). The side tables the check reads, and what it does about a
   metaprogram that writes them:
   - the attributes the compiler reads (`implemented_by`, `extern`, `export`, `init`, `builtin_init`, `csimp`):
     read from each module's own entries; an entry for another module's declaration is a fault
     (`compiledFaults`), and each is either refused or an edge of rule 1;
   - each module's list of the constants it declares (the `.olean` module data): written by Lean when the
     module is written, and the only source of "the declarations of a module"; a constant a metaprogram
     declares under another module's private prefix belongs to the module that declared it (`RefMoved`);
   - the `_unsafe_rec` name, which the compiler itself reads: the check follows the compiler's rule;
   - the compiler's tables of auxiliary recursors, `noConfusion` and projections: an entry is the
     elaborator's form or a fault (`tableFaults`). The arity a `noConfusion` entry gives is not recomputed;
     the sparse `casesOn` table is private to Lean and is not read (its entries are on the matchers Lean
     makes, which the closed lists name in the two guarded modules); the matcher table only decides how a
     matcher's value is inlined, so it changes no value;
   - nothing else: no rule skips a declaration for a tag or an entry of these tables (the chapter's docstring
     checks read instances and declaration ranges, which decide what is listed, not what is allowed).

   What the rules do not read:
   - C code, except a text scan of `c/` for the reference's compiled symbol: C code that reached the
     reference another way (a symbol whose name is pasted from pieces by the preprocessor, an address
     computed at run time, a constructor function that runs at load without any binding) is not found. Every
     `extern` binds a function defined under `c/` (`Pins.externs`, `scripts/c-symbols.txt`), so the C code that
     Lean code outside the toolchain calls is all under `c/`, read in review like code;
   - the compiler's tables (limit 1): an IR or LCNF declaration a metaprogram writes, and an attribute entry
     set and removed while a module compiles, are refused only through the code that would write them (the
     source scan, the environment writers);
   - values forged by unsafe code far from the state: rule 9 and rule 11 refuse a cast that names the state or
     a type that holds one, and any unsafe code that names them, but an operation whose number or string is
     cast from another object (`unsafeCast () : Nat`) far from the state is not refused. The theorems hold for
     every operation, and the rules hold for values that are what their types say;
   - test code: `LeanTests` builds states directly and calls the operations of `State`; no program root may
     import it, and it is not walked;
   - a module in the build that no program root imports: it is not in any program, so it changes no compiled
     code that runs;
   - what reads the reference's view beyond the frame's one write. `IdeilProofs.Gui.Lower.frame_bytes` and
     `valid_of_gen_lt` hold for whatever view is passed to the store, and `run_touchAll_view` proves that the
     write between the read and the hand-off keeps the view. Nothing proves that `Native.sendFrame` reads the
     view once and writes only that between, that no other thread writes the caches, or that the view names
     only live textures. The GUI suites and the goldens test these.

   A read's continuation is read syntactically, so a read that renames the state (`let t := s`) or passes it
   to a helper of its own is refused even when the helper only projects the view; such a reader is written
   with the projections in place.
