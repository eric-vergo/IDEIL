# WP4-B2 status: blueprint reader tab (both shells)

Branch `wt-b2` (worktree `/Users/eric/Github/IDEIL-wt-b2`, from `claude/ideil-research-scope-az6yia` at
f06bba2; main merged at 12f5443). Decision file: `docs/decisions/WP4-B2-blueprint-reader.md`.

## Acceptance (2026-11-09, on the branch tip merged with `claude/ideil-research-scope-az6yia`)

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully (344 jobs; + ideil-test / ideil-engine-test / ideil-gui: 375). |
| `lake exe ideil-test` | unit: 1074 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 1085 passed, 0 failed (B2Blueprint: 100 checks; B1Blueprint / B3Web: two expectations updated to the reader) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `bash scripts/purity-check.sh` | purity-check: PASS (no new C, no new runtime-IO sites) |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME by ideil-test, ideil-gui-test, ideil-engine-test (exit 0 ×3) |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 188 tests in 464.8 s, failures=1, skipped=3 (the three Mathlib tests: no preflight Mathlib checkout; the failure is `test_crash.test_sighup_restores_tty_and_recovers`, "app did not die", not touched by B2 and load-sensitive: re-run alone 4× → OK each time, incl. 3× in a row after the suite). `88_blueprint_reader` and `test_b1` (updated) pass in the suite and alone. |
| `bash scripts/gui-smoke.sh` | gui-smoke: PASS (r14 `blueprint_reader_mouse.txt`: 5 shots, the fixture site survived the `[Rebuild]`, no fake process left) |
| `bash scripts/gui-regress.sh` | gui-regress: PASS (idle-cpu 20 ms in 10 s, 0 %) |
| `bash scripts/bundle-app.sh --test` | document: PASS, argv: PASS, worker: PASS, bundle-app: OK |
| `bash scripts/mac-menu-check.sh` | blocked: macOS Automation permission pending (deferred to QA-2); no menu change in B2 anyway |

Mouse-only proof: `tests/gui/blueprint_reader_mouse.txt` (gui-smoke r14, 140×40, the fake toolchain of
`tests/fixtures/blueprint/mkproj.sh` with `tests/fixtures/blueprint/_out` copied in): the status item
`▤ blueprint` → the contents page (shot `blueprint_reader_toc.png`), the `▸ Chapter A` row → the
chapter with its two cards (`…_chapter.png`), the `▾` of the theorem card → folded (`…_folded.png`)
and back, the `uses: Theorem 1.1` link of the lemma card → the cursor on the theorem's card
(`…_uses.png`), the wheel, `◀ Contents`, `[Rebuild]` → the fake `vbp build` runs and the same tab
re-reads the site (`…_rebuilt.png`: the contents again, the Build panel with the fake error). Cells
pinned by `LeanTests/B2Blueprint.lean` (`statusCell` (21, 39), `chapterCell` (37, 8), `foldCell`
(35, 11), `usesCell` (85, 17), `backCell` (36, 3), `rebuildCell` (35, 6)).

## Real output (the Rokicki blueprint, `/tmp/rok4`)

`lake exe vbp build` in `/tmp/rok4` (VersoBlueprint a1cf706 for Lean 4.34.1, manifest schema **9**,
186 previews: 58 statement blocks, 46 proofs, 82 Lean-decl previews; 9 chapters incl. `Dependency
Graph` and `Blueprint Summary`; 58 nodes, all `formalized`) took ~16 minutes the first time (Verso
and the blueprint library compiled). Terminal check through the pty harness
(`.lake/build/bin/ideil /tmp/rok4/blueprint/README.md`, 160×50, embedded engine; script kept out of
the repo): `Blueprint: Open` read the site and opened the tab in 1.1 s; the contents page lists the
nine chapters with their node counts (`▸ Chapter 2  Rokicki's constant  (10 nodes, ✓ 10 ? 0 ○ 0)`,
unnumbered `▸ Dependency Graph`, `▸ Blueprint Summary`); every chapter was opened and paged to its
end (92–184 screen rows each, 123 card headings in all), and no row matched the leak patterns
(`Loading preview`, `Reverse dependency`, `bp_`, raw tags, `&amp;`, raw `\frac`/`\sum`): the
sub-section pages (`5.1 The character` … `5.4`) follow their chapter, math reads as `qₖ = pₖ₊₂`,
`∑ₚ χ(p) p⁻ˢ`, `L(s, χ) = exp(…)` on its own line, `(mod 4)`; Left on `Lemma 2.3 (odd_prime_mod_four)`
folded the card (`▸`), Right unfolded it; Ctrl-F `RokickiConstant.oddPrime_mod_four`, Esc, Enter
opened `RokickiConstant/Defs.lean` at `Ln 147` = `theorem oddPrime_mod_four …` (the manifest's
`selectionRange`, no engine needed). Parser fixes made on the real output: `</div>` closed the
*outermost* open element (the relation panels leaked into the page), math is `<code
class="bp_math">` not `<span>`, heading extras / relation panels / permalink / `narrow-only`
duplicates dropped, code panels skipped, `1.&nbsp;Introduction` (NBSP) split for the chapter
number. Not checked here (no display automation): the GUI on the real site, the web window's
`Lean` button (`jumpFromUrl` is unit-tested on the fixture anchors).

