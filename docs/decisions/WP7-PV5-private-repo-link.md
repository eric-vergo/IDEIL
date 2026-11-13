# PV5: the manual's source and issue links

Decision 14: the manual's source and issue links point at the private repository
`https://github.com/eric-vergo/IDEIL`.

## What was done

`manual/Main.lean` carries the repository address (`repositoryUrl`). `IDEIL_MANUAL_SOURCE_URL`
now defaults to `<repository>/blob/main` instead of being unset, and the empty string switches the
links off. The footer of every page gains "Source" and "Issues" links and says the repository is
private. No edit to `manual/Manual/Meta.lean` or the docs gate scripts was needed.

## Alternatives

* Derive the address from the checkout's `origin` at build time: rejected, a build in a copy or
  a bundle step without git would produce different pages; a constant is reproducible.
* Link to the build's commit rather than `main`: better for exactness, but the docs build has no
  commit identity; `IDEIL_MANUAL_SOURCE_URL=<repo>/blob/<commit>` still overrides it.

## Defaults taken, pending the owner's review

* Source locations link to the `main` branch, not the commit of the build.
* The footer wording "(the repository is private)".
