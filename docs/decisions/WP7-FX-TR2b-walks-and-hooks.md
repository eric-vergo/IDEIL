# WP7-FX-TR2b: one tree walk, `.git` never reached, the start-up without elan, hooks for programs

The confirmed findings of review RV-TR2 outside the recovery code (A1, A5, A6, A7/B6) and its minor
ones (A8–A11, B7–B10). Each was reproduced before the fix; the record is `docs/qa/BUGS.md`
QA10-TR2b01 to 08 and SECURITY S-12, S-16, S-17.

## One place for every tree walk

| option | for | against |
|---|---|---|
| fix `statsInputs` alone (the review's narrowest fix) | smallest | the third walk to miss the rules; the next one would too |
| **one walker, `Tree.walkWith (root) (rules)`, every recursive walk through it, and a static check** (chosen) | the rules (link cycles end, nothing outside the root, no `.git`, file and depth caps) live in one function; `scripts/walk-check.py` fails on a new listing site that is not named | the read-only walks change slightly (below) |

`WalkRules` has a link rule: `inside` (the workspace scan: follow a link whose target is inside),
`files` (list a linked file inside, never descend a linked folder: the old `isRealDir` walks) and
`none` (every link left out). The walk lives in `Ideil/Project/Tree.lean` beside `walkEntry`, so
the proved statements about `walkEntry` (proofs/IdeilProofs/Project/Tree.lean) stay about the
function the walk calls.

**Every walk found** (the static check's table names each listing site with its kind):

| walk | now |
|---|---|
| `Tree.walkCapped` (Go to File, Find and Replace in Files, the sorry scan, `filesMentioning`, `findDecl`) | `walkWith`, links `inside` (unchanged rules) |
| `BlueprintCache.statsInputs` | `walkWith`, links `none` (what the stats page itself reads: it follows no link), hidden folders out, 20000 files, 12 levels |
| `BlueprintCache.pageHashes`, `BlueprintAnchors.pages` | `walkWith`, links `files`, 200000 pages, 64 levels; pages keep their depth-first order (`depthFirstLt`) |
| `Ilean.walk`, `Ilean.walkLean`, `DefaultTarget.modulesBelow` | `walkWith`, links `files`, 64 levels |
| `Rt.IO.removeAll` | its own walk, in C relative to descriptors (named `destructive`: it must see every link to unlink it) |
| `Library.sizeOf`, `BuildVerify.walk` | their own rules, named: a book's disk use counts its `.git`; Verify This Build reports every link and odd entry |
| `Tree.listEntries`, `Launch.cleanStale`, `Recovery.scan`, `Ilean.packages`, `ElanToolchain.forDirIn`, `SrcPath.workspaceFallback`, `BlueprintCache.findGenerator`, `statsInputs`' root listing | one level (the check fails if one becomes recursive) |
| `Workspace.texFilesIn`, `BlueprintAnchors.resolveSource` | two fixed levels |

Changes in behaviour of the migrated read-only walks: a linked file outside the walked folder is no
longer read (pages, `.ilean`); `.git` is never entered; caps where there were none.

The blueprint build's fingerprint (`startBlueprintBuild`) now runs on a thread of its own:
`Shared.bpStarting` keeps a second request out and is reported as "building"; the Build panel's
change key is reset on the UI thread when the start ends (`Local.bpWasStarting`), never by the
starting thread (a lost update there left the panel showing the previous run).

## `.git` behind a link

`walkEntry` skips a link whose real target has a `.git` component below the root (`underGit`);
`Search.replaceOnDisk` refuses such a real path before reading and before writing. Links into
`.lake` stay followed (FX8's packages case).

## The start-up and elan

The Objective-C file only lost lines: `governed` and `output` are gone, and `setupPath` puts IDEiL's
own toolchain directory on `PATH` when it is installed, nothing else; nothing runs. In a project
whose toolchain is another, a `lean` typed in the terminal panel now resolves to IDEiL's own
toolchain's (its `bin` heads `PATH`) instead of the project's; IDEiL itself runs a project's
toolchain by full path after trust, as before.

## Removal relative to descriptors

`removeAll` is `c/ideil_rmtree.c`: `open(O_NOFOLLOW|O_DIRECTORY)`, `fstatat` without following,
`openat`, `fdopendir`, `unlinkat`; a folder swapped for a link mid-removal is not followed (the
removal continues in the folder it opened and fails on the link). Folders nested deeper than 100
levels are refused (one descriptor per level). An error now names the removed root, not the
entry that failed.

## Defaults taken, pending the owner's review

1. **The product ignores `IDEIL_WORKER_EXE`, `IDEIL_GUI_BIN`, `IDEIL_BLUEPRINT_GENERATOR` and
   `IDEIL_TRUST`** (test-build hooks now), following TR9's rule that a variable that runs a program
   is a hook. Reversible. Still honoured by the product (listed in SECURITY S-12): `IDEIL_TOOLCHAIN`
   (the kernel check runs that folder's `bin/con-leche`), `LEAN_SYSROOT`, `ELAN_HOME`, `IDEIL_DOCS`,
   `IDEIL_BOOKS`, `IDEIL_KATEX`, `PATH`.
2. **The trust prompt says, for folders, "Trusting a folder also trusts every folder inside it."**
   (the review's note on A4; VS Code offers the parent's scope as a checkbox instead).
3. **A folder whose canonical path holds a line break, a control character or a blank at its end
   cannot be trusted permanently**: Trust fails with a message instead of recording another folder.
4. **The Project Stats fingerprint follows no link** (as the page itself), rather than the
   workspace scan's "links inside" rule the brief named.
5. **The terminal title shows a control character as a space** (`Screen.safeText`, as the cells do)
   instead of dropping it.
6. **Git's trust subject is found from the real path**: through a link the prompt names the
   physical repository (as git reads it), which may be a folder the user did not open by that name.

## Not done

`Recovery.canonicalOf` (FX-TR2a's file) still has its own spelling; `ConfigDir.canonicalPath` is the
shared helper for it. `BlueprintAnchors.within` keeps its own textual test: a proof
(`IdeilProofs.Project.OwnSource`) pins its body. `TrustStore.coversOne` likewise (proved).
