# WP7-TR6: workspace trust: the model, the store and where it is applied

## Problem
SECURITY S-1: opening a file of a Lake project runs the project's code (the lakefile at `lake setup-file`, the
file's `#eval` and `initialize` in the engine), and git runs with the folder's configuration, with no trust state
anywhere. PLAN-7 TR6 asks for a trust record per folder in `IDEIL_HOME/trust` (loose files per file), an
`IDEIL_TRUST=<file>|off` override, one pure predicate `allowed : Trust → Cmd → Bool` applied where every subprocess
starts (the job interpreter and the engine bridge's start path), restricted mode keeping the tree, editor,
highlighting, search, Markdown, images, outline and terminal, and the switch defaulting to "everything trusted"
until TR8. Owner decisions 4, 26, 37 and 38 shape it (a prompt per new folder, no migration of recent projects,
repository filters off always, full submodule status only in trusted folders).

## Where the pure part lives
| option | for | against |
|---|---|---|
| everything in `Ideil/Project/Trust.lean` (the plan's file) | one file | the reducer (UI core) cannot import the Project layer, so TR7's banner state and TR12's proofs would need the type moved later |
| **pure model in the UI core (`Ideil/UI/TrustPolicy.lean`), store in `Ideil/Project/Trust.lean`** (chosen) | the split `Ideil.UI.Git` / `Ideil.Project.Git` and `Ideil.UI.WebPolicy` already use; `State` can hold a `Trust`; TR12 proves over a module with no IO | two files |

## The state
| option | for | against |
|---|---|---|
| two values, trusted / restricted (switch off = trusted) | smallest | with the switch off every folder would count as trusted, so decision 38 would turn on full submodule status everywhere before trust exists, undoing TR2's guard in the meantime |
| **three: `trusted`, `restricted`, `unchecked` (switch off)** (chosen) | the switch off changes nothing at all, TR2's `--ignore-submodules=dirty` included; only a record the user wrote turns full submodule status on | one more case in the proofs (`permits` treats `unchecked` like `trusted`) |

## How a command's trust is found
| option | for | against |
|---|---|---|
| one session-wide flag set when a folder opens | no lookups | wrong for a command acting elsewhere (a git job in another root, a file of another project); stale when another window records trust |
| **the trust of the command's subject, read from the store at each check** (chosen) | always current; no new `State` field in this package | a small file read and a `realpath` per git job and tab switch (the store is a few lines; with trust off it is one environment read) |

The **subject** is the directory whose code would run: the Lake workspace's root for the engine and builds
(`lake setup-file` and `lake build` elaborate that lakefile), else the loose file; the repository's top for git (git
reads that `.git/config`). A record on a subfolder of a Lake project therefore does not let its lakefile run. A record
covers its path and everything below it, as trusting a parent folder does in VS Code; a file record covers that file.

## Where it is applied
| option | for | against |
|---|---|---|
| in `runCmds` (`App/Commands.lean`), on every `Cmd` | one place | not this package's file; an engine start is not a command (it follows open, switch, edit and restart), so the bridge needs its own check anyway |
| **`runJob` for the jobs (git), and the bridge's start path for the engine, `lake build` and the blueprint** (chosen, as the plan says) | every process-starting path is covered where it starts: `createEngine` throws before anything runs, `openOp` never falls back to another engine on that refusal, `onOpen` / `onDocSwitched` show the tab as having no engine, `onBuild` / `onBlueprint` put the reason in the Build panel | the decision is consulted in two files |

A job of a kind that runs the folder's code but has no subject in `runJob` fails closed (refused unless trust is off),
so a new job cannot slip through. The classification `Cmd.effect` has no catch-all case: a new command or job does
not compile until it is classified.

## Refused answers
A refused git job answers at once, so the reducer never waits: `git status` as "not read" (`GitAnswer` with
`ok = false`, the same as a folder that is not a repository), the gutter's diff empty, `show` none, a user's git
command as failed with the restricted-mode message. A dedicated "restricted" field in `GitAnswer` was not added: it
would touch the shared `AppMsg` ledger for a state TR7's banner shows anyway.

## `IDEIL_TRUST`
`off` switches trust off; an absolute path is the store; unset or empty follows the default (off in this package,
`<settings folder>/trust` once TR8 sets `Trust.onByDefault`). Any other value (a typo, a relative path) is trust on
with no record: a mistyped setting never trusts everything.

## Defaults taken, pending the owner's review
1. Restricted mode serves and shows no site built inside the folder: serving one is its own effect, `site`, refused
   like the other four (the owner's decision 68, carried out by TR7, `docs/decisions/WP7-TR7-trust-prompt.md`);
   building or serving with `vbp` is refused too. The freshness check (`blueprintCheck`) reads files in IDEiL's own
   process and stays allowed; it runs only after a site was opened.
2. A trusted folder covers everything below it (VS Code's rule; the owner's decision 67); the prompt (TR7) offers no
   "trust the parent" choice.
3. The subject of a check is the Lake root or the repository's top, not the opened folder: opening a subfolder of a
   project and trusting it does not let the project's lakefile run. TR7's prompt should name the subject.
4. The Explorer's Delete (`/usr/bin/trash`), a link's browser and the terminal's viewer window run in restricted
   mode: they are IDEiL's choice of program, on the user's action, and are given none of the folder's code.
5. With trust switched off (`IDEIL_TRUST=off`, or unset in this package) `git status` keeps TR2's
   `--ignore-submodules=dirty`; full submodule status needs a trust record (decision 38).

## References
- `docs/research/round7/SECURITY.md` S-1; `docs/PLAN-7.md` TR6–TR8, TR12; `docs/decisions/WP7-TR2-git-and-glob.md`.
- `Ideil/UI/TrustPolicy.lean`, `Ideil/Project/Trust.lean`, `Ideil/UI/App/Jobs.lean`,
  `Ideil/UI/EngineBridge/Config.lean`, `Ops.lean`, `Build.lean`; `LeanTests/WorkspaceTrust.lean`,
  `tests/gui/t1b.sh` flow `trust`.
