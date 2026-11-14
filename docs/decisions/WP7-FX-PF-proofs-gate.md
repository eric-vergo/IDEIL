# The proofs gate checks what it claims, and the theorems are about what the product runs

Context: the review RV-PF of the proofs package (TR11 to TR13, FX8, FX-TR1, LB3) confirmed that the
proofs stage passed a declaration the kernel never checked, that the rule "no sorry, no
`native_decide`, no `bv_decide`" was not enforced in examples or for `bv_decide`, that the stage
could reach elan's proxy, and that several theorems were about functions the product does not
call (the Enter/Backspace round trips, the recovery folder) or from a start the app does not have
(the split views). `docs/status/WP7-FX-PF.md` has the table of every theorem and its call site.

## Choices

### The kernel replay

| Option | For | Against |
|---|---|---|
| **the pinned toolchain's `leanchecker`, by full path, over the built modules** | ships with the toolchain; refuses the plant and passes the real modules (29 s for 33) | trusts the imported product modules (they are compiled by the same kernel, without the option) |
| the vendored lean4lean replay | an independent checker | slower; a second implementation to keep at the toolchain's version |

Taken: `leanchecker`. The self-test requires it to refuse `ProofsPlanted.SkipKernel` with a type
mismatch and to pass `ProofsPlanted.Clean`.

### Enforcing the banned tactics and options

| Option | For | Against |
|---|---|---|
| the axiom check alone | already there | blind to `example`s (elaborated, then dropped) and to `bv_decide` (kernel-checked, standard axioms) |
| a linter every proofs file imports | sees the syntax tree | needs an import convention, which a file can leave out or switch off |
| **a source scan in the checker** (comments, docstrings, strings, character and name literals skipped; interpolation holes scanned) | sees examples; nothing to import | a lexer of its own (self-tested on seven texts) |

Taken: the scan, beside the axiom check and the replay: `sorry`, `native_decide`, `decide +native`,
`bv_decide`, `ofReduceBool`/`trustCompiler`, `warn.sorry`, any `debug.` option, `addDecl` and its
relatives, `run_cmd`/`run_elab`/`run_meta`/`#eval`. `bv_decide` is refused by the package's rule
although its proof is kernel-checked on 4.35 (the SAT certificate is checked by reflection): the
rule asks for proofs by hand or by `decide`; widening it needs a decision, as the allow-list does.

### Which declarations are the chapter's theorems

Decided by kind and origin: a `thmInfo` with declaration ranges of its own (which the elaborator
records only for a declaration written in the source), not private, not an instance, not a
Prop-field projection; Lean's exact internal forms (`eq_1`, `proof_2`) are a second filter. The
prefix test it replaces hid `eq_two`, `eq_of_le` and the like.

### Theorems in product modules

Moved into `proofs/` (and the product copy of `Library.actions_get_only` removed); the scan
refuses a `theorem` declaration in `Ideil/` and `IdeilGui/`. Checking the product's theorems where
they are was the other option; it would have needed the whole product imported into the checker,
and none of the six was used by product code. A proof a product definition needs is written inside
that definition.

### Shared lemmas

`IdeilProofs.Support`, inside the library's glob: replayed, axiom-checked and scanned like every
module, but not listed in the chapter or the index. A library outside the glob would have escaped
the replay and the scan, and a theorem there could carry an unchecked declaration into a listed
one.

### Nested pins

Kept and checked (toolchain gate rule H: `proofs/` and `manual/` name the root's toolchain, and the
git packages they share with the root's manifest are at its revisions) rather than removing
`proofs/lean-toolchain`: Lake and the manual's build read each package's own file.

### The recovery folder

`Recovery.dir` now makes its choice with `dirFrom` (its temporary argument is `tempDir`'s answer,
asked only without a settings folder), so the pure function the unit tests check is the one the
app calls; the security claim is proved over the IO `dir` itself (`dir_some`), for whatever its
calls return.

### `Buffer.insertNewline`

Annotated, not deleted: the unit tests and a fuzz target use it as the reference split, and
`IdeilProofs.Edit.Indent.insertNewline_eq` states when the editor's Enter equals it.

### The split views

The main theorems take any start of `Starts` (consistent limits, and within limits, or no saved
proportions, or a proportion for every view and not all 0) instead of adding a second family:
every split view of the app starts in one of these ways, and `laidOut` (which the app calls) is
covered on top.

### The research probes' style

Fixed in place (headers, module docstrings, line lengths; the token streams unchanged) rather than
moved out of the checked tree.

## Defaults taken, pending the owner's review

1. The Library's Remove dialog names the book's tabs with unsaved changes in Update's form, with
   Remove's ending: "Unsaved changes in C01.lean: the tab keeps them, but its file goes with the
   folder." (Remove leaves the tabs open; VS Code has no Library, and its folder delete closes the
   tabs and says the changes are lost.)
2. `bv_decide` stays banned although it is kernel-checked on this toolchain (the rule as written).

## References

`docs/status/WP7-FX-PF.md`; `/tmp/ideil-review/RV-PF-result.json`; `docs/decisions/WP7-TR11-proofs-package.md`;
`proofs/ProofsCheck.lean`; `scripts/proofs-check.sh`; `scripts/toolchain-suites-check.py`.
