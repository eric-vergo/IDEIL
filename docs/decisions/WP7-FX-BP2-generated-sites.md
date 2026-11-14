# WP7-FX-BP2: the generation lock, the challenge in a clash, the content policy, names, memory

Status: accepted (round 7, package FX-BP2), from the task brief (the QA pass QA-BP's defects on
generated sites and two follow-ups of FX-BP). Evidence: `docs/status/WP7-FX-BP2.md`. Choice 4
changes choice 1 of `docs/decisions/WP7-FX-BP-content-policy.md`; choice 2 changes decision 7 of
`docs/decisions/WP7-BP3-auto-blueprint.md`; both are for the owner's review.

## 1. A generation lock that names its owner

`CodeSite.withGenerationLock` holds an exclusive file lock (`flock`, through Lean's
`Handle.tryLock`) on `generation.lock` in the project's cache folder, and writes its holder beside
it (`generation.owner`: process id, start time as `ps` reports it, program). The system gives a
file lock back when the holding process ends, however it ends (a kill, a crash, a quit, a power
cut), so the next generation starts at once; file handles are not inherited by children, so the
generator and Lake, which a quit kills anyway, never keep it. A lock folder of the earlier name
(`generating.lock`) is removed: it names no holder.

Alternatives: a folder plus the holder's id, taken over when that process is gone (two waiters
can both see the holder gone and race); the earlier age limit (a kill left a 31-minute wait). On
a file system without file locks the named holder decides: the lock counts as held while the
process it names (same id, same start time) runs.

The wait: in the app a generation that finds another running one answers at once
(`Result.busy?`, `AppMsg.codeSiteBusy`); the message line says "Blueprint: waiting for another
generation of this site (process N (program)); Build: Cancel stops waiting", the reducer asks
again every second (`codeSiteRetryMs`), and **Build: Cancel** stops the wait (the site is not
generated, an open that waited is dropped). `ideil-engine --code-site` says on standard error for
whom it waits and waits.

## 2. The Comparator challenge is the module left out of a clash

Of two modules that declare one name (they cannot be imported together) the later in order was
skipped; `Comparator.Challenge` sorts before `Comparator.Solution`, so the solution was dropped and
the challenge's `sorry` counted (Rokicki: "98% fully proved, 1 declaration with a sorry of its
own" under a "Proved" headline). Now the project's challenge module (`comparator.json`'s
`challenge_module`, else `Comparator.Challenge`) always comes last in that pass, so it is the one
skipped, with the reason "the Comparator challenge, sorry by design: declares X as Y does".

The `.ilean` files list no theorem proved by `sorry` (measured: a theorem `:= by sorry` has no
`decls` entry, with or without `module`), so a challenge that states only theorems shares no
listed name with its solution. The challenge is therefore also skipped when its solution module
(`solution_module`, else `Comparator.Solution`) is one of the project's modules: "the Comparator
challenge, sorry by design: Comparator.Solution states its theorems". The headline's comparison is
unchanged: the generator compares the compiled challenge with the solution from the build.

## 3. The reason the headline was not compared is the generator's to write

`vbp code-site --challenge-not-built <reason>` (verso-blueprint fork, `feat/code-site-challenge-not-built`):
nothing is compared, and the headline says "Not compared: The challenge module has not been
built. (<reason>)". IDEiL passes "<module>: <why>" (`CodeSite.Comparison.notBuilt`) and no longer
rewrites the stats page; a generator that does not know the option (a project's older
VersoBlueprint) is run again with `--no-comparator`.

## 4. The content policy allows only the site's own scripts

Measured on the built files (status file, "The content policy"): every executable inline script of
every site IDEiL serves is in the page's head (the manual: 6 distinct, 363 pages; the Lean
Language Reference: 10, 235 pages; the Rokicki and Noperthedron Verso blueprints: 11 each; a site
generated from code with its stats page: 11, 13 pages), and every page's text (chapters,
docstrings, statements, the README on the front page) is in its body. Data blocks
(`type="application/json"`) need no allowance and get none.

**The rule**: `script-src` names the hashes of the executable inline script elements that come
before the page's head ends (the first `</head` or `<body` tag outside a script's text); a page
without such a tag gets no hash.

- **What it stops**: an inline script element anywhere in the body, however it got there; with
  the rest of the policy (inline handlers, script addresses, scripts added later, other origins,
  frames, forms).
- **What it cannot stop**: a script element in the head: the generators write into the head the
  page title and data for their own scripts (a site's TeX macros, the search's cross references),
  so text that reached the head as markup would be allowed. A script file of the site itself.

Alternatives: the set of scripts a generator is known to emit, computed once per generator
identity from a clean generation (stricter for generated sites, but two of the head scripts carry
the project's own data: the TeX macros on every page, the cross references on the search page;
their hashes differ per project, so a fixed set would break math and search); scripts identical on
every page (the cross references are on one page only); nonces (the pages would be rewritten as
they are served). Theorem Proving in Lean, which is not bundled (decision 86), puts a copy button's
script in the body for every example: served by IDEiL those buttons would do nothing.

The test pages IDEiL serves in its flows (`tests/fixtures/web/web-gate.html`, `f2-gesture.html`,
`served-policy.html`) put their own scripts in the head.

## 5. Names written to the generator without tag-like sequences

`CodeSite.shownName`: each declaration's `display` in the generator's input gets a word joiner
(U+2060, invisible) after every `<`; what a reader sees is unchanged, and `name`, which the
pages' ids, the graph's labels and the `lean:` jumps use, stays the declaration's own.

## 6. Memory per regeneration

Measured in hidden instances on a copy of PrimeNumberTheoremAnd's generated site (2,866
declarations, manifest 183 MB):

- the graph page's node declarations (the web toolbar's `Lean`) parsed the whole manifest into a
  JSON tree: now `JsonCap.parsePruned` builds only the members `BlueprintManifest.readKeys`
  names, and `BlueprintAnchors.graphNodeDeclsOf` keeps the answer per manifest version (path,
  size, modification time). Front page → graph page: +530 MB kept before, +371 MB after;
- a whole-file read copied its bytes once more (`Fd.readToEnd`): the first chunk is kept as read.
  One fetch of the 183 MB manifest from the site server: +524 MB kept before, +350 MB after;
- what remains: the site server reads a requested file whole and answers with a second copy (head
  and body joined), and the graph page reloads its data after every regeneration (three
  regenerations: 0.69, 1.49, 1.77, 1.78 GB, against QA's 0.91, 2.10, 2.34, 2.43). Sending the head
  and the body apart, or the file in pieces, changes `Serve.respond`, which the proofs and three
  test modules read: left for a later package.

## 7. A statements source saved while the generated site is shown

A save of a file of the project that is not a Lean file (a leanblueprint TeX statement, the README:
both are in the freshness record) while the generated site is shown asks for a check two seconds
after the last save (`BpAuto.debounceMs`, as a Verso blueprint's rebuild on save); a Lean edit still
counts once it is built.

## Defaults taken, pending the owner's review

1. The content policy allows only inline scripts in a page's head (choice 4); Theorem Proving in
   Lean's copy buttons would not work if it were ever served by IDEiL.
2. The Comparator challenge is left out also when only its solution module is present (choice 2).
3. A generation waiting for another one is stopped with **Build: Cancel** (no new command or key);
   it is asked again every second.
4. Any saved non-Lean file of the project triggers the freshness check while the generated site is
   shown (not only the files the last generation read).
