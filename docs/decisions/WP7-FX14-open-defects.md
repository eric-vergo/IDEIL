# WP7-FX14: the round's open defects that no package owned

The choices FX14 made between real alternatives, item by item. The defects and their tests are the
`QA10-FX14nn` rows and the updated `QA10-TR10-02`, `QA10-FE903`, `QA10-EN9-01` and `QA10-EN7-02` rows of
`docs/qa/BUGS.md`.

## 1. The Markdown tokenizer: tables made once per line

Each search for a closer (a link's `]` and `)`, a tag's `>`, an emphasis closer, a code span's closing run)
used to scan to the line's end, once per opener. The alternatives were a memo of failed searches per opener
kind (simple, but the escape and code-span skips make the scans start-dependent, so a memo is not exact) and
tables that answer every opener from one pass. FX14 builds the tables: `closers` (one stack pass; a scan that
skips the character after each backslash visits every column after a non-backslash, so all scans of a line
run along one chain), `emphClosers` (filled from the line's end, each column's step being forward),
`tickRuns` (the runs by length, with a forward cursor per length), and one `>` search shared by the line's
`<`. The fuzz target `markdown-inline` keeps the old scan as the definition and compares the tokens.

## 3. Kept workers after a build; kernel marks on a return; the header's messages

- **After a build** a hidden tab's worker whose imports failed is *marked* for a restart, which runs when
  its tab is shown again, rather than restarted at once: a build in a project with many open tabs would
  otherwise start every kept worker's elaboration side by side, for files nobody is looking at. The rule is
  the active tab's (an error on the first line, or the project's import warning), for the kept documents of
  the workspace that was built.
- **Kernel results on a return** are kept with the tab's view state only when no op had run since they were
  computed and no edit was waiting, and are moved to the return's op epoch only when the kept worker still
  holds the tab's text (nothing is sent on the return). Re-running the check on every return was the
  alternative; it costs a check per tab switch and is what EN6 avoided.
- **The 25th diagnostic** was the header's deprecated-import warning, lost by Lean 4.35's incremental
  processor on every edit below the header (`parseHeader.unchanged` copies the old outer snapshot's empty log
  into the new leaf). FX14 compensates in IDEiL's reporter (`Embedded.headerAgain`: a leaf without an info
  tree is a reused one) rather than leaving it, because the loss also hides an import warning the user must
  act on. The upstream processor is where the fix belongs; the owner decides about reporting it.

## 4. A slow Lake lookup

The message while the engine is still being created now names what runs (Lake's lookup of the file), its
timeout names its limit and offers Restart Engine, which after a timeout creates the engine again (a new
lookup) instead of restarting the worker with the old answer. A macOS permission prompt is named only for a
worker that has not said `hello` and has used no more CPU than its start costs (250 ms, or under 5 % of
the time since it was spawned): a process waiting on a prompt sits idle, one starting under load works. The
other evidence considered, the system's own prompt process, would mean reading another process's state.

## 5. No settings folder

An empty or relative `HOME` is no home directory (`Rt.IO.homeDir?`, used by every per-user path), so nothing
lands under the working directory. Without a settings folder, **Trust** records in memory for the run
(`Trust.sessionGrants`) instead of failing: without it no Lean file of an untrusted folder could ever be
checked in that mode. Only an unset or empty `IDEIL_TRUST` gets this; any other value that names no file
still fails closed.

## 7. M1's side-bar row

The trace gained a key (`gw`, the editor groups' width) rather than the analyser subtracting a constant: the
card's border points are one fewer beside the infoview, and the key reads the layout's own figure. The
layout itself was right (FE9: each group at least 220), so no golden changed.

## 8. The embedded engine in the editor

Refused rather than routed to the supervised engine: the embedded engine is reached when the user asked for
it or when the supervised worker could not start, so routing to the supervised engine would either override
the user's choice or retry what just failed. `ideil-engine --engine embedded` (a process of its own, like
`lean`) is unchanged.

## 10. The message under the toast

With pixel chrome the message is not written into the cell grid at all (the toast is the message, and the
message row is an overlay without a band); a diagnostic at the caret is shown by the error lens and the
Problems panel, as in VS Code. In the terminal the long message keeps wrapping upwards: never over the
caret's row, and any key or Esc removes it (`LeanTests/MessageCaret.lean`).

## Defaults taken, pending the owner's review

1. After a build, a hidden kept worker with failed imports restarts when its tab is shown, not at once.
2. The header's messages are kept across edits, which Lean 4.35's own server does not do (not observed in
   VS Code).
3. Slow-start wording: "Engine: still starting: Lake's lookup of this file (lake setup-file) has taken more
   than 10 s"; status detail `(waiting for Lake's lookup)`; timeout: "Lake's lookup of this file (lake
   setup-file) took longer than its 30 s limit; Restart Engine (<key>) looks it up again"; a worker without
   `hello`: `(worker not responding)`, with a note that names a permission prompt only when the worker was
   idle.
4. Without a settings folder: trust lasts for the run and says so once; a switched setting (side bar,
   infoview, the blueprint's automatic rebuild, the math preview, smooth scrolling) says once that settings
   last for the run, pane sizes say nothing (they also follow the window); Save Theme and the Library name
   the missing folder; the implicit histories (recent files and folders, sessions, the palette's and the
   scratchpad's history, the caches) stay silent.
5. The editor's embedded engine refuses files with precompiled imports it cannot load, with the reason.
6. With pixel chrome, a long diagnostic at the caret is no longer written over the editor's last rows (it
   was drawn there under the message overlay); it stays in the error lens and the Problems panel.
