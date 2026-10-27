<!-- Round 4 design notes, written by the planning agents on 2026-10-27; PLAN-4.md is the contract and wins where they differ. -->

I have everything I need. Here is the plan.

# IDEIL round 4, part B: Blueprint, web view, docs, work queue, sorry tracker, scratchpad

## 0. Facts verified during exploration (beyond the brief)

**VersoBlueprint manifest schema** (`.lake/packages/VersoBlueprint/src/VersoBlueprint/PreviewManifest.lean:916-1046`, `Vbp.lean:60-160`, `Graph.lean:25-40, 267-312`, `Data.lean:60-105, 162-300, 535-547`, `Informal/Block/Model.lean:83-180, 216-243`), written as `(toJson files.manifest).compress` to `html-multi/-verso-data/blueprint-manifest.json`:

```
File { vbpInternalSchemaVersion : Nat (=10 on 4.35), previews : Array Entry, groups : Array GroupRelation,
       graphs : Array GraphData, sourceDocuments : Array SourceDocument }
Entry (extends BlockMetadata) {
  key : String                       -- "<label>--statement" | "<label>--proof" (PreviewCache.key)
  targetKind, facet : "statement"|"proof", label : Name, authoredLabel : String,
  kind : Option NodeKind             -- "definition"|"proposition"|"lemma"|"theorem"|"corollary"
  title, displayCaption?, displayLabel?, href? : String   -- href = "<chapterDir>/#<anchor>"
  parent? : Name, parentTitle?, statementUses/proofUses : Array UseRef {label, origin, intent},
  uses/usedBy : Array RelatedEntry {label, title, href?, previewKey?, dependencies},
  sourceLocation : { ok : Bool, location? : { path : String, range : LSP range {start{line,character},end{..}}, href? }, error? }
  codeData? : { literateDeclarations : { definedDefs, definedTheorems : Array CodeDeclData {name, provedStatus, sourceLocation} },
                externalDecls : Array ExternalRef {written, canonical : Name, origin, present : Bool, provedStatus} }
  foldProofBlock, foldCodeBlock : Bool, tags, owner…, priority?, effort?, prUrl?, issueUrl? }
ProvedStatus (Lean inductive JSON encoding): "proved" | "missing" | "axiomLike" | { incomplete : { knownSorry : Array SorryInfo, unverified : Array VerificationGap } }
GraphData { nodes : Array NodeData {label, title, displayLabel, kind?, parent?, href?, previewKey?, statementUses, proofUses,
            statementStatus : blocked|ready|formalized|mathlib, proofStatus : none|ready|incomplete|formalized|formalizedWithAncestors, warnings, visual}, edges, groups, … }
```
`blueprint-html-cache.json` = `{ entries : Array {key, html}, hoverDocs }` (statement/proof body fragments per key; no chapter prose). Chapter prose lives only in `html-multi/<chapterDir>/index.html`. The `vbp query work-queue` JSON is derived purely from the manifest (`File.workQueueItems`: queryable statement entries × graph node with an actionable status, fields `nextStep`, `statementStatus`, `proofStatus`). **Decision: B5 reads the manifest file directly; `vbp query` is not used** (needs the exe built; the file read gives the same facts). `--serve` runs an embedded python script as a *grandchild* of `lake exe vbp` printing `Preview URL: http://127.0.0.1:<port>/` (VbpMain.lean:405): cancel must kill descendants. Rokicki chapters declare `file := "<dir>"` (`blueprint/RokickiBlueprint/*.lean`), so chapter dirs are the href prefixes in the manifest.

**Block HTML** (`Informal/Block/Render.lean:743-774`): `div|details.bp_wrapper.bp_kind_<kind>_wrapper` > `div|summary.bp_heading` (title row: `span` caption + number) + `div.bp_content`; math `span.bp_math.inline|display` with TeX text (`Math.lean:34`); uses links are plain `<a href=… title=label>`.

**How tests fake `lake`**: nothing fakes it today. `Project.Build.start` runs `<binDir ws>/lake`, and `binDir` resolves `ELAN_HOME/toolchains/<elanDirName toolchain>/bin` when `bin/lean` exists (`Workspace.lean:101-120`). So a scenario sets `env ELAN_HOME=$TMP/elan`, writes `lean-toolchain` = `leanprover/lean4:v4.35.0` and creates `$TMP/elan/toolchains/leanprover--lean4---v4.35.0/bin/{lean,lake}` as shell scripts (`run` step), with `env IDEIL_ENGINE=off` (`Main.lean:45`). No `IDEIL_LAKE` knob needed; document it in the scenario README.

**Keys**: `Ctrl-D` is Duplicate Line (editor), `Ctrl-Shift-D` is free in `KeyMap.table`; Ctrl-C is Copy everywhere, so "cancel" cannot be Ctrl-C in the panel (use a `[Cancel]` button + command + Esc-free). `NavKind.tag` uses 0-8; next free tags 9 (docs) and 10 (scratch). `Cmd.build` is a nullary constructor used in matches (`App.lean:393`): additive `Cmd.blueprint op` is cheaper than changing it.

**Mouse rule (coordinator)**: every interaction also reachable by mouse/GUI control; each package has a mouse-only GUI script. Cross-package mechanisms: (a) a `Blueprint` macOS menu in `IdeilGui/Menu.lean`, (b) a clickable status item (`RunChrome.statusHit` + `Chrome.statusLeft`), (c) a generic **panel button row** (`Panel.buttonAt`), (d) clickable rows in list tabs (`p4Mouse` already jumps on click/double click), (e) context-menu entries (`ContextMenu.forText`), (f) reader-tab row actions (`RunBlueprint.press`), (g) the web window's own buttons.

## 1. Cross-cutting interface (shared by B1–B6)

Files: `Ideil/UI/Commands.lean` (append constructors + `all` + `title` + `guiOnly`), `Ideil/UI/KeyMap.lean` (one line each), `IdeilGui/Menu.lean` (new `("Blueprint", …)` menu between Go and Window; `scripts/mac-menu-check.sh` exact-bar list gains `Blueprint`), `Ideil/UI/Run.lean` (handlers list: `RunBlueprint.handle`, `RunScratch.handle`, `RunDocs.handle`, before `RunCore.handle`).

