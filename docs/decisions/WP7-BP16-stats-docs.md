# WP7-BP16: documenting the Project Stats page

## Defaults taken, pending the owner's review

1. **No screenshot of the page in the manual.** The scripted shots (`scripts/docs-shots.sh`) have
   one blueprint script, `docs_blueprint`, which needs the GUI lock (it opens app windows) and a
   project with a built site, and would need a second script and the trust file the sites now
   need. The guide describes the page in words, with the Rokicki numbers; the WebKit captures of
   the `stats` flow are in `docs/qa/round8/bp13/`. Alternative: a `docs_blueprint_stats` script
   (the site opened, the left-bar entry pressed), regenerated with the other shots at the end of
   the round.
2. **The opt-out the guide recommends is `(statsPage := false)` in the generator file.** The
   fork also has `--no-stats-page`, but `lake exe vbp build` (and so IDEiL) does not pass flags on
   to the generator; the guide says so instead of presenting the flag as equal.
3. **The freshness gap is documented, not fixed.** The page shows files that IDEiL's fingerprint
   does not cover (README, licence, `comparator.json`, the challenge module, unimported Lean
   files). The guide points to Blueprint: Rebuild (force). Alternative, for a later package: add
   those files to `BlueprintCache.compute`'s global inputs when the generator has the page.
