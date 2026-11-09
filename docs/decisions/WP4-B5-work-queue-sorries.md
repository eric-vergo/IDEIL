# WP4-B5: blueprint work queue + project-wide sorry tracker — deviations and choices

Package B5 of round 4 (`docs/PLAN-4.md`, "B5 work queue + sorry tracker"; design notes
`docs/plan4/b-blueprint-web-tools.md` §6). Status: `docs/status/WP4-B5.md`. What differs from the
plan's wording, and why.

## 1. Sorry rows read `? <rel>:<line>:<col>  <decl>` (glyph first)

The design notes sketched `rel/path:line  decl  ?`. The rows lead with the `?` glyph instead (the
gutter's sorry mark and the status item `? N sorries` use the same glyph), so the Sorries and the
Work Queue tabs share one row grammar (glyph, place, what) and one colour rule
(`Panel.glyphStyle`: `?` warning, `○` dim, `✓` added). The column is included (1-based, as the
status bar), because a `by` block often holds several `sorry` on nearby lines and the jump lands on
the exact one. An engine-only row (a declaration the engine marks `sorry` with no textual hit, e.g. a
`sorry` hidden in a macro) ends in `(engine)`.

## 2. `SorryHit` gained a `decl` field

The plan pins `SorryHit {path line col text}`. The row needs the enclosing declaration's name, which
only the file's lines give (`Sorries.declBefore`), and a disk hit does not carry the file; so the
scan computes it and the hit carries `decl : String := ""` as a fifth field (append-only; `text` is
still the line). The alternative, re-reading the files in the reducer, is not pure.

## 3. One extra command: `workQueueRefresh`

The Sorries tab's `[Refresh]` runs `sorryTracker` itself (the command always re-scans). The Work
Queue's `[Refresh]` must re-read the site even when a site is in hand, which `blueprintWorkQueue`
does not (site loaded → list), so the button runs `workQueueRefresh` (`Blueprint: Refresh Work
Queue`; `noMru`, as the other panel-button commands). Palette titles pinned by the plan are
unchanged.

## 4. Work-queue glyphs: `○` for not started, `?` for a sorry

The plan wrote `○ statement … needs: a, b` / `? proof …`. A proof row is `○ proof …` when the proof
is `ready` (nothing written yet) and `? proof …` when it is `incomplete` (a `sorry`), matching the
reader's `BpStatus` glyphs (`○` missing, `?` sorry); statements ready to formalize are `○`. The
queue order is statements first, then proofs ready to start, then the incomplete ones, each group in
site order. `needs:` lists the labels of the statement's `uses`. `AuditRow.ok` is `true` on the
proof-ready rows only (unused by the drawing, kept for a later filter). The rows live in
`Ideil/UI/WorkQueue.lean` (namespace `WorkQueue`: `items`, `rows site root`, `labels`); the plan's
name `Blueprint.workQueueRows site` is an `abbrev` of `rows`. The root is a parameter because the
manifest writes project-relative paths (`A.lean`), which the reducer resolves through `bpRoot`.

## 5. The status item shows the buffers' count at once

"Hidden when 0 and never scanned": the item appears as soon as the tracker has rows, which the open
buffers give before the first disk scan answers (`? 3 sorries` right after `Lean: Sorry Tracker` on a
project with three open sorries), and `? 0 sorries` only after a scan found none. The plain bar's
part (` | ? N sorries`) sits after the git part and is dropped before it when the bar is narrow.

## 6. B2's `blueprintRead` arm is wrapped, not duplicated

A read for the queue must not open the reader tab. `Update.updateCore`'s `.app (.blueprintRead r)`
arm now calls `State.blueprintReadMsgB5`, which consumes the answer when `workQueue.pendingRead` is
set (fills the queue, keeps `blueprint.page?`), refreshes the queue's rows when it is in use, and
otherwise calls B2's `blueprintReadMsg` (the same wrapping B2 did to B3's `webMsg`). The Work
Queue's "read first" and "build first" paths reuse `RunBlueprint.readSite` / `startBuild`; the
build-end refresh is the `b5Kick` hook (`wasBuilding → !building ∧ exit 0`), which skips its read
when B2's `pendingOpen.tab` fires in the same update (that answer refreshes the queue too).

## 7. A list tab under a button row

`Panel.draw` and `p4Mouse` assumed list rows start at body row 0; the Work Queue and Sorries tabs
are the first list tabs with a button row, so both now offset the rows by `Panel.buttonRows`
(`top := rc.y + 1 + bRows`). The other list tabs have no buttons and draw as before. A click on the
button row beside the button only focuses the panel. One click on a Work Queue / Sorries row jumps
(as the Search tab), since the rows have no other use.

## 8. A row without a located declaration goes through a flag

`RunPanel.panelListEnter` (Enter, clicks, the context menu's `panelJump`) cannot import the reader
(`RunBlueprintDoc` sits above `RunPanel`), so `wqJump` jumps directly when the row has a location
and otherwise sets `workQueue.gotoLabel?`; the `b5Kick` hook, which runs after every update and lives
in `RunSorries` (above the reader), opens the reader (`openBlueprintDoc`) and `bpGotoLabel`s the
card. One hook line in `State.update` (after `comparatorKick`) carries the tracker's re-scan on save
/ F5, the queue's build-end read and this jump.

## 9. Layering: `Project/Search.lean` imports `Ideil.UI.Sorries`

The scanner (`Sorries.scanLines`) and `declBefore` are shared by the disk scan (IO, Project side)
and the buffer re-scan (pure, UI side); they live on the UI side so the reducer stays free of
`Ideil.Project`, and the Project side imports them (it already imported `Ideil.UI.Search`).
`Sorries.declName?` repeats B2's `Project.Search.declaredName?` keyword logic rather than importing
it upward; the two may be unified later on the UI side.

## 10. Scanner semantics vs `grep -rnw sorry`

A hit is the word `sorry` delimited by non-identifier characters in Lean's sense
(`Search.isIdentChar`: `sorry'`, `sorry₁` are not hits, `.sorry` and `(sorry)` are), outside `--`
line comments, `"…"` strings (escapes honoured), character literals, and `/- -/` block comments
(nested; doc comments `/-- -/` and `/-! -/` included; the comment state carries over lines). `grep
-w` differs on `sorry'` only (it counts it). On the Rokicki copy both say 1
(`Comparator/Challenge.lean:26`). The scan walks `Tree.walk` (`.lake`, `.git`, hidden files skipped),
`.lean` files only, 2 MB per file, at most 5000 hits, on a job thread; files are read through
`Ideil.Rt.IO` (no new runtime-IO site; `docs/PURITY.md` unchanged).