```lean
-- Commands.lean (append, in this order)
| blueprintBuild | blueprintServe | blueprintStop | blueprintOpen | blueprintOpenWeb
| blueprintOpenBrowser | blueprintWorkQueue | buildCancel          -- B1/B2/B3/B5
| closeWebView                                                    -- B3
| openDocs                                                        -- B4
| sorryTracker | scratchpad                                       -- B5/B6
-- titles: "Blueprint: Build", "Blueprint: Build and Serve", "Blueprint: Stop Server", "Blueprint: Open",
-- "Blueprint: Open in Web View", "Blueprint: Open in Browser", "Blueprint: Work Queue", "Build: Cancel",
-- "View: Close Web View", "Go: Open Documentation", "Lean: Sorry Tracker", "Lean: Scratchpad"
-- guiOnly: blueprintOpenWeb, closeWebView
```
Menu: `("Blueprint", #[c "Build" .blueprintBuild, c "Build and Serve" .blueprintServe, c "Stop Server" .blueprintStop, sep, c "Open" .blueprintOpen, c "Open in Web View" .blueprintOpenWeb, c "Open in Browser" .blueprintOpenBrowser, sep, c "Work Queue" .blueprintWorkQueue, c "Sorry Tracker" .sorryTracker, c "Scratchpad" .scratchpad])`; Go menu gains `c "Open Documentation" .openDocs`; View menu gains `c "Close Web View" .closeWebView`, `c "Cancel Build" .buildCancel`.

**Panel button row** (new, `Ideil/UI/Panel.lean`): `structure PanelButton where label : String; cmd : Command`; `def Panel.buttons : PanelTab → Array PanelButton` (`workQueue → [Refresh]`, `sorries → [Refresh]`, `scratch → [Run] [Clear] [History]`, others `#[]`); `def Panel.buttonAt (t : PanelTab) (col : Nat) : Option Command` (labels laid out from column 1 with two spaces between, each `[Label]`); drawn as body row 0 in `th.accent` when non-empty, list rows start at row 1. Hook: `RunPanel.p4Mouse` `| some .panel` arm: before the row maths, `if m.row == l.panel.y + 1 then (Panel.buttonAt tab (m.col - l.panel.x)).map (·.run s)`; `panelListSize/select/draw` offset by `Panel.buttons.size.min 1`. GUI pointer: `IdeilGui.shapeAt` `.panel` → `.pointingHand` over a button. Stub test in `GuiFeatures`: `cursor-shape pointing-hand` over `[Refresh]`.

## 2. B1 — Blueprint build + serve, build cancel (size M)

**Contract**
```lean
-- Ideil/Project/Build.lean (generalised; old `start ws args` kept as a thin wrapper)
inductive BuildKind | lake | blueprint | blueprintServe deriving Repr, BEq, Inhabited
structure Run where root; kind : BuildKind; lines; exitCode; startMs; endMs
  child? : Option Ideil.Rt.IO.Child        -- none when the spawn failed
  url : IO.Ref (Option String)             -- blueprintServe: the Preview URL once printed
def startWith (ws : Workspace) (kind : BuildKind) (sub : Array String) : IO Run   -- spawns `<binDir>/lake <sub>`
def start (ws) (args := #[]) : IO Run := startWith ws .lake (#["build", "--no-ansi"] ++ args)
def vbpArgs : BuildKind → Array String  -- .blueprint ↦ #["exe","vbp","build","--verbose"]; .blueprintServe ↦ … ++ #["--serve"]
def parsePreviewUrl? (line : String) : Option String       -- `Preview URL: http://127.0.0.1:8000/` → url
def isBlueprintProgress (line : String) : Bool             -- `Blueprint: starting|finished … in Nms`
def Run.cancel (r : Run) : IO Unit   -- descendants of child.pid (Rt.IO.descendants) + child: SIGTERM, 300 ms, SIGKILL (Rt.IO.killAll); sets exitCode 130, appends "cancelled"
def Run.snapshot : adds `url? : Option String` to Snapshot
-- Ideil/Project/Workspace.lean (append)
structure BlueprintInfo where root : FilePath; mainFile : FilePath; outDir : FilePath  -- root/_out/site/html-multi
def Workspace.blueprint? (w : Workspace) : IO (Option BlueprintInfo)  -- BlueprintMain.lean | VbpMain.lean | blueprint/ at root, or `"VersoBlueprint"` in lake-manifest.json
```
The pump (`pump`) also calls `parsePreviewUrl?` on each line and sets `r.url` (B1 keeps the serve process's lines in its own Run; the Build panel shows the server's lines only while it starts, see below).

```lean
-- Ideil/UI/State.lean (append-only blocks)
inductive BlueprintOp | build | serve | stop | cancelBuild deriving Repr, BEq, Inhabited
-- Cmd: | blueprint (op : BlueprintOp)                                   -- new arm, additive
structure BlueprintState where
  detected : Bool := false; url? : Option String := none; serving : Bool := false
  building : Bool := false; lastExit? : Option UInt32 := none; outExists : Bool := false
  page? : Option BlueprintPage := none      -- B2
  pendingOpen : Option (Bool × Bool) := none  -- B2: (openTab, openWeb) once the build/serve lands
-- State: blueprint : BlueprintState := {}
-- EngineUpdate: blueprint : Option BlueprintUpdate := none   where
structure BlueprintUpdate where detected? : Option Bool := none; url? : Option (Option String) := none
  serving? : Option Bool := none; building? : Option Bool := none; exit? : Option (Option UInt32) := none; outExists? : Option Bool := none
