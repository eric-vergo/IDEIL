# R8-I6a: the owner's-list changes (round 8)

Seat O2. Worktree `/Users/eric/Github/IDEIL-wt-r8-i6a`, branch `wt-r8-i6a`. Fifteen behaviours the
owner decided to change (decisions 108 and 114 of `docs/PLAN-8.md`). Choices:
`docs/decisions/WP8-R8-I6a-owner-list.md`, `WP8-R8-I6a-case-folding.md`,
`WP8-R8-I6a-search-on-type.md`. First landing: Group 2 whole and items 1, 2, 3, 5, 7 and 8 of
Group 1; items 4, 6 and 9 follow.

## Items

| # | Item | State | Tests |
|---|---|---|---|
| 10 | builds started by hand at normal priority | done | `SpawnClass` (engine suite `--spawn-class`), `B9Fresh` |
| 11 | infoview "Waiting for Lean…" | done | `GoalsWhileChecking` (supervised and external) |
| 12 | terminal `lean`/`lake` follow the project's toolchain once trusted | done | `TermToolchain`; `t1b.sh launch-elan` (trusted, mid-session, Stop Trusting, restricted) |
| 13 | "Stay restricted" remembered per folder | done | `StayRestricted`, `WorkspaceTrust`, fuzz `trust-records`, `tr7_trust_answer`, theorem `remembers_iff` |
| 14 | Help > Documentation opens the manual | done | `DocsBooks`, `DocsButton`; flows `books`, `docs`, `bundle-books` updated |
| 15 | Follow macOS Appearance kept across launches | done | `FollowAppearance` |
| 1 | Find in Files as you type | done (Sonnet subagent, reviewed) | `SearchOnType`, scenario 147 |
| 2 | full Unicode case folding | done (Sonnet subagent, reviewed) | `SmartCase` |
| 3 | workspace symbols wait 200 ms | done (Sonnet subagent, reviewed) | `WorkspaceSymbols`, `SymbolTiming` |
| 4 | scroll bars in pickers and lists | not done | |
| 5 | the long-line marker works | done | `LongLine` (and `LongLine.timing` with the limit off) |
| 6 | OUTLINE any height | not done | |
| 7 | unfocused current-line outline; folder git colour | done | `VisibleDefects`, `Unit: U6: dirMarksOf` |
| 8 | C1 marks, outline edge, find widget | done | `VisibleDefects` |
| 9 | banner theme keys; panel tab overflow | not done | |

## Security re-check (items 12 and 13)

A non-author Sonnet subagent tried a hostile folder (a `:` in its name, links in and out, a parent's
`lean-toolchain`), races around the prompt and a tampered `.restricted` file (lines, links, FIFO, cap,
binary). Found and fixed: an `ELAN_HOME` spelled with a trailing or doubled `/` left IDEiL's toolchain on
a trusted shell's `PATH` (fails closed; now compared by `dirKey`); a `.restricted` file linked to the trust
file let a grant erase its own record (now never read or written then); Stay restricted on a stale prompt
for a folder trusted meanwhile wrote a record (now nothing; Stop Trusting also forgets). Nothing let a
folder run code before trust or put a folder-chosen directory on `PATH`.

## Measured

`LongLine.timing` under the timing lock, load 31.9: a horizontal wheel step with the render limit off,
mid-line, 1,055 / 1,753 / 1,858 µs at 2,000 / 200,000 / 2,000,000 characters (the cut line's step:
1,081 / 1,707 / 1,690 µs).

## Run and not run

The batch gate: see the hand-back. Not run: `qa.sh`, `accept.sh`, the whole stub suite, the whole pty
stage, the GUI smoke and regress suites, `bundle-books` (needs a built bundle), the real app by hand.

## Defaults taken, pending the owner's review

See the decision files. In short: the resident blueprint session started by an automatic build is
replaced by a build by hand; "Waiting for Lean…" not shown while an edit is unsent; Esc on the trust
prompt is for the session only; the manual's front-page links work where the books are served;
folder git precedence conflict > deleted > modified > added > untracked; C1 controls drawn raw in
the app's editor only.

## For the owner to try by hand

1. F7 in a project, then `ps -o pri` on the `lake` process: about 31, not 20.
2. Type at the end of a long file with the infoview open: "Waiting for Lean…" until the check passes.
3. A trusted project with a `lean-toolchain` other than IDEiL's: `lean --version` in a new terminal shell.
4. Stay restricted on a folder, quit, reopen: no prompt, the banner; Manage Trust shows Forget Choice.
5. Help ▸ Documentation opens the manual; the links at its top lead to the Reference and the listing.
6. Follow macOS Appearance on, quit, reopen, switch the system appearance.
7. A file with a line over 10,000 characters: click Show more, scroll right to the end.
