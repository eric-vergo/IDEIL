# RV-SC review A: Scale track (EN5, EN5b, EN6, EN7, EN8, FE15, FE16, BP7, TX9)

Reviewer A, lens: behaviour and safety. Reviewed code: main at `2afb5fbd`. Runs were made in the
built copy `/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b` (84 landings behind `2afb5fbd`; every
commit of the nine packages is in it; between the two heads the bridge's text bookkeeping, the
pool and the lookup are unchanged, only FX-TR2c's trust re-check and a blueprint flag were added
there). Nothing was edited, built or downloaded.

## Verdict

**Sound with changes.** One P1 in the document pool (EN6): a return to a kept document can leave
its worker on an older text while the tab shows that text's diagnostics as current. Two P2s in the
pool's lifecycle: Stop Trusting leaves the folder's kept workers running in most situations, and a
file that is briefly missing under a path through a symbolic link leaves the tab on a stopped
worker that silently drops every edit and still shows a check mark. The rest (the reused Lake
lookup, the options, the `.ilean` reader and index, streamed search, the blueprint folders, the
attribute lexer) held up under the edge cases I traced; the remaining findings are minor. The
open lead from the test-hygiene package (scenario `95_outline_external`) is explained: the outline
is complete, the scenario reads a clipped row.

## Findings, most serious first

### A1 (P1, EN6) A return to a kept document sends nothing although its worker holds another text

