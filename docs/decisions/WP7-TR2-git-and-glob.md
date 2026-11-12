# WP7-TR2: what git may run in an opened folder, and the form of the linear glob

## Problem
SECURITY S-4: IDEiL runs `git status` (and `rev-parse`, `diff`, `show`) in an opened folder without any user
action, and git reads that folder's `.git/config`, which can name programs: a file system monitor
(`core.fsmonitor`), filter drivers (`filter.<name>.clean` / `smudge` / `process`, chosen per file by
`.gitattributes`), diff drivers (`diff.<name>.textconv` / `command`). A folder that arrives with its own `.git/`
(an archive, a shared drive, a copy) chooses them. PLAN-7 TR2 asks for `-c core.fsmonitor=false` on every call
and `--no-textconv` on `show` / `diff`; the brief adds that a filter named by the folder's configuration must not
run either. HARDENING's `.gitignore` glob is exponential in the number of stars (H1); the plan names "the linear
two-pointer glob".

## Filter drivers
`-c` cannot switch off "every filter": the key names the driver. Options:

| option | for | against |
|---|---|---|
| nothing (trust, TR6, is the real fix) | no extra process | the brief's fixture (a filter in `.git/config`) runs its program on open until TR8 switches trust on |
| read the driver names first (`git config -z --show-scope --name-only --get-regexp ^filter\.`) and switch off **every** driver | simplest rule | also switches off drivers of the user's own global configuration, e.g. a large-file extension's: in such a repository every tracked large file would show as changed in the gutter's diff |
| **switch off the drivers the repository's own configuration defines (scope `local` / `worktree`)** (chosen) | exactly the programs the folder's author can choose; the user's global and system drivers keep working | one extra `git config` process per call (reading configuration runs nothing); a global driver that the repository redefines locally is switched off too (that is the point) |
| set `GIT_CONFIG_GLOBAL` / `GIT_CONFIG_NOSYSTEM` | — | shuts out the user's settings, does nothing about the folder's |

A driver name that `-c` cannot carry intact (`=`, which git splits at, or a control character) makes
`guardedArgs` return `none` and the call is not made: the git marks are then absent for that folder, which is
the safe failure. If the configuration cannot be read (any exit but 0 or 1), the call is not made either.

The user's own commands (`Git.run`: commit, add, reset, stash) get `-c core.fsmonitor=false` only: a commit is an
explicit action, like typing `git commit` in the terminal, and must apply the repository's clean filters to what
it stores. Whether such commands may run at all in an untrusted folder is TR6's chokepoint.

## Submodules
`git status` starts a `git status` inside every submodule, and that child reads the submodule's own configuration
(`.git/modules/<name>/config`), whose drivers the parent's names do not cover (`-c` reaches the child, a name the
parent never saw does not). Options: read every submodule's configuration too (a process per submodule, and a
nested submodule needs the same again); `--ignore-submodules=all` (submodules vanish from the marks);
**`--ignore-submodules=dirty`** (chosen): git compares only the commit a submodule is at, which needs no child
process; a submodule with uncommitted changes inside is no longer marked `M`. This is visible in the Explorer
and is listed as a question for the owner in the hand-back.

## Not chosen
`GIT_CONFIG_NOSYSTEM=1` (SECURITY S-4 "considered"): the system file is the machine administrator's, not the
folder's; setting it would only drop settings the user relies on. Hooks: none of `status`, `rev-parse`, `diff`,
`show` runs one (`GIT_OPTIONAL_LOCKS=0` keeps `status` from writing the index, so no index hook either).

## The glob's form
| option | steps | for | against |
|---|---|---|---|
| two-pointer with one remembered star (the plan's wording) | O(p·s) worst, O(p + s) typical | fast on ordinary patterns | its agreement with the recursive definition rests on the greedy-star argument, a fiddly proof for TR12 |
| memoised recursion | O(p·s) | the old definition's shape | a table in a state monad; termination and the table's invariant both to prove |
| **the set of reachable pattern positions, one character at a time** (chosen) | p + 1 cells per character, (p + 1)·(s + 1) in all | structural recursion only (`globStart`, `globStep`, a `foldl`), so agreement with the reference is an induction on the name and the step bound is the list lengths | slower than two-pointer on long names with short patterns; names and patterns are short (measured below) |

(p and s are the lengths of the pattern and the name.) The bound is linear in the name for a fixed pattern and
linear in the pattern for a fixed name; it is not O(p + s). Two refusals in front keep ordinary patterns as fast
as before: a pattern without `*` is compared place by place (`globFixed`, at most p steps), and a pattern whose
last character is a literal refuses a name that does not end in it (`globLastOk`: `*.olean` against most names). The backtracking definition stays as `globNameRef` with explicit fuel
(`globNameRef (p.length + s.length + 1)` is its answer, every call shortening one argument), for the tests and
TR12's equivalence proof.

Measured (compiled `ideil-gui-test`, this Mac, other agents' builds running):

| input | old (`globNameRef`, same algorithm as `6dc01e8c`) | new |
|---|---|---|
| `*a` × k + `*b` against `a` × 2k, k = 10 / 13 | 18.6 ms / 1.21 s (on `6dc01e8c` itself: 7.5 ms / 0.46 s) | refused by the last letter, ~1 µs |
| the same, k = 20 | did not finish in 240 s on `6dc01e8c` | 1.5 µs; `a` × 19 + `b` (every position followed, no match) 5.0 µs; `a` × 40 + `b` (match) 8.5 µs |
| 222 patterns of 183 real `.gitignore` files (this repository, the test projects under `/tmp`, their `.lake/packages`) × 13,064 distinct names of those trees: 2,900,208 pairs | 1,563 ms, 27,305 matches | 1,574 ms, the same 27,305; no pair differs |
| quick open's rules over the tree of this repository (2,842 files, 47 rules) | 17.5 ms | 19.3 ms |
| the same, PrimeNumberTheoremAnd (`/tmp/pnt7`, 281 files, 54 rules) | 7.0 ms | 6.2 ms |

## References
- `docs/research/round7/SECURITY.md` S-4, S-9; `HARDENING.md` (the glob); `docs/PLAN-7.md` TR2, TR6, TR12.
- `Ideil/Project/Git.lean`, `Ideil/Project/Ignore.lean`, `LeanTests/RepoHardening.lean`.
