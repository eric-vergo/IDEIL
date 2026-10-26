# WP3-U7: side-by-side diff view and the Comparator audit

## Decision

- **Pure diff** `Ideil/Edit/Diff.lean` (namespace `Ideil.Edit`): `RowKind | equal | added |
  removed | changed`, `DiffRow {left right : Option Nat; kind}` (0-based lines),
  `Diff.diffWith a b (cap := 4_000_000) : DiffResult {rows truncated}`, `Diff.diffLines a b cap :
  Array DiffRow` (= `(diffWith …).rows`), `Diff.hunks : Array DiffRow → Array Diff.Hunk {start
  stop}` (runs of non-equal rows). The common prefix and suffix are stripped; the middle is
  aligned by an LCS when `n * m ≤ cap`: line hashes first, a `ByteArray` direction table of
  `n * m` bytes and one rolling row of lengths (so the 4 M cap means at most 4 MB of table),
  then a forward walk. Above the cap the middle is aligned positionally (line `i` against line
  `i`) and `truncated` is set (the tab's message says `too large to align, compared line by
  line`). `pairChanged` turns the removed and added rows of each non-equal run into `changed`
  rows in order; the unpaired rest stays removed / added.
- **Diff document** (`Ideil/UI/Diff.lean`): `DiffData {leftTitle rightTitle left right rows
  truncated}`, `DocKind | text | diff (d) | themeEditor` (the last for U10b) on `EditorDoc.kind`
  (default `.text`). `State.openDiffDoc d path title msg?` (`Ideil/UI/RunDiff.lean`) pushes (or
  refreshes, by `path`) a tab with `readOnly := true`, `buf := Buffer.ofLines d.bufferLines` (the
  right-hand line of every row, `""` where the right has none), `gitHunks := some #[]`, emits
  `Cmd.docSwitched`. Its `doc.path` is a pseudo path `<right file> ⇄ <left title>` (never a real
  file, so `openDoc` / `openFile` never confuse it with the file's own tab); `displayName` is the
  label (`a.lean ⇄ HEAD`, `a.lean ⇄ b.lean`, `Challenge.lean ⇄ Solution.lean`). A diff tab's
  label may take 40 cells (others 24).
- **Rendering** `View.drawDiffRow scr s l d r` (`drawEditor` dispatches on `cur.kind`): the text
  area splits at `w / 2`: the left line (whole half on `Theme.diffRemovedBg` for removed /
  changed rows), a dim `│`, the right line (on `Theme.diffAddedBg` for added / changed rows);
  `scrollCol` applies to both halves, `»` marks a cut line. The gutter shows the right-hand line
  number and a dim `-` / `+` / `~` in the marker cell. The cursor is drawn in the right half.
  No syntax colours in diff tabs (plain editor fg).
- **Engine**: a diff tab is read-only, and the bridge's `noEngineFor` already gives read-only tabs
  no engine (no text is ever sent; the status bar reads `engine: - (read-only)`). No change to
  `EngineBridge.lean` was needed (not even the audit arm).
- **Keys**: Esc in the editor of a diff tab closes it at once (`Update.baseKey`; the find bar,
  popups and overlays take Esc first). Edits are refused (read-only), Save says so (F-1 rule),
  the tab's context menu is Close only (`RunMenu`, `forTab` cut to its first item).
- **Git: Diff with HEAD** (`gitDiffHead`, palette, macOS Go menu): `State.gitRoot?` (U6) →
  `AppJob.gitShow root (absolute path)` → `AppMsg.gitShown path text?` (new arm, `diffMsg`, before
  `gitMsg` in `Update.updateCore`): left = HEAD's text (`textLines`: CRLF and the final newline as
  `Document.parse`), right = the buffer (unsaved edits included). `none` → `No HEAD version of
  this file`; git off / not a repository → `Git is off …` / `Not in a git repository`.
- **Compare: Active File with…** (`compareWith`): `State.compareFrom? := some <active abs path>`,
  quick open (files mode) titled `Compare a.lean with… (Enter picks, Esc cancels)`. Enter
  (`quickPickAccept` → `compareAccept?`): an open tab is diffed at once (its buffer); a scanned
  file goes through the new `AppJob.readFile p` → `AppMsg.fileRead p text?` (`Ideil.Rt.IO.readFile`
  on a job thread; no `IO.FS`). Left = the active file, right = the picked one. Esc in the pick
  clears `compareFrom?`.
- **Comparator: Audit Challenge vs Solution** (`comparatorAudit`):
  - pair: the active file is `Challenge.lean` / `Solution.lean` → its sibling; else the first
    `…/Challenge.lean` of `s.scan` with `Solution.lean` in the same directory; no scan yet →
    the scan is started and the message says to run it again; none → a message.
  - `State.comparator? : ComparatorRun`, driven by `comparatorKick` after every event (in
    `State.update`, after `gitKick`): open the missing files (`Cmd.openFile`, once; still missing
    on the next event → `Comparator: could not open …`), then for the Challenge and then the
    Solution: make it active (`switchTab`, `docSwitched`), put `NavKind.audit` (`auto := true`) in
    `navReq?` in the same step (the bridge follows the switch before its poll), wait for
    `EditorDoc.audit` with that id (E1b stores it doc-level), cache it in
    `State.auditCache : Array AuditCacheEntry {path version decls}` (`version` = `hash` of the
    buffer lines). Another request taking the `navReq?` slot (a hover) → asked again.
  - Done: `Comparator.compare chal sol solPath` → `PanelState.setList .audit rows` (Audit tab,
    panel shown), the verdict as the message, back to the starting tab, then the diff tab (left =
    Challenge, right = Solution). A second audit of unchanged texts uses the cache only.
  - Engine unavailable: label `external …` (before or after asking: an empty answer with that
    label) → `Comparator: Audit needs the embedded or supervised engine (project toolchain
    differs)`; `engine: off` → `… (the engine is off)`; a read-only target → `… is read-only (no
    engine)`. In each case the diff still opens.
- **Verdict** (`Comparator.compare`, pure): every Challenge declaration is looked up in the
  Solution by name (`Comparator.key`: a leading `«` and an `_external:<uri>` suffix of generated
  instance names are cut, since the URI differs per file). Reasons, first that applies: missing
  (with `renamed to X?` when an unnamed Solution declaration of the same kind has the same type),
  `type differs: <solution type>` (`typeText` compared verbatim), `uses sorry` (`hasSorry`, which
  is transitive in E1b's audit), `extra axioms: …` (anything beyond `propext`,
  `Classical.choice`, `Quot.sound`; `sorryAx` is reported as a sorry). Solution-only declarations
  are `helper` rows, checked for sorry and extra axioms. Rows: `name  kind  line  ✓` / `✗ reason`
  (line 1-based in the Solution; Enter jumps there). Verdict `✓ Solution matches: N declarations,
  0 sorry, axioms of <main>: <its axioms in the Solution>` (main = the Challenge's last theorem)
  or `✗ Solution differs: missing: …; type mismatch: …; K sorry (…); extra axioms: ax (in d)`.
- **Panel**: `PanelTab.audit` after Search; listed (and reachable by Left/Right) only once an
  audit was made, like Search; rows in `gitAdded` (✓) / error (✗) colours, the verdict bold.
- **Theme**: `Theme.diffAddedBg` / `diffRemovedBg` (Dark+ `#373D29` / `#4B1818`, 16 colours green
  / red), mapped from the U10a slots `git.diffAddedBg` / `git.diffRemovedBg` in `Theme.ofSpec`;
  `themeDiff` (unit) compares them.

## Deviations

- `diffLines` returns `Array DiffRow` as pinned; the `truncated` flag comes from `diffWith`
  (`DiffResult`). `Diff.Hunk` is in `Ideil.Edit.Diff` (U6 has `Ideil.UI.Hunk`).
- "else a quick pick" for the pair is not built: with no pair in the active directory or the
  scan, the audit says so (one pair per workspace is the expected layout).
- Scenarios `69_diff_view` and `70_comparator_audit` (plan said 55; first free ≥ 69). Scenario 70
  fixes the sorry with `sed` and audits in a second app run.
- Definitions are compared by type only (a changed body with the same type passes); real
  Comparator also pins definition values.
- No synced-scroll pair of buffers: one buffer, rows aligned, so scrolling is synced by
  construction. No `⋯ N identical lines` folding (optional in the brief).

## Tests

Unit `DiffT` (`LeanTests/Unit.lean`): `diffLines` empty/empty, empty left, empty right,
identical, all changed, insertions, changed pairing (incl. 2 removed + 1 added), over the cap →
positional + `truncated`, `hunks`; a diff tab: read-only, buffer = right lines, Down, rendering
(`diffRemovedBg` left, `│`, `diffAddedBg` right, gutter number and `~`), Esc closes without a
prompt; `gitShown` → tab `a.lean ⇄ HEAD`, `none` → message; compare flow (quick open, readFile,
fileRead → `a.lean ⇄ b.lean`, Esc clears); verdicts: match, type mismatch, missing, renamed,
extra axiom, sorry, helper sorry, instance key; the audit flow with simulated engine answers
(switch, request, cache, verdict in the Audit tab, diff opened, Enter jumps into the Solution,
second run from cache), external-engine message; pair from the scan / active file; titles; theme
colours. Pty `69_diff_view`, `70_comparator_audit`. `tests/engine/run.sh`: `comparator/*.audit`
under embedded and supervised (+2 `expect_line`s).