- **Where**: `Ideil/UI/EngineBridge/Ops.lean:90` (`noteText`, the only writer of
  `DocMember.text`, called only at `Ops.lean:135` in `openOp` and `Ops.lean:186` in the pooled
  `switchOp`); `Ideil/UI/EngineBridge/Poll.lean:400` (the debounced edit, `eng.update v text`, never
  records the text) and `Poll.lean:368` (the restart's ride-along edit, same); the decision on the
  return: `Poll.lean:315` (`sameText := kept.state.text == text`), `Poll.lean:317-318` (`pending :=
  false`, `sentLines := s.buf.lines`) and `Ops.lean:184` (`else if m.state.text != text then
  update`); `Ops.lean:319` (`onDocSwitched` drops the left document's unsent edit).
- **What is wrong**: `DocMember.text` is "the text last handed to the engine" by its docstring, but
  it is really the text at the last open or switch-in. On a return the bridge compares the buffer
  with that stale value and, when they are equal, sends nothing and marks the current buffer as
  what the engine holds.
- **Scenario 1 (ran)**: open `A.lean` (text T0); edit it to T1 and let the 200 ms debounce send it;
  undo back to T0 and switch tabs within 200 ms (the unsent undo is dropped by `onDocSwitched`);
  switch back. The worker still holds T1; the buffer shows T0; nothing is sent. Reproduced with the
  bridge and stand-in engines that record what they receive (`/tmp/rev-rv-sc-repro1/Repro.lean`,
  run with `lake env lean --load-dynlib=…/libideil_engine.dylib` in the QA copy):
  `after the edit was sent: #[update v1:"example : 1 = 2 := rfl…"]`, `after the return: #[update v1:
  "example : 1 = 2 := rfl…"]`, `buffer now: "example : 1 = 1 := rfl\n"`.
- **Scenario 2 (read)**: open `A.lean` (T0), edit and save T1 (sent), switch to another tab, discard
  the change with git in a terminal (disk back to T0), come back to the window: `Loop.lean:74` reloads
  every unmodified tab from disk on focus, and `Files.lean:473` tells the engine only about the active
  tab; or the reload happens on the switch tick, and step 0 then clears its pending flag
  (`Poll.lean:317`). Return to A: buffer T0, `DocMember.text` T0, worker T1, nothing sent.
- **Consequence**: the tab shows the diagnostics, goals and declaration marks of a text it does
  not contain, with `✓` when that other text was clean, until the next edit; the on-save check runs
  on the worker's environment, not the buffer. With T0 holding an error that T1 fixed, a file with
  an error is shown as checked.
- **Direction**: record the text whenever the engine is given one (`noteText` in the debounced and
  restart closures of `poll`, after the call succeeds), or keep a per-member version of the last
  sent text and compare versions; carry the left document's `pending` in its snapshot and send on the
  return when it was set. Add a pool test: edit, wait for the send, undo, switch within the debounce,
  return; and a hidden-tab reload to the switch-in text.

### A2 (P2, EN6 with FX-TR2c) Stop Trusting leaves the folder's kept workers running

- **Where**: `Ideil/UI/RunTrust.lean:143-166` (`trustRevokedMsg` stops the site and the build and
  sends `.restartEngine`); `Ideil/UI/EngineBridge/Poll.lean:275` (with a tab that has no engine, `poll`
  returns before step 1, so the restart, and with it the closing of kept engines, never runs);
  `Poll.lean:335` (when it does run, only members whose `root` is the active document's Lake workspace
  are closed); `Ops.lean:311` (`onDocSwitched` closes a restricted tab's member by its per-document key
  only, so a per-project external member, key `project:<root>`, is never closed there); `Ops.lean`
  `onDocSwitched` also resets `restartAt`.
- **Scenario (read)**: open a project, view three Lean files (three workers kept), open its
  `README.md`, Workspace: Manage Trust… ▸ Stop Trusting. The README tab has no engine, so `poll` never
  reaches step 1; the three workers stay alive, parked, and one still elaborating keeps running the
  project's code (tactics, `#eval`, macros). Switching to one of them later closes that one only. The
  same when the opened folder holds several Lake workspaces: only the active file's workspace is
  closed. When the active Lean tab belongs to another, still trusted folder, its worker is restarted
  for nothing.
- **Consequence**: after the user withdrew trust, code from that folder keeps executing and its
  processes keep their memory until each tab is shown or closed. The gate does hold for everything
  new (every start, restart, `openDoc` and `update` is refused), so nothing new is elaborated.
- **Direction**: on revocation, close every pool member whose root or document the revoked records
  cover, from the bridge directly (a hook, not `restartAt`), whatever the active tab is; close a
  per-project member too.

### A3 (P2, EN6) A briefly missing file under a linked path leaves the tab on a stopped worker

- **Where**: `Ops.lean:79-80` (`docKey` is `realPath`, or the unresolved path when `realPath`
  fails); `Poll.lean:188` (`openEngineDocs` recomputes every tab's key on each upkeep, every 250 ms) and
  `Poll.lean:214` (`unheld` members are closed); `Ops.lean:211-214` (`closeMember` detaches the active
  engine only when `docKey engineDoc` equals the key, which is false for the same reason);
  `Ideil/Engine/Supervised.lean:307` (`mutate` drops a request when the worker is gone) and `:773`
  (`status` then reports not busy and no error; `diagnostics` keeps the old list).
- **Scenario (ran for the bridge, read for the worker)**: a project under a path with a symbolic
  link (`/tmp`, a linked folder); `A.lean` active; the file disappears for a while (git checkout of a
  branch without it, a stash) and comes back. While it is missing its key changes
  (`/private/tmp/…` to `/tmp/…`), the upkeep shuts the worker down, but the active engine stays set.
  Stand-in run (`/tmp/rev-rv-sc-repro2/Repro.lean`): `pool []`, `engine set true`, log `A shutdown,
  A update v1 23` (the edit after the file came back went to the stopped engine), labels `supervised
  ⟳, supervised ✓`.
- **Consequence**: every later edit is dropped silently, the label settles on `✓` and the old
  diagnostics stay (a P1-class wrong result, on a narrower trigger); Restart Engine would respawn a
  worker for the stopped engine outside the pool, which no tab close stops. A tab switch recovers.
- **Direction**: give a tab its key once (when the member is made) instead of recomputing it through
  `realPath` on every tick, or count a tab whose file is missing as holding its old key; in
  `closeMember`, detach when the member's engine is the active one (compare the stored key), not by
  recomputing a path.

### A4 (P3, test; the lead from FX11) Scenario 95 reads a clipped outline row; the symbols are all there

- **Where**: `tests/scenarios/95_outline_external.txt:25`; `Poll.lean:610` (the external route's
  banner is shown only when no other message is set in the poll where the project is first shown,
  and `projectShown` is set either way, so whether it appears depends on timing).
- **Evidence (ran)**: a trimmed copy of the scenario under the pty harness, seven runs at the QA
  copy's head. In three, the banner ("Lean v4.34.1 project, on its own Lean server. …") wraps the
  message line to two rows; the sidebar loses a row and the OUTLINE section shows `{} Slow`, `ƒ even`,
  `ƒ odd` only, as in FX11's logs. In the same app, Esc clears the message and `ƒ after` is there. In
  the other runs there is no banner and the row is visible.
- **Consequence**: a flaky test, not a missing symbol. A user with a short window sees the same
  clipped outline without a sign that a row is hidden.
- **Direction**: the scenario clears the message (Esc) or uses a taller terminal before checking the
  outline; the OUTLINE section could show that rows are cut off.

### A5 (P3, EN6) A change of engine kind for one tab keeps the old worker beside the new engine

- **Where**: `Ops.lean:166-168` (the pool is looked up under the new kind's key; a member of the old
  kind under the document's key is left as it is); `Poll.lean:214` (`unheld` keeps it, since the tab
  still holds that key).
- **Scenario (read)**: a project's `lean-toolchain` is edited to a foreign toolchain while its tabs
  are open (or `IDEIL_EVAL_GUARD=external` and an `#eval` is typed); the next switch to such a tab
  creates the external engine; the tab's supervised worker stays kept and parked until the tab
  closes, counted in the memory total.
- **Direction**: on a switch, close a member of another kind under the document's key.

### A6 (P3, EN8) The references task reads the UI thread's state

- **Where**: `Ideil/UI/EngineBridge/Requests.lean:191` (and `:177` on the external route): the
  background task reads `br.loc` (`Local`, "only touched by the UI thread") for `sentLines`.
- **Scenario (read)**: a tab switch or an edit between the start of the request and that read gives
  the lines of another document or text; the identifier is then looked up against the wrong line
  (no rows, or another declaration's rows).
- **Direction**: pass `loc.sentLines` into `startNav` from `poll`, where the request starts.

### A7 (P3, FE16) Workspace symbols compare path strings; an edited file can answer with old lines

- **Where**: `Ideil/Project/WorkspaceSymbols.lean:345` (`skip.contains f.source.toString`),
  `Ideil/UI/RunSymbols.lean:60-63` (`wsLive` takes `d.doc.path` as the tab holds it, and only when the
  tab's outline was computed), `RunSymbols.lean:91` (`==` on paths).
- **Scenario (read)**: a tab opened with a relative path or as `/private/tmp/…` keeps the index's
  build-time rows next to its live ones; with the outline section and breadcrumbs hidden, an edited
  open file has no outline, so the index's old positions are used, unmarked.
- **Direction**: compare canonical paths; ask for the outline of open edited files when the picker
  opens, or mark index rows of files that changed since their build.

### A8 (P3, FE15/FE16) A large pasted query costs its full length for every row ranked on the UI thread

- **Where**: `Ideil/UI/FuzzyScore.lean:107-108` (`pattern.toList.take maxLen`: the whole query is
  made a list before the 128-character cut), `Ideil/UI/QuickPick.lean:233-236` (`symbolScore? q` per
  row, which prepares the query again each time), `Ideil/UI/Fuzzy.lean:51-52` (`query.toList.map` per
  candidate).
- **Scenario (read)**: a paste of a few hundred kilobytes into Go to File or `#` repeats that
  conversion for every file or row on each keystroke, on the UI thread.
- **Direction**: cut the query once per refresh (VS Code scores at most 128 characters) and prepare
  it once.

## Claims of the status files

Confirmed by running (QA copy at `1e100b1b`, scratch HOME, no downloads):

- EN6: `ideil-engine-test --document-pool`: 27 passed, 0 failed (22 at the package's hand-back; the
  latencies became checks of their own since).
- EN7 and BP7: `ideil-engine-test --lake-setup`: 38 passed, 0 failed.
- The engine-unit suite as a whole: 580 passed, 0 failed (run once by mistake, without a selector and
  outside the scratch HOME; nothing in `~/.config/ideil` or `~/Library/Caches/ideil` changed, no
  crash dump, no process left).
- FE15, FE16, EN8, TX9, BP7: `ideil-gui-test` units `FindReferences.run`, `SearchScaleTests.run`,
  `AttrMath.run`, `WorkspaceSymbols.run`, `CodeSiteUi.run` (BlueprintFolders): 222 passed, 0 failed.
- The FX11 lead (scenario 95): reproduced and explained (A4).

Confirmed by reading:

- EN5b: every Lake run of the record and the check behind it sits below `createEngine`'s gate or
  behind `engineAllowed` (`switchOp`'s recheck); a late verdict for an engine that moved on is ignored;
  a late restart drops the old engine's answers like a switch. No new stale success: a fast start with
  stale `.olean`s gets the same "imports not built" warning as the full lookup did, only later.
- EN7: the options and plugins reach the engines only from `setup-file`, after trust; `elabOpts`
  matches the server's (`Elab.async` set unless set, `Elab.inServer`).
- EN5/EN7 measurement script: the `leansrv` baseline is what it says (Lean's command-line frontend
  also sets `Elab.async` unless set, as the server does); `/usr/bin/time -l` reports the peak of the
  largest reaped process (lean under lake, the worker under the engine), so the RSS ratios compare
  like with like; the engine's CPU includes its Lake lookup, as the decision says; diagnostics are
  compared by position and severity only, as documented. EN6's "status bar = ps" compares the sum of
  `ps` samples with `ps` itself: it checks the sum and the display, not the memory measure.
- EN8/FE16: both `.ilean` walks go through `Tree.walkWith`, capped at 200,000 files and 64 levels; the
  package listing is one level; malformed or half-written files are skipped; the reader and the index
  run off the UI thread; names shown in the terminal pass `Screen.safeChar`.
- FE15: batches arrive before their job's answer; a superseded search's batches and answer are
  dropped by id; the 20,000 cap is enforced in the job and again in `addBatch`.
- BP7: the default-target reader never runs Lake and is reached only after trust; the blueprint
  classification only reads files, with bounded listings and a size cap; the failed build's quoted
  line is cleaned and cut.
- TX9: string literals are skipped before comment openers are looked for inside `@[…]`; the
  `.attribute 0` state cannot loop; spans stay in codepoints.

Not confirmed:

- Every timing and memory number (EN5's campaigns, EN5b's start times, EN6's 20-file memory and
  switch times, EN7's large-file parity, EN8's 74-127 ms, FE15's first-hit, FE16's load and query
  times): no timing run in a review on a shared machine.
- The GUI evidence (`docs/qa/round8/…`) and the gate results (`qa.sh --quick`, the light gate): not
  re-run (not allowed here).
- FE16's external engine checks (`--external`, the beam and old-toolchain lanes) and EN5b's probe.
- FX-TR2c's gate itself at `2afb5fbd`: read only; the copy I ran predates it.

## Not covered

- The auto-blueprint's use of the `.ilean` reader; FE16's port of VS Code's score against the bundle
  (22,558 pairs); the external engine's `workspace/symbol` and references code; EN7's Mach-O check in
  `Embedded/Plugins.lean`; the pixel painters (stale marks in `PxPanelList`); the regular-expression
  step budget of `Search.inLinesCut`; the pool's interplay with sessions and recovery copies; the
  outline merge beyond what the lead needed.
