# WP7-FX-TR1: what a page may make IDEiL do, and the other Trust 1 review fixes

The independent review RV-TR1 found that any page in a web tab could put code into the Scratchpad and
have the next Enter run it (A1), with smaller findings on page addresses, the site server, git calls,
logs and the suites' toolchain. The record is `docs/qa/BUGS.md` RV-TR1-*.

## Which pages may send which links

The owner's rule (LB1's default 1): a page cannot make IDEiL run code. A link's effect is decided by
where the tab's page comes from (`Ideil.UI.WebSource`):

| page | `lean:scratch/` | `lean:decl`, `lean:source`, `ideil:source` |
|---|---|---|
| a bundled book served by IDEiL's documentation server (`<docs base>/<book id>/…`) | yes | yes |
| the manual and the documentation's listing (the same server) | no | yes |
| a project's blueprint site or a site generated from its code (the blueprint server) | no | yes |
| an internet page, a file, any other address | no | no |

| option for `lean:scratch/` | for | against |
|---|---|---|
| **bundled books only** (chosen) | the only pages built with these links; IDEiL builds them from pinned sources | none |
| every page of IDEiL's own servers | the manual could carry examples | a blueprint and a generated site show text from the project and its dependencies |

Jumps only open a file in the editor, so every page IDEiL serves keeps them; an internet page or a file
gets nothing. A page whose navigation to another page is under way counts as both pages until the load
ends (`WebTab.navTo`), so a page cannot send a link in the moment it is replaced. The terminal's viewer
sends each link with the page it shows and the page it is going to.

## The Scratchpad side

- A fill moves no focus and raises no window (no `webTabGo main` for a fill).
- The code is shown from its start: the input row's cursor at 0, and the body shows a line saying where
  it came from, then the code's lines; when they do not fit, the last row says how many follow.
- Enter does not run a page's code; the Scratchpad's Run button (or the palette's Scratchpad: Run)
  does. An edit makes it the user's (`ScratchState.edited`); cursor moves are not edits.
- With two groups and the book active, Run runs in the other group's Lean file and focuses it (the press
  is the user's); the engine label's lag after the switch is not used to refuse.
- No recovery copy keeps a page's code; the history file gets it only once Run ran it.

| option for Enter | for | against |
|---|---|---|
| **Run button only** (chosen) | an explicit act on the Scratchpad itself | one more press than before |
| Enter twice (a confirmation) | keys only | a habitual double Enter runs it |

## Addresses a page asks for (B5, A8)

The Objective-C delegate only lost code (no new Objective-C): every main-frame navigation to another
http(s) origin (link, form, script, refresh, redirect) and every new window are cancelled and handed to
Lean as `open`. Lean (`WebScheme`):

- a new window on the page's own origin loads in the tab; another http, https or mailto address goes to
  the system after a press in the page (the existing limit); any other scheme is refused with a message;
- a redirect of IDEiL's own load of an internet page (no press in the page since) is followed in the tab,
  so `http://` → `https://` keeps working; a page of IDEiL's own servers never leaves its site this way;
- a page's own navigation to a scheme other than http, https and `about:` is refused and the tab shows its
  page again; from a local file the user opened, a link to another local file still loads;
- Open in Browser opens http and https addresses only.

A navigation by history (◀ ▶) across two origins in one tab is now reported as `open` and needs a press in
the page: rare (only after IDEiL itself loaded another origin in the same tab).

## The rest

- **A3**: the worker cuts each message's text to 256 KiB and a whole push to about 2 MiB of text (JSON
  escaping can make a byte six), with a line saying how many bytes are not shown and the size; a scratch
  answer the same. A line cut at the parent's cap anyway shows one error at the file's start instead of a
  clean file. Chosen over reading the worker's channel with a larger cap: the editor never needs a 16 MiB
  message, and the cap stays a bound on memory.
- **A4, B8**: `env.sh` and its twin fail closed: an error, status 1 (the twin raises), and every folder
  holding an `elan` plus `$ELAN_HOME/bin` taken off PATH (refusing stub programs were the alternative: new
  files, and a bare `lean` already fails without them). ELAN_HOME defaults to IDEIL_REAL_HOME's `.elan`.
  The elan-default proof runs with the proxy variables pointing at the discard port.
- **A2**: the log folder passes the same private-folder test as the recovery folder; the file is created
  with `O_EXCL` under `<name>-<pid>.log`, else `<name>-<pid>-<k>.log`; an existing file is never opened.
- **A5, A6**: `GIT_LITERAL_PATHSPECS=1` and the repository-choosing variables removed for every git call,
  IDEiL's own and the user's commands from Source Control (the review named both). The user's own global
  and system configuration variables stay (a commit keeps the user's name).
- **A9**: an accept error waits 100 ms and tries again; a server whose loop ended anyway is replaced.
- **A10, B4, B6**: the viewer gets the address on its standard input (`--viewer -`); `/usr/bin/open` for
  Open in Browser still gets the address on its command line for the moment it runs (the browser needs
  it; accepted, as the review suggested); the viewer's Lean button acts as a web tab's.
- **A7**: the variation selectors (U+FE00–U+FE0F, U+E0100–U+E01EF), the Mongolian free variation
  selectors and U+206A–U+206F are marked and take one cell.

## Defaults taken, pending the owner's review

1. **`lean:scratch/` from the bundled books only**; the manual, blueprints and generated sites may jump
   but not fill the Scratchpad.
2. **A page's code runs only from the Scratchpad's Run button** (Enter refuses it with a message until it
   is edited).
3. **Run from a book beside a Lean file moves to that file's group** at the press.
4. **A local file opened in a web tab may follow links to other local files**; Open in Browser does not
   open `file:` addresses.
5. **A redirect of IDEiL's own load of an internet page is followed in the tab**; any other navigation to
   another origin opens the browser after a press, or nothing.
6. **An emoji's presentation selector (U+FE0F) is marked too** (`✅️` shows `✅▯`): a character can differ
   by a variation selector alone, and Lean source rarely holds emoji.
7. **The git environment is cleared for the user's own Source Control commands too**, not only for
   IDEiL's automatic calls.

## References

- `docs/qa/BUGS.md` RV-TR1-*; the review RV-TR1 (kept by the overseer).
- `docs/decisions/WP7-TR3-web-gate.md`, `WP7-LB1-books.md`, `WP7-TR4-logs-recovery-caps.md`,
  `WP7-TR5-suite-toolchain.md`.
