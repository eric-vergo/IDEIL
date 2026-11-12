# WP7-TR2 status: git configuration, toolchain names, linear glob (SECURITY S-4, S-9; HARDENING H1)

Branch `wt-tr2` in `../IDEIL-wt-tr2`, from `6dc01e8c`. Model: Opus.

## Note for TR6 and TR12

- Git: `Git.guardedArgs filters args` (pure) builds every argument list IDEiL starts git with on its own;
  `Git.localFilters` (pure) reads the driver names from `git config -z --show-scope --name-only` output;
  `Git.run` (the user's commands) uses `baseArgs ++ args`. TR6's chokepoint sits above all of them
  (`App/Jobs.lean` `.gitStatus` / `.gitDiff` / `.gitShow` / `.gitRun`).
- Toolchain: `toolchainDir? text` (pure) is the only way `toolchainBin?` builds a directory;
  `isOneComponent` is the property to prove of its result.
- Glob: `Ignore.globName` (with `globFixed`, `globLastOk`, `globStart`, `globStep`, all structural) and the
  reference `Ignore.globNameRef fuel` (the old definition with fuel; `p.length + s.length + 1` suffices).
  Decision file: `docs/decisions/WP7-TR2-git-and-glob.md`.

## Steps

- [x] 1. Fixes and tests (`3a1b1478`): guarded git arguments, one-component toolchain directory, position-set
      glob; `LeanTests/RepoHardening.lean` (wired into `ideil-gui-test`)
- [x] 2. Glob fast paths and timing on names that reach the position set (`617bacea`); measured against the old
      definition on 183 real `.gitignore` files × 13,064 names: no difference, same speed (decision file)
- [x] 3. Parent run: the behaviour part of the test, unchanged, in a throw-away worktree at `6dc01e8c`: the git
      check fails (`markers written: #[clean, fsmonitor, subclean, textconv]`), the toolchain checks fail (all
      seven `.`-names accepted; `toolchainProblem?` `none` for `..`; `binDir` `~/.elan/toolchains/../bin`), the
      glob check did not finish (killed at 240 s; 13 stars took 0.46 s there). All pass on the branch.
- [x] 4. Docs: SECURITY.md S-4 / S-9 rows, HARDENING glob rows, BUGS rows, architecture chapter (Project:
      git, ignore, toolchain), guide (Source Control, Lean), decision file
- [x] 5. Gates (`api-coverage --update`, style), U+FFFD driver names refused (`bfbb1404`); main still
      `6dc01e8c` (nothing to merge); `accept.sh` → ACCEPT PASS at `bfbb1404` (14 checks, home guard clean)