-- Ideil/UI/App.lean: Hooks gains  onBlueprint : State → BlueprintOp → IO Unit := fun _ _ => pure ()
-- runCmd: | .blueprint op => hooks.onBlueprint sh.st op
-- EngineBridge.Shared (append): blueprintInfo : IO.Ref (Option (Option Project.BlueprintInfo)); serve : IO.Ref (Option Project.Run)
-- EngineBridge: def onBlueprint (br) (s) : BlueprintOp → IO Unit  (build → startWith .blueprint into sh.build (single-flight with lake, same slot);
--   serve → startWith .blueprintServe into sh.serve (if none running); stop → serve.cancel; cancelBuild → build.cancel)
-- poll step 4c (append after the existing build block): detect once per workspace (blueprintInfo), mirror serve state
--   (url from r.url, serving := running) and `outExists` (Rt.IO.fileExists outDir/index.html, checked when a build finishes) into out.blueprint
-- onQuit: serve.cancel before killAll
```
Reducer `Ideil/UI/RunBlueprint.lean` (new): `State.blueprintBuild/Serve/Stop/CancelBuild`, `blueprintApply (u : BlueprintUpdate)` (called from `applyEngineUpdate`, one line), status item text `📘 blueprint` (GUI, `Chrome.statusLeft`) / ` | blueprint` (TUI `statusPlain`, dropped after git), `serving :8000` suffix while serving; click (`StatusHit.blueprint`) → `blueprintOpen`. Build panel: `BuildData.kind : BuildKind := .lake` (summary prefix `vbp build: …`; the header keys say `([Cancel] Esc hides)` and the Build tab gets a `[Cancel]` button while running via `Panel.buttons .build = [Cancel]` when `b.data.running`). Lines of a blueprint build pass through `Project.cleanLine`; `parseOutput` already catches `error: file:l:c:` lines from the Verso generator; `Blueprint: finished X in Nms` lines are shown dimmed (`BuildPanel.draw` style for `isBlueprintProgress`).

**Steps**: (1) Build.lean generalisation + cancel + URL parse; unit tests. (2) Workspace.blueprint?. (3) State/Cmd/Hooks/AppMsg additions, bridge `onBlueprint`, poll mirror, quit cleanup. (4) RunBlueprint commands + status item + panel Cancel button + menu/palette/KeyMap (`F7` stays lake; no new key, palette + menu). (5) Scenario + GUI script.

**Tests**: unit (`LeanTests/Unit.lean`, `BlueprintT`): `vbpArgs`, `parsePreviewUrl?` (with/without trailing slash, other port, non-matching line), `isBlueprintProgress`, `parseOutput` on a vbp error line, `Workspace.blueprint?` on a temp dir with each marker; reducer: `blueprintBuild` emits `Cmd.blueprint .build`, `blueprintApply` sets url and status text, `buildCancel` while not running says "No build running". Pty `tests/scenarios/78_blueprint_build.txt`: fake toolchain (above), fake `lake` prints `Blueprint: starting html-multi …`, an `error: Blueprint/X.lean:3:1: msg`, `Preview URL: http://127.0.0.1:8123/`, then `sleep 30`; `F1 blueprint build and serve` → `expect Build: vbp build`, `expect blueprint :8123` in the status bar, `Blueprint: Stop Server` → `expect_not :8123`, `Build: Cancel` on a long build → `expect cancelled`. GUI `tests/gui/blueprint_build.txt` (mouse only): click the status item, click `[Cancel]`, menu via `mac-drive.sh menu Blueprint Build` in the QA item. Real-input QA: copy of Rokicki at `/tmp/ideil-rokicki-qa` (never the real repo), `Blueprint ▸ Build and Serve`, first build minutes, URL appears, Stop Server kills python3 (`pgrep -f http.server` empty).

**Acceptance**: build/serve/stop/cancel work in both shells; no orphan `python3`/`lake` after quit (`pgrep` check in the scenario via `run`); `ideil-test`, scenario 78, `gui-smoke` green; every feature in this package is exercised by a mouse-only GUI script in `tests/gui/blueprint_build.txt`.
**Risks**: `lake exe vbp` first compiles Verso (minutes): the panel shows progress lines, cancel works via descendants. `pgrep -P` depth 6 (Rt.IO.descendants) covers lake→vbp→python3. Fallback if `Workspace.blueprint?` misdetects: the commands still run and report lake's error.
**Deps**: none (first in part B).

## 3. B2 — Blueprint reader tab, both shells (size L)

