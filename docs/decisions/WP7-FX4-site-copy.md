# WP7-FX4: the node view's flow copies its site as fresh

`tests/gui/t1b.sh nodeview` failed on both shared test sites at the toolbar's Lean on a graph
node's `#node=` URL. The cause is the state of the test projects, not IDEiL's code
(`docs/qa/BUGS.md` QA10-FX401): their `lake-manifest.json` is newer than the built site, so the
flow's copy is stale to IDEiL's freshness check, Blueprint: Open rebuilds it in the background, and
the flow's fake toolchain writes a stub over the site's manifest, from which the toolbar's Lean
reads the graph's node declarations.

## Choices

1. **Where to fix.** Three places could absorb it:
   - IDEiL's freshness rule (take a site as fresh when only `lake-manifest.json` is newer). Rejected:
     a newer manifest means the pins may have moved, and a stale site is exactly what the rule is
     there to rebuild; the product's behaviour is right.
   - The fake toolchain (`tests/fixtures/blueprint/fake-lake.sh`): keep a real site's manifest on a
     rebuild and only renew its stamp. Rejected for this package: the fixture site of the pty and
     GUI blueprint suites (`tests/fixtures/blueprint/_out`) has a real manifest too, so the suites
     that copy it in before a fake build would read different data after a rebuild, a wider change
     than the cause.
   - The flow's preparation (taken): the copy's site stamp is touched after the copy, so with no
     record of a build and the site newer than every input the check adopts it
     (`BlueprintCache.verdict`, "fresh (adopted)") and no build starts. That is the state the flow
     means to test: a built, current site.
2. **A script of its own** (`tests/gui/site-copy.sh`) rather than a function inside `t1b.sh`: the
   quick-gate test (`LeanTests/WebJumpTrust.lean`) runs the same preparation the flows run, so a
   copy that the freshness check would call stale fails in `qa.sh --quick` and not only on the
   shared sites. The `stats` flow uses it too (it had the same copy and the same hazard, though
   its page does not read the manifest through IDEiL).
3. **Fail at the cause.** The flow now asserts `expect freshness ~ fresh` after Blueprint: Open: a
   copy that is not fresh fails at once with the freshness it saw, instead of 30 s later at the
   Lean step with "got: web:1".
4. **Trust said explicitly.** `site-copy.sh` writes `<dir>/trust` naming the copy by its real path,
   and both flows pass it as `IDEIL_TRUST`, so they no longer depend on the harness trusting
   `/tmp`.
5. **The quick-gate test** covers what no quick gate covered: a jump out of a web tab into a file at
   its line with workspace trust on, through the stub shell with its trust chokepoint, for a trusted
   folder (the site served; `lean:decl/`, `lean:source/`, the toolbar's Lean on `#node=` reading
   the manifest) and for a restricted one (no site, the prompt; the same links from another page,
   and `lean:scratch/`).

## Defaults taken, pending the owner's review

None: no product behaviour changed.