## Notes

* No new `Command`s, keys or menu items: the reader is reached through B1's `Blueprint: Open`
  (palette, Blueprint menu, the status item) and acts through its rows (`[Rebuild] [Open in Web
  View] [Open in Browser]`, chapter rows, cards); F5 on the tab rebuilds (and re-reads), Esc closes.
* Hot spots touched (one block each, marked `B2`): `State.lean` (`AppJob`, `BlueprintState.page?`,
  the infoview gating line), `AppMsg.lean`, `Diff.lean` (`DocKind.blueprint`), `Update.lean` (key
  chain, mouse chain, two `.app` arms, the `webEvent` arm now `webMsgB2`, `blueprintKick`),
  `View.lean` (`drawBlueprint`, one dispatch line, one decorations line, the cursor line),
  `App.lean` (two job arms + import), `Run.lean` (import), `IdeilGui/Loop.lean` (`shapeAt`),
  `RunMenu.lean` (tab menu Close only), `Chrome.lean` (breadcrumbs), `RunCore.lean` (infoview
  message), `RunBlueprint.lean` (`readSite`, `rootOf`), `lakefile.lean` (`B2Tests`),
  `LeanTests/Gui.lean`, `scripts/gui-smoke.sh` (r14), `tests/fixtures/blueprint/{A.lean,
  fake-lake.sh}`, `LeanTests/BlueprintBuild.lean` / `B3Web.lean` (two expectations that named the
  B1 placeholder message / the B3 stub). `docs/PURITY.md` unchanged (no C, no new runtime-IO
  sites: `Project/Blueprint.lean` reads through `Ideil.Rt.IO`; `Lean.Data.Json` is not runtime IO).

## For B5 (work queue)

* The site is `s.blueprint.page?.map (·.site)` once the reader read it (`AppJob.readBlueprint root
  outDir` → `AppMsg.blueprintRead`; `RunBlueprint.readSite s` emits the job, `State.blueprintReadMsg`
  installs the page). Every `BpNode` carries `statementStatus` / `proofStatus` (the graph's strings:
  `blocked | ready | formalized | mathlib`, `none | ready | incomplete | formalized |
  formalizedWithAncestors`), `status : BpStatus`, `uses : Array (label × title)`, `title`
  (`Lemma 2.3`), `kind`, `label`, `chapter`, `anchor`, and `decls : Array BpDecl {name status path?
  line?}` (`line?` 0-based; `path?` may be relative: `State.bpAbs`). The first located declaration is
  `n.decls.find? (fun d => d.path?.isSome && d.line?.isSome)`; `State.bpGotoLean d` jumps (location
  known → `gotoLocation`; else `AppJob.findDecl`). `State.bpGotoLabel label` opens the card in the
  reader. `readSite` needs `_out`: without it `RunBlueprint.openBlueprint` builds first
  (`pendingOpen.tab`); B5 can set `pendingOpen.tab` the same way and consume `blueprintRead`.

## Open items for QA-2

* GUI real-input check of the reader on `/tmp/rok4` (mouse on the cards, `Lean:` jumps, the web
  `Lean` button → `jumpFromUrl`) once macOS Automation is granted; the terminal check above ran.
* The Blueprint Summary / Dependency Graph pages are JavaScript pages: the reader shows their static
  text only (summary cards without separators, the graph legend). Could be hidden or summarised.
* Prose `<details>` and non-node boxes fold with ids from 100000 per page; a page whose prose
  changes between builds keeps stale ids in `collapsed` (harmless: they refer to nothing).