**Contract**
```lean
-- Ideil/Project/Html.lean (new, non-UI; no Lean.Json needed, plain string parsing)
inductive HBlock | heading (lvl : Nat) (inl : Array HInline) | para (inl) | list (ordered : Bool) (items : Array (Array HBlock))
  | code (text : String) | box (kindCss : String) (heading : Array HInline) (folded : Bool) (body : Array HBlock)   -- bp_wrapper / details
  | details (summary : Array HInline) (open : Bool) (body : Array HBlock) | table (rows : Array (Array String)) | rule
inductive HInline | text (s : String) | em (s) | strong (s) | code (s) | link (href text : String) | math (display : Bool) (tex : String)
def parse (html : String) : Array HBlock           -- tolerant tokenizer: tags, attributes (class/href/open), entities (&amp; &lt; &gt; &quot; &#NN; &#xHH; nbsp…), everything else stripped; script/style/nav/header/footer/svg dropped whole
def texToUnicode (tex : String) : String           -- small table: \alpha…\omega, \le \ge \ne \in \notin \sum \prod \infty \to \mapsto \cdot \times \pm \sqrt \mid \equiv \pmod{n}→(mod n), ^{..}/_{..} with super/subscript digits, \frac{a}{b}→a/b, \{ \} \, \; \! stripped; unknown macros kept as source
def tocLinks (indexHtml : String) : Array (String × String)   -- (href, text) of the chapter list
-- Ideil/Project/Blueprint.lean (new, non-UI, Lean.Json)
def readSite (info : BlueprintInfo) : IO (Except String UIBlueprintSite)   -- manifest + cache + index.html + chapter pages → UI mirror
-- Ideil/UI/Blueprint.lean (new, pure, no Lean.*)
inductive BpStatus | proved | sorry | missing | axiom | unknown     -- ✓ ? ○ ✓ᵃ ·  (from ProvedStatus; incomplete.knownSorry nonempty → sorry; unverified only → unknown)
structure BpDecl where name : String; status : BpStatus; path? : Option String; line? : Option Nat   -- from codeData (externalDecls.canonical + literate), sourceLocation when ok
structure BpNode where label kind title anchor : String; chapter : String; status : BpStatus; decls : Array BpDecl
  uses : Array (String × String) /- label,title -/; usedBy : Array (String × String); statementHtml proofHtml : Array HBlock
  statementStatus proofStatus : String; foldProof : Bool
structure BpChapter where dir title : String; blocks : Array HBlock
structure UIBlueprintSite where title : String; chapters : Array BpChapter; nodes : Array BpNode; builtAt : String
inductive RowAction | fold (id : Nat) | gotoLabel (label : String) | gotoLean (d : BpDecl) | chapter (i : Nat) | url (href : String) | rebuild | openWeb | openBrowser | back
structure BpRow where segs : Array (String × Style); fill : Style := {}; action : Option RowAction := none; box : Option (Nat × Bool × Bool) := none  /- box id, first row, last row -/; plain : String
structure BlueprintPage where site : UIBlueprintSite; chapter? : Option Nat := none  /- none = TOC -/
  collapsed : Array Nat := #[]  /- fold ids -/; width : Nat := 80; rows : Array BpRow := #[]; query : String := ""
def BlueprintPage.layout (p) (th : Theme) (width : Nat) : BlueprintPage   -- rows regenerated (wrapping via Infoview.wrapLineCells on a temporary Infoview.Line {segs, fill, indent})
def BlueprintPage.toggle (p) (id : Nat) : BlueprintPage
def BlueprintPage.bufferLines (p) : Array String := rows.map (·.plain)   -- the DocKind buffer (Ln/scroll/search)
-- Ideil/UI/Diff.lean: DocKind | blueprint (page : BlueprintPage)   (+ DocKind.blueprint? accessor; BEq via rows' plain text hash)
```
TOC page rows: title, build metadata, `[Rebuild]  [Open in Web View]  [Open in Browser]` button row (actions `rebuild`/`openWeb`/`openBrowser`), one `▸ Chapter N  title  (k nodes, ✓ a ? b ○ c)` row per chapter (`chapter i`). Chapter page: `◀ Contents` row (`back`), heading rows, prose paragraphs (part C's `Ideil/UI/Markdown.lean` is **not** needed here: prose comes from HTML blocks; if part C lands first, `HInline` emphasis styling reuses its `Style` choices, else local styles like `Infoview.targetStyle`), theorem boxes: first row `▾ Theorem 2.3 (label)  ✓  Lean: RokickiConstant.foo  [uses: digit, odd_prime]` where each `Lean:` name and each `uses:` label is a separate segment with its own action (click column → action via `BpRow.actions : Array (Nat × Nat × RowAction)` cell ranges, exactly like `Infoview.Line.spans`), body rows indented 2 with `box := some (id, first, last)`; `▸ Proof` row folds the proof (default folded when `foldProof`), `Deco.box` emitted by `View.decorations` for each box id's row range (GUI only; TUI draws `│` in column 0 of body rows).

Reducer `Ideil/UI/RunBlueprint.lean` (same file as B1's commands): `openBlueprintDoc (s) (site) : State × Array Cmd` (pattern of `RunDiff.openDiffDoc`: path `<Blueprint>`, `displayName "Blueprint"`, `readOnly := true, kind := .blueprint page, gitHunks := some #[]`); `blueprintOpen`: `_out` missing → `pendingOpen := some (true,false)` + `Cmd.blueprint .build`; else `Cmd.io (.readBlueprint info)` → `AppMsg.blueprintRead (site? : Except String UIBlueprintSite)` (job in `App.runCmd`, `Project.Blueprint.readSite`). `press (s) (m : Mouse)` (hooked in `Update.updateCore` next to `themeEditorMouse`): row → action; `key` (hooked in `baseKey` before the diff Esc line): Esc closes (`closeTabNow`), Enter = action of the cursor row (first action, or the one under the cursor column), Left/Right fold/unfold (as RunInfoview), F5 → `rebuild` (then re-read on build end: `pendingOpen`), `/` or Ctrl-F opens the normal find bar on the buffer (works unchanged since the buffer holds the plain rows). `gotoLean d`: `path?`+`line?` known → `gotoLocation {path, selection}` (no engine); else `Cmd.io (.searchFiles …)`? Cheaper: `Cmd.io (.findDecl root name)` → `Project.Search.findDecl root name : IO (Option (FilePath × Nat))` (walk `.lean` files, regex-free line scan for `(theorem|lemma|def|abbrev|instance|structure|inductive)\s+<last component>` with namespace check) → `AppMsg.declFound name loc?`. `gotoLabel`: scroll the page to the node's first row (same chapter) or switch chapter. Resize: `State.resize` + one line in `update` (`blueprintKick`: re-layout when `cols` changed). `View.drawEditor` arm `| .blueprint p => drawBlueprintRow scr s l p r` (segments from `rows[scrollLine+r]`, gutter blank, action segments underlined in `th.accent`, status glyphs coloured `gitAdded`/warning/error); `View.decorations` adds `Deco.box` per visible box. `IdeilGui.shapeAt`: `.text` on a blueprint tab → `pointingHand` over an action segment else `.default`. Tab context menu: Close only (`RunMenu.forTab` writable := false, as for diff).

**Steps**: (1) Html.lean + texToUnicode + fixture `tests/fixtures/blueprint/_out/site/html-multi/{index.html, chap-a/index.html, -verso-data/blueprint-manifest.json, blueprint-html-cache.json}` hand-written to the templates above (two nodes: one proved with `sourceLocation.ok`, one `incomplete.knownSorry`, a `uses` edge, inline + display math, a `<details>` proof). (2) Project/Blueprint.lean readSite + manifest decoding (FromJson by hand: tolerant `getObjVal?`, unknown fields ignored, `ProvedStatus` string-or-object). (3) UI/Blueprint.lean layout/fold/actions. (4) DocKind arm + View + RunBlueprint + hooks. (5) Tests.

**Tests**: unit `HtmlT`: parse of the fixture page → expected block list; entities; nested lists; table alignment; stripped script/nav; `texToUnicode` ten cases; `tocLinks`. `BlueprintT`: manifest fixture → nodes with statuses/decls/uses; layout at width 40 and 100 (rows wrap, box ids contiguous); toggle hides proof rows; Enter on a `Lean:` segment emits `openFile path (goto line)`; Esc closes; `blueprintOpen` without `_out` emits `Cmd.blueprint .build` and opens after `blueprintApply {exit? := some (some 0)}`; render: `✓`/`?` glyph cells, TUI `│` in body rows. GUI stub (`GuiFeatures`): the frame log contains `deco box` lines for a box, once per change; pointer `pointing-hand` over a `uses:` segment. Pty `79_blueprint_reader.txt`: `copy` the fixture `_out` into `$TMP/proj/_out`, fake toolchain, `F1 blueprint open` → `expect Blueprint` tab, `expect ▾ Theorem`, `key Right` folds → `expect ▸ Proof`, Enter on the `Lean:` row → `expect Ln 3`, `/` find within page, Esc closes. GUI `tests/gui/blueprint_reader.txt`: mouse clicks on the status item, a chapter row, a fold arrow, a `uses:` link, the `[Rebuild]` button, wheel scroll. QA: Rokicki copy, every chapter renders, math readable, each `Lean:` jump lands on the declaration.

**Acceptance**: fixture pages render identically in TUI and GUI (minus decos); all links/folds work by keyboard and mouse; no `Lean.*` under `Ideil/UI`; scenario 79, unit, stub green; every feature in this package is exercised by a mouse-only GUI script in `tests/gui/blueprint_reader.txt`.
**Risks**: Verso HTML drift (chapter page structure): the parser is tolerant and the manifest is the source of truth for nodes; fallback: a chapter page whose parse yields nothing shows the cached statement/proof fragments only. Manifest JSON size (Rokicki: a few hundred KB): read on a job thread, parsed once. Math fidelity: TeX kept as source beyond the table.
**Deps**: B1 (build + `BlueprintInfo`); part C Markdown renderer optional (styling only).

## 4. B3 — Web window, GUI only (size M)

**C/ObjC**: `c/ideil_gui_web.m` (**~88 lines**, ≤ 99), `-fobjc-arc`, `#ifdef __APPLE__`, ring of 16 × 1024-byte strings under a mutex:
- `ideil_gui_web_open(const char *url, const char *title, int x, int y, int w, int h)` — on main: an `NSWindow` (titled, closable, resizable, miniaturizable; `releasedWhenClosed = NO`), a 24-pt top strip with three `NSButton`s `◀ ▶ ⟳` (targets the `WKWebView` selectors `goBack:`/`goForward:`/`reload:`) and a `Lean` button (pushes `jump\t<webView.URL>`), the `WKWebView` filling the rest, `navigationDelegate` = `IdeilWebDelegate` (`decidePolicyForNavigationAction` pushes `nav\t<url>`; a `lean:`/`ideil:` scheme → push and cancel; `didFinishNavigation` pushes `done\t<url>`; `windowWillClose:` pushes `closed`); frame from the args when `w > 0`, else beside the main window (`[NSApp.mainWindow frame]` offset); `makeKeyAndOrderFront`.
- `ideil_gui_web_load(const char *url)`, `ideil_gui_web_close(void)` (orders out, keeps the object), `ideil_gui_web_poll(w) → Array String` (drain), `ideil_gui_web_frame(w) → Array UInt32 [x,y,w,h]` (0s when none).
- PURITY ledger row (Objective-C group): `| c/ideil_gui_web.m | 88 (72) | ideil_gui_web_open (NSWindow beside the main window: ◀ ▶ ⟳ Lean buttons + WKWebView, navigationDelegate), ideil_gui_web_load, ideil_gui_web_close, ideil_gui_web_poll (drain the 16-slot event ring: nav/done/jump/closed + URL), ideil_gui_web_frame; IdeilWebDelegate (-decidePolicyForNavigationAction: records every URL and cancels lean:/ideil: schemes; -windowWillClose:) | WKWebView/NSWindow are Objective-C API on the main thread; which URL to open, what a navigation means (Jump to Lean, manifest anchors) and the frame persistence are Lean (IdeilGui/Backend web ops, Ideil/UI/RunBlueprint) | a Lean Cocoa binding (out of scope) |`. `C files`/line table rows updated.
- lakefile: `target ideil_gui_web_o` (copy of `ideil_gui_idle_o`), `moreLinkObjs` += `ideil_gui_web_o`, `moreLinkArgs` += `"-framework", "WebKit"`. `mac/Info.plist`: `NSAppTransportSecurity { NSAllowsLocalNetworking = true }` (http://127.0.0.1). `scripts/bundle-app.sh`: nothing (WebKit is a system framework).

**Lean**
```lean
-- IdeilGui/Backend.lean (defaults no-op): webOpen : (url title : String) → (frame : Option (Nat×Nat×Nat×Nat)) → IO Unit; webLoad : String → IO Unit; webClose : IO Unit
--   webPoll : IO (Array String) := pure #[]; webFrame : IO (Option (Nat×Nat×Nat×Nat)) := pure none
-- IdeilGui/Raylib.lean: @[extern "ideil_gui_web_open"] … (5 externs); Stub: logs `web open <url>`, `web load <url>`, `web close`; webRef feeds webPoll
-- Ideil/UI/App.lean: structure WebOps where open : String → String → Option (Nat×Nat×Nat×Nat) → IO Unit; load; close; poll : IO (Array String); frame
--   Platform.web : Option WebOps := none
-- AppJob: | webOpen (url title : String) | webLoad (url : String) | webClose | openUrl (url : String)   -- openUrl: `/usr/bin/open <url>` via Rt.IO.spawn (both shells)
-- AppMsg: | webEvent (kind url : String)   -- nav | done | jump | closed ;  | urlOpened (ok : Bool)
-- State: web : WebState {open : Bool := false, url : String := "", frame? : Option (Nat×Nat×Nat×Nat) := none}
-- UIConfig: webFrame : Option (Nat×Nat×Nat×Nat) := none   (line `webFrame = x y w h`)
-- IdeilGui/Loop.lean readInput: evs ++ (← b.webPoll).map (fun l => Event.app (.webEvent kind url))  (split at the first tab)
-- present: idle wait 16 ms while sh.st.web.open (WebKit run-loop turns)
```
Commands: `blueprintOpenWeb` (TUI: message "Web view is GUI only; use Open in Browser"): serving → `Cmd.io (.webOpen url "Blueprint")`, else `pendingOpen := (false, true)` + `Cmd.blueprint .serve`; `closeWebView` → `.webClose`. `webEvent "jump" url` / `"nav" ideil://…`: `RunBlueprint.jumpFromUrl`: fragment `#<anchor>` → node by `href` suffix → first `BpDecl` → `gotoLean` (B2); no match → message. `webEvent "closed"` → `web.open := false`, frame saved on close/quit via `webFrame` → `configKick`. `mac-drive.sh` gains `webwindow` (window titled "Blueprint" bounds) for QA; `-fire:` rule already closes the key panel on Cmd-W.

**Tests**: stub (`GuiFeatures`): `blueprintOpenWeb` with `serving` logs `web open http://127.0.0.1:8123/`; a `webRef` line `jump\thttp://127.0.0.1:8123/chap-a/#thm_a` moves the cursor to the fixture declaration; `closed` clears `web.open`; `closeWebView` logs `web close`; `UIConfig` round trip with `webFrame`. GUI script `tests/gui/web_view.txt` (mouse only): status item click → `Open in Web View` via the Blueprint menu (`mac-drive.sh menu Blueprint "Open in Web View"` in QA; in `gui-drive` the fake server + a `key` step is allowed only for the menu since scripts have no menu step — add `menu <Menu> <Item>` step to `IdeilGui/Script.lean` (feeds `menuRef`-like id through `Menu.commandOf`) so the script stays mouse/GUI-control only). QA (real input): page load time with the window open vs idle 100 ms vs 16 ms (record ms in the status file), Cmd-W closes, frame persists across restarts, the graph page loads (network), `Lean` button jumps.
**Acceptance**: window opens beside the main window, loads the served site, navigation buttons work, `Lean` jumps, frame persisted, `purity-check.sh` PASS with the new row, `bundle-app.sh --test` PASS; every feature in this package is exercised by a mouse-only GUI script in `tests/gui/web_view.txt`.
**Risks**: run-loop starvation (mitigated by the 16 ms idle while open; measure); ATS (plist key); WebKit XPC under the bundle's PATH setup (no PATH dependence; verify `com.apple.WebKit.WebContent` spawns from the installed app); first responder confusion between the two windows (menu `-fire:` guard already there; keys to the GL window only when it is key). Fallback: if WKWebView misbehaves inside the bundle, "Open in Browser" is always available.
**Deps**: B1 (serve URL); B2 for Jump to Lean.

## 5. B4 — Mathlib docs lookup (size S)

```lean
-- Ideil/UI/DocsUrl.lean (new, pure)
def docsBase : String := "https://leanprover-community.github.io/mathlib4_docs/"
def moduleOfPath (root : String) (path : String) : Option String
  -- `.lake/packages/mathlib/Mathlib/A/B.lean` → `Mathlib/A/B`; batteries/Batteries, aesop/Aesop, plausible/Plausible, proofwidgets/ProofWidgets, Qq/Qq;
  -- toolchain `…/src/lean/{Init,Std,Lean,Lake}/…` → that path; project-local or unknown → none
def docsUrl? (root path fullName : String) : Option String := moduleOfPath root path |>.map (fun m => s!"{docsBase}{m}.html#{fullName}")
def fullNameOfSignature (sig : String) : String   -- first token of the hover signature after optional `@[…]`/`protected`/`private`/`theorem …`, `«»` kept
-- State: NavKind | docs ;  NavAnswer | docs (id) (loc? : Option UILocation) (name : String) ; EngineUpdate.docs : Option (Nat × Option UILocation × String)
-- EngineBridge.startNav: | .docs => definitionAt + hoverAt → { docs := some (r.id, loc?, fullNameOfSignature sig) }; tag 9; unavailable on external
-- Ideil/UI/RunDocs.lean: openDocs: navRequest .docs; handleAnswer .docs: url? → GUI: Cmd.io (.webOpen url "Documentation") (B3); TUI: Cmd.io (.openUrl url); none → "No hosted docs for <name> (project-local)"
```
Key: `Ctrl-Shift-D` (GUI, `gui := true`, shown Cmd-Shift-D) in `KeyMap.table`; TUI palette only. Context menu: `ContextMenu.forText` adds `Open Documentation` when `identUnder` (hook in `RunMenu` as Quick Fix is). Go menu entry (section 1).
**Tests**: unit `DocsT`: 8 path→URL cases (Mathlib, Batteries, Init, Std, Lean, project-local none, `.lake/packages/mathlib` root spelled with realpath prefix, Windows-free), `fullNameOfSignature` (plain, `@[simp] theorem`, `«weird name»`), reducer: answer with a Mathlib location → `webOpen` (isGui) / `openUrl` (TUI), context-menu item present over an identifier. Stub: `web open https://leanprover-community…#Nat.add_comm`. GUI `tests/gui/open_docs.txt`: right-click on an identifier → click `Open Documentation` (context menu rows are mouse targets already). QA: Rokicki `Chi4.lean`, hover a Mathlib lemma, Cmd-Shift-D opens the page at the anchor; a project-local name gives the message.
**Acceptance**: mapping correct for all 8 cases; opens in the web window (GUI) / browser (TUI); every feature in this package is exercised by a mouse-only GUI script in `tests/gui/open_docs.txt`. **Risks**: docs hostname/anchors for Std/Lean may differ (anchor is the full name; the site hosts `Init/Std/Lean` module paths — verify once in QA, keep the table in one place). **Deps**: B3 (GUI opening; without it, TUI path via `openUrl` works alone).

## 6. B5 — Work queue + sorry tracker panels (size M)

Panel tabs: `PanelTab | workQueue | sorries` (+ `scratch`, B6), fields `wqRows wqSel wqScroll`, `sorryRows sorrySel sorryScroll` (`AuditRow`), `setList` arms, `tabLabels` (listed when used: `Work Queue (N)`, `Sorries (N)`), `listPos/select/nextPanelTab'/nextTab/skip`, `panelListSize`, `panelListEnter` (→ `auditJump`-style jump using `AuditRow.path/pos`), `Panel.draw` row styles (`✓` added colour, `?` warning, `○` dim), keys hint `(Enter jumps, [Refresh], Esc hides)`.

```lean
-- Ideil/UI/Blueprint.lean: def workQueueRows (site : UIBlueprintSite) : Array AuditRow
--   nodes with statementStatus = ready (`○ statement  Lemma 2.3 title  needs: a, b`) or proofStatus ∈ {ready, incomplete} (`? proof …`),
--   ready first, then incomplete; `path/pos` from the first BpDecl with a location; text `glyph  next  kind  title  label  deps`
-- Ideil/Project/Search.lean (append): structure SorryHit where path; line : Nat; col : Nat; text : String
--   def sorryHits (root) (maxBytes := 2_000_000) : IO (Array SorryHit)   -- Tree.walk, textLines?, whole-word `sorry` (Search.mentionsWord), skip after `--` and inside a `"…"` run on the line (quote parity), skip lines inside `/- -/` cheaply by tracking the block-comment state per file
-- AppJob | scanSorries (root : FilePath) ; AppMsg | sorriesScanned (hits : Array SorryHit)  (SorryHit lives in Ideil/UI/SearchHit.lean, UI side)
-- Ideil/UI/Sorries.lean (pure): def declBefore (lines : Array String) (line : Nat) : String   -- nearest `theorem|lemma|def|instance|example|abbrev <name>` above
--   def mergeSorries (root) (disk : Array SorryHit) (docs : Array EditorDoc) : Array AuditRow   -- open tabs: hits from the buffer text (and `UIDeclStatuses` sorry decls as ✓-less `?` rows), disk for the rest; rows `rel/path:line  decl  ?`, sorted by path then line
--   def sorryCount (rows) : Nat
-- State: sorries : SorryState { rows : Array AuditRow := #[], scanned : Bool := false, pending : Bool := false, wanted : Bool := false }
```
Commands: `blueprintWorkQueue`: site loaded → `setList .workQueue`, else read the manifest first (`readBlueprint`, B2 job; needs `_out`, else builds with `pendingOpen`); refreshed automatically after each blueprint build end (`blueprintApply` re-reads when the tab is used). `sorryTracker`: `setList .sorries` + `Cmd.io (.scanSorries root)`; `[Refresh]` button and F5 (`refreshTree` handler: one line in `RunGit.handle`'s F5 chain: if `sorries.wanted` emit the scan) and after every `Cmd.save` (`sorryKick` in `update`, one line) re-scan. Status bar: `? N sorries` after the git part in `statusPlain` (dropped before git) and in `Chrome.statusLeft` as `? N` (clickable: `StatusHit.sorries` → `sorryTracker`), shown once a scan ran.
**Tests**: unit `WorkQueueT` (rows from the fixture manifest: statuses, order, jump target), `SorriesT` (`sorryHits` on a temp tree: comments/strings skipped, `sorry_lemma` not matched, block comment; `mergeSorries`: buffer wins over disk; `declBefore`; status text; Enter jumps; `[Refresh]` button hit → scan job). Pty `80_sorry_tracker.txt` (`$TMP/proj` with 3 files, 4 sorries; `F1 sorry tracker` → `[Sorries (4)]`, Enter jumps `Ln`, edit a sorry away + Ctrl-S → `(3)`), `81_work_queue.txt` (fixture `_out`). GUI `tests/gui/work_queue.txt`, `tests/gui/sorry_tracker.txt`: open via the Blueprint menu (script `menu` step), click `[Refresh]`, click a row, wheel, click the status `? N`. QA: Rokicki copy (count matches `grep -rw sorry --include=*.lean | wc -l` minus comments).
**Acceptance**: counts correct; jumps land; refresh on save; every feature in this package is exercised by a mouse-only GUI script in `tests/gui/work_queue.txt` and `tests/gui/sorry_tracker.txt`. **Risks**: Mathlib-sized trees (Tree.walk skips `.lake`; cap at 20 000 files, 2 MB per file; runs on a job thread). **Deps**: B1/B2 (manifest reader) for the work queue; the sorry tracker is independent.

## 7. B6 — Scratchpad (size M, independent)

**Engine (field checklist)**
```lean
-- Types.lean: Engine.evalScratch : (text : String) → IO (Array Diagnostic) := fun _ => pure #[]   -- LAST field (append-only)
-- Embedded.lean: evalScratch st text := runRequest-with-goal-timeout: the current doc's last command state (as interpDiags walks it: `cmds.back.cmdState`, header state when the file is empty / not yet elaborated),
--   Parser.mkInputContext text "<scratch>", Elab.IO.processCommands (async off, messages := {}), messages → Diagnostics (positions in the scratch text), `#eval` runs in-process (killable in the worker), interp display reused for `#eval` results when enabled
-- Protocol.lean: Req | evalScratch (text : String) ; Resp | scratch (ds : Array Diagnostic)
-- Worker.lean query: | .evalScratch t => return .scratch (← eng.evalScratch t)
-- Supervised.lean: evalScratch := fun t => call st (.evalScratch t) queryTimeout … | .scratch ds => ds | _ => #[]
-- External.lean: default (#[]) ; EngineMain.lean: `--scratch TEXT FILE` prints `L:C severity: message` per diagnostic (text newlines as ⏎), `unavailable` on external
-- tests/engine/fixtures/scratch.lean (`def two := 2`), scratch.scratch.in (`#eval two + two\n#check Nat.add_comm\n#eval (1 : Nat) / 0`), scratch.scratch.expected; run.sh: a `scratch` section looping embedded/supervised with `--scratch "$(cat $fx/$b.scratch.in)"`, checked against expected and each other
```
**UI** (`Ideil/UI/Scratch.lean` pure + `Ideil/UI/RunScratch.lean`): `ScratchState { input : String, cursor : Nat, history : Array String, histIdx : Option Nat, rows : Array ScratchRow {text, kind : cmd|ok|err|info}, pending? : Option (Nat × String), scroll : Nat }`; `PanelTab.scratch`; body: button row `[Run] [Clear] [History]`, output rows (oldest first, `›` prefix for the command, `✓`/`✗` mark, messages indented), the input line last (`λ> …` with the cursor placed there via `View` cursor override as the terminal does). Keys: captured when `focus = .panel && tab = .scratch` (`scratchKey` hooked in `dispatchKey` next to `termKey`, same pass-through set as `termPassThrough`): chars/Backspace/Left/Right/Home/End edit, Enter runs (`navRequest (.scratch input)` tag 10, bridge → `eng.evalScratch`, answer `EngineUpdate.scratch : Option (Nat × Array Diag)` → rows), Up/Down history, Ctrl-L clears rows, Esc leaves the panel; clicking a history row (`[History]` toggles a list of past commands) puts it in the input; clicking an output row re-runs its command. Mouse: `[Run]`/`[Clear]` via `Panel.buttonAt`; click on the input row focuses. Read-only/external engine → message "Scratchpad needs the embedded or supervised engine". Persistence: `~/.config/ideil/scratch` (one command per line, last 200) through `AppJob.saveScratchHistory (lines)`/`Project.ScratchFile.load/save` (`IDEIL_SCRATCH_HISTORY=path|off`, harness default `off`); if part A's session file is merged first, store the history under its `scratch` key instead (external input; the pure `ScratchState.history` is the same either way). Runaway `#eval`: the worker's stuck rule applies; the request uses the goal timeout; `Ctrl-R` restarts.
**Tests**: engine (`run.sh` scratch section, `ideil-engine-test`: Req/Resp JSON round trip); unit `ScratchT`: history push/dedupe/cap, Up/Down cycling, Enter emits a `navReq?` of kind `.scratch`, answer rows with ✓/✗, Ctrl-L, `[Run]` button hit, history file round trip; pty `82_scratchpad.txt` (embedded engine on `ok.lean`: `F1 scratchpad`, type `#eval 2+2<Enter>` → `expect ✓ 4`, `#check Nat.add_comm` → `expect Nat.add_comm`, Up restores, Ctrl-L clears); GUI `tests/gui/scratchpad.txt` (menu open, click the input row, type, click `[Run]`, click a history row, click `[Clear]`). QA: Rokicki file open, `#eval` of a Mathlib term, a runaway `#eval` stopped by Ctrl-R.
**Acceptance**: `scratch.scratch.expected` identical under embedded and supervised; scenario 82 green; every feature in this package is exercised by a mouse-only GUI script in `tests/gui/scratchpad.txt`. **Risks**: command state reuse while the file is still elaborating (answer "file still elaborating, try again" when `elabResult`-equivalent is not ready); `#eval` side effects in the worker (acceptable, killable). **Deps**: none.

## 8. Hot-spot append rules and sequencing

- `State.lean`: one `-- B4 begin/end` block per package, fields appended at the end of `State`/`EditorDoc`/`EngineUpdate`/`AppJob`/`NavKind`/`NavAnswer`; `applyEngineUpdate` one line per new update; `queueNavAnswers` one line.
- `Update.lean`: `updateCore` `.app m` chain gains `blueprintMsg`, `scratchMsg`, `sorriesMsg` arms before `appMsg`; `update` gains `blueprintKick`/`sorryKick` lines after `comparatorKick`; `baseKey` gains the blueprint Esc/Enter/Left/Right line before the diff line; `dispatchKey` gains `scratchKey` after `termKey`; mouse chain gains `RunBlueprint.press` after `themeEditorMouse`.
- `Panel.lean`: three new tabs; every exhaustive match (`listPos`, `select`, `tabLabels`, keys hint, `draw`, `nextPanelTab'`, `skip`, `panelListSize`, `panelListEnter`) gets its arms in one commit (B5 adds `workQueue`/`sorries`, B6 `scratch`; whichever lands first adds the arms for the other as placeholders to avoid merge conflicts).
- `EngineBridge.lean`: `Shared` fields appended; `startNav` two arms (`docs`, `scratch`); `poll` 4c extension; `onBlueprint` + hooks line. `Protocol/Worker/Supervised/Types/EngineMain/run.sh`: append-only (B6 only).
- `Commands/KeyMap/Run/Menu`: one line each per command; `scripts/mac-menu-check.sh` bar list.
- `harness_py.py`: default `IDEIL_SCRATCH_HISTORY=off`; README rows for the fake-toolchain recipe. `IdeilGui/Script.lean`: new `menu <Menu> <Item>` step (used by every mouse-only script to reach menus).

Order: B1 → B2 → B3 → B4 (B4's TUI half can go before B3); B5 after B2 (sorry tracker any time); B6 independent (slot B while A does B1–B3). Part A's session file and part C's Markdown renderer are optional inputs (B6 history location; B2 prose styling).

### Critical Files for Implementation
- /Users/eric/Documents/GitHub/IDEIL/Ideil/Project/Build.lean
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/EngineBridge.lean
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/State.lean
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Panel.lean
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Update.lean
- /Users/eric/Documents/GitHub/IDEIL/Ideil/Engine/Protocol.lean (B6 field checklist, with Worker.lean/Supervised.lean/EngineMain.lean)
- /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui_menu.m (model for c/ideil_gui_web.m) and /Users/eric/Documents/GitHub/IDEIL/lakefile.lean