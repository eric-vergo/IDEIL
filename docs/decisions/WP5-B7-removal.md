# WP5-B7: removing the non-HTML blueprint (what went, what stayed, the Work Queue entry point)

2026-11-09, B7. Spec: `docs/PLAN-5.md` §B7. Status: `docs/status/WP5-B7.md`.

## Removed

- The reader tab: `DocKind.blueprint`, `Ideil/UI/{Blueprint,BlueprintSite,RunBlueprintDoc}.lean`,
  `Ideil/Project/{Blueprint,Html}.lean` (the site reader and the HTML tokenizer), `AppJob.readBlueprint`
  / `AppMsg.blueprintRead`, `BlueprintState.page?`, `BlueprintPending.tab`, `RunBlueprint.openBlueprint`
  / `readSite` / `rootOf`, the reader's keys / mouse / pointer / re-layout hooks, its draw code in
  `View.lean` (`drawBlueprint`, the card decos), `Blueprint ▸ Open Reader` (`blueprintOpenReader`).
- The native work queue: `Ideil/UI/WorkQueue.lean`, its half of `RunSorries.lean`, `PanelTab.workQueue`
  and the `wq*` panel fields, `State.workQueue`, `workQueueRefresh`, the panel menu's Work Queue row.
- Tests: `LeanTests/B2Blueprint.lean`, the work-queue / reader / `Html.parse` checks of `B5Sorries`,
  `F2Round4`, `FRound4`; scenarios `88_blueprint_reader`, `90_work_queue`; GUI scripts
  `blueprint_reader_mouse.txt`, `work_queue_mouse.txt` and their gui-smoke blocks; the PURITY row of
  `Project/Blueprint.lean` (`IO.FS.realPath`).
- The toolbar `Lean` on a page that is not a `lean:` link used the reader's site to map the page's
  anchor to a declaration (upstream-built sites). It now says to use a node's Lean link: forked sites
  have one per declaration; keeping the lookup would have kept the manifest reader for a fallback of a
  fallback.

## Kept

Sorry tracker; blueprint detection, Build / Build and Serve / Stop / Cancel and the status item; the web
tab, Open / Open in Web View / Open in Browser, jumps, Reveal in Blueprint; the terminal viewer.
`State.bpRoot` and `declFoundMsg` moved from `RunBlueprintDoc` into `RunWebJump` (B8's jumps use them).
`tests/fixtures/blueprint/` stays (B1's build tests, B8's manifest fallback, scenarios 96 / 98).

## Reveal's manifest fallback

`Ideil/Project/BlueprintManifest.lean` (~65 lines): the statement entries of
`-verso-data/blueprint-manifest.json`, their `codeData` names (external `canonical`/`written`, literate
`name`) and `href`. It returns the node's **own page** (`Ch/Sub/index.html`), where round 4 returned
the chapter's top page; on html-multi sites a node in a sub-section lives on the sub-page, so the
anchor now resolves there.

## The Work Queue entry point → "Blueprint: Ready to Prove"

The command keeps its constructor (`blueprintWorkQueue`, so sessions/MRU/keymaps keep working) and is
retitled **Blueprint: Ready to Prove**; the Blueprint menu row is **Ready to Prove** (same place, before
Sorry Tracker). It asks `AppJob.findReadyPage outDir` (`BlueprintAnchors.readyPage`: the page whose
markup has `class="bp_work_queue"`, the fork's `{blueprint_work_queue}` block; `Ready-to-Prove/index.html`
is tried first, then every page) and opens the site there like Reveal does (web tab / served first /
terminal viewer / browser). Without the page (upstream verso-blueprint, or a blueprint that does not use
`{blueprint_work_queue}`): the message *"This blueprint has no Ready to Prove page (sites built with the
verso-blueprint fork have one when the blueprint uses {blueprint_work_queue})"*. Not built: *"No built
blueprint yet (Blueprint: Build)"*. The row stays enabled (the menus have no per-state disabling; a
message is what every other blueprint command does without a site).

Why not hide the row on sites without the page: deciding needs a scan of the built site; the menu is
static. Why not build first: Reveal does not either, and a build can take minutes.
